import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/readable.dart';
import '../../widgets/rich_text.dart';
import '../common/parts.dart';
import '../pro_screen.dart';
import 'mark_sheet.dart';
import 'mock_screen.dart';

/// 4択の模擬試験の結果（`POST /mock4/<id>` の返り値か、記録から `GET /mock4/<id>`）。
/// 点数（数え上がる）と合格ラインの線 → 科目ごとの棒 → 講評 → 次にやること1つ → 問ごとの選んだ肢と正しい肢。
/// 押すと1問ずつ、肢ごとの ○× と解説。
class MockResultScreen extends StatefulWidget {
  const MockResultScreen({super.key, this.result, this.id, this.fresh = false}) : assert(result != null || id != null);
  final Map<String, dynamic>? result;
  final String? id;

  /// 出した直後か（紙吹雪とレビュー依頼は、このときだけ）
  final bool fresh;

  @override
  State<MockResultScreen> createState() => _MockResultScreenState();
}

class _MockResultScreenState extends State<MockResultScreen> {
  late Map<String, dynamic>? _r = widget.result;
  Object? _error;

  /// 問の一覧の絞り込み: all / wrong（塗ってまちがえた）/ blank（未回答）
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    if (_r == null) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await AppScope.read(context).api.mock4(widget.id!);
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(title: Text(r == null || widget.fresh ? '模擬試験の結果' : '模擬試験の結果  ${mockDate(r['finishedAt'])}')),
      body: r == null
          ? Center(
              child: _error != null ? LoadError(error: _error!, onRetry: _load) : const CircularProgressIndicator(),
            )
          : _body(r),
    );
  }

  Widget _body(Map<String, dynamic> r) {
    final score = (r['score'] as num?)?.toInt() ?? 0;
    final total = (r['total'] as num?)?.toInt() ?? 50;
    final passLine = (r['passLine'] as num?)?.toInt() ?? 36;
    final spent = (r['spentSeconds'] as num?)?.toInt();
    final bySubject = ((r['bySubject'] as List?) ?? const []).map((x) => (x as Map).cast<String, dynamic>()).toList();
    final items = ((r['questions'] as List?) ?? const []).map((x) => (x as Map).cast<String, dynamic>()).toList();
    final shown = mockFilter(items, _filter);
    final counts = {
      for (final f in const ['all', 'wrong', 'blank']) f: mockFilter(items, f).length,
    };
    final review = (r['review'] as String? ?? '').trim();
    final weak = weakestSubject(bySubject);
    // 苦手の科目は正答率（未回答も不正解に数える）で決めるので、見直しも未回答を含めた「正解でない問」にする
    final weakWrong = weak == null
        ? const <(int, Map<String, dynamic>)>[]
        : [
            for (final e in mockFilter(items, 'missed'))
              if (e.$2['subjectLabel'] == weak) e,
          ];
    final weakBlank = weakWrong.where((e) => e.$2['choice'] == null).length;
    final weakKind = weakBlank == 0
        ? 'まちがい'
        : weakBlank == weakWrong.length
        ? '未回答'
        : 'まちがい・未回答';
    final pro = AppScope.of(context).me?['pro'] == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        Readable(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ScoreHeader(score: score, total: total, passLine: passLine, fresh: widget.fresh),
              if (spent != null) ...[
                const SizedBox(height: 6),
                Text(
                  'かかった時間 ${spent ~/ 3600 > 0 ? '${spent ~/ 3600}時間' : ''}${spent % 3600 ~/ 60}分',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
                ),
              ],
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    children: [
                      for (final (i, s) in bySubject.indexed)
                        FadeSlideIn(
                          index: i,
                          child: _SubjectScore(index: i, label: s['label'] as String? ?? '', correct: (s['correct'] as num?)?.toInt() ?? 0, total: (s['total'] as num?)?.toInt() ?? 0, weak: s['label'] == weak),
                        ),
                    ],
                  ),
                ),
              ),
              if (review.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  decoration: BoxDecoration(
                    color: Palette.paper,
                    border: Border.all(color: Palette.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: RichBody(review, style: const TextStyle(fontSize: 14, height: 1.8, color: Palette.ink)),
                ),
              ],
              if (weakWrong.isNotEmpty) ...[
                const SizedBox(height: 16),
                FilledButton.icon(key: const ValueKey('mock_weak'), onPressed: () => _openItem(weakWrong, 0), icon: const Icon(Icons.replay), label: Text('$weakの$weakKind ${weakWrong.length}問を見直す')),
              ],
              if (!pro && r['free'] == true) ...[const SizedBox(height: 16), _ProNudge(gap: passLine - score)],
              const SizedBox(height: 28),
              const Text(
                '問ごとの答え',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.ink),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final (f, label) in const [('all', 'すべて'), ('wrong', 'まちがえた'), ('blank', '未回答')])
                    ChoiceChip(
                      key: ValueKey('mock_filter_$f'),
                      label: Text('$label ${counts[f]}'),
                      selected: _filter == f,
                      onSelected: counts[f] == 0 && f != 'all' ? null : (_) => setState(() => _filter = f),
                      backgroundColor: Palette.paper,
                      selectedColor: Palette.primarySoft,
                      side: const BorderSide(color: Palette.lineStrong),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (shown.isEmpty) const Text('ありません。', style: TextStyle(color: Palette.inkSoft)),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (k, (_, it)) in shown.indexed) ...[if (k > 0) const Divider(height: 1), _ItemRow(it: it, onTap: () => _openItem(shown, k))],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 1問ずつの画面（いまの絞り込みの中を前へ・次へで動く）
  void _openItem(List<(int, Map<String, dynamic>)> list, int at) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MockItemScreen(items: list, index: at),
      settings: const RouteSettings(name: 'pro_mock_item'),
    ),
  );
}

