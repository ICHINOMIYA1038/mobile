import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../common/parts.dart';
import 'flyer.dart';
import 'town_data.dart';
import 'town_home.dart';
import 'town_theme.dart';

/// 町ぜんぶ。科目ごとの通りに、章の建物が並ぶ
class TownMapScreen extends StatelessWidget {
  const TownMapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final town = TownBuilding.listFrom(state.home);
    final total = town.fold(0, (n, b) => n + b.windows.length), lit = town.fold(0, (n, b) => n + b.doneCount);
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        backgroundColor: Town.cream,
        appBar: AppBar(
          backgroundColor: Town.cream,
          foregroundColor: Town.ink,
          title: Text('店頭の物件', style: Town.maru(20)),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: Town.maru(16),
                                children: [
                                  TextSpan(text: '$lit', style: Town.maru(44, height: 1.1)),
                                  TextSpan(text: ' / $total 件 成約'),
                                ],
                              ),
                            ),
                          ),
                          Image.asset('assets/town/t_hello.webp', height: 84, excludeFromSemantics: true),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: Wrap(spacing: 18, runSpacing: 8, children: [_Legend(Icons.check_circle, Town.red, '成約済（論点を全部正解）'), _Legend(Icons.timelapse, Town.inkSoft, '相談中'), _Legend(Icons.circle_outlined, Town.inkSoft, 'これから')]),
                    ),
                    for (final (k, s) in state.subjects.indexed)
                      _Street(
                        name: s.name,
                        exam: s.examQuestions,
                        color: FlyerCard.subjectColors[k % FlyerCard.subjectColors.length],
                        town: [
                          for (final (i, b) in town.indexed)
                            if (s.chapterIds.contains(b.chapter.id)) (i, b),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.icon, this.color, this.label);
  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: Town.maru(14))),
    ],
  );
}

/// 科目1つ。章ごとに、物件図面を並べる
class _Street extends StatelessWidget {
  const _Street({required this.name, required this.exam, required this.color, required this.town});
  final String name;
  final int exam;
  final Color color;
  final List<(int, TownBuilding)> town;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 0),
        child: Text.rich(
          TextSpan(
            text: name,
            style: Town.maru(20),
            children: [
              TextSpan(
                text: '  本試験 $exam問',
                style: Town.maru(14, color: Town.inkSoft),
              ),
            ],
          ),
        ),
      ),
      for (final (i, b) in town)
        Semantics(
          button: true,
          label: '${b.name}。${b.windows.length}件のうち成約${b.doneCount}件。一覧を開く',
          child: Pressable(
            key: ValueKey('building_${b.chapter.id}'),
            onTap: () => showBuilding(context, b, i),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(b.name, style: Town.maru(15))),
                      Text('${b.doneCount} / ${b.windows.length}', style: const TextStyle(fontSize: 13, color: Town.inkSoft)),
                      const Icon(Icons.chevron_right, size: 20, color: Town.inkSoft),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, box) {
                      final cols = box.maxWidth >= 480 ? 8 : 5;
                      final w = (box.maxWidth - (cols - 1) * 8) / cols;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 10,
                        children: [
                          for (final t in b.windows)
                            SizedBox(
                              width: w,
                              child: FlyerCard(window: t, color: color),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// 建物を開く。窓（テーマ）の一覧と、ここから話す・過去問・これまでの会話
Future<void> showBuilding(BuildContext context, TownBuilding b, int index) async {
  final v = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Town.paper,
    routeSettings: RouteSettings(name: 'town_building_${b.chapter.id}'),
    builder: (c) => Theme(
      data: Town.theme(c),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .72,
        maxChildSize: .92,
        builder: (c, scroll) => Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [
                  Text('第${b.chapter.order}章', style: Town.maru(14, color: Town.inkSoft)),
                  Text(b.chapter.title, style: Town.maru(22, height: 1.35)),
                  const SizedBox(height: 14),
                  for (final w in b.windows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(w.isDone ? Icons.check_circle : (w.isLit ? Icons.timelapse : Icons.circle_outlined), size: 20, color: w.isDone ? Town.red : Town.inkSoft),
                          ),
                          const SizedBox(width: 14),
                          Expanded(child: Text(w.isLit && w.isFading ? '${w.title}（再相談）' : w.title, style: Town.maru(16))),
                          const SizedBox(width: 10),
                          Text(
                            '${w.lit}/${w.points}',
                            semanticsLabel: '論点${w.points}のうち${w.lit}',
                            style: Town.maru(15, color: Town.inkSoft),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(key: const ValueKey('building_talk'), onPressed: () => Navigator.pop(c, 'talk'), child: const Text('この章の相談を受ける')),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Flexible(
                          child: TextButton(onPressed: () => Navigator.pop(c, 'kakomon'), child: const Text('過去問を解く')),
                        ),
                        Flexible(
                          child: TextButton(onPressed: () => Navigator.pop(c, 'classic'), child: const Text('テキストと会話')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (v == null || !context.mounted) return;
  final state = AppScope.read(context);
  switch (v) {
    case 'talk':
      await openTownTalk(context, chapterId: b.chapter.id);
    case 'kakomon':
      await openKakomon(context, set: b.chapter.id, label: '第${b.chapter.order}章', pointTitle: b.name);
      await state.refreshQuietly();
    case 'classic':
      await openChapter(context, b.chapter.id);
      await state.refreshQuietly();
  }
}
