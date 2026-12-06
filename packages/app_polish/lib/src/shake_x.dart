import 'dart:math' as math;

import 'package:flutter/material.dart';

/// [trigger] の値が変わるたびに横に小さく揺れる（不正解など）。
/// 例: 不正解の回数を trigger に渡し、間違えるたびに 1 増やす。
class ShakeX extends StatefulWidget {
  const ShakeX({
    super.key,
    required this.trigger,
    required this.child,
    this.distance = 8,
    this.duration = const Duration(milliseconds: 420),
  });

  final Object? trigger;
  final Widget child;

  /// 揺れの最大幅（論理ピクセル）。
  final double distance;
  final Duration duration;

  @override
  State<ShakeX> createState() => _ShakeXState();
}

class _ShakeXState extends State<ShakeX> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didUpdateWidget(ShakeX oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        // 3 往復しながら減衰する。止まっているときは t=0 でずれ 0。
        final dx = math.sin(t * math.pi * 6) * widget.distance * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}
