import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../models/core.dart';

/// アプリ全体の状態。いくつもの画面で共有するもの（自分・章の一覧・あとで復習・図のお気に入り・今日の回数）だけを持つ。
/// 画面ごとのデータは各画面が API から取る。
class AppState extends ChangeNotifier {
  AppState(this.api);
  final ApiClient api;

  /// GET /api/v1/me
  Map<String, dynamic>? me;

  /// GET /api/v1/fp1/home（科目・章・進み具合・続きから・今日の回数）
  Map<String, dynamic>? home;
  Object? error;
  bool loading = false;

  /// GET /api/v1/fp1/items（本試験形式の問題のまとまり）。読めなくてもほかの画面は動かす
  Map<String, dynamic>? items;

  /// 章ごとの本試験形式の問題の数（ホームの章の行の入口に使う）
  int itemCount(String chapterId) {
    for (final c in (items?['chapters'] as List?) ?? const []) {
      if ((c as Map)['key'] == chapterId) return (c['total'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  /// あとで復習の問題 id
  final Set<String> bookmarks = {};

  /// お気に入りの図 id
  final Set<String> figureFavs = {};

  List<Subject> get subjects => ((home?['subjects'] as List?) ?? const []).map((s) => Subject.fromJson(s as Map<String, dynamic>)).toList();
  List<ChapterSummary> get chapters => ((home?['chapters'] as List?) ?? const []).map((c) => ChapterSummary.fromJson(c as Map<String, dynamic>)).toList();
  ChapterSummary? chapter(String id) => chapters.where((c) => c.id == id).firstOrNull;

  int get usedToday => (home?['usedToday'] as num?)?.toInt() ?? 0;
  int get capToday => (home?['capToday'] as num?)?.toInt() ?? 40;
  bool get unlimited => home?['unlimited'] == true || me?['unlimited'] == true;

  Future<void> init() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await api.ensureUser();
      await refresh(quiet: true);
    } catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// 自分・ホーム・あとで復習・お気に入りを取り直す
  Future<void> refresh({bool quiet = false, bool light = false}) async {
    try {
      if (light) {
        // 会話のあとに変わるのは回数とホームだけ。復習・お気に入り・本試験形式の一覧は読み直さない
        final r = await Future.wait([api.me(), api.home()]);
        me = r[0];
        home = r[1];
        error = null;
        notifyListeners();
        return;
      }
      final results = await Future.wait([api.me(), api.home(), api.review(), api.figureBookmarks(), api.itemIndex().then<Map<String, dynamic>?>((v) => v, onError: (_) => items)]);
      me = results[0] as Map<String, dynamic>;
      home = results[1] as Map<String, dynamic>;
      bookmarks
        ..clear()
        ..addAll((((results[2] as Map<String, dynamic>)['bookmarked'] as List?) ?? const []).cast<String>());
      figureFavs
        ..clear()
        ..addAll(results[3] as List<String>);
      items = results[4] as Map<String, dynamic>?;
      error = null;
    } catch (e) {
      error = e;
      if (quiet) rethrow;
    }
    notifyListeners();
  }

  /// 裏で取り直す（アプリに戻ったときなど）。失敗しても今の表示のままにする。取り直せたら true
  /// light は、自分とホームだけ（会話のあと）
  Future<bool> refreshQuietly({bool light = false}) async {
    final before = error;
    try {
      await refresh(quiet: true, light: light);
      return true;
    } catch (_) {
      error = before;
      return false;
    }
  }

  /// 会話・AIに聞くの返答の最後（done）で届く今日の回数を映す
  void applyTurn(Map<String, dynamic>? turn) {
    final h = home;
    if (h == null || turn == null) return;
    home = {...h, 'usedToday': turn['usedToday'] ?? h['usedToday'], 'capToday': turn['capToday'] ?? h['capToday']};
    notifyListeners();
  }

  /// あとで復習。先に画面を変え、失敗したら戻す
  Future<void> toggleBookmark(String questionId, bool on) async {
    on ? bookmarks.add(questionId) : bookmarks.remove(questionId);
    notifyListeners();
    try {
      await api.setBookmark(questionId, on);
    } catch (_) {
      on ? bookmarks.remove(questionId) : bookmarks.add(questionId);
      notifyListeners();
    }
  }

  /// 図のお気に入り。先に画面を変え、失敗したら戻す
  Future<void> toggleFigureFav(String figureId, bool on) async {
    on ? figureFavs.add(figureId) : figureFavs.remove(figureId);
    notifyListeners();
    try {
      await api.setFigureBookmark(figureId, on);
    } catch (_) {
      on ? figureFavs.remove(figureId) : figureFavs.add(figureId);
      notifyListeners();
    }
  }

  /// 学習データの削除のあとは全部取り直す
  Future<void> afterAccountChange() async {
    me = null;
    home = null;
    items = null;
    bookmarks.clear();
    figureFavs.clear();
    notifyListeners();
    await refresh();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found');
    return scope!.notifier!;
  }

  /// 再描画の登録をせずに読む（ボタンの押下時など）
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
