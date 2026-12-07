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
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: filled ? stageRed : Colors.transparent,
        border: Border.all(
          color: filled ? stageRed : colors.textPrimary,
          width: 2,
        ),
      ),
      // 長い行の名前や大きい文字でも 2 行に割れて切れないよう、1 行のまま縮める。
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: filled ? Colors.white : colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}
