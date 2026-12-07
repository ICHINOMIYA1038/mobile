import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../data/summon_prefs.dart';
import '../../logic/name_card.dart';
import 'card_reveal.dart';
import 'trading_card.dart';

/// 召喚の動画を全画面で流し、カードが止まったら文字の面（[CardPanel]）を重ねる。
///
/// - 音は動画に入っている。効果音オフは音量 0 にするだけ（[SummonSound.on]）
/// - どこを押しても最後のコマへ飛ぶ
/// - 同じ名前の 2 回目からは、カードが降りてくる所から流す
/// - 動画が読めなければ [onFailed] を呼ぶ（呼ぶ側が Flutter の動きに切り替える）
///
/// [shareCard] は画像に撮るためのカード（RepaintBoundary を含む）。動画の下、
/// カードと同じ位置に置く。見えないが描かれているので、そのまま画像にできる。
class SummonVideoStage extends StatefulWidget {
  const SummonVideoStage({
    super.key,
    required this.card,
    required this.shareCard,
    this.onRevealed,
    this.onFailed,
    this.loadTimeout = const Duration(seconds: 4),
    this.safeTop = 0,
    this.safeBottom = 0,
  });

  final NameCard card;
  final Widget shareCard;

  /// 文字の面を出した瞬間に 1 回だけ呼ぶ。
  final VoidCallback? onRevealed;
  final VoidCallback? onFailed;
  final Duration loadTimeout;

  /// カードが止まったあと、カードを置いてよい範囲（上の戻るボタンの下〜下のボタンの上）。
  /// 画面の上端・下端からの距離。カードがかかるときだけ動画ごと寄せる。
  final double safeTop;
  final double safeBottom;

  @override
  State<SummonVideoStage> createState() => _SummonVideoStageState();
}

class _SummonVideoStageState extends State<SummonVideoStage> {
  late final Rarity _rarity = widget.card.rarity;
  late final VideoPlayerController _c = VideoPlayerController.asset(
    SummonVideoLayout.video(_rarity),
  );

  bool _ready = false;
  bool _framesShowing = false;
  bool _held = false;
  bool _skipRequested = false;
  bool _failed = false;
  Duration _startAt = Duration.zero;

  /// 流れはじめて少したったら「タップで飛ばす」を出す（押すと飛ばせることが画面に無かった）。
  bool _skipHint = false;
  Timer? _skipHintTimer;

