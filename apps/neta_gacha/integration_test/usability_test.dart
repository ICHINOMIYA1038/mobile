// 操作性の確かめ。初めて入れた人（データ空）になって、配信者の仕事を 1 操作ずつ進め、画面を撮る。
// 撮り方は screenshots_test と同じ（tmp にマーカーを置き、外の常駐プロセスが simctl で撮る）。
//
//   flutter test integration_test/usability_test.dart -d <UDID> \
//     --dart-define=DEVICE=pro --dart-define=VARIANTS=base,dark
//
// 条件: base（ふつう）・dark（ダークモード）・large（文字 1.35 倍）・ads（テスト広告で全画面広告。
// --dart-define=TEST_ADS=true を付ける）。キーボードは「自分のネタ」を足すところで出る。
// 演出の動画は本物を流す（効果音は切る。撮影中に Mac で鳴らさない）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_gacha/data/ad_service.dart';
import 'package:neta_gacha/data/custom_prompt_repository.dart';
import 'package:neta_gacha/data/favorites_repository.dart';
import 'package:neta_gacha/data/talked_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/main.dart';
import 'package:neta_gacha/models/prompt.dart';
import 'package:neta_gacha/ui/gacha/gacha_fx.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _device = String.fromEnvironment('DEVICE', defaultValue: 'pro');
const _only = String.fromEnvironment('VARIANTS', defaultValue: 'base');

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
    if (job.isNotEmpty) endJob();
    job = name;
    n = 0;
    taps = 0;
  }

  void endJob() {
    debugPrint('TAPS $_device/$variant/$job = $taps');
    job = '';
  }

  Future<void> shoot(
    WidgetTester tester,
    String what, {
    double settle = 0.7,
    bool landscape = false,
    bool pump = true,
  }) async {
    // 全画面広告が上に出ている間は Flutter の画面が描かれず pump が返らないので、ただ待つ。
    if (pump) {
      await _wait(tester, settle);
    } else {
      await Future<void>.delayed(
        Duration(milliseconds: (settle * 1000).round()),
      );
    }
    n++;
    final name =
        '${_device}_${variant}_${job}_${n.toString().padLeft(2, '0')}_$what';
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

  Future<void> tapText(
    WidgetTester tester,
    String text, {
    double after = 0.9,
    bool contains = false,
  }) async {
    final f = contains ? find.textContaining(text) : find.text(text);
    taps++;
    await tester.tap(f.last, warnIfMissed: false);
    await _wait(tester, after);
  }

  Future<void> tapFinder(
    WidgetTester tester,
    Finder f, {
    double after = 0.9,
  }) async {
    taps++;
    await tester.tap(f.first, warnIfMissed: false);
    await _wait(tester, after);
  }

  Future<void> back(WidgetTester tester, {double after = 0.9}) async {
    taps++;
    await tester.tap(find.byType(BackButton).last, warnIfMissed: false);
    await _wait(tester, after);
  }

  /// ノブ（または「回す」）から演出を経て札が出るまで。[skip] なら動画を押して飛ばす。
  Future<void> spin(
    WidgetTester tester, {
    Finder? by,
    bool skip = true,
    String? shotDuring,
  }) async {
    await tapFinder(tester, by ?? find.byType(GachaStage), after: 0.6);
    if (find.byType(GachaFxView).evaluate().isEmpty) {
      await _wait(tester, 2.4); // Flutter の演出
      return;
    }
    if (shotDuring != null) await shoot(tester, shotDuring, settle: 0.3);
    if (skip) {
      // 1 回目で最後のコマへ、2 回目で閉じる。
      await tapFinder(tester, find.byType(GachaFxView), after: 0.8);
    } else {
      await _wait(tester, 6.0);
    }
    if (find.byType(GachaFxView).evaluate().isNotEmpty) {
      await tapFinder(tester, find.byType(GachaFxView), after: 1.4);
    }
  }
}

class _Variant {
  const _Variant(this.name, {this.textScale = 1.0, this.dark = false});
  final String name;
  final double textScale;
  final bool dark;
}

const _variants = [
  _Variant('base'),
  _Variant('dark', dark: true),
  _Variant('large', textScale: 1.35),
  _Variant('ads'),
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final enabled = _only.split(',');
  for (final v in _variants) {
    if (!enabled.contains(v.name)) continue;
    testWidgets('usability ${v.name}', (tester) async {
      if (v.name == 'ads') {
        await _runAds(tester);
      } else {
        await _run(tester, v);
      }
    });
  }
}

Future<void> _fresh() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await prefs.setBool('sfx_enabled_v1', false);
  GachaController.resetInterstitialPacing();
}

