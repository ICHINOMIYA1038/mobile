import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/teacher.dart';
import '../home/today_section.dart';
import '../common/parts.dart';
import 'town_data.dart';
import 'town_home.dart';
import 'town_theme.dart';

/// すべての章。科目ごとに、章のカードが並ぶ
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
        appBar: AppBar(title: const Text('すべての章')),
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
                      child: HomeCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Hanamaru(size: 34),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      style: const TextStyle(fontSize: 14, color: Palette.inkSoft),
                                      children: [
                                        TextSpan(
                                          text: '$lit',
                                          style: Town.num(32, color: Palette.primary, weight: FontWeight.w900),
                                        ),
                                        TextSpan(text: ' / $total テーマ'),
                                      ],
                                    ),
                                  ),
                                ),
                                const TeacherAvatar(mood: TeacherMood.hello, size: 52),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text('テーマの論点を全部答えられると、花丸が付きます。', style: TextStyle(fontSize: 13, height: 1.6, color: Palette.inkSoft)),
                          ],
                        ),
                      ),
                    ),
                    for (final s in state.subjects)
                      _Street(
                        name: s.name,
                        exam: s.examQuestions,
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

/// 科目1つ。章ごとのカードに、テーマの行を並べる
class _Street extends StatelessWidget {
  const _Street({required this.name, required this.exam, required this.town});
  final String name;
  final int exam;
  final List<(int, TownBuilding)> town;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SubjectHeading(name: name, examQuestions: exam),
        for (final (i, b) in town)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              button: true,
              label: '${b.name}。${b.windows.length}テーマのうち花丸${b.doneCount}。開く',
              child: GestureDetector(
                key: ValueKey('building_${b.chapter.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => showBuilding(context, b, i),
                child: HomeCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CardHead(
                        '第${b.chapter.order}章　${b.name}',
                        trailing: Text(
                          '${b.doneCount} / ${b.windows.length}',
                          style: Town.num(14, color: Palette.inkSoft, weight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final (n, t) in b.windows.indexed) TopicRow(t, last: n == b.windows.length - 1),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// 建物を開く。窓（テーマ）の一覧と、ここから話す・過去問・これまでの会話
Future<void> showBuilding(BuildContext context, TownBuilding b, int index) async {
  final v = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Palette.paper,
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
                  Text('第${b.chapter.order}章', style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
                  Text(
                    b.chapter.title,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.4, color: Palette.ink),
                  ),
                  const SizedBox(height: 8),
                  for (final w in b.windows) TopicRow(w),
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
