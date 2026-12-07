import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// iPad では中身を 640 幅に収め、横に間延びさせない。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [Size(1024, 1366), Size(1366, 1024)]) {
    testWidgets('iPad ${size.width.toInt()} 幅で入力とカードの画面が中央 640 に収まる', (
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

      await tester.pumpWidget(const NetaMakerApp());
      await tester.pump(const Duration(milliseconds: 900));
      expectInside(find.byType(TextField));
      expectInside(find.byKey(const Key('goButton')));

      await tester.enterText(find.byType(TextField), 'たろう');
      await tester.tap(find.byKey(const Key('goButton')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 900));
      }
      expectInside(find.text('画像で保存・共有'));
    });
  }
}
