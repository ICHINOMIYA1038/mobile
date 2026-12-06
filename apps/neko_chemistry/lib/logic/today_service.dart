import '../data/progress_repository.dart';
import '../data/question_repository.dart';
import '../data/study_store.dart';
import '../models/question.dart';
import 'cat_growth.dart';
import 'daily_planner.dart';

/// ホーム（今日）に出すものをまとめて読む。
class TodaySnapshot {
  const TodaySnapshot({
    required this.today,
    required this.plan,
    required this.daily,
    required this.outlook,
    required this.growth,
    required this.streak,
    required this.dueOutsideRange,
  });

  final DateTime today;
  final TestPlan? plan;
  final DailySet daily;
  final PlanOutlook outlook;
  final CatGrowth growth;
  final StreakData streak;

  /// 範囲の外で出し直しの日が来ている問題の数（無料では今日の分に入らない）。
  final int dueOutsideRange;

  int get reviewCount =>
      daily.ids.where((id) => daily.reviewIds.contains(id)).length;
  int get newCount => daily.ids.length - reviewCount;
}

class TodayService {
  TodayService({
    QuestionRepository? questions,
    ProgressRepository? progress,
    StudyStore? store,
  }) : _questions = questions ?? QuestionRepository(),
       _progress = progress ?? ProgressRepository(),
       _store = store ?? StudyStore();

  final QuestionRepository _questions;
  final ProgressRepository _progress;
  final StudyStore _store;

  static List<Question>? _cache;

  Future<List<Question>> allQuestions() async =>
      _cache ??= await _questions.loadAll();

  /// 今日の分を読む。日付が変わっていれば作り直す。
  Future<TodaySnapshot> load({required bool pro, DateTime? now}) async {
    final today = dayOnly(now ?? DateTime.now());
    final all = await allQuestions();
    await _store.migrateWeak(await _progress.loadWeakQuestionIds(), now: today);

    final plan = await _store.loadPlan();
    final reviews = await _store.loadReviews();
    final seen = await _store.loadSeen();

    var daily = await _store.loadDaily();
    if (daily == null || daily.date != dateKey(today)) {
      daily = _newDaily(all, plan, reviews, seen, today, pro);
      await _store.saveDaily(daily);
    }

    final streak = await _progress.loadStreak(now: now);
    final totalCorrect = await _progress.loadTotalCorrect();
    final byId = {for (final q in all) q.id: q};
    final dueOutside = reviews.entries.where((e) {
      final q = byId[e.key];
      return q != null && !e.value.due.isAfter(today) && !inRange(q, plan);
    }).length;

    return TodaySnapshot(
      today: today,
      plan: plan,
      daily: daily,
      outlook: outlook(all: all, plan: plan, seen: seen, today: today),
      growth: CatGrowth.from(
        totalCorrect: totalCorrect,
        bestStreak: streak.best,
        currentStreak: streak.current,
      ),
      streak: streak,
      dueOutsideRange: pro ? 0 : dueOutside,
    );
  }

  DailySet _newDaily(
    List<Question> all,
    TestPlan? plan,
    Map<String, ReviewCard> reviews,
    Map<String, bool> seen,
    DateTime today,
    bool pro, {
    Set<String> exclude = const {},
    int extraRounds = 0,
  }) {
    final pick = pickToday(
      all: all,
      plan: plan,
      reviews: reviews,
      seen: seen,
      today: today,
      pro: pro,
      exclude: exclude,
    );
    return DailySet(
      date: dateKey(today),
      ids: pick.all,
      reviewIds: pick.reviewIds.toSet(),
      extraRounds: extraRounds,
    );
  }

  /// 今日の分を終えたあと、もう 12 問を作る。
  Future<void> addRound({required bool pro, DateTime? now}) async {
    final today = dayOnly(now ?? DateTime.now());
    final all = await allQuestions();
    final old = await _store.loadDaily();
    final next = _newDaily(
      all,
      await _store.loadPlan(),
      await _store.loadReviews(),
      await _store.loadSeen(),
      today,
      pro,
      exclude: {...?old?.ids},
      extraRounds: (old?.extraRounds ?? 0) + 1,
    );
    await _store.saveDaily(next);
  }

  /// 範囲を変えたら、まだ手をつけていない今日の分を作り直す。
  Future<void> savePlan(
    TestPlan plan, {
    required bool pro,
    DateTime? now,
  }) async {
    await _store.savePlan(plan);
    final today = dayOnly(now ?? DateTime.now());
    final old = await _store.loadDaily();
    if (old != null && old.date == dateKey(today) && old.answered.isNotEmpty) {
      return;
    }
    final all = await allQuestions();
    await _store.saveDaily(
      _newDaily(
        all,
        plan,
        await _store.loadReviews(),
        await _store.loadSeen(),
        today,
        pro,
      ),
    );
  }
}
