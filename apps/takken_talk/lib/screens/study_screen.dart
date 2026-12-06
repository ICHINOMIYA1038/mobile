import 'dart:async';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../funnel.dart';
import '../models/core.dart';
import '../state/app_state.dart';
import '../study_draft.dart';
import '../today.dart';
import '../theme.dart';
import '../widgets/question_card.dart';
import '../widgets/readable.dart';
import '../widgets/rich_text.dart';
import 'common/parts.dart';
import 'common/reminder_sheet.dart';
import 'home/today_section.dart' show Hanamaru;
import 'kakomon/explain_sheet.dart';
import 'pro/analysis_screen.dart';
import 'study_next_step.dart';

class StudyEntryCard extends StatefulWidget {
  const StudyEntryCard({super.key, required this.session});
  final Map<String, dynamic> session;

  @override
  State<StudyEntryCard> createState() => _StudyEntryCardState();
}

class _StudyEntryCardState extends State<StudyEntryCard> {
  StudyDraft? _draft;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StudyEntryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) _load();
  }

  Future<void> _load() async {
    final id = AppScope.read(context).api.userId;
    if (id == null) return;
    final d = await StudyDraft.load(id, widget.session);
    if (mounted && AppScope.read(context).api.userId == id) {
      setState(() => _draft = d);
    }
  }

  Future<void> _open() async {
    final d = _draft;
    if (d == null || _opening) return;
    setState(() => _opening = true);
    try {
      await d.save();
      await Funnel.studyStarted(d.userId, d.kind, d.day);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: 'study_session'),
          builder: (_) => StudyScreen(draft: d),
        ),
      );
      if (mounted) {
        await AppScope.read(context).refreshQuietly();
        await _load();
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _draft;
    final starter = (d?.kind ?? widget.session['kind']) == 'starter';
    return Card(
      color: Palette.primarySoft,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              d?.complete == true
                  ? '今日の3問を終えました'
                  : starter
                  ? 'まずは説明を読んで3問'
                  : '今日の復習3問',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              starter
                  ? '短い説明のあと、○×で確かめます。わからないところは AI に聞けます。'
                  : 'まちがえた問題や、復習の時期が来た問題から確かめましょう。',
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: d == null || _opening ? null : _open,
              child: Text(
                d?.complete == true
                    ? '今日の結果を見る'
                    : (d?.answers.isNotEmpty ?? false)
                    ? '残りの問題を解く'
                    : starter
                    ? 'まず3問やってみる'
                    : '今日の3問を始める',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, required this.draft});
  final StudyDraft draft;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  late int _index = _initialIndex();
  int _nextStepRevision = 0;
  bool _sending = false;
  bool _openingNext = false;
  final _scroll = ScrollController();
  StudyDraft get _draft => widget.draft;
  List<Map<String, dynamic>> get _questions => _draft.questions;

  int _initialIndex() {
    if (_draft.complete) return _questions.length;
    return _questions.indexWhere((q) => !_draft.answers.containsKey(q['id']));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _answer(bool answer) async {
    final q = _questions[_index];
    if (_sending || _draft.answers.containsKey(q['id'])) return;
    setState(() => _sending = true);
    try {
      final result = await AppScope.read(context).api.answer(
        q['id'] as String,
        answer,
        via: _draft.kind == 'daily' ? 'review' : 'kakomon',
      );
      _draft.answers[q['id'] as String] = {...result, 'answer': answer};
      await _draft.save();
      Funnel.event(
        'study_question_answered',
        parameters: {
          'kind': _draft.kind,
          'correct': result['correct'] == true ? 1 : 0,
          'version': 1,
        },
      );
      if (_draft.complete) {
        await Funnel.studyCompleted(
          _draft.userId,
          _draft.kind,
          _draft.day,
          _draft.correct,
          _questions.length,
        );
        // 今日の分を終えた日は、その日の通知を鳴らさない
        if (_draft.kind == 'today' && mounted) unawaited(syncReminder(AppScope.read(context)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('答えを保存できませんでした。もう一度お試しください。')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _next() {
    setState(() => _index++);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_index < _questions.length) return;
    if (_draft.kind == 'today') {
      // レビュー依頼はホームに戻って花丸がついたとき（today_section.dart）。ここでは毎日の通知を1回だけ聞く
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) offerReminderOnce(context);
      });
    } else if (_draft.correct == _questions.length) {
      // 全問正解で結果を開いた直後。依頼を出すかどうかは ReviewPrompter が決める
      unawaited(ReviewPrompter.instance.recordWin());
    }
  }

  /// 解き終えたその場で、次の論点の説明と3問へ進む。初日に3回以上答えた人ほど後日戻るため（pairof-shikaku の docs/takken-retention.md）
  Future<void> _openNextThree() async {
    if (_openingNext) return;
    setState(() => _openingNext = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final session = await AppScope.read(
        context,
      ).api.nextStudy(_questions.last['pointId'] as String?);
      if (!mounted) return;
      if (session == null ||
          (session['questions'] as List?)?.isEmpty != false) {
        messenger.showSnackBar(
          const SnackBar(content: Text('まだ解いていない問題はもうありません。')),
        );
        return;
      }
      final next = StudyDraft(
        userId: _draft.userId,
        session: session,
        persist: false,
      );
      Funnel.event(
        'study_next_three_open',
        parameters: {'from': _draft.kind, 'version': 1},
      );
      await Funnel.studyStarted(next.userId, next.kind, next.day);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: 'study_session'),
          builder: (_) => StudyScreen(draft: next),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _openingNext = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(switch (_draft.kind) {
        'starter' => 'はじめの3問',
        'next' => '続きの3問',
        'today' => '今日の${_questions.length}問',
        _ => '今日の復習',
      }),
    ),
    body: Readable(
      child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        children: _index >= _questions.length
            ? (_draft.kind == 'today' ? _todaySummary(context) : _summary(context))
            : _question(context),
      ),
    ),
  );

  List<Widget> _question(BuildContext context) {
    final raw = _questions[_index];
    final q = PublicQuestion.fromJson(raw);
    final result = _draft.answers[q.id];
    final graded = result == null ? null : Graded.fromJson(result);
    final lesson = raw['lesson'] as Map?;
    final repeatedLesson =
        _index > 0 &&
        (_questions[_index - 1]['lesson'] as Map?)?['title'] ==
            lesson?['title'];
    return [
      Text(
        '${_index + 1} / ${_questions.length}問',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      ProgressBar(value: _index / _questions.length),
      if (lesson != null && repeatedLesson)
        ExpansionTile(
          key: ValueKey(q.id),
          title: const Text('説明を読み返す'),
          children: [RichBody(lesson['text'] as String)],
        )
      else if (lesson != null) ...[
        const SizedBox(height: 20),
        Text(
          lesson['title'] as String,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        RichBody(lesson['text'] as String),
      ],
      const SizedBox(height: 20),
      QuestionCard(
        question: q,
        graded: graded,
        disabled: _sending,
        onAnswer: _answer,
        shownOn: 'study',
        onAskWhy: () => showExplainSheet(
          context,
          questionId: q.id,
          statement: q.statement,
          where: q.topic,
          graded: graded,
          askNow: true,
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _sending
            ? null
            : () => showExplainSheet(
                context,
                questionId: q.id,
                statement: q.statement,
                where: q.topic,
                graded: graded,
              ),
        icon: const Icon(Icons.forum_outlined),
        label: const Text('わからないところを AI に聞く'),
      ),
      if (graded != null) ...[
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _sending ? null : _next,
          child: Text(_index + 1 == _questions.length ? '今回の結果を見る' : '次の問題'),
        ),
      ],
    ];
  }

  /// 今日の N 問の結果: 花丸・正解数の数え上げ・続けた日数。次の行動はホームに戻るか、もう少し解くか
  List<Widget> _todaySummary(BuildContext context) {
    final n = _questions.length;
    final missed = n - _draft.correct;
    return [
      const SizedBox(height: 8),
      const Center(child: PopIn(child: Hanamaru(size: 72))),
      const SizedBox(height: 12),
      Text('今日の$n問 おわり', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink)),
      const SizedBox(height: 4),
      TodayScore(correct: _draft.correct, total: n),
      const SizedBox(height: 12),
      TodayStreak(userId: _draft.userId, day: _draft.day),
      if (missed > 0) ...[
        const SizedBox(height: 8),
        const Text('明日は、まちがえた問題から始まります', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
      ],
      const SizedBox(height: 20),
      FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('ホームに戻る')),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => openKakomon(context, set: 'all', label: '続きの問題', mode: 'new'),
        child: const Text('もう少し解く'),
      ),
      const SizedBox(height: 20),
      if (AppScope.of(context).me?['pro'] != true && AppScope.of(context).home?['study'] is Map) ...[
        StudyNextStepCard(key: ValueKey(_nextStepRevision), userId: _draft.userId, chapterId: _questions.first['chapterId'] as String?),
        const SizedBox(height: 20),
      ],
      const Text('解いた問題', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      for (final q in _questions)
        ExpansionTile(
          leading: Icon(
            _draft.answers[q['id']]?['correct'] == true ? Icons.check_circle_outline : Icons.replay,
            color: _draft.answers[q['id']]?['correct'] == true ? Palette.primary : Palette.hanamaru,
          ),
          title: Text(q['statement'] as String),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: RichBody(_draft.answers[q['id']]?['explanation'] as String? ?? ''),
            ),
          ],
        ),
      const SizedBox(height: 24),
    ];
  }

  List<Widget> _summary(BuildContext context) => [
    const Icon(Icons.check_circle_outline, size: 48, color: Palette.success),
    const SizedBox(height: 12),
    Text(
      '${_questions.length}問、おつかれさまでした',
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 8),
    Text('今回の正解は ${_draft.correct} / ${_questions.length}問です。'),
    const SizedBox(height: 16),
    FilledButton.icon(
      onPressed: _openingNext ? null : _openNextThree,
      icon: const Icon(Icons.arrow_forward),
      label: const Text('続きの3問へ'),
    ),
    const SizedBox(height: 4),
    const Text(
      '次の論点の短い説明と3問です。',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, color: Palette.inkSoft),
    ),
    const SizedBox(height: 20),
    if (AppScope.of(context).me?['pro'] != true &&
        AppScope.of(context).home?['study'] is Map) ...[
      StudyNextStepCard(
        key: ValueKey(_nextStepRevision),
        userId: _draft.userId,
        chapterId: _questions.first['chapterId'] as String?,
      ),
      const SizedBox(height: 20),
    ],
    const Text(
      '今回確認したこと',
      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
    for (final title
        in _questions
            .map((q) => (q['lesson'] as Map?)?['title'] ?? q['topic'])
            .toSet())
      Padding(padding: const EdgeInsets.only(top: 8), child: Text('・$title')),
    const SizedBox(height: 12),
    for (final q in _questions)
      ExpansionTile(
        leading: Icon(
          _draft.answers[q['id']]?['correct'] == true
              ? Icons.check_circle_outline
              : Icons.replay,
          color: Palette.primary,
        ),
        title: Text(q['statement'] as String),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: RichBody(
              _draft.answers[q['id']]?['explanation'] as String? ?? '',
            ),
          ),
        ],
      ),
    const SizedBox(height: 20),
    Text(
      _draft.correct < _questions.length
          ? '明日は、今回まちがえた問題から復習しましょう。ホームの「今日の復習3問」から続けられます。'
          : '明日もホームの「今日の復習3問」で確かめましょう。',
    ),
    const SizedBox(height: 20),
    OutlinedButton(
      onPressed: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            settings: const RouteSettings(name: 'pro_analysis'),
            builder: (_) => const AnalysisScreen(),
          ),
        );
        if (mounted) {
          setState(() => _nextStepRevision++);
          if (_scroll.hasClients) _scroll.jumpTo(0);
        }
      },
      child: const Text('解いた記録と学習プランを見る'),
    ),
    if (AppScope.of(context).me?['pro'] == true ||
        AppScope.of(context).home?['study'] is! Map)
      TextButton(
        onPressed: () => openKakomon(
          context,
          set: _questions.first['chapterId'] as String,
          label: '問題を続ける',
        ),
        child: const Text('もう少し問題を解く'),
      ),
    const SizedBox(height: 8),
    FilledButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('ホームに戻る'),
    ),
  ];
}