/// 結果の絞り込み。番号（0 始まり）と問の組で返す。
/// wrong は塗ってまちがえた問だけ、blank は未回答、missed は両方（正解でない問。点数・科目の正答率と同じ数え方）
List<(int, Map<String, dynamic>)> mockFilter(List<Map<String, dynamic>> items, String filter) => [
  for (final (i, it) in items.indexed)
    if (switch (filter) {
      'wrong' => it['choice'] != null && it['correct'] != true,
      'blank' => it['choice'] == null,
      'missed' => it['correct'] != true,
      _ => true,
    })
      (i, it),
];

/// 正答率がいちばん低い科目（全問正解の科目だけなら null）
String? weakestSubject(List<Map<String, dynamic>> bySubject) {
  String? weak;
  var worst = 2.0;
  for (final s in bySubject) {
    final total = (s['total'] as num?)?.toInt() ?? 0;
    final correct = (s['correct'] as num?)?.toInt() ?? 0;
    if (total == 0 || correct >= total) continue;
    final rate = correct / total;
    if (rate < worst) {
      worst = rate;
      weak = s['label'] as String?;
    }
  }
  return weak;
}

const _circled = ['①', '②', '③', '④'];
String _no(Object? n) => n is num && n >= 1 && n <= 4 ? _circled[n.toInt() - 1] : '—';

/// 点数（0 から数え上がる）と、合格ラインの線つきの棒。線を越えたら緑になり、出した直後なら紙吹雪。そのあとでレビュー依頼
class _ScoreHeader extends StatefulWidget {
  const _ScoreHeader({required this.score, required this.total, required this.passLine, required this.fresh});
  final int score;
  final int total;
  final int passLine;
  final bool fresh;

  @override
  State<_ScoreHeader> createState() => _ScoreHeaderState();
}

class _ScoreHeaderState extends State<_ScoreHeader> {
  int _shown = 0;
  bool _landed = false;

