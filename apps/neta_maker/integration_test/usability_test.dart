// 操作性の確かめ。初めて入れた人（データ空）になって、利用者の仕事を 1 操作ずつ進め、画面を撮る。
// 撮り方は screenshots_test と同じ（tmp にマーカーを置き、外の常駐プロセスが simctl で撮る）。
//
//   flutter test integration_test/usability_test.dart -d <UDID> \
//     --dart-define=DEVICE=pro --dart-define=VARIANTS=base,dark
//
// 条件: base（ふつう）・dark（ダークモード）・large（文字 1.35 倍）・ads（テスト広告のバナーを出す）。
// キーボードは名前を入れるところで出したまま撮る。
// 召喚の動画は本物を流す（効果音は切る。撮影中に Mac で鳴らさない）。
// 共有シートは OS の画面で閉じられないので、各条件の最後の仕事にする。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_maker/data/ad_service.dart';
import 'package:neta_maker/data/summon_prefs.dart';
import 'package:neta_maker/main.dart';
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
  }) async {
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

  Future<void> tapText(
    WidgetTester tester,
    String text, {
    double after = 0.9,
  }) async {
    taps++;
    if (find.text(text).evaluate().isEmpty) {
      // 画面の下で、まだ作られていない（送らないと見えない）。
      debugPrint('BELOW_FOLD $_device/$variant/$job: $text');
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await _wait(tester, 0.5);
      await shoot(tester, 'scrolled_to_${text.hashCode}', settle: 0.1);
    }
    await tester.tap(find.text(text).last, warnIfMissed: false);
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

  Future<void> back(WidgetTester tester, {double after = 1.0}) async {
    taps++;
    await tester.tap(find.byType(BackButton).last, warnIfMissed: false);
    await _wait(tester, after);
  }

  /// 入力欄を押してキーボードを出し、文字を入れる（入れる操作は 1 手と数える）。
  Future<void> type(WidgetTester tester, Finder field, String text) async {
    taps++;
    await tester.tap(field, warnIfMissed: false);
    await _wait(tester, 0.8);
    await tester.enterText(field, text);
    await _wait(tester, 0.4);
  }

  /// キーボードの「完了」。
  Future<void> done(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _wait(tester, 0.8);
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
      await _run(tester, v);
    });
  }
}