/// 正解数を 0 から数え上げて見せる
class TodayScore extends StatefulWidget {
  const TodayScore({super.key, required this.correct, required this.total});
  final int correct;
  final int total;

  @override
  State<TodayScore> createState() => _TodayScoreState();
}

class _TodayScoreState extends State<TodayScore> {
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _shown = widget.correct);
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '正解 ${widget.correct} / ${widget.total}問',
    excludeSemantics: true,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        const Text('正解 ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.inkSoft)),
        CountUp(
          value: _shown,
          duration: const Duration(milliseconds: 900),
          style: const TextStyle(fontSize: 56, height: 1.1, fontWeight: FontWeight.w900, color: Palette.primary, fontFeatures: [FontFeature.tabularFigures()]),
        ),
        Text(' / ${widget.total}問', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.inkSoft)),
      ],
    ),
  );
}

/// 続けた日数を花丸の数で（今日を含む。7つまで並べ、それより多い日は数で）
class TodayStreak extends StatefulWidget {
  const TodayStreak({super.key, required this.userId, required this.day});
  final String userId;
  final String day;

  @override
  State<TodayStreak> createState() => _TodayStreakState();
}

class _TodayStreakState extends State<TodayStreak> {
  int? _streak;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // 花丸の日はホームに戻ったときに記録するので、ここでは今日を足して数える
    final days = {...await Today.doneDays(widget.userId), widget.day}.toList();
    if (mounted) setState(() => _streak = Today.streak(days, widget.day));
  }

  @override
  Widget build(BuildContext context) {
    final s = _streak;
    // 1日目は上の大きな花丸だけ
    if (s == null || s < 2) return const SizedBox.shrink();
    final marks = s.clamp(1, 7);
    return Semantics(
      label: '$s日つづいています',
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < marks; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: i == marks - 1 ? const PopIn(child: Hanamaru(size: 26)) : const Hanamaru(size: 26),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text('$s日つづいています', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.hanamaru)),
        ],
      ),
    );
  }
}
