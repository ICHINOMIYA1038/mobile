// 操作性の確かめ（2026-12-07）の案のうち、オーナーが採ったもの
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/plan_notifications.dart';
import 'package:theater_log/screens/plan_screen.dart';
import 'package:theater_log/screens/stamp_book_screen.dart';
import 'package:theater_log/screens/summary_screen.dart';
import 'package:theater_log/theme.dart';

import 'test_support.dart';

Widget _scope(TheaterLog log, TheaterPlans plans, Widget child, {List<Venue> venues = const []}) => AppScope(
  catalog: Catalog(generatedAt: DateTime.utc(2026), categories: const [], plays: const [], venues: venues),
  log: log,
  auth: offlineAuth(),
  sync: offlineSync(offlineAuth(), log),
  plans: plans,
  child: MaterialApp(theme: buildTheme(), home: Scaffold(body: child)),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => PlanNotifications.instance.denied.value = false);

  for (final scale in [1.0, 1.35]) {
    testWidgets('まとめの 1 画面目に劇場スタンプへの入口があり、押すとスタンプの所まで送る（SE @$scale）', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final log = TheaterLog();
      await log.upsert(TheaterLogEntry(id: 'a', title: '舞台a', watchedOn: DateTime(DateTime.now().year, 1, 3), venue: '下北沢ほとり座'));
      await tester.pumpWidget(_scope(log, TheaterPlans(), const SummaryScreen(), venues: [Venue(1, '下北沢ほとり座', '東京都')]));
      await tester.pumpAndSettle();

      final entry = find.byKey(const Key('summary-to-stamps'));
      expect(entry, findsOneWidget);
      expect(tester.getRect(entry).bottom, lessThanOrEqualTo(667), reason: '1 画面目に見えている');
      expect(find.textContaining('劇場スタンプ', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(entry);
      await tester.pumpAndSettle();
      final book = find.byType(StampBookSection);
      expect(book, findsOneWidget);
      final top = tester.getRect(book).top;
      expect(top, inInclusiveRange(-1, 667 / 2), reason: 'スタンプの見出しが画面の上の方に来る');
    });
  }

  testWidgets('落選を押すと「落選として当選率に残します」と出て、「予定から外す」は枠のあるボタン', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final plans = TheaterPlans();
    await plans.upsert(TheaterPlan(id: 'a', title: 'ふたりの終電', watchOn: DateTime.now().add(const Duration(days: 20)), done: 1, createdAt: DateTime.now()));
    await tester.pumpWidget(_scope(TheaterLog(), plans, const PlanScreen()));
    expect(find.byKey(const Key('plan-lost-note')), findsNothing);
    await tester.tap(find.byKey(const Key('plan-lost')));
    await tester.pumpAndSettle();
    expect(find.text('落選として当選率に残します'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '予定から外す'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('plan-remove'))).height, greaterThanOrEqualTo(38));
  });

  testWidgets('通知が切れている人にだけ、予定のタブで「通知が切れています」と設定への入口を出す', (tester) async {
    await tester.pumpWidget(_scope(TheaterLog(), TheaterPlans(), const PlanScreen()));
    await tester.pump();
    expect(find.byKey(const Key('plan-notify-off')), findsNothing);
    PlanNotifications.instance.denied.value = true;
    await tester.pump();
    expect(find.text('通知が切れています'), findsOneWidget);
    expect(find.text('設定を開く'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('plan-notify-off'))).height, greaterThanOrEqualTo(48));
    PlanNotifications.instance.denied.value = false;
    await tester.pump();
    expect(find.byKey(const Key('plan-notify-off')), findsNothing);
  });
}