Future<void> _run(WidgetTester tester, _Variant v) async {
  final ads = v.name == 'ads';
  AdService.disableForTests = !ads;
  AdService.forceTestAds = ads;
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  // 撮影中に Mac で音を鳴らさない。保存値を先に書き、読み込み済みの値も切る
  // （召喚の動画は SummonSound.on に従って音量 0 で流れる）。
  await prefs.setBool('neta_maker_summon_sound_v1', false);
  await SummonSound.load();
  SummonSound.on.value = false;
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

  await tester.pumpWidget(const NetaMakerApp());
  await _wait(tester, 2.0);
  expect(SummonSound.on.value, isFalse, reason: '撮影中は音を鳴らさない');
  final s = _Shooter(v.name);
  final nameField = find.byType(TextField).first;
  final go = find.byKey(const Key('goButton'));
  final stage = find.byKey(const Key('summonStage'));

  // ── 仕事 1: 初めて入れて名前を入れ、二つ名カードを引く（演出は最後まで見る） ──
  s.startJob('j1first');
  await s.shoot(tester, 'launch');
  await s.tapFinder(tester, go, after: 0.6); // 空のまま押す
  await s.shoot(tester, 'empty_error', settle: 0.3);
  await s.type(tester, nameField, 'いちか');
  await s.shoot(tester, 'keyboard', settle: 0.3);
  await s.done(tester);
  await s.tapFinder(tester, go, after: 1.2);
  await s.shoot(tester, 'summon_start', settle: 0.2);
  await _wait(tester, 3.0);
  await s.shoot(tester, 'summon_mid', settle: 0.1);
  await _wait(tester, 7.0);
  await s.shoot(tester, 'card');
  await s.back(tester);
  await s.shoot(tester, 'home_after');

  // ── 仕事 2: 前世・脳内の診断（前の版の人が 3 つの診断にたどり着く） ──
  s.startJob('j2zensei');
  await s.tapText(tester, '前世だけ');
  await s.shoot(tester, 'zensei_selected');
  await s.type(tester, nameField, 'ゆうと');
  await s.done(tester);
  await s.tapFinder(tester, go, after: 1.2);
  await s.shoot(tester, 'zensei_result');
  await s.tapText(tester, 'もう一度');
  await s.shoot(tester, 'zensei_reroll');
  await tester.drag(find.byType(ListView).last, const Offset(0, -500));
  await s.shoot(tester, 'zensei_scrolled');
  await s.back(tester);
  await s.tapText(tester, '脳内だけ');
  await s.shoot(tester, 'nounai_selected');
  await s.tapFinder(tester, go, after: 1.2);
  await s.shoot(tester, 'nounai_result');
  await s.back(tester);
  await s.shoot(tester, 'home_after');

  // ── 仕事 3: 召喚の演出を飛ばす（初めての名前・2 回目の名前） ──
  s.startJob('j3skip');
  await s.tapText(tester, '二つ名カード');
  await s.type(tester, nameField, 'とうま');
  await s.done(tester);
  await s.tapFinder(tester, go, after: 1.4);
  await s.shoot(tester, 'summon', settle: 0.1);
  await s.tapFinder(tester, stage, after: 1.2);
  await s.shoot(tester, 'skipped');
  await s.back(tester);
  // 最近の名前から同じ名前で引き直す（2 回目は途中から）
  await s.shoot(tester, 'home_recent');
  await s.tapText(tester, 'とうま', after: 0.5);
  await s.shoot(tester, 'recent_filled');
  await s.tapFinder(tester, go, after: 1.4);
  await s.shoot(tester, 'replay_start', settle: 0.1);
  await _wait(tester, 4.0);
  await s.shoot(tester, 'replay_card');
  await s.back(tester);

  // ── 仕事 4: パーティ診断で 2〜4 人を入れる ──
  s.startJob('j4party');
  await s.tapText(tester, 'パーティ診断');
  await s.shoot(tester, 'party_selected');
  await s.tapFinder(tester, go, after: 1.0);
  await s.shoot(tester, 'party_input');
  await s.tapFinder(tester, find.byKey(const Key('partyGo')), after: 0.6);
  await s.shoot(tester, 'go_disabled_tap', settle: 0.2);
  await s.type(tester, find.byKey(const Key('partyName0')), 'さくら');
  await s.shoot(tester, 'keyboard_one', settle: 0.2);
  await s.tapText(tester, 'いちか', after: 0.5); // 最近の名前から足す
  await s.shoot(tester, 'chip_added', settle: 0.2);
  await s.done(tester);
  await s.tapFinder(tester, find.byKey(const Key('partyGo')), after: 2.0);
  await s.shoot(tester, 'party2');
  await s.tapText(tester, '入れ替える');
  await s.type(tester, find.byKey(const Key('partyName3')), 'こはる');
  await s.shoot(tester, 'keyboard_last', settle: 0.2);
  await s.done(tester);
  await s.tapText(tester, 'ゆうと', after: 0.5);
  await s.tapFinder(tester, find.byKey(const Key('partyGo')), after: 2.4);
  await s.shoot(tester, 'party4');
  await tester.drag(find.byType(ListView).last, const Offset(0, -600));
  await s.shoot(tester, 'party4_scrolled');
  await s.back(tester);
  await s.back(tester);
  await s.shoot(tester, 'home_after');

  // ── 仕事 5: 長い名前・絵文字・ひらがな 1 文字 ──
  s.startJob('j5edge');
  await s.tapText(tester, '二つ名カード');
  for (final (tag, name) in [
    ('long', 'アレクサンドリーナ三世'),
    ('max', 'ＷＷＷＷＷＷＷＷＷＷＷＷ'),
    ('emoji', '🍣🐱👨‍👩‍👧'),
    ('one', 'あ'),
  ]) {
    await s.type(tester, nameField, name);
    await s.shoot(tester, '${tag}_typed', settle: 0.2);
    await s.done(tester);
    await s.tapFinder(tester, go, after: 1.4);
    await s.tapFinder(tester, stage, after: 1.4);
    await s.shoot(tester, '${tag}_card');
    await s.back(tester);
  }
  await s.tapText(tester, '前世だけ');
  await s.type(tester, nameField, 'ＷＷＷＷＷＷＷＷＷＷＷＷ');
  await s.done(tester);
  await s.tapFinder(tester, go, after: 1.2);
  await s.shoot(tester, 'max_zensei');
  await s.back(tester);
  await s.tapText(tester, '脳内だけ');
  await s.tapFinder(tester, go, after: 1.2);
  await s.shoot(tester, 'max_nounai');
  await s.back(tester);
  await s.tapText(tester, 'パーティ診断');
  await s.tapFinder(tester, go, after: 1.0);
  await s.type(tester, find.byKey(const Key('partyName1')), 'アレクサンドリーナ三世');
  await s.type(tester, find.byKey(const Key('partyName2')), '🍣🐱👨‍👩‍👧');
  await s.done(tester);
  await s.shoot(tester, 'party_input_many');
  await s.tapFinder(tester, find.byKey(const Key('partyGo')), after: 2.4);
  await s.shoot(tester, 'party_edge');
  await s.back(tester);
  await s.back(tester);
  await s.shoot(tester, 'home_many_recent');

  // ── 仕事 6: カードを画像で共有する（共有シートまで） ──
  // OS の共有シートはテストから閉じられず、次の条件の画面に残るので、最後の条件だけで撮る。
  if (v.name != _only.split(',').last) {
    s.endJob();
    return;
  }
  s.startJob('j6share');
  await s.tapText(tester, '二つ名カード');
  await s.type(tester, nameField, 'いちか');
  await s.done(tester);
  await s.tapFinder(tester, go, after: 1.4);
  await s.tapFinder(tester, stage, after: 1.4);
  await s.shoot(tester, 'card');
  await s.tapText(tester, '画像で保存・共有', after: 2.5);
  await s.shoot(tester, 'share_sheet', settle: 0.5);
  s.endJob();
}
