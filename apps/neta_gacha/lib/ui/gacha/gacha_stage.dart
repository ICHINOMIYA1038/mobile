import 'dart:async';
import 'dart:math' as math;

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../models/rarity.dart';
import 'gacha_fx.dart';
import 'machine_painter.dart';

/// 札を置く場所（舞台の大きさに対する割合）。Flutter の演出と、動画のあとに戻ってきたときの札。
/// 動画の札の位置は [GachaFxSpec] が持つ（全画面の動画に対する割合）。
const kCardSlot = Rect.fromLTWH(0.05, 0.12, 0.90, 0.66);

/// ガチャの結果を出す所。ここ 1 か所で「ノブ → 揺れ → カプセルが落ちる → 割れる → 札」
/// を演じる。
///
/// [fx] に読み込み済みの動画があれば、レア度の動画を全画面で流し（[GachaFxRoute]）、
/// 閉じたらここで札を出す。動きを減らす設定・動画がまだ読めていないときは Flutter の演出。
/// 外から見た約束（[drawSequence] が増えたら最初から演じ、終わったら [onRevealed]）は同じ。
class GachaStage extends StatefulWidget {
  const GachaStage({
    super.key,
    required this.drawSequence,
    required this.card,
    required this.capsuleColor,
    this.rarity = Rarity.n,
    this.fx,
    this.face,
    this.onKnob,
    this.onRevealed,
    this.onFxAction,
  });

  final Rarity rarity;

  /// 全画面の演出動画。null なら Flutter の演出だけ（配信モードなど）。
  final GachaFxLibrary? fx;

  /// 動画の札に重ねる文字。
  final Widget? face;

  /// 抽選の通し番号。増えるたびに演出を最初から再生する。0 はまだ引いていない。
  final int drawSequence;

  /// 演出の最後に出す札。null なら機械だけ。
  final Widget? card;
  final Color capsuleColor;

  /// 札が出ていないときに機械（ノブ）を押した・回した。
  final VoidCallback? onKnob;

  /// 札が出きった。
  final VoidCallback? onRevealed;

  /// 全画面の演出の最後で「話した」「もう 1 回」が押された。札が出きる前（閉じた直後）に呼ぶ。
  final ValueChanged<GachaFxAction>? onFxAction;

  /// 演出の長さ。配信のテンポを止めないよう 2 秒ほど。
  static const duration = Duration(milliseconds: 2100);

  @override
  State<GachaStage> createState() => _GachaStageState();
}

/// 時間割（0〜1、全体 2.1 秒に対する割合）。
class _T {
  static const knobEnd = 900 / 2100;
  static const shakeStart = 350 / 2100;
  static const shakeEnd = 1150 / 2100;
  static const dropStart = 900 / 2100;
  static const dropEnd = 1450 / 2100;
  static const openStart = 1450 / 2100;
  static const openEnd = 1700 / 2100;
  static const cardStart = 1550 / 2100;
}

