import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// 全画面共通の背景。明るい紙の色を敷くだけ（色はカードに集める）。
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // スクロールする中身でも画面の下まで塗るため、常に画面いっぱいにする。
    return SizedBox.expand(
      child: ColoredBox(color: context.colors.background, child: child),
    );
  }
}
