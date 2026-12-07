import 'dart:math' as math;

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../logic/floor_plan.dart';
import '../../models/inspection.dart';

/// 間取り図。[marks] があれば弱点の印を、[showSteps] なら計測の場所(1〜5)を図の上に出す。
///
/// 印は [delay] のあと 1 つずつ灯る(弱いものほど後)。動きを減らす設定では最初から全部出す。
class FloorPlanView extends StatefulWidget {
  const FloorPlanView({
    super.key,
    required this.layout,
    this.side = NeighborSide.right,
    this.marks = const [],
    this.showSteps = false,
    this.delay = Duration.zero,
    this.compact = false,
  });

  final RoomLayout layout;

  /// 隣の部屋の側。左なら図・印・計測の場所を左右に写す。
  final NeighborSide side;
  final List<PlanMark> marks;
  final bool showSteps;
  final Duration delay;

  /// 小さく出すとき(部屋の名前を省く)。
  final bool compact;

  static const step = Duration(milliseconds: 380);
  static const fade = Duration(milliseconds: 300);

  /// 最後の印が灯り終わるまでの時間。
  static Duration revealDuration(int count, {Duration delay = Duration.zero}) =>
      delay + step * math.max(0, count - 1) + fade;

  @override
  State<FloorPlanView> createState() => _FloorPlanViewState();
}

class _FloorPlanViewState extends State<FloorPlanView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: FloorPlanView.revealDuration(
      widget.marks.length,
      delay: widget.delay,
    ),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context) || widget.marks.isEmpty) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _opacityOf(int i) {
    final total = _controller.duration!.inMilliseconds;
    final now = _controller.value * total;
    final start = (widget.delay + FloorPlanView.step * i).inMilliseconds;
    return ((now - start) / FloorPlanView.fade.inMilliseconds).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final plan = FloorPlan.of(widget.layout, side: widget.side);
    final colors = PlanColors.of(scheme);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '${widget.layout.label}の間取り図(隣の部屋は${widget.side.label})',
      child: AspectRatio(
        aspectRatio: FloorPlan.width / FloorPlan.height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final s = constraints.maxWidth / FloorPlan.width;
            Widget at(Offset p, Widget child) => Positioned(
              left: p.dx * s,
              top: p.dy * s,
              child: FractionalTranslation(
                translation: const Offset(-0.5, -0.5),
                child: child,
              ),
            );
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      painter: _PlanPainter(
                        plan: plan,
                        colors: colors,
                        compact: widget.compact,
                        baseStyle: DefaultTextStyle.of(context).style,
                        highlights: [
                          for (final (i, m) in widget.marks.indexed)
                            (m, _opacityOf(i)),
                        ],
                      ),
                    ),
                  ),
                ),
                if (widget.showSteps)
                  for (final (i, step) in InspectionStep.values.indexed)
                    at(
                      plan.stepPoint(step),
                      _StepDot(number: i + 1, scale: s, color: colors.ink),
                    ),
                for (final (i, m) in widget.marks.indexed)
                  at(
                    plan.place(m.anchor),
                    reduce
                        ? _MarkChip(mark: m, colors: colors, scale: s)
                        : PopIn(
                            delay: widget.delay + FloorPlanView.step * i,
                            rotation: m.level == MarkLevel.weak ? -0.25 : 0,
                            child: _MarkChip(mark: m, colors: colors, scale: s),
                          ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 部屋の型の選択肢の文字。小さい画面で文字を大きくしても「ワンルーム」が 2 段に割れないよう、1 行に縮める。
class RoomLayoutLabel extends StatelessWidget {
  const RoomLayoutLabel(this.layout, {super.key});

  final RoomLayout layout;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(layout.label, maxLines: 1));
}

/// 隣の部屋はどっち側か(左・右)を選ぶ。窓を上にして見たときの向き。
class NeighborSidePicker extends StatelessWidget {
  const NeighborSidePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final NeighborSide value;
  final ValueChanged<NeighborSide> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '隣の部屋はどっち側？',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 8),
        SegmentedButton<NeighborSide>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [
            ButtonSegment(
              value: NeighborSide.left,
              icon: Icon(Icons.west, size: 16),
              label: Text('左'),
            ),
            ButtonSegment(
              value: NeighborSide.right,
              icon: Icon(Icons.east, size: 16),
              label: Text('右'),
            ),
          ],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
      ],
    );
  }
}

