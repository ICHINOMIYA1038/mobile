import 'package:flutter/material.dart';

import '../../data/ties.dart';

/// 稽古場の床に貼る「ばみりテープ」の形の縛り。
class Tape extends StatelessWidget {
  const Tape({
    super.key,
    required this.text,
    required this.index,
    this.fontSize = 17,
    this.leading,
  });

  final String text;

  /// 何枚目か。色と傾きを決める。
  final int index;
  final double fontSize;
  final Widget? leading;

  static Color colorAt(int index) =>
      Color(tapeColors[index % tapeColors.length]);

  @override
  Widget build(BuildContext context) {
    final color = colorAt(index);
    return Transform.rotate(
      angle: tapeAngles[index % tapeAngles.length],
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: fontSize * .55),
        decoration: BoxDecoration(
          color: color,
          boxShadow: const [
            BoxShadow(color: Color(0x22000000), offset: Offset(0, 1)),
          ],
        ),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: const Color(0xFF1F1D1A),
                  fontSize: fontSize,
                  fontWeight: FontWeight.w900,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// テープが右上から飛んできて、弾んで貼りつく。
/// 「動きを減らす」設定のときは最初から貼った状態で出す。
class FlyInTape extends StatefulWidget {
  const FlyInTape({super.key, required this.child});
  final Widget child;

  @override
  State<FlyInTape> createState() => _FlyInTapeState();
}

class _FlyInTapeState extends State<FlyInTape>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  );

  // CSS の cubic-bezier(.2,1.4,.4,1)。行き過ぎてから戻る。
  static const _curve = Cubic(.2, 1.4, .4, 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = _curve.transform(_controller.value);
      final rest = 1 - t;
      return Opacity(
        opacity: _controller.value.clamp(0, 1).toDouble(),
        child: Transform.translate(
          offset: Offset(260 * rest, -120 * rest),
          child: Transform.rotate(angle: .49 * rest, child: child),
        ),
      );
    },
  );
}
