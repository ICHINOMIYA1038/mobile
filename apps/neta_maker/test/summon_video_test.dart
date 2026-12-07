import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/logic/phrase_break.dart';
import 'package:neta_maker/data/summon_prefs.dart';
import 'package:neta_maker/logic/name_card.dart';
import 'package:neta_maker/main.dart';
import 'package:neta_maker/ui/widgets/card_reveal.dart';
import 'package:neta_maker/ui/widgets/summon_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// 端末の動画再生の代わり。位置はテストから進める。
class _FakeVideo extends VideoPlayerPlatform {
  bool fail = false;
  int created = 0;
  bool playing = false;
  Duration position = Duration.zero;
  final seeks = <Duration>[];
  final volumes = <double>[];
  final assets = <String>[];
  final _events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    if (fail) throw StateError('no video');
    created++;
    assets.add(options.dataSource.asset ?? '');
    _events[created] = StreamController<VideoEvent>();
    return created;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final c = _events[playerId]!;
    scheduleMicrotask(
      () => c.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: Duration(
            milliseconds: assets[playerId - 1].contains('ssr') ? 5700 : 3367,
          ),
          size: const Size(1080, 1920),
        ),
      ),
    );
    return c.stream;
  }

  @override
  Future<void> play(int playerId) async => playing = true;
  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async =>
      volumes.add(volume);
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> seekTo(int playerId, Duration p) async {
    seeks.add(p);
    position = p;
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(key: Key('fakeVideo'), color: Colors.black);
  @override
  Future<void> dispose(int playerId) async {}
}

String _nameWith(Rarity r) {
  for (var i = 0; ; i++) {
    final n = 'テスト$i';
    if (rarityFor(n) == r) return n;
  }
}

double _panelOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byKey(const Key('summonPanel')),
        matching: find.byType(AnimatedOpacity),
      ),
    )
    .opacity;

