import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neko_chemistry/data/calc_problems.dart';
import 'package:neko_chemistry/data/progress_repository.dart';
import 'package:neko_chemistry/data/question_repository.dart';
import 'package:neko_chemistry/data/study_store.dart';
import 'package:neko_chemistry/main.dart';

/// ストア掲載用のスクリーンショットを撮る。
///
///   ./tool/screenshots.sh
///
/// 撮影方式（マーカーファイル → simctl io screenshot）は neta_gacha の
/// integration_test/screenshots_test.dart と同じ。理由はそちらのコメント参照。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 猫の周回アニメーションが無限に続くので pumpAndSettle は終わらない。
  // 決まった時間だけ描画を進める。
  Future<void> settle(WidgetTester tester, [int ms = 1500]) async {
    for (var t = 0; t < ms; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    await settle(tester);

    final dir = Directory.systemTemp;
    final request = File('${dir.path}/shot_$name.request');
    final done = File('${dir.path}/shot_$name.done');
    if (done.existsSync()) done.deleteSync();
    request.writeAsStringSync('go');

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done.existsSync() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  /// 2週間ほど続けて解いた状態にする。ホームの「今日の 12 問」（苦手の戻りと範囲の進み）、
  /// 猫の部屋の育ち具合（正解数と連続日数が条件）を見せるため。
  /// テストは 5 日後、範囲は化学基礎の 4 単元。
  Future<void> seedProgress() async {
    final repo = ProgressRepository();
    final store = StudyStore();
    await repo.resetAll();
    await store.resetAll();
    await repo.markOnboardingSeen();
    // 前の版の「苦手」の移し替えは済んだことにし、出し直しは下の記録だけで決める。
    await store.migrateWeak({});
    const units = {'物質の構成', '物質量', '化学結合', '酸と塩基'};
    final today = DateTime.now();
    await store.savePlan(
      TestPlan(
        testDate: DateTime(today.year, today.month, today.day + 5),
        units: units,
      ),
    );
    final questions = await QuestionRepository().loadAll();
    final inRange = questions.where((q) => units.contains(q.unit)).toList();
    final random = Random(7);
    for (var day = 13; day >= 1; day--) {
      final date = today.subtract(Duration(days: day));
      for (var i = 0; i < 12; i++) {
        // 範囲の問題を多めに解いた記録にする（範囲の進みのバーが動くように）。
        final pool = random.nextDouble() < 0.6 ? inRange : questions;
        final q = pool[random.nextInt(pool.length)];
        final correct = random.nextDouble() < 0.78;
        await repo.recordAnswer(
          questionId: q.id,
          unit: q.unit,
          correct: correct,
          now: date,
        );
        await store.recordAnswer(q.id, correct, now: date);
      }
      await repo.markStudiedToday(now: date);
    }
    final streak = await repo.loadStreak();
    await repo.checkMilestones(
      streak: streak,
      totalCorrect: await repo.loadTotalCorrect(),
    );
    await repo.selectAccessory(ProgressRepository.accessoryCrown);
    // 計算トレーナーの「質量」は 1 問目から見せる。ほかの分野は少し進めておく。
    for (final id in ['p1', 'p2', 'g1', 'c1']) {
      await store.markCalcSolved(id);
    }
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tap(tester, find.byKey(ValueKey(key)));
  }

  testWidgets('ストア用スクリーンショット', (tester) async {
    await seedProgress();
    final questions = await QuestionRepository().loadAll();

    // 1枚目: 今日の 12 問（テストまでの日数・苦手の戻り・範囲の進み）。
    await tester.pumpWidget(const NekoChemistryApp());
    await settle(tester, 3000);
    expect(find.text('今日の 12 問'), findsOneWidget);
    await shoot(tester, '01_today');

    // 2枚目: 計算トレーナー。水 36 g は何 mol？を 4 段そろえて解いたところ。
    await tab(tester, '計算');
    await tap(tester, find.text('質量').first);
    final p = calcProblemsOf('mass').first;
    await tapKey(tester, 'rel_${p.relation}');
    await tapKey(tester, 'sub_${p.substitution}');
    for (final ch in p.answerText.split('')) {
      await tapKey(tester, 'key_$ch');
    }
    await tapKey(tester, 'key_ok');
    await tapKey(tester, 'unit_${kCalcUnits.indexOf(p.unit)}');
    expect(find.byKey(const ValueKey('calc_next')), findsOneWidget);
    await settle(tester, 2500); // 紙吹雪が落ちきるまで待つ
    await shoot(tester, '02_calc');
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);

    // 3枚目: 猫の部屋（育った猫と部屋の物）。
    await tab(tester, '猫');
    expect(find.byKey(const ValueKey('cat_stage')), findsOneWidget);
    await shoot(tester, '03_cat_room');

    // 4枚目: 今日の分の 1 問目に正解して、朱の丸が押されたところ。
    await tab(tester, '今日');
    await settle(tester, 2000);
    await tap(tester, find.byKey(const ValueKey('start_daily')));
    final current = questions.firstWhere(
      (q) => find.text(q.question).evaluate().isNotEmpty,
    );
    await tap(tester, find.text(current.answer));
    await shoot(tester, '04_correct');
    // クイズは戻るときに確かめのダイアログが出るので、Navigator から直接閉じる。
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);

    // 5枚目: テストの日と範囲。
    await tab(tester, '範囲');
    await shoot(tester, '05_range');
  });
}