Future<void> _run(WidgetTester tester, _Variant v) async {
  AdService.disableForTests = true;
  await _fresh();
  final dispatcher = tester.platformDispatcher;
  dispatcher.platformBrightnessTestValue = v.dark
      ? Brightness.dark
      : Brightness.light;
  dispatcher.textScaleFactorTestValue = v.textScale;
  addTearDown(() {
    dispatcher.clearPlatformBrightnessTestValue();
    dispatcher.clearTextScaleFactorTestValue();
  });
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  await tester.pumpWidget(const NetaGachaApp());
  await _wait(tester, 4.0); // 4 本の動画の先読み
  final s = _Shooter(v.name);

  // ── 仕事 1: 初めて入れて 1 回引き、「話した」を付けて外す ──
  s.startJob('j1first');
  await s.shoot(tester, 'launch');
  await s.spin(tester, skip: false, shotDuring: 'fx_playing');
  await s.shoot(tester, 'card');
  await s.tapText(tester, '話した', after: 0.4);
  await s.shoot(tester, 'talked', settle: 0.2);
  await _wait(tester, 1.6);
  await s.tapText(tester, '話した');
  await s.shoot(tester, 'untalked');

  // ── 仕事 2: 場面（無言になった・コメントが来ない・締め）から引く ──
  s.startJob('j2scene');
  await s.tapText(tester, '無言になった');
  await s.shoot(tester, 'silence_selected');
  await s.spin(tester, by: find.text('回す'));
  await s.shoot(tester, 'silence_card');
  await s.tapText(tester, 'コメントが来ない');
  await s.spin(tester, by: find.text('回す'));
  await s.shoot(tester, 'nocomment_card');
  // 締めは前のほうに置いた（以前は横に送らないと見えなかった）。送った回数を数える。
  final chips = find.byType(ListView).first;
  var swipes = 0;
  while (find.text('締め').hitTestable().evaluate().isEmpty && swipes < 8) {
    s.taps++; // 横に払う 1 回
    swipes++;
    await tester.drag(chips, const Offset(-300, 0));
    await _wait(tester, 0.8);
  }
  debugPrint('SWIPES to 締め: $swipes');
  await s.shoot(tester, 'chips_scrolled');
  await s.tapText(tester, '締め');
  await s.spin(tester, by: find.text('回す'));
  await s.shoot(tester, 'closing_card');
  await s.tapText(tester, '話した', after: 2.0);
  await s.tapText(tester, '今日 ', contains: true);
  await s.shoot(tester, 'today_sheet');
  await tester.tapAt(const Offset(20, 80));
  await _wait(tester, 0.8);

  // ── 仕事 3: とっておく・自分のネタを足す ──
  s.startJob('j3keep');
  await s.tapText(tester, 'とっておく');
  await s.shoot(tester, 'kept');
  await s.tapFinder(tester, find.byTooltip('とっておいたネタ'));
  await s.shoot(tester, 'favorites');
  await s.back(tester);
  await s.tapFinder(tester, find.byTooltip('メニュー'));
  await s.shoot(tester, 'menu');
  await s.tapText(tester, '自分のネタ');
  await s.shoot(tester, 'custom_empty');
  await s.tapFinder(tester, find.byType(FloatingActionButton));
  await s.shoot(tester, 'add_dialog_keyboard', settle: 1.0);
  await tester.enterText(
    find.byType(TextField),
    '最近いちばん笑ったことを、コメントで教えてもらって全部に返事する😂🎉（長めのネタでも札に収まるか）',
  );
  await _wait(tester, 0.5);
  await s.shoot(tester, 'add_typed');
  await s.tapText(tester, '追加');
  await s.shoot(tester, 'custom_added');
  await s.back(tester);
  await s.shoot(tester, 'home_after_custom');

  // ── 仕事 4: 配信モードに入って引いて、場面を変えて、抜ける ──
  s.startJob('j4live');
  await s.tapText(tester, '配信モード', after: 2.0);
  await s.shoot(tester, 'live_open', landscape: true);
  await s.tapText(tester, '回す', after: 1.2);
  await s.shoot(tester, 'live_card', landscape: true);
  await s.tapText(tester, '話した', after: 1.0);
  await s.shoot(tester, 'live_talked', landscape: true);
  await s.tapText(tester, '▾', contains: true, after: 0.8);
  await s.shoot(tester, 'live_scene_menu', landscape: true);
  await s.tapText(tester, '無言になった', after: 0.8);
  await s.tapText(tester, '回す', after: 1.2);
  await s.shoot(tester, 'live_card2', landscape: true);
  await s.tapText(tester, '閉じる', after: 2.0);
  await s.shoot(tester, 'live_closed');

  // ── 仕事 5: 効果音を切る ──
  s.startJob('j5sound');
  await s.tapFinder(tester, find.byTooltip('メニュー'));
  await s.tapText(tester, '設定');
  await s.shoot(tester, 'settings');
  await s.tapFinder(tester, find.byType(Switch).first);
  await s.shoot(tester, 'sfx_toggled');
  await s.back(tester);

  // ── 仕事 6: 演出を飛ばす（押してすぐ最後のコマ、もう一度で閉じる） ──
  s.startJob('j6skip');
  await s.tapFinder(tester, find.text('回す'), after: 0.5);
  await s.shoot(tester, 'fx_start', settle: 0.1);
  if (find.byType(GachaFxView).evaluate().isNotEmpty) {
    await s.tapFinder(tester, find.byType(GachaFxView), after: 0.6);
    await s.shoot(tester, 'fx_skipped');
    await s.tapFinder(tester, find.byType(GachaFxView), after: 1.4);
  } else {
    await _wait(tester, 2.4);
  }
  await s.shoot(tester, 'fx_closed');

  // ── 仕事 7: データが溜まった状態（とっておき 22・自分のネタ 20・今日話した 20） ──
  s.startJob('j7many');
  await _seedMany();
  await s.tapFinder(tester, find.byTooltip('とっておいたネタ'), after: 1.2);
  await s.shoot(tester, 'favorites_many');
  await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
  await _wait(tester, 0.8);
  await s.shoot(tester, 'favorites_bottom');
  await s.back(tester);
  await s.tapFinder(tester, find.byTooltip('メニュー'));
  await s.tapText(tester, '自分のネタ', after: 1.2);
  await s.shoot(tester, 'custom_many');
  await s.back(tester);
  await s.tapText(tester, '今日 ', contains: true);
  await s.shoot(tester, 'today_many');
  await tester.tapAt(const Offset(20, 80));
  await _wait(tester, 0.8);
  s.endJob();
}

