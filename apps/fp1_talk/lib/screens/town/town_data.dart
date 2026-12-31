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

  /// 論点を全部答えられた（花丸を付ける）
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

/// 相談に来る人。章ごとに1人。問いかけと礼の言葉だけで、制度の中身は書かない（中身は先生との会話と教材が受け持つ）。
/// 第1章は、最初の1問（サーバーの study.ts の OPENINGS。児童手当）と同じ場面にしてある
class TownClient {
  const TownClient(this.who, this.ask, this.thanks);
  final String who;
  final String ask;
  final String thanks;

  static const _all = {
    'ch01': TownClient('高校生の子を育てる会社員', '年収が高いと、児童手当はもらえない？', '子育ての支援のいまの形が、見えてきました。'),
    'ch02': TownClient('入院が決まった会社員', '医療費が高くなりそう。自分で払うのは、いくらまで？', 'どこまでが自分の負担か、整理できました。'),
    'ch03': TownClient('育休を取る予定の会社員', '休んでいるあいだ、いくら受け取れるの？', '給付の計算のしかたが分かりました。'),
    'ch04': TownClient('60歳を過ぎても働く人', '給料をもらうと、年金は減らされるの？', '働きながらもらう年金のしくみが見えました。'),
    'ch05': TownClient('夫を亡くした妻', '遺族年金は、いつまで、いくらもらえるの？', 'もらえる年金の全体が見えてきました。'),
    'ch06': TownClient('保険に入ったばかりの人', '保険会社がつぶれたら、契約はどうなるの？', '守られる範囲が分かって、安心しました。'),
    'ch07': TownClient('保険料の支払いが苦しい人', '解約せずに、保険を続ける方法はある？', '続け方がいくつもあると分かりました。'),
    'ch08': TownClient('家を建てたばかりの人', '地震保険は、あとからでも付けられる？', '火災保険との関係が見えてきました。'),
    'ch09': TownClient('会社で保険に入る社長', '会社が払う保険料は、経費になるの？', '経理のしかたの型が分かりました。'),
    'ch10': TownClient('銀行に預金がある人', '銀行がつぶれたら、預金はいくらまで戻る？', '守られる預金とそうでない預金が分かりました。'),
    'ch11': TownClient('国債を買おうか迷う人', '金利が上がると、持っている債券の値段はどうなる？', '利回りと値段の関係が見えてきました。'),
    'ch12': TownClient('株を選びたい人', 'この会社は割安？ 何の数字を見ればいい？', '指標の読み方が分かりました。'),
    'ch13': TownClient('NISAを始めた人', '分配金をもらうと、税金はどうなるの？', '税金がかからない範囲が整理できました。'),
    'ch14': TownClient('資産を分けて持ちたい人', '2つの資産を組み合わせると、リスクはどれだけ減る？', '分散の効き方が数字で分かりました。'),
    'ch15': TownClient('退職金を受け取る人', '退職金には、どれくらい税金がかかるの？', '所得の種類ごとの計算が見えてきました。'),
    'ch16': TownClient('貸している部屋で赤字が出た人', 'この赤字は、給料の所得から引ける？', '引けるものと引けないものが分かりました。'),
    'ch17': TownClient('副業を始めた会社員', '確定申告は、しないといけない？', '申告が要るかどうかの線が見えました。'),
    'ch18': TownClient('会社を経営する社長', '役員の給料は、いくらでも経費になるの？', '決算書から税金の計算までの流れが分かりました。'),
    'ch19': TownClient('開業したばかりの個人事業主', '消費税は、いつから納めることになるの？', '納める人と計算のしかたが整理できました。'),
    'ch20': TownClient('土地を相続した人', '相続した土地の登記は、いつまでにするもの？', '登記で確かめることが分かりました。'),
    'ch21': TownClient('家を建てたい人', 'この土地には、どれくらいの大きさの家が建つ？', '建蔽率と容積率の計算の順番が分かりました。'),
    'ch22': TownClient('家を買ったばかりの人', '買ったあと、どんな税金がかかるの？', 'いつ何がかかるのか、見通しが立ちました。'),
    'ch23': TownClient('自宅を売る人', '売ってもうけが出たら、税金はいくらかかる？', '使える特例の組み合わせが見えました。'),
    'ch24': TownClient('空いた土地を持つ地主', 'アパートを建てるのは、得になる？', '投資の判断に使う物差しが分かりました。'),
    'ch25': TownClient('遺言を書きたい人', '全部を長男に、と書いたら、そのとおりになる？', 'だれにどれだけの権利があるか、整理できました。'),
    'ch26': TownClient('孫にお金を渡したい祖父', '毎年少しずつ渡すと、税金はかからない？', '2つの課税のしかたの違いが見えました。'),
    'ch27': TownClient('父を亡くした長女', '相続税は、いくらからかかるの？', '税額を出すまでの順番が分かりました。'),
    'ch28': TownClient('実家の土地を相続する人', 'この土地は、いくらとして計算されるの？', '評価のしかたが見えてきました。'),
    'ch29': TownClient('会社を息子に継がせたい社長', '自社の株は、いくらと評価されるの？', '評価の方式と承継の手順が見えました。'),
  };

  static TownClient of(String chapterId, String chapterName) => _all[chapterId] ?? TownClient('$chapterNameで困っている人', '$chapterNameのことで、教えてほしい。', 'よく分かりました。');
}

/// 基礎編50問のうち、いま答えられる見込みの数。
/// 分野ごとに「基礎編の問題数 ×（答えられた論点のうち復習の時期が来ていないものの割合）」を足す。当てずっぽうの分は入れない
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
