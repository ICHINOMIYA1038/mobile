import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:neko_chemistry/data/purchase_repository.dart';
import 'package:neko_chemistry/data/study_store.dart';
import 'package:neko_chemistry/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show NoStoreIap;

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// 操作性の確かめ（integration_test/usability_test.dart）で見つけた不具合。
void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({'onboarding_seen_v1': true}),
  );
  tearDown(() => rootBundle.clear());

  testWidgets('範囲で単元を選び、「この範囲で決める」を押さずに今日へ移っても範囲が残る', (tester) async {
    await tester.pumpWidget(
      NekoChemistryApp(purchases: PurchaseRepository(iap: NoStoreIap())),
    );
    await _pumpUntil(tester, find.text('今日の 12 問'));

    await tester.tap(find.widgetWithText(NavigationDestination, '範囲'));
    await tester.pump();
    await _pumpUntil(tester, find.byKey(const ValueKey('unit_物質量')));
    await tester.tap(find.byKey(const ValueKey('unit_物質量')));
    await tester.pump();

    await tester.tap(find.widgetWithText(NavigationDestination, '今日'));
    await tester.pump();
    await _pumpUntil(tester, find.text('物質量'));
    await _settle(tester);

    final plan = await tester.runAsync(() => StudyStore().loadPlan());
    expect(plan?.units, {'物質量'});
    // 今日のタブの範囲のカードにも出ている。
    expect(find.text('物質量'), findsOneWidget);
  });

  testWidgets('答えた直後、猫がボタンへ向かう途中でも「つぎへ」が押せる', (tester) async {
    await tester.pumpWidget(
      NekoChemistryApp(purchases: PurchaseRepository(iap: NoStoreIap())),
    );
    await _pumpUntil(tester, find.byKey(const ValueKey('start_daily')));
    await tester.tap(find.byKey(const ValueKey('start_daily')));
    await tester.pump();
    await _pumpUntil(tester, find.byKey(const ValueKey('choice_0')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('1 / 12'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('choice_0')));
    // 猫がボタンの上へ降りてくる途中（抱きつく前）。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.text('つぎへ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 / 12'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('文字 1.35 倍でも、出題カードの 4 つ目の選択肢が送らずに見える', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      NekoChemistryApp(purchases: PurchaseRepository(iap: NoStoreIap())),
    );
    await _pumpUntil(tester, find.byKey(const ValueKey('start_daily')));
    await tester.tap(find.byKey(const ValueKey('start_daily')));
    await tester.pump();
    await _pumpUntil(tester, find.byKey(const ValueKey('choice_3')));
    await tester.pump(const Duration(milliseconds: 600));
    // カードの中を送らなくても、4 つ目の選択肢がカードの見えている範囲に収まる
    // （画面全体は縦に送れるので、画面に収まるかは問わない）。
    final choice = tester.getRect(find.byKey(const ValueKey('choice_3')));
    final card = tester.getRect(
      find
          .ancestor(
            of: find.byKey(const ValueKey('choice_3')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(choice.bottom, lessThanOrEqualTo(card.bottom));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('小さい画面・文字 1.35 倍でも、初回の「次へ」「はじめる」が送らずに押せる', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375, 667) * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      NekoChemistryApp(purchases: PurchaseRepository(iap: NoStoreIap())),
    );
    await _pumpUntil(tester, find.text('2 週間後'));
    await tester.tap(find.text('2 週間後'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('次へ').hitTestable(), findsOneWidget);
    await tester.tap(find.text('次へ').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('はじめる').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('iPad では出題カードを広げ、「つぎへ」も押せる', (tester) async {
    tester.view.physicalSize = const Size(1032, 1376);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      NekoChemistryApp(purchases: PurchaseRepository(iap: NoStoreIap())),
    );
    await _pumpUntil(tester, find.byKey(const ValueKey('start_daily')));
    await tester.tap(find.byKey(const ValueKey('start_daily')));
    await tester.pump();
    await _pumpUntil(tester, find.byKey(const ValueKey('choice_0')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester.getRect(find.byKey(const ValueKey('choice_0'))).width,
      greaterThan(380),
    );
    await tester.tap(find.byKey(const ValueKey('choice_0')));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('つぎへ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 / 12'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}
