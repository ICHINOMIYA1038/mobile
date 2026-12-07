import 'dart:convert';

import 'package:app_insights/app_insights.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theater_log.dart';

/// 予定の段。押印欄の左から順に押していく
enum PlanStage {
  apply('申込', '申'),
  lottery('当落', '当'),
  payment('入金', '入'),
  ticket('発券', '券'),
  watch('観劇', '観');

  const PlanStage(this.label, this.seal);
  final String label;

  /// 押印欄に押す 1 文字
  final String seal;
}

/// 観る予定の公演 1 件。観劇が済んだら記録（半券）に移す
class TheaterPlan {
  const TheaterPlan({
    required this.id,
    required this.title,
    required this.watchOn,
    this.openAt,
    this.showTime,
    this.group,
    this.venue,
    this.productionId,
    this.done = 0,
    this.startedAt = 0,
    this.lost = false,
    this.applyBy,
    this.resultAt,
    this.payBy,
    this.recordId,
    required this.createdAt,
  });

  final String id;
  final String title;

  /// 観る日（日付だけ）
  final DateTime watchOn;

  /// 開演の時刻 '13:00'
  final String? openAt;

  /// 'matinee' か 'soiree'
  final String? showTime;
  final String? group;
  final String? venue;
  final int? productionId;

  /// 押した段の数（0〜5）。5 は観劇まで済んで記録に移したもの
  final int done;

  /// 足したときにどこまで済んでいたか。当選率は当落から追ったものだけで数える
  final int startedAt;

  /// 落選で閉じた
  final bool lost;

  /// 申込の締切・当落の発表・入金の期限
  final DateTime? applyBy;
  final DateTime? resultAt;
  final DateTime? payBy;

  /// 記録に移したときの記録の id
  final String? recordId;
  final DateTime createdAt;

  /// 次に押す段。閉じていれば null
  PlanStage? get next => lost || done >= PlanStage.values.length ? null : PlanStage.values[done];

  bool isDone(PlanStage s) => done > s.index;

  /// 予定の一覧に出すもの（記録に移したものは出さない）
  bool get active => recordId == null;

  /// 当落を追った予定か
  bool get trackedLottery => startedAt <= PlanStage.lottery.index;

  DateTime? deadlineOf(PlanStage s) => switch (s) {
    PlanStage.apply => applyBy,
    PlanStage.lottery => resultAt,
    PlanStage.payment => payBy,
    PlanStage.ticket => null,
    PlanStage.watch => watchAt,
  };

  /// 開演の日時（時刻が無ければその日の 0 時）
  DateTime get watchAt {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(openAt ?? '');
    return m == null ? watchOn : DateTime(watchOn.year, watchOn.month, watchOn.day, int.parse(m[1]!), int.parse(m[2]!));
  }

  /// 次の期限（押していない段のうち、日時の入っている最初のもの）
  (PlanStage, DateTime)? nextDeadline() {
    if (lost || !active) return null;
    for (final s in PlanStage.values.skip(done)) {
      final d = deadlineOf(s);
      if (d != null) return (s, d);
    }
    return null;
  }

  /// 観劇の日が来ていて、記録に移せる
  bool canPon(DateTime now) => !lost && active && !now.isBefore(DateTime(watchOn.year, watchOn.month, watchOn.day));

  TheaterPlan copyWith({
    String? title,
    DateTime? watchOn,
    int? done,
    bool? lost,
    String? recordId,
  }) => TheaterPlan.fromJson({
    ...toJson(),
    'title': ?title,
    if (watchOn != null) 'watchOn': watchOn.toIso8601String(),
    'done': ?done,
    'lost': ?lost,
    'recordId': ?recordId,
  });

  /// 観劇が済んだときの記録の形
  TheaterLogEntry toEntry(String entryId) => TheaterLogEntry(
    id: entryId,
    title: title,
    watchedOn: DateTime(watchOn.year, watchOn.month, watchOn.day),
    group: group,
    venue: venue,
    showTime: showTime,
    productionId: productionId,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'watchOn': watchOn.toIso8601String(),
    'openAt': openAt,
    'showTime': showTime,
    'group': group,
    'venue': venue,
    'productionId': productionId,
    'done': done,
    'startedAt': startedAt,
    'lost': lost,
    'applyBy': applyBy?.toIso8601String(),
    'resultAt': resultAt?.toIso8601String(),
    'payBy': payBy?.toIso8601String(),
    'recordId': recordId,
    'createdAt': createdAt.toIso8601String(),
  };

  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