  bool get _passed => widget.score >= widget.passLine;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final still = MediaQuery.disableAnimationsOf(context);
      setState(() {
        _shown = widget.score;
        if (still) _landed = true;
      });
      // 数え上がりが止まってから
      Future<void>.delayed(Duration(milliseconds: still ? 0 : 1100), () {
        if (!mounted) return;
        setState(() => _landed = true);
        if (!widget.fresh) return;
        if (_passed) Celebration.burst(context);
        Future<void>.delayed(Duration(milliseconds: _passed ? 1400 : 300), () => ReviewPrompter.instance.recordWin());
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final passed = _passed && _landed;
    final lineColor = passed ? Palette.success : Palette.hanamaru;
    final gap = widget.passLine - widget.score;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            CountUp(
              value: _shown,
              duration: const Duration(milliseconds: 1000),
              style: TextStyle(fontSize: 60, fontWeight: FontWeight.w800, height: 1.1, color: passed ? Palette.success : Palette.primaryStrong),
            ),
            Text(' / ${widget.total}点', style: const TextStyle(fontSize: 20, color: Palette.inkSoft)),
          ],
        ),
        const SizedBox(height: 10),
        // 点数の棒と、合格ラインの線
        LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final at = w * (widget.passLine / widget.total).clamp(0.0, 1.0);
            return SizedBox(
              height: 22,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 6,
                    child: Container(
                      height: 10,
                      decoration: BoxDecoration(color: Palette.fillStrong, borderRadius: BorderRadius.circular(5)),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 6,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: _shown / widget.total),
                      duration: still ? Duration.zero : const Duration(milliseconds: 1000),
                      curve: Curves.easeOutCubic,
                      builder: (_, t, _) => Container(
                        width: w * t.clamp(0.0, 1.0),
                        height: 10,
                        decoration: BoxDecoration(color: passed ? Palette.success : Palette.primary, borderRadius: BorderRadius.circular(5)),
                      ),
                    ),
                  ),
                  Positioned(
                    left: at - 1.5,
                    top: 0,
                    child: AnimatedContainer(duration: still ? Duration.zero : const Duration(milliseconds: 300), width: 3, height: 22, color: lineColor),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Center(
          child: AnimatedSwitcher(
            duration: still ? Duration.zero : const Duration(milliseconds: 250),
            child: Container(
              key: ValueKey(_landed),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(color: passed ? Palette.successSoft : Palette.dangerSoft, borderRadius: BorderRadius.circular(999)),
              child: Text(
                gap <= 0 ? '合格ライン ${widget.passLine}点  +${-gap}点' : '合格ライン ${widget.passLine}点まで あと$gap点',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: passed ? Palette.success : Palette.hanamaru),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 無料の回のあと（Pro でない人）。自分の点数を理由に Pro を案内する
class _ProNudge extends StatelessWidget {
  const _ProNudge({required this.gap});
  final int gap;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: Palette.highlightSoft,
      border: Border.all(color: Palette.highlight),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          gap > 0 ? 'あと$gap点を、模試の繰り返しで' : 'この点数を、本番まで保つ',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Palette.ink),
        ),
        const SizedBox(height: 4),
        const Text('Pro なら模擬試験を何回でも受けられます。', style: TextStyle(fontSize: 14, color: Palette.ink)),
        const SizedBox(height: 10),
        OutlinedButton(
          key: const ValueKey('mock_pro'),
          onPressed: () => ProScreen.show(context, reason: 'mock'),
          child: const Text('Pro を見る'),
        ),
      ],
    ),
  );
}

/// 一覧の1行: 正誤の印・番号と科目・選んだ肢と正しい肢
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.it, required this.onTap});
  final Map<String, dynamic> it;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final correct = it['correct'] == true;
    final blank = it['choice'] == null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        child: Row(
          children: [
            Icon(correct ? Icons.circle_outlined : (blank ? Icons.remove : Icons.close), color: correct ? Palette.hanamaru : (blank ? Palette.inkFaint : Palette.danger), size: 24),
            const SizedBox(width: 10),
            SizedBox(
              width: 44,
              child: Text(
                '問${it['no'] ?? ''}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.ink),
              ),
            ),
            Expanded(
              child: Text(
                it['subjectLabel'] as String? ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
              ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: _no(it['choice']),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: correct ? Palette.ink : Palette.danger),
                  ),
                  if (!correct) ...[
                    const TextSpan(
                      text: ' → ',
                      style: TextStyle(fontSize: 13, color: Palette.inkFaint),
                    ),
                    TextSpan(
                      text: _no(it['answer']),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Palette.success),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Palette.inkFaint),
          ],
        ),
      ),
    );
  }
}

/// 1問ずつ: 問いの文・肢 1〜4（選んだ肢・正しい肢に色、肢ごとの ○× と解説・根拠）・「この論点を先生と学ぶ」。前へ・次へ
class MockItemScreen extends StatefulWidget {
  const MockItemScreen({super.key, required this.items, required this.index});

  /// 絞り込んだ問（番号と問）
  final List<(int, Map<String, dynamic>)> items;
  final int index;

  @override
  State<MockItemScreen> createState() => _MockItemScreenState();
}

