import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../data/prompt_generator.dart';
import '../data/purchase_repository.dart';
import '../data/ties.dart';
import '../main.dart' show RoleDrawScreen;
import '../models/etude_prompt.dart';
import '../theme/app_colors.dart';
import 'remove_ads_sheet.dart';
import 'widgets/block_button.dart';
import 'widgets/tape.dart';

/// お題を 3 行に縮めて見せ、縛りをテープで 1 枚ずつ重ねる画面。
class TieScreen extends StatefulWidget {
  const TieScreen({
    super.key,
    this.prompt,
    this.players = 3,
    this.genre = '日常',
    this.minutes = 5,
    this.onFinished,
    this.onPromptChanged,
  });

  /// 引いてあるお題。null なら [players]・[genre]・[minutes] で引く。
  final EtudePrompt? prompt;
  final int players;
  final String genre;
  final int minutes;

  /// 進行表から来たときだけ渡す。演じ終えたら呼ぶ。
  final VoidCallback? onFinished;

  /// 引き直したお題を進行表に覚えさせる。
  final ValueChanged<EtudePrompt>? onPromptChanged;

  @override
  State<TieScreen> createState() => _TieScreenState();
}

class _TieScreenState extends State<TieScreen> {
  final _generator = PromptGenerator();
  late EtudePrompt _prompt = widget.prompt ?? _draw();
  late final List<String> _ties = [...?widget.prompt?.ties];
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    // 画面を積んでいる最中に進行表の setState を呼ばないよう、1 フレーム待つ。
    if (widget.prompt == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onPromptChanged?.call(_prompt),
      );
    }
  }

  EtudePrompt _draw() => _generator.generate(
    players: widget.players,
    genre: widget.genre,
    durationMinutes: widget.minutes,
  );

  /// 進行表に、いまのお題と貼った縛りを覚えさせる（戻って開き直しても残す）。
  void _remember() => widget.onPromptChanged?.call(_prompt.withTies(_ties));

  void _redraw() {
    setState(() {
      _prompt = _generator.generate(
        players: _prompt.players,
        genre: _prompt.genre,
        durationMinutes: _prompt.durationMinutes,
      );
      _expanded = false;
    });
    _remember();
  }

  void _addTie() {
    if (_ties.length >= maxTies) return;
    final advanced = PurchaseScope.advancedUnlocked(context);
    setState(() {
      _ties.add(
        drawTie(
          current: [_prompt.constraint, ..._ties],
          includeAdvanced: advanced,
        ),
      );
    });
    _remember();
    AppInsights.logEvent('tie_add', parameters: {'count': _ties.length});
  }

  void _deal() {
    final prompt = _prompt.withTies(_ties);
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'role_draw'),
        builder: (_) =>
            RoleDrawScreen(prompt: prompt, onFinished: widget.onFinished),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final advanced = PurchaseScope.advancedUnlocked(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.background,
        title: const Text(
          'お題と縛り',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: readablePadding(
                  context,
                  const EdgeInsets.fromLTRB(22, 12, 22, 24),
                ),
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    child: _PromptCard(
                      key: ValueKey(_prompt.id),
                      prompt: _prompt,
                      expanded: _expanded,
                      onTap: () => setState(() => _expanded = !_expanded),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Tape(text: _prompt.constraint, index: 0),
                  for (final (i, tie) in _ties.indexed) ...[
                    const SizedBox(height: 10),
                    FlyInTape(
                      key: ValueKey(tie),
                      child: Semantics(
                        button: true,
                        label: '$tie（タップで外す）',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _ties.removeAt(i));
                            _remember();
                          },
                          child: Tape(text: tie, index: i + 1),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (_ties.length < maxTies)
                    Pressable(
                      onTap: _addTie,
                      child: _DashedBox(
                        child: Text(
                          '＋ 縛りをもう 1 枚',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (!advanced) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => showRemoveAdsSheet(context),
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: Text('上級の縛り ${advancedTies.length} 枚'),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: readablePadding(
                context,
                const EdgeInsets.fromLTRB(22, 0, 22, 16),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 10,
                    child: Pressable(
                      onTap: _redraw,
                      child: BlockButton(label: '引き直す', filled: false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 16,
                    child: Pressable(
                      onTap: _deal,
                      child: BlockButton(label: '役を配る', filled: true),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PromptCard extends StatelessWidget {
  const _PromptCard({
    super.key,
    required this.prompt,
    required this.expanded,
    required this.onTap,
  });
  final EtudePrompt prompt;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = expanded ? null : 2;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Text(
              label,
              style: TextStyle(color: colors.textMuted, fontSize: 14.5),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: lines,
              overflow: expanded ? null : TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14.5,
                height: 1.55,
              ),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.textPrimary, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${prompt.genre}・${prompt.players}人・${prompt.durationMinutes}分',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              prompt.title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 23,
                height: 1.35,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            row('状況', prompt.situation),
            row('関係', prompt.relationship),
          ],
        ),
      ),
    );
  }
}

class _DashedBox extends StatelessWidget {
  const _DashedBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashPainter(context.colors.borderStrong),
    child: Container(height: 48, alignment: Alignment.center, child: child),
  );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final path = Path()..addRect(Offset.zero & size);
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) =>
      oldDelegate.color != color;
}
