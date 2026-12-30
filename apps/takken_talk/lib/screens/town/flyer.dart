import 'package:flutter/material.dart';

import 'town_data.dart';
import 'town_theme.dart';

/// 店頭に貼る物件図面。テーマ1つが1枚。論点を全部答えられたら「成約済」、復習の時期なら「再相談」の付箋
class FlyerCard extends StatelessWidget {
  const FlyerCard({super.key, required this.window, required this.color, this.stamp = false});
  final TownWindow window;

  /// 科目の色（上の帯）
  final Color color;

  /// いま押されたばかり。印を上から押す動きを見せる
  final bool stamp;

  static const subjectColors = [Color(0xFFC8321E), Color(0xFFC48A1A), Color(0xFF3F7D4F), Color(0xFF2F6F9A)];

  String get _state => window.isDone ? (window.isFading ? '成約済、再相談' : '成約済') : (window.isLit ? '相談中、論点${window.points}のうち${window.lit}' : 'これから');

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${window.title}。$_state',
    excludeSemantics: true,
    child: AspectRatio(
      aspectRatio: 3 / 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: color, width: 5),
                  left: const BorderSide(color: Town.ink, width: 1.5),
                  right: const BorderSide(color: Town.ink, width: 1.5),
                  bottom: const BorderSide(color: Town.ink, width: 1.5),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(5, 4, 5, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    window.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 10.5, height: 1.3, color: Town.ink, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Expanded(child: CustomPaint(painter: _Plan(window.points, window.isDone ? window.points : window.lit))),
                ],
              ),
            ),
          ),
          if (window.isDone)
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: stamp ? 2.2 : 1, end: 1),
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                builder: (_, v, child) => Transform.rotate(
                  angle: -.24,
                  child: Transform.scale(scale: v, child: child),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .88),
                    border: Border.all(color: Town.red, width: 2.5),
                  ),
                  child: const Text(
                    '成約済',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w900, color: Town.red),
                  ),
                ),
              ),
            ),
          if (window.isLit && window.isFading)
            Positioned(
              right: -4,
              top: -6,
              child: Transform.rotate(
                angle: .1,
                child: Container(
                  color: const Color(0xFFFFD84D),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  child: const Text(
                    '再相談',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 10, height: 1.3, fontWeight: FontWeight.w700, color: Town.ink),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// 間取り図ふうの枠。部屋の数が論点の数で、答えられた論点の部屋に色が付く
class _Plan extends CustomPainter {
  _Plan(this.rooms, this.filled);
  final int rooms;
  final int filled;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xFF8D88B0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final fill = Paint()..color = const Color(0xFFFFE3A6);
    final n = rooms.clamp(1, 12), cols = n <= 2 ? n : (n <= 6 ? 2 : 3), rows = (n / cols).ceil();
    final w = size.width / cols, h = size.height / rows;
    for (var i = 0; i < n; i++) {
      // 最後の段が足りないときは、残りを1部屋で広く取る
      final last = i == n - 1, c = i % cols, r = i ~/ cols;
      final rect = Rect.fromLTWH(c * w, r * h, last ? size.width - c * w : w, h);
      if (i < filled) canvas.drawRect(rect, fill);
      canvas.drawRect(rect, line);
    }
  }

  @override
  bool shouldRepaint(_Plan old) => old.rooms != rooms || old.filled != filled;
}
