import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// 結果の画面の下に並べるボタン（四角・太字）。
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary ? colors.accent : colors.surface,
          border: Border.all(
            color: primary ? colors.accent : colors.textPrimary,
            width: 2,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: primary ? colors.onAccent : colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
