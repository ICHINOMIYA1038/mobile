import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/cat_growth.dart';
import '../theme.dart';
import 'cat_mascot.dart';

/// 育つ猫。段階で大きさと部屋の物が増え、続けている日は嬉しい顔になる。
/// ゆっくり呼吸し、触ると跳ねる。「動きを減らす」設定では止まったまま。
class GrowingCat extends StatefulWidget {
  const GrowingCat({
    super.key,
    required this.growth,
    this.accessory = CatAccessory.none,
    this.size = 140,
    this.showRoom = false,
  });

  final CatGrowth growth;
  final CatAccessory accessory;
  final double size;

  /// 部屋（座布団・フラスコ・本・周期表・トロフィー）も描く。
  final bool showRoom;

  @override
  State<GrowingCat> createState() => _GrowingCatState();
}

class _GrowingCatState extends State<GrowingCat> with TickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final AnimationController _jump = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _idle.stop();
    } else if (!_idle.isAnimating) {
      _idle.repeat();
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _jump.dispose();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.lightImpact();
    if (MediaQuery.disableAnimationsOf(context)) return;
    _jump.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.growth;
    final catSize = widget.size * (widget.showRoom ? 0.55 : 1.0) * g.scale;
    return Semantics(
      label: '猫（${g.name}）',
      child: GestureDetector(
        onTap: _tap,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: Listenable.merge([_idle, _jump]),
            builder: (context, _) {
              final breathe = math.sin(_idle.value * 2 * math.pi);
              final hop = math.sin(_jump.value * math.pi);
              return Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  if (widget.showRoom)
                    Positioned.fill(
                      child: CustomPaint(painter: _RoomPainter(g.level)),
                    ),
                  Positioned(
                    bottom: widget.showRoom ? widget.size * 0.1 : 0,
                    child: Transform.translate(
                      offset: Offset(0, -hop * catSize * 0.25),
                      child: Transform.scale(
                        scaleX: 1 + breathe * 0.012,
                        scaleY: 1 - breathe * 0.012,
                        alignment: Alignment.bottomCenter,
                        child: CustomPaint(
                          size: Size(catSize, catSize),
                          painter: CatPainter(
                            tailWag: breathe,
                            accessory: widget.accessory,
                            happy: g.happy,
                            heart: g.heart,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 猫の部屋。段階が上がるたびに物が 1 つずつ増える。
class _RoomPainter extends CustomPainter {
  _RoomPainter(this.level);

  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final floorY = h * 0.86;

    // 床
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, floorY, w, h - floorY),
        const Radius.circular(12),
      ),
      Paint()..color = const Color(0xFFF3DFC6),
    );

    // 1: 座布団
    if (level >= 1) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.9),
          width: w * 0.5,
          height: h * 0.09,
        ),
        Paint()..color = const Color(0xFFD9534F),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.885),
          width: w * 0.42,
          height: h * 0.05,
        ),
        Paint()..color = const Color(0xFFE77B73),
      );
    }

    // 2: フラスコ（左の床）
    if (level >= 2) {
      final base = Offset(w * 0.13, floorY);
      final fw = w * 0.13;
      final path = Path()
        ..moveTo(base.dx - fw * 0.18, base.dy - fw * 1.4)
        ..lineTo(base.dx - fw * 0.18, base.dy - fw * 0.9)
        ..lineTo(base.dx - fw * 0.55, base.dy)
        ..lineTo(base.dx + fw * 0.55, base.dy)
        ..lineTo(base.dx + fw * 0.18, base.dy - fw * 0.9)
        ..lineTo(base.dx + fw * 0.18, base.dy - fw * 1.4)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
      final liquid = Path()
        ..moveTo(base.dx - fw * 0.38, base.dy - fw * 0.4)
        ..lineTo(base.dx - fw * 0.55, base.dy)
        ..lineTo(base.dx + fw * 0.55, base.dy)
        ..lineTo(base.dx + fw * 0.38, base.dy - fw * 0.4)
        ..close();
      canvas.drawPath(liquid, Paint()..color = labMint);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = inkBrown.withValues(alpha: 0.6),
      );
    }

    // 3: 本の山（右の床）
    if (level >= 3) {
      const colors = [Color(0xFF5B8DEF), Color(0xFFF2B84B), labMint];
      for (var i = 0; i < 3; i++) {
        final bw = w * (0.17 - i * 0.015);
        final bh = h * 0.045;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.78 - bw / 2, floorY - bh * (i + 1), bw, bh - 1),
            const Radius.circular(2),
          ),
          Paint()..color = colors[i],
        );
      }
    }

    // 4: 周期表のポスター（壁）
    if (level >= 4) {
      final rect = Rect.fromLTWH(w * 0.06, h * 0.08, w * 0.3, h * 0.2);
      canvas.drawRect(rect, Paint()..color = Colors.white);
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = inkBrown.withValues(alpha: 0.5),
      );
      final cell = rect.width / 9;
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 8; c++) {
          // 周期表の形（1 行目は両端だけ）
          if (r == 0 && c != 0 && c != 7) continue;
          if (r == 1 && c > 1 && c < 5) continue;
          canvas.drawRect(
            Rect.fromLTWH(
              rect.left + cell * 0.5 + c * cell,
              rect.top + cell * 0.5 + r * cell,
              cell * 0.8,
              cell * 0.8,
            ),
            Paint()
              ..color = (c < 2 ? nekoOrange : labMint).withValues(alpha: 0.7),
          );
        }
      }
    }

    // 5: トロフィー（右の壁の棚）
    if (level >= 5) {
      final cx = w * 0.8;
      final top = h * 0.12;
      final tw = w * 0.12;
      final gold = Paint()..color = const Color(0xFFF2B84B);
      canvas.drawRect(
        Rect.fromLTWH(cx - tw, top + tw * 1.55, tw * 2, 3),
        Paint()..color = inkBrown.withValues(alpha: 0.5),
      );
      canvas.drawPath(
        Path()
          ..moveTo(cx - tw * 0.5, top)
          ..lineTo(cx + tw * 0.5, top)
          ..quadraticBezierTo(cx + tw * 0.5, top + tw * 0.8, cx, top + tw * 0.9)
          ..quadraticBezierTo(cx - tw * 0.5, top + tw * 0.8, cx - tw * 0.5, top)
          ..close(),
        gold,
      );
      canvas.drawRect(
        Rect.fromLTWH(cx - tw * 0.08, top + tw * 0.9, tw * 0.16, tw * 0.4),
        gold,
      );
      canvas.drawRect(
        Rect.fromLTWH(cx - tw * 0.35, top + tw * 1.3, tw * 0.7, tw * 0.25),
        gold,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoomPainter oldDelegate) =>
      oldDelegate.level != level;
}
