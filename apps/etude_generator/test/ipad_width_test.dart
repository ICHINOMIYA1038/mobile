import 'package:etude_generator/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// iPad では中身を 640 幅に収め、横に間延びさせない。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [Size(1024, 1366), Size(1366, 1024)]) {
    testWidgets('iPad ${size.width.toInt()} 幅で進行表とお題が中央 640 に収まる', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lo = (size.width - 640) / 2;
      final hi = lo + 640;

      void expectInside(Finder f) {
        final r = tester.getRect(f.first);
        expect(r.left, greaterThanOrEqualTo(lo), reason: '$f');
        expect(r.right, lessThanOrEqualTo(hi), reason: '$f');
      }

      await tester.pumpWidget(const EtudeApp());
      await tester.pumpAndSettle();
      expectInside(find.text('今日の稽古'));
      expectInside(find.text('15分'));

      await tester.tap(find.byTooltip('お題を引く'));
      await tester.pumpAndSettle();
      expectInside(find.text('今日のエチュード'));
      await tester.tap(find.text('お題をつくる'));
      await tester.pumpAndSettle();
      expectInside(find.text('関係'));
    });
  }
}