const _longTexts = [
  '「この配信で一番うれしかったコメント」を、今日来てくれた人に向けて読み上げてみる🎉',
  'Supercalifragilisticexpialidocious みたいな長い英単語を、早口で 3 回言えるか挑戦',
  '最近買ってよかったもの🛒',
  '子どものころに信じていた迷信を、ひとつずつ紹介して、みんなの地域の迷信も聞いてみる👻🌙',
];

Future<void> _seedMany() async {
  final fav = FavoritesRepository();
  final custom = CustomPromptRepository();
  final talked = TalkedRepository();
  final favs = <Prompt>[];
  for (var i = 0; i < 22; i++) {
    favs.add(
      Prompt(
        id: 'seed-fav-$i',
        situationId: 'opening',
        text: '${_longTexts[i % _longTexts.length]}（$i）',
      ),
    );
  }
  await fav.save(favs);
  for (var i = 0; i < 20; i++) {
    await custom.add(
      Prompt(
        id: 'custom-seed-$i',
        situationId: 'opening',
        text: '${_longTexts[(i + 1) % _longTexts.length]} #$i',
        isCustom: true,
      ),
    );
    await talked.mark(
      Prompt(
        id: 'seed-talk-$i',
        situationId: 'opening',
        text: _longTexts[i % _longTexts.length],
      ),
    );
  }
}

/// 全画面広告（テスト広告）を出して、閉じたあと元の画面で続けられるか。
Future<void> _runAds(WidgetTester tester) async {
  AdService.disableForTests = false;
  await _fresh();
  // 撮影中にオーナーの Mac で広告の音を鳴らさない。
  await AdService.ensureInitialized();
  await MobileAds.instance.setAppMuted(true);
  await MobileAds.instance.setAppVolume(0);
  var now = DateTime(2026, 12, 7, 20);
  final controller = GachaController(clock: () => now);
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
  await controller.load();
  await _wait(tester, 10.0); // 広告とバナーと動画の読み込み
  final s = _Shooter('ads');
  s.startJob('j8interstitial');
  await s.shoot(tester, 'banner');
  await s.spin(tester);
  for (var i = 0; i < 3; i++) {
    await s.spin(tester, by: find.text('回す'));
  }
  now = now.add(const Duration(seconds: 61));
  // 5 回目。札が出きってから 1.2 秒で広告が出る。広告の間は pump しない。
  await s.tapFinder(tester, find.text('回す'), after: 0.6);
  if (find.byType(GachaFxView).evaluate().isNotEmpty) {
    await s.tapFinder(tester, find.byType(GachaFxView), after: 0.6);
    s.taps++;
    await tester.tap(find.byType(GachaFxView).first, warnIfMissed: false);
  }
  final end = DateTime.now().add(const Duration(milliseconds: 1100));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await s.shoot(tester, 'interstitial', settle: 6.0, pump: false);
  // 広告の × はアプリの外（AdMob の画面）にあり、テストからは押せない。閉じたあとに
  // 元の画面へ戻るかは実機で確かめる（docs/app-store-submission.md の確認手順）。
  s.endJob();
}