double _seg(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

class _GachaStageState extends State<GachaStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: GachaStage.duration,
    value: widget.drawSequence == 0 ? 0 : 1,
  )..addStatusListener(_onStatus);

  bool _dropHapticDone = false;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    // 動きを減らす設定では build の途中（didUpdateWidget）で終わるので、親の setState は次のフレームで。
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onRevealed?.call(),
      );
    } else {
      widget.onRevealed?.call();
    }
  }

  @override
  void didUpdateWidget(covariant GachaStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.drawSequence != oldWidget.drawSequence &&
        widget.drawSequence > 0) {
      _play();
    }
  }

  void _play() {
    _dropHapticDone = false;
    // 上に配信モードが開いている間に引いたときも、演出を流さず札だけ置く
    // （流すと配信モードの上に全画面の動画が出てしまう）。
    final behind = !(ModalRoute.isCurrentOf(context) ?? true);
    if (MediaQuery.disableAnimationsOf(context) || behind) {
      _c.value = 0;
      _c.value = 1; // 終わりの通知は _onStatus から
      return;
    }
    HapticFeedback.selectionClick();
    final clip = widget.fx?.clipFor(widget.rarity);
    final face = widget.face;
    if (clip != null && face != null) {
      _playVideo(widget.fx!, clip, face);
      return;
    }
    _c.forward(from: 0);
  }

  /// 動画を全画面で流し、閉じたら札だけをここで弾ませて出す。
  void _playVideo(GachaFxLibrary fx, GachaFxClip clip, Widget face) {
    _c.value = 0; // 前の札を隠す（build の途中なので通知は出ない）
    _videoPlaying = true;
    _dropHapticDone = true; // 落ちる振動は動画の中で済んでいる
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final withSound = await fx.soundEnabled();
      if (!mounted) return;
      final action = await Navigator.of(
        context,
      ).push(GachaFxRoute(clip: clip, withSound: withSound, face: face));
      unawaited(clip.rewind());
      if (!mounted) return;
      if (action != null) widget.onFxAction?.call(action);
      setState(() => _videoPlaying = false);
      _c.forward(from: _T.cardStart);
    });
  }

  /// 全画面の動画を流している間は、ここの札を出さない。
  bool _videoPlaying = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final scale = math.min(
          size.width * 0.74 / machineUnitSize.width,
          size.height * 0.94 / machineUnitSize.height,
        );
        final machineSize = machineUnitSize * scale;
        final machineRect = Rect.fromLTWH(
          (size.width - machineSize.width) / 2,
          (size.height - machineSize.height) / 2,
          machineSize.width,
          machineSize.height,
        );
        // iPad では札が横いっぱいに伸びて 1 行が長くなるので、幅を読みやすい所で止めて中央に置く。
        final slotWidth = math.min(
          kCardSlot.width * size.width,
          readableMaxWidth - 40,
        );
        final slot = Rect.fromLTWH(
          (size.width - slotWidth) / 2,
          kCardSlot.top * size.height,
          slotWidth,
          kCardSlot.height * size.height,
        );

        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = widget.drawSequence == 0 ? 0.0 : _c.value;
            final hasCard =
                widget.card != null &&
                widget.drawSequence > 0 &&
                !_videoPlaying;
            final cardT = hasCard ? _seg(t, _T.cardStart, 1) : 0.0;

            // カプセルの落ちる先（機械の左下の手前）。
            final chute = machineRect.topLeft + machineChuteCenter * scale;
            final landing = machineRect.topLeft + const Offset(52, 352) * scale;
            final dropT = _seg(t, _T.dropStart, _T.dropEnd);
            if (dropT > 0.92 && !_dropHapticDone && _c.isAnimating) {
              _dropHapticDone = true;
              HapticFeedback.lightImpact();
            }
            final hop = math.sin(math.min(dropT, 0.7) / 0.7 * math.pi) * 70;
            final bounce = Curves.bounceOut.transform(dropT);
            final capsulePos = Offset(
              chute.dx +
                  (landing.dx - chute.dx) * Curves.easeOut.transform(dropT),
              chute.dy + (landing.dy - chute.dy) * bounce - hop * scale,
            );
            final openT = Curves.easeOut.transform(
              _seg(t, _T.openStart, _T.openEnd),
            );
            final capsuleSize = 60 * scale;
            final showDrop = hasCard && dropT > 0 && openT < 1;

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: hasCard ? null : widget.onKnob,
              onPanEnd: hasCard ? null : (_) => widget.onKnob?.call(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _MachineLayer(
                    rect: machineRect,
                    t: t,
                    dim: hasCard ? Curves.easeOut.transform(cardT) : 0,
                  ),
                  if (showDrop)
                    Positioned(
                      left: capsulePos.dx - capsuleSize / 2,
                      top: capsulePos.dy - capsuleSize / 2,
                      width: capsuleSize,
                      height: capsuleSize,
                      child: Transform.rotate(
                        angle: dropT * math.pi * 1.8,
                        child: CustomPaint(
                          painter: DropCapsulePainter(
                            color: widget.capsuleColor,
                            open: openT,
                          ),
                        ),
                      ),
                    ),
                  if (hasCard && cardT > 0)
                    Positioned.fromRect(
                      rect: slot,
                      child: _CardPop(
                        t: cardT,
                        from: landing - slot.center,
                        width: slot.width,
                        child: widget.card!,
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _MachineLayer extends StatelessWidget {
  const _MachineLayer({required this.rect, required this.t, required this.dim});

  final Rect rect;
  final double t;

  /// 0〜1。札が出たら機械を薄くして、札を読みやすくする。
  final double dim;

  @override
  Widget build(BuildContext context) {
    final knobT = const Cubic(0.5, 0, 0.3, 1).transform(_seg(t, 0, _T.knobEnd));
    final shake = _seg(t, _T.shakeStart, _T.shakeEnd);
    final env = math.sin(shake * math.pi);
    final dx = math.sin(shake * math.pi * 8) * 6 * env;
    final rot = math.sin(shake * math.pi * 8) * 0.018 * env;
    final jiggle = t > 0 && t < _T.shakeEnd ? _seg(t, 0, _T.shakeEnd) : 0.0;

    return Positioned.fromRect(
      rect: rect,
      child: Opacity(
        opacity: 1 - dim * 0.8,
        child: Transform.translate(
          offset: Offset(dx, 0),
          child: Transform.rotate(
            angle: rot,
            alignment: Alignment.bottomCenter,
            child: CustomPaint(
              size: rect.size,
              painter: MachinePainter(
                knobAngle: knobT * math.pi * 4, // 2 回転
                jiggle: jiggle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// カプセルの位置から札が飛び出して、少し傾いて止まる。
class _CardPop extends StatelessWidget {
  const _CardPop({
    required this.t,
    required this.from,
    required this.width,
    required this.child,
  });

  final double t;
  final Offset from;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final e = Curves.easeOutBack.transform(t);
    final move = Curves.easeOutCubic.transform(t);
    return Opacity(
      opacity: (t * 3).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: from * (1 - move),
        child: Transform.rotate(
          angle: -0.2 * (1 - e),
          child: Transform.scale(
            scale: 0.2 + 0.8 * e,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: width,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 28, 16, 30),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