class _MockItemScreenState extends State<MockItemScreen> {
  late int _at = widget.index;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(int to) {
    setState(() => _at = to.clamp(0, widget.items.length - 1));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final (i, it) = widget.items[_at];
    final choice = (it['choice'] as num?)?.toInt();
    final answer = (it['answer'] as num?)?.toInt();
    final correct = it['correct'] == true;
    final options = ((it['options'] as List?) ?? const []).cast<String>();
    final notes = ((it['optionNotes'] as List?) ?? const []).map((n) => (n as Map).cast<String, dynamic>()).toList();
    final origin = it['origin'] as String? ?? '';
    // 先生と学ぶ論点: まちがえて選んだ肢、無ければ正しい肢
    final focus = notes.isEmpty ? null : notes[((choice != null && !correct ? choice : (answer ?? 1)) - 1).clamp(0, notes.length - 1)];
    final chapterId = (focus?['chapterId'] ?? it['chapterId']) as String?;
    return Scaffold(
      appBar: AppBar(title: Text('問${it['no'] ?? i + 1}（${_at + 1}/${widget.items.length}）')),
      body: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Readable(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      it['subjectLabel'] as String? ?? '',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.primary),
                    ),
                  ),
                  Text(
                    choice == null ? '未回答' : (correct ? '正解' : '不正解'),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: choice == null ? Palette.inkSoft : (correct ? Palette.hanamaru : Palette.danger)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                it['stem'] as String? ?? '',
                style: const TextStyle(fontSize: 17, height: 1.7, fontWeight: FontWeight.w700, color: Palette.ink),
              ),
              const SizedBox(height: 10),
              for (final (k, o) in options.indexed) _OptionNote(key: ValueKey('mock_note_${k + 1}'), n: k + 1, text: o, mine: choice == k + 1, right: answer == k + 1, note: k < notes.length ? notes[k] : null),
              if (origin.isNotEmpty) Text('出典: $origin（肢は現行法で組み直し）', style: const TextStyle(fontSize: 12, color: Palette.inkFaint)),
              if (chapterId != null && chapterId.isNotEmpty) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => openChapter(context, chapterId, pointId: focus?['pointId'] as String?),
                  icon: const Icon(Icons.forum_outlined, size: 20),
                  label: const Text('この論点を先生と学ぶ'),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Palette.desk,
          border: Border(top: BorderSide(color: Palette.line)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('mock_item_prev'),
                    onPressed: _at == 0 ? null : () => _go(_at - 1),
                    style: OutlinedButton.styleFrom(backgroundColor: Palette.paper),
                    child: const Text('‹ 前へ'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(key: const ValueKey('mock_item_next'), onPressed: _at >= widget.items.length - 1 ? null : () => _go(_at + 1), child: const Text('次へ ›')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 肢 1 つの答え合わせ: 楕円（選んだ・正しい）・肢の文・○× の札・解説・根拠
class _OptionNote extends StatelessWidget {
  const _OptionNote({super.key, required this.n, required this.text, required this.mine, required this.right, this.note});
  final int n;
  final String text;
  final bool mine;
  final bool right;
  final Map<String, dynamic>? note;

  @override
  Widget build(BuildContext context) {
    final truth = note?['truth'] as bool?;
    final explanation = (note?['explanation'] as String? ?? '').trim();
    final reference = (note?['reference'] as String? ?? '').trim();
    final tag = [if (mine) 'あなたの答え', if (right) '正解'].join('・');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 12),
      decoration: BoxDecoration(
        color: right ? Palette.successSoft : (mine ? Palette.dangerSoft : Palette.paper),
        border: Border.all(color: right ? Palette.success : (mine ? Palette.danger : Palette.line), width: right || mine ? 1.5 : 1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MarkOval(n: n, marked: mine, right: right, wrong: mine && !right, width: 36, height: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: const TextStyle(fontSize: 15, height: 1.7, color: Palette.ink)),
              ),
              if (truth != null) ...[
                const SizedBox(width: 8),
                Text(
                  truth ? '○' : '×',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.1, color: truth ? Palette.hanamaru : Palette.ink),
                ),
              ],
            ],
          ),
          if (tag.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 46),
              child: Text(
                tag,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: right ? Palette.success : Palette.danger),
              ),
            ),
          if (explanation.isNotEmpty) ...[const Divider(height: 18), RichBody(explanation, style: const TextStyle(fontSize: 14, height: 1.75, color: Palette.ink))],
          if (reference.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('根拠: $reference', style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
            ),
        ],
      ),
    );
  }
}

class _SubjectScore extends StatelessWidget {
  const _SubjectScore({required this.index, required this.label, required this.correct, required this.total, required this.weak});
  final int index;
  final String label;
  final int correct;
  final int total;
  final bool weak;

  @override
  Widget build(BuildContext context) {
    final rate = total == 0 ? 0.0 : correct / total;
    final color = rate < 0.6
        ? Palette.danger
        : rate < 0.7
        ? Palette.warning
        : Palette.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.ink),
                ),
              ),
              if (weak)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: Palette.dangerSoft, borderRadius: BorderRadius.circular(999)),
                  child: const Text(
                    'ここで伸びる',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Palette.danger),
                  ),
                ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$correct',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color),
                    ),
                    TextSpan(
                      text: ' / $total',
                      style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // 科目の棒は順に伸びる
          TweenAnimationBuilder<double>(
            tween: Tween(begin: still ? rate : 0, end: rate),
            duration: still ? Duration.zero : Duration(milliseconds: 600 + index * 120),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => ProgressBar(value: v, color: color, height: 8),
          ),
        ],
      ),
    );
  }
}
