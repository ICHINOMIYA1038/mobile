import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neko_chemistry/data/ad_service.dart';
import 'package:neko_chemistry/data/calc_problems.dart';
import 'package:neko_chemistry/data/progress_repository.dart';
import 'package:neko_chemistry/data/question_repository.dart';
import 'package:neko_chemistry/data/study_store.dart';
import 'package:neko_chemistry/main.dart';
import 'package:neko_chemistry/models/question.dart';

/// 動きを見せる動画（20〜40秒）の素材を、人が触る速さで流す。録画は外から（「DEMO START」で始め、終わったら止める）。
/// 「MARK keep|skip 名前」は編集の目印（skip の区間は動画から切る）。
///   flutter test integration_test/demo_reel_test.dart -d UDID
/// 猫が今日の 12 問で「研究員」から「先生」に育つように、あと 12 ポイントの所まで記録を作っておく。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// 実時間で待つ（猫の動きが続くので pumpAndSettle は終わらない）
  Future<void> wait(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 20).round(); i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  void mark(String kind, String name) {
    // ignore: avoid_print
    print('MARK $kind $name');
  }

  Future<void> tapAt(WidgetTester tester, Finder f, {double before = 0.9, double after = 1.2}) async {
    await tester.ensureVisible(f);
    await wait(tester, before);
    await tester.tap(f);
    await wait(tester, after);
  }

  Future<void> tab(WidgetTester tester, String label, {double before = 0.8, double after = 1.2}) =>
      tapAt(tester, find.descendant(of: find.byType(NavigationBar), matching: find.text(label)), before: before, after: after);

  /// 13 日続けた記録。正解は 223 問（続けた日数 13 × 5 と合わせて 288 ポイント。「先生」は 300）
  Future<void> seedProgress(List<Question> questions) async {
    final repo = ProgressRepository();
    final store = StudyStore();
    await repo.resetAll();
    await store.resetAll();
    await repo.markOnboardingSeen();
    await repo.markAskedNotificationPermission(); // 結果の画面で通知の許可を聞かない
    await store.migrateWeak({});
    const units = {'物質の構成', '物質量', '化学結合', '酸と塩基'};
    final today = DateTime.now();
    await store.savePlan(TestPlan(testDate: DateTime(today.year, today.month, today.day + 5), units: units));
    var correct = 0;
    var k = 0;
    for (var day = 13; day >= 1; day--) {
      final date = today.subtract(Duration(days: day));
      for (var i = 0; i < 20; i++) {
        final q = questions[(k++ * 37) % questions.length];
        final ok = correct < 223 && (i % 6 != 5 || day == 1);
        if (ok) correct++;
        await repo.recordAnswer(questionId: q.id, unit: q.unit, correct: ok, now: date);
        await store.recordAnswer(q.id, ok, now: date);
      }
      await repo.markStudiedToday(now: date);
    }
    await repo.checkMilestones(streak: await repo.loadStreak(), totalCorrect: await repo.loadTotalCorrect());
    await repo.selectAccessory(ProgressRepository.accessoryCrown);
    for (final id in ['p1', 'p2', 'g1', 'c1']) {
      await store.markCalcSolved(id);
    }
  }

  testWidgets('動きの動画', (tester) async {
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
    AdService.disableForTests = true; // 結果の画面の下にテスト広告を出さない
    final questions = await QuestionRepository().loadAll();
    await seedProgress(questions);
    expect(await ProgressRepository().loadTotalCorrect(), 223);

    await tester.pumpWidget(const NekoChemistryApp());
    await wait(tester, 3);
    expect(find.text('今日の 12 問'), findsOneWidget);

    // ホーム（今日の 12 問と育っている猫）
    // ignore: avoid_print
    print('DEMO START');
    await wait(tester, 2.0); // 録画が立ち上がるまで
    mark('keep', 'home');
    await wait(tester, 1.8);

    // 猫の部屋（育つ前: 研究員、「先生」まであと 12）
    await tab(tester, '猫', before: 0.2, after: 2.2);
    await tab(tester, '今日', before: 0.2, after: 1.0);

    // 今日の 12 問: 正解の丸のスタンプ → まちがえて揺れる → 残り → 結果（猫と紙吹雪）
    await tapAt(tester, find.byKey(const ValueKey('start_daily')), before: 0.5, after: 1.0);
    for (var i = 0; i < 12; i++) {
      final fast = i >= 2 && i < 11;
      mark(fast ? 'skip' : 'keep', 'q$i');
      final current = questions.firstWhere((q) => find.text(q.question).evaluate().isNotEmpty);
      // 選択肢は並べ替えて出るので、正しい選択肢の位置は画面から探す
      final answer = current.choices[current.answerIndex];
      var right = 0;
      for (var j = 0; j < current.choices.length; j++) {
        if (find.descendant(of: find.byKey(ValueKey('choice_$j')), matching: find.text(answer)).evaluate().isNotEmpty) right = j;
      }
      final pick = i == 1 ? (right + 1) % current.choices.length : right;
      await tapAt(tester, find.byKey(ValueKey('choice_$pick')), before: fast ? 0.2 : 1.1, after: fast ? 0.5 : 1.8);
      await tapAt(tester, find.text('つぎへ'), before: fast ? 0.1 : 0.4, after: fast ? 0.4 : 0.6);
    }
    mark('keep', 'result');
    expect(find.byKey(const ValueKey('daily_home')), findsOneWidget);
    await wait(tester, 4.0);
    await tapAt(tester, find.byKey(const ValueKey('daily_home')), before: 0.3, after: 1.0);

    // 猫の部屋（育ったあと: 先生）
    await tab(tester, '猫', before: 0.3, after: 3.0);

    // mol の計算トレーナー: 水 36 g は何 mol？を 4 段そろえて解く
    await tab(tester, '計算', before: 0.3, after: 1.0);
    await tapAt(tester, find.text('質量').first, before: 0.5, after: 1.0);
    final p = calcProblemsOf('mass').first;
    await tapAt(tester, find.byKey(ValueKey('rel_${p.relation}')), before: 0.8, after: 0.9);
    await tapAt(tester, find.byKey(ValueKey('sub_${p.substitution}')), before: 0.6, after: 0.9);
    for (final ch in p.answerText.split('')) {
      await tapAt(tester, find.byKey(ValueKey('key_$ch')), before: 0.3, after: 0.2);
    }
    await tapAt(tester, find.byKey(const ValueKey('key_ok')), before: 0.4, after: 0.9);
    await tapAt(tester, find.byKey(ValueKey('unit_${kCalcUnits.indexOf(p.unit)}')), before: 0.6, after: 0.4);
    expect(find.byKey(const ValueKey('calc_next')), findsOneWidget);
    await wait(tester, 2.6);
    mark('end', 'done');
    await wait(tester, 0.5);
    expect(tester.takeException(), isNull);
  });
}
