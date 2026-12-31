import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../today.dart';
import 'town_talk.dart';
import 'town_theme.dart';

/// 新しい画面で始める人の初回: 開いてすぐ先生が話しかけて1問 → 答えに先生が返す（好きなだけ続けられる）→ 試験日 → ホーム。
/// 1日の量は「きょうのクイズ」で決まっているので聞かない。これまでの画面で始める人は onboarding_screen.dart のまま
class TownOnboarding extends StatefulWidget {
  const TownOnboarding({super.key, required this.onDone, @visibleForTesting this.startAtDate = false});

  /// 初回を終えてホームへ
  final VoidCallback onDone;

  /// 試験日の画面から始める（画面の確かめ用）
  final bool startAtDate;

  @override
  State<TownOnboarding> createState() => _TownOnboardingState();
}

class _TownOnboardingState extends State<TownOnboarding> {
  static const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];
  late bool _date = widget.startAtDate;
  Map<String, dynamic>? _opening;

  /// 既定はサーバーの試験日（設定が無ければ次の学科試験の日）。過ぎていたら、決めていない扱い
  late final DateTime? _standard = _examDefault();
  late DateTime? _exam = _standard;

  @override
  void initState() {
    super.initState();
    _opening = ((AppScope.read(context).home?['study'] as Map?)?['opening'] as Map?)?.cast<String, dynamic>();
    AppInsights.logScreen('onboarding_talk');
  }

  DateTime? _examDefault() {
    final d = DateTime.tryParse(AppScope.read(context).home?['examDate'] as String? ?? '');
    final now = DateTime.now();
    return d == null || d.isBefore(DateTime(now.year, now.month, now.day)) ? null : d;
  }

  DateTime get _fallback => _standard ?? Today.guessExamDay(DateTime.now());

  void _toDate() {
    setState(() => _date = true);
    AppInsights.logScreen('onboarding_date');
  }

  Future<void> _saveDate() async {
    final state = AppScope.read(context);
    final d = _exam;
    widget.onDone();
    if (d == null) return;
    try {
      await state.api.patchSettings({'examDate': Today.ymd(d)});
      await state.refreshQuietly();
    } catch (_) {
      // 保存できなくても先へ進める（設定からあとで入れられる）
    }
  }

  Future<void> _pickDate() async {
    var picked = _exam ?? _fallback;
    final now = DateTime.now();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Palette.paper,
      routeSettings: const RouteSettings(name: 'onboarding_date_pick'),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 216,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: picked,
                minimumDate: DateTime(now.year, now.month, now.day),
                maximumDate: DateTime(now.year + 3, 12, 31),
                dateOrder: DatePickerDateOrder.ymd,
                onDateTimeChanged: (v) => picked = v,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('この日にする')),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) setState(() => _exam = picked);
  }

  @override
  Widget build(BuildContext context) {
    if (!_date) return TownTalkScreen(chapterId: _opening?['chapterId'] as String? ?? 'ch01', opening: _opening, onLeave: _toDate);
    final d = _exam, shown = d ?? _fallback;
    final standard = d != null && _standard != null && Today.ymd(d) == Today.ymd(_standard);
    return TownFrame(
      child: Scaffold(
        backgroundColor: Town.cream,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(top: 28, bottom: 16),
                        children: [
                          Text('試験日は\nいつですか', style: Town.maru(32, height: 1.3)),
                          const SizedBox(height: 24),
                          Semantics(
                            selected: d != null,
                            button: true,
                            child: Pressable(
                              onTap: d == null ? () => setState(() => _exam = _fallback) : _pickDate,
                              haptic: false,
                              child: AnimatedContainer(
                                key: const ValueKey('onboarding_exam_day'),
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                                decoration: BoxDecoration(
                                  color: d != null ? Town.sky : Palette.paper,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: d != null ? Town.night : Palette.line, width: d != null ? 2 : 1),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${shown.year}年${shown.month}月${shown.day}日（${_weekdays[shown.weekday - 1]}）',
                                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink),
                                    ),
                                    if (standard) const Text('次の学科試験の日', style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // 文字を大きくした小さい画面では 1 行に収まらないので、折り返して 2 段にする
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton(
                                onPressed: _pickDate,
                                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                                child: const Text('ほかの日を選ぶ'),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _exam = null),
                                style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: d == null ? Palette.primary : Palette.inkSoft),
                                child: const Text('まだ決めていない'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Pressable(
                      onTap: _saveDate,
                      child: Container(
                        key: const ValueKey('onboarding_next'),
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Town.night, borderRadius: BorderRadius.circular(18)),
                        child: Text('ホームへ', style: Town.maru(18, color: Colors.white)),
                      ),
                    ),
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
