import 'dart:math' as math;

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../main.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../today.dart';
import '../../widgets/hanamaru.dart';
import '../common/parts.dart';
import '../items/item_set_screen.dart';

/// 上に重ねた画面（解く画面）が閉じてホームに戻ったことを知るため。main.dart の MaterialApp に渡す
final todayRouteObserver = RouteObserver<ModalRoute<void>>();

/// 今日の分を解く画面を開く。初回の画面・通知からも使う
Future<void> openToday(BuildContext context, TodaySession session) async {
  AppInsights.logEvent('today_open', parameters: {'answered': session.answered, 'total': session.items.length});
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'study_today'),
      builder: (_) => ItemSetScreen.today(today: session),
    ),
  );
}

/// 今日の分を読む（端末に残っていればそれ、無ければ組む）
Future<TodaySession?> loadToday(AppState state) => Today.load(state.api, chapterOrder: state.chapters.map((c) => c.id).toList(), index: state.items);

/// ホームの上半分（宅建アプリの案 A と同じ）: 試験までの日数を大きく → 今週の花丸 → 今日の10問 → 1周目の進み具合。
/// 数字は1つ、ボタンは1つ。「今日の予定」（7日の一覧）は詰まるので置かない（苦手分析の画面の中だけ）
class TodaySection extends StatefulWidget {
  const TodaySection({super.key});

  @override
  State<TodaySection> createState() => _TodaySectionState();
}

class _TodaySectionState extends State<TodaySection> with RouteAware {
  TodaySession? _session;
  List<String> _done = const [];
  int _size = Today.defaultSize;
  bool _failed = false;
  bool _opening = false;
  String? _loadedFor;

  /// 今日の分を終えた。ホームが見えたら花丸と紙吹雪・レビュー依頼を出す
  bool _pendingWin = false;

