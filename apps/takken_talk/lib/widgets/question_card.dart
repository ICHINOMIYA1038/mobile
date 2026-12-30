import 'dart:math' as math;

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/core.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'explain_steps.dart';
import 'report_sheet.dart';
import 'rich_text.dart';

/// ○×問題の用紙（サイトの QuestionCard.svelte と同じ形）。白い紙に罫線1本。
/// ○×は大きな2枚の札。答えた瞬間、正解なら選んだ札に赤ペンの丸が描かれ、不正解なら札が小さく揺れて正しい方に丸がつく。
/// 解説は段（結論・根拠・ひっかけ・覚え方・関連）に分けて出す。中身があるものだけ。
class QuestionCard extends StatefulWidget {
  const QuestionCard({
    super.key,
    required this.question,
    this.graded,
    this.onAnswer,
    this.disabled = false,
    this.showBookmark = true,
    this.showOrigin = true,
    this.shownOn = 'other',
    this.glossary = const [],
    this.onAskWhy,
    this.related,
    this.foldSteps = false,
  });

  final PublicQuestion question;
  final Graded? graded;
  final ValueChanged<bool>? onAnswer;
  final bool disabled;
  final bool showBookmark;

  /// 過去問の出典の行（過去問の画面は上に別に出すので false）
  final bool showOrigin;

  /// 報告に付ける出どころ（kakomon / learn / review / other）
  final String shownOn;
  final List<Term> glossary;

  /// まちがえたときの「なぜ？」。押すとすぐ AI に聞く（質問文を書かなくてよい）。null なら出さない
  final VoidCallback? onAskWhy;

  /// 解説の「関連」の段に置くもの（この論点を先生と学ぶ、など）。null なら段ごと出さない
  final Widget? related;

  /// 解説の段をたたんで出す。初回の会話で、すぐ下に続く先生の返事を画面の外へ押し出さないため
  final bool foldSteps;

  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> with SingleTickerProviderStateMixin {
  /// 赤ペンの丸を描く動き。開いたときにもう答えてあれば、描き終えた形から
  late final AnimationController _pen;
  int _shakes = 0;
  bool _unfolded = false;

  @override
  void initState() {
    super.initState();
    _pen = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: widget.graded == null ? 0 : 1);
  }

  @override
  void didUpdateWidget(QuestionCard old) {
    super.didUpdateWidget(old);
    final g = widget.graded;
    if (old.question.id != widget.question.id) {
      _pen.value = g == null ? 0 : 1;
      return;
    }
    if (old.graded == null && g != null) _answered(g);
    if (g == null) _pen.value = 0;
  }

  void _answered(Graded g) {
    if (g.correct) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
      _shakes++;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _pen.value = 1;
    } else {
      // 不正解は揺れが収まってから正しい方に丸
      Future<void>.delayed(Duration(milliseconds: g.correct ? 0 : 260), () {
        if (mounted) _pen.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    _pen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final question = widget.question;
    final g = widget.graded;
    final bookmarked = state.bookmarks.contains(question.id);
    return Container(
      decoration: BoxDecoration(
        color: Palette.paper,
        border: Border.all(color: Palette.lineStrong),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Palette.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    question.topic,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.primary),
                  ),
                ),
                Text('難易度 ${'★' * question.difficulty}', style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
                if (widget.showBookmark) ...[const SizedBox(width: 8), _BookmarkButton(on: bookmarked, onTap: () => state.toggleBookmark(question.id, !bookmarked))],
              ],
            ),
          ),
          if (widget.showOrigin && question.origin != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text.rich(
                TextSpan(
                  children: [
                    const WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Tag('過去問')),
                    TextSpan(text: ' ${question.origin}'),
                    const TextSpan(
                      text: ' の論点（文は作り直し）',
                      style: TextStyle(color: Palette.inkFaint),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
              ),
            ),
          const SizedBox(height: 8),
          Text(question.statement, style: const TextStyle(fontSize: 16, height: 1.75, color: Palette.ink)),
          const SizedBox(height: 14),
          if (g == null)
            Row(
              children: [
                Expanded(
                  child: _OxButton(mark: '○', label: '正しい', onTap: widget.disabled ? null : () => widget.onAnswer?.call(true)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _OxButton(mark: '×', label: '誤り', onTap: widget.disabled ? null : () => widget.onAnswer?.call(false)),
                ),
              ],
            )
          else ...[
            ShakeX(
              trigger: _shakes,
              child: Row(
                children: [
                  Expanded(
                    child: _OxAnswered(mark: '○', chosen: g.answer, right: g.rightAnswer, pen: _pen),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _OxAnswered(mark: '×', chosen: !g.answer, right: !g.rightAnswer, pen: _pen),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (widget.foldSteps && !_unfolded)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      g.correct ? '正解' : '不正解　答えは ${g.rightAnswer ? '○' : '×'}',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: g.correct ? Palette.success : Palette.hanamaru),
                    ),
                  ),
                  TextButton(onPressed: () => setState(() => _unfolded = true), child: const Text('解説を開く')),
                ],
              )
            else
              _Steps(graded: g, glossary: widget.glossary, related: widget.related),
            if (!g.correct && widget.onAskWhy != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(key: const ValueKey('ask_why'), onPressed: widget.onAskWhy, icon: const Icon(Icons.forum_outlined, size: 20), label: Text('なぜ「${g.rightAnswer ? '○' : '×'}」なの？')),
            ],
          ],
          if (!widget.foldSteps || _unfolded)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => showQuestionReport(context, questionId: question.id, myAnswer: g?.answer, shownOn: widget.shownOn),
                style: TextButton.styleFrom(
                  foregroundColor: Palette.inkFaint,
                  textStyle: const TextStyle(fontSize: 13, decoration: TextDecoration.underline),
                ),
                child: const Text('この問題を報告'),
              ),
            ),
        ],
      ),
    );
  }
}

