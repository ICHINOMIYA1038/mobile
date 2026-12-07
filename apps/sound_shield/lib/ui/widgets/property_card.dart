import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../logic/floor_plan.dart';
import '../../logic/inspection_scorer.dart';
import '../../models/inspection.dart';

/// 項目ごとの減点の上限(棒の長さをそろえるため。採点の上限と同じ)。
const _maxPenalty = <String, double>{
  'ambient': 30,
  'window': 20,
  'wall': 20,
  'reverb': 10,
  'neighbor': 15,
};

const _barKeys = ['ambient', 'window', 'wall', 'reverb', 'neighbor'];
const _barLabels = ['静', '窓', '壁', '響', '隣'];

/// 物件のチラシのような札。左に点、右に名前・弱点・項目の棒。
class PropertyCard extends StatelessWidget {
  const PropertyCard({
    super.key,
    required this.inspection,
    required this.score,
    this.best = false,
    this.stampDelay = Duration.zero,
    this.onTap,
    this.onLongPress,
  });

  static const height = 116.0;

  /// 文字を大きくする設定でも中身が収まる高さ(文字の倍率だけ伸ばす)。
  static double heightOf(BuildContext context) {
    final factor = MediaQuery.textScalerOf(context).scale(16) / 16;
    return height * (factor < 1 ? 1 : factor);
  }

  final Inspection inspection;
  final InspectionScore score;

  /// いちばん静かな札に朱の印を押す。
  final bool best;
  final Duration stampDelay;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    final weakest = score.weakest;
    final sub = !score.isEvaluated
        ? '評価なし'
        : weakest == null
        ? '弱点なし'
        : '弱点：${FloorPlan.markLabels[weakest.key] ?? weakest.label}';
    return Pressable(
      onTap: onTap,
      haptic: false,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: SizedBox(
          height: heightOf(context),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    border: Border.all(color: ink, width: 2),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 88,
                        decoration: BoxDecoration(
                          border: Border(
                            right: BorderSide(color: ink, width: 2),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // 「100」は文字を大きくすると幅 88 に入らず 2 段に割れるので、縮めて 1 行に収める。
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                score.scoreText,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 38,
                                  fontWeight: FontWeight.w900,
                                  height: 1,
                                  color: ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              score.grade,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            12,
                            10,
                            best ? 64 : 12,
                            8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                inspection.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                sub,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.outline,
                                ),
                              ),
                              const Spacer(),
                              _Bars(score: score),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (best)
                Positioned(
                  right: 6,
                  top: 18,
                  child: PopIn(
                    delay: stampDelay,
                    rotation: 0.6,
                    child: const BestStamp(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「いちばん静か」の朱の丸印。
class BestStamp extends StatelessWidget {
  const BestStamp({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    const shu = Color(0xFFC23B2A);
    return Transform.rotate(
      angle: 0.17,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: shu, width: 2.5),
          color: Theme.of(
            context,
          ).colorScheme.surfaceContainerLow.withValues(alpha: 0.9),
        ),
        // 丸の大きさは固定なので、文字を大きくする設定でも 2 行のまま丸に収める。
        child: Padding(
          padding: EdgeInsets.all(size * 0.12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'いちばん\n静か',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: shu,
                fontWeight: FontWeight.w900,
                fontSize: size * 0.2,
                height: 1.15,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.score});

  final InspectionScore score;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final (i, key) in _barKeys.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: _bar(context, scheme, key, _barLabels[i])),
        ],
      ],
    );
  }

  Widget _bar(
    BuildContext context,
    ColorScheme scheme,
    String key,
    String label,
  ) {
    final c = score.components.where((c) => c.key == key).firstOrNull;
    final level = c == null ? null : PlanMark.levelOf(c.penalty);
    final fill = c == null
        ? 0.0
        : (1 - c.penalty / (_maxPenalty[key] ?? 20)).clamp(0.12, 1.0);
    final color = level == MarkLevel.weak ? scheme.tertiary : scheme.secondary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 28,
          color: scheme.surfaceContainerHighest,
          alignment: Alignment.bottomCenter,
          child: c == null
              ? null
              : FractionallySizedBox(
                  heightFactor: fill,
                  widthFactor: 1,
                  child: ColoredBox(color: color),
                ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            height: 1,
            color: c == null ? scheme.outline : scheme.onSurface,
          ),
        ),
      ],
    );
  }
}