  /// 今日の花丸を弾ませて出す（終えた直後だけ）
  bool _justDone = false;
  ModalRoute<void>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      if (_route != null) todayRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) todayRouteObserver.subscribe(this, route);
    }
    final state = AppScope.of(context);
    // 章の一覧が来てから組む（組む順に使う）
    final key = '${state.api.userId}/${jstDay()}/${state.chapters.isNotEmpty}';
    if (key != _loadedFor) {
      _loadedFor = key;
      _load();
    }
  }

  @override
  void dispose() {
    todayRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// 解く画面から戻った（ほかの画面を経て戻った場合も）
  @override
  void didPopNext() => _reloadAndCheck();

  Future<void> _load() async {
    final state = AppScope.read(context);
    if (state.chapters.isEmpty) return;
    final userId = state.api.userId;
    final size = await Today.size();
    final done = userId == null ? const <String>[] : await Today.doneDays(userId);
    TodaySession? d;
    var failed = false;
    try {
      d = await loadToday(state);
      failed = d == null;
    } catch (_) {
      failed = true;
    }
    if (!mounted || state.api.userId != userId) return;
    setState(() {
      _size = size;
      _done = done;
      _session = d ?? _session;
      _failed = failed && _session == null;
    });
  }

  /// 端末に残した今日の分を読み直し、終えていれば花丸の日に足す
  Future<void> _reloadAndCheck() async {
    await _load();
    final d = _session;
    if (!mounted || d == null || !d.complete) return;
    final first = await Today.markDone(d.userId, d.day);
    // きょうのクイズを先に終えた日は花丸がもう付いている。その日でも、今日の N 問を終えた最初の1回は祝う
    if (await Today.markCheered(d.userId, d.day) || first) {
      _pendingWin = true;
      final done = await Today.doneDays(d.userId);
      if (mounted) setState(() => _done = done);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
  }

  void _celebrate() {
    final d = _session;
    if (!_pendingWin || !mounted || d == null || ModalRoute.of(context)?.isCurrent != true) return;
    _pendingWin = false;
    setState(() => _justDone = true);
    final good = d.correct >= (d.items.length * 0.8).ceil();
    AppInsights.logEvent('today_done', parameters: {'correct': d.correct, 'total': d.items.length});
    // 8割以上の日だけ紙吹雪とレビュー依頼（うまくいった直後。まちがいが多い日には頼まない）
    if (good) {
      Celebration.burst(context, colors: const [Palette.hanamaru, Palette.highlight, Palette.primary]);
      ReviewPrompter.instance.recordWin();
    }
  }

  Future<void> _start() async {
    final d = _session;
    if (d == null || _opening) return;
    setState(() => _opening = true);
    try {
      await openToday(context, d);
      if (mounted) {
        await AppScope.read(context).refresh();
        await _reloadAndCheck();
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// 今日の分のあと。最後に解いた章の本試験形式の問題を続ける
  Future<void> _more() async {
    final state = AppScope.read(context);
    final ch = _session?.items.last['chapterId'] as String?;
    final c = ch == null ? null : state.chapter(ch);
    AppInsights.logEvent('today_more');
    if (ch == null) {
      Shell.select(context, 1);
      return;
    }
    await openItems(context, set: ch, label: c == null ? '続きの問題' : '第${c.order}章 ${c.short.isNotEmpty ? c.short : c.title}');
    if (mounted) await state.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final home = state.home ?? const {};
    final (seen, total) = Today.kisoProgress(state.items);
    final today = jstDay();
    // 背の低い画面（SE など）は間を詰め、今日の N 問のボタンが下の広告とタブに隠れないようにする
    final short = MediaQuery.sizeOf(context).height < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(index: 0, child: ExamDays(days: (home['daysToExam'] as num?)?.toInt(), date: home['examDate'] as String?)),
        SizedBox(height: short ? 6 : 12),
        FadeSlideIn(index: 1, child: WeekRow(today: today, done: _done, popToday: _justDone)),
        SizedBox(height: short ? 8 : 16),
        FadeSlideIn(index: 2, child: _todayCard(context, state)),
        const SizedBox(height: 16),
        FadeSlideIn(
          index: 3,
          child: _Round(seen: seen, total: total, perDay: _session?.items.length ?? _size, today: today, examDate: home['examDate'] as String?),
        ),
      ],
    );
  }

  Widget _todayCard(BuildContext context, AppState state) {
    final d = _session;
    if (d == null) {
      return HomeCard(
        child: _failed
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('今日の問題を読み込めませんでした', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      setState(() => _failed = false);
                      _load();
                    },
                    child: const Text('もう一度読み込む'),
                  ),
                ],
              )
            : const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
      );
    }
    final n = d.items.length;
    final answered = d.answered;
    final first = d.items.firstWhere((q) => !d.results.containsKey(q['id']), orElse: () => d.items.first);
    final chapter = state.chapter(first['chapterId'] as String? ?? '');
    final where = chapter == null ? '' : '第${chapter.order}章 ${chapter.short.isNotEmpty ? chapter.short : chapter.title}';
    const title = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink, height: 1.3);
    if (d.complete) {
      return HomeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _justDone ? const PopIn(child: Hanamaru(size: 44)) : const Hanamaru(size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('今日の$n問 おわり', style: title),
                      Text('正解 ${d.correct} / $n問', style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            StartButton(label: 'もう少し解く', onTap: _more, filled: false),
          ],
        ),
      );
    }
    return HomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 大きな文字では、右の「四答択一・約15分」を次の行に回す（小さい iPhone で右にはみ出すため）
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 2,
            children: [
              // 見出しは 1 行に（「今日の10 / 問」と折れないように）
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('今日の$n問', style: title, maxLines: 1)),
              if (answered > 0)
                Text('$answered / $n', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.primary))
              else
                Text('四答択一・約${Today.minutes(n)}分', style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
            ],
          ),
          if (where.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(where, style: const TextStyle(fontSize: 14, color: Palette.inkSoft), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
          if (answered > 0) ...[const SizedBox(height: 10), ProgressBar(value: answered / n)],
          if (d.review > 0 && answered == 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.replay, size: 16, color: Palette.warning),
                const SizedBox(width: 4),
                Text('まちがえた${d.review}問を含みます', style: const TextStyle(fontSize: 13, color: Palette.warning, fontWeight: FontWeight.w600)),
              ],
            ),
          ],
          SizedBox(height: MediaQuery.sizeOf(context).height < 700 ? 10 : 14),
          StartButton(key: const Key('today-start'), label: answered > 0 ? '続きを解く' : '解き始める', onTap: _opening ? null : _start),
        ],
      ),
    );
  }
}

class HomeCard extends StatelessWidget {
  const HomeCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).height < 700 ? 14 : 18),
        decoration: BoxDecoration(
          color: Palette.paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Palette.line),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: child,
      );
}

/// 強いボタン（押すと縮む）。ホームのボタンはこれ1つ
class StartButton extends StatelessWidget {
  const StartButton({super.key, required this.label, required this.onTap, this.filled = true});
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? (onTap == null ? Palette.inkFaint : Palette.primary) : Palette.paper,
              borderRadius: BorderRadius.circular(14),
              border: filled ? null : Border.all(color: Palette.primary, width: 1.5),
            ),
            child: Text(label, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: filled ? Colors.white : Palette.primary)),
          ),
        ),
      );
}

/// 試験まで あと N 日（大きく）。試験日が無ければ決める入口
class ExamDays extends StatelessWidget {
  const ExamDays({super.key, required this.days, required this.date});
  final int? days;
  final String? date;

