import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../today.dart';
import '../common/reminder_sheet.dart';
import 'flyer.dart';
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

  /// 相談票に「済」の印
  Widget _ticket(TownClient client) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Town.night, width: 7)),
          boxShadow: [BoxShadow(color: Color(0x14000000), offset: Offset(0, 3))],
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 84, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('きょうの相談', style: Town.maru(14)),
            const SizedBox(height: 8),
            Text(client.who, style: const TextStyle(fontSize: 14, color: Town.inkSoft)),
            Text('「${client.ask}」', style: Town.maru(18, height: 1.45)),
          ],
        ),
      ),
      Positioned(
        right: 12,
        bottom: 10,
        child: PopIn(
          child: Transform.rotate(
            angle: -.2,
            child: Container(
              width: 62,
              height: 62,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .8),
                border: Border.all(color: Town.red, width: 3),
              ),
              child: Semantics(
                label: '済',
                child: Text(
                  '済',
                  textScaler: TextScaler.noScaling,
                  style: Town.maru(22, color: Town.red),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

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
                              child: Center(
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      _ticket(client),
                                      const SizedBox(height: 14),
                                      Container(
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          border: Border(left: BorderSide(color: Color(0xFFC48A1A), width: 5)),
                                        ),
                                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${client.who}から', style: const TextStyle(fontSize: 13, color: Town.inkSoft)),
                                            Text('「${client.thanks}」', style: const TextStyle(fontSize: 16, height: 1.6, color: Town.ink)),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Text('きょうは${widget.day.steps}回答えました。', style: Town.maru(16)),
                                      if (wrong > 0) Text('まちがえた$wrong問は、あした以降に1問ずつ聞き直します。', style: const TextStyle(fontSize: 15, height: 1.6, color: Town.ink)),
                                      if (risen.isNotEmpty) ...[
                                        const SizedBox(height: 16),
                                        Text(risen.any((e) => e.$2.isDone) ? '成約した物件' : '進んだ物件', style: Town.maru(14, color: Town.inkSoft)),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children: [
                                            for (final (_, w) in risen.take(4))
                                              SizedBox(
                                                width: 84,
                                                child: FlyerCard(window: w, color: FlyerCard.subjectColors[0], stamp: true),
                                              ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 16),
                                      Container(
                                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                                        decoration: BoxDecoration(border: Border.all(color: Town.ink, width: 1.5)),
                                        child: Text.rich(
                                          TextSpan(
                                            style: const TextStyle(fontSize: 15, height: 1.6, color: Town.ink),
                                            children: [
                                              TextSpan(text: 'あした　', style: Town.maru(15)),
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
