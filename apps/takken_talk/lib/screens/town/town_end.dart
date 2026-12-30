import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../today.dart';
import '../../widgets/teacher.dart';
import '../common/reminder_sheet.dart';
import 'building.dart';
import 'town_data.dart';
import 'town_theme.dart';

/// 1日の終わり。きょう灯った窓を見せて、あした聞くことを1つだけ約束する。「もう少し話す」で true を返す
class TownEndScreen extends StatefulWidget {
  const TownEndScreen({super.key, required this.day, this.first = false});
  final TownDay day;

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
    final main = risen.firstOrNull;
    final wrong = widget.day.wrong.length;
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF3A75C), Color(0xFFFCDCAE), Town.cream]),
          ),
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
                                    children: [
                                      SizedBox(
                                        height: 262,
                                        child: Stack(
                                          alignment: Alignment.topCenter,
                                          children: [
                                            // 灯った窓が無い日に、灯った窓の絵は見せない
                                            if (main != null) const PopIn(child: _BigWindow()),
                                            const Positioned(bottom: 0, child: TownTeacher(mood: TeacherMood.joy, height: 128)),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      Text(main == null ? 'きょうの分、おわり' : (risen.length == 1 ? '窓が1つ明るくなりました' : '窓が${risen.length}つ明るくなりました'), textAlign: TextAlign.center, style: Town.maru(26, height: 1.35)),
                                      const SizedBox(height: 14),
                                      for (final (b, w) in risen.take(3))
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 8),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Padding(
                                                padding: EdgeInsets.only(top: 3),
                                                child: WindowMark(color: Town.lamp, glow: true),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(child: Text(w.title, style: Town.maru(16))),
                                              const SizedBox(width: 8),
                                              Text(
                                                '${w.lit}/${w.points}',
                                                semanticsLabel: '${b.name}、論点${w.points}のうち${w.lit}',
                                                style: Town.maru(16, color: Town.inkSoft),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (main == null)
                                        Text(
                                          '窓は、○×に正解すると灯ります。',
                                          textAlign: TextAlign.center,
                                          style: Town.maru(15, color: Town.inkSoft, height: 1.6),
                                        ),
                                      if (wrong > 0) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                          'まちがえた問題は、あした以降に\n1問ずつ聞き直しますね。',
                                          textAlign: TextAlign.center,
                                          style: Town.maru(16, color: Town.inkSoft, height: 1.6),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            FilledButton(key: const ValueKey('town_end_done'), onPressed: () => Navigator.of(context).pop(false), child: Text(widget.first ? 'つぎへ' : '町にもどる')),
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

class _BigWindow extends StatelessWidget {
  const _BigWindow();

  @override
  Widget build(BuildContext context) => Container(
    width: 176,
    height: 204,
    margin: const EdgeInsets.only(top: 14),
    decoration: BoxDecoration(
      color: Town.lamp,
      border: Border.all(color: Town.night, width: 14),
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [BoxShadow(color: Color(0xFFFFD06A), blurRadius: 60, spreadRadius: 18)],
    ),
    child: const Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: 10,
          height: double.infinity,
          child: ColoredBox(color: Town.night),
        ),
        SizedBox(
          height: 10,
          width: double.infinity,
          child: ColoredBox(color: Town.night),
        ),
      ],
    ),
  );
}
