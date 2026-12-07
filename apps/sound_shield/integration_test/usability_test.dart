// 操作性の確かめ。初めて入れた人（データ空）になって、利用者の仕事を 1 操作ずつ進め、画面を撮る。
// 撮り方は screenshots_test と同じ（tmp にマーカーを置き、外の常駐プロセスが simctl で撮る）。
// マイク・ノックのチャネルは seed_data.dart の架空の計測でモックする。広告は読まない。
//
//   flutter test integration_test/usability_test.dart -d <UDID> --dart-define=DEVICE=pro
//
// 端末の条件（文字を大きく・ダークモード）は 1 回の実行の中で順に変える。キーボードは本物が出る。
// 共有シート（PDF）は閉じられないので、最後の条件の最後に撮る。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_shield/data/ad_service.dart';
import 'package:sound_shield/data/app_scope.dart';
import 'package:sound_shield/data/ar_noise_map_service.dart';
import 'package:sound_shield/data/calibration_repository.dart';
import 'package:sound_shield/data/impulse_probe_service.dart';
import 'package:sound_shield/data/inspection_repository.dart';
import 'package:sound_shield/data/sound_meter_service.dart';
import 'package:sound_shield/data/viewing_pack.dart';
import 'package:sound_shield/logic/inspection_pdf.dart';
import 'package:sound_shield/models/inspection.dart';
import 'package:sound_shield/ui/screens/home_screen.dart';
import 'package:sound_shield/ui/theme.dart';

import 'seed_data.dart';

const _device = String.fromEnvironment('DEVICE', defaultValue: 'pro');
const _only = String.fromEnvironment('VARIANTS', defaultValue: 'large,dark,base');
const _impulseChannel = MethodChannel('jp.pairof.sound_shield/impulse_probe');

/// 実時間で待ちながら画面を描き続ける。
Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(
    Duration(milliseconds: (seconds * 1000).round()),
  );
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

class _Shooter {
  _Shooter(this.variant);
  final String variant;
  String job = '';
  int n = 0;
  int taps = 0;

  void startJob(String name) {
    if (job.isNotEmpty) debugPrint('TAPS $_device/$variant/$job = $taps');
    job = name;
    n = 0;
    taps = 0;
  }

  void endJob() {
    debugPrint('TAPS $_device/$variant/$job = $taps');
    job = '';
  }

