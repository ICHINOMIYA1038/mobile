import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_gacha/data/ad_service.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/data/talked_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/models/prompt.dart';
import 'package:neta_gacha/models/rarity.dart';
import 'package:neta_gacha/ui/gacha/gacha_fx.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ストア掲載用のスクリーンショットを撮る。
///
///   ./tool/screenshots.sh                                     # iPhone
///   ./tool/screenshots.sh "iPad Pro 13-inch (M4)" screenshots_ipad
///
/// 撮影方法について: `binding.takeScreenshot()` は使わない。
/// iOS + Impeller ではこの API が実際の描画内容を無視して単色の背景しか返さない
/// 不具合があるうえ、`flutter drive` の拡張ドライバは screenshot をテスト完了後に
/// まとめて回収する仕組みのため、各ショットのタイミングと画面遷移が一致しない
/// （全ショットが最後の画面になる）。そこで、シミュレータの tmp
/// ディレクトリ（ホストからも同じパスで見える）にマーカーファイルを置き、
/// `tool/screenshots.sh` 側の常駐プロセスが `xcrun simctl io screenshot` で
/// 実画面をそのタイミングで撮る方式にしている（takken_simple/neta_makerと同じ方式）。
///
/// 演出の動画を流すので、フレームは実時間で進める（fullyLive）。
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  // 広告の SDK に触れない。さらに広告除去を買った状態にして、バナーの枠も出さない。
  AdService.disableForTests = true;

  Future<void> wait(WidgetTester tester, int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pump();
  }

  /// [landscape] は横向きの画面。シミュレーターの画像は縦のまま撮れるので、
  /// `tool/screenshots.sh` が撮ったあとに横向きへ回す。
  Future<void> shoot(String name, {bool landscape = false}) async {
    final dir = Directory.systemTemp;
    final request = File('${dir.path}/shot_$name.request');
    final done = File('${dir.path}/shot_$name.done');
    if (done.existsSync()) done.deleteSync();
    request.writeAsStringSync(landscape ? 'landscape' : 'go');

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done.existsSync() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  testWidgets('ストア用スクリーンショット', (tester) async {
    // 前の撮影の記録を消し、効果音は切る（撮影中にオーナーの Mac で鳴らさない）。
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('sfx_enabled_v1', false);
    await PurchaseRepository.instance.debugSetAdsRemoved(true);

    // 「無言になった」のネタを 6 個、今日もう話したことにしておく（メーターが減って見える）。
    final talked = TalkedRepository();
    for (var i = 2; i <= 7; i++) {
      final id = 'silence-${i.toString().padLeft(3, '0')}';
      await talked.mark(
        Prompt(id: id, situationId: 'silence', text: id, tags: const []),
      );
    }

    // 抽選の目を決めておく: 1 回目は候補の先頭のネタを SSR で、配信モードの 1 回は R で。
    final controller = GachaController(
      situationId: 'opening',
      random: _ScriptedRandom([0, 99, 0, 60]),
    );
    await controller.load();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ja')],
        locale: const Locale('ja'),
        theme: buildTheme(Brightness.light),
        home: GachaScreen(controller: controller),
      ),
    );
    // 4 本の動画を読み終えるまで待つ。
    await wait(tester, 4000);

    // 2枚目: 困った場面のチップから「無言になった」を選んだところ。機械が主役。
    await tester.tap(find.text('無言になった'));
    await wait(tester, 800);
    await shoot('02_scenes');

    // 1枚目: ノブを回すと SSR の演出。最後のコマの札にネタが重なる。
    await tester.tap(find.byType(GachaStage));
    final ssr = GachaFxSpec.of(Rarity.ssr).duration.inMilliseconds;
    await wait(tester, ssr + 900);
    expect(find.byKey(const ValueKey('gacha_fx_end')), findsOneWidget);
    await shoot('01_ssr');
    await tester.tapAt(tester.getCenter(find.byType(GachaFxView)));
    await wait(tester, 1800);

    // 4枚目: 「話した」で朱の印。今日の数と残りのメーター。
    await tester.tap(find.text('話した'));
    await wait(tester, 2200);
    await shoot('04_talked');

    // 3枚目: 配信モード（横長・緑の地）で 1 回引いたところ。
    await tester.tap(find.text('配信モード'));
    await wait(tester, 2500);
    await tester.tap(find.text('回す'));
    await wait(tester, 1800);
    // iPad は画面分割に対応しているため、向きの指定では回らず縦のまま開く。
    final size = tester.view.physicalSize;
    await shoot('03_live', landscape: size.width > size.height);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await wait(tester, 2000);
  });
}

/// 決めた順に目を返す乱数。使い切ったら普通の乱数に戻る。
class _ScriptedRandom implements Random {
  _ScriptedRandom(this._queue);

  final List<int> _queue;
  final Random _fallback = Random(7);

  @override
  int nextInt(int max) => _queue.isEmpty
      ? _fallback.nextInt(max)
      : min(_queue.removeAt(0), max - 1);

  @override
  double nextDouble() => _fallback.nextDouble();

  @override
  bool nextBool() => _fallback.nextBool();
}