/// 図が「自分の部屋の正確な図」と読まれないための一文。
class PlanShapeNote extends StatelessWidget {
  const PlanShapeNote({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      '形は目安です。向きだけ合わせてください',
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    );
  }
}

/// 図に使う色(テーマから)。
class PlanColors {
  const PlanColors({
    required this.paper,
    required this.ink,
    required this.muted,
    required this.good,
    required this.fair,
    required this.weak,
  });

  factory PlanColors.of(ColorScheme scheme) => PlanColors(
    paper: scheme.surfaceContainerLow,
    ink: scheme.onSurface,
    muted: scheme.outline,
    good: scheme.secondary,
    fair: scheme.primary,
    weak: scheme.tertiary,
  );

  final Color paper;
  final Color ink;
  final Color muted;
  final Color good;
  final Color fair;
  final Color weak;

  Color of(MarkLevel level) => switch (level) {
    MarkLevel.good => good,
    MarkLevel.fair => fair,
    MarkLevel.weak => weak,
  };
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.number,
    required this.scale,
    required this.color,
  });

  final int number;
  final double scale;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final d = 24 * scale.clamp(0.8, 1.4);
    return Container(
      width: d,
      height: d,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        '$number',
        style: TextStyle(
          color: Theme.of(context).colorScheme.surface,
          fontWeight: FontWeight.w800,
          fontSize: d * 0.55,
          height: 1,
        ),
      ),
    );
  }
}

class _MarkChip extends StatelessWidget {
  const _MarkChip({
    required this.mark,
    required this.colors,
    required this.scale,
  });

