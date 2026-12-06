import 'theater_plans.dart';

/// 予定から作る通知 1 件
class PlanReminder {
  const PlanReminder({required this.id, required this.at, required this.body, this.payload});
  final int id;
  final DateTime at;
  final String body;

  /// 押したときの行き先。`pon:<予定の id>` なら記録へ移す
  final String? payload;

  @override
  String toString() => 'PlanReminder($at, $body, $payload)';
}

/// iOS は予約できる通知が 64 件まで。近いものから残す
const maxReminders = 60;

String _md(DateTime d) => '${d.month}/${d.day}';
String _hm(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';
String _time(TheaterPlan p) => switch (p.showTime) {
  'matinee' => ' マチネ',
  'soiree' => ' ソワレ',
  _ => '',
};

/// 期限の当日の朝 9 時。期限が朝早いときは前の日の夜 8 時
DateTime _dueDay(DateTime due) {
  final day = DateTime(due.year, due.month, due.day);
  return due.hour < 11 ? day.subtract(const Duration(hours: 4)) : day.add(const Duration(hours: 9));
}

/// 予定ごとに、申込の締切・当落の日・入金の期限・観劇の前日・観劇の翌朝の通知を作る。
/// 済んだ段と、過ぎた時刻の通知は作らない
List<PlanReminder> remindersFor(Iterable<TheaterPlan> plans, DateTime now) {
  final out = <PlanReminder>[];
  for (final p in plans) {
    if (!p.active || p.lost) continue;
    final base = p.id.hashCode.abs() % 100000000 * 8;
    final title = '『${p.title}』';
    void add(int slot, DateTime at, String body, [String? payload]) {
      if (at.isAfter(now)) out.add(PlanReminder(id: base + slot, at: at, body: body, payload: payload));
    }

    final applyBy = p.applyBy;
    if (applyBy != null && !p.isDone(PlanStage.apply)) {
      final at = _dueDay(applyBy);
      add(0, at, '申込は${at.day == applyBy.day ? '今日' : '明日'} ${_hm(applyBy)} まで。$title');
    }
    final resultAt = p.resultAt;
    if (resultAt != null && !p.isDone(PlanStage.lottery)) {
      // 発表の時刻が分からない（0 時）ときは、その日の正午に
      final at = resultAt.hour == 0 && resultAt.minute == 0 ? resultAt.add(const Duration(hours: 12)) : resultAt;
      add(1, at, '今日は$titleの当落の発表です');
    }
    final payBy = p.payBy;
    if (payBy != null && !p.isDone(PlanStage.payment)) {
      final at = _dueDay(payBy);
      add(2, at, '入金は${at.day == payBy.day ? '今日' : '明日'} ${_hm(payBy)} まで。$title ${_md(p.watchOn)}${_time(p)}');
    }
    final day = DateTime(p.watchOn.year, p.watchOn.month, p.watchOn.day);
    final open = p.openAt == null ? '' : '${p.openAt} 開演';
    final place = [if (open.isNotEmpty) open, ?p.venue].join('、');
    add(3, day.subtract(const Duration(hours: 4)), '明日は観劇日。$title${place.isEmpty ? '' : '　$place'}');
    add(4, day.add(const Duration(days: 1, hours: 9)), '昨日の$title、半券にポンしますか？', 'pon:${p.id}');
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.take(maxReminders).toList();
}
