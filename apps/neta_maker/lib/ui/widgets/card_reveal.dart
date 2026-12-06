import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/name_card.dart';
import 'trading_card.dart';

/// 召喚動画（Blender の全画面動画、reports/2026-12-07-app-quality/gacha-fx/neta_maker）の
/// 最後のコマでのカードの位置。値は画面に対する割合（左上が原点）、handoff.json の写し。
///
/// 動画に差し替えるときは、[CardReveal] の中だけを変える:
/// レア度ごとの動画（R・SR・SSR、N は R を使うか別に描く）を全画面で流し、
/// [holdFromFrame] のコマで止まったら、[panel] の位置に [CardPanel] を重ねる。
/// 呼ぶ側（CardScreen）は今のまま、`onRevealed` を待つだけでよい。
class SummonVideoLayout {
  SummonVideoLayout._();

  static const videoSize = Size(720, 1280);
  static const fps = 30;
  static const holdFromFrame = {Rarity.r: 88, Rarity.sr: 88, Rarity.ssr: 152};

  /// カード全体（縁を含む）。
  static const card = Rect.fromLTWH(0.1379, 0.1652, 0.7242, 0.569);

  /// 生成りの面（文字を置く所）。
  static const panel = Rect.fromLTWH(0.1737, 0.1852, 0.6526, 0.5288);
  static const cardCornerRadiusRatio = 0.0722;
}

/// カードを出す所はここだけ。裏向きで降りてきて回って表を向き、箔の光が走る。
/// SSR は虹の光と紙吹雪。光の色は召喚動画の陣と同じ（R 青・SR 金・SSR 虹）。
///
/// [front] は表に出す中身（画像に撮るための RepaintBoundary を含めてよい）。
/// 箔の光は [front] の外に重ねるので、撮った画像には入らない。
/// 途中で触ると最後まで飛ばす。「動きを減らす」設定ではすぐに表を出す。
class CardReveal extends StatefulWidget {
  const CardReveal({
    super.key,
    required this.rarity,
    required this.front,
    this.onRevealed,
  });

  final Rarity rarity;
  final Widget front;

  /// 表を向いた瞬間に 1 回だけ呼ぶ。
  final VoidCallback? onRevealed;

  @override
  State<CardReveal> createState() => _CardRevealState();
}

class _CardRevealState extends State<CardReveal>
    with SingleTickerProviderStateMixin {
  // 0〜0.15 降りる、0.15〜0.68 回る、0.68〜1 箔の光。
  static const _dropEnd = 0.15;
  static const _spinEnd = 0.68;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.rarity == Rarity.ssr ? 3000 : 2600),
  )..addListener(_onTick);

  bool _revealed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  void _onTick() {
    if (!_revealed && _c.value >= _spinEnd) {
      _revealed = true;
      // 描画の途中で Overlay に足さないよう、次のコマで知らせる。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (widget.rarity) {
          case Rarity.ssr:
            final box = context.findRenderObject() as RenderBox?;
            Celebration.burst(
              context,
              colors: RarityStyle.confetti,
              origin: box == null || !box.hasSize
                  ? null
                  : box.localToGlobal(box.size.center(Offset.zero)),
            );
          case Rarity.sr:
            HapticFeedback.mediumImpact();
          case Rarity.r || Rarity.n:
            HapticFeedback.lightImpact();
        }
        widget.onRevealed?.call();
      });
    }
  }

  void _skip() {
    if (_c.value < 1) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _phase(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final style = RarityStyle.of(widget.rarity);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final drop = Curves.easeOutBack.transform(_phase(t, 0, _dropEnd));
          final spin = Curves.easeOutCubic.transform(
            _phase(t, _dropEnd, _spinEnd),
          );
          final foil = Curves.easeInOut.transform(_phase(t, _spinEnd, 1));
          // 裏（π）から 2 回半まわって表（6π）で止まる。
          final angle = math.pi + spin * 5 * math.pi;
          final showFront = math.cos(angle) >= 0;
          final glow = widget.rarity == Rarity.n
              ? 0.0
              : (spin * 1.4).clamp(0.0, 1.0) * (1 - foil * 0.35);

          final face = showFront
              ? Stack(
                  children: [
                    widget.front,
                    if (foil > 0 && foil < 1)
                      Positioned.fill(child: _Foil(progress: foil)),
                  ],
                )
              : const CardBack();

          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (glow > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: glow,
                      child: Transform.scale(
                        scale: 1.25,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: _Glow(
                            colors: style.glow,
                            turn: widget.rarity == Rarity.ssr ? t : 0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Opacity(
                opacity: _phase(t, 0, _dropEnd * 0.6),
                child: Transform.translate(
                  offset: Offset(0, (1 - drop) * -60),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..rotateY(angle)
                      ..scaleByDouble(0.8 + 0.2 * drop, 0.8 + 0.2 * drop, 1, 1),
                    child: face,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 箔の光沢。斜めの帯が左から右へ走る。
class _Foil extends StatelessWidget {
  const _Foil({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final x = -1.6 + progress * 3.2;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, c) => ClipRRect(
          // カードの角（設計の 14 / 300）に合わせる。
          borderRadius: BorderRadius.circular(c.maxWidth * 14 / 300),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(x - 0.6, -1),
                end: Alignment(x + 0.6, 1),
                colors: const [
                  Color(0x00FFFFFF),
                  Color(0x99FFFFFF),
                  Color(0xAAFFE9A8),
                  Color(0x00FFFFFF),
                ],
                stops: const [0.3, 0.48, 0.54, 0.7],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// カードの後ろの光。SSR は虹がゆっくり回る。
class _Glow extends StatelessWidget {
  const _Glow({required this.colors, required this.turn});

  final List<Color> colors;
  final double turn;

  @override
  Widget build(BuildContext context) {
    final Gradient gradient = colors.length > 1
        ? SweepGradient(
            colors: colors,
            transform: GradientRotation(turn * math.pi * 2),
          )
        : RadialGradient(colors: [colors.first, colors.first.withAlpha(0)]);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(40),
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: colors.first.withAlpha(140),
            blurRadius: 40,
            spreadRadius: 6,
          ),
        ],
      ),
      child: const SizedBox.expand(),
    );
  }
}
