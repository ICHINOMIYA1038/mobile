import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/gacha/neta_card.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// iPad では札とボタンを中央 640 幅に収め、横に間延びさせない。
void main() {
  setUp(() {
    rootBundle.clear();
    SharedPreferences.setMockInitialValues({});
    PurchaseRepository.instance = PurchaseRepository();
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
  });

  for (final size in const [Size(1024, 1366), Size(1366, 1024)]) {
    testWidgets('iPad ${size.width.toInt()} 幅で札と下のボタンが中央 640 に収まる', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lo = (size.width - 640) / 2;

      void expectInside(Finder f) {
        final r = tester.getRect(f.first);
        expect(r.left, greaterThanOrEqualTo(lo), reason: '$f');
        expect(r.right, lessThanOrEqualTo(lo + 640), reason: '$f');
      }

      final controller = GachaController();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: GachaScreen(controller: controller),
        ),
      );
      await tester.runAsync(controller.load);
      await tester.pumpAndSettle();
      expectInside(find.text('ノブをまわす'));

      await tester.tap(find.byType(GachaStage));
      await tester.pump();
      await tester.pump(GachaStage.duration);
      await tester.pump(const Duration(milliseconds: 100));
      expectInside(find.byType(NetaCard));
      expectInside(find.text('話した'));
      await tester.pumpWidget(const SizedBox());
    });
  }
}
