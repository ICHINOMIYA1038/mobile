import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_gacha/data/ad_service.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/models/rarity.dart';
import 'package:neta_gacha/ui/gacha/gacha_fx.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/gacha/neta_card.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/theme.dart';

/// ガチャ演出の動画 4 本が端末で再生でき、最後のコマで札の文字が重なるかを見る。
///
///   flutter test integration_test/gacha_fx_test.dart -d <シミュレーター>
///
/// `--dart-define=SHOTS=1` を付けると、screenshots_test.dart と同じ方式（tmp に置いた
/// 合図のファイルを外の常駐プロセスが `xcrun simctl io screenshot` で撮る）で、
/// 途中と最後のコマを撮る合図を出す。
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  AdService.disableForTests = true;
  const shots = bool.fromEnvironment('SHOTS');

  Future<void> wait(WidgetTester tester, int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pump();
  }

  Future<void> shoot(String name) async {
    if (!shots) return;
    final dir = Directory.systemTemp;
    final done = File('${dir.path}/shot_$name.done');
    if (done.existsSync()) done.deleteSync();
    File('${dir.path}/shot_$name.request').writeAsStringSync('go');
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done.existsSync() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  testWidgets('4 本とも再生され、最後のコマに札の文字が重なる', (tester) async {
    final fx = GachaFxLibrary();
    await fx.preload();
    for (final r in Rarity.values) {
      expect(fx.clipFor(r), isNotNull, reason: '${r.label} の動画が読めない');
    }

    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: SizedBox()),
      ),
    );

    for (final r in Rarity.values) {
      final clip = fx.clipFor(r)!;
      final name = r.name;
      navKey.currentState!.push(
        GachaFxRoute(
          clip: clip,
          withSound: true,
          face: const NetaCardFace(
            sceneLabel: '開始',
            text: '最近いちばん笑ったことは？',
          ),
        ),
      );
      await wait(tester, 1500);
      await shoot('${name}_1_mid');
      final total = clip.spec.duration.inMilliseconds;
      await wait(tester, total - 1500 + 600);
      expect(find.text('最近いちばん笑ったことは？'), findsOneWidget);
      expect(find.byKey(const ValueKey('gacha_fx_end')), findsOneWidget);
      await shoot('${name}_2_end');
      await tester.tapAt(const Offset(200, 120));
      await wait(tester, 500);
      expect(find.byType(GachaFxView), findsNothing);
      await clip.rewind();
    }

    // 途中で押すと最後のコマへ飛ぶ。
    final ssr = fx.clipFor(Rarity.ssr)!;
    navKey.currentState!.push(
      GachaFxRoute(
        clip: ssr,
        withSound: true,
        face: const NetaCardFace(sceneLabel: '開始', text: '飛ばしたときの札'),
      ),
    );
    await wait(tester, 900);
    await tester.tapAt(const Offset(200, 120));
    await wait(tester, 400);
    expect(find.text('飛ばしたときの札'), findsOneWidget);
    await shoot('ssr_3_skip');
    await tester.tapAt(const Offset(200, 120));
    await wait(tester, 500);
    await fx.dispose();
  });

  testWidgets('ガチャ画面でノブを回すと動画が流れ、閉じると札が出る', (tester) async {
    final controller = GachaController();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: GachaScreen(controller: controller),
      ),
    );
    await controller.load();
    await wait(tester, 2500); // 動画の先読み
    await tester.tap(find.byType(GachaStage));
    await wait(tester, 700);
    expect(find.byType(GachaFxView), findsOneWidget);
    await wait(tester, 600);
    await tester.tapAt(const Offset(200, 120)); // 飛ばす
    await wait(tester, 500);
    await shoot('screen_1_fx');
    await tester.tapAt(const Offset(200, 120)); // 閉じる
    await wait(tester, 1200);
    expect(find.byType(GachaFxView), findsNothing);
    expect(find.byType(NetaCard), findsOneWidget);
    await shoot('screen_2_card');
    await tester.pumpWidget(const SizedBox());
  });
}
