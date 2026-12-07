import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/etude_prompt.dart';

enum PlanKind { warmup, etude, wrap }

/// 進行表の 1 行。ウォームアップ・エチュード（組ごと）・振り返りのどれか。
class PlanItem {
  PlanItem({
    required this.kind,
    required this.title,
    required this.minutes,
    this.note = '',
    this.players = 3,
    this.genre = '日常',
    this.prompt,
    this.done = false,
  });

  final PlanKind kind;
  String title;
  String note;
  int minutes;

  /// エチュードの行だけで使う。
  int players;
  String genre;

  /// 先に引いておいたお題。null ならその場で引く。
  EtudePrompt? prompt;
  bool done;

  bool get isEtude => kind == PlanKind.etude;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'title': title,
    'note': note,
    'minutes': minutes,
    'players': players,
    'genre': genre,
    'prompt': prompt?.toJson(),
    'done': done,
  };

  factory PlanItem.fromJson(Map<String, dynamic> json) => PlanItem(
    kind: PlanKind.values.byName(json['kind'] as String),
    title: json['title'] as String,
    note: json['note'] as String? ?? '',
    minutes: json['minutes'] as int,
    players: json['players'] as int? ?? 3,
    genre: json['genre'] as String? ?? '日常',
    prompt: json['prompt'] == null
        ? null
        : EtudePrompt.fromJson(json['prompt'] as Map<String, dynamic>),
    done: json['done'] as bool? ?? false,
  );
}

/// 稽古 1 回分の進行表。
class SessionPlan {
  SessionPlan({required this.length, required this.items, required this.day});

  /// 15・30・45 分のどれから作ったか。
  final int length;
  final List<PlanItem> items;

  /// 進み具合がどの日のものか（yyyy-mm-dd）。日が変わったら済みの印を消す。
  String day;

  static const lengths = [15, 30, 45];

  int get totalMinutes => items.fold(0, (sum, item) => sum + item.minutes);

  /// 次にやる行。全部済んでいれば null。
  int? get currentIndex {
    final i = items.indexWhere((item) => !item.done);
    return i < 0 ? null : i;
  }

  bool get started => items.any((item) => item.done);

  /// 決まった流れから手を入れていないか（組の追加・削除・人数や時間の変更、
  /// 引いておいたお題と縛り）。済の印は [started] で見る。
  bool get isTemplate {
    Map<String, Object?> shape(PlanItem i) => i.toJson()..remove('done');
    final base = SessionPlan.template(length, day: day).items;
    if (base.length != items.length) return false;
    for (var i = 0; i < items.length; i++) {
      if (jsonEncode(shape(items[i])) != jsonEncode(shape(base[i]))) {
        return false;
      }
    }
    return true;
  }

  bool get finished => items.isNotEmpty && items.every((item) => item.done);

  /// 次に足すエチュードの組の名前（A組・B組…）。
  String nextGroupName() {
    final used = items.where((i) => i.isEtude).map((i) => i.title).toSet();
    for (var c = 'A'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) {
      final name = '${String.fromCharCode(c)}組';
      if (!used.contains(name)) return name;
    }
    return '${used.length + 1}組';
  }

  PlanItem newEtude({EtudePrompt? prompt}) => PlanItem(
    kind: PlanKind.etude,
    title: nextGroupName(),
    minutes: prompt?.durationMinutes ?? 10,
    players: prompt?.players ?? 3,
    genre: prompt?.genre ?? '日常',
    prompt: prompt,
  );

  /// エチュードを振り返りの前（無ければ末尾）に足す。
  void addEtude(PlanItem item) {
    final wrap = items.indexWhere((i) => i.kind == PlanKind.wrap);
    if (wrap < 0) {
      items.add(item);
    } else {
      items.insert(wrap, item);
    }
  }

  void resetProgress() {
    for (final item in items) {
      item.done = false;
      if (item.isEtude) item.prompt = null;
    }
  }

  static PlanItem _nameCircle(int m) => PlanItem(
    kind: PlanKind.warmup,
    title: '名前回し',
    note: '輪になって名前と動き',
    minutes: m,
  );
  static PlanItem _oneWord(int m) => PlanItem(
    kind: PlanKind.warmup,
    title: 'ワンワード・ストーリー',
    note: '1 人 1 語で話をつなぐ',
    minutes: m,
  );
  static PlanItem _wrap(int m) => PlanItem(
    kind: PlanKind.wrap,
    title: '振り返り',
    note: 'よかった場面を 1 人 1 つ',
    minutes: m,
  );
  static PlanItem _etude(String group, int m) =>
      PlanItem(kind: PlanKind.etude, title: group, minutes: m);

  /// 部長が考えずに始められる、決まった流れ。
  factory SessionPlan.template(int length, {required String day}) {
    final items = switch (length) {
      15 => [_nameCircle(3), _etude('A組', 10), _wrap(2)],
      45 => [
        _nameCircle(5),
        _oneWord(5),
        _etude('A組', 10),
        _etude('B組', 10),
        _etude('C組', 10),
        _wrap(5),
      ],
      _ => [
        _nameCircle(3),
        _oneWord(5),
        _etude('A組', 10),
        _etude('B組', 10),
        _wrap(2),
      ],
    };
    return SessionPlan(length: length, items: items, day: day);
  }

  Map<String, Object?> toJson() => {
    'length': length,
    'day': day,
    'items': [for (final item in items) item.toJson()],
  };

  factory SessionPlan.fromJson(Map<String, dynamic> json) => SessionPlan(
    length: json['length'] as int,
    day: json['day'] as String,
    items: [
      for (final item in json['items'] as List)
        PlanItem.fromJson(item as Map<String, dynamic>),
    ],
  );
}

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 進行表と、稽古をした日の記録を端末に保存する。
class SessionStore {
  static const _planKey = 'session_plan_v1';
  static const _daysKey = 'practice_days_v1';

  Future<SessionPlan> loadPlan() async {
    final today = dayKey(clock.now());
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_planKey);
      if (raw != null) {
        final plan = SessionPlan.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (plan.day != today) {
          plan
            ..resetProgress()
            ..day = today;
        }
        return plan;
      }
    } catch (_) {
      // 壊れた保存データは捨てて、決まった流れから始める。
    }
    return SessionPlan.template(30, day: today);
  }

  Future<void> savePlan(SessionPlan plan) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_planKey, jsonEncode(plan.toJson()));
  }

  Future<Set<String>> loadDays() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_daysKey) ?? const []).toSet();
  }

  Future<Set<String>> addDay(String day) async {
    final prefs = await SharedPreferences.getInstance();
    final days = (prefs.getStringList(_daysKey) ?? const []).toSet()..add(day);
    final sorted = days.toList()..sort();
    // 1 年分あれば十分。古い日から捨てる。
    final kept = sorted.length > 400
        ? sorted.sublist(sorted.length - 400)
        : sorted;
    await prefs.setStringList(_daysKey, kept);
    return kept.toSet();
  }
}
