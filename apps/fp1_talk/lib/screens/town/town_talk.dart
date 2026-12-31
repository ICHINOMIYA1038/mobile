import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/client.dart';
import '../../funnel.dart';
import '../../models/core.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/cap_notice.dart';
import '../../widgets/figure/figure_view.dart';
import '../../widgets/question_card.dart';
import '../../widgets/rich_text.dart';
import '../../widgets/teacher.dart';
import '../../today.dart';
import '../common/parts.dart';
import '../common/reminder_sheet.dart';
import '../learn/learn_models.dart';
import '../learn/message_report.dart';
import 'town_data.dart';
import 'town_end.dart';
import 'town_theme.dart';
import '../../widgets/hanamaru.dart';

/// ひと口ずつの会話。場面の絵・先生のひと言・答えるボタンが、いつも1画面に収まる。
/// 会話の記録は元の画面（LearnScreen）と同じものなので、右上からこれまでの会話をそのまま開ける。
class TownTalkScreen extends StatefulWidget {
  const TownTalkScreen({super.key, required this.chapterId, this.startPointId, this.opening, this.recall, this.onLeave});
  final String chapterId;

  /// 開いたらこの論点の話を頼む（町の建物から）
  final String? startPointId;

  /// 初めて開いた人への最初の問い（study.opening の ask・askChoices・question）
  final Map<String, dynamic>? opening;

  /// 前にまちがえた1問（study.recall）。先に聞いてから、章の続きへ移る
  final Map<String, dynamic>? recall;

  /// 初回の会話を終えて先へ進む。無いときは画面を閉じる
  final VoidCallback? onLeave;

  @override
  State<TownTalkScreen> createState() => _TownTalkScreenState();
}

class _TownTalkScreenState extends State<TownTalkScreen> {
  late String _chapterId = widget.recall?['chapterId'] as String? ?? widget.chapterId;

  /// いま学んでいる章（復習の1問でほかの章を開いている間も変えない）
  late String _place = widget.chapterId;
  LearnChapter? _chapter;
  List<Term> _glossary = const [];
  Neighbor? _next;
  Neighbor? _moveTo;
  final _items = <Item>[];
  final _taught = <String>{};
  TownDay? _day;
  bool _loading = true;
  String? _loadError;
  bool _busy = false;
  String? _limitMessage;
  int _run = 0;

  /// 用意した最初の問いに、まだ答えていない
  bool _opening = false;

  /// 前にまちがえた1問に、まだ答えていない
  String? _recallId;

  /// 復習の1問がほかの章の問題だった。返答を読んだら、いまの章へ移る
  bool _leaveRecall = false;

  /// 直前に答えたカード。返答の上に結果を出す
  QuestionSeg? _answered;

  /// 直前に選んだ言葉。返答の上に小さく出す
  String? _said;

  /// 最初の読み込みが済んだ。済むまでは、再試行しても復習の1問・最初の問いから始める
  bool _started = false;

