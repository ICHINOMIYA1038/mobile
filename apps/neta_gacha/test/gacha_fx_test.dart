import 'dart:async';
import 'dart:math';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/data/sound_settings_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/models/rarity.dart';
import 'package:neta_gacha/ui/gacha/gacha_fx.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/gacha/neta_card.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/screens/live_mode_screen.dart';
import 'package:neta_gacha/ui/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClip implements GachaFxClip {
  _FakeClip(Rarity r) : spec = GachaFxSpec.of(r);

  @override
  final GachaFxSpec spec;
  int started = 0;
  int stopped = 0;
  int rewound = 0;
  bool? lastWithSound;

  @override
  Future<void> start({required bool withSound}) async {
    started++;
    lastWithSound = withSound;
  }

  @override
  Future<void> stop() async => stopped++;

  @override
  Future<void> rewind() async => rewound++;

  @override
  Widget buildView() =>
      const ColoredBox(key: ValueKey('fake_video'), color: Color(0xFF333333));
}

GachaFxLibrary _fakeLibrary(Map<Rarity, _FakeClip> clips) {
  final lib = GachaFxLibrary();
  for (final r in Rarity.values) {
    lib.debugSetClip(r, clips[r] = _FakeClip(r));
  }
  return lib;
}

void main() {
  setUp(() {
    rootBundle.clear();
    SharedPreferences.setMockInitialValues({});
    PurchaseRepository.instance = PurchaseRepository();
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
  });

  group('レア度の割合', () {
    test('N 50%・R 30%・SR 15%・SSR 5% の目安どおりに出る', () {
      final random = Random(7);
      const n = 200000;
      final counts = {for (final r in Rarity.values) r: 0};
      for (var i = 0; i < n; i++) {
        counts.update(Rarity.roll(random), (v) => v + 1);
      }
      for (final r in Rarity.values) {
        expect(counts[r]! / n, closeTo(r.weight / 100, 0.005), reason: r.label);
      }
      expect(Rarity.values.fold(0, (s, r) => s + r.weight), 100);
    });

    test('引くたびにレア度を抽選する（同じネタでも変わる）', () async {
      final controller = GachaController(
        situationId: 'opening',
        random: Random(3),
      );
      await controller.load();
      final seen = <Rarity>{};
      for (var i = 0; i < 120; i++) {
        await controller.draw();
        seen.add(controller.currentRarity);
      }
      expect(seen, containsAll([Rarity.n, Rarity.r, Rarity.sr]));
    });
  });

  group('動画の置き方', () {
    void expectRimInside(Size screen) {
      final v = gachaFxVideoRect(screen);
      final rim = gachaFxMap(v, GachaFxSpec.keepVisible);
      expect(rim.left, greaterThanOrEqualTo(-0.05), reason: '$screen');
      expect(rim.right, lessThanOrEqualTo(screen.width + 0.05));
      expect(rim.top, greaterThanOrEqualTo(0));
      expect(rim.bottom, lessThanOrEqualTo(screen.height));
      // 縦横比は動画のまま（札がゆがまない）。
      expect(v.width / v.height, closeTo(1080 / 1920, 1e-9));
    }

    test('9:16 の画面では動画がぴったり重なる', () {
      const screen = Size(360, 640);
      expect(gachaFxVideoRect(screen), Offset.zero & screen);
      final card = gachaFxMap(Offset.zero & screen, GachaFxSpec.card);
      expect(card.left, closeTo(0.1095 * 360, 1e-9));
      expect(card.top, closeTo(0.3536 * 640, 1e-9));
    });

    test('縦長の iPhone では左右を切って隙間なく埋め、札の紙は切らない', () {
      for (final screen in const [
        Size(393, 852),
        Size(375, 812),
        Size(430, 932),
        Size(375, 667),
      ]) {
        expectRimInside(screen);
        final v = gachaFxVideoRect(screen);
        expect(v.top, lessThanOrEqualTo(0), reason: '$screen');
        expect(v.bottom, greaterThanOrEqualTo(screen.height));
        expect(v.left, lessThanOrEqualTo(0));
        final paper = gachaFxMap(v, GachaFxSpec.card);
        expect(paper.left, greaterThan(0));
        expect(paper.right, lessThan(screen.width));
      }
    });

    test('iPad（3:4）では上下を切って隙間なく埋める', () {
      for (final screen in const [Size(1024, 1366), Size(820, 1180)]) {
        expectRimInside(screen);
        final v = gachaFxVideoRect(screen);
        expect(v.left, lessThanOrEqualTo(0));
        expect(v.top, lessThan(0));
        expect(v.width, closeTo(screen.width, 1e-9));
      }
    });
  });

  group('全画面の演出', () {
    Future<_FakeClip> open(WidgetTester tester, {Rarity r = Rarity.sr}) async {
      final clip = _FakeClip(r);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                GachaFxRoute(
                  clip: clip,
                  withSound: true,
                  face: const NetaCardFace(sceneLabel: '開始', text: 'テストのネタ'),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      return clip;
    }

    testWidgets('どこを押しても最後のコマへ飛び、札に文字が出る。もう一度押すと閉じる', (tester) async {
      final clip = await open(tester);
      expect(clip.started, 1);
      expect(clip.lastWithSound, isTrue);
      expect(find.text('テストのネタ'), findsNothing);

      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      expect(clip.stopped, 1);
      expect(find.byKey(const ValueKey('gacha_fx_end')), findsOneWidget);
      expect(find.text('テストのネタ'), findsOneWidget);
      expect(find.byType(RarityBadge), findsOneWidget);

      await tester.tapAt(const Offset(300, 500));
      await tester.pumpAndSettle();
      expect(find.byType(GachaFxView), findsNothing);
    });

    testWidgets('押さなければ札が止まったところで文字が出る（SSR は 4.2 秒）', (tester) async {
      await open(tester, r: Rarity.ssr);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('テストのネタ'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('テストのネタ'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('gacha_fx_end')), findsOneWidget);
    });
    testWidgets('iPad の大きな札では、文字も札に合わせて大きくする', (tester) async {
      tester.view.physicalSize = const Size(2064, 2752);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await open(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final videoRect = gachaFxVideoRect(const Size(1032, 1376));
      final textRect = gachaFxMap(videoRect, GachaFxSpec.textSafe);
      expect(textRect.width, greaterThan(gachaFxFaceWidth));
      // 電話の札（30pt の文字）より、文字の高さが大きく出る。
      final text = tester.getRect(find.text('テストのネタ'));
      expect(text.height, greaterThan(30 * 1.4), reason: '$text / $textRect');
    });
  });

  group('ガチャ画面とのつなぎ', () {
    Future<void> settleRoute(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<GachaController> pumpScreen(
      WidgetTester tester,
      GachaFxLibrary fx, {
      bool reduceMotion = false,
    }) async {
      final controller = GachaController(random: Random(1));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
          home: GachaScreen(controller: controller, fx: fx),
        ),
      );
      await tester.runAsync(controller.load);
      await tester.pump();
      return controller;
    }

    testWidgets('ノブを回すとレア度の動画が流れ、閉じると札が出る', (tester) async {
      final clips = <Rarity, _FakeClip>{};
      final controller = await pumpScreen(tester, _fakeLibrary(clips));

      await tester.tap(find.byType(GachaStage));
      await settleRoute(tester);
      expect(find.byType(GachaFxView), findsOneWidget);
      final clip = clips[controller.currentRarity]!;
      expect(clip.started, 1);
      expect(find.byType(NetaCard), findsNothing);

      await tester.tapAt(const Offset(100, 100)); // 飛ばす
      await tester.pump();
      await tester.tapAt(const Offset(100, 100)); // 閉じる
      await tester.pumpAndSettle();
      expect(find.byType(GachaFxView), findsNothing);
      expect(find.byType(NetaCard), findsOneWidget);
      expect(clip.rewound, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('札が止まると少し遅れて「タップで戻る」が出る', (tester) async {
      final clips = <Rarity, _FakeClip>{};
      await pumpScreen(tester, _fakeLibrary(clips));

      await tester.tap(find.byType(GachaStage));
      await settleRoute(tester);
      expect(find.text('タップで戻る'), findsNothing);

      await tester.tapAt(const Offset(100, 100)); // 飛ばす
      await tester.pump();
      final hint = find.byKey(const ValueKey('gacha_fx_back_hint'));
      expect(hint, findsOneWidget);
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: hint, matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      expect(opacity(), 0);
      await tester.pump(const Duration(milliseconds: 1300));
      expect(opacity(), 1);

      await tester.tapAt(const Offset(100, 100)); // 閉じる
      await tester.pumpAndSettle();
      expect(find.byType(GachaFxView), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('最後の画面の「話した」で、戻ると話した印が付く', (tester) async {
      final clips = <Rarity, _FakeClip>{};
      final controller = await pumpScreen(tester, _fakeLibrary(clips));
      await tester.tap(find.byType(GachaStage));
      await settleRoute(tester);
      await tester.tapAt(const Offset(100, 100)); // 飛ばす
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.currentIsTalked, isFalse);

      await tester.tap(find.byKey(const ValueKey('gacha_fx_talked')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.byType(GachaFxView), findsNothing);
      expect(controller.currentIsTalked, isTrue);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('最後の画面の「もう 1 回」で、印を付けずに次を引く', (tester) async {
      final clips = <Rarity, _FakeClip>{};
      final controller = await pumpScreen(tester, _fakeLibrary(clips));
      await tester.tap(find.byType(GachaStage));
      await settleRoute(tester);
      final first = controller.drawSequence;
      await tester.tapAt(const Offset(100, 100)); // 飛ばす
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const ValueKey('gacha_fx_again')));
      await tester.pumpAndSettle();
      await settleRoute(tester);
      expect(controller.drawSequence, first + 1);
      expect(controller.todayTalked, isEmpty);
      expect(find.byType(GachaFxView), findsOneWidget);
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();
      await tester.tapAt(const Offset(100, 100));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('場面のチップの「締め」は、横に送らずに押せる', (tester) async {
      tester.view.physicalSize = const Size(750, 1334); // SE
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await pumpScreen(tester, _fakeLibrary({}));
      expect(find.text('締め').hitTestable(), findsOneWidget);
      expect(find.text('無言になった').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('効果音を切ると音なしで流す', (tester) async {
      await SoundSettingsRepository().setEnabled(false);
      final clips = <Rarity, _FakeClip>{};
      final controller = await pumpScreen(tester, _fakeLibrary(clips));
      await tester.tap(find.byType(GachaStage));
      await settleRoute(tester);
      expect(clips[controller.currentRarity]!.lastWithSound, isFalse);
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();
      await tester.tapAt(const Offset(100, 100));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('動きを減らす設定では動画を使わず、すぐ札を出す', (tester) async {
      final clips = <Rarity, _FakeClip>{};
      await pumpScreen(tester, _fakeLibrary(clips), reduceMotion: true);
      await tester.tap(find.byType(GachaStage));
      await tester.pump();
      await tester.pump();
      expect(find.byType(GachaFxView), findsNothing);
      expect(find.byType(NetaCard), findsOneWidget);
      expect(clips.values.every((c) => c.started == 0), isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('配信モードでは動画を使わない', (tester) async {
      tester.view.physicalSize = const Size(2532, 1170);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final controller = GachaController();
      await tester.runAsync(controller.load);
      await tester.pumpWidget(
        MaterialApp(home: LiveModeScreen(controller: controller)),
      );
      await tester.pump();
      await tester.tap(find.text('回す'));
      await tester.pumpAndSettle();
      expect(find.byType(GachaFxView), findsNothing);
      expect(find.text(controller.currentPrompt!.text), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('ガチャ画面の上に配信モードを開いて引いても、動画を重ねない', (tester) async {
      tester.view.physicalSize = const Size(2532, 1170);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final clips = <Rarity, _FakeClip>{};
      final controller = await pumpScreen(tester, _fakeLibrary(clips));
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => LiveModeScreen(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('回す'));
      await tester.pumpAndSettle();
      expect(find.byType(GachaFxView), findsNothing);
      expect(clips.values.every((c) => c.started == 0), isTrue);
      expect(find.byType(LiveModeScreen), findsOneWidget);

      // 閉じて戻ると、配信モードで引いた札がそのまま出ている。
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.byType(NetaCard), findsOneWidget);
      expect(find.byType(GachaFxView), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('設定の効果音は既定でオン。切ると保存される', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(SwitchListTile, '効果音');
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(await SoundSettingsRepository().loadEnabled(), isFalse);
  });
}
