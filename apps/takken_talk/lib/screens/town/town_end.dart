import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../today.dart';
import '../common/reminder_sheet.dart';
import 'ledger.dart';
import 'town_data.dart';
import 'town_theme.dart';

/// 1日の終わり。きょう灯った窓を見せて、あした聞くことを1つだけ約束する。「もう少し話す」で true を返す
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
    if (widget.day.wrong.isEmpty) ReviewPrompter.instance.recordWin();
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
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(color: Town.cream),
          child: SafeArea(
            child: _town == null
                ? const Center(child: CircularProgressIndicator(color: Town.night))
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Align(alignment: Alignment.centerRight, child: Image.asset('assets/town/t_happy.webp', height: 84, excludeFromSemantics: true)),
                                      Ticket(label: 'きょうのご相談', who: client.who, ask: '「${client.ask}」', done: true, fresh: true),
                                      const SizedBox(height: 18),
                                      Text('${client.who}から', style: Town.gothic(13, color: Town.inkSoft)),
                                      const SizedBox(height: 2),
                                      Text('「${client.thanks}」', style: Town.pen(19)),
                                      const SizedBox(height: 26),
                                      LedgerHead('きょうの記録', trailing: Text('${widget.day.steps} 問', style: ledgerNum(17))),
                                      for (final (_, w) in risen.take(4)) TopicRow(w, fresh: true),
                                      if (wrong > 0) LedgerRow(child: Text('まちがえた$wrong問は、あした以降に1問ずつ聞き直します。', style: Town.gothic(15))),
                                      LedgerRow(
                                        child: Text.rich(
                                          TextSpan(
                                            style: Town.gothic(15),
                                            children: [
                                              TextSpan(text: 'あした　', style: Town.mincho(15)),
                                              TextSpan(text: wrong > 0 ? '同じお客さんから、もう1件来ます。' : '次の相談が来ます。'),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            FilledButton(key: const ValueKey('town_end_done'), onPressed: () => Navigator.of(context).pop(false), child: Text(widget.first ? 'つぎへ' : '店にもどる')),
                            TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('もう少し話す')),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
