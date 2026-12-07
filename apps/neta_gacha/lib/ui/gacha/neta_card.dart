import 'dart:async';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../models/rarity.dart';
import '../theme.dart';
import '../widgets/timer_sheet.dart';
import 'gacha_fx.dart';
import 'machine_painter.dart';

/// 朱肉の色（「話した」の印）。
const shu = Color(0xFFC8321F);
const _paper = Color(0xFFFFFDF6);
const _sceneColor = Color(0xFFE5502F);

/// ガチャから出てくる札。場面の名前・ネタの本文・30 秒の時計・「話した」の印。
class NetaCard extends StatelessWidget {
  const NetaCard({
    super.key,
    required this.sceneLabel,
    required this.text,
    required this.talked,
    this.rarity,
    this.showTimer = true,
    this.fontSize = 26,
  });

  final String sceneLabel;
  final String text;
  final bool talked;

  /// R 以上なら場面の名前の横に小さく出す（N は出さない）。
  final Rarity? rarity;
  final bool showTimer;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.021, // 約 -1.2 度。印刷物っぽさを消す
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
            decoration: BoxDecoration(
              color: _paper,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: machineInk, width: 3),
              boxShadow: const [
                BoxShadow(color: machineInk, offset: Offset(6, 6)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      sceneLabel,
                      style: const TextStyle(
                        fontFamily: uiFontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _sceneColor,
                      ),
                    ),
                    if (rarity != null && rarity != Rarity.n) ...[
                      const SizedBox(width: 8),
                      RarityBadge(rarity!, size: 11),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: TextStyle(
                    fontFamily: handwritingFontFamily,
                    fontSize: fontSize,
                    height: 1.45,
                    color: machineInk,
                  ),
                ),
              ],
            ),
          ),
          if (showTimer)
            const Positioned(right: -12, top: -24, child: TalkTimerBadge()),
          Positioned(
            right: -18,
            bottom: -34,
            child: talked
                ? const PopIn(rotation: 0.4, child: TalkedStamp(size: 70))
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// 動画の札に重ねる文字だけ（枠・時計・印は動画の札と画面の札に任せる）。
class NetaCardFace extends StatelessWidget {
  const NetaCardFace({
    super.key,
    required this.sceneLabel,
    required this.text,
    this.fontSize = 30,
  });

  final String sceneLabel;
  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          sceneLabel,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: uiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _sceneColor,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: handwritingFontFamily,
            fontSize: fontSize,
            height: 1.4,
            color: machineInk,
          ),
        ),
      ],
    );
  }
}

/// 朱の丸い印「話した」。
class TalkedStamp extends StatelessWidget {
  const TalkedStamp({super.key, this.size = 80, this.label = '話した'});

  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.24,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _paper.withValues(alpha: 0.85),
          border: Border.all(color: shu, width: size * 0.06),
        ),
        // 印は丸の大きさに合わせた絵なので、端末の文字の大きさでは拡げない（拡げると 2 行に割れて欠ける）。
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontFamily: uiFontFamily,
            fontWeight: FontWeight.w900,
            fontSize: size * (label.length == 1 ? 0.42 : 0.23),
            color: shu,
          ),
        ),
      ),
    );
  }
}

/// 30 秒の話す時計。札が出たときから数え、押すとやり直し、長押しで長さを選ぶ。
class TalkTimerBadge extends StatefulWidget {
  const TalkTimerBadge({super.key, this.seconds = 30});

  final int seconds;

  @override
  State<TalkTimerBadge> createState() => _TalkTimerBadgeState();
}

class _TalkTimerBadgeState extends State<TalkTimerBadge> {
  late int _left = widget.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    setState(() => _left = widget.seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = (_left - 1).clamp(0, widget.seconds));
      if (_left == 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _left == 0;
    return Semantics(
      button: true,
      label: '話す時計 残り$_left秒。押すとやり直し',
      child: GestureDetector(
        onTap: _start,
        onLongPress: () => TimerSheet.show(context),
        child: Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? shu : machineInk,
            border: Border.all(color: machineCream, width: 4),
          ),
          child: done
              ? const Icon(Icons.replay_rounded, color: Colors.white, size: 24)
              : Text(
                  '$_left',
                  style: const TextStyle(
                    fontFamily: uiFontFamily,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
        ),
      ),
    );
  }
}