  final _input = TextEditingController();
  final _panel = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _input.dispose();
    _panel.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final first = !_started;
    setState(() {
      _loading = true;
      _loadError = null;
      // 読み直すと問題のカードは消える。印だけ残すと、画面に無い問題への答えを待ち続ける
      _recallId = null;
      _opening = false;
      _leaveRecall = false;
    });
    final state = AppScope.read(context);
    try {
      final userId = state.api.userId;
      if (_day == null && userId != null) {
        final day = ((state.home?['study'] as Map?)?['day'] as String?) ?? jstDay();
        final loaded = await TownDay.load(userId, day, TownBuilding.litByTopic(TownBuilding.listFrom(state.home)));
        // 目安まで答えたあとに開き直したら「もう少し話す」の続き。終わりのボタンに戻さない
        if (loaded.done && !loaded.closed) {
          loaded.closed = true;
          unawaited(loaded.save(userId));
        }
        _day = loaded;
      }
      final d = await state.api.learn(_chapterId);
      if (!mounted) return;
      final chapter = LearnChapter.fromJson(d['chapter'] as Map<String, dynamic>);
      final messages = (d['messages'] as List? ?? const []).cast<Map<String, dynamic>>();
      _started = true;
      _items.clear();
      _answered = null;
      _said = null;
      _moveTo = null;
      setState(() {
        _chapter = chapter;
        _glossary = Term.listFrom(d['glossary']);
        _next = Neighbor.fromJson((d['neighbors'] as Map?)?['next']);
        _taught
          ..clear()
          ..addAll(chapter.points.where((p) => p.taught).map((p) => p.id));
        _loading = false;
      });
      final recall = first ? widget.recall : null;
      final opening = first ? widget.opening : null;
      final start = first ? chapter.point(widget.startPointId) : null;
      if (recall?['question'] is Map) {
        final q = PublicQuestion.fromJson((recall!['question'] as Map).cast<String, dynamic>());
        setState(() {
          _recallId = q.id;
          _items.add(AssistantItem(segments: [TextSeg(recall['text'] as String? ?? ''), QuestionSeg(q)]));
        });
      } else if (messages.isEmpty && opening?['question'] is Map && (opening!['chapterId'] ?? _chapterId) == _chapterId) {
        setState(() {
          _opening = true;
          _items.add(AssistantItem(segments: [TextSeg(opening['ask'] as String? ?? opening['text'] as String? ?? ''), QuestionSeg(PublicQuestion.fromJson((opening['question'] as Map).cast<String, dynamic>()))]));
        });
      } else {
        // 出すのは最後の返答だけ。それより前は「これまでの会話」で読める
        for (final m in messages.where((m) => m['role'] != 'user')) {
          _items.add(AssistantItem(segments: [for (final s in (m['segments'] as List? ?? const []).cast<Map<String, dynamic>>()) ?segFromJson(s)], id: m['id'] as String?));
        }
        setState(() {});
        if (start != null) {
          unawaited(_send({'pointId': start.id}));
        } else if (_items.isEmpty) {
          unawaited(_send(const {'start': true}));
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = errorText(e);
      });
    }
  }

  // ---------- いま答えるもの ----------

  AssistantItem? get _last => _items.whereType<AssistantItem>().lastOrNull;

  ChoicesSeg? get _choices => _last?.segments.whereType<ChoicesSeg>().lastOrNull;

  /// まだ答えていない最後の問題（言葉で聞いたあとも、同じ問題に答えられる）
  QuestionSeg? get _pending {
    if (_choices != null) return null;
    for (final it in _items.reversed.whereType<AssistantItem>()) {
      for (final s in it.segments.reversed.whereType<QuestionSeg>()) {
        return s.graded == null ? s : null;
      }
    }
    return null;
  }

  /// 目安まで答えた。次の問いは「もう少し話す」まで出さない（ボタンが問題文を隠さないように）
  bool get _atGoal => _day != null && _day!.done && !_day!.closed;

  List<Map<String, dynamic>> get _openingChoices => ((widget.opening?['askChoices'] as List?) ?? const []).whereType<Map>().map((c) => c.cast<String, dynamic>()).toList();

  // ---------- 送る ----------

  /// counts: きょうの窓に数える答えか（選ぶ問い・○×）
  Future<void> _send(Map<String, Object?> body, {String? said, bool counts = false}) async {
    if (_busy || _chapter == null) return;
    _busy = true;
    await _ensureToday();
    if (!mounted) return;
    _moveTo = null;
    if (_opening) body = {...body, 'opening': true};
    if (_recallId != null) body = {...body, 'recall': _recallId};
    final reply = AssistantItem()
      ..body = body
      ..shown = said
      ..counts = counts;
    final wasAnswered = _answered, wasSaid = _said;
    final card = body['answer'] is Map ? _pending : null;
    setState(() {
      _busy = true;
      _limitMessage = null;
      _answered = card;
      _said = said;
      _items.add(reply);
    });
    if (_panel.hasClients) _panel.jumpTo(0);
    final state = AppScope.read(context);
    void undo() {
      _items.remove(reply);
      _answered = wasAnswered;
      _said = wasSaid;
    }

    try {
      // 返事の途中で画面を閉じても、最後まで受け取って答えた数に入れる（サーバーの記録と食い違わせない）
      var finished = false;
      await for (final e in state.api.chat({'chapterId': _chapterId, 'style': 'short', ...body})) {
        if (e['type'] == 'done') finished = true;
        mounted ? setState(() => _apply(reply, e, state)) : _apply(reply, e, state);
      }
      if (reply.error == null && (reply.segments.isEmpty || !finished)) reply.error = reply.segments.isEmpty ? '返答を受け取れませんでした。' : '返答を最後まで受け取れませんでした。';
      if (reply.error == null) {
        if (body['start'] != true) unawaited(Funnel.chatCompleted(widget.onLeave != null ? 'first_lesson' : 'town'));
        // 言葉で答えて採点されたときも、1つに数える
        if (counts || reply.reactedCorrect != null) _count(state);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isOverCap) {
        undo();
        if (body['message'] != null && said == null) _input.text = body['message'] as String;
        _limitMessage = e.message ?? '今日はもう話せません。';
        Funnel.capReached('town', e.code);
      } else {
        reply.error = e.message ?? '送れませんでした。';
      }
    } catch (_) {
      if (!mounted) return;
      reply.error = '通信が切れました。';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    // 上限で止まったときは、理由と Pro の案内が見える所まで送る（上に前の返答が残り、下へ送らないと見えなかった）
    if (_limitMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _panel.hasClients) _panel.jumpTo(_panel.position.maxScrollExtent);
      });
    }
  }

  /// 開いたまま日付が変わったら、きょうの分を数え直す（きのうの記録に足さない）
  Future<void> _ensureToday() async {
    final d = _day;
    if (d == null || d.day == jstDay()) return;
    final state = AppScope.read(context);
    await state.refreshQuietly(light: true);
    final userId = state.api.userId;
    final day = (state.home?['study'] as Map?)?['day'] as String?;
    if (userId == null || day == null || day == d.day) return;
    _day = await TownDay.load(userId, day, TownBuilding.litByTopic(TownBuilding.listFrom(state.home)));
    _limitMessage = null;
  }

  void _count(AppState state) {
    final d = _day, userId = state.api.userId;
    if (d == null || userId == null) return;
    d.steps++;
    unawaited(d.save(userId));
    // 復習の章ではなく、いま学んでいる章をホームに出す
    if (_chapterId == _place) unawaited(TownPlace.set(userId, _place));
    if (d.steps == TownDay.goal) {
      AppInsights.logEvent('town_goal');
      // 終わりの画面を見ずに閉じても、終えた日として数え、その日の通知を止める
      unawaited(Today.markDone(userId, d.day).then((_) => syncReminder(state)));
    }
  }

  void _apply(AssistantItem reply, Map<String, dynamic> e, AppState state) {
    switch (e['type']) {
      case 'text':
        reply.appendText(e['delta'] as String? ?? '');
      case 'question':
        reply.segments.add(QuestionSeg(PublicQuestion.fromJson(e['question'] as Map<String, dynamic>)));
      case 'figure':
        reply.segments.add(FigureSeg(FigureData.fromJson(e['figure'] as Map<String, dynamic>)));
      case 'choices':
        reply.segments.add(ChoicesSeg(e['question'] as String? ?? '', ((e['choices'] as List?) ?? const []).cast<String>()));
      case 'graded':
        final ok = e['correct'] == true;
        final id = e['questionId'] as String;
        final card = _cardOf(id) ?? _answered;
        card?.graded = Graded.fromJson(e);
        _answered = card;
        reply.reactedCorrect = ok;
        _run = ok ? _run + 1 : 0;
        reply.onARoll = _run > 0 && _run % 3 == 0;
        ok ? _day?.wrong.remove(id) : _day?.wrong.add(id);
        if (_recallId == id) _leaveRecall = _chapterId != _place;
        _opening = false;
        _recallId = null;
        ok ? HapticFeedback.lightImpact() : HapticFeedback.selectionClick();
      case 'point':
        _taught.add(e['pointId'] as String);
      case 'navigate':
        _moveTo = Neighbor(e['chapterId'] as String, e['title'] as String? ?? '');
      case 'done':
        reply.id = e['messageId'] as String? ?? reply.id;
        state.applyTurn(e['turn'] as Map<String, dynamic>?);
      case 'error':
        reply.error = e['message'] as String? ?? '返答を作れませんでした。';
    }
  }

  /// その問題の、まだ採点していない最後のカード
  QuestionSeg? _cardOf(String questionId) {
    for (final it in _items.reversed.whereType<AssistantItem>()) {
      for (final s in it.segments.reversed.whereType<QuestionSeg>()) {
        if (s.question.id == questionId && s.graded == null) return s;
      }
    }
    return null;
  }

  void _answer(bool a, {String? said}) {
    final q = _pending;
    if (q == null) return;
    _send(
      {
        'answer': {'questionId': q.question.id, 'answer': a},
      },
      said: said,
      counts: true,
    );
  }

  void _retry(AssistantItem failed) {
    final body = failed.body;
    if (body == null || _busy) return;
    // 採点まで届いてから切れたときも、サーバーは同じ答えを二重に記録しない。続けての正解も二重に数えない
    _answered?.graded = null;
    if (failed.reactedCorrect == true && _run > 0) _run--;
    setState(() => _items.remove(failed));
    _send(body, said: failed.shown, counts: failed.counts);
  }

  void _submit() {
    final text = _input.text.trim();
    if (text.isEmpty || _busy || _limitMessage != null) return;
    _input.clear();
    FocusScope.of(context).unfocus();
    _send({'message': text});
  }

  void _toChapter(String id) {
    if (_busy) return;
    _chapterId = id;
    _place = id;
    _moveTo = null;
    _leaveRecall = false;
    _load();
  }

  // ---------- 出入り ----------

  void _leave() => widget.onLeave != null ? widget.onLeave!() : Navigator.of(context).maybePop();

  Future<void> _finish() async {
    final day = _day;
    if (day == null) return _leave();
    final state = AppScope.read(context);
    final nav = Navigator.of(context);
    final more = await nav.push<bool>(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'town_end'),
        builder: (_) => TownEndScreen(day: day, chapterId: _place, first: widget.onLeave != null),
      ),
    );
    day.closed = true;
    if (state.api.userId case final id?) unawaited(day.save(id));
    if (!mounted) return;
    more == true ? setState(() {}) : _leave();
  }

  Future<void> _history() async {
    if (_busy) return;
    await openChapter(context, _chapterId);
    // 向こうで話した続きから
    if (mounted) await _load();
  }

  // ---------- 画面 ----------

  TeacherMood get _mood {
    if (_limitMessage != null) return TeacherMood.sleep;
    final last = _last;
    if (last == null || (_opening && _items.length == 1)) return TeacherMood.hello;
    if (_busy && last.segments.isEmpty) return TeacherMood.think;
    if (last.onARoll) return TeacherMood.joy;
    return switch (last.reactedCorrect) {
      true => TeacherMood.happy,
      false => TeacherMood.think,
      null => TeacherMood.explain,
    };
  }

  @override
  Widget build(BuildContext context) => TownFrame(
    child: Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
          final figure = _last?.segments.any((s) => s is FigureSeg) ?? false;
          final top = MediaQuery.paddingOf(context).top;
          // 答える前とあとで高さを変えない（面が上下に跳ねると、読む場所が動く）
          final h = typing || figure ? top + 118 : (box.maxHeight * .26).clamp(top + 130, 280.0);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                    top: 0,
                    left: 0,
                    right: 0,
                    height: h,
                    // 場面は高さを決めてあるので、文字は 1.6 倍までにする（それ以上だと欠ける）。問いと答えは下の本文で、設定どおりの大きさで読める
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.6,
                      child: _Scene(chapterId: _chapterId, name: _chapter == null ? '' : (_chapter!.short.isNotEmpty ? _chapter!.short : _chapter!.title), small: typing || figure, recall: _recallId != null || _leaveRecall),
                    ),
                  ),
                  Positioned.fill(
                    child: Column(
                      children: [
                        SizedBox(
                          height: h,
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: SafeArea(bottom: false, child: _bar()),
                          ),
                        ),
                        Expanded(
                          child: SafeArea(
                            top: false,
                            child: _loading
                                ? const Center(child: CircularProgressIndicator())
                                : _loadError != null
                                ? Center(
                                    child: LoadError(error: _loadError!, onRetry: _load),
                                  )
                                : _body(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: h - (typing || figure ? 62 : 82),
                    right: 14,
                    child: IgnorePointer(
                      child: TownTeacher(mood: _mood, height: typing || figure ? 80 : 108),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _bar() {
    final steps = _day?.steps ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: Row(
        children: [
          _RoundButton(icon: Icons.close, tooltip: '閉じる', onTap: _leave),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              label: 'きょうの答え $steps、目安は${TownDay.goal}',
              excludeSemantics: true,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < TownDay.goal; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < steps ? Palette.primary : Palette.paper,
                            border: Border.all(color: Palette.primary, width: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            tooltip: 'メニュー',
            color: Palette.paper,
            onSelected: (v) {
              if (v == 'history') _history();
              if (v == 'report') _report();
            },
            itemBuilder: (_) => [
              if (widget.onLeave == null) PopupMenuItem(value: 'history', enabled: !_busy && !_opening && _recallId == null && !_leaveRecall, child: const Text('これまでの会話を見る')),
              PopupMenuItem(value: 'report', enabled: _last?.id != null, child: const Text('この返答を報告する')),
            ],
            child: const _RoundButton(icon: Icons.more_horiz),
          ),
        ],
      ),
    );
  }

  Future<void> _report() async {
    final m = _last;
    if (m?.id == null) return;
    await showMessageReport(context, messageId: m!.id!);
  }

  Widget _body() {
    final last = _last;
    final pending = _pending;
    final choices = _choices;
    final result = _answered?.graded;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final wide = scale > 1.3;
    // 文字がとても大きいときは、返答と答えるボタンを1つの続きにする。上下に分けたままだと、どちらも1〜2行しか見えず、ボタンが入力欄と注意書きの陰に隠れる
    final one = scale > 1.6;
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 問いはボタンのすぐ上に固定する（図が長くても、何に答えるのかが隠れない）
        if (!_busy && choices != null && !_leaveRecall && !_atGoal && _limitMessage == null && last?.error == null)
          Container(
            margin: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Palette.line)),
            ),
            child: Text(
              choices.question,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.5, color: Palette.ink),
            ),
          ),
        if (!_busy) ..._actions(last, pending, choices, wide),
        const SizedBox(height: 8),
        _ask(),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _footnote(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.4, color: Palette.inkSoft),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _panel,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 右は先生の足もと
                  Padding(
                    padding: const EdgeInsets.only(right: 116),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 30),
                      child: result != null
                          ? Semantics(
                              liveRegion: true,
                              child: _Verdict(graded: result, said: _said),
                            )
                          : _said == null
                          ? null
                          : Text(
                              '「$_said」',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Palette.inkSoft),
                            ),
                    ),
                  ),
                  if (result != null) ...[const SizedBox(height: 8), _ResultCard(card: _answered!, glossary: _glossary, folded: pending != null && !_busy && !_atGoal), const SizedBox(height: 12)],
                  if (_busy && (last?.segments.isEmpty ?? true)) ...[
                    const Text(
                      '考えています',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                    ),
                    const Text('10秒ほどかかることがあります', style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
                  ],
                  for (final s in last?.segments ?? const <Seg>[])
                    switch (s) {
                      TextSeg(:final text) when text.trim().isNotEmpty => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: RichBody(
                          text.trim(),
                          glossary: _glossary,
                          style: const TextStyle(fontSize: 17, height: 1.75, color: Palette.ink),
                        ),
                      ),
                      FigureSeg(:final figure) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FigureView(figure: figure, shownOn: 'learn'),
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  if (pending != null && !_opening && !_busy && !_atGoal) _ExamCard(question: pending.question),
                  // 目安に届いたときは次の問いを隠すので、返事の「この問題」が何かを伝える
                  if (_atGoal && !_busy && (pending != null || choices != null)) const Text('この問いには、「もう少し話す」で答えられます。', style: TextStyle(fontSize: 14, height: 1.6, color: Palette.inkSoft)),
                  if (last?.error != null) Text(last!.error!, style: const TextStyle(fontSize: 15, height: 1.6, color: Palette.danger)),
                  // 説明のまちがいに気づいたら、その場で知らせられる
                  if (!_busy && last?.id != null && last?.error == null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Palette.inkSoft,
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                        onPressed: _report,
                        child: const Text('この返答を報告する'),
                      ),
                    ),
                  if (_limitMessage != null) CapNotice(_limitMessage!, reason: 'cap', onPro: () => setState(() => _limitMessage = null)),
                  if (one) Padding(padding: const EdgeInsets.only(top: 8), child: panel),
                ],
              ),
            ),
          ),
          // 小さい画面で文字を大きくしていても、返答を読む場所を残す
          if (!one)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * .72),
              child: SingleChildScrollView(reverse: true, padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: panel),
            ),
        ],
      ),
    );
  }

  List<Widget> _actions(AssistantItem? last, QuestionSeg? pending, ChoicesSeg? choices, bool wide) {
    if (_limitMessage != null) return [FilledButton(onPressed: _leave, child: const Text('きょうはここまで'))];
    if (last?.error != null) return [FilledButton(onPressed: () => _retry(last!), child: const Text('もう一度送る'))];
    if (_leaveRecall) return [FilledButton(onPressed: () => _toChapter(_place), child: const Text('つぎへ'))];
    if (_atGoal) {
      return [FilledButton(key: const ValueKey('town_finish'), onPressed: _finish, child: const Text('きょうのクイズをおえる'))];
    }
    final out = <Widget>[];
    // 先生が章を移すと言ったら、答えていない○×が残っていても移れる
    if (_moveTo != null) {
      out.add(
        FilledButton(
          onPressed: () => _toChapter(_moveTo!.id),
          child: Text('「${_moveTo!.title}」へ', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
    }
    if (_opening && _openingChoices.isNotEmpty) {
      // 最初から「わからない」も選べる（答えにはせず、先生に説明を頼む）
      out.add(
        _pair([
          for (final c in _openingChoices) (c['label'] as String, () => _answer(c['answer'] == true, said: c['label'] as String)),
          ('わからない', () => _send(const {'message': 'わからない'}, said: 'わからない')),
        ], wide),
      );
    } else if (choices != null) {
      out.add(
        _pair([
          for (final c in choices.choices) (c, () => _send({'message': c}, said: c, counts: true)),
        ], wide),
      );
    } else if (pending != null) {
      out.add(_pair([('○ 正しい', () => _answer(true)), ('× 誤り', () => _answer(false))], false));
      out.add(
        TextButton(
          onPressed: () => _send(const {'message': 'ヒントちょうだい'}, said: 'ヒントちょうだい'),
          child: const Text('ヒントをもらう'),
        ),
      );
    } else if (_moveTo == null) {
      final finished = _chapter!.points.isNotEmpty && _chapter!.points.every((p) => _taught.contains(p.id));
      out.add(FilledButton(onPressed: () => _send(const {'message': '次へ進みたい'}), child: const Text('つぎへ')));
      if (finished && _next != null) out.add(OutlinedButton(onPressed: () => _toChapter(_next!.id), child: const Text('次の章へ')));
    }
    return [
      for (final (i, w) in out.indexed) ...[if (i > 0) const SizedBox(height: 10), w],
    ];
  }

  /// 残りが少なくなったら回数を、ふだんは先生が AI であることを書く
  String _footnote() {
    final state = AppScope.of(context);
    final left = state.capToday - state.usedToday;
    if (!state.unlimited && state.capToday > 0 && left <= 10 && left > 0) return 'きょうはあと$left回話せます';
    return '$teacherName は AI の先生です。まちがえることもあります。';
  }

  /// 2つで短ければ横に並べ、3つ以上か長い言葉なら縦に積む
  Widget _pair(List<(String, VoidCallback)> items, bool wide) {
    final row = !wide && (items.length == 2 && items.every((e) => e.$1.length <= 8) || items.length == 3 && items.every((e) => e.$1.length <= 5));
    // 「わからない」は答えの1つに見えないよう、一段弱く
    bool weak((String, VoidCallback) e) => e.$1 == 'わからない';
    Widget b((String, VoidCallback) e) => Pressable(
      onTap: e.$2,
      child: Semantics(
        button: true,
        child: Container(
          constraints: BoxConstraints(minHeight: row ? 60 : 50),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: Palette.paper,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: weak(e) ? Palette.line : Palette.primary, width: 1.5),
          ),
          child: Text(
            e.$1,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: row ? 18 : 16, fontWeight: FontWeight.w700, height: 1.35, color: weak(e) ? Palette.inkSoft : Palette.primaryStrong),
          ),
        ),
      ),
    );
    return row
        ? Row(
            children: [
              for (final (i, e) in items.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: b(e))],
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, e) in items.indexed) ...[if (i > 0) const SizedBox(height: 8), b(e)],
            ],
          );
  }

  Widget _ask() => TextField(
    controller: _input,
    enabled: _limitMessage == null,
    maxLength: 2000,
    minLines: 1,
    maxLines: 3,
    textInputAction: TextInputAction.send,
    onSubmitted: (_) => _submit(),
    onChanged: (_) => setState(() {}),
    style: const TextStyle(fontSize: 16, color: Palette.ink),
    decoration: InputDecoration(
      hintText: '言葉で聞く',
      hintStyle: const TextStyle(color: Palette.inkSoft),
      counterText: '',
      isDense: true,
      filled: true,
      fillColor: Palette.paper,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: const BorderSide(color: Palette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: const BorderSide(color: Palette.line),
      ),
      suffixIcon: _input.text.trim().isEmpty ? null : IconButton(tooltip: '送る', onPressed: _busy ? null : _submit, icon: const Icon(Icons.arrow_upward), color: Palette.primary),
    ),
  );
}

