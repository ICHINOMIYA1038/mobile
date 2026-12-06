import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/plan_reminders.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/main.dart';
import 'package:theater_log/screens/plan_screen.dart';
import 'package:theater_log/theme.dart';

import 'test_support.dart';

TheaterPlan _plan(String id, {DateTime? on, int done = 0, int? startedAt, DateTime? applyBy, DateTime? resultAt, DateTime? payBy, String? openAt, String? venue}) => TheaterPlan(
  id: id,
  title: '透明な隣人$id',
  watchOn: on ?? DateTime(2026, 12, 10),
  openAt: openAt,
  showTime: openAt == null ? null : 'matinee',
  venue: venue,
  done: done,
  startedAt: startedAt ?? done,
  applyBy: applyBy,
  resultAt: resultAt,
  payBy: payBy,
  createdAt: DateTime(2026, 11, 1),
);

Widget _scope(TheaterLog log, TheaterPlans plans, Widget child) => AppScope(
  catalog: Catalog(generatedAt: DateTime.utc(2026), categories: const [], plays: const [], venues: const []),
  log: log,
  auth: offlineAuth(),
  sync: offlineSync(offlineAuth(), log),
  plans: plans,
  child: MaterialApp(theme: buildTheme(), home: child),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('予定の保存', () {
    test('予定は記録と別に保存し、前からある記録はそのまま読める', () async {
      // 前の版で保存した記録（予定の項目は無い）
      final old = [
        {'id': 'a', 'title': '前の記録', 'watchedOn': '2026-11-03T00:00:00.000', 'venue': 'ほとり座', 'rating': 4, 'note': 'よかった', 'dirty': false, 'onServer': true},
      ];
      SharedPreferences.setMockInitialValues({'theater_log': jsonEncode(old)});
      final plans = TheaterPlans();
      await plans.load();
      expect(plans.all, isEmpty);
      await plans.upsert(_plan('p', applyBy: DateTime(2026, 12, 1, 23, 59)));

      final log = TheaterLog();
      await log.load();
      expect(log.entries.single.title, '前の記録');
      expect(log.entries.single.note, 'よかった');
      expect(log.entries.single.onServer, isTrue);

      final again = TheaterPlans();
      await again.load();
      expect(again.all.single.title, '透明な隣人p');
      expect(again.all.single.applyBy, DateTime(2026, 12, 1, 23, 59));
    });

    test('壊れた 1 件があっても、ほかの予定は読める', () async {
      SharedPreferences.setMockInitialValues({
        'theater_plans_v1': jsonEncode([
          {'id': 'x'},
          _plan('ok').toJson(),
        ]),
      });
      final plans = TheaterPlans();
      await plans.load();
      expect(plans.all.single.id, 'ok');
    });

    test('印を順に押し、落選で閉じ、押し間違いは戻せる。当選率は当落から追ったものだけ', () async {
      final plans = TheaterPlans();
      await plans.upsert(_plan('a', done: 1));
      await plans.upsert(_plan('b', done: 1));
      await plans.upsert(_plan('c', done: 3)); // 一般で取ったもの。当選率に入れない
      await plans.stamp('a');
      expect(plans.byId('a')!.next, PlanStage.payment);
      await plans.lose('b');
      expect(plans.byId('b')!.lost, isTrue);
      expect(plans.byId('b')!.next, isNull);
      // 落選は下に並ぶ
      expect(plans.active.last.id, 'b');
      expect(plans.lotteryOf(2026), (1, 2));
      await plans.unstamp('b');
      expect(plans.byId('b')!.lost, isFalse);
      await plans.unstamp('a');
      expect(plans.byId('a')!.done, 1);
    });

    test('記録に移した予定は一覧から外れ、記録の形になる', () async {
      final plans = TheaterPlans();
      final p = _plan('a', done: 4, openAt: '18:30', venue: 'ほとり座');
      await plans.upsert(p);
      final entry = p.toEntry('e1');
      expect(entry.title, p.title);
      expect(entry.venue, 'ほとり座');
      expect(entry.watchedOn, DateTime(2026, 12, 10));
      await plans.markRecorded('a', 'e1');
      expect(plans.active, isEmpty);
      expect(plans.byId('a')!.recordId, 'e1');
    });
  });

  group('通知', () {
    final now = DateTime(2026, 12, 1, 8);

    test('申込・当落・入金の期限と、観劇の前日・翌朝', () {
      final p = _plan(
        'a',
        applyBy: DateTime(2026, 12, 3, 23, 59),
        resultAt: DateTime(2026, 12, 5, 18),
        payBy: DateTime(2026, 12, 7, 10), // 朝早い期限は前の日の夜に
        openAt: '13:00',
        venue: 'ほとり座',
      );
      final r = remindersFor([p], now);
      expect(r.map((e) => e.at), [
        DateTime(2026, 12, 3, 9),
        DateTime(2026, 12, 5, 18),
        DateTime(2026, 12, 6, 20),
        DateTime(2026, 12, 9, 20),
        DateTime(2026, 12, 11, 9),
      ]);
      expect(r[0].body, contains('申込は今日 23:59 まで'));
      expect(r[2].body, contains('入金は明日 10:00 まで'));
      expect(r[3].body, contains('13:00 開演、ほとり座'));
      expect(r.last.payload, 'pon:a');
      expect(r.map((e) => e.id).toSet().length, 5);
    });

    test('済んだ段・落選・記録済み・過ぎた時刻は知らせない', () {
      final paid = _plan('a', done: 3, applyBy: DateTime(2026, 12, 3), payBy: DateTime(2026, 12, 7, 23));
      expect(remindersFor([paid], now).map((e) => e.at), [DateTime(2026, 12, 9, 20), DateTime(2026, 12, 11, 9)]);
      final lost = _plan('b', done: 1).copyWith(lost: true);
      expect(remindersFor([lost], now), isEmpty);
      final recorded = _plan('c').copyWith(recordId: 'e');
      expect(remindersFor([recorded], now), isEmpty);
      expect(remindersFor([_plan('d', on: DateTime(2026, 11, 29))], now), isEmpty);
      expect(remindersFor([_plan('e', on: DateTime(2026, 11, 30))], now).single.payload, 'pon:e');
    });

    test('予約は近いものから $maxReminders 件まで', () {
      final many = [for (var i = 0; i < 40; i++) _plan('$i', on: DateTime(2027, 1, 1).add(Duration(days: i)))];
      final r = remindersFor(many, now);
      expect(r.length, maxReminders);
      expect(r.first.at.isBefore(r.last.at), isTrue);
    });
  });

  group('予定の画面', () {
    testWidgets('4 つのタブ', (tester) async {
      final log = TheaterLog();
      await tester.pumpWidget(_scope(log, TheaterPlans(), const Shell()));
      await tester.pump();
      for (final t in ['半券帳', '予定', 'まとめ', 'みんな']) {
        expect(find.text(t), findsWidgets);
      }
      await tester.tap(find.text('予定').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-first')), findsOneWidget);
    });

    testWidgets('予定を足すと半券が弾んで出る', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final plans = TheaterPlans();
      await tester.pumpWidget(_scope(TheaterLog(), plans, const PlanScreen()));
      await tester.tap(find.byKey(const Key('plan-first')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('plan-save'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('plan-title')), '透明な隣人');
      await tester.tap(find.byKey(const Key('plan-day')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-done-1')));
      await tester.pump();
      // 申込済みなら、申込の締切は聞かない
      expect(find.byKey(const Key('plan-apply-by')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('plan-save')));
      await tester.tap(find.byKey(const Key('plan-save')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(plans.active.single.title, '透明な隣人');
      expect(plans.active.single.done, 1);
      expect(find.byType(PlanCard), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('押印欄に印を押し、当落は当選と落選を選べる', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final plans = TheaterPlans();
      await plans.upsert(_plan('a', on: DateTime.now().add(const Duration(days: 20)), done: 1, payBy: DateTime.now().add(const Duration(days: 5))));
      await tester.pumpWidget(_scope(TheaterLog(), plans, const PlanScreen()));
      expect(find.byKey(const Key('plan-stamped-apply')), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-won')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-stamped-lottery')), findsOneWidget);
      expect(find.text('入金した'), findsOneWidget);
      expect(find.textContaining('入金 '), findsOneWidget);
      // 押し間違いは、最後の印を押すと戻る
      await tester.tap(find.byKey(const Key('plan-seal-lottery')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-stamped-lottery')), findsNothing);
      await tester.tap(find.byKey(const Key('plan-lost')));
      await tester.pumpAndSettle();
      expect(plans.byId('a')!.lost, isTrue);
      expect(find.text('落選'), findsWidgets);
      expect(find.byKey(const Key('plan-remove')), findsOneWidget);
    });

    testWidgets('観劇の日が来たら、1 回押すだけで記録になりハンコの画面へ', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final plans = TheaterPlans();
      final log = TheaterLog();
      await plans.upsert(_plan('a', on: DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 1)), done: 4, venue: 'ほとり座'));
      await tester.pumpWidget(_scope(log, plans, const PlanScreen()));
      await tester.tap(find.byKey(const Key('plan-pon')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(log.entries.single.title, '透明な隣人a');
      expect(log.entries.single.venue, 'ほとり座');
      expect(plans.active, isEmpty);
      expect(find.byKey(const Key('stamped-count')), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('通知から開いたときの確かめから記録へ', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final plans = TheaterPlans();
      final log = TheaterLog();
      final p = _plan('a', on: DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 1)), done: 4);
      await plans.upsert(p);
      await tester.pumpWidget(_scope(log, plans, Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => PonPlanSheet.open(c, p), child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-pon-sheet')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(log.entries.single.title, '透明な隣人a');
      expect(plans.byId('a')!.recordId, log.entries.single.id);
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
