import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:neko_chemistry/data/purchase_repository.dart';
import 'package:neko_chemistry/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoStoreIap implements InAppPurchase {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// iPad では中身を 640 幅に収め、横に間延びさせない。
void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({'onboarding_seen_v1': true}),
  );
  tearDown(() => rootBundle.clear());

  for (final size in const [Size(1024, 1366), Size(1366, 1024)]) {
    testWidgets('iPad ${size.width.toInt()} 幅で今日と範囲の画面が中央 640 に収まる', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lo = (size.width - 640) / 2;

      Future<void> expectInside(Finder f) async {
        for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        final r = tester.getRect(f.first);
        expect(r.left, greaterThanOrEqualTo(lo), reason: '$f');
        expect(r.right, lessThanOrEqualTo(lo + 640), reason: '$f');
      }

      await tester.pumpWidget(
        NekoChemistryApp(
          purchases: PurchaseRepository(iap: _NoStoreIap())..init(),
        ),
      );
      await tester.pump();
      await expectInside(find.text('今日の 12 問'));

      await tester.tap(find.widgetWithText(NavigationDestination, '範囲'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await expectInside(find.byKey(const ValueKey('test_date_row')));
    });
  }
}
