import 'dart:math' as math;

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../funnel.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../../study_draft.dart';
import '../../theme.dart';
import '../../today.dart';
import '../../widgets/teacher.dart';
import '../common/parts.dart';
import '../study_screen.dart';

/// 上に重ねた画面（解く画面・続きの3問）が閉じてホームに戻ったことを知るため。main.dart の MaterialApp に渡す
final todayRouteObserver = RouteObserver<ModalRoute<void>>();

/// 今日の分を解く画面を開く。初回の画面からも使う
Future<void> openToday(BuildContext context, StudyDraft draft, {bool logStart = true}) async {
  final from = draft.session['from'] as String? ?? 'daily';
  AppInsights.logEvent('today_open', parameters: {'answered': draft.answers.length, 'total': draft.questions.length});
  if (logStart) await Funnel.studyStarted(draft.userId, from, draft.day);
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'study_today'),
      builder: (_) => StudyScreen(draft: draft),
    ),
  );
}

/// ホームの上半分（案 A）: 試験までの日数を大きく → 今週の花丸 → 今日の10問 → 1周目の進み具合。
/// 数字は1つ、ボタンは1つ。「今日の予定」（7日の一覧）は詰まるので置かない（苦手分析の画面の中だけ）
class TodaySection extends StatefulWidget {
  const TodaySection({super.key});

  @override
  State<TodaySection> createState() => _TodaySectionState();
}

class _TodaySectionState extends State<TodaySection> with RouteAware {
  StudyDraft? _draft;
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

  String get _day => ((AppScope.read(context).home?['study'] as Map?)?['day'] as String?) ?? jstDay();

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
    final key = '${state.api.userId}/$_day';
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

  /// 解く画面から戻った（続きの3問を経て戻った場合も）
  @override
  void didPopNext() => _reloadAndCheck();

  Future<void> _load() async {
    final state = AppScope.read(context);
    final userId = state.api.userId;
    final size = await Today.size();
    final done = userId == null ? const <String>[] : await Today.doneDays(userId);
    StudyDraft? d;
    var failed = false;
    try {
      d = await Today.load(state.api, state.home);
      failed = d == null;
    } catch (_) {
      failed = true;
    }
    if (!mounted || state.api.userId != userId) return;
    setState(() {
      _size = size;
      _done = done;
      _draft = d ?? _draft;
      _failed = failed && _draft == null;
    });
  }

