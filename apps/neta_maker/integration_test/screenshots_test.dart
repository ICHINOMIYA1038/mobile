import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_maker/main.dart';

/// ストア掲載用のスクリーンショットを撮る。
///
///   ./tool/screenshots.sh
///
/// 実行すると screenshots/ に書き出される。
///
/// 撮影方法について: `binding.takeScreenshot()` は使わない。
/// iOS + Impeller ではこの API が実際の描画内容を無視して単色の背景しか返さない
/// 不具合があるうえ、`flutter drive` の拡張ドライバは screenshot をテスト完了後に
/// まとめて回収する仕組みのため、各ショットのタイミングと画面遷移が一致しない
/// （全ショットが最後の画面になる）。そこで、シミュレータの tmp
/// ディレクトリ（ホストからも同じパスで見える）にマーカーファイルを置き、
/// `tool/screenshots.sh` 側の常駐プロセスが `xcrun simctl io screenshot` で
/// 実画面をそのタイミングで撮る方式にしている（etude_generatorと同じ方式）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> shoot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();

    final dir = Directory.systemTemp;
    final request = File('${dir.path}/shot_$name.request');
    final done = File('${dir.path}/shot_$name.done');
    if (done.existsSync()) done.deleteSync();
    request.writeAsStringSync('go');

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done.existsSync() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> draw(WidgetTester tester, String kind, String name) async {
    await tester.tap(find.text(kind));
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.byKey(const Key('goButton')));
    // カードの回転と紙吹雪が終わるまで待つ（pumpAndSettle は紙吹雪の Overlay で止まらない）。
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  testWidgets('ストア用スクリーンショット', (tester) async {
    // 1枚目: 最初の画面（名前と、引くものの 4 つ）。
    await tester.pumpWidget(const NetaMakerApp());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'けんた');
    FocusManager.instance.primaryFocus?.unfocus();
    await shoot(tester, '01_home');

    // 2枚目: 二つ名カード。
    await draw(tester, '二つ名カード', 'けんた');
    await shoot(tester, '02_card');
    await back(tester);

    // 3枚目: パーティ診断。
    await tester.tap(find.text('パーティ診断'));
    await tester.tap(find.byKey(const Key('goButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('partyName1')), 'はなこ');
    await tester.enterText(find.byKey(const Key('partyName2')), 'さくら');
    await tester.enterText(find.byKey(const Key('partyName3')), 'こはる');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.tap(find.byKey(const Key('partyGo')));
    await tester.pumpAndSettle();
    await shoot(tester, '03_party');
    await back(tester);
    await back(tester);

    // 4枚目: 前世だけ。
    await draw(tester, '前世だけ', 'はなこ');
    await shoot(tester, '04_result_zensei');
    await back(tester);

    // 5枚目: 脳内だけ。
    await draw(tester, '脳内だけ', 'ゆうき');
    await shoot(tester, '05_result_nounai');
  });
}
