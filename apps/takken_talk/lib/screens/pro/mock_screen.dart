import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/client.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/readable.dart';
import '../common/parts.dart';
import '../pro_screen.dart';
import 'mark_sheet.dart';
import 'mock_draft.dart';
import 'mock_result_screen.dart';

/// 模擬試験（本試験と同じ 4択・50問・2時間。`GET/POST /mock4`、サイトの src/lib/server/mock4.ts）。
/// Pro でなくても1回だけ受けられる（freeLeft）。使い切ったら Pro の案内。
/// 広告は出さない（全画面広告も。試験の途中を切らないため）。
class MockIntroScreen extends StatefulWidget {
  const MockIntroScreen({super.key});

  @override
  State<MockIntroScreen> createState() => _MockIntroScreenState();
}

/// 「10/21 14:05」
String mockDate(Object? ms) {
  if (ms is! num) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
  return '${d.month}/${d.day} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
}

/// 「1:58:12」
String mockClock(int seconds) {
  final s = seconds.clamp(0, 99 * 3600);
  return '${s ~/ 3600}:${(s % 3600 ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

/// 入口のボタンの種類: 始める / 無料で1回 / Pro の案内
enum MockStartKind { start, free, pro }

MockStartKind mockStartKind(Map<String, dynamic>? index) {
  if (index == null) return MockStartKind.start; // 読めなくても始められる（だめなら 403 で Pro の案内）
  if (index['pro'] == true) return MockStartKind.start;
  if (index['canStart'] == false || ((index['freeLeft'] as num?) ?? 0) <= 0) return MockStartKind.pro;
  return MockStartKind.free;
}

class _MockIntroScreenState extends State<MockIntroScreen> {
  Map<String, dynamic>? _index;
  bool _loaded = false;
  MockDraft? _draft;
  bool _starting = false;

  ApiClient get _api => AppScope.read(context).api;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final d = await MockDraft.load(_api.userId);
    if (mounted) setState(() => _draft = d);
    try {
      final i = await _api.mock4Index();
      if (mounted) setState(() => _index = i);
    } catch (_) {
      // 記録が読めなくても試験は始められる
    } finally {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _openExam(Map<String, dynamic> exam, {MockDraft? draft}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MockExamScreen(exam: exam, draft: draft),
        settings: const RouteSettings(name: 'pro_mock_exam'),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _discard() async {
    await MockDraft.clear();
    if (mounted) setState(() => _draft = null);
  }

  /// サーバーにだけある解きかけ（別の端末・入れ直し）。問を取り直して続ける（マークは端末にしか無いので、空から）
  Future<void> _resumeServer(String id) => _run(() async {
    final d = await _api.mock4(id);
    if (d['finishedAt'] != null) return _reload();
    await _openExam(d);
  });

  Future<void> _start() async {
    final kind = mockStartKind(_index);
    if (kind == MockStartKind.pro) return _toPro();
    await _run(() async {
      final d = await _api.startMock4();
      AppInsights.logEvent('mock_start', parameters: {'free': d['free'] == true ? 1 : 0});
      await _openExam(d);
    });
  }

  Future<void> _toPro() async {
    await ProScreen.show(context, reason: 'mock');
    if (mounted) _reload();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _starting = true);
    try {
      await f();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'pro_required') {
        await _toPro();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = _index;
    final draft = _draft;
    final open = (index?['open'] as Map?)?.cast<String, dynamic>();
    final serverOnly = draft == null && open != null ? open : null;
    final history = ((index?['history'] as List?) ?? const []).map((h) => (h as Map).cast<String, dynamic>()).toList();
    final plan = ((index?['plan'] as List?) ?? const []).map((p) => (p as Map).cast<String, dynamic>()).toList();
    final passLine = (index?['passLine'] as num?)?.toInt() ?? 36;
    final kind = mockStartKind(index);
    return Scaffold(
      appBar: AppBar(title: const Text('模擬試験')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Readable(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (draft != null) ...[
                  _DraftCard(
                    draft: draft,
                    onResume: () => _openExam(draft.exam, draft: draft),
                    onDiscard: _discard,
                  ),
                  const SizedBox(height: 16),
                ] else if (serverOnly != null) ...[
                  _ServerOpenCard(open: serverOnly, busy: _starting, onResume: () => _resumeServer(serverOnly['id'] as String)),
                  const SizedBox(height: 16),
                ],
                const _Hero(),
                const SizedBox(height: 16),
                if (plan.isNotEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        children: [
                          for (final (i, p) in plan.indexed)
                            FadeSlideIn(
                              index: i,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 110,
                                      child: Text(p['label'] as String? ?? '', style: const TextStyle(fontSize: 14, color: Palette.ink)),
                                    ),
                                    Expanded(child: ProgressBar(value: ((p['planned'] as num?) ?? 0) / 20, height: 8)),
                                    SizedBox(
                                      width: 44,
                                      child: Text(
                                        '${p['planned']}問',
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.ink),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const Divider(height: 20),
                          Row(
                            children: [
                              Container(width: 18, height: 3, color: Palette.hanamaru),
                              const SizedBox(width: 8),
                              Text(
                                '合格ライン目安 $passLine点',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.ink),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                // 無料の1回を解いている途中（端末かサーバーに解きかけがある）は、上の「続きから」だけにする。
                // 「Pro で受ける／無料の1回は受け終わりました」を並べると、まだ途中なのに終わったと読めるため
                if (!(kind == MockStartKind.pro && (draft != null || serverOnly != null))) ...[
                  _StartButton(
                    busy: _starting || !_loaded,
                    onTap: _start,
                    label: switch (kind) {
                      MockStartKind.start => '始める（2時間）',
                      MockStartKind.free => '模擬試験を 1 回 無料で受ける',
                      MockStartKind.pro => 'Pro で模擬試験を受ける',
                    },
                  ),
                  if (kind == MockStartKind.pro)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '無料の1回は受け終わりました。',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Palette.inkSoft),
                      ),
                    ),
                ],
                if (history.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  const Text(
                    'これまでの結果',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.ink),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final (i, h) in history.indexed) ...[
                          if (i > 0) const Divider(height: 1),
                          _HistoryRow(
                            h: h,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MockResultScreen(id: h['id'] as String),
                                settings: const RouteSettings(name: 'pro_mock_result'),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 強いボタン（押すと縮む）
class _StartButton extends StatelessWidget {
  const _StartButton({required this.busy, required this.onTap, required this.label});
  final bool busy;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: !busy,
    child: Pressable(
      key: const ValueKey('mock_start'),
      onTap: busy ? null : onTap,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: busy ? Palette.inkFaint : Palette.primary, borderRadius: BorderRadius.circular(14)),
        child: busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
            : Text(
                label,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
              ),
      ),
    ),
  );
}

/// 入口の見出し: 4択・50問・2時間と、マークシートを塗る見本（1回だけ塗られる）
class _Hero extends StatefulWidget {
  const _Hero();

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  int? _mark;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _mark = 2);
    });
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    decoration: BoxDecoration(
      color: Palette.paper,
      border: Border.all(color: Palette.lineStrong),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Column(
      children: [
        const Row(
          children: [
            Expanded(
              child: _Fact(big: '4択', small: '本試験の形'),
            ),
            Expanded(
              child: _Fact(big: '50問', small: '本番の配分'),
            ),
            Expanded(
              child: _Fact(big: '2時間', small: '途中で閉じても続き'),
            ),
          ],
        ),
        const Divider(height: 24),
        ExcludeSemantics(child: MarkRow(no: 12, choice: _mark, onMark: null)),
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.big, required this.small});
  final String big;
  final String small;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        big,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Palette.primaryStrong),
      ),
      Text(
        small,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11, color: Palette.inkSoft),
      ),
    ],
  );
}

/// 途中で終わった模擬試験の続き。時間はアプリを閉じているあいだも進む
class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.draft, required this.onResume, required this.onDiscard});
  final MockDraft draft;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final left = draft.leftSeconds(DateTime.now());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '途中の模擬試験があります',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.ink),
            ),
            const SizedBox(height: 4),
            Text(left > 0 ? '${draft.answeredCount}問マーク済み・残り ${mockClock(left)}' : '${draft.answeredCount}問マーク済み。時間が過ぎたので、ここまでで採点します。', style: const TextStyle(fontSize: 14, height: 1.7, color: Palette.ink)),
            const SizedBox(height: 12),
            FilledButton(key: const ValueKey('mock_resume'), onPressed: onResume, child: Text(left > 0 ? '続きから解く' : '採点する')),
            // 時間内はサーバーにも同じ試験が残る（始め直しても同じ問が返る）ので、やめるのは時間切れのときだけ
            if (left <= 0) TextButton(key: const ValueKey('mock_discard'), onPressed: onDiscard, child: const Text('この試験をやめる')),
          ],
        ),
      ),
    );
  }
}

