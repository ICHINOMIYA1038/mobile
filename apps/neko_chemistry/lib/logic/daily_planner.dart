import 'dart:math';

import '../data/study_store.dart';
import '../models/question.dart';

/// 1 日に出す問題の数。
const kDailySize = 12;

/// 今日の分に、出し直しの日が来た問題のために必ず空けておく枠。
const kReviewReserve = 4;

/// 今日の 12 問の中身。
class DailyPick {
  const DailyPick({required this.reviewIds, required this.newIds});

  /// 苦手の戻り。
  final List<String> reviewIds;

  /// 範囲から（まだ解いていない問題を先に）。
  final List<String> newIds;

  List<String> get all => [...reviewIds, ...newIds];
}

/// テストまでの見通し。
class PlanOutlook {
  const PlanOutlook({
    required this.rangeTotal,
    required this.rangeDone,
    required this.daysLeft,
    required this.newPerDay,
    required this.finishDate,
  });

  /// 範囲の問題数。
  final int rangeTotal;

  /// 範囲のうち、最後に正解した問題の数。
  final int rangeDone;

  /// テストまでの日数（今日を含まない）。テストの日が未定なら null。
  final int? daysLeft;

  /// 1 日に入れる新しい問題の数。
  final int newPerDay;

  /// この調子で範囲をひと通り解き終える日。範囲を解き終えていれば今日。
  final DateTime finishDate;
}

/// 範囲に入る問題か。範囲が空なら全単元。
bool inRange(Question q, TestPlan? plan) =>
    plan == null || plan.units.isEmpty || plan.units.contains(q.unit);

int? daysUntil(DateTime? testDate, DateTime today) {
  if (testDate == null) return null;
  return dayOnly(testDate).difference(dayOnly(today)).inDays;
}

/// 範囲の未着手の問題を、テストまでの日数で割って 1 日の新しい問題の数を決める。
/// 苦手の戻りの枠を残すため、新しい問題は 4〜12 問にする。
int newPerDay({required int unseen, required int? daysLeft}) {
  if (unseen <= 0) return 0;
  if (daysLeft == null) return 7;
  // テストの前日までに 1 周し、当日は見直しに使う。
  final days = max(1, daysLeft - 1);
  return ((unseen + days - 1) ~/ days).clamp(4, kDailySize);
}

PlanOutlook outlook({
  required List<Question> all,
  required TestPlan? plan,
  required Map<String, bool> seen,
  required DateTime today,
}) {
  final range = all.where((q) => inRange(q, plan)).toList();
  final unseen = range.where((q) => !seen.containsKey(q.id)).length;
  final done = range.where((q) => seen[q.id] == true).length;
  final days = daysUntil(plan?.testDate, today);
  final perDay = newPerDay(unseen: unseen, daysLeft: days);
  final finishIn = perDay == 0 ? 0 : (unseen + perDay - 1) ~/ perDay;
  return PlanOutlook(
    rangeTotal: range.length,
    rangeDone: done,
    daysLeft: days,
    newPerDay: perDay,
    finishDate: dayOnly(today).add(Duration(days: max(0, finishIn - 1))),
  );
}

/// テストの日までに範囲を解き終えるか（テストの日を含めない）。
bool finishesBeforeTest(PlanOutlook o, DateTime? testDate) {
  if (testDate == null) return true;
  return o.finishDate.isBefore(dayOnly(testDate));
}

/// 今日の 12 問を選ぶ。
///
/// 1. 出し直しの日が来た問題（無料は範囲の中だけ、Pro は全単元）
/// 2. 範囲のまだ解いていない問題（テストまでの日数で割った数）
/// 3. 足りなければ、範囲で最後に間違えた問題、範囲の残りから補う
DailyPick pickToday({
  required List<Question> all,
  required TestPlan? plan,
  required Map<String, ReviewCard> reviews,
  required Map<String, bool> seen,
  required DateTime today,
  required bool pro,
  Set<String> exclude = const {},
  Random? random,
}) {
  final rnd = random ?? Random();
  final day = dayOnly(today);
  final byId = {for (final q in all) q.id: q};

  final due =
      reviews.entries
          .where((e) => !e.value.due.isAfter(day))
          .where((e) => byId.containsKey(e.key) && !exclude.contains(e.key))
          .where((e) => pro || inRange(byId[e.key]!, plan))
          .toList()
        ..sort((a, b) => a.value.due.compareTo(b.value.due));

  final range = all
      .where((q) => inRange(q, plan) && !exclude.contains(q.id))
      .toList();
  final unseen = range.where((q) => !seen.containsKey(q.id)).toList()
    ..shuffle(rnd);

  final perDay = newPerDay(
    unseen: unseen.length,
    daysLeft: daysUntil(plan?.testDate, today),
  );
  // 新しい問題が 12 問ぶん要る日でも、出し直しの日が来た問題を
  // [kReviewReserve] 問までは先に入れる（テスト前ほど苦手を戻したいので）。
  final wantNew = min<int>(perDay, unseen.length);
  final reviewTake = min<int>(
    due.length,
    kDailySize - min<int>(wantNew, kDailySize - kReviewReserve),
  );
  final newTake = min<int>(wantNew, kDailySize - reviewTake);

  final reviewIds = [for (final e in due.take(reviewTake)) e.key];
  final newIds = [for (final q in unseen.take(newTake)) q.id];

  final picked = {...reviewIds, ...newIds};
  // 新しい問題をさらに足して 12 問にする。
  for (final q in unseen) {
    if (picked.length >= kDailySize) break;
    if (picked.add(q.id)) newIds.add(q.id);
  }
  // 範囲で最後に間違えた問題、それでも足りなければ範囲の残りから。
  final wrongLast = range.where((q) => seen[q.id] == false).toList()
    ..shuffle(rnd);
  final rest = range.toList()..shuffle(rnd);
  for (final q in [...wrongLast, ...rest]) {
    if (picked.length >= kDailySize) break;
    if (picked.add(q.id)) newIds.add(q.id);
  }
  return DailyPick(reviewIds: reviewIds, newIds: newIds);
}