/// 答える前の○×の札（大きく、押すと縮む）
class _OxButton extends StatelessWidget {
  const _OxButton({required this.mark, required this.label, this.onTap});
  final String mark;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Pressable(
        onTap: onTap,
        haptic: false,
        child: Container(
          height: 76,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Palette.paper,
            border: Border.all(color: Palette.lineStrong, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: mark,
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1),
                ),
                TextSpan(
                  text: ' $label',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                ),
              ],
            ),
            style: const TextStyle(color: Palette.ink),
          ),
        ),
      ),
    ),
  );
}

/// 答えたあとの札。正しい方に赤ペンの丸。選んだ方がまちがいなら、赤い斜線
class _OxAnswered extends StatelessWidget {
  const _OxAnswered({required this.mark, required this.chosen, required this.right, required this.pen});
  final String mark;
  final bool chosen;
  final bool right;
  final Animation<double> pen;

  @override
  Widget build(BuildContext context) {
    final wrongPick = chosen && !right;
    return Semantics(
      label: '$mark${right ? '　正解' : ''}${chosen ? '　あなたの答え' : ''}',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            // 中身の幅に縮まないように、札の幅いっぱいに広げる
            width: double.infinity,
            height: 60,
            decoration: BoxDecoration(
              color: right ? Palette.successSoft : Palette.paper,
              border: Border.all(color: right ? Palette.success : Palette.line, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  mark,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1, color: right || chosen ? Palette.ink : Palette.inkFaint),
                ),
                if (right)
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: pen,
                      builder: (_, _) => CustomPaint(painter: RedPenCircle(pen.value)),
                    ),
                  ),
                if (wrongPick)
                  const Positioned(
                    right: 14,
                    child: CustomPaint(size: Size(26, 26), painter: _RedSlash()),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(chosen ? 'あなたの答え' : '', style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
        ],
      ),
    );
  }
}

/// 赤ペンの丸。progress 0→1 で書き出しから一周と少し、手で描いたように少し傾けて
class RedPenCircle extends CustomPainter {
  RedPenCircle(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2 - 4;
    final path = Path();
    const turns = 1.12;
    const steps = 64;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final a = -math.pi * 0.62 + t * turns * 2 * math.pi;
      // 終わりに向かって少し外へ膨らむ（描き終わりが書き出しと重ならない）
      final rr = r * (0.96 + 0.08 * t);
      final p = c + Offset(math.cos(a) * rr * 1.04, math.sin(a) * rr * 0.98);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    final metric = path.computeMetrics().first;
    final paint = Paint()
      ..color = Palette.hanamaru
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(metric.extractPath(0, metric.length * progress.clamp(0, 1)), paint);
  }

  @override
  bool shouldRepaint(RedPenCircle old) => old.progress != progress;
}

class _RedSlash extends CustomPainter {
  const _RedSlash();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Palette.hanamaru
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(4, 4), Offset(size.width - 4, size.height - 4), p);
    canvas.drawLine(Offset(size.width - 4, 4), Offset(4, size.height - 4), p);
  }

  @override
  bool shouldRepaint(_RedSlash old) => false;
}

/// 解説の段。左に段の名前、右に中身。中身の無い段は出さない
class _Steps extends StatelessWidget {
  const _Steps({required this.graded, required this.glossary, this.related});
  final Graded graded;
  final List<Term> glossary;
  final Widget? related;

  @override
  Widget build(BuildContext context) {
    final s = ExplainSteps.of(graded);
    const body = TextStyle(fontSize: 15, height: 1.75, color: Palette.ink);
    final ok = graded.correct;
    final right = graded.rightAnswer ? '○' : '×';
    final rows = <(String, Widget)>[
      (
        '結論',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: ok ? '正解' : '不正解',
                    style: TextStyle(fontWeight: FontWeight.w700, color: ok ? Palette.success : Palette.danger),
                  ),
                  const TextSpan(text: '　答えは '),
                  TextSpan(
                    text: right,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.hanamaru),
                  ),
                  if (s.verdict.isNotEmpty) TextSpan(text: '（${s.verdict}）'),
                ],
              ),
              style: body,
            ),
            if (s.conclusion.isNotEmpty) RichBody(s.conclusion, glossary: glossary, style: body),
          ],
        ),
      ),
      if (s.basis != null) ('根拠', Text(s.basis!, style: const TextStyle(fontSize: 14, height: 1.7, color: Palette.inkSoft))),
      if (s.trap != null) ('ひっかけ', RichBody(s.trap!, glossary: glossary, style: body)),
      if (s.memo != null) ('覚え方', RichBody(s.memo!, glossary: glossary, style: body)),
      if (related != null) ('関連', related!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (label, child)) in rows.indexed)
          FadeSlideIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        label,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                      ),
                    ),
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _BookmarkButton extends StatelessWidget {
  const _BookmarkButton({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: on,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: on ? Palette.warningSoft : Palette.paper,
          border: Border.all(color: on ? Palette.warning : Palette.lineStrong),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(on ? '★ 復習に入れた' : '☆ あとで復習', style: TextStyle(fontSize: 13, color: on ? Palette.warning : Palette.inkSoft)),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7),
    decoration: BoxDecoration(color: Palette.primarySoft, borderRadius: BorderRadius.circular(4)),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.primaryStrong),
    ),
  );
}
