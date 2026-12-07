// 動きの見本の動画を撮るためのテスト。人が触る速さで、診断の結果（点数が数え上がり、間取り図に弱点の印）→ 物件の比較 → 対策シミュレーター、と進める。
// 「DEMO START」「DEMO END」の間を xcrun simctl io recordVideo で録る。マイクは使わず、seed_data.dart の架空の計測で動かす。広告は読まない。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_shield/data/ad_service.dart';
import 'package:sound_shield/data/app_scope.dart';
import 'package:sound_shield/data/ar_noise_map_service.dart';
import 'package:sound_shield/data/calibration_repository.dart';
import 'package:sound_shield/data/impulse_probe_service.dart';
import 'package:sound_shield/data/inspection_repository.dart';
import 'package:sound_shield/data/sound_meter_service.dart';
import 'package:sound_shield/data/viewing_pack.dart';
import 'package:sound_shield/ui/screens/home_screen.dart';
import 'package:sound_shield/ui/theme.dart';

import 'seed_data.dart';

/// 実時間で待ちながら画面を描き続ける
Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

/// 指で送るくらいの速さで、少しずつ下へ動かす
Future<void> _scroll(WidgetTester tester, {int steps = 20, double by = 30}) async {
  final list = find.byType(Scrollable).last;
  for (var i = 0; i < steps; i++) {
    await tester.drag(list, Offset(0, -by), warnIfMissed: false);
    await _wait(tester, 0.04);
  }
}

Future<void> _tapText(WidgetTester tester, String text, {double before = 0.8, double after = 1.2}) async {
  final f = find.text(text).last;
  await tester.scrollUntilVisible(f, 120, scrollable: find.byType(Scrollable).last);
  await _wait(tester, before);
  await tester.tap(f);
  await _wait(tester, after);
}

Future<void> _back(WidgetTester tester) async {
  await _wait(tester, 0.6);
  await tester.pageBack();
  await _wait(tester, 1.0);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo reel', (tester) async {
    AdService.disableForTests = true;
    SharedPreferences.setMockInitialValues({});
    final repo = InspectionRepository();
    for (final i in seedInspections().reversed) {
      await repo.saveInspection(i);
    }
    for (final r in seedRecords().reversed) {
      await repo.saveRecord(r);
    }
    final services = AppServices(
      soundMeter: SoundMeterService(),
      impulseProbe: ImpulseProbeService(),
      arNoiseMap: ArNoiseMapService(),
      inspections: repo,
      calibration: CalibrationRepository(soundMeter: SoundMeterService()),
      viewingPack: ViewingPack.offline(),
    );
    await services.viewingPack.debugSetOwned(true);

    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    debugPrint('DEMO START');
    await _wait(tester, 1.2);

    // 診断の結果：点数が数え上がり、間取り図の弱点が灯る
    await _tapText(tester, 'サンライズ荻窪 302', after: 4.0);
    await _scroll(tester, steps: 18);
    await _wait(tester, 1.2);

    // 物件の比較（静かな順の札）
    await _tapText(tester, 'ほかの部屋と比べる', after: 3.0);
    await _scroll(tester, steps: 12);
    await _wait(tester, 1.0);
    await _back(tester);

    // 対策シミュレーター（予測の dB と帯域の棒）
    await _tapText(tester, '効く対策を見る', after: 2.5);
    await _scroll(tester, steps: 20);
    await _wait(tester, 1.5);
    debugPrint('DEMO END');
    await _wait(tester, 1.0);
  });
}
