import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_gacha/data/ad_service.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/models/rarity.dart';
import 'package:neta_gacha/ui/gacha/gacha_fx.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 動きの見本の動画を撮るための流れ（人が触る速さで進める）。
///
///   xcrun simctl io <端末> recordVideo ... を裏で動かしながら
///   flutter test integration_test/demo_reel_test.dart -d <端末>
///
/// 「DEMO START」と出たら録画を始め、「DEMO END」で止める。
/// 場面を選ぶ → ノブで SSR の演出 → 札 → 「話した」 → 回して SR → 配信モードで 1 回。
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  AdService.disableForTests = true;

  Future<void> wait(WidgetTester tester, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await tester.pump();
    }
  }

  Future<void> closeFx(WidgetTester tester) async {
    await tester.tapAt(tester.getCenter(find.byType(GachaFxView)));
    await wait(tester, 1500);
  }

  testWidgets('動きの見本', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('sfx_enabled_v1', false);
    await PurchaseRepository.instance.debugSetAdsRemoved(true);

    // 抽選の目: 1 回目 SSR、2 回目 SR、配信モードの 1 回は R。
    final controller = GachaController(
      situationId: 'opening',
      random: _ScriptedRandom([0, 99, 3, 85, 0, 60]),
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
    await wait(tester, 4000); // 4 本の動画の先読み

    debugPrint('DEMO START');
    await wait(tester, 1500);

    // 場面を選ぶ。
    await tester.tap(find.text('無言になった'));
    await wait(tester, 1300);

    // ノブを回すと SSR の演出。最後のコマで札にネタが重なる。
    await tester.tap(find.byType(GachaStage));
    final ssr = GachaFxSpec.of(Rarity.ssr).duration.inMilliseconds;
    await wait(tester, ssr + 1800);
    await closeFx(tester);
    await wait(tester, 500);

    // 「話した」で印。
    await tester.tap(find.text('話した'));
    await wait(tester, 2200);

    // もう 1 回（SR）。
    await tester.tap(find.text('回す'));
    final sr = GachaFxSpec.of(Rarity.sr).duration.inMilliseconds;
    await wait(tester, sr + 1500);
    await closeFx(tester);
    await wait(tester, 800);

    // 配信モードで 1 回。
    await tester.tap(find.text('配信モード'));
    await wait(tester, 2000);
    await tester.tap(find.text('回す'));
    await wait(tester, 2500);
    debugPrint('DEMO END');
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await wait(tester, 1000);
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
