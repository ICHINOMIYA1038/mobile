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
import '../../widgets/hanamaru.dart';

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

  /// 終わりに記録を取り直せなかった。下の数字はきょうの分が入る前のまま
  bool _stale = false;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    final userId = state.api.userId;
    // つながっているのに返事が来ないとき、読み込みの輪のまま待たせない（遅れたら「読み直す」の知らせを出す）
    final fresh = await state.refreshQuietly(light: true).timeout(const Duration(seconds: 6), onTimeout: () => false);
    if (userId != null) await Today.markDone(userId, widget.day.day);
    if (!mounted) return;
    setState(() {
      _town = TownBuilding.listFrom(state.home);
      _stale = !fresh;
    });
    AppInsights.logEvent('town_day_end', parameters: {'wrong': widget.day.wrong.length, 'lit': _risen.length, 'stale': fresh ? 0 : 1});
    await syncReminder(state);
    if (widget.day.wrong.isEmpty && mounted && !MediaQuery.disableAnimationsOf(context)) Celebration.burst(context, colors: const [Palette.hanamaru, Palette.highlight, Palette.primary]);
    // きょうのクイズを終えて花丸が付いた直後。まちがいが少なかった日だけ、評価をお願いする（1回目から）。通信に失敗した日は頼まない
    var asked = false;
    if (fresh && widget.day.wrong.length <= 1) {
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      asked = await ReviewPrompter.instance.recordWin(threshold: 1);
    }
    // 評価のお願いを出した日は、通知の案内を重ねない（案内は次の日に回る）
    if (!widget.first && !asked && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (mounted) await offerReminderOnce(context);
    }
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final state = AppScope.read(context);
    final fresh = await state.refreshQuietly(light: true);
    if (!mounted) return;
    setState(() {
      _retrying = false;
      if (fresh) {
        _town = TownBuilding.listFrom(state.home);
        _stale = false;
      }
    });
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
    // 章のテーマを全部終えた日だけ「次の相談」と言う（同じ人の相談が続く日に、うその予告をしない）
    final chapterDone = _town?.where((b) => b.chapter.id == widget.chapterId).firstOrNull?.windows.every((w) => w.isDone) ?? false;
    final state = AppScope.of(context);
    final score = TownScore.from(state.subjects, _town ?? const []);
    return TownFrame(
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
                                              'きょうのクイズ おわり',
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
                                  if (_stale) ...[
                                    Container(
                                      key: const ValueKey('town_end_stale'),
                                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                                      decoration: BoxDecoration(color: Palette.warningSoft, borderRadius: BorderRadius.circular(12)),
                                      child: Row(
                                        children: [
                                          const Expanded(
                                            child: Text('通信できなかったので、下の記録と合格の目安に、きょうの分がまだ入っていません。', style: TextStyle(fontSize: 14, height: 1.6, color: Palette.ink)),
                                          ),
                                          TextButton(onPressed: _retrying ? null : _retry, child: Text(_retrying ? '読み直し中' : '読み直す')),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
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
                                          child: Text(wrong > 0 ? 'あしたは、聞き直しの1問から始めます。' : (chapterDone ? 'あしたは、次の章に進みます。' : 'あしたは、この章の続きからです。'), style: const TextStyle(fontSize: 15, height: 1.6, color: Palette.ink)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  ScoreCard(score: score),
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
