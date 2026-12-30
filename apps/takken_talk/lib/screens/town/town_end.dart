import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/teacher.dart';
import '../../today.dart';
import '../common/reminder_sheet.dart';
import '../home/today_section.dart';
import 'town_data.dart';
import 'town_theme.dart';

/// 1日の終わり。きょう進んだテーマと合格の目安までの距離を見せて、あした聞くことを1つだけ約束する。「もう少し話す」で true を返す
class TownEndScreen extends StatefulWidget {
  const TownEndScreen({super.key, required this.day, required this.chapterId, this.first = false});
  final TownDay day;

  /// きょう相談を受けた章（相談に来た人を出す）
  final String chapterId;

  /// 初回の会話の終わり。通知の案内は、試験日を決めたあとの日に回す
  final bool first;

  @override
  State<TownEndScreen> createState() => _TownEndScreenState();
}

class _TownEndScreenState extends State<TownEndScreen> {
  List<TownBuilding>? _town;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    final userId = state.api.userId;
    await state.refreshQuietly();
    if (userId != null) await Today.markDone(userId, widget.day.day);
    if (!mounted) return;
    setState(() => _town = TownBuilding.listFrom(state.home));
    AppInsights.logEvent('town_day_end', parameters: {'wrong': widget.day.wrong.length, 'lit': _risen.length});
    await syncReminder(state);
    if (widget.day.wrong.isEmpty) {
      if (mounted && !MediaQuery.disableAnimationsOf(context)) Celebration.burst(context, colors: const [Palette.hanamaru, Palette.highlight, Palette.primary]);
      ReviewPrompter.instance.recordWin();
    }
    if (!widget.first && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (mounted) await offerReminderOnce(context);
    }
  }

  /// きょう明るくなった窓
  List<(TownBuilding, TownWindow)> get _risen => [
    for (final b in _town ?? const <TownBuilding>[])
      for (final w in b.windows)
        if (w.lit > (widget.day.before['${b.chapter.id}/${w.key}'] ?? 0)) (b, w),
  ];

  @override
  Widget build(BuildContext context) {
    final risen = _risen;
    final client = TownClient.of(widget.chapterId, _town?.where((b) => b.chapter.id == widget.chapterId).firstOrNull?.name ?? '');
    final wrong = widget.day.wrong.length;
    final state = AppScope.of(context);
    final score = TownScore.from(state.subjects, _town ?? const []);
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        body: SafeArea(
          child: _town == null
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const PopIn(child: Hanamaru(size: 56)),
                                            const SizedBox(height: 8),
                                            const Text(
                                              'きょうの相談 おわり',
                                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Palette.ink, height: 1.3),
                                            ),
                                            Text('${widget.day.steps}問に答えました', style: const TextStyle(fontSize: 15, color: Palette.inkSoft)),
                                          ],
                                        ),
                                      ),
                                      const TownTeacher(mood: TeacherMood.joy, height: 112),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                                    decoration: BoxDecoration(color: Palette.highlightSoft, borderRadius: BorderRadius.circular(12)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('${client.who}から', style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
                                        const SizedBox(height: 2),
                                        Text(
                                          '「${client.thanks}」',
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.55, color: Palette.ink),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  HomeCard(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        CardHead(
                                          'いま答えられる問題',
                                          trailing: MediaQuery.withNoTextScaling(
                                            child: Text.rich(
                                              TextSpan(
                                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                                                children: [
                                                  TextSpan(
                                                    text: '${score.expected}',
                                                    style: Town.num(40, color: Palette.primary, weight: FontWeight.w900),
                                                  ),
                                                  TextSpan(text: ' / ${score.total}問'),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        PassBar(score: score),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  HomeCard(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        const CardHead('きょうの記録'),
                                        const SizedBox(height: 4),
                                        for (final (_, w) in risen.take(4)) TopicRow(w, fresh: true),
                                        if (wrong > 0)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 10),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Padding(
                                                  padding: EdgeInsets.only(top: 3, right: 6),
                                                  child: Icon(Icons.replay, size: 16, color: Palette.warning),
                                                ),
                                                Expanded(
                                                  child: Text('まちがえた$wrong問は、あした以降に1問ずつ聞き直します。', style: const TextStyle(fontSize: 15, height: 1.6, color: Palette.ink)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        Padding(
                                          padding: const EdgeInsets.only(top: 10),
                                          child: Text(wrong > 0 ? 'あしたは、同じお客さんから、もう1件来ます。' : 'あしたは、次の相談が来ます。', style: const TextStyle(fontSize: 15, height: 1.6, color: Palette.ink)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(key: const ValueKey('town_end_done'), onPressed: () => Navigator.of(context).pop(false), child: Text(widget.first ? 'つぎへ' : 'ホームにもどる')),
                          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('もう少し話す')),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
