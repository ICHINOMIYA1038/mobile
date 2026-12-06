import 'dart:math' as math;

import 'package:flutter/material.dart';

/// ガチャの機械の絵の色。紙の上のポップな絵として、画面の明暗に関係なく同じ色で描く。
const machineInk = Color(0xFF2A2438);
const machineBody = Color(0xFFFF6B4A);
const machineGlobe = Color(0xFFE8F6FF);
const machineKnob = Color(0xFF7C5CFF);
const machineCream = Color(0xFFFFF6E9);

/// 機械の絵の基準の大きさ（デザイン案の 250×380）。画面ではこれを拡大縮小して使う。
const machineUnitSize = Size(250, 380);

/// 取り出し口の中心（基準の座標）。カプセルはここから出てくる。
const machineChuteCenter = Offset(193, 341);

const _capsules = [
  (Offset(53, 148), Color(0xFFFF9B85)),
  (Offset(107, 178), Color(0xFF7FC8F8)),
  (Offset(161, 156), Color(0xFFFFCB5C)),
  (Offset(77, 98), Color(0xFF6FDDB9)),
  (Offset(143, 104), Color(0xFFFFA8C5)),
  (Offset(193, 88), Color(0xFFB79CF2)),
  (Offset(111, 52), Color(0xFFFFCB5C)),
  (Offset(62, 200), Color(0xFFB79CF2)),
  (Offset(190, 196), Color(0xFF6FDDB9)),
];

/// カプセルトイの機械。ノブの角度とカプセルの揺れを外から渡して動かす。
class MachinePainter extends CustomPainter {
  const MachinePainter({required this.knobAngle, required this.jiggle});

  /// ノブの回転（ラジアン）。
  final double knobAngle;

  /// 0〜1。中のカプセルが跳ねる強さ（ノブを回している間だけ 0 より大きい）。
  final double jiggle;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / machineUnitSize.width;
    canvas.save();
    canvas.scale(s);

    final ink = Paint()
      ..color = machineInk
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    // 足元の影。
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(125, 384), width: 230, height: 12),
      Paint()..color = machineInk.withValues(alpha: 0.12),
    );

    // 丸いガラス。
    const globeCenter = Offset(125, 120);
    const globeR = 116.5;
    canvas.drawCircle(globeCenter, globeR, Paint()..color = machineGlobe);
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: globeCenter, radius: globeR)),
    );
    for (var i = 0; i < _capsules.length; i++) {
      final (pos, color) = _capsules[i];
      final hop = jiggle == 0
          ? 0.0
          : -(math.sin(jiggle * math.pi * 6 + i * 1.3)).abs() * 10 * jiggle;
      final sway = jiggle == 0 ? 0.0 : math.sin(jiggle * 9 + i) * 3 * jiggle;
      _paintCapsule(canvas, pos.translate(sway, hop), 28, color, ink);
    }
    canvas.restore();
    canvas.drawCircle(globeCenter, globeR, ink..strokeWidth = 7);
    // ガラスの光。
    canvas.drawArc(
      Rect.fromCircle(center: globeCenter, radius: 92),
      math.pi * 1.08,
      math.pi * 0.34,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );

    // 胴体。
    final body = RRect.fromRectAndCorners(
      const Rect.fromLTWH(15, 212, 220, 168),
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: const Radius.circular(10),
      bottomRight: const Radius.circular(10),
    );
    canvas.drawRRect(body, Paint()..color = machineBody);
    // 胴体の上の明るい帯。
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(30, 224, 190, 10),
        const Radius.circular(5),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.25),
    );
    canvas.drawRRect(body, ink..strokeWidth = 7);

    // 取り出し口。
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(167, 318, 52, 46),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      ),
      Paint()..color = machineInk,
    );

    // ノブ。
    const knobCenter = Offset(125, 291);
    canvas.drawCircle(knobCenter, 39, Paint()..color = machineKnob);
    canvas.drawCircle(knobCenter, 39, ink..strokeWidth = 6);
    canvas.save();
    canvas.translate(knobCenter.dx, knobCenter.dy);
    canvas.rotate(knobAngle);
    final bar = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 12, height: 56),
      const Radius.circular(6),
    );
    canvas.drawRRect(bar, Paint()..color = machineCream);
    canvas.drawRRect(bar, ink..strokeWidth = 3);
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MachinePainter old) =>
      old.knobAngle != knobAngle || old.jiggle != jiggle;
}

/// 上半分が色、下半分が白のカプセル。
void _paintCapsule(
  Canvas canvas,
  Offset center,
  double r,
  Color color,
  Paint ink,
) {
  final rect = Rect.fromCircle(center: center, radius: r);
  canvas.drawCircle(center, r, Paint()..color = Colors.white);
  canvas.drawArc(rect, math.pi, math.pi, true, Paint()..color = color);
  canvas.drawLine(
    center.translate(-r, 0),
    center.translate(r, 0),
    Paint()
      ..color = machineInk.withValues(alpha: 0.5)
      ..strokeWidth = 2,
  );
  canvas.drawCircle(center, r, ink..strokeWidth = 3);
}

/// 取り出し口から出てきたカプセル。[open] が 0→1 で上下に割れる。
class DropCapsulePainter extends CustomPainter {
  const DropCapsulePainter({required this.color, required this.open});

  final Color color;
  final double open;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = size.center(Offset.zero);
    final ink = Paint()
      ..color = machineInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.1;
    final rect = Rect.fromCircle(center: c, radius: r);

    // 下半分（白）: 右下へずれて消える。
    canvas.save();
    canvas.translate(open * r * 0.7, open * r);
    canvas.rotate(open * 0.5);
    final bottomPaint = Paint()
      ..color = Colors.white.withValues(alpha: 1 - open);
    canvas.drawArc(rect, 0, math.pi, true, bottomPaint);
    canvas.drawArc(
      rect,
      0,
      math.pi,
      true,
      Paint()
        ..color = machineInk.withValues(alpha: 1 - open)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.1,
    );
    canvas.restore();

    // 上半分（色）: 左上へ跳ね上がる。
    canvas.save();
    canvas.translate(-open * r, -open * r * 1.6);
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-open * 1.05);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawArc(rect, math.pi, math.pi, true, Paint()..color = color);
    canvas.drawArc(rect, math.pi, math.pi, true, ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DropCapsulePainter old) =>
      old.open != open || old.color != color;
}
