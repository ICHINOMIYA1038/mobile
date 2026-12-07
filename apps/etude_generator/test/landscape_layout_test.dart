// iPad の横向きで、稽古の流れをひととおり回してもはみ出さないか（2026-12-07 の操作性の確かめ）。
// シミュレーターは外から回転できないので、ここで横長の画面を作って確かめる。
//
// 画面を絵で見たいときは、書き出す先を渡す（日本語はこの Mac の書体で描く）:
//   flutter test test/landscape_layout_test.dart --dart-define=SHOTS_DIR=/path/to/dir
import 'dart:io';
import 'dart:ui' as ui;

import 'package:etude_generator/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotsDir = String.fromEnvironment('SHOTS_DIR');

Future<void> _loadSystemFont() async {
  const path = '/System/Library/Fonts/Hiragino Sans GB.ttc';
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  for (final family in [
    'Roboto',
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    '.SF UI Text',
    '.SF UI Display',
  ]) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
}

void main() {
  setUpAll(() async {
    if (_shotsDir.isNotEmpty) await _loadSystemFont();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (name, size, scale) in [
    ('ipad_land', const Size(1376, 1032), 1.0),
    ('se_large', const Size(375, 667), 1.35),
  ]) {
    testWidgets('$name で稽古の流れを回してもはみ出さない', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      var n = 0;
      Future<void> shot(String what) async {
        await tester.pump(const Duration(milliseconds: 600));
        final error = tester.takeException();
        if (error != null) fail('$what の画面で: $error');
        if (_shotsDir.isEmpty) return;
        n++;
        await tester.runAsync(() async {
          final image = await captureImage(
            tester.element(find.byType(Navigator).first),
          );
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$_shotsDir/${name}_${n.toString().padLeft(2, '0')}_$what.png',
          ).writeAsBytesSync(data!.buffer.asUint8List());
        });
      }

      Future<void> tap(String text) async {
        // 下のほうのボタンは送るまで作られないことがある（ListView）。
        if (find.text(text).evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            find.text(text),
            200,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await tester.ensureVisible(find.text(text).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(const EtudeApp());
      await tester.pumpAndSettle();
      await shot('plan');
      await tap('エチュード A組');
      await shot('edit_sheet');
      await tester.tapAt(const Offset(20, 60));
      await tester.pumpAndSettle();
      await tap('始める：名前回し');
      await shot('warmup');
      await tap('済んだ：次へ');
      await tap('始める：ワンワード・ストーリー');
      await tap('済んだ：次へ');
      await tap('次へ：A組のお題を引く');
      await tap('＋ 縛りをもう 1 枚');
      await tap('＋ 縛りをもう 1 枚');
      await shot('ties');
      await tap('役を配る');
      if (find.text('わかりました').evaluate().isNotEmpty) await tap('わかりました');
      for (var i = 0; i < 4; i++) {
        final draw = find.textContaining('の役を引く');
        if (draw.evaluate().isEmpty) break;
        await tester.tap(draw);
        await tester.pumpAndSettle();
        if (i == 0) await shot('role');
        await tap(find.text('次の人へ').evaluate().isNotEmpty ? '次の人へ' : '配役完了');
      }
      await shot('ready');
      await tap('公演モードで始める');
      await shot('show_closed');
      await tester.tap(find.text('幕を開けてスタート'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await shot('show_running');
      await tester.pump(const Duration(minutes: 11));
      await tester.pump(const Duration(seconds: 2));
      await tap('種明かし');
      await shot('reflection');
      await tap('進行表に戻る');
      await tap('次へ：B組のお題を引く');
      await tap('役を配る');
      for (var i = 0; i < 4; i++) {
        final draw = find.textContaining('の役を引く');
        if (draw.evaluate().isEmpty) break;
        await tester.tap(draw);
        await tester.pumpAndSettle();
        await tap(find.text('次の人へ').evaluate().isNotEmpty ? '次の人へ' : '配役完了');
      }
      await tester.ensureVisible(find.text('エチュードを始める'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('エチュードを始める'));
      await tester.pump(const Duration(seconds: 1));
      await shot('performance');
      await tester.tap(find.text('終了する'));
      await tester.pumpAndSettle();
      await tap('進行表に戻る');
      await tester.tap(find.byTooltip('お題を引く'));
      await tester.pumpAndSettle();
      await tap('お題をつくる');
      await shot('generator');
      expect(tester.takeException(), isNull);
      if (name == 'se_large') {
        // 題名が細切れにならないよう、ボタンは題名の上に回る。
        final share = tester.getRect(find.byTooltip('共有'));
        final card = find.ancestor(
          of: find.byTooltip('共有'),
          matching: find.byType(LayoutBuilder),
        );
        final title = find.descendant(
          of: card.first,
          matching: find.byWidgetPredicate(
            (w) => w is Text && w.style?.fontSize == 24,
          ),
        );
        expect(tester.getRect(title).top, greaterThan(share.bottom));
      }
    });
  }
}
