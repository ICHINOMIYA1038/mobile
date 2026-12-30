import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'town_data.dart';
import 'town_theme.dart';

/// 建物の絵。窓の数はテーマの数なので、画像ではなくコードで描き、絵の具の質感（tex.webp）を重ねる
class BuildingView extends StatefulWidget {
  const BuildingView({super.key, required this.windows, required this.index, required this.width, this.pop});
  final List<TownWindow> windows;

  /// 何番目の章か。屋根の形と壁の色を変える
  final int index;
  final double width;

  /// 灯ったばかりの窓（テーマの key）。大きく光らせる
  final Set<String>? pop;

  static int columns(int n) => n > 8
      ? 4
      : n > 4
      ? 3
      : 2;

  /// 幅に対する高さ
  static double heightFor(int n, double width) {
    final cols = columns(n), u = width / (cols * 27 + 20);
    return ((n / cols).ceil() * 38 + 40 + 36) * u;
  }

  @override
  State<BuildingView> createState() => _BuildingViewState();
}

class _BuildingViewState extends State<BuildingView> {
  static ui.Image? _tex;
  static Future<ui.Image>? _loading;

  @override
  void initState() {
    super.initState();
    if (_tex == null) {
      _loading ??= () async {
        final data = await rootBundle.load('assets/town/tex.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        return _tex = (await codec.getNextFrame()).image;
      }();
      _loading!.then((_) {
        if (mounted) setState(() {});
      }, onError: (_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final lit = widget.windows.where((w) => w.isLit).length;
    return Semantics(
      label: '窓${widget.windows.length}のうち$litが灯っています',
      child: CustomPaint(size: Size(widget.width, BuildingView.heightFor(widget.windows.length, widget.width)), painter: _BuildingPainter(widget.windows, widget.index, _tex, widget.pop ?? const {})),
    );
  }
}

class _BuildingPainter extends CustomPainter {
  _BuildingPainter(this.windows, this.index, this.tex, this.pop);
  final List<TownWindow> windows;
  final int index;
  final ui.Image? tex;
  final Set<String> pop;

  static const _walls = [Town.night, Color(0xFF2F2B70), Color(0xFF232058), Color(0xFF37327C)];
  static const _roofs = [Town.roof, Color(0xFF9C5A2E), Color(0xFF713A2A)];

  @override
  void paint(Canvas canvas, Size size) {
    final n = windows.length;
    if (n == 0) return;
    final cols = BuildingView.columns(n), rows = (n / cols).ceil();
    final w = cols * 27.0 + 20, u = size.width / w;
    canvas.scale(u);
    final h = size.height / u;
    final rnd = math.Random(index * 7 + 3);
    double j([double a = 1.1]) => (rnd.nextDouble() - .5) * 2 * a;
    const top = 36.0;

    // 手で塗ったように、まっすぐな線を少しだけゆらす
    final wall = Path()
      ..moveTo(4 + j(), top)
      ..lineTo(w - 4 + j(), top + j())
      ..lineTo(w - 4 + j(), h)
      ..lineTo(4 + j(), h)
      ..close();
    final Path roof;
    switch (index % 4) {
      case 0:
        roof = Path()..addPolygon([Offset(-2 + j(), top + 1), Offset(w / 2 + j(3), 4 + j()), Offset(w + 2 + j(), top + 1)], true);
      case 1:
        roof = Path()..addPolygon([Offset(0, top + 1), Offset(0 + j(), top - 12), Offset(w + j(), top - 13), Offset(w, top + 1)], true);
        roof.addRect(Rect.fromLTWH(w * .66, top - 26, 12, 14));
      case 2:
        roof = Path()..addPolygon([Offset(-1, top + 1), Offset(13 + j(2), 12 + j()), Offset(w - 13 + j(2), 12 + j()), Offset(w + 1, top + 1)], true);
      default:
        roof = Path()..addPolygon([Offset(-1, top + 1), Offset(5 + j(), 8 + j()), Offset(w + 1 + j(), top - 10), Offset(w + 1, top + 1)], true);
    }
    canvas.drawPath(roof, Paint()..color = _roofs[index % 3]);
    canvas.drawPath(wall, Paint()..color = _walls[index % 4]);
    if (tex != null) {
      final m = Matrix4.identity()..scaleByDouble(.42, .42, 1, 1);
      canvas.drawPath(
        Path.combine(PathOperation.union, wall, roof),
        Paint()
          ..shader = ImageShader(tex!, TileMode.mirror, TileMode.mirror, m.storage)
          ..color = const Color(0x8CFFFFFF),
      );
    }

    // 場面の絵と同じ、軒の影と瓦の筋
    canvas.drawRect(Rect.fromLTWH(4, top, w - 8, 5), Paint()..color = const Color(0x66130F3A));
    canvas.save();
    canvas.clipPath(roof);
    final tile = Paint()
      ..color = const Color(0x55401C12)
      ..strokeWidth = 1.1;
    for (var x = -2.0; x < w + 4; x += 6) {
      canvas.drawLine(Offset(x + (w / 2 - x) * .25, 0), Offset(x, top + 1), tile);
    }
    canvas.restore();

    // 扉。窓の段の下に置く
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w / 2 - 8, h - 24, 16, 24), const Radius.circular(3)), Paint()..color = Town.door);
    canvas.drawCircle(Offset(w / 2 + 4, h - 11), 1.2, Paint()..color = Town.roof);

    final frame = Paint()
      ..color = const Color(0xFF1B1747)
      ..strokeWidth = 2;
    for (var i = 0; i < n; i++) {
      final win = windows[i];
      final row = i ~/ cols;
      // 最後の段の窓が足りないときは中央に寄せる
      final inRow = row == rows - 1 ? n - row * cols : cols;
      final x0 = (w - inRow * 27) / 2;
      final r = Rect.fromLTWH(x0 + (i % cols) * 27 + 4, top + 9 + row * 38, 19, 25);
      final base = !win.isLit ? Town.dark : (win.isFading ? Town.fading : Color.lerp(const Color(0xFFC98A3A), Town.lamp, .35 + win.glow * .65)!);
      if (win.isLit && !win.isFading) {
        final strong = pop.contains(win.key);
        canvas.drawRRect(
          RRect.fromRectAndRadius(r.inflate(strong ? 5 : 2), const Radius.circular(5)),
          Paint()
            ..color = Town.lamp.withValues(alpha: strong ? .9 : .25 + win.glow * .4)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, strong ? 7 : 4),
        );
      }
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2.5)), Paint()..color = base);
      canvas.drawLine(r.topCenter, r.bottomCenter, frame);
      canvas.drawLine(r.centerLeft, r.centerRight, frame);
    }
  }

  @override
  bool shouldRepaint(_BuildingPainter old) => old.windows != windows || old.tex != tex || old.pop != pop || old.index != index;
}

/// 窓の印（会話の上の進み具合・凡例）
class WindowMark extends StatelessWidget {
  const WindowMark({super.key, required this.color, this.size = 16, this.glow = false, this.round = false});

  /// 丸い灯り。窓そのものではない数（きょう答えた数）に使う
  final bool round;
  final Color color;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
    width: size,
    height: round ? size : size * 1.2,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(round ? size : 3),
      border: Border.all(color: Town.night, width: 2),
      boxShadow: glow ? const [BoxShadow(color: Color(0xB3FFB52E), blurRadius: 9)] : null,
    ),
  );
}