void main() {
  late _FakeVideo fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SummonSound.on.value = true;
    fake = _FakeVideo();
    VideoPlayerPlatform.instance = fake;
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> draw(
    WidgetTester tester,
    String name, {
    bool reduce = false,
  }) async {
    await tester.pumpWidget(
      reduce
          ? const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: NetaMakerApp(),
            )
          : const NetaMakerApp(),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.byKey(const Key('goButton')));
    // 画面が入り終わり、動画の準備が済むまで。
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('位置の計算', () {
    test('iPhone の縦長では高さに合わせ、左右を切る。カードは画面に収まる', () {
      const screen = Size(393, 852);
      final v = SummonVideoLayout.videoRect(screen);
      expect(v.height, closeTo(852, 0.01));
      expect(v.width, closeTo(852 * 9 / 16, 0.01));
      expect(v.center.dx, closeTo(393 / 2, 0.01));
      final card = SummonVideoLayout.place(SummonVideoLayout.card, v);
      expect(card.left, greaterThan(0));
      expect(card.right, lessThan(393));
      // カードの縦横比はトレカ（63:88）のまま。
      expect(card.width / card.height, closeTo(63 / 88, 0.005));
    });

    test('9:16 の画面では動画と画面が一致する', () {
      const screen = Size(375, 667);
      final v = SummonVideoLayout.videoRect(screen);
      expect(v.left, closeTo(0, 0.5));
      expect(v.top, closeTo(0, 0.5));
      expect(v.width, closeTo(375, 0.5));
    });

    test('iPad の縦では幅に合わせて上下を切り、カードは切れない', () {
      const screen = Size(820, 1180);
      final v = SummonVideoLayout.videoRect(screen);
      expect(v.width, closeTo(820, 0.01));
      expect(v.top, lessThan(0));
      final card = SummonVideoLayout.place(SummonVideoLayout.card, v);
      expect(card.top, greaterThan(0));
      expect(card.bottom, lessThan(1180));
    });

    test('切るとカードがはみ出す画面（iPad の横向き）では、動画全体を収める', () {
      const screen = Size(1366, 1024);
      final v = SummonVideoLayout.videoRect(screen);
      expect(v.height, closeTo(1024, 0.01));
      expect(v.left, greaterThan(0));
      final card = SummonVideoLayout.place(SummonVideoLayout.card, v);
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.bottom, lessThanOrEqualTo(1024));
    });

    test('文字の面はカードの内側にある', () {
      final v = SummonVideoLayout.videoRect(const Size(393, 852));
      final card = SummonVideoLayout.place(SummonVideoLayout.card, v);
      final panel = SummonVideoLayout.place(SummonVideoLayout.panel, v);
      expect(card.contains(panel.topLeft), isTrue);
      expect(card.contains(panel.bottomRight), isTrue);
    });

    test('止まったカードが下のボタンにかかるときは、上へ寄せて間に収める', () {
      const screen = Size(393, 852);
      final v = SummonVideoLayout.videoRect(screen);
      final card = SummonVideoLayout.place(SummonVideoLayout.card, v);
      // かからなければ動かさない。
      final still = SummonVideoLayout.settle(card, top: 100, bottom: 700);
      expect(still.scale, 1);
      expect(still.shift, Offset.zero);
      // 少しかかるなら縮めずに上へ。
      final up = SummonVideoLayout.settle(card, top: 100, bottom: 600);
      expect(up.scale, 1);
      expect(card.bottom + up.shift.dy, closeTo(600, 0.01));
      // 間が狭ければ縮めて、上下ちょうどに。横の中心は動かさない。
      final fit = SummonVideoLayout.settle(card, top: 120, bottom: 560);
      Offset map(Offset p) => p * fit.scale + fit.shift;
      expect(map(card.topCenter).dy, closeTo(120, 0.01));
      expect(map(card.bottomCenter).dy, closeTo(560, 0.01));
      expect(map(card.center).dx, closeTo(card.center.dx, 0.01));
    });

    test('時間割は handoff.json と同じ', () {
      expect(
        SummonVideoLayout.holdAt(Rarity.n),
        const Duration(microseconds: 2933333),
      );
      expect(
        SummonVideoLayout.lastFrameAt(Rarity.ssr),
        const Duration(microseconds: 5666667),
      );
      for (final r in Rarity.values) {
        expect(
          SummonVideoLayout.replayFromFrame[r]!,
          lessThan(SummonVideoLayout.holdFromFrame[r]!),
        );
      }
    });
  });

  testWidgets('レア度の動画が流れ、止まるコマで文字が重なり、ボタンが出る', (tester) async {
    phone(tester);
    final name = _nameWith(Rarity.sr);
    await draw(tester, name);

    expect(fake.assets.single, 'assets/summon/summon-sr.mp4');
    expect(fake.playing, isTrue);
    expect(fake.seeks, isEmpty);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(_panelOpacity(tester), 0);

    // 止まるコマの手前ではまだ出さない。
    fake.position = const Duration(milliseconds: 2800);
    await tester.pump(const Duration(milliseconds: 150));
    expect(_panelOpacity(tester), 0);

    fake.position = SummonVideoLayout.holdAt(Rarity.sr);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_panelOpacity(tester), 1);
    final card = NameCard.forName(name);
    expect(find.text(keepPhrases(card.zensei.answer)), findsWidgets);
    expect(find.text('画像で保存・共有'), findsOneWidget);
    expect(await SeenCards.contains(name), isTrue);
  });

  testWidgets('どこを押しても最後のコマへ飛ぶ', (tester) async {
    phone(tester);
    await draw(tester, _nameWith(Rarity.ssr));
    fake.position = const Duration(milliseconds: 600);
    await tester.pump(const Duration(milliseconds: 150));

    await tester.tapAt(const Offset(60, 700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fake.playing, isFalse);
    expect(fake.seeks.last, SummonVideoLayout.lastFrameAt(Rarity.ssr));
    expect(_panelOpacity(tester), 1);
  });

  testWidgets('流れはじめて 2 秒で「タップで飛ばす」が出て、止まると消える', (tester) async {
    phone(tester);
    await draw(tester, _nameWith(Rarity.sr));
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byKey(const Key('summonSkipHint')),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    expect(opacity(), 0);
    await tester.pump(const Duration(seconds: 2));
    expect(opacity(), 1);
    expect(find.text('タップで飛ばす'), findsOneWidget);

    fake.position = SummonVideoLayout.holdAt(Rarity.sr);
    await tester.pump(const Duration(milliseconds: 150));
    expect(opacity(), 0);
  });

  testWidgets('同じ名前の 2 回目は、カードが降りてくる所から流す', (tester) async {
    phone(tester);
    final name = _nameWith(Rarity.r);
    SharedPreferences.setMockInitialValues({
      'neta_maker_seen_cards_v1': [name],
    });
    await draw(tester, name);
    expect(fake.seeks.first, SummonVideoLayout.replayAt(Rarity.r));
    expect(fake.playing, isTrue);
  });

  testWidgets('効果音オフなら音量 0 で流し、画面の上で切り替えるとすぐ効く', (tester) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({
      'neta_maker_summon_sound_v1': false,
    });
    await SummonSound.load();
    await draw(tester, _nameWith(Rarity.n));
    expect(fake.volumes.last, 0);

    await tester.tap(find.byKey(const Key('soundToggle')));
    await tester.pump();
    expect(fake.volumes.last, 1);
    expect(SummonSound.on.value, isTrue);
  });

  testWidgets('動きを減らす設定では動画を使わず、すぐに表が出る', (tester) async {
    phone(tester);
    await draw(tester, _nameWith(Rarity.ssr), reduce: true);
    expect(fake.created, 0);
    expect(find.byType(SummonVideoStage), findsNothing);
    expect(find.byType(CardReveal), findsOneWidget);
    expect(find.byKey(const Key('tradingCard')), findsOneWidget);
  });

  testWidgets('動画が読めないときは Flutter の動きで出す', (tester) async {
    phone(tester);
    fake.fail = true;
    await draw(tester, _nameWith(Rarity.sr));
    expect(find.byType(SummonVideoStage), findsNothing);
    expect(find.byType(CardReveal), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('画像で保存・共有'), findsOneWidget);
  });
}