  factory TheaterPlan.fromJson(Map<String, dynamic> j) => TheaterPlan(
    id: j['id'] as String,
    title: j['title'] as String,
    watchOn: DateTime.parse(j['watchOn'] as String),
    openAt: j['openAt'] as String?,
    showTime: j['showTime'] as String?,
    group: j['group'] as String?,
    venue: j['venue'] as String?,
    productionId: j['productionId'] as int?,
    done: ((j['done'] as int?) ?? 0).clamp(0, PlanStage.values.length),
    startedAt: (j['startedAt'] as int?) ?? 0,
    lost: j['lost'] == true,
    applyBy: _date(j['applyBy']),
    resultAt: _date(j['resultAt']),
    payBy: _date(j['payBy']),
    recordId: j['recordId'] as String?,
    createdAt: _date(j['createdAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
}

/// 観る予定。端末の中だけに保存する（記録とは別の保存先なので、記録の形は変えない）
class TheaterPlans extends ChangeNotifier {
  static const _key = 'theater_plans_v1';
  final List<TheaterPlan> _plans = [];

  /// 予定が変わったとき（通知の予約し直しに使う）
  void Function(List<TheaterPlan> plans)? onChanged;

  List<TheaterPlan> get all => List.unmodifiable(_plans);

  /// 一覧に出す予定。観る日が近い順、落選したものは下に
  List<TheaterPlan> get active {
    final list = _plans.where((p) => p.active).toList()
      ..sort((a, b) {
        if (a.lost != b.lost) return a.lost ? 1 : -1;
        final d = a.watchOn.compareTo(b.watchOn);
        return d != 0 ? d : a.id.compareTo(b.id);
      });
    return list;
  }

  TheaterPlan? byId(String id) => _plans.where((p) => p.id == id).firstOrNull;

  /// 次の観劇。落選していない予定のうち、今日以降でいちばん近いもの
  TheaterPlan? nextShow(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return active.where((p) => !p.lost && !p.watchOn.isBefore(today)).firstOrNull;
  }

  /// その年に観る予定だったもののうち、当落を追ったものの (当選, 申込)
  (int won, int applied) lotteryOf(int year) {
    final tracked = _plans.where((p) => p.trackedLottery && p.watchOn.year == year && (p.lost || p.done > PlanStage.lottery.index));
    return (tracked.where((p) => !p.lost).length, tracked.length);
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    _plans.clear();
    if (raw != null) {
      try {
        for (final e in jsonDecode(raw) as List) {
          try {
            _plans.add(TheaterPlan.fromJson(e as Map<String, dynamic>));
          } catch (_) {
            // 読めない 1 件で、ほかの予定を失わない
          }
        }
      } catch (_) {
        // 壊れた保存で起動を止めない
      }
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_plans.map((p) => p.toJson()).toList()));
    onChanged?.call(all);
  }

  Future<void> upsert(TheaterPlan plan) async {
    final i = _plans.indexWhere((p) => p.id == plan.id);
    if (i >= 0) {
      _plans[i] = plan;
    } else {
      _plans.add(plan);
      AppInsights.logEvent('plan_add', parameters: {'stage': plan.done});
    }
    notifyListeners();
    await _save();
  }

  /// 次の段に印を押す
  Future<void> stamp(String id) async {
    final p = byId(id);
    if (p == null || p.next == null || p.next == PlanStage.watch) return;
    AppInsights.logEvent('plan_stamp', parameters: {'stage': p.next!.name});
    await upsert(p.copyWith(done: p.done + 1));
  }

  /// 最後に押した印を取り消す（押し間違い）
  Future<void> unstamp(String id) async {
    final p = byId(id);
    if (p == null || !p.active) return;
    if (p.lost) return upsert(p.copyWith(lost: false));
    if (p.done <= 0) return;
    await upsert(p.copyWith(done: p.done - 1));
  }

  /// 落選。「落」の印で閉じる
  Future<void> lose(String id) async {
    final p = byId(id);
    if (p == null || p.next != PlanStage.lottery) return;
    AppInsights.logEvent('plan_lost');
    await upsert(p.copyWith(lost: true));
  }

  /// 記録に移した。当選率に数えるため、予定は印を付けて残す
  Future<void> markRecorded(String id, String recordId) async {
    final p = byId(id);
    if (p == null) return;
    await upsert(p.copyWith(done: PlanStage.values.length, recordId: recordId));
  }

  /// 落選の予定を一覧から外す。当選率と申込の履歴に数えるため、消さずに印を付けて残す
  Future<void> dismissLost(String id) async {
    final p = byId(id);
    if (p == null || !p.lost) return;
    await upsert(p.copyWith(recordId: lostRecordId));
  }

  /// 落選で一覧から外した予定の recordId（記録には移していない）
  static const lostRecordId = 'lost';

  Future<void> remove(String id) async {
    _plans.removeWhere((p) => p.id == id);
    notifyListeners();
    await _save();
  }
}