/// サーバーにだけある時間内の解きかけ
class _ServerOpenCard extends StatelessWidget {
  const _ServerOpenCard({required this.open, required this.busy, required this.onResume});
  final Map<String, dynamic> open;
  final bool busy;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final deadline = (open['deadline'] as num?)?.toInt();
    final left = deadline == null ? null : ((deadline - DateTime.now().millisecondsSinceEpoch) / 1000).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '途中の模擬試験があります',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.ink),
            ),
            if (left != null && left > 0) ...[const SizedBox(height: 4), Text('残り ${mockClock(left)}', style: const TextStyle(fontSize: 14, height: 1.7, color: Palette.ink))],
            const SizedBox(height: 12),
            FilledButton(key: const ValueKey('mock_resume_server'), onPressed: busy ? null : onResume, child: const Text('続きから解く')),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.h, required this.onTap});
  final Map<String, dynamic> h;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final score = (h['score'] as num?)?.toInt() ?? 0;
    final passed = score >= ((h['passLine'] as num?)?.toInt() ?? 36);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(mockDate(h['finishedAt']), style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$score',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Palette.ink),
                  ),
                  TextSpan(
                    text: ' / ${h['total'] ?? 50}点',
                    style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: passed ? Palette.successSoft : Palette.fill, borderRadius: BorderRadius.circular(999)),
              child: Text(
                passed ? '合格点' : '届かず',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: passed ? Palette.success : Palette.inkSoft),
              ),
            ),
            const Icon(Icons.chevron_right, color: Palette.inkFaint),
          ],
        ),
      ),
    );
  }
}

