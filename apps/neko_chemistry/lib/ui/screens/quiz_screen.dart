import 'dart:math' as math;

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/progress_repository.dart';
import '../../logic/quiz_controller.dart';
import '../theme.dart';
import '../widgets/cat_mascot.dart';
import 'result_screen.dart';

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.controller});

  final QuizController controller;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static const _baseCardSize = Size(300, 400);

  /// 文字を大きくする設定では、選択肢がカードの下に隠れないようカードを縦に伸ばす
  /// （画面全体は縦に送れる）。
  Size _cardSize(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(
      1.0,
      1.6,
    );
    // 文字の高さだけでなく折り返しの行も増えるので、倍率より多めに伸ばす。
    return Size(_baseCardSize.width, _baseCardSize.height + (scale - 1) * 640);
  }

  static const trackPad = 24.0;
  static const _buttonGap = 12.0;
  static const _nextButtonAreaHeight = 72.0;

  final _progressRepository = ProgressRepository();
  CatAccessory _accessory = CatAccessory.none;
  int _wrongCount = 0;
  bool? _lastResult;

  /// 画面全体の縦の送り。文字が大きいと「つぎへ」が画面の下に出るので、答えたら見える所まで送る。
  final _page = ScrollController();

  void _onAnswered() {
    final c = widget.controller;
    final r = c.isCurrentCorrect;
    if (r == null || r == _lastResult) return;
    _lastResult = r;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_page.hasClients) return;
      final end = _page.position.maxScrollExtent;
      if (end <= _page.offset) return;
      // 送る量は「つぎへ」の分だけなので、動かさずに合わせる。
      _page.jumpTo(end);
    });
    if (r) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.heavyImpact();
      _wrongCount++;
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.init();
    widget.controller.addListener(_watch);
    _loadAccessory();
  }

  void _watch() {
    final c = widget.controller;
    if (!c.isLoaded || c.isFinished) return;
    if (!c.isAnswered) {
      if (_lastResult != null && _page.hasClients) _page.jumpTo(0);
      _lastResult = null;
    } else {
      _onAnswered();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_watch);
    _page.dispose();
    super.dispose();
  }

  Future<void> _loadAccessory() async {
    final id = await _progressRepository.loadSelectedAccessory();
    if (!mounted) return;
    setState(() => _accessory = CatAccessory.fromId(id));
  }

  Future<void> _confirmLeave() async {
    final c = widget.controller;
    // 1問も解いていない、または終了済みならそのまま戻る。
    if (!c.isLoaded || c.isFinished || (c.currentIndex == 0 && !c.isAnswered)) {
      Navigator.of(context).pop();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('クイズをやめますか?'),
        content: const Text('ここまでの回答は記録されています。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('やめる'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('続ける'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // 戻るボタン・画面端スワイプの両方を確認ダイアログに通す。
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.controller.isDaily ? '今日の分' : '猫と学ぶ高校化学'),
        ),
        body: AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) {
            final c = widget.controller;
            if (!c.isLoaded) {
              return const Center(child: CircularProgressIndicator());
            }
            if (c.isFinished) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    settings: const RouteSettings(name: 'result'),
                    builder: (_) =>
                        ResultScreen(controller: c, accessory: _accessory),
                  ),
                );
              });
              return const SizedBox.shrink();
            }

            final q = c.currentQuestion;
            final cardSize = _cardSize(context);
            final trackSize = Size(
              cardSize.width + trackPad * 2,
              cardSize.height + trackPad * 2,
            );

            return SafeArea(
              child: ReadableWidth(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            c.isDaily
                                ? '${c.dailyDoneBefore + c.currentIndex + 1} / ${c.dailyTotal}'
                                : '第${c.currentIndex + 1}問 / ${c.totalCount}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          Text(
                            'スコア: ${c.score}',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      // 画面が低い端末では収まりきらないことがあるため、その場合はスクロールで逃がす。
                      child: SingleChildScrollView(
                        controller: _page,
                        child: Center(
                          widthFactor: 1,
                          child: _ScaleUpOnTablet(
                            size: Size(
                              trackSize.width,
                              trackSize.height +
                                  _buttonGap +
                                  _nextButtonAreaHeight,
                            ),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned(
                                  left: trackPad,
                                  top: trackPad,
                                  child: ShakeX(
                                    trigger: _wrongCount,
                                    child: _QuizCard(
                                      size: cardSize,
                                      unit: q.unit,
                                      question: q.question,
                                      choices: q.choices,
                                      selectedIndex: c.selectedIndex,
                                      answerIndex: q.answerIndex,
                                      explanation: q.explanation,
                                      onSelect: c.selectAnswer,
                                      isBookmarked: c.isCurrentBookmarked,
                                      onToggleBookmark: c.toggleBookmark,
                                    ),
                                  ),
                                ),
                                if (c.isCurrentCorrect == true)
                                  Positioned(
                                    right: trackPad - 14,
                                    top: trackPad - 22,
                                    child: PopIn(
                                      key: ValueKey('ok_${c.currentIndex}'),
                                      child: const _CorrectStamp(),
                                    ),
                                  ),
                                // カードの外(固定領域)に置くことで、解説文の長さに高さが左右されない。
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  top: trackSize.height + _buttonGap,
                                  height: _nextButtonAreaHeight,
                                  child: Center(
                                    child: c.isAnswered
                                        ? ElevatedButton(
                                            onPressed: c.nextQuestion,
                                            child: const Text('つぎへ'),
                                          )
                                        : null,
                                  ),
                                ),
                                // 猫はボタンに抱きつくため、一番上(最後)に描いてボタンに隠れないようにする。
                                CatMascot(
                                  trackSize: trackSize,
                                  waiting: c.isAnswered,
                                  accessory: _accessory,
                                  correct: c.isCurrentCorrect,
                                ),
                              ],
                            ),
                          ),
                        ),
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
  }
}