  static const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  Widget build(BuildContext context) {
    final d = days;
    final parsed = DateTime.tryParse(date ?? '');
    if (d == null || d < 0 || parsed == null) {
      return Row(
        children: [
          const Expanded(child: Text('試験日を決めると、残りの日数が出ます', style: TextStyle(fontSize: 15, color: Palette.inkSoft))),
          TextButton(
            onPressed: () => Shell.select(context, 4),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('試験日を決める'),
          ),
        ],
      );
    }
    return Semantics(
      label: '試験まであと$d日。${parsed.year}年${parsed.month}月${parsed.day}日',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('試験まで', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink)),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: () => Shell.select(context, 4),
                  // 大きな文字でも 1 行に（2 行に折れると、下の「解き始める」を押し下げる）
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${parsed.year}年${parsed.month}月${parsed.day}日（${_weekdays[parsed.weekday - 1]}）',
                      style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // もともと大きな数字なので文字の拡大は効かせない。背の低い画面（SE など）では小さくし、
          // 下の「解き始める」が広告と下のタブに隠れないようにする
          MediaQuery.withNoTextScaling(
            child: CountUp(
              value: d,
              duration: const Duration(milliseconds: 900),
              style: TextStyle(fontSize: MediaQuery.sizeOf(context).height < 700 ? 56 : 72, height: 1, fontWeight: FontWeight.w900, color: Palette.primary, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('日', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.primary)),
          ),
        ],
      ),
    );
  }
}

/// 今週の月〜日。今日の分を終えた日に赤ペンの花丸。休んだ日を責める印は付けない
class WeekRow extends StatelessWidget {
  const WeekRow({super.key, required this.today, required this.done, this.popToday = false});
  final String today;
  final List<String> done;
  final bool popToday;

  static const _labels = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  Widget build(BuildContext context) {
    final t = DateTime.parse(today);
    final monday = t.subtract(Duration(days: t.weekday - 1));
    final set = done.toSet();
    final streak = Today.streak(done, today);
    return Semantics(
      label: streak >= 2 ? '$streak日つづいています' : '今週の記録',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [for (var i = 0; i < 7; i++) Expanded(child: _day(monday.add(Duration(days: i)), _labels[i], t, set))]),
          if (streak >= 2) ...[
            const SizedBox(height: 6),
            Text('$streak日つづいています', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.hanamaru)),
          ],
        ],
      ),
    );
  }

  Widget _day(DateTime d, String label, DateTime t, Set<String> set) {
    final key = Today.ymd(d);
    final isToday = key == today;
    final future = d.isAfter(t);
    final mark = set.contains(key);
    Widget circle = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isToday ? Palette.highlightSoft : Colors.transparent,
        border: isToday ? Border.all(color: Palette.highlight, width: 1.5) : null,
      ),
      child: mark ? const Hanamaru(size: 28) : Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: future ? Palette.line : Palette.lineStrong)),
    );
    if (mark && isToday && popToday) circle = PopIn(child: circle);
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: isToday ? FontWeight.w800 : FontWeight.w500, color: isToday ? Palette.ink : Palette.inkSoft)),
        const SizedBox(height: 4),
        circle,
      ],
    );
  }
}

/// 基礎編の1周目の進み具合と、このペースで1周し終わる月
class _Round extends StatelessWidget {
  const _Round({required this.seen, required this.total, required this.perDay, required this.today, required this.examDate});
  final int seen;
  final int total;
  final int perDay;
  final String today;
  final String? examDate;

  static String _n(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  @override
  Widget build(BuildContext context) {
    if (total <= 0) return const SizedBox.shrink();
    final finish = Today.finishDay(today, total: total, seen: seen, perDay: perDay);
    final exam = DateTime.tryParse(examDate ?? '');
    final daysLeft = exam?.difference(DateTime.parse(today)).inDays;
    String? pace;
    if (finish != null && seen < total) {
      if (exam != null && daysLeft != null && daysLeft > 0 && finish.isAfter(exam)) {
        pace = '試験までに1周するなら1日${((total - seen) / daysLeft).ceil()}問';
      } else {
        pace = '毎日$perDay問で${finish.year == DateTime.parse(today).year ? '' : '${finish.year}年'}${finish.month}月に1周';
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            const Text('基礎編 1周目', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.ink)),
            Text('${_n(math.min(seen, total))} / ${_n(total)}問', style: const TextStyle(fontSize: 13, color: Palette.inkSoft, fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 6),
        ProgressBar(value: seen / total),
        if (pace != null) ...[
          const SizedBox(height: 4),
          Text(pace, style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
        ],
      ],
    );
  }
}