  final PlanMark mark;
  final PlanColors colors;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final color = colors.of(mark.level);
    final weak = mark.level == MarkLevel.weak;
    final size = 14 * scale.clamp(0.75, 1.4);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: size * 0.5,
        vertical: size * 0.2,
      ),
      decoration: BoxDecoration(
        color: weak ? color : colors.paper,
        border: Border.all(color: color, width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        mark.text,
        style: TextStyle(
          color: weak ? colors.paper : color,
          fontWeight: FontWeight.w900,
          fontSize: size,
          height: 1.2,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _PlanPainter extends CustomPainter {
  _PlanPainter({
    required this.plan,
    required this.colors,
    required this.highlights,
    required this.compact,
    required this.baseStyle,
  });

  /// 部屋の名前の書体(画面の文字と合わせる)。
  final TextStyle baseStyle;
  final FloorPlan plan;
  final PlanColors colors;
  final List<(PlanMark, double)> highlights;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / FloorPlan.width;
    canvas.save();
    canvas.scale(s);
    // 線と色は隣が右の形の座標で描き、隣が左なら左右に写す。文字は写さない(下で戻す)。
    canvas.save();
    if (plan.mirrored) {
      canvas.translate(FloorPlan.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, FloorPlan.width, FloorPlan.height),
      Paint()..color = colors.paper,
    );

    // 弱点の色は線の下に敷く。
    for (final (mark, opacity) in highlights) {
      if (opacity <= 0) continue;
      _highlight(canvas, mark, colors.of(mark.level), opacity);
    }

    final ink = Paint()
      ..color = colors.ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;
    canvas.drawRect(FloorPlan.outer, ink..strokeWidth = 6);

    ink.strokeWidth = 3;
    for (final (a, b) in plan.partitions) {
      canvas.drawLine(a, b, ink);
    }
    if (plan.counter case final counter?) {
      canvas.drawRect(counter, ink..strokeWidth = 1.5);
    }

    // 窓: 外壁を抜いて 2 本線。
    final paper = Paint()
      ..color = colors.paper
      ..strokeWidth = 8;
    canvas.drawLine(FloorPlan.windowFrom, FloorPlan.windowTo, paper);
    final thin = Paint()
      ..color = colors.ink
      ..strokeWidth = 1.6;
    for (final dy in [-3.0, 3.0]) {
      canvas.drawLine(
        FloorPlan.windowFrom.translate(0, dy),
        FloorPlan.windowTo.translate(0, dy),
        thin,
      );
    }

    // 玄関ドア: 外壁を抜いて開き戸の弧。
    canvas.drawLine(FloorPlan.doorFrom, FloorPlan.doorTo, paper);
    final r = FloorPlan.doorTo.dy - FloorPlan.doorFrom.dy;
    canvas.drawArc(
      Rect.fromCircle(center: FloorPlan.doorTo, radius: r),
      -math.pi / 2,
      math.pi / 2,
      false,
      thin..style = PaintingStyle.stroke,
    );
    canvas.drawLine(FloorPlan.doorTo, FloorPlan.doorTo.translate(r, 0), thin);
    canvas.restore();

    // 部屋の名前と、外の目印。
    if (!compact) {
      for (final (i, (name, at)) in plan.rooms.indexed) {
        _text(
          canvas,
          name,
          plan.place(at),
          size: i == 0 ? 13 : 11,
          color: i == 0 ? colors.ink.withValues(alpha: 0.6) : colors.muted,
          bold: i == 0,
        );
      }
    }
    // 外の目印は小さな図でも出す。向きを合わせる手がかりなので、読める大きさと濃さで。
    final label = colors.ink.withValues(alpha: 0.78);
    _text(
      canvas,
      '窓・道路側',
      plan.windowLabelAt,
      size: 12,
      color: label,
      bold: true,
    );
    // 縦書き(1 文字ずつ縦に)。
    _text(
      canvas,
      '隣\nの\n部\n屋',
      plan.neighborLabelAt,
      size: 13,
      color: label,
      bold: true,
      lineHeight: 1.05,
    );
    canvas.restore();
  }

  void _highlight(Canvas canvas, PlanMark mark, Color color, double opacity) {
    final fill = Paint()..color = color.withValues(alpha: 0.28 * opacity);
    final line = Paint()
      ..color = color.withValues(alpha: 0.8 * opacity)
      ..strokeWidth = 10;
    switch (mark.key) {
      case 'window':
        canvas.drawRect(
          Rect.fromPoints(
            FloorPlan.windowFrom.translate(-4, -8),
            FloorPlan.windowTo.translate(4, 8),
          ),
          fill,
        );
      case 'neighbor':
        canvas.drawLine(FloorPlan.neighborFrom, FloorPlan.neighborTo, line);
      case 'wall':
        // 破線(ノックで推定した壁)。
        const dash = 10.0, gap = 6.0;
        var y = FloorPlan.wallFrom.dy;
        while (y < FloorPlan.wallTo.dy) {
          final end = math.min(y + dash, FloorPlan.wallTo.dy);
          canvas.drawLine(
            Offset(FloorPlan.wallFrom.dx, y),
            Offset(FloorPlan.wallFrom.dx, end),
            line,
          );
          y = end + gap;
        }
      case 'ambient':
        canvas.drawCircle(mark.anchor, 34, fill);
      case 'reverb':
        final ring = Paint()
          ..color = color.withValues(alpha: 0.5 * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        for (final r in [22.0, 32.0]) {
          canvas.drawArc(
            Rect.fromCircle(center: mark.anchor, radius: r),
            math.pi * 1.1,
            math.pi * 0.8,
            false,
            ring,
          );
        }
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset center, {
    required double size,
    required Color color,
    bool bold = false,
    double lineHeight = 1.2,
  }) {
    final tp = TextPainter(
      textAlign: TextAlign.center,
      text: TextSpan(
        text: text,
        style: baseStyle.copyWith(
          fontSize: size,
          color: color,
          height: lineHeight,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_PlanPainter old) =>
      old.plan != plan ||
      old.plan.side != plan.side ||
      old.colors != colors ||
      old.compact != compact ||
      old.highlights.length != highlights.length ||
      [
        for (var i = 0; i < highlights.length; i++)
          old.highlights[i].$2 != highlights[i].$2,
      ].any((changed) => changed);
}
