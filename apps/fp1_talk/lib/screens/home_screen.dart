import 'package:app_insights/app_insights.dart';
import 'package:flutter/material.dart';

import '../ads/ad_banner.dart';
import '../config.dart';
import '../models/core.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/cap_notice.dart';
import '../widgets/readable.dart';
import 'common/parts.dart';
import 'home/today_section.dart';
import 'map_screen.dart';
import 'pro/analysis_screen.dart';
import 'pro/mock_screen.dart';
import 'pro_screen.dart';

/// 「学ぶ」タブ。上は宅建アプリの案 A と同じ（試験までの日数 → 今週の花丸 → 今日の10問 → 基礎編の1周目）、下に Pro の道具・前回の続き・カリキュラム。
/// データは AppState.home（タブを開くたびに main.dart が取り直す）。
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final home = state.home ?? const {};
    final progress = (home['progress'] as Map?)?.cast<String, dynamic>() ?? const {};
    final byId = {for (final p in (progress['chapters'] as List? ?? const [])) (p as Map)['chapterId'] as String: p.cast<String, dynamic>()};
    return Scaffold(
      // Pro でない人にだけ、一覧の下にバナー（下のタブの上）
      bottomNavigationBar: const AdBanner(),
      appBar: AppBar(
        title: const Text('pAIrOf FP1級', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton.icon(
            onPressed: () => _openMap(context),
            icon: const Icon(Icons.map_outlined),
            label: const Text('学習の地図'),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: state.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Readable(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TodaySection(),
                  if (!state.unlimited && state.capToday > 0 && state.usedToday >= state.capToday)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: CapNotice('今日話せる回数を使い切りました。明日の0時にまた話せます。'),
                    ),
                  if (AppConfig.proTools) ...[
                    const SizedBox(height: 32),
                    _ProTools(pro: state.me?['pro'] == true),
                  ],
                  if (home['resume'] is Map) ...[
                    const SizedBox(height: 20),
                    _Resume(resume: (home['resume'] as Map).cast<String, dynamic>()),
                  ],
                  const SizedBox(height: 28),
                  const Text(
                    'カリキュラム',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Palette.ink),
                  ),
                  const SizedBox(height: 4),
                  Text('6分野を、基礎編（四答択一${home['examQuestions'] ?? 50}問）の出題数と応用編（設例の空欄・計算）を見て並べています。上から順に進めるのが最短です。', style: Theme.of(context).textTheme.bodySmall),
                  for (final s in state.subjects) ...[
                    const SizedBox(height: 20),
                    SubjectHeading(name: s.name, examQuestions: s.examQuestions),
                    if (s.summary.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 8),
                        child: Text(s.summary, style: Theme.of(context).textTheme.bodySmall),
                      ),
                    for (final id in s.chapterIds)
                      if (state.chapter(id) case final c?)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _ChapterTile(chapter: c, progress: byId[id], items: state.itemCount(id)),
                        ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 地図からも章を開けるので、戻ったら取り直す
  static void _openMap(BuildContext context) {
    final state = AppScope.read(context);
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => const MapScreen(),
            settings: const RouteSettings(name: 'map'),
          ),
        )
        .then((_) => state.refresh());
  }
}

/// 章の会話を開き、戻ったら進み具合・続きからを取り直す
void _open(BuildContext context, String chapterId) {
  final state = AppScope.read(context);
  openChapter(context, chapterId).then((_) => state.refresh());
}

/// Pro の学習ツール（苦手分析と学習プラン・模擬試験）。Pro でない人には「Pro」の印を付ける。
/// 苦手分析は Pro でなくても開ける（科目ごとの正答率だけ見せて、Pro で何が増えるかを伝える）。模擬試験は Pro の案内を開く。
class _ProTools extends StatelessWidget {
  const _ProTools({required this.pro});
  final bool pro;

