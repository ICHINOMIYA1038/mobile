import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/core.dart';

/// 窓1つ = テーマ1つ。明るさは、そのテーマの論点のうち直前に正しく答えられたものの割合
class TownWindow {
  const TownWindow({required this.key, required this.title, required this.points, required this.lit, required this.fading});
  final String key;
  final String title;
  final int points;
  final int lit;

  /// 灯りのうち、まちがえたまま・復習の時期のもの
  final int fading;

  bool get isLit => lit > 0;

  /// 半分以上が復習の時期なら、窓を暗くなりかけに描く
  bool get isFading => isLit && fading * 2 >= lit;

  /// 論点を全部答えられた（店頭の物件に「成約済」の印）
  bool get isDone => points > 0 && lit >= points;
  double get glow => points == 0 ? 0 : (lit / points).clamp(0.0, 1.0);

  factory TownWindow.fromJson(Map<String, dynamic> j) =>
      TownWindow(key: j['key'] as String? ?? '', title: j['title'] as String? ?? '', points: (j['points'] as num?)?.toInt() ?? 0, lit: (j['pointsLit'] as num?)?.toInt() ?? 0, fading: (j['pointsFading'] as num?)?.toInt() ?? 0);
}

/// 建物1つ = 章1つ
class TownBuilding {
  const TownBuilding({required this.chapter, required this.windows});
  final ChapterSummary chapter;
  final List<TownWindow> windows;
  String get name => chapter.short.isNotEmpty ? chapter.short : chapter.title;
  int get litCount => windows.where((w) => w.isLit).length;
  int get doneCount => windows.where((w) => w.isDone).length;

  static List<TownBuilding> listFrom(Map<String, dynamic>? home) {
    final progress = {for (final p in (((home?['progress'] as Map?)?['chapters'] as List?) ?? const []).whereType<Map>()) p['chapterId'] as String: (p['topics'] as List?) ?? const []};
    return [
      for (final c in ((home?['chapters'] as List?) ?? const []).cast<Map<String, dynamic>>().map(ChapterSummary.fromJson))
        TownBuilding(
          chapter: c,
          windows: [
            for (final t in (progress[c.id] ?? const []).whereType<Map>()) TownWindow.fromJson(t.cast<String, dynamic>()),
            // 進み具合が無いときも、窓の数はそろえる
            if ((progress[c.id] ?? const []).isEmpty)
              for (final t in c.topics) TownWindow(key: t.key, title: t.title, points: t.pointCount, lit: 0, fading: 0),
          ],
        ),
    ];
  }

  /// テーマごとの灯りの数。1日の終わりに、始めたときとの差を見せるため
  static Map<String, int> litByTopic(List<TownBuilding> town) => {
    for (final b in town)
      for (final w in b.windows) '${b.chapter.id}/${w.key}': w.lit,
  };
}

/// いま学んでいる章。復習の1問でほかの章を開いても、ホームの建物は変えない
class TownPlace {
  TownPlace._();
  static String _key(String userId) => 'town_place_$userId';
  static Future<String?> get(String userId) async {
    try {
      return (await SharedPreferences.getInstance()).getString(_key(userId));
    } catch (_) {
      return null;
    }
  }

  static Future<void> set(String userId, String chapterId) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key(userId), chapterId);
    } catch (_) {}
  }
}

/// きょうの会話の進み。アプリを閉じても、その日のうちは続きから
class TownDay {
  TownDay({required this.day, this.steps = 0, Map<String, int>? before, Set<String>? wrong, this.closed = false}) : before = before ?? {}, wrong = wrong ?? {};

  /// 1日の目安。答えた数（選ぶ問い・○×）で数える。先生の返事を待つ時間は人によるので、分では言わない
  static const goal = 6;

  final String day;
  int steps;

  /// 始めたときの灯り
  final Map<String, int> before;

  /// きょうまちがえて、まだ正解していない問題
  final Set<String> wrong;

  /// 1日の終わりの画面を見た
  bool closed;

  bool get done => steps >= goal;

  static String _key(String userId) => 'town_day_$userId';

  /// 保存のたびに進む。会話を閉じたあとに届いた答えも、ホームの「○問まで」に出すため
  static final changed = ValueNotifier<int>(0);

  static Future<TownDay> load(String userId, String day, Map<String, int> litNow) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key(userId));
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['day'] == day) {
          return TownDay(
            day: day,
            steps: (j['steps'] as num?)?.toInt() ?? 0,
            before: ((j['before'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toInt())),
            wrong: ((j['wrong'] as List?) ?? const []).cast<String>().toSet(),
            closed: j['closed'] == true,
          );
        }
      }
    } catch (_) {
      // 読めなければ、きょうの分を最初から数える
    }
    return TownDay(day: day, before: litNow);
  }

  Future<void> save(String userId) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key(userId), jsonEncode({'day': day, 'steps': steps, 'before': before, 'wrong': wrong.toList(), 'closed': closed}));
      changed.value++;
    } catch (_) {}
  }
}

