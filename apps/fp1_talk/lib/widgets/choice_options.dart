import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'question_card.dart' show RedPenCircle;

/// 四答択一の4枚の札。押したらすぐ答え合わせ（onPick）。
/// 答え合わせが返ると、正解なら選んだ札の番号に赤ペンの丸が描かれ、不正解なら札が小さく揺れてから正しい番号に丸がつく（○×の札と同じ）。
/// 模擬試験では selected（選んだ番号）だけを示し、答え合わせはしない。
/// 問題が替わったら key を替えて作り直す（開いたときにもう答えてあれば、描き終えた丸から）
class ChoiceOptions extends StatefulWidget {
  const ChoiceOptions({super.key, required this.options, this.answer, this.chose, this.selected, this.notes = const [], this.onPick});

  final List<String> options;

  /// 正解の番号（1〜4）。答え合わせの前は null
  final int? answer;

  /// 答え合わせで選んだ番号
  final int? chose;

  /// 模擬試験で選んでいる番号（答え合わせはしない）
  final int? selected;

  /// 選択肢ごとの解説（答え合わせのあと札の下に）
  final List<String?> notes;
  final ValueChanged<int>? onPick;

  @override
  State<ChoiceOptions> createState() => _ChoiceOptionsState();
}

class _ChoiceOptionsState extends State<ChoiceOptions> with SingleTickerProviderStateMixin {
  late final AnimationController _pen;
  int _shakes = 0;

  @override
  void initState() {
    super.initState();
    _pen = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: widget.answer == null ? 0 : 1);
  }

  @override
  void didUpdateWidget(ChoiceOptions old) {
    super.didUpdateWidget(old);
    if (old.answer == null && widget.answer != null) _graded(widget.answer == widget.chose);
    if (widget.answer == null) _pen.value = 0;
  }

  void _graded(bool correct) {
    if (correct) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
      _shakes++;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _pen.value = 1;
    } else {
      // 不正解は揺れが収まってから正しい番号に丸
      Future<void>.delayed(Duration(milliseconds: correct ? 0 : 260), () {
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
    final graded = widget.answer != null;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, o) in widget.options.indexed) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _Option(
              key: Key('option-${i + 1}'),
              no: i + 1,
              text: o,
              state: !graded
                  ? (widget.selected == i + 1 ? _Opt.selected : _Opt.idle)
                  : widget.answer == i + 1
                      ? _Opt.right
                      : widget.chose == i + 1
                          ? _Opt.wrong
                          : _Opt.dim,
              mark: !graded
                  ? (widget.selected == i + 1 ? '選んだ答え' : null)
                  : widget.answer == i + 1
                      ? (widget.chose == i + 1 ? '正解・あなたの答え' : '正解')
                      : widget.chose == i + 1
                          ? 'あなたの答え'
                          : null,
              pen: _pen,
              onTap: graded || widget.onPick == null ? null : () => widget.onPick!(i + 1),
            ),
          ),
          if (graded && i < widget.notes.length && (widget.notes[i] ?? '').isNotEmpty)
            FadeSlideIn(
              index: i,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(46, 6, 4, 2),
                child: Text(widget.notes[i]!, style: const TextStyle(fontSize: 13.5, height: 1.65, color: Palette.ink)),
              ),
            ),
        ],
      ],
    );
    return ShakeX(trigger: _shakes, child: column);
  }
}

enum _Opt { idle, right, wrong, dim, selected }

class _Option extends StatelessWidget {
  const _Option({super.key, required this.no, required this.text, required this.state, required this.pen, this.mark, this.onTap});
  final int no;
  final String text;
  final _Opt state;
  final String? mark;
  final Animation<double> pen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, border) = switch (state) {
      _Opt.right => (Palette.successSoft, Palette.success),
      _Opt.selected => (Palette.primarySoft, Palette.primary),
      _ => (Palette.paper, Palette.lineStrong),
    };
    final card = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: state == _Opt.idle || state == _Opt.dim ? 1.5 : 2),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 40,
          height: 40,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: state == _Opt.selected ? Palette.primary : state == _Opt.dim ? Palette.fill : Palette.primarySoft,
              ),
              child: Text('$no', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: state == _Opt.selected ? Colors.white : state == _Opt.dim ? Palette.inkFaint : Palette.primaryStrong)),
            ),
            if (state == _Opt.right)
              Positioned.fill(
                child: AnimatedBuilder(animation: pen, builder: (_, _) => CustomPaint(painter: RedPenCircle(pen.value))),
              ),
            if (state == _Opt.wrong) const Positioned.fill(child: CustomPaint(painter: _RedSlash())),
          ]),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text, style: TextStyle(fontSize: 15, height: 1.65, color: state == _Opt.dim ? Palette.inkSoft : Palette.ink)),
              if (mark != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(mark!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: state == _Opt.right ? Palette.success : state == _Opt.selected ? Palette.primary : Palette.danger)),
                ),
            ]),
          ),
        ),
      ]),
    );
    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      label: '$no　$text${mark == null ? '' : '　$mark'}',
      excludeSemantics: true,
      child: onTap == null ? card : Pressable(onTap: onTap, haptic: false, child: card),
    );
  }
}

/// 選んでまちがえた番号の上の赤い斜線
class _RedSlash extends CustomPainter {
  const _RedSlash();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Palette.hanamaru
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(size.width * 0.22, size.height * 0.22), Offset(size.width * 0.78, size.height * 0.78), p);
    canvas.drawLine(Offset(size.width * 0.78, size.height * 0.22), Offset(size.width * 0.22, size.height * 0.78), p);
  }

  @override
  bool shouldRepaint(_RedSlash old) => false;
}
