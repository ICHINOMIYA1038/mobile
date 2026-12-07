import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/app_scope.dart';
import '../../data/viewing_pack.dart';
import '../../logic/inspection_pdf.dart';
import '../../logic/inspection_scorer.dart';
import '../../models/inspection.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/property_card.dart';
import '../widgets/viewing_pack_sheet.dart';
import 'home_screen.dart';
import 'inspection_result_screen.dart';

/// 物件の比較。回った部屋を物件のチラシのような札で並べ、内見の順から静かな順へ並べ替える。
///
/// 内見パックが無いときは、新しい 2 件だけを並べる(1.2 より前から使っている人はパックあり扱い)。
class InspectionListScreen extends StatelessWidget {
  const InspectionListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('比べる')),
      bottomNavigationBar: const AdBannerSlot(),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            services.inspections,
            services.viewingPack,
          ]),
          builder: (context, _) {
            final all = services.inspections.inspections;
            if (all.isEmpty) {
              return Center(
                child: Text(
                  '診断がまだありません',
                  style: TextStyle(color: scheme.outline),
                ),
              );
            }
            final unlocked = services.viewingPack.unlocked;
            // 保存は新しい順。パックが無ければ新しい 2 件だけ並べる。
            final compared = unlocked
                ? all
                : all.take(freeCompareLimit).toList();
            final others = unlocked
                ? const <Inspection>[]
                : all.skip(freeCompareLimit).toList();
            return ListView(
              padding: readablePadding(
                context,
                const EdgeInsets.fromLTRB(20, 4, 20, 24),
              ),
              children: [
                Text(
                  compared.length >= 2 ? '静かな順' : '1 件目',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: scheme.outline),
                ),
                const SizedBox(height: 12),
                _SortingCards(
                  // 中身が変わったら並べ替えをやり直す。
                  key: ValueKey(compared.map((i) => i.id).join(',')),
                  inspections: compared,
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  _LockedMore(count: others.length),
                  const SizedBox(height: 20),
                  for (final i in others) _OtherTile(inspection: i),
                ],
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('内見レポートを書き出す(PDF)'),
                  onPressed: () => _sharePdf(context, compared),
                ),
                const SizedBox(height: 12),
                Text(
                  '長押しで削除。同じ端末で測った目安です。',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: scheme.outline),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _sharePdf(
    BuildContext context,
    List<Inspection> compared,
  ) async {
    if (!await ensureViewingPack(context, from: 'compare_pdf')) return;
    if (!context.mounted) return;
    // パックを買った直後は全件を入れる。
    final list = AppScope.of(context).inspections.inspections;
    await AppInsights.logEvent(
      'report_pdf_shared',
      parameters: {'count': list.length},
    );
    if (!context.mounted) return;
    await InspectionPdf.share(list, anchor: shareAnchor(context));
  }
}

/// 札を内見の順に置き、少し待ってから静かな順へ動かす。いちばん静かな札に印。
class _SortingCards extends StatefulWidget {
  const _SortingCards({super.key, required this.inspections});

  final List<Inspection> inspections;

  @override
  State<_SortingCards> createState() => _SortingCardsState();
}

class _SortingCardsState extends State<_SortingCards> {
  static const _gap = 12.0;
  static const _moveDelay = Duration(milliseconds: 450);
  static const _move = Duration(milliseconds: 700);

  late final List<(Inspection, InspectionScore)> _visited;
  late final List<(Inspection, InspectionScore)> _sorted;
  bool _isSorted = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // 保存は新しい順なので、内見した順(古い順)に直す。
    _visited = [
      for (final i in widget.inspections.reversed)
        (i, const InspectionScorer().score(i)),
    ];
    _sorted = [..._visited]
      ..sort((a, b) => InspectionScore.compareByScore(a.$2, b.$2));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context) || _visited.length < 2) {
      _isSorted = true;
      return;
    }
    Future.delayed(_moveDelay, () {
      if (mounted) setState(() => _isSorted = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final order = _isSorted ? _sorted : _visited;
    final best = _sorted.length >= 2 && _sorted.first.$2.isEvaluated
        ? _sorted.first.$1.id
        : null;
    final cardHeight = PropertyCard.heightOf(context);
    final step = cardHeight + _gap;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: step * _visited.length - _gap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (inspection, score) in _visited)
            AnimatedPositioned(
              key: ValueKey(inspection.id),
              duration: reduce ? Duration.zero : _move,
              curve: Curves.easeOutBack,
              left: 0,
              right: 0,
              top: step * order.indexWhere((e) => e.$1.id == inspection.id),
              height: cardHeight,
              child: PropertyCard(
                inspection: inspection,
                score: score,
                best: _isSorted && inspection.id == best,
                stampDelay: reduce ? Duration.zero : _move,
                onTap: () => _open(context, inspection),
                onLongPress: () => _confirmDelete(context, inspection),
              ),
            ),
        ],
      ),
    );
  }
}

void _open(BuildContext context, Inspection inspection) {
  Navigator.of(context).push(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'inspection_result'),
      builder: (_) => InspectionResultScreen(inspection: inspection),
    ),
  );
}

Future<void> _confirmDelete(BuildContext context, Inspection inspection) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('「${inspection.name}」を削除しますか?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('キャンセル'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('削除'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await AppScope.of(context).inspections.deleteInspection(inspection.id);
}

/// 3 件目からは内見パックで並べる、の札(押すと案内)。
class _LockedMore extends StatelessWidget {
  const _LockedMore({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: () => ensureViewingPack(context, from: 'compare_more'),
      child: Container(
        height: 64,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outline, width: 1.5),
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        ),
        child: Row(
          children: [
            Icon(Icons.lock_outline, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'ほか $count 件も並べる',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              '内見パック',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            Icon(Icons.chevron_right, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

class _OtherTile extends StatelessWidget {
  const _OtherTile({required this.inspection});

  final Inspection inspection;

  @override
  Widget build(BuildContext context) {
    final score = const InspectionScorer().score(inspection);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ScoreChip(score: score),
      title: Text(inspection.name),
      trailing: Icon(
        Icons.chevron_right,
        color: Theme.of(context).colorScheme.outline,
      ),
      onTap: () => _open(context, inspection),
      onLongPress: () => _confirmDelete(context, inspection),
    );
  }
}
