import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/app_scope.dart';
import '../../logic/inspection_scorer.dart';
import '../../models/inspection.dart';
import '../widgets/floor_plan_view.dart';
import '../widgets/privacy_options_action.dart';
import 'ar_map_screen.dart';
import 'before_after_screen.dart';
import 'calibration_screen.dart';
import 'inspection_flow_screen.dart';
import 'inspection_list_screen.dart';
import 'inspection_result_screen.dart';
import 'meter_screen.dart';

/// ホーム。やることは 1 つ(内見の診断)。順番を間取り図で見せ、測った部屋を札で並べる。
/// 騒音計などの道具は下に小さく置く(騒音計に見せない。4.3(a) の経緯)。
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sound Shield'),
        actions: [
          // EEA/UK などでは広告の同意を見直す入り口を出す（それ以外では何も出ない）。
          const PrivacyOptionsAction(),
          IconButton(
            tooltip: '騒音計の校正',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                settings: const RouteSettings(name: 'calibration'),
                builder: (_) => const CalibrationScreen(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: readablePadding(context, EdgeInsets.fromLTRB(20, 4, 20, 24)),
          children: [
            Text(
              '内見をはじめる',
              style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            Text(
              '窓とドアを閉めて、約 3 分',
              style: text.bodyMedium?.copyWith(color: scheme.outline),
            ),
            const SizedBox(height: 12),
            Pressable(
              onTap: () => _startInspection(context),
              // 前に選んだ隣の向きに合わせる(初めてなら右)。
              child: ListenableBuilder(
                listenable: services.inspections,
                builder: (context, _) => FloorPlanView(
                  layout: RoomLayout.oneK,
                  side:
                      services
                          .inspections
                          .inspections
                          .firstOrNull
                          ?.neighborSide ??
                      NeighborSide.right,
                  showSteps: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _startInspection(context),
              child: const Text('診断をはじめる'),
            ),
            const SizedBox(height: 20),
            ListenableBuilder(
              listenable: services.inspections,
              builder: (context, _) {
                final list = services.inspections.inspections;
                if (list.isEmpty) return const SizedBox.shrink();
                return _SavedStrip(
                  inspections: list.take(3).toList(),
                  total: list.length,
                );
              },
            ),
            const SizedBox(height: 28),
            Text(
              'そのほかの道具',
              style: text.titleSmall?.copyWith(color: scheme.outline),
            ),
            const SizedBox(height: 4),
            _ToolTile(
              icon: Icons.view_in_ar_outlined,
              title: '音の侵入マップ',
              route: 'ar_map',
              builder: (_) => const ArMapScreen(),
            ),
            _ToolTile(
              icon: Icons.build_outlined,
              title: '対策の効果を確かめる',
              route: 'before_after',
              builder: (_) => const BeforeAfterScreen(),
            ),
            _ToolTile(
              icon: Icons.graphic_eq,
              title: '今の音を測る',
              route: 'meter',
              builder: (_) => const MeterScreen(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startInspection(BuildContext context) async {
    final services = AppScope.of(context);
    final granted = await services.soundMeter.checkAndRequestPermission();
    if (!context.mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('マイクの利用が許可されていません。設定アプリからマイクへのアクセスを許可してください。'),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'inspection_flow'),
        builder: (_) => const InspectionFlowScreen(),
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.route,
    required this.builder,
  });

  final IconData icon;
  final String title;
  final String route;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: scheme.outline),
      title: Text(title),
      trailing: Icon(Icons.chevron_right, color: scheme.outline),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          settings: RouteSettings(name: route),
          builder: builder,
        ),
      ),
    );
  }
}

/// 測った部屋の札(新しい 3 件)。押すと結果、「比べる」で比較へ。
class _SavedStrip extends StatelessWidget {
  const _SavedStrip({required this.inspections, required this.total});

  final List<Inspection> inspections;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('測った部屋', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            if (total >= 2)
              TextButton.icon(
                icon: const Icon(Icons.compare_arrows),
                label: const Text('比べる'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    settings: const RouteSettings(name: 'inspection_list'),
                    builder: (_) => const InspectionListScreen(),
                  ),
                ),
              ),
          ],
        ),
        Row(
          children: [
            for (final (i, inspection) in inspections.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: FadeSlideIn(
                  index: i,
                  child: Pressable(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        settings: const RouteSettings(
                          name: 'inspection_result',
                        ),
                        builder: (_) =>
                            InspectionResultScreen(inspection: inspection),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        border: Border.all(
                          color: scheme.outline.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            inspection.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            const InspectionScorer()
                                .score(inspection)
                                .scoreText,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            for (var i = inspections.length; i < 3; i++) ...[
              const SizedBox(width: 8),
              const Expanded(child: SizedBox()),
            ],
          ],
        ),
      ],
    );
  }
}

/// スコアを丸いチップで見せる(一覧・比較で共通)。
class ScoreChip extends StatelessWidget {
  const ScoreChip({super.key, required this.score});

  final InspectionScore score;

  @override
  Widget build(BuildContext context) {
    final color = inspectionScoreColor(context, score);
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: Text(
        score.grade,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: color,
          fontSize: 18,
        ),
      ),
    );
  }
}

/// 診断のスコアの色。評価できた項目が無い(点が「—」)ときは良い色にせず控えめな色にする。
Color inspectionScoreColor(BuildContext context, InspectionScore score) {
  if (!score.isEvaluated) return Theme.of(context).colorScheme.outline;
  return scoreColor(context, score.score);
}

Color scoreColor(BuildContext context, int score) {
  final scheme = Theme.of(context).colorScheme;
  if (score >= 65) return scheme.secondary;
  if (score >= 50) return scheme.primary;
  return scheme.tertiary;
}