/// 試験の本体。問題冊子（問と肢 1〜4）と、下に解答用紙（その問の 1〜4 の楕円）。肢を押しても楕円を押しても塗られる。
/// 前へ・次へで行き来し、「見直し」で印を付け、「解答用紙」で 50 問の一覧から飛ぶ・塗る。
/// 時間が 0 になったら、そこまでの答えで自動で出す。戻るボタンでは「中断しますか」と聞く（マークは端末に残り、入口から続けられる）。
class MockExamScreen extends StatefulWidget {
  const MockExamScreen({super.key, required this.exam, this.draft});

  /// `POST /mock4`（または `GET /mock4/<id>`）の返り値（id・seconds・minutes・questions）
  final Map<String, dynamic> exam;

  /// 途中から続けるときの記録
  final MockDraft? draft;

  @override
  State<MockExamScreen> createState() => _MockExamScreenState();
}

class _MockExamScreenState extends State<MockExamScreen> {
  late final String _id = widget.exam['id'] as String;
  late final List<Map<String, dynamic>> _qs = ((widget.exam['questions'] as List?) ?? const []).map((q) => (q as Map).cast<String, dynamic>()).toList();
  late final Map<String, int?> _answers = {...?widget.draft?.answers};
  late final Set<String> _flagged = {...?widget.draft?.flagged};
  late final int _startedMs = widget.draft?.startedAtMs ?? DateTime.now().millisecondsSinceEpoch;
  final _scroll = ScrollController();
  Timer? _timer;
  int _pos = 0;
  bool _submitting = false;
  bool _timeUp = false;