class _QuizCard extends StatefulWidget {
  const _QuizCard({
    required this.size,
    required this.unit,
    required this.question,
    required this.choices,
    required this.selectedIndex,
    required this.answerIndex,
    required this.explanation,
    required this.onSelect,
    required this.isBookmarked,
    required this.onToggleBookmark,
  });

  final Size size;
  final String unit;
  final String question;
  final List<String> choices;
  final int? selectedIndex;
  final int answerIndex;
  final String explanation;
  final ValueChanged<int> onSelect;
  final bool isBookmarked;
  final VoidCallback onToggleBookmark;

  @override
  State<_QuizCard> createState() => _QuizCardState();
}

class _QuizCardState extends State<_QuizCard> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _QuizCard old) {
    super.didUpdateWidget(old);
    if (old.question != widget.question) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } else if (old.selectedIndex == null && widget.selectedIndex != null) {
      // 答えたら、カードの下に出る解説が隠れないよう下まで送る。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final end = _scroll.position.maxScrollExtent;
        if (end <= 0) return;
        if (MediaQuery.disableAnimationsOf(context)) {
          _scroll.jumpTo(end);
        } else {
          _scroll.animateTo(
            end,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final answered = widget.selectedIndex != null;

    return Container(
      width: widget.size.width,
      height: widget.size.height,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.of(context).cardBackground,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Scrollbar(
        controller: _scroll,
        child: SingleChildScrollView(
          controller: _scroll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: labMint.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      widget.unit,
                      style: const TextStyle(
                        color: labMint,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('bookmark_button'),
                    onPressed: widget.onToggleBookmark,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      widget.isBookmarked ? Icons.star : Icons.star_border,
                      color: widget.isBookmarked
                          ? nekoOrange
                          : AppColors.of(
                              context,
                            ).textPrimary.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.question,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              ...List.generate(widget.choices.length, (i) {
                return Padding(
                  key: ValueKey('choice_$i'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ChoiceButton(
                    label: widget.choices[i],
                    state: !answered
                        ? _ChoiceState.idle
                        : i == widget.answerIndex
                        ? _ChoiceState.correct
                        : i == widget.selectedIndex
                        ? _ChoiceState.wrong
                        : _ChoiceState.disabled,
                    onTap: () => widget.onSelect(i),
                  ),
                );
              }),
              if (answered) ...[
                const SizedBox(height: 4),
                Text(
                  widget.explanation,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _ChoiceState { idle, correct, wrong, disabled }

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _ChoiceState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Color bg;
    Color fg = colors.textPrimary;
    Color border;
    switch (state) {
      case _ChoiceState.idle:
        bg = colors.pageBackground;
        border = nekoOrange.withValues(alpha: 0.3);
        break;
      case _ChoiceState.correct:
        bg = labMint.withValues(alpha: 0.18);
        border = labMint;
        break;
      case _ChoiceState.wrong:
        bg = Colors.red.withValues(alpha: 0.12);
        border = Colors.red;
        break;
      case _ChoiceState.disabled:
        bg = Colors.grey.withValues(alpha: 0.08);
        border = Colors.transparent;
        fg = colors.textPrimary.withValues(alpha: 0.4);
        break;
    }

    // 正誤を色だけで伝えない(色覚・VoiceOver対応)。
    final IconData? icon = switch (state) {
      _ChoiceState.correct => Icons.check_circle_rounded,
      _ChoiceState.wrong => Icons.cancel_rounded,
      _ => null,
    };
    final semanticLabel = switch (state) {
      _ChoiceState.correct => '正解: $label',
      _ChoiceState.wrong => '不正解: $label',
      _ => label,
    };
    return Semantics(
      button: state == _ChoiceState.idle,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: state == _ChoiceState.idle ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: 1.4),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(color: fg)),
              ),
              if (icon != null) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 18, color: border),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 正解のときに押す朱の丸。
class _CorrectStamp extends StatelessWidget {
  const _CorrectStamp();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Transform.rotate(
        angle: 0.18,
        child: Container(
          width: 66,
          height: 66,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.85),
            border: Border.all(color: const Color(0xFFD9433B), width: 3.5),
          ),
          child: const Text(
            '正解',
            style: TextStyle(
              color: Color(0xFFD9433B),
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
        ),
      ),
    );
  }
}

/// iPad では、スマホの大きさのカードが広い画面の中で小さく浮くので、
/// 読みやすい幅（640）まで猫ごと拡大する。スマホではそのまま。
class _ScaleUpOnTablet extends StatelessWidget {
  const _ScaleUpOnTablet({required this.size, required this.child});

  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final scale = screen.shortestSide < 700
        ? 1.0
        : (math.min(screen.width, 640.0) / size.width).clamp(1.0, 1.6);
    final inner = SizedBox(
      width: size.width,
      height: size.height,
      child: child,
    );
    if (scale == 1.0) return inner;
    return SizedBox(
      width: size.width * scale,
      height: size.height * scale,
      child: FittedBox(child: inner),
    );
  }
}
