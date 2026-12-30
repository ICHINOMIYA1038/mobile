import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../today.dart';
import '../ui_mode.dart';
import 'learn_screen.dart';
import 'town/town_talk.dart';
import 'town/town_theme.dart';

/// 初回: 開いてすぐ先生が話しかけて1問 → 答えに先生が返す（好きなだけ続けられる）→ 試験日 → 1日の量 → ホーム。
/// このアプリは「AI の先生と話して学ぶ」もの。質問や設定を先に並べると、先生に会う前に閉じられていた
/// （1.1.0 の最初の3週間は、試験日の画面の5人のうち1問目に進んだのは3人）。
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  /// 初回を終えてホームへ（あとでも呼ばれる）
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _names = ['onboarding_talk', 'onboarding_date', 'onboarding_amount'];
  int _page = 0;
  DateTime? _exam = Today.nextExamDay();
  int _size = Today.defaultSize;

  Map<String, dynamic>? _opening;

  @override
  void initState() {
    super.initState();
    _opening = ((AppScope.read(context).home?['study'] as Map?)?['opening'] as Map?)?.cast<String, dynamic>();
    AppInsights.logScreen(_names[0]);
  }

  void _go(int page) {
    setState(() => _page = page);
    AppInsights.logScreen(_names[page]);
  }

  Future<void> _saveDate() async {
    final state = AppScope.read(context);
    final d = _exam;
    // 町の画面は1日の量が決まっているので、聞かずに終わる
    UiModeStore.isTown ? widget.onDone() : _go(2);
    if (d == null) return;
    try {
      await state.api.patchSettings({'examDate': Today.ymd(d)});
      await state.refreshQuietly();
    } catch (_) {
      // 保存できなくても先へ進める（設定からあとで入れられる）
    }
  }

  Future<void> _pickDate() async {
    var picked = _exam ?? Today.nextExamDay();
    final now = DateTime.now();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Palette.paper,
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

  Future<void> _chooseSize() async {
    final state = AppScope.read(context);
    await Today.setSize(_size);
    await state.refreshQuietly();
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => UiModeStore.isTown
      ? (_page == 0
            ? TownTalkScreen(chapterId: _opening?['chapterId'] as String? ?? 'ch01', opening: _opening, onLeave: () => _go(1))
            : Theme(
                data: Town.theme(context),
                child: Builder(builder: _setup),
              ))
      : _page == 0
      ? LearnScreen(chapterId: _opening?['chapterId'] as String? ?? 'ch01', opening: _opening, onLeave: () => _go(1))
      : _setup(context);

  Widget _setup(BuildContext context) => Scaffold(
    backgroundColor: UiModeStore.isTown ? Town.cream : Palette.desk,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!UiModeStore.isTown) _Dots(page: _page - 1),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
                    child: KeyedSubtree(key: ValueKey(_page), child: _body(context)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _body(BuildContext context) => _page == 1 ? _dateStep() : _sizeStep();

  static const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];
  static const _big = TextStyle(fontSize: 32, fontWeight: FontWeight.w900, height: 1.3, color: Palette.ink);

  Widget _dateStep() {
    final d = _exam;
    final standard = d != null && Today.ymd(d) == Today.ymd(Today.nextExamDay());
    return _Step(
      title: '試験日は\nいつですか',
      button: '次へ',
      onNext: _saveDate,
      children: [
        _Choice(
          selected: d != null,
          onTap: d == null ? () => setState(() => _exam = Today.nextExamDay()) : _pickDate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d == null ? '${Today.nextExamDay().year}年${Today.nextExamDay().month}月${Today.nextExamDay().day}日' : '${d.year}年${d.month}月${d.day}日（${_weekdays[d.weekday - 1]}）',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink),
              ),
              if (standard) const Text('例年どおり10月の第3日曜', style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
            ],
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
    );
  }

  Widget _sizeStep() => _Step(
    title: '1日に\nどれくらい？',
    button: 'ホームへ',
    onNext: _chooseSize,
    children: [
      for (final (i, n) in Today.sizes.indexed) ...[
        FadeSlideIn(
          index: i,
          child: _Choice(
            selected: _size == n,
            onTap: () => setState(() => _size = n),
            child: Row(
              children: [
                Text(
                  '$n問',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink),
                ),
                const Spacer(),
                Text('約${Today.minutes(n)}分', style: const TextStyle(fontSize: 15, color: Palette.inkSoft)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
    ],
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.button, required this.onNext, required this.children});
  final String? title;
  final String? button;
  final VoidCallback onNext;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.only(top: 28, bottom: 16),
          children: [
            if (title != null) ...[Text(title!, style: UiModeStore.isTown ? Town.maru(32, height: 1.3) : _OnboardingScreenState._big), const SizedBox(height: 24)],
            ...children,
          ],
        ),
      ),
      if (button != null)
        Pressable(
          onTap: onNext,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: UiModeStore.isTown ? Town.night : Palette.primary, borderRadius: BorderRadius.circular(UiModeStore.isTown ? 18 : 14)),
            child: Text(
              button!,
              style: UiModeStore.isTown ? Town.maru(18, color: Colors.white) : const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
        ),
    ],
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Pressable(
      onTap: onTap,
      haptic: false,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: selected ? (UiModeStore.isTown ? Town.sky : Palette.primarySoft) : Palette.paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? (UiModeStore.isTown ? Town.night : Palette.primary) : Palette.line, width: selected ? 2 : 1),
        ),
        child: child,
      ),
    ),
  );
}

/// 2つの点（いまの段）
class _Dots extends StatelessWidget {
  const _Dots({required this.page});
  final int page;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < 2; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == page ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(color: i <= page ? Palette.primary : Palette.lineStrong, borderRadius: BorderRadius.circular(3)),
        ),
    ],
  );
}
