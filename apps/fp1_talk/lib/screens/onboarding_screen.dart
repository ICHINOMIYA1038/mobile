import 'dart:math' as math;

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../today.dart';
import '../widgets/choice_options.dart';
import '../widgets/exam_text.dart';
import '../widgets/hanamaru.dart';
import 'home/today_section.dart';

/// 初回の30秒（宅建アプリと同じ流れ）: 試験日 → 1日の量 → 説明なしで四答択一の1問目 → 花丸と試験までの道のり → 残りの問題へ。
/// AI の長い説明は先に読ませない（宅建で、初日に3回以上操作した人が33%で止まっていたため）。先生には解いたあとに聞ける
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  /// 初回を終えてホームへ（あとでも呼ばれる）
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _names = ['onboarding_date', 'onboarding_amount', 'onboarding_first', 'onboarding_done'];
  int _page = 0;

  /// 既定はサーバーの試験日（設定が無ければ exam.json の次の学科試験の日）
  late final DateTime? _standard = _examDefault();
  late DateTime? _exam = _standard;
  int _size = Today.defaultSize;

  /// 1日の量を選ぶ前に、多めに組んでおく（選んだら頭から切る）
  late final Future<TodaySession?> _pool;
  TodaySession? _draft;
  bool _sending = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    final userId = state.api.userId ?? '';
    _pool = Today.compose(state.api, userId: userId, day: jstDay(), size: Today.sizes.last, chapterOrder: state.chapters.map((c) => c.id).toList(), index: state.items)
        .catchError((_) => null);
    AppInsights.logScreen(_names[0]);
  }

  DateTime? _examDefault() {
    final d = DateTime.tryParse(AppScope.read(context).home?['examDate'] as String? ?? '');
    final now = DateTime.now();
    return d == null || d.isBefore(DateTime(now.year, now.month, now.day)) ? null : d;
  }

  void _go(int page) {
    setState(() => _page = page);
    AppInsights.logScreen(_names[page]);
  }

  Future<void> _saveDate() async {
    final state = AppScope.read(context);
    final d = _exam;
    _go(1);
    if (d == null) return;
    try {
      await state.api.patchSettings({'examDate': Today.ymd(d)});
      await state.refresh();
    } catch (_) {
      // 保存できなくても先へ進める（設定からあとで入れられる）
    }
  }

  Future<void> _pickDate() async {
    final now0 = DateTime.now();
    var picked = _exam ?? _standard ?? DateTime(now0.year, now0.month, now0.day).add(const Duration(days: 120));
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
    if (!mounted) return;
    _go(2);
    final pool = await _pool;
    final userId = state.api.userId;
    if (!mounted) return;
    if (pool == null || userId == null) {
      setState(() => _failed = true);
      return;
    }
    final items = pool.items.take(_size).toList();
    // 初めての人の1問目は、今日の分のうち問題文と選択肢がいちばん短い問にする（長い問だと小さい画面で選択肢が画面の外に出る）
    if (pool.review == 0 && items.length > 1) {
      int len(Map<String, dynamic> it) => '${it['stem'] ?? ''}'.length + ((it['options'] as List?) ?? const []).fold<int>(0, (a, o) => a + '$o'.length);
      var best = 0;
      for (var i = 1; i < items.length; i++) {
        if (len(items[i]) < len(items[best])) best = i;
      }
      items.insert(0, items.removeAt(best));
    }
    final d = TodaySession(userId: userId, day: pool.day, items: items, review: pool.review.clamp(0, items.length));
    await d.save();
    if (mounted) setState(() => _draft = d);
  }

  Future<void> _answer(int choice) async {
    final d = _draft;
    if (d == null || _sending) return;
    final q = d.items.first;
    setState(() => _sending = true);
    try {
      final r = await AppScope.read(context).api.itemAnswer(q['id'] as String, choice: choice);
      d.results[q['id'] as String] = {...r, 'choice': choice};
      await d.save();
      AppInsights.logEvent('onboarding_answer', parameters: {'correct': r['correct'] == true ? 1 : 0});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('答えを保存できませんでした。もう一度お試しください。')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _continue() {
    final d = _draft;
    final nav = Navigator.of(context);
    widget.onDone();
    if (d == null || d.complete) return;
    final ctx = nav.context;
    if (ctx.mounted) openToday(ctx, d);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Palette.desk,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Dots(page: _page),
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

  Widget _body(BuildContext context) => switch (_page) {
    0 => _dateStep(),
    1 => _sizeStep(),
    2 => _firstStep(),
    _ => _doneStep(),
  };

  static const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];
  static String _date(DateTime d) => '${d.year}年${d.month}月${d.day}日（${_weekdays[d.weekday - 1]}）';
  static const _big = TextStyle(fontSize: 32, fontWeight: FontWeight.w900, height: 1.3, color: Palette.ink);

  Widget _dateStep() {
    final d = _exam;
    final std = _standard;
    final standard = d != null && std != null && Today.ymd(d) == Today.ymd(std);
    return _Step(
      title: '試験日は\nいつですか',
      button: '次へ',
      onNext: _saveDate,
      children: [
        _Choice(
          selected: d != null,
          onTap: d == null ? (std == null ? _pickDate : () => setState(() => _exam = std)) : _pickDate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d != null ? _date(d) : std != null ? _date(std) : '日を選ぶ',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink),
              ),
              if (standard) const Text('次の学科試験（1月・5月・9月）', style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // 文字を大きくした小さい画面では 1 行に収まらないので、折り返して 2 段にする
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(onPressed: _pickDate, style: TextButton.styleFrom(minimumSize: const Size(44, 44)), child: const Text('ほかの日を選ぶ')),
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
    button: '次へ',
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
                Text('$n問', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink)),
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

  Widget _firstStep() {
    final d = _draft;
    if (d == null) {
      return _failed
          ? _Step(
              title: '問題を読み込めませんでした',
              button: 'ホームへ',
              onNext: widget.onDone,
              children: const [Text('通信環境を確かめて、ホームの「今日の問題」からもう一度お試しください。', style: TextStyle(fontSize: 15, height: 1.7))],
            )
          : const Center(child: CircularProgressIndicator());
    }
    final q = d.items.first;
    final r = d.results[q['id']];
    return _Step(
      title: 'まずは1問。',
      button: r == null ? null : '次へ',
      onNext: () => _go(3),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          decoration: BoxDecoration(color: Palette.paper, borderRadius: BorderRadius.circular(14), border: Border.all(color: Palette.line)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExamText(q['stem'] as String? ?? ''),
              ChoiceOptions(
                key: ValueKey('first_${q['id']}'),
                options: ((q['options'] as List?) ?? const []).cast<String>(),
                answer: (r?['answer'] as num?)?.toInt(),
                chose: (r?['choice'] as num?)?.toInt(),
                onPick: _sending ? null : _answer,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _doneStep() {
    final state = AppScope.of(context);
    final d = _draft;
    final first = d == null ? null : d.results[d.items.first['id']];
    final correct = first?['correct'] == true;
    final home = state.home ?? const {};
    final days = (home['daysToExam'] as num?)?.toInt();
    final (seen, total) = Today.kisoProgress(state.items);
    final n = d?.items.length ?? _size;
    final finish = Today.finishDay(jstDay(), total: total, seen: seen, perDay: n);
    final point = _firstSentence(first?['explanation'] as String? ?? '');
    final rest = d == null ? 0 : d.items.length - d.answered;
    return _Step(
      title: null,
      button: rest > 0 ? '残りの$rest問を解く' : 'ホームへ',
      onNext: _continue,
      footer: rest > 0 ? TextButton(onPressed: widget.onDone, style: TextButton.styleFrom(minimumSize: const Size(44, 44)), child: const Text('あとで')) : null,
      children: [
        Row(
          children: [
            PopIn(child: correct ? const Hanamaru(size: 64) : const Icon(Icons.edit_note, size: 56, color: Palette.primary)),
            const SizedBox(width: 12),
            Expanded(child: Text(correct ? '正解です' : '次はとれます', style: _big)),
          ],
        ),
        if (point.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(point, style: const TextStyle(fontSize: 15, height: 1.7, color: Palette.ink)),
        ],
        const SizedBox(height: 28),
        if (days != null && days >= 0)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('試験まで', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink)),
              const Spacer(),
              CountUp(value: days, duration: const Duration(milliseconds: 900), style: const TextStyle(fontSize: 64, height: 1, fontWeight: FontWeight.w900, color: Palette.primary)),
              const Padding(padding: EdgeInsets.only(left: 4, bottom: 6), child: Text('日', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Palette.primary))),
            ],
          ),
        if (finish != null) ...[
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '毎日$n問で、基礎編の過去問を\n'),
                TextSpan(text: '${finish.month}月', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Palette.hanamaru)),
                const TextSpan(text: ' までに1周します'),
              ],
            ),
            style: const TextStyle(fontSize: 15, height: 1.6, color: Palette.ink),
          ),
        ],
      ],
    );
  }

  /// 解説の最初の1文（記号を外し、長ければ切る）
  static String _firstSentence(String text) {
    final plain = text.replaceAll(RegExp(r'[*#>`_\[\]]'), '').trim();
    if (plain.isEmpty) return '';
    final end = plain.indexOf('。');
    final s = end < 0 ? plain : plain.substring(0, end + 1);
    return s.length > 70 ? '${s.substring(0, 69)}…' : s;
  }
}