  MockDraft get _draft => MockDraft(userId: AppScope.read(context).api.userId ?? '', exam: widget.exam, startedAtMs: _startedMs, answers: _answers, flagged: _flagged);
  int get _left => _draft.leftSeconds(DateTime.now());
  int get _answered => _answers.values.where((a) => a != null).length;
  String _qid(int i) => _qs[i]['id'] as String;

  @override
  void initState() {
    super.initState();
    // 続きからのときは、まだ塗っていない最初の問へ
    if (widget.draft != null) {
      final next = _qs.indexWhere((q) => _answers[q['id']] == null);
      if (next > 0) _pos = next;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.draft == null && mounted) _saveDraft();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    if (_left <= 0 && !_timeUp) {
      _timeUp = true;
      _timer?.cancel();
      _submit(auto: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _saveDraft() {
    if (AppScope.read(context).api.userId == null) return;
    // 保存に失敗しても試験は止めない
    _draft.save().catchError((_) {});
  }

  void _go(int to) {
    setState(() => _pos = to.clamp(0, _qs.length - 1));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// 塗る。同じ肢をもう一度押すと消す（消しゴム）。塗ったら少し置いて次の問へ（最後の問では進まない）
  void _mark(int at, int choice) {
    if (_timeUp || _submitting) return;
    final id = _qid(at);
    final erase = _answers[id] == choice;
    HapticFeedback.selectionClick();
    setState(() => _answers[id] = erase ? null : choice);
    _saveDraft();
    if (!erase && at == _pos && at < _qs.length - 1) {
      Future<void>.delayed(const Duration(milliseconds: 450), () {
        if (mounted && _pos == at) _go(at + 1);
      });
    }
  }

  void _toggleFlag() {
    final id = _qid(_pos);
    setState(() => _flagged.contains(id) ? _flagged.remove(id) : _flagged.add(id));
    _saveDraft();
  }

  Future<void> _submit({bool auto = false}) async {
    if (!mounted || _submitting) return;
    if (!auto) {
      final rest = _qs.length - _answered;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('答えを出しますか？', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          content: Text([if (rest > 0) '塗っていない問が $rest問 あります。', if (_flagged.isNotEmpty) '見直しの印が ${_flagged.length}問 にあります。', '出したあとは直せません。'].join('\n'), style: const TextStyle(height: 1.6)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('見直す')),
            FilledButton(key: const ValueKey('mock_submit_ok'), onPressed: () => Navigator.pop(ctx, true), child: const Text('答えを出す')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    } else {
      // 時間切れのときに確認のダイアログや解答用紙のシートが開いていたら閉じる（開いたまま結果の画面へ置き換えると、
      // 置き換わるのはそのダイアログで、この画面が下に残って戻れなくなる）
      final self = ModalRoute.of(context);
      Navigator.of(context).popUntil((r) => r == self || r.isFirst);
    }
    setState(() => _submitting = true);
    final answers = {for (final q in _qs) q['id'] as String: _answers[q['id']]};
    try {
      final r = await AppScope.read(context).api.submitMock4(_id, answers, _draft.spentSeconds(DateTime.now()));
      _timer?.cancel();
      await MockDraft.clear();
      AppInsights.logEvent(
        'mock_finish',
        parameters: {'score': (r['score'] as num?)?.toInt() ?? 0, 'total': (r['total'] as num?)?.toInt() ?? _qs.length, 'passed': r['passed'] == true ? 1 : 0, 'auto': auto ? 1 : 0, 'free': r['free'] == true ? 1 : 0},
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MockResultScreen(result: r, fresh: true),
          settings: const RouteSettings(name: 'pro_mock_result'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      if (e.status == 404) {
        // サーバーにこの試験がもう無い（送り直しても通らない）
        await MockDraft.clear();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('この模擬試験の記録が見つかりませんでした。もう一度始めてください。')));
        Navigator.of(context).pop();
      } else {
        _sendFailed(e);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _sendFailed(e);
    }
  }

  void _sendFailed(Object e) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(errorText(e)),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(label: 'もう一度送る', onPressed: () => _submit(auto: true)),
    ),
  );

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('中断しますか？', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        content: const Text('マークは残ります。時間は止まりません。', style: TextStyle(height: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('続ける')),
          TextButton(key: const ValueKey('mock_quit_ok'), onPressed: () => Navigator.pop(ctx, true), child: const Text('中断する')),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.of(context).pop();
  }

  /// 解答用紙の全体（50 問）。番号を押すとその問へ、楕円を押すとその場で塗れる
  void _sheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Palette.paper,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    '解答用紙  $_answered / ${_qs.length}${_flagged.isEmpty ? '' : '  ・見直し ${_flagged.length}'}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Palette.ink),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Wrap(
                      spacing: 16,
                      children: [
                        for (var i = 0; i < _qs.length; i++)
                          MarkRow(
                            no: i + 1,
                            choice: _answers[_qid(i)],
                            flagged: _flagged.contains(_qid(i)),
                            current: i == _pos,
                            onNumber: () {
                              Navigator.pop(ctx);
                              _go(i);
                            },
                            onMark: (c) {
                              _mark(i, c);
                              setSheet(() {});
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _submit();
                    },
                    child: const Text('答えを出す'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _qs.isEmpty ? null : _qs[_pos];
    final left = _left;
    final hurry = left < 10 * 60;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_submitting) _confirmQuit();
      },
      child: Scaffold(
        backgroundColor: Palette.desk,
        appBar: AppBar(
          leading: IconButton(tooltip: '中断する', icon: const Icon(Icons.close), onPressed: _submitting ? null : _confirmQuit),
          title: Text('問 ${_pos + 1} / ${_qs.length}', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: hurry ? Palette.dangerSoft : Palette.paper,
                border: Border.all(color: hurry ? Palette.danger : Palette.lineStrong),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Semantics(
                label: '残り時間',
                child: Text(
                  mockClock(left),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: hurry ? Palette.danger : Palette.ink, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ],
        ),
        body: q == null
            ? const Center(child: Text('問題を読み込めませんでした。'))
            : _submitting
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text(
                        '採点しています',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Palette.inkSoft),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Readable(
                        child: _QuestionPaper(q: q, n: _pos + 1, choice: _answers[q['id']], flagged: _flagged.contains(q['id']), onChoose: (c) => _mark(_pos, c), onFlag: _toggleFlag),
                      ),
                    ),
                  ),
                  if (_timeUp)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        '時間になりました。',
                        style: TextStyle(color: Palette.danger, fontWeight: FontWeight.w700),
                      ),
                    ),
                  _answerBar(),
                ],
              ),
      ),
    );
  }

  /// 下の解答用紙: 何問塗ったか・この問の楕円・空いている問・前へ／一覧／次へ
  Widget _answerBar() {
    final last = _pos >= _qs.length - 1;
    final blank = _qs.indexWhere((q) => _answers[q['id']] == null);
    final blankBefore = blank >= 0 && blank < _pos ? blank : -1;
    return Container(
      decoration: const BoxDecoration(
        color: Palette.paper,
        border: Border(top: BorderSide(color: Palette.lineStrong)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Readable(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      '解答用紙',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Palette.inkSoft),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ProgressBar(value: _qs.isEmpty ? 0 : _answered / _qs.length, color: pencil, height: 5),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$_answered問マーク済み',
                      style: const TextStyle(fontSize: 13, color: Palette.inkSoft, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                MarkRow(no: _pos + 1, choice: _answers[_qid(_pos)], flagged: _flagged.contains(_qid(_pos)), current: true, onMark: (c) => _mark(_pos, c)),
                if (blankBefore >= 0)
                  GestureDetector(
                    onTap: () => _go(blankBefore),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '問${blankBefore + 1} が空いています',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.danger),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Semantics(
                      label: '前の問へ',
                      excludeSemantics: true,
                      child: OutlinedButton(
                        onPressed: _pos == 0 ? null : () => _go(_pos - 1),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(52, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          side: const BorderSide(color: Palette.lineStrong, width: 1.5),
                          foregroundColor: Palette.inkSoft,
                        ),
                        child: const Icon(Icons.chevron_left, size: 26),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('mock_sheet'),
                        onPressed: _sheet,
                        icon: const Icon(Icons.grid_view, size: 18),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44), backgroundColor: Palette.paper, padding: const EdgeInsets.symmetric(horizontal: 8)),
                        label: const Text('解答用紙'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: last
                          ? FilledButton(
                              key: const ValueKey('mock_submit'),
                              onPressed: () => _submit(),
                              style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                              child: const Text('答えを出す'),
                            )
                          : OutlinedButton(
                              key: const ValueKey('mock_next'),
                              onPressed: () => _go(_pos + 1),
                              style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44), backgroundColor: Palette.paper, padding: const EdgeInsets.symmetric(horizontal: 8)),
                              child: Text(_answers[_qid(_pos)] == null ? 'とばす ›' : '次へ ›'),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 問題冊子の 1 問（番号・分野・見直しの印・問いの文・肢 1〜4・出典）
class _QuestionPaper extends StatelessWidget {
  const _QuestionPaper({required this.q, required this.n, required this.choice, required this.flagged, required this.onChoose, required this.onFlag});
  final Map<String, dynamic> q;
  final int n;
  final int? choice;
  final bool flagged;
  final ValueChanged<int> onChoose;
  final VoidCallback onFlag;

  @override
  Widget build(BuildContext context) {
    final options = ((q['options'] as List?) ?? const []).cast<String>();
    return Container(
      decoration: BoxDecoration(
        color: Palette.paper,
        border: Border.all(color: Palette.lineStrong),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '【問 $n】',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Palette.primaryStrong),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  q['subjectLabel'] as String? ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.primary),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('mock_flag'),
                onPressed: onFlag,
                icon: Icon(flagged ? Icons.flag : Icons.outlined_flag, size: 20),
                label: const Text('見直し'),
                style: TextButton.styleFrom(foregroundColor: flagged ? Palette.warning : Palette.inkSoft, backgroundColor: flagged ? Palette.warningSoft : null, minimumSize: const Size(44, 44)),
              ),
            ],
          ),
          const Divider(height: 8),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              q['stem'] as String? ?? '',
              style: const TextStyle(fontSize: 17, height: 1.7, fontWeight: FontWeight.w700, color: Palette.ink),
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, o) in options.indexed) _Option(key: ValueKey('mock_opt_${i + 1}'), n: i + 1, text: o, selected: choice == i + 1, onTap: () => onChoose(i + 1)),
          if ((q['origin'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                '${q['origin']}（肢は現行法で組み直し）',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, color: Palette.inkFaint),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 肢 1 つ。押すと解答用紙の同じ番号が塗られる
class _Option extends StatelessWidget {
  const _Option({super.key, required this.n, required this.text, required this.selected, required this.onTap});
  final int n;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 6, right: 8),
        padding: const EdgeInsets.fromLTRB(8, 10, 10, 10),
        decoration: BoxDecoration(
          color: selected ? Palette.highlightSoft : null,
          border: Border.all(color: selected ? pencil : Colors.transparent, width: 1.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? pencil : null,
                border: Border.all(color: selected ? pencil : Palette.inkSoft, width: 1.4),
              ),
              child: Text(
                '$n',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: selected ? Colors.white : Palette.ink),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: const TextStyle(fontSize: 16, height: 1.75, color: Palette.ink)),
            ),
          ],
        ),
      ),
    ),
  );
}
