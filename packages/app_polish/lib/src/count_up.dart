import 'package:flutter/material.dart';

/// int の値が変わると、前の値から新しい値まで数字が数え上がるテキスト。
class CountUp extends StatefulWidget {
  const CountUp({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 700),
    this.format,
    this.textAlign,
  });

  final int value;
  final TextStyle? style;
  final Duration duration;

  /// 表示の整形（例: `(v) => '$v 問'`）。null なら数字だけ。
  final String Function(int value)? format;
  final TextAlign? textAlign;

  @override
  State<CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<CountUp> {
  late int _from = widget.value;

  @override
  void didUpdateWidget(CountUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _from = oldWidget.value;
  }

  String _text(int v) => widget.format?.call(v) ?? '$v';

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(
        _text(widget.value),
        style: widget.style,
        textAlign: widget.textAlign,
      );
    }
    return TweenAnimationBuilder<double>(
      // 値ごとに作り直し、常に前の値から数え始める。
      key: ValueKey(widget.value),
      tween: Tween(begin: _from.toDouble(), end: widget.value.toDouble()),
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        _text(v.round()),
        style: widget.style,
        textAlign: widget.textAlign,
      ),
    );
  }
}