class _Step extends StatefulWidget {
  const _Step({required this.title, required this.button, required this.onNext, required this.children, this.footer});
  final String? title;
  final String? button;
  final VoidCallback onNext;
  final List<Widget> children;
  final Widget? footer;

  @override
  State<_Step> createState() => _StepState();
}

class _StepState extends State<_Step> {
  final _scroll = ScrollController();

  /// 下に続きがあって、まだ送っていない（小さい画面・大きな文字で、選択肢が画面の外にあるとき）
  bool _more = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(_Step old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final more = p.maxScrollExtent > 24 && p.pixels < 8;
    if (more != _more) setState(() => _more = more);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: Stack(
          children: [
            ListView(
              controller: _scroll,
              padding: const EdgeInsets.only(top: 28, bottom: 16),
              children: [
                if (widget.title != null) ...[Text(widget.title!, style: _OnboardingScreenState._big), const SizedBox(height: 24)],
                ...widget.children,
              ],
            ),
            // 下に続きがあることを、矢印の動きで知らせる（押すと送る）。下のボタンが無い画面（答える前の1問目）だけ。
            // 答えたあとは「次へ」で進めるので出さない（選択肢に重なるため）
            if (_more && widget.button == null)
              Positioned(
                right: 0,
                bottom: 8,
                child: _MoreHint(onTap: () => _scroll.animateTo(math.min(_scroll.position.maxScrollExtent, _scroll.position.viewportDimension * 0.7), duration: const Duration(milliseconds: 350), curve: Curves.easeOut)),
              ),
          ],
        ),
      ),
      if (widget.button != null)
        Pressable(
          onTap: widget.onNext,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Palette.primary, borderRadius: BorderRadius.circular(14)),
            child: Text(widget.button!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
        ),
      ?widget.footer,
    ],
  );
}

/// 「下に続きがあります」の丸い矢印。上下にゆっくり揺れる（動きを減らす設定では止める）
class _MoreHint extends StatefulWidget {
  const _MoreHint({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_MoreHint> createState() => _MoreHintState();
}

class _MoreHintState extends State<_MoreHint> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '下へ送る',
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(offset: Offset(0, 4 * Curves.easeInOut.transform(_c.value)), child: child),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Palette.primary,
            shape: BoxShape.circle,
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 28),
        ),
      ),
    ),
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
          color: selected ? Palette.primarySoft : Palette.paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? Palette.primary : Palette.line, width: selected ? 2 : 1),
        ),
        child: child,
      ),
    ),
  );
}

/// 4つの点（いまの段）
class _Dots extends StatelessWidget {
  const _Dots({required this.page});
  final int page;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < 4; i++)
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