  Future<void> shoot(WidgetTester tester, String what, {double settle = 0.6}) async {
    await _wait(tester, settle);
    n++;
    final name =
        '${_device}_${variant}_${job}_${n.toString().padLeft(2, '0')}_$what';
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

  /// 文字で探して押す（見えるところまで送る）。
  Future<void> tapText(
    WidgetTester tester,
    String text, {
    double after = 0.8,
    bool scroll = true,
  }) async {
    final f = find.text(text).last;
    if (scroll &&
        find.text(text).evaluate().isEmpty &&
        find.byType(Scrollable).evaluate().isNotEmpty) {
      for (final delta in [120.0, -120.0]) {
        try {
          await tester.scrollUntilVisible(
            find.text(text),
            delta,
            scrollable: find.byType(Scrollable).last,
            maxScrolls: 40,
          );
          break;
        } catch (e) {
          debugPrint('SCROLL FAIL $text ($delta): $e');
        }
      }
    }
    await tester.ensureVisible(f);
    await _wait(tester, 0.2);
    taps++;
    await tester.tap(f, warnIfMissed: false);
    await _wait(tester, after);
  }

  Future<void> tapFinder(
    WidgetTester tester,
    Finder f, {
    double after = 0.8,
    bool long = false,
  }) async {
    taps++;
    if (long) {
      await tester.longPress(f, warnIfMissed: false);
    } else {
      await tester.tap(f, warnIfMissed: false);
    }
    await _wait(tester, after);
  }

  Future<void> back(WidgetTester tester, {double after = 0.8}) async {
    taps++;
    await tester.pageBack();
    await _wait(tester, after);
  }
}

Future<void> _scrollDown(WidgetTester tester, double by) async {
  await tester.drag(
    find.byType(Scrollable).last,
    Offset(0, -by),
    warnIfMissed: false,
  );
  await _wait(tester, 0.4);
}

/// 20 件以上・長い題名・絵文字の記録。
List<Inspection> _manyInspections() {
  final base = seedInspections();
  final names = [
    'グランドメゾン西荻窪駅前レジデンス 東棟 1203号室（角部屋・南向き）',
    '🏠 実家の近く 2F',
    'ﾃﾗｽﾊｳｽ吉祥寺🌸',
    'A',
    '駅徒歩3分だけど線路沿い🚃🚃🚃 もう一回見に行く？',
  ];
  return [
    for (var i = 0; i < 22; i++)
      () {
        final s = base[i % 3];
        return Inspection(
          id: 'm$i',
          name: i < names.length ? names[i] : '候補 ${i + 1} 号室',
          createdAt: DateTime(2026, 11, 30).subtract(Duration(days: i)),
          layout: RoomLayout.values[i % 3],
          ambient: s.ambient,
          window: i % 4 == 1 ? null : s.window,
          knock: s.knock,
          clap: i % 5 == 2 ? null : s.clap,
          neighbor: s.neighbor,
        );
      }(),
  ];
}

class _Variant {
  const _Variant(this.name, {this.textScale = 1.0, this.dark = false});
  final String name;
  final double textScale;
  final bool dark;
}

const _variants = [
  _Variant('large', textScale: 1.35),
  _Variant('dark', dark: true),
  _Variant('base'),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final enabled = _only.split(',');
  for (final (vi, v) in _variants.indexed) {
    if (!enabled.contains(v.name)) continue;
    final isLast = _variants
        .skip(vi + 1)
        .every((w) => !enabled.contains(w.name));
    testWidgets('usability ${v.name}', (tester) async {
      await _run(tester, v, withShareSheet: isLast);
    });
  }
}

Future<void> _run(
  WidgetTester tester,
  _Variant v, {
  required bool withShareSheet,
}) async {
  AdService.disableForTests = true;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(meterMethodChannel, (call) async {
    switch (call.method) {
      case 'checkAndRequestPermission':
        return true;
      case 'startMeasurement':
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        return seedMeterResultMap();
    }
    return null;
  });
  messenger.setMockStreamHandler(
    meterEventChannel,
    MockStreamHandler.inline(
      onListen: (arguments, events) => events.success({'overallDb': 48.0}),
    ),
  );
  var impulseCount = 0;
  messenger.setMockMethodCallHandler(_impulseChannel, (call) async {
    if (call.method != 'capture') return null;
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    impulseCount++;
    return (impulseCount.isOdd
            ? seedImpulse(centroid: 1500, t20: 0.17)
            : seedImpulse(centroid: 900, t20: 0.2, rt60: 0.6))
        .toJson();
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(meterMethodChannel, null);
    messenger.setMockMethodCallHandler(_impulseChannel, null);
    messenger.setMockStreamHandler(meterEventChannel, null);
  });

  SharedPreferences.setMockInitialValues({});
  final repo = InspectionRepository();
  await repo.load();
  final services = AppServices(
    soundMeter: SoundMeterService(),
    impulseProbe: ImpulseProbeService(),
    arNoiseMap: ArNoiseMapService(),
    inspections: repo,
    calibration: CalibrationRepository(soundMeter: SoundMeterService()),
    viewingPack: ViewingPack.offline(),
  );

  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: v.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(v.textScale)),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    ),
  );
  await _wait(tester, 1.0);
  final s = _Shooter(v.name);

  // ── 仕事 1: 初めての内見診断を最後まで ──
  s.startJob('j1first');
  await s.shoot(tester, 'home_empty');
  await s.tapText(tester, '診断をはじめる');
  await s.shoot(tester, 'name_page');
  // 小さい画面では名前の欄が下に隠れている。
  await tester.scrollUntilVisible(
    find.byType(TextField),
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await _wait(tester, 0.4);
  if (v.name == 'base') {
    // 名前の欄を押した状態(シミュレーターでも画面のキーボードが出る)。
    await tester.tap(find.byType(TextField));
    await _wait(tester, 1.2);
    await s.shoot(tester, 'name_keyboard');
    FocusManager.instance.primaryFocus?.unfocus();
    await _wait(tester, 0.8);
  }
  s.taps++;
  await tester.enterText(find.byType(TextField), '駅近 2階');
  FocusManager.instance.primaryFocus?.unfocus();
  await _wait(tester, 0.8);
  // 型の選択は名前の欄より上。いちばん上まで戻してから押す。
  await tester.drag(find.byType(Scrollable).last, const Offset(0, 1200));
  await _wait(tester, 0.6);
  await s.tapText(tester, 'ワンルーム', scroll: false);
  await s.shoot(tester, 'name_filled_oneroom');
  await s.tapText(tester, '診断をはじめる', scroll: false);
  await s.shoot(tester, 'step1');
  await s.tapText(tester, '計測を開始', after: 0.9, scroll: false);
  await s.shoot(tester, 'measuring', settle: 0.1);
  await _wait(tester, 2.0);
  await s.shoot(tester, 'step2');
  await s.tapText(tester, '計測を開始', after: 3.0, scroll: false);
  await s.shoot(tester, 'step3_knock');
  await s.tapText(tester, '待機して叩く', after: 0.6, scroll: false);
  await s.shoot(tester, 'knock_waiting', settle: 0.1);
  await _wait(tester, 1.6);
  await s.shoot(tester, 'step4_clap', settle: 0.2);
  await s.tapText(tester, '待機して叩く', after: 2.6, scroll: false);
  await s.shoot(tester, 'step5_neighbor');
  await s.tapText(tester, '計測を開始', after: 3.0, scroll: false);
  await s.shoot(tester, 'result_top', settle: 2.5);
  await _scrollDown(tester, 400);
  await s.shoot(tester, 'result_mid');
  await _scrollDown(tester, 600);
  await s.shoot(tester, 'result_bottom');
  await s.back(tester);
  await s.shoot(tester, 'home_one_saved');
  s.endJob();

  // ── 仕事 2: 途中でやめる・やり直す ──
  s.startJob('j2resume');
  await s.tapText(tester, '診断をはじめる');
  await s.tapText(tester, '診断をはじめる', scroll: false);
  await s.tapText(tester, '計測を開始', after: 3.0, scroll: false);
  await s.shoot(tester, 'step2_before_leave');
  await s.back(tester);
  await s.shoot(tester, 'leave_dialog');
  await s.tapText(tester, '中断する', scroll: false);
  await s.shoot(tester, 'home_after_leave');
  // 全部飛ばす
  await s.tapText(tester, '診断をはじめる');
  await s.tapText(tester, '診断をはじめる', scroll: false);
  for (var i = 0; i < 5; i++) {
    await s.tapText(tester, 'このステップを飛ばす', scroll: false, after: 0.5);
  }
  await s.shoot(tester, 'all_skipped');
  // 結果から「計測をやり直す」
  debugPrint('SAVED NAME = ${repo.inspections.first.name}');
  await s.tapText(tester, repo.inspections.first.name, after: 1.5);
  await s.shoot(tester, 'result_from_card');
  await s.tapText(tester, '計測をやり直す', after: 1.0);
  await s.shoot(tester, 'redo_name_page');
  await s.back(tester);
  await s.shoot(tester, 'redo_back_home');
  s.endJob();

  // ── 仕事 3: 物件を 3 件比べる ──
  s.startJob('j3compare');
  for (final i in seedInspections().take(2).toList().reversed) {
    await repo.saveInspection(i);
  }
  await _wait(tester, 0.6);
  await s.shoot(tester, 'home_three');
  await s.tapText(tester, '比べる');
  await s.shoot(tester, 'compare_top', settle: 1.8);
  await _scrollDown(tester, 500);
  await s.shoot(tester, 'compare_bottom');
  await tester.drag(find.byType(Scrollable).last, const Offset(0, 1500));
  await _wait(tester, 0.6);
  await s.tapFinder(
    tester,
    find.text('パークコート中野 805').first,
    after: 0.2,
    long: true,
  );
  await s.shoot(tester, 'delete_dialog');
  await s.tapText(tester, 'キャンセル', scroll: false);
  await s.back(tester);
  s.endJob();

  // ── 仕事 4: 対策シミュレーター ──
  s.startJob('j4sim');
  await s.tapText(tester, 'サンライズ荻窪 302');
  await s.tapText(tester, '効く対策を見る');
  await s.shoot(tester, 'sim_top');
  await _scrollDown(tester, 500);
  await s.shoot(tester, 'sim_mid');
  final tryButton = find.textContaining('この対策を試す');
  if (tryButton.evaluate().isNotEmpty) {
    await tester.ensureVisible(tryButton.first);
    await s.tapFinder(tester, tryButton.first, after: 0.6);
    await s.shoot(tester, 'sim_tried_snackbar', settle: 0.2);
    final see = find.text('記録を見る');
    if (see.evaluate().isNotEmpty) {
      await s.tapFinder(tester, see, after: 1.0);
      await s.shoot(tester, 'before_after');
      await s.back(tester);
    }
  }
  await s.back(tester);
  await s.back(tester);
  s.endJob();

  // ── 仕事 5: データが溜まった状態 ──
  s.startJob('j5many');
  for (final i in [...repo.inspections]) {
    await repo.deleteInspection(i.id);
  }
  for (final i in _manyInspections().reversed) {
    await repo.saveInspection(i);
  }
  await _wait(tester, 0.6);
  await s.shoot(tester, 'home_many');
  await s.tapText(tester, '比べる');
  await s.shoot(tester, 'compare_many_top', settle: 1.8);
  await _scrollDown(tester, 1200);
  await s.shoot(tester, 'compare_many_mid');
  await s.tapFinder(tester, find.textContaining('グランドメゾン').first, after: 1.0);
  await s.shoot(tester, 'result_longname', settle: 2.5);
  tester
      .state<NavigatorState>(find.byType(Navigator).first)
      .popUntil((r) => r.isFirst);
  await _wait(tester, 1.0);
  s.endJob();

  // ── 仕事 6: 内見レポート(PDF)を出す・共有する ──
  s.startJob('j6pdf');
  final pdf = await InspectionPdf.build(repo.inspections.take(3).toList());
  final page = await Printing.raster(pdf, pages: const [0], dpi: 150).first;
  final png = await page.toPng();
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  nav.push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('PDF 1 ページ目')),
        body: InteractiveViewer(child: Center(child: Image.memory(png))),
      ),
    ),
  );
  await s.shoot(tester, 'pdf_page1', settle: 1.0);
  nav.pop();
  await _wait(tester, 0.6);
  if (withShareSheet) {
    await s.tapText(tester, '比べる');
    await s.tapText(tester, '内見レポートを書き出す(PDF)', after: 4.0);
    await s.shoot(tester, 'share_sheet', settle: 0.5);
  }
  s.endJob();
}
