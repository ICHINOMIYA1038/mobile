import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_gacha/data/ad_service.dart';
import 'package:neta_gacha/main.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';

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
/// 実画面をそのタイミングで撮る方式にしている（takken_simple/neta_makerと同じ方式）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // ストア用スクリーンショットに実機/テストの広告(「Test mode」表示など)を
  // 写り込ませないため、AdBannerSlotが常に高さ0になるようにする。
  AdService.disableForTests = true;

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    bool settle = true,
  }) async {
    if (settle) await tester.pumpAndSettle();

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

  // 日本語ロケールでは戻るボタンのツールチップが「戻る」になり、tester.pageBack() が
  // ボタンを見つけられない。画面を直接閉じる。
  Future<void> back(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  }

  testWidgets('ストア用スクリーンショット', (tester) async {
    // 1枚目: ガチャ画面。機械と場面のチップ。
    await tester.pumpWidget(const NetaGachaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('無言になった'));
    await tester.pumpAndSettle();
    await shoot(tester, '01_home');

    // ノブを回す。演出の途中も 1 枚撮る。
    await tester.tap(find.byType(GachaStage));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));
    await shoot(tester, '02_spinning', settle: false);
    await tester.pump(GachaStage.duration);

    // 3枚目: 出た札。「話した」で印。
    await tester.tap(find.text('話した'));
    await tester.pump(const Duration(milliseconds: 900));
    await shoot(tester, '03_result');

    // 4枚目: 配信モード（横長・緑）。
    await tester.tap(find.text('配信モード'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('回す'));
    await tester.pump(const Duration(seconds: 1));
    await shoot(tester, '04_live');
    await back(tester);
    // 縦に戻りきるまで待つ。
    await Future<void>.delayed(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // 5枚目: 設定（広告を消す）。
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();
    await shoot(tester, '05_settings');
  });
}
