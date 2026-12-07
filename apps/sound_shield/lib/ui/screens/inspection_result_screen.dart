import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/app_scope.dart';
import '../../logic/floor_plan.dart';
import '../../logic/inspection_pdf.dart';
import '../../logic/inspection_scorer.dart';
import '../../models/inspection.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/floor_plan_view.dart';
import '../widgets/viewing_pack_sheet.dart';
import 'home_screen.dart';
import 'inspection_flow_screen.dart';
import 'inspection_list_screen.dart';
import 'simulator_screen.dart';

/// 内見診断の結果。点数が数え上がり、間取り図の上に窓・壁・隣室側の印が灯る。
class InspectionResultScreen extends StatefulWidget {
  const InspectionResultScreen({
    super.key,
    required this.inspection,
    this.justFinished = false,
  });

  final Inspection inspection;

  /// 診断を終えた直後に開いたとき(レビュー依頼の候補にする)。
  final bool justFinished;

  @override
  State<InspectionResultScreen> createState() => _InspectionResultScreenState();
}

class _InspectionResultScreenState extends State<InspectionResultScreen> {
  static const _countUp = Duration(milliseconds: 900);

  late Inspection _inspection = widget.inspection;

  @override
  void initState() {
    super.initState();
    final score = const InspectionScorer().score(_inspection);
    if (widget.justFinished && score.isEvaluated) {
      // 点と印が出そろってから。結果を読む流れを切らないよう、少し待つ。
      final marks = PlanMark.fromScore(score).length;
      Future.delayed(
        FloorPlanView.revealDuration(marks, delay: _countUp) +
            const Duration(milliseconds: 1200),
        () {
          if (mounted) ReviewPrompter.instance.recordWin();
        },
      );
    }
  }

  Future<void> _setLayout(RoomLayout layout) async {
    if (layout == _inspection.layout) return;
    setState(() => _inspection = _inspection.copyWith(layout: layout));
    await AppScope.of(context).inspections.saveInspection(_inspection);
    await AppInsights.logEvent(
      'room_layout_changed',
      parameters: {'layout': layout.name},
    );
  }

  Future<void> _setSide(NeighborSide side) async {
    if (side == _inspection.neighborSide) return;
    setState(() => _inspection = _inspection.copyWith(neighborSide: side));
    await AppScope.of(context).inspections.saveInspection(_inspection);
    await AppInsights.logEvent(
      'neighbor_side_changed',
      parameters: {'side': side.name},
    );
  }

  @override
  Widget build(BuildContext context) {
    final inspection = _inspection;
    final score = const InspectionScorer().score(inspection);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = inspectionScoreColor(context, score);
    final measurement =
        inspection.window ?? inspection.ambient ?? inspection.neighbor;
    final weak = [...score.components.where((c) => c.penalty > 0)]
      ..sort((a, b) => b.penalty.compareTo(a.penalty));

    return Scaffold(
      appBar: AppBar(
        title: Text(inspection.name),
        actions: [
          Builder(
            builder: (context) => IconButton(
              tooltip: '内見レポート(PDF)',
              icon: const Icon(Icons.ios_share),
              onPressed: () => _sharePdf(context),
            ),
          ),
        ],
      ),
      // 結果を読み終えた所の下に 1 枠。内見の途中の画面には出さない。
      bottomNavigationBar: const AdBannerSlot(),
      body: SafeArea(
        child: ListView(
          padding: readablePadding(context, EdgeInsets.fromLTRB(20, 4, 20, 24)),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                score.isEvaluated
                    ? CountUp(
                        value: score.score,
                        duration: _countUp,
                        style: text.displayLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: scheme.onSurface,
                          height: 1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    : Text(
                        '—',
                        style: text.displayLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 6),
                  child: Text(
                    '点',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Spacer(),
                if (score.isEvaluated)
                  PopIn(
                    delay: _countUp,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          score.grade,
                          style: text.displaySmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: color,
                            height: 1,
                          ),
                        ),
                        Text(
                          score.gradeLabel,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              score.isEvaluated ? score.stepsText : score.gradeLabel,
              style: text.labelSmall?.copyWith(color: scheme.outline),
            ),
            const SizedBox(height: 14),
            _LayoutPicker(value: inspection.layout, onChanged: _setLayout),
            const SizedBox(height: 8),
            NeighborSidePicker(
              value: inspection.neighborSide,
              onChanged: _setSide,
            ),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: scheme.onSurface.withValues(alpha: 0.15),
                ),
              ),
              child: FloorPlanView(
                key: ValueKey((inspection.layout, inspection.neighborSide)),
                layout: inspection.layout,
                side: inspection.neighborSide,
                marks: PlanMark.fromScore(score),
                delay: _countUp,
              ),
            ),
            const SizedBox(height: 4),
            const PlanShapeNote(),
            const SizedBox(height: 12),
            for (final c in weak) _WeakRow(component: c),
            if (score.isEvaluated && weak.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '弱点は見つかりませんでした',
                  style: TextStyle(
                    color: scheme.secondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            for (final note in score.notes)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  note,
                  style: text.bodySmall?.copyWith(color: scheme.outline),
                ),
              ),
            if (inspection.knock != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '壁：${score.wall.description}',
                  style: text.labelSmall?.copyWith(color: scheme.outline),
                ),
              ),
            const SizedBox(height: 20),
            if (measurement != null)
              FilledButton(
                child: const Text('効く対策を見る'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    settings: const RouteSettings(name: 'simulator'),
                    builder: (_) => SimulatorScreen(
                      result: measurement,
                      routes: score.routes,
                      contextLabel: inspection.name,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              child: const Text('ほかの部屋と比べる'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  settings: const RouteSettings(name: 'inspection_list'),
                  builder: (_) => const InspectionListScreen(),
                ),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  settings: const RouteSettings(name: 'inspection_flow'),
                  builder: (_) => InspectionFlowScreen(existing: inspection),
                ),
              ),
              child: const Text('計測をやり直す'),
            ),
            const SizedBox(height: 4),
            Text(
              '同じ端末で測った目安です',
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: scheme.outline),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sharePdf(BuildContext context) async {
    if (!await ensureViewingPack(context, from: 'result_pdf')) return;
    if (!context.mounted) return;
    await AppInsights.logEvent('report_pdf_shared', parameters: {'count': 1});
    if (!context.mounted) return;
    await InspectionPdf.share([_inspection], anchor: shareAnchor(context));
  }
}

/// 部屋の形を選ぶ(ワンルーム・1K・1LDK)。
class _LayoutPicker extends StatelessWidget {
  const _LayoutPicker({required this.value, required this.onChanged});

  final RoomLayout value;
  final ValueChanged<RoomLayout> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<RoomLayout>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        for (final l in RoomLayout.values)
          ButtonSegment(value: l, label: RoomLayoutLabel(l)),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

class _WeakRow extends StatelessWidget {
  const _WeakRow({required this.component});

  final ScoreComponent component;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final level = PlanMark.levelOf(component.penalty);
    final color = level == MarkLevel.weak ? scheme.tertiary : scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: scheme.outline.withValues(alpha: 0.25)),
        ),
      ),
      child: Row(
        children: [
          Container(width: 6, height: 28, color: color),
          const SizedBox(width: 10),
          Text(
            FloorPlan.markLabels[component.key] ?? component.label,
            style: TextStyle(fontWeight: FontWeight.w900, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              component.detail,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Text(
            '−${component.penalty.round()}',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