/// 相談に来る人。章ごとに1人。問いかけと礼の言葉だけで、法律の中身は書かない（中身は先生との会話と教材が受け持つ）
class TownClient {
  const TownClient(this.who, this.ask, this.thanks);
  final String who;
  final String ask;
  final String thanks;

  static const _all = {
    'ch01': TownClient('アパートを10室持つ大家さん', '知らない人に次々と貸したい。免許はいる？', 'どこから免許がいるのか、線が見えてきました。'),
    'ch02': TownClient('家を売りたいご夫婦', '仲介を頼むと、どんな書面をもらえるの？', '契約の前に何を聞けばいいか、分かってきました。'),
    'ch03': TownClient('新築を買う会社員', '業者から買うとき、手付はいくらまで払うもの？', '買う側を守る決まりがあると知って、安心しました。'),
    'ch04': TownClient('親の家を売りたい娘さん', '父の代わりに私が契約しても、大丈夫？', 'だれが契約できるのか、整理できました。'),
    'ch05': TownClient('中古の家を買った人', '引き渡しのあとに雨もりが見つかった。どうなる？', '何を言えるのか、順番が分かりました。'),
    'ch06': TownClient('土地を買う人', '登記をしないままだと、どうなるの？', '登記がなぜ大事か、やっと分かりました。'),
    'ch07': TownClient('店を開きたい人', 'この場所に、店を建ててもいい？', '場所ごとに決まりが違うんですね。'),
    'ch08': TownClient('家を建て替えたい人', '細い道にしか面していない。建て替えられる？', '道と建物の関係が見えてきました。'),
    'ch09': TownClient('畑を持つ人', '畑を売って、家を建てたい。許可はいる？', '先に何を確かめるか、分かりました。'),
    'ch10': TownClient('家を買ったばかりの人', '買ったあと、どんな税金がかかるの？', 'いつ何がかかるのか、見通しが立ちました。'),
    'ch11': TownClient('土地の値段を知りたい人', 'この土地の値段は、何を見れば分かる？', '値段の物差しが、いくつもあるんですね。'),
  };

  static TownClient of(String chapterId, String chapterName) => _all[chapterId] ?? TownClient('$chapterNameで困っている人', '$chapterNameのことで、教えてほしい。', 'よく分かりました。');
}

/// 本試験50問のうち、いま答えられる見込みの数。
/// 科目ごとに「本試験の問題数 ×（答えられた論点のうち復習の時期が来ていないものの割合）」を足す。当てずっぽうの分は入れない
class TownScore {
  const TownScore(this.rows, {this.firm = 0, this.points = 0});

  /// 答えられた論点（復習の時期が来ていないもの）と、論点の総数。1問分に届く前の進みを見せる
  final int firm;
  final int points;
  final List<({String name, int questions, double ratio})> rows;

  int get total => rows.fold(0, (n, r) => n + r.questions);
  int get expected => rows.fold(0.0, (n, r) => n + r.questions * r.ratio).floor();

  /// 科目ごとの数。足すと expected になるように、端数の大きい科目から1問ずつ配る
  List<int> get parts {
    final raw = [for (final r in rows) r.questions * r.ratio];
    final out = [for (final v in raw) v.floor()];
    final order = [for (var i = 0; i < raw.length; i++) i]..sort((a, b) => (raw[b] - out[b]).compareTo(raw[a] - out[a]));
    var left = expected - out.fold(0, (n, v) => n + v);
    for (final i in order) {
      if (left <= 0) break;
      out[i]++;
      left--;
    }
    return out;
  }

  static TownScore from(List<Subject> subjects, List<TownBuilding> town) {
    var firmAll = 0, pointsAll = 0;
    final rows = [
      for (final s in subjects)
        () {
          final ws = [
            for (final b in town)
              if (s.chapterIds.contains(b.chapter.id)) ...b.windows,
          ];
          final points = ws.fold(0, (n, w) => n + w.points), firm = ws.fold(0, (n, w) => n + (w.lit - w.fading).clamp(0, w.points));
          firmAll += firm;
          pointsAll += points;
          return (name: s.name, questions: s.examQuestions, ratio: points == 0 ? 0.0 : firm / points);
        }(),
    ];
    return TownScore(rows, firm: firmAll, points: pointsAll);
  }
}
