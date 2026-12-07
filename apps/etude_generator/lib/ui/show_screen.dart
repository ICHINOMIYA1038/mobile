import 'dart:async';

import 'package:app_polish/app_polish.dart';
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../main.dart' show ReflectionScreen;
import '../models/etude_prompt.dart';
import 'navigation.dart';
import 'widgets/tape.dart';

/// 公演モード。客席に向けて置く画面なので、文字を大きくし、広告は出さない。
/// 幕が開くと時間が動き、時間になると幕が閉じる。
class ShowScreen extends StatefulWidget {
  const ShowScreen({super.key, required this.prompt, this.onFinished});
  final EtudePrompt prompt;

  /// 進行表から来たときだけ渡す。済ませた印をつける。
  final VoidCallback? onFinished;

  @override
  State<ShowScreen> createState() => _ShowScreenState();
}

enum _Phase { closed, running, paused, ended }

class _ShowScreenState extends State<ShowScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _curtain = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  Timer? _timer;
  _Phase _phase = _Phase.closed;
  late int _secondsLeft = widget.prompt.durationMinutes * 60;
  DateTime? _endsAt;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curtain.dispose();
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _moveCurtain({required bool open}) {
    if (_reduceMotion) {
      _curtain.value = open ? 1 : 0;
    } else if (open) {
      _curtain.forward();
    } else {
      _curtain.reverse();
    }
  }

  void _start() {
    HapticFeedback.mediumImpact();
    _moveCurtain(open: true);
    setState(() {
      _phase = _Phase.running;
      _endsAt = clock.now().add(Duration(seconds: _secondsLeft));
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _phase != _Phase.running) return;
    final remaining = _endsAt!.difference(clock.now()).inSeconds;
    if (remaining <= 0) {
      _timer?.cancel();
      HapticFeedback.heavyImpact();
      _moveCurtain(open: false);
      setState(() {
        _secondsLeft = 0;
        _phase = _Phase.ended;
      });
    } else if (remaining != _secondsLeft) {
      setState(() => _secondsLeft = remaining);
    }
  }

  void _togglePause() {
    setState(() {
      if (_phase == _Phase.running) {
        _secondsLeft = _endsAt!
            .difference(clock.now())
            .inSeconds
            .clamp(0, 1 << 30);
        _phase = _Phase.paused;
      } else {
        _endsAt = clock.now().add(Duration(seconds: _secondsLeft));
        _phase = _Phase.running;
      }
    });
  }

  /// 演じている途中で抜けるときだけ確かめる。
  Future<bool> _confirm({required String title, required String ok}) async {
    final answer = await showDialog<bool>(
      context: context,
      routeSettings: const RouteSettings(name: 'show_leave_confirm'),
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('続ける'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return mounted && answer == true;
  }

  Future<void> _close() async {
    final playing = _phase == _Phase.running || _phase == _Phase.paused;
    if (playing && !await _confirm(title: '公演をやめますか？', ok: 'やめる')) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _requestNext() async {
    if (_phase != _Phase.ended) {
      final title = widget.onFinished != null
          ? 'この組を済にして次へ進みますか？'
          : '公演をやめますか？';
      final ok = widget.onFinished != null ? '済にする' : 'やめる';
      if (!await _confirm(title: title, ok: ok)) return;
    }
    if (mounted) _next();
  }

  void _next() {
    _timer?.cancel();
    final onFinished = widget.onFinished;
    if (onFinished != null) {
      finishPlanItem(context, onFinished);
    } else {
      popToStart(context);
    }
  }

  void _reveal() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'reflection'),
        builder: (_) => ReflectionScreen(
          prompt: widget.prompt,
          onFinished: widget.onFinished,
        ),
      ),
    );
  }

  String get _clockLabel {
    final m = _secondsLeft ~/ 60;
    final s = _secondsLeft % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tapes = [widget.prompt.constraint, ...widget.prompt.ties];
    final (String label, VoidCallback action) = switch (_phase) {
      _Phase.closed => ('幕を開けてスタート', _start),
      _Phase.running => ('一時停止', _togglePause),
      _Phase.paused => ('再開', _togglePause),
      _Phase.ended => ('種明かし', _reveal),
    };
    return PopScope(
      canPop: _phase == _Phase.closed,
      child: Scaffold(
        backgroundColor: const Color(0xFF6A1120),
        body: CustomPaint(
          painter: const _CurtainPainter(edgeShadow: false),
          child: SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: '閉じる',
                    onPressed: _close,
                    color: Colors.white70,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Column(
                          children: [
                            // 客席から縛りまで一度に見えるよう、入りきらない
                            // ときは送らせずに札ごと縮める（小さい画面・大きい文字）。
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: LayoutBuilder(
                                  builder: (context, c) {
                                    Widget board = _Board(
                                      title: widget.prompt.title,
                                      tapes: tapes,
                                    );
                                    // 低い画面では文字の拡大を止めてから縮める
                                    // （札ごと縮めると幅も細くなり、1 行が数文字になる）。
                                    if (c.maxHeight < 520) {
                                      board = MediaQuery.withClampedTextScaling(
                                        maxScaleFactor: 1,
                                        child: board,
                                      );
                                    }
                                    return Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: SizedBox(
                                          width: c.maxWidth,
                                          child: board,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _clockLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 84,
                                  height: 1,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(child: _Curtains(_curtain)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 10,
                        child: Pressable(
                          onTap: _requestNext,
                          child: _ShowButton(label: '次の組', filled: false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 16,
                        child: Pressable(
                          onTap: action,
                          child: _ShowButton(label: label, filled: true),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.title, required this.tapes});
  final String title;
  final List<String> tapes;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
    decoration: const BoxDecoration(
      color: Color(0xFFFBFAF5),
      boxShadow: [BoxShadow(color: Color(0x33000000), offset: Offset(0, 10))],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'お題',
          style: TextStyle(
            color: Color(0xFF746D68),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF1F1D1A),
            fontSize: 38,
            height: 1.3,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 14),
        for (final (i, tie) in tapes.indexed) ...[
          Tape(text: tie, index: i, fontSize: 18),
          const SizedBox(height: 8),
        ],
      ],
    ),
  );
}

class _ShowButton extends StatelessWidget {
  const _ShowButton({required this.label, required this.filled});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: filled ? const Color(0xFFFBFAF5) : Colors.transparent,
      border: Border.all(color: const Color(0xFFFBFAF5), width: 2),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: filled ? const Color(0xFF7D1626) : const Color(0xFFFBFAF5),
          fontSize: 17,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
  );
}

/// 左右から閉じる幕。value 0 で閉じ、1 で開く。
class _Curtains extends StatelessWidget {
  const _Curtains(this.animation);
  final Animation<double> animation;

  static const _curve = Cubic(.7, 0, .2, 1);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final t = _curve.transform(animation.value);
      return LayoutBuilder(
        builder: (context, c) {
          final half = c.maxWidth * .505;
          return Stack(
            children: [
              Positioned(
                left: -half * 1.02 * t,
                top: 0,
                bottom: 0,
                width: half,
                child: const CustomPaint(
                  painter: _CurtainPainter(edgeShadow: true, rightEdge: true),
                ),
              ),
              Positioned(
                right: -half * 1.02 * t,
                top: 0,
                bottom: 0,
                width: half,
                child: const CustomPaint(
                  painter: _CurtainPainter(edgeShadow: true, rightEdge: false),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// 緞帳のひだ（縦の縞）。
class _CurtainPainter extends CustomPainter {
  const _CurtainPainter({required this.edgeShadow, this.rightEdge = true});
  final bool edgeShadow;
  final bool rightEdge;

  static const _bands = [
    (22.0, Color(0xFF7D1626)),
    (12.0, Color(0xFF6A1120)),
    (16.0, Color(0xFF8A1C2C)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    var x = 0.0;
    var i = 0;
    while (x < size.width) {
      final (w, color) = _bands[i % _bands.length];
      paint.color = color;
      canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      x += w;
      i++;
    }
    if (!edgeShadow) return;
    // 合わせ目に影を落として、幕が 2 枚あることを見せる。
    final edge = Rect.fromLTWH(
      rightEdge ? size.width - 28 : 0,
      0,
      28,
      size.height,
    );
    canvas.drawRect(
      edge,
      Paint()
        ..shader = LinearGradient(
          begin: rightEdge ? Alignment.centerLeft : Alignment.centerRight,
          end: rightEdge ? Alignment.centerRight : Alignment.centerLeft,
          colors: const [Color(0x00000000), Color(0x66000000)],
        ).createShader(edge),
    );
  }

  @override
  bool shouldRepaint(covariant _CurtainPainter oldDelegate) =>
      oldDelegate.edgeShadow != edgeShadow ||
      oldDelegate.rightEdge != rightEdge;
}
