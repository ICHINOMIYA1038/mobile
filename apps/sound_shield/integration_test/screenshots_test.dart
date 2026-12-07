import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_shield/data/app_scope.dart';
import 'package:sound_shield/data/ar_noise_map_service.dart';
import 'package:sound_shield/data/impulse_probe_service.dart';
import 'package:sound_shield/data/calibration_repository.dart';
import 'package:sound_shield/data/inspection_repository.dart';
import 'package:sound_shield/data/sound_meter_service.dart';
import 'package:sound_shield/data/viewing_pack.dart';
import 'package:sound_shield/logic/inspection_pdf.dart';
import 'package:sound_shield/ui/screens/home_screen.dart';
import 'package:sound_shield/ui/screens/result_screen.dart';
import 'package:sound_shield/ui/theme.dart';

import 'seed_data.dart';

/// ストア掲載用のスクリーンショットを撮る。
///
///   ./tool/screenshots.sh
///
/// 実行すると screenshots/ に書き出される。
///
/// 撮影方法について: 他アプリ(neta_gacha等)と同じ、シミュレータのtmpディレクトリに
/// マーカーファイルを置き、tool/screenshots.sh側の常駐プロセスが
/// `xcrun simctl io screenshot` で実画面をそのタイミングで撮る方式。
///
/// シミュレータではマイク入力・ARが使えないため、SoundMeterService の
/// MethodChannel をモックし、内見診断・対策記録は SharedPreferences に
/// ダミーデータ(seed_data.dart)を流し込んでから画面を開く。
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

  testWidgets('ストア用スクリーンショット', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(meterMethodChannel, (call) async {
      switch (call.method) {
        case 'checkAndRequestPermission':
          return true;
        case 'startMeasurement':
          await Future<void>.delayed(const Duration(milliseconds: 800));
          return seedMeterResultMap();
        case 'finishMeasurement':
        case 'cancelMeasurement':
          return null;
      }
      return null;
    });
    messenger.setMockStreamHandler(
      meterEventChannel,
      MockStreamHandler.inline(
        onListen: (arguments, events) => events.success({'overallDb': 63.0}),
      ),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(meterMethodChannel, null);
      messenger.setMockStreamHandler(meterEventChannel, null);
    });

    // ダミーの診断・記録を保存してから起動する。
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
    // 比較の画面を全件で撮るため、内見パックありにする。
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

    // 並びは docs/store-listing.md の「スクリーンショット 1〜3 枚目」に合わせる
    // (4.3(a) のあと: 1 枚目は間取り図と点数、メーターは最後に 1 枚だけ)。

    // 1枚目: 内見診断の結果(点と、間取り図の上の弱点の印)。
    await tester.scrollUntilVisible(
      find.text('サンライズ荻窪 302'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('サンライズ荻窪 302'));
    await tester.pumpAndSettle();
    await shoot(tester, '01_inspection_result');

    // 2枚目: 物件の比較(チラシ型の札、静かな順)。
    await tester.scrollUntilVisible(
      find.text('ほかの部屋と比べる'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('ほかの部屋と比べる'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ほかの部屋と比べる'));
    await tester.pumpAndSettle();
    await shoot(tester, '02_compare');

    // 3枚目: 内見レポート(書き出す PDF の 1 ページ目)。
    // 実機では共有シートで渡す。シミュレーターでは共有シートの中身を撮れないため、
    // アプリが作る PDF をそのまま画像にして画面に出して撮る。
    final pdf = await InspectionPdf.build(repo.inspections);
    final page = await Printing.raster(pdf, pages: const [0], dpi: 200).first;
    final png = await page.toPng();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          backgroundColor: const Color(0xFFDAD5CB),
          appBar: AppBar(title: const Text('内見レポート')),
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ColoredBox(
                    color: Colors.white,
                    child: Image.memory(png),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shoot(tester, '03_report');
    nav.pop();
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 4枚目: 対策シミュレーター(予測ΔdB・費用・効かない理由)。
    await tester.scrollUntilVisible(
      find.text('効く対策を見る'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('効く対策を見る'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('効く対策を見る'));
    await tester.pumpAndSettle();
    await shoot(tester, '04_simulator');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 5枚目: 対策の効果検証(Before/After)。
    await tester.scrollUntilVisible(
      find.text('対策の効果を確かめる'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('対策の効果を確かめる'));
    await tester.pumpAndSettle();
    await shoot(tester, '05_before_after');

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 6枚目(最後に 1 枚だけ): 騒音計の結果(音の種類・周波数帯・時間推移)。
    // チャネルのモックでは計測画面から結果へ進まないため、同じ結果を結果の画面で開く。
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(result: seedMeterResult),
      ),
    );
    await tester.pumpAndSettle();
    await shoot(tester, '06_meter_result');
  });
}
