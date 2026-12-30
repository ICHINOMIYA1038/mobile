import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../common/parts.dart';
import 'building.dart';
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
    final total = town.fold(0, (n, b) => n + b.windows.length), lit = town.fold(0, (n, b) => n + b.litCount);
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        backgroundColor: Town.sky,
        appBar: AppBar(
          backgroundColor: Town.sky,
          foregroundColor: Town.ink,
          title: Text('町', style: Town.maru(20)),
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
                                  TextSpan(text: ' / $total の窓'),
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
                      child: Wrap(spacing: 18, runSpacing: 8, children: [_Legend(Town.lamp, '答えられた'), _Legend(Town.fading, '復習の時期'), _Legend(Town.dark, 'これから')]),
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

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      WindowMark(color: color, size: 14),
      const SizedBox(width: 6),
      Text(label, style: Town.maru(14)),
    ],
  );
}

class _Street extends StatelessWidget {
  const _Street({required this.name, required this.exam, required this.town});
  final String name;
  final int exam;
  final List<(int, TownBuilding)> town;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 10),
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
      LayoutBuilder(
        builder: (context, box) {
          final n = town.length;
          final slot = (box.maxWidth - 24) / n;
          // 大きな建物ほど幅も広く。ただし1棟だけの通りで大きくなりすぎない
          double width(TownBuilding b) => (BuildingView.columns(b.windows.length) * 27 + 20) * ((slot - 10) / 128).clamp(.6, 1.0);
          return Stack(
            children: [
              Positioned(left: 0, right: 0, bottom: 0, top: null, child: Container(height: 74, color: Town.ground)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (i, b) in town)
                      SizedBox(
                        width: slot,
                        child: Pressable(
                          key: ValueKey('building_${b.chapter.id}'),
                          onTap: () => showBuilding(context, b, i),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BuildingView(windows: b.windows, index: i, width: width(b)),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 42,
                                child: Text(
                                  b.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                                  style: Town.maru(13, color: const Color(0xFF3A2A12), height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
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
                            child: WindowMark(color: !w.isLit ? Town.dark : (w.isFading ? Town.fading : Town.lamp), glow: w.isLit && !w.isFading),
                          ),
                          const SizedBox(width: 14),
                          Expanded(child: Text(w.isFading ? '${w.title}（復習の時期）' : w.title, style: Town.maru(16))),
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
                    FilledButton(key: const ValueKey('building_talk'), onPressed: () => Navigator.pop(c, 'talk'), child: const Text('ここで話す')),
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
