import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/data/purchase_repository.dart';
import 'package:neta_maker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('広告を消す買い切りを売っていない間は、入口を出さず広告は消さない', (tester) async {
    // 定数を true にしても、売っていないときの動きを確かめられるようにする
    debugPurchasesEnabled = false;
    addTearDown(() => debugPurchasesEnabled = null);
    phone(tester);
    final purchases = PurchaseRepository();
    await purchases.init();
    expect(purchases.adsRemoved, isFalse);
    await tester.pumpWidget(NetaMakerApp(purchases: purchases));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byTooltip('広告を消す'), findsNothing);
    expect(find.text('広告を消す'), findsNothing);
  });

  group('広告を消す買い切りを売るとき（kPurchasesEnabled = true）', () {
    setUp(() => debugPurchasesEnabled = true);
    tearDown(() => debugPurchasesEnabled = null);

    testWidgets('ホームに入口があり、ストアにつながらなくても案内のシートが開く', (tester) async {
      phone(tester);
      await tester.pumpWidget(NetaMakerApp(purchases: PurchaseRepository()));
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byTooltip('広告を消す'), findsOneWidget);
      await tester.tap(find.byTooltip('広告を消す'));
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('購入を復元'), findsOneWidget);
    });

    testWidgets('購入済みなら入口を出さない', (tester) async {
      phone(tester);
      final purchases = PurchaseRepository();
      await purchases.debugSetAdsRemoved(true);
      await tester.pumpWidget(NetaMakerApp(purchases: purchases));
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byTooltip('広告を消す'), findsNothing);
    });
  });
}
