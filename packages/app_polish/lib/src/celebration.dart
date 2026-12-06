import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 紙吹雪を Overlay に出す。全問正解・目標達成などの「うまくいった瞬間」に使う。
class Celebration {
  Celebration._();

  static const _defaultColors = [
    Color(0xFFFF5A5F),
    Color(0xFFFFC23D),
    Color(0xFF3DC98A),
    Color(0xFF3D8BFF),
    Color(0xFFB65CFF),
  ];

  /// 紙吹雪を約 1.2 秒出し、HapticFeedback.mediumImpact を鳴らす。
  /// [origin] は画面（Overlay）上の座標。省略時は画面の中央やや上。
  /// 「動きを減らす」設定のときは振動だけで紙吹雪は出さない。
  static void burst(
    BuildContext context, {
    Offset? origin,
    List<Color>? colors,
  }) {
    HapticFeedback.mediumImpact();
    if (MediaQuery.disableAnimationsOf(context)) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: _ConfettiLayer(
          origin: origin,
          colors: (colors == null || colors.isEmpty) ? _defaultColors : colors,
          onDone: () {
            if (entry.mounted) entry.remove();
          },
        ),
      ),
    );
    overlay.insert(entry);
  }
}

class _Particle {
  _Particle(math.Random r, this.color)
    : vx = (r.nextDouble() - 0.5) * 700,
      vy = -300 - r.nextDouble() * 550,
      spin = (r.nextDouble() - 0.5) * 14,
      angle = r.nextDouble() * math.pi,
      w = 6 + r.nextDouble() * 5,
      h = 3 + r.nextDouble() * 4;

  final Color color;
  final double vx, vy, spin, angle, w, h;
}

class _ConfettiLayer extends StatefulWidget {
  const _ConfettiLayer({
    required this.origin,
    required this.colors,
    required this.onDone,
  });

  final Offset? origin;
  final List<Color> colors;
  final VoidCallback onDone;

  @override
  State<_ConfettiLayer> createState() => _ConfettiLayerState();
}

class _ConfettiLayerState extends State<_ConfettiLayer>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 1200);

  late final AnimationController _controller =
      AnimationController(vsync: this, duration: _duration)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) widget.onDone();
        })
        ..forward();

  late final List<_Particle> _particles = () {
    final r = math.Random();
    final count = 40 + r.nextInt(21); // 40〜60 粒
    return List.generate(
      count,
      (i) => _Particle(r, widget.colors[i % widget.colors.length]),
    );
  }();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: CustomPaint(
        painter: _ConfettiPainter(
          progress: _controller,
          particles: _particles,
          origin: widget.origin,
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({
    required this.progress,
    required this.particles,
    required this.origin,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final List<_Particle> particles;
  final Offset? origin;

  static const _gravity = 1400.0;

  @override
  void paint(Canvas canvas, Size size) {
    final o = origin ?? Offset(size.width / 2, size.height * 0.35);
    final t = progress.value * 1.2; // 秒
    // 最後の 3 割で消えていく。
    final fade = progress.value < 0.7 ? 1.0 : (1 - progress.value) / 0.3;
    final paint = Paint();
    for (final p in particles) {
      final x = o.dx + p.vx * t;
      final y = o.dy + p.vy * t + 0.5 * _gravity * t * t;
      paint.color = p.color.withValues(alpha: fade.clamp(0.0, 1.0));
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.angle + p.spin * t)
        ..drawRect(
          Rect.fromCenter(center: Offset.zero, width: p.w, height: p.h),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
