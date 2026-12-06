import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// 四角いボタン（進行表・縛りの画面で使う）。
class BlockButton extends StatelessWidget {
  const BlockButton({super.key, required this.label, required this.filled});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? stageRed : Colors.transparent,
        border: Border.all(
          color: filled ? stageRed : colors.textPrimary,
          width: 2,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: filled ? Colors.white : colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
