import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../common/parts.dart';
import 'ledger.dart';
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
          title: Text('物件台帳', style: Town.mincho(19)),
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
                                style: Town.mincho(14, color: Town.inkSoft),
                                children: [
                                  const TextSpan(text: '成約 '),
                                  TextSpan(text: '$lit', style: ledgerNum(44)),
                                  TextSpan(text: ' / $total 件'),
                                ],
                              ),
                            ),
                          ),
                          Image.asset('assets/town/t_hello.webp', height: 76, excludeFromSemantics: true),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Text('テーマの論点を全部答えられると、朱の「済」が付きます。', style: Town.gothic(13, color: Town.inkSoft)),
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

/// 科目1つ。章ごとに、物件台帳の行を並べる
class _Street extends StatelessWidget {
  const _Street({required this.name, required this.exam, required this.town});
  final String name;
  final int exam;
  final List<(int, TownBuilding)> town;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 34, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: name,
            style: Town.mincho(22),
            children: [
              TextSpan(
                text: '　本試験 $exam問',
                style: Town.mincho(13, color: Town.inkSoft, weight: FontWeight.w300),
              ),
            ],
          ),
        ),
        for (final (i, b) in town)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Semantics(
              button: true,
              label: '${b.name}。${b.windows.length}件のうち成約${b.doneCount}件。開く',
              child: InkWell(
                onTap: () => showBuilding(context, b, i),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LedgerHead(
                      key: ValueKey('building_${b.chapter.id}'),
                      b.name,
                      trailing: Text('成約 ${b.doneCount} / ${b.windows.length}', style: Town.mincho(13, color: Town.inkSoft)),
                    ),
                    for (final t in b.windows) TopicRow(t),
                  ],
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
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '第${b.chapter.order}章',
                              style: Town.mincho(13, color: Town.inkSoft, weight: FontWeight.w300),
                            ),
                            Text(b.chapter.title, style: Town.mincho(21, height: 1.35)),
                          ],
                        ),
                      ),
                      Spot(b.chapter.id, height: 72, paper: Town.paper),
                    ],
                  ),
                  const SizedBox(height: 14),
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
