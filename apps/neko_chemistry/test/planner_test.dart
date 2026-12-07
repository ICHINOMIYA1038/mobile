import 'package:flutter_test/flutter_test.dart';
import 'package:neko_chemistry/data/study_store.dart';
import 'package:neko_chemistry/logic/cat_growth.dart';
import 'package:neko_chemistry/logic/daily_planner.dart';
import 'package:neko_chemistry/models/question.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<Question> _questions() => [
  for (final unit in ['A', 'B', 'C'])
    for (var i = 0; i < 30; i++)
      Question(
        id: '$unit$i',
        unit: unit,
        question: '?',
        choices: const ['a', 'b', 'c', 'd'],
        answerIndex: 0,
        explanation: '',
      ),
];

void main() {
  final today = DateTime(2026, 12, 7);

  test('まちがえた問題は 翌日 → 3 日後 → 7 日後 に戻り、7 日後に正解で卒業', () async {
    SharedPreferences.setMockInitialValues({});
    final store = StudyStore();
    await store.recordAnswer('q', false, now: today);
    var card = (await store.loadReviews())['q']!;
    expect(card.stage, 1);
    expect(card.due, DateTime(2026, 12, 8));

    await store.recordAnswer('q', true, now: DateTime(2026, 12, 8));
    card = (await store.loadReviews())['q']!;
    expect(card.due, DateTime(2026, 12, 11));

    await store.recordAnswer('q', true, now: DateTime(2026, 12, 11));
    card = (await store.loadReviews())['q']!;
    expect(card.due, DateTime(2026, 12, 18));

    await store.recordAnswer('q', true, now: DateTime(2026, 12, 18));
    expect((await store.loadReviews()).containsKey('q'), isFalse);

    // 途中でまた間違えたら翌日からやり直し。
    await store.recordAnswer('r', false, now: today);
    await store.recordAnswer('r', true, now: DateTime(2026, 12, 8));
    await store.recordAnswer('r', false, now: DateTime(2026, 12, 11));
    expect((await store.loadReviews())['r']!.due, DateTime(2026, 12, 12));
  });

  test('前の版の「苦手」は今日の出し直しに入る（1 回だけ）', () async {
    SharedPreferences.setMockInitialValues({});
    final store = StudyStore();
    await store.migrateWeak({'a', 'b'}, now: today);
    expect((await store.loadReviews()).keys, containsAll(['a', 'b']));
    await store.recordAnswer('a', true, now: today);
    await store.migrateWeak({'a', 'b'}, now: today);
    expect((await store.loadReviews())['a']!.stage, 2);
  });

  test('1 日の新しい問題は、テストまでの日数で割って 4〜12 問', () {
    expect(newPerDay(unseen: 60, daysLeft: 14), 5); // 60 ÷ 13 日
    expect(newPerDay(unseen: 10, daysLeft: 30), 4); // 少なくても 4
    expect(newPerDay(unseen: 300, daysLeft: 5), 12); // 多くても 12
    expect(newPerDay(unseen: 60, daysLeft: null), 7);
    expect(newPerDay(unseen: 0, daysLeft: 3), 0);
  });

  test('今日の 12 問：出し直しの日が来た問題を先に入れ、残りを範囲から', () {
    final all = _questions();
    final plan = TestPlan(
      testDate: today.add(const Duration(days: 14)),
      units: {'A', 'B'},
    );
    final reviews = {
      'A1': ReviewCard(stage: 1, due: today),
      'B2': ReviewCard(stage: 2, due: today.subtract(const Duration(days: 1))),
      'A3': ReviewCard(stage: 1, due: today.add(const Duration(days: 1))), // まだ
      'C4': ReviewCard(stage: 1, due: today), // 範囲の外
    };
    final pick = pickToday(
      all: all,
      plan: plan,
      reviews: reviews,
      seen: {'A1': false, 'B2': true, 'A3': false, 'C4': false},
      today: today,
      pro: false,
    );
    expect(pick.all.length, kDailySize);
    expect(pick.all.toSet().length, kDailySize);
    expect(pick.reviewIds, ['B2', 'A1']); // 古い順
    expect(pick.all, isNot(contains('A3')));
    expect(pick.all, isNot(contains('C4'))); // 無料は範囲の中だけ
    for (final id in pick.newIds) {
      expect(id[0] == 'A' || id[0] == 'B', isTrue);
    }

    // Pro は範囲の外の出し直しも入る。
    final proPick = pickToday(
      all: all,
      plan: plan,
      reviews: reviews,
      seen: const {},
      today: today,
      pro: true,
    );
    expect(proPick.reviewIds, containsAll(['A1', 'B2', 'C4']));
  });

  test('テスト直前で新しい問題が 12 問ぶん要る日も、出し直しの枠は残る', () {
    final all = _questions();
    final plan = TestPlan(
      testDate: today.add(const Duration(days: 3)),
      units: {'A', 'B'},
    );
    final reviews = {
      for (var i = 0; i < 6; i++)
        'A$i': ReviewCard(stage: 1, due: today.subtract(Duration(days: i))),
    };
    final pick = pickToday(
      all: all,
      plan: plan,
      reviews: reviews,
      seen: {for (var i = 0; i < 6; i++) 'A$i': false},
      today: today,
      pro: false,
    );
    expect(pick.all.length, kDailySize);
    expect(pick.reviewIds.length, kReviewReserve);
    expect(pick.newIds.length, kDailySize - kReviewReserve);
  });

  test('範囲を解き終えていても 12 問そろう', () {
    final all = _questions();
    final plan = TestPlan(units: {'A'});
    final pick = pickToday(
      all: all,
      plan: plan,
      reviews: const {},
      seen: {for (final q in all) q.id: true},
      today: today,
      pro: false,
    );
    expect(pick.all.length, kDailySize);
    expect(pick.all.every((id) => id.startsWith('A')), isTrue);
  });

  test('テストまでの見通し：範囲 60 問を 2 週間なら、テスト前に 1 周できる', () {
    final o = outlook(
      all: _questions(),
      plan: TestPlan(
        testDate: today.add(const Duration(days: 14)),
        units: {'A', 'B'},
      ),
      seen: const {},
      today: today,
    );
    expect(o.rangeTotal, 60);
    expect(o.daysLeft, 14);
    expect(o.newPerDay, 5);
    expect(o.finishDate, DateTime(2026, 12, 18)); // 12 日で 60 問
    expect(finishesBeforeTest(o, today.add(const Duration(days: 14))), isTrue);
  });

  test('今日の分は、解いた問題を記録して残りが減る', () async {
    SharedPreferences.setMockInitialValues({});
    final store = StudyStore();
    await store.saveDaily(
      DailySet(
        date: dateKey(today),
        ids: const ['a', 'b'],
        reviewIds: const {},
      ),
    );
    await store.markDailyAnswered('a', true);
    await store.markDailyAnswered('a', true); // 二重に数えない
    var d = (await store.loadDaily())!;
    expect(d.remaining, ['b']);
    expect(d.correct, 1);
    await store.markDailyAnswered('b', false);
    d = (await store.loadDaily())!;
    expect(d.isDone, isTrue);
    expect(d.correct, 1);
  });

  test('猫は正解数と続けた日数で育つ', () {
    expect(
      CatGrowth.from(totalCorrect: 0, bestStreak: 0, currentStreak: 0).name,
      'こねこ',
    );
    // 正解 10 + 2 日 × 5 = 20 → 見習い
    final g = CatGrowth.from(totalCorrect: 10, bestStreak: 2, currentStreak: 2);
    expect(g.name, '見習い');
    expect(g.happy, isTrue);
    expect(g.heart, isFalse);
    final top = CatGrowth.from(
      totalCorrect: 600,
      bestStreak: 9,
      currentStreak: 8,
    );
    expect(top.name, '博士');
    expect(top.isMax, isTrue);
    expect(top.heart, isTrue);
    expect(top.scale, greaterThan(g.scale));
  });
}