/// 会話の上の面。いま受けている相談（来た人とそのひと言）を置く。右は先生の立つ場所
class _Scene extends StatelessWidget {
  const _Scene({required this.chapterId, required this.name, required this.small, required this.recall});
  final String chapterId;
  final String name;

  /// 文字を打っている・図が出ている間は、背を低くして来た人だけを出す
  final bool small;

  /// 前にまちがえた1問を聞いている
  final bool recall;

  @override
  Widget build(BuildContext context) {
    final client = TownClient.of(chapterId, name);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Palette.primarySoft,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 52, 132, 12),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
              child: Column(
                key: ValueKey('$chapterId$recall'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recall ? '前にまちがえた問題' : client.who,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.4, color: Palette.primaryStrong),
                  ),
                  if (!small)
                    Flexible(
                      // 入る行数だけ出す（高さが足りないと、行の途中で欠ける）
                      child: LayoutBuilder(
                        builder: (context, c) {
                          final lines = c.maxHeight.isFinite ? (c.maxHeight / (MediaQuery.textScalerOf(context).scale(16) * 1.45)).floor().clamp(0, 3) : 3;
                          if (lines == 0) return const SizedBox.shrink();
                          return Text(
                            recall ? 'もう一度、聞きます。' : '「${client.ask}」',
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.45, color: Palette.primaryStrong),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final face = SizedBox(width: 44, height: 44, child: Icon(icon, color: Palette.primaryStrong));
    if (onTap == null) return face;
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(onTap: onTap, child: face),
    );
  }
}

/// 答えた結果。正解なら赤ペンの花丸。まちがえたら正しい答えと、聞き直す約束
class _Verdict extends StatelessWidget {
  const _Verdict({required this.graded, this.said});
  final Graded graded;
  final String? said;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          if (graded.correct) ...[const PopIn(child: Hanamaru(size: 30)), const SizedBox(width: 8)],
          Text(
            graded.correct ? '正解' : '不正解',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.4, color: graded.correct ? Palette.hanamaru : Palette.ink),
          ),
        ],
      ),
      if (!graded.correct) ...[
        Text(
          said != null ? '「$said」ではありません。' : '答えは ${graded.rightAnswer ? '○' : '×'} です。',
          style: const TextStyle(fontSize: 15, height: 1.5, color: Palette.ink, fontWeight: FontWeight.w600),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 2, bottom: 4),
          child: Text(
            'まちがえた問題は、あした以降に1問ずつ聞き直します。',
            style: TextStyle(fontSize: 13, height: 1.5, color: Palette.warning, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ],
  );
}