  void _analysis(BuildContext context) {
    AppInsights.logEvent('pro_tool_open', parameters: {'tool': 'analysis', 'pro': pro ? 1 : 0});
    final state = AppScope.read(context);
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AnalysisScreen(), settings: const RouteSettings(name: 'pro_analysis')))
        .then((_) => state.refresh());
  }

  void _mock(BuildContext context) {
    AppInsights.logEvent('pro_tool_open', parameters: {'tool': 'mock', 'pro': pro ? 1 : 0});
    if (!pro) {
      ProScreen.show(context, reason: 'mock');
      return;
    }
    final state = AppScope.read(context);
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const MockIntroScreen(), settings: const RouteSettings(name: 'pro_mock')))
        .then((_) => state.refresh());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Pro の学習ツール', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 6),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _ToolRow(key: const Key('tool-analysis'), icon: Icons.insights, title: '苦手分析と学習プラン', sub: '予測点（200点満点）・分野と論点ごとの出来と、AI が作る今週のプラン', locked: !pro, onTap: () => _analysis(context)),
            const Divider(height: 1),
            _ToolRow(key: const Key('tool-mock'), icon: Icons.timer_outlined, title: '模擬試験（基礎編・応用編 各150分）', sub: '本試験と同じ形式・時間で解いて、点数と予測点', locked: !pro, onTap: () => _mock(context)),
          ],
        ),
      ),
    ],
  );
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({super.key, required this.icon, required this.title, required this.sub, required this.locked, required this.onTap});
  final IconData icon;
  final String title;
  final String sub;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Icon(icon, color: Palette.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.5, color: Palette.ink)),
                Text(sub, style: const TextStyle(fontSize: 12, height: 1.5, color: Palette.inkSoft)),
              ],
            ),
          ),
          if (locked) ...[const SizedBox(width: 8), const ProBadge()],
          const Icon(Icons.chevron_right, color: Palette.inkFaint),
        ],
      ),
    ),
  );
}

/// 前回の続きから（章の会話）。先生と章ごとに学ぶ入口
class _Resume extends StatelessWidget {
  const _Resume({required this.resume});
  final Map<String, dynamic> resume;

  @override
  Widget build(BuildContext context) {
    final topic = resume['topic'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('先生と学ぶ（前回の続きから）', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(context, resume['chapterId'] as String),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  const Icon(Icons.forum_outlined, color: Palette.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('第${resume['order']}章 ${resume['title']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.5, color: Palette.ink)),
                        if (topic != null) Text(topic, style: const TextStyle(fontSize: 12, height: 1.5, color: Palette.inkSoft)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Palette.inkFaint),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 章の行。進み具合は「説明を聞いた論点」と「解いた問題」の2つ（棒は論点の説明）
class _ChapterTile extends StatelessWidget {
  const _ChapterTile({required this.chapter, required this.progress, this.items = 0});
  final ChapterSummary chapter;
  final Map<String, dynamic>? progress;

  /// この章の本試験形式の問題の数（0 なら入口を出さない）
  final int items;

  @override
  Widget build(BuildContext context) {
    final c = chapter;
    final p = progress;
    final taught = (p?['pointsTaught'] as num?)?.toInt() ?? 0;
    final points = (p?['points'] as num?)?.toInt() ?? c.pointCount;
    final seen = (p?['seen'] as num?)?.toInt() ?? 0;
    final total = (p?['total'] as num?)?.toInt() ?? c.questionCount;
    final started = taught > 0 || seen > 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _open(context, c.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '第${c.order}章',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.primary),
                        ),
                        Text(
                          c.title,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.5, color: Palette.ink),
                        ),
                        const SizedBox(height: 2),
                        Text('${c.topics.length}テーマ・論点${c.pointCount}・${c.questionCount}問・図解${c.figureCount}枚', style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
                        const SizedBox(height: 8),
                        ProgressBar(value: points == 0 ? 0 : taught / points),
                        if (started) ...[
                          const SizedBox(height: 4),
                          Text(
                            '説明済み $taught/$points・解いた問題 $seen/$total',
                            style: const TextStyle(fontSize: 12, color: Palette.primary, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Palette.inkFaint),
                ],
              ),
            ),
          ),
          // 会話で学んだ章の本試験形式の問題へ（「本試験形式」タブの「章ごと」と同じ）
          if (items > 0)
            InkWell(
              key: Key('chapter-items-${c.id}'),
              onTap: () {
                final state = AppScope.read(context);
                openItems(context, set: c.id, label: '第${c.order}章 ${c.short.isNotEmpty ? c.short : c.title}').then((_) => state.refresh());
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Palette.line))),
                child: Row(
                  children: [
                    const Icon(Icons.edit_note, size: 20, color: Palette.primary),
                    const SizedBox(width: 6),
                    Expanded(child: Text('この章の本試験形式の問題を解く（$items問）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.primary))),
                    const Icon(Icons.chevron_right, size: 20, color: Palette.primary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