  /// 端末に残した今日の分を読み直し、終えていれば花丸の日に足す
  Future<void> _reloadAndCheck() async {
    await _load();
    final d = _draft;
    if (!mounted || d == null || !d.complete) return;
    if (await Today.markDone(d.userId, d.day)) {
      _pendingWin = true;
      final done = await Today.doneDays(d.userId);
      if (mounted) setState(() => _done = done);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
  }

  void _celebrate() {
    final d = _draft;
    if (!_pendingWin || !mounted || d == null || ModalRoute.of(context)?.isCurrent != true) return;
    _pendingWin = false;
    setState(() => _justDone = true);
    final good = d.correct >= (d.questions.length * 0.8).ceil();
    AppInsights.logEvent('today_done', parameters: {'correct': d.correct, 'total': d.questions.length});
    // 8割以上の日だけ紙吹雪とレビュー依頼（うまくいった直後。まちがいが多い日には頼まない）
    if (good) {
      Celebration.burst(context, colors: const [Palette.hanamaru, Palette.highlight, Palette.primary]);
      ReviewPrompter.instance.recordWin();
    }
  }

  Future<void> _start() async {
    final d = _draft;
    if (d == null || _opening) return;
    setState(() => _opening = true);
    try {
      await openToday(context, d);
      if (mounted) {
        await AppScope.read(context).refreshQuietly();
        await _reloadAndCheck();
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// 今日の分のあと。まだ解いていない問題を続ける
  Future<void> _more() async {
    final state = AppScope.read(context);
    AppInsights.logEvent('today_more');
    await openKakomon(context, set: 'all', label: '続きの問題', mode: 'new');
    if (mounted) await state.refreshQuietly();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final home = state.home ?? const {};
    final progress = (home['progress'] as Map?)?.cast<String, dynamic>() ?? const {};
    final today = _day;
    // 背の低い画面（SE など）は間を詰め、今日の N 問のボタンが下の広告とタブに隠れないようにする
    final short = MediaQuery.sizeOf(context).height < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          index: 0,
          child: ExamDays(days: (home['daysToExam'] as num?)?.toInt(), date: home['examDate'] as String?),
        ),
        SizedBox(height: short ? 6 : 12),
        FadeSlideIn(
          index: 1,
          child: WeekRow(today: today, done: _done, popToday: _justDone),
        ),
        SizedBox(height: short ? 8 : 16),
        FadeSlideIn(index: 2, child: _todayCard(context, state)),
        const SizedBox(height: 16),
        FadeSlideIn(
          index: 3,
          child: _Round(seen: (progress['seen'] as num?)?.toInt() ?? 0, total: (progress['totalQuestions'] as num?)?.toInt() ?? 0, perDay: _draft?.questions.length ?? _size, today: today, examDate: home['examDate'] as String?),
        ),
      ],
    );
  }

  Widget _todayCard(BuildContext context, AppState state) {
    final d = _draft;
    if (d == null) {
      return HomeCard(
        child: _failed
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '今日の問題を読み込めませんでした',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink),
                  ),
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
    final n = d.questions.length;
    final answered = d.answers.length;
    final first = d.questions.firstWhere((q) => !d.answers.containsKey(q['id']), orElse: () => d.questions.first);
    final chapter = state.chapter(first['chapterId'] as String? ?? '');
    final where = [if (chapter != null) chapter.short.isNotEmpty ? chapter.short : chapter.title, if ((first['topic'] as String? ?? '').isNotEmpty) first['topic'] as String].join('・');
    final review = (d.session['review'] as num?)?.toInt() ?? 0;
    final title = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink, height: 1.3);
    if (d.complete) {
      return HomeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const TeacherAvatar(mood: TeacherMood.joy, size: 52),
                const SizedBox(width: 8),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text('今日の$n問', style: title)),
              if (answered > 0)
                Text(
                  '$answered / $n',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.primary),
                )
              else
                Text('約${Today.minutes(n)}分', style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
            ],
          ),
          if (where.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              where,
              style: const TextStyle(fontSize: 14, color: Palette.inkSoft),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (answered > 0) ...[const SizedBox(height: 10), ProgressBar(value: answered / n)],
          if (review > 0 && answered == 0) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.replay, size: 16, color: Palette.warning),
                const SizedBox(width: 4),
                // 文字を大きくしていると 1 行に入らないので、折り返す
                Expanded(
                  child: Text(
                    '復習の$review問を含みます',
                    style: const TextStyle(fontSize: 13, color: Palette.warning, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          StartButton(label: answered > 0 ? '続きを解く' : '解き始める', onTap: _opening ? null : _start, filled: false),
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

/// 押すと縮むボタン。ホームの強いボタンは「先生と話す」なので、今日の問題は枠だけにする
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
        child: Text(
          label,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: filled ? Colors.white : Palette.primary),
        ),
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
          const Expanded(
            child: Text('試験日を決めると、残りの日数が出ます', style: TextStyle(fontSize: 15, color: Palette.inkSoft)),
          ),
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
                const Text(
                  '試験まで',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink),
                ),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: () => Shell.select(context, 4),
                  // 大きな文字でも 1 行に（2 行に折れると、下の「解き始める」を押し下げる）
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${parsed.year}年${parsed.month}月${parsed.day}日（${_weekdays[parsed.weekday - 1]}）', style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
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
            child: Text(
              '日',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.primary),
            ),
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
          Row(
            children: [for (var i = 0; i < 7; i++) Expanded(child: _day(monday.add(Duration(days: i)), _labels[i], t, set))],
          ),
          if (streak >= 2) ...[
            const SizedBox(height: 6),
            Text(
              '$streak日つづいています',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.hanamaru),
            ),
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
      child: mark
          ? const Hanamaru(size: 28)
          : Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(shape: BoxShape.circle, color: future ? Palette.line : Palette.lineStrong),
            ),
    );
    if (mark && isToday && popToday) circle = PopIn(child: circle);
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: isToday ? FontWeight.w800 : FontWeight.w500, color: isToday ? Palette.ink : Palette.inkSoft),
        ),
        const SizedBox(height: 4),
        circle,
      ],
    );
  }
}

/// 1周目の進み具合と、このペースで1周し終わる月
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
        Row(
          children: [
            const Text(
              '1周目',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.ink),
            ),
            const Spacer(),
            Text(
              '${_n(math.min(seen, total))} / ${_n(total)}問',
              style: const TextStyle(fontSize: 13, color: Palette.inkSoft, fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ProgressBar(value: seen / total),
        if (pace != null) ...[const SizedBox(height: 4), Text(pace, style: const TextStyle(fontSize: 12, color: Palette.inkSoft))],
      ],
    );
  }
}

/// 赤ペンの花丸（丸を3重に、少しずつずらして描く）
class Hanamaru extends StatelessWidget {
  const Hanamaru({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _HanamaruPainter()),
  );
}

class _HanamaruPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()
      ..color = Palette.hanamaru
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.6, r * 0.13);
    final path = Path();
    // 外から内へ巻く渦。最後に少しはね上げる
    const turns = 2.6;
    const steps = 80;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final a = -math.pi / 2 + t * turns * 2 * math.pi;
      final rr = r * (0.92 - 0.5 * t);
      final p = c + Offset(math.cos(a) * rr * 1.05, math.sin(a) * rr * 0.92);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