/// いま答える○×の文（FP1級の本試験は四答択一なので、選択肢1つ分の文）
class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.question});
  final PublicQuestion question;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: Palette.paper,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Palette.primary, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(question.statement, style: const TextStyle(fontSize: 16, height: 1.7, color: Palette.ink)),
        if (question.origin != null) Text(question.origin!, style: const TextStyle(fontSize: 12, height: 1.8, color: Palette.inkSoft)),
      ],
    ),
  );
}

/// 答えたあとの○×の文。押すと、解説・根拠・あとで復習・報告（元の画面と同じカード）
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.card, required this.glossary, this.folded = false});

  /// 次の問題が下に出ているときは、前の問題文をたたんで場所を空ける
  final bool folded;
  final QuestionSeg card;
  final List<Term> glossary;

  void _open(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Palette.desk,
    routeSettings: const RouteSettings(name: 'town_explain'),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      maxChildSize: .92,
      builder: (_, c) => ListView(
        controller: c,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [QuestionCard(question: card.question, graded: card.graded, shownOn: 'learn', glossary: glossary)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.paper,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Palette.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _open(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 硬い試験の文は畳んでおく。先生の返事と次の問いを先に読めるように
            Row(
              children: [
                Expanded(
                  child: Text(
                    folded ? '前の問いを、試験の言い方で読む' : '試験の言い方で読む',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.primary),
                  ),
                ),
                const Icon(Icons.expand_more, size: 20, color: Palette.primary),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