  @override
  void initState() {
    super.initState();
    SummonSound.on.addListener(_applyVolume);
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final seen = SeenCards.contains(widget.card.name);
      await _c.initialize().timeout(widget.loadTimeout);
      if (_c.value.hasError) throw StateError('video error');
      await SummonSound.followSilentSwitch();
      await _applyVolume();
      final replay = await seen;
      // 画面が横から入ってくる途中で始めると冒頭が見えないので、入り終わるのを待つ。
      await _routeSettled();
      if (!mounted) return;
      _c.addListener(_onTick);
      setState(() => _ready = true);
      if (_skipRequested) {
        await _jumpToEnd();
        return;
      }
      if (replay) {
        _startAt = SummonVideoLayout.replayAt(_rarity);
        await _c.seekTo(_startAt);
      }
      if (!mounted || _held) return;
      _skipHintTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && !_held) setState(() => _skipHint = true);
      });
      await _c.play();
    } catch (_) {
      _fail();
    }
  }

  Future<void> _routeSettled() async {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      return;
    }
    final done = Completer<void>();
    void listener(AnimationStatus s) {
      if (s == AnimationStatus.completed && !done.isCompleted) done.complete();
    }

    animation.addStatusListener(listener);
    await done.future.timeout(
      const Duration(milliseconds: 800),
      onTimeout: () {},
    );
    animation.removeStatusListener(listener);
  }

  Future<void> _applyVolume() async {
    if (!_c.value.isInitialized) return;
    try {
      await _c.setVolume(SummonSound.on.value ? 1 : 0);
    } catch (_) {}
  }

  void _onTick() {
    final v = _c.value;
    if (v.hasError) {
      _fail();
      return;
    }
    // 最初のコマが映るまでは、下に敷いた静止画（同じコマ）を見せておく。
    if (!_framesShowing && v.isPlaying && v.position > _startAt) {
      setState(() => _framesShowing = true);
    }
    if (!_held && v.position >= SummonVideoLayout.holdAt(_rarity)) _reveal();
  }

  void _skip() {
    if (_failed || _held) return;
    if (!_ready) {
      _skipRequested = true;
      return;
    }
    unawaited(_jumpToEnd());
  }

  Future<void> _jumpToEnd() async {
    try {
      await _c.pause();
      await _c.seekTo(SummonVideoLayout.lastFrameAt(_rarity));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _framesShowing = true);
    _reveal();
  }

  void _reveal() {
    if (_held || !mounted) return;
    setState(() => _held = true);
    switch (_rarity) {
      case Rarity.ssr:
        HapticFeedback.heavyImpact();
      case Rarity.sr:
        HapticFeedback.mediumImpact();
      case Rarity.r || Rarity.n:
        HapticFeedback.lightImpact();
    }
    unawaited(SeenCards.add(widget.card.name));
    widget.onRevealed?.call();
  }

  void _fail() {
    if (_failed || !mounted) return;
    _failed = true;
    widget.onFailed?.call();
  }

  @override
  void dispose() {
    _skipHintTimer?.cancel();
    SummonSound.on.removeListener(_applyVolume);
    _c.removeListener(_onTick);
    unawaited(_c.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      key: const Key('summonStage'),
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      child: LayoutBuilder(
        builder: (context, box) {
          final video = SummonVideoLayout.videoRect(box.biggest);
          final card = SummonVideoLayout.place(SummonVideoLayout.card, video);
          final panel = SummonVideoLayout.place(SummonVideoLayout.panel, video);
          final fit = _held
              ? SummonVideoLayout.settle(
                  card,
                  top: widget.safeTop + 8,
                  bottom: box.maxHeight - widget.safeBottom - 8,
                )
              : (scale: 1.0, shift: Offset.zero);
          final stage = Stack(
            children: [
              // 画像に撮るためのカード。上の色と動画に隠れて見えない。
              Positioned.fromRect(rect: card, child: widget.shareCard),
              const Positioned.fill(
                child: ColoredBox(color: SummonVideoLayout.backdrop),
              ),
              Positioned.fromRect(
                rect: video,
                child: Image.asset(
                  SummonVideoLayout.poster(_rarity),
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                ),
              ),
              if (_ready)
                Positioned.fromRect(
                  rect: video,
                  child: AnimatedOpacity(
                    opacity: _framesShowing ? 1 : 0,
                    duration: Duration(milliseconds: reduce ? 0 : 120),
                    child: VideoPlayer(_c),
                  ),
                ),
              Positioned.fromRect(
                rect: panel,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _held ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: SummonPanel(card: widget.card),
                  ),
                ),
              ),
            ],
          );
          final moving = TweenAnimationBuilder<Matrix4>(
            tween: Matrix4Tween(
              end: Matrix4.identity()
                ..translateByDouble(fit.shift.dx, fit.shift.dy, 0, 1)
                ..scaleByDouble(fit.scale, fit.scale, 1, 1),
            ),
            duration: Duration(milliseconds: reduce ? 0 : 420),
            curve: Curves.easeOutCubic,
            builder: (context, m, child) =>
                Transform(transform: m, child: child),
            child: stage,
          );
          return Stack(
            children: [
              Positioned.fill(child: moving),
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.paddingOf(context).bottom + 28,
                child: _SkipHint(shown: _skipHint && !_held),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SkipHint extends StatelessWidget {
  const _SkipHint({required this.shown});

  final bool shown;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          child: Center(
            child: Container(
              key: const Key('summonSkipHint'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0x80000000),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.touch_app_rounded, size: 16, color: Colors.white),
                  SizedBox(width: 4),
                  Text(
                    'タップで飛ばす',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 動画の生成りの面に重ねる文字。[CardFrame] の内側（280 幅）と同じ組みで描き、
/// 面の大きさに合わせて全体を縮める。縦横比のわずかな差は高さで吸収する（歪ませない）。
class SummonPanel extends StatelessWidget {
  const SummonPanel({super.key, required this.card});

  final NameCard card;

  /// [CardFrame] の内側の幅（300 − 縁 10 × 2）。
  static const designWidth = 280.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final scale = c.maxWidth / designWidth;
        final height = c.maxHeight / scale;
        return ClipRRect(
          key: const Key('summonPanel'),
          borderRadius: BorderRadius.circular(6 * scale),
          child: FittedBox(
            fit: BoxFit.fill,
            child: MediaQuery.withNoTextScaling(
              child: SizedBox(
                width: designWidth,
                height: height,
                child: CardPanel(card: card),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 効果音のオン・オフ。押すとすぐ音量に効き、次からも覚えておく。
class SoundToggleButton extends StatelessWidget {
  const SoundToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SummonSound.on,
      builder: (context, on, _) => IconButton(
        key: const Key('soundToggle'),
        tooltip: on ? '効果音を消す' : '効果音を鳴らす',
        icon: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded),
        onPressed: () => SummonSound.set(!on),
      ),
    );
  }
}
