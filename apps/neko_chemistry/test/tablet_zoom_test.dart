// iPad で計算トレーナー・周期表・暗記カードを、出題カードと同じく拡大して読みやすくする（2026-12 オーナーが採った案）
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:neko_chemistry/data/calc_problems.dart';
import 'package:neko_chemistry/data/purchase_repository.dart';
import 'package:neko_chemistry/ui/pro.dart';
import 'package:neko_chemistry/ui/screens/calc_screen.dart';
import 'package:neko_chemistry/ui/screens/glossary_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show NoStoreIap;

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _phone = Size(390, 844);
const _ipad = Size(1024, 1366);

Future<double> _questionHeight(WidgetTester tester, Size size) async {
  _size(tester, size);
  await tester.pumpWidget(
    ProScope(
      purchases: PurchaseRepository(iap: NoStoreIap()),
      child: MaterialApp(home: CalcTrainerScreen(category: kCalcCategories[2])),
    ),
  );
  final q = find.byKey(const ValueKey('calc_q_g1'));
  await _pumpUntil(tester, q);
  expect(tester.takeException(), isNull);
  // 拡大のあとの、画面の上での文字の 1 行の高さ
  return tester.getRect(find.byKey(const ValueKey('rel_0'))).height;
}

Future<Rect> _glossaryRect(
  WidgetTester tester,
  Size size,
  String tab,
  Finder target,
) async {
  _size(tester, size);
  await tester.pumpWidget(const MaterialApp(home: GlossaryScreen()));
  await tester.pump();
  await tester.tap(find.text(tab));
  await tester.pumpAndSettle();
  await _pumpUntil(tester, target);
  expect(tester.takeException(), isNull);
  return tester.getRect(target.first);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => rootBundle.clear());

  testWidgets('計算トレーナー：iPad では関係の札がスマホの 1.5 倍以上になり、640 幅に収まる', (tester) async {
    final phone = await _questionHeight(tester, _phone);
    final ipad = await _questionHeight(tester, _ipad);
    expect(ipad / phone, greaterThan(1.5));
    final r = tester.getRect(find.byKey(const ValueKey('rel_0')));
    expect(r.left, greaterThanOrEqualTo((1024 - 640) / 2));
    expect(r.right, lessThanOrEqualTo((1024 + 640) / 2));
    // 1 つ選ぶと次の段へ進める（拡大しても押す所がずれない）
    await tester.tap(find.byKey(const ValueKey('rel_1')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('数を入れよう'), findsOneWidget);
  });

  testWidgets('周期表：iPad では元素のマスがスマホの 1.5 倍以上の高さ', (tester) async {
    final phone = await _glossaryRect(tester, _phone, '元素周期表', find.text('He'));
    final ipad = await _glossaryRect(tester, _ipad, '元素周期表', find.text('He'));
    expect(ipad.height / phone.height, greaterThan(1.5));
  });

  testWidgets('暗記カード：iPad では用語の字がスマホの 1.5 倍以上', (tester) async {
    final phone = await _glossaryRect(
      tester,
      _phone,
      '暗記カード',
      find.text('覚えた'),
    );
    final ipad = await _glossaryRect(tester, _ipad, '暗記カード', find.text('覚えた'));
    expect(ipad.height / phone.height, greaterThan(1.5));
  });
}
