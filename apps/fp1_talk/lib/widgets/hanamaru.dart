import 'dart:math' as math;

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import '../today.dart';

/// 赤ペンの花丸（丸を3重に、少しずつずらして描く）
class Hanamaru extends StatelessWidget {
  const Hanamaru({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _HanamaruPainter()));
}

class _HanamaruPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()
      ..color = Palette.hanamaru
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.6, r * 0.13);
    final path = Path();
    // 外から内へ巻く渦。最後に少しはね上げる
    const turns = 2.6;
    const steps = 80;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final a = -math.pi / 2 + t * turns * 2 * math.pi;
      final rr = r * (0.92 - 0.5 * t);
      final p = c + Offset(math.cos(a) * rr * 1.05, math.sin(a) * rr * 0.92);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 正解数を 0 から数え上げて見せる
class TodayScore extends StatefulWidget {
  const TodayScore({super.key, required this.correct, required this.total});
  final int correct;
  final int total;

  @override
  State<TodayScore> createState() => _TodayScoreState();
}

class _TodayScoreState extends State<TodayScore> {
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _shown = widget.correct);
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: '正解 ${widget.correct} / ${widget.total}問',
        excludeSemantics: true,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('正解 ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.inkSoft)),
            CountUp(
              value: _shown,
              duration: const Duration(milliseconds: 900),
              style: const TextStyle(fontSize: 56, height: 1.1, fontWeight: FontWeight.w900, color: Palette.primary, fontFeatures: [FontFeature.tabularFigures()]),
            ),
            Text(' / ${widget.total}問', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.inkSoft)),
          ],
        ),
      );
}

/// 続けた日数を花丸の数で（今日を含む。7つまで並べ、それより多い日は数で）
class TodayStreak extends StatefulWidget {
  const TodayStreak({super.key, required this.userId, required this.day});
  final String userId;
  final String day;

  @override
  State<TodayStreak> createState() => _TodayStreakState();
}

class _TodayStreakState extends State<TodayStreak> {
  int? _streak;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // 花丸の日はホームに戻ったときに記録するので、ここでは今日を足して数える
    final days = {...await Today.doneDays(widget.userId), widget.day}.toList();
    if (mounted) setState(() => _streak = Today.streak(days, widget.day));
  }

  @override
  Widget build(BuildContext context) {
    final s = _streak;
    // 1日目は上の大きな花丸だけ
    if (s == null || s < 2) return const SizedBox.shrink();
    final marks = s.clamp(1, 7);
    return Semantics(
      label: '$s日つづいています',
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < marks; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: i == marks - 1 ? const PopIn(child: Hanamaru(size: 26)) : const Hanamaru(size: 26),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text('$s日つづいています', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.hanamaru)),
        ],
      ),
    );
  }
}
