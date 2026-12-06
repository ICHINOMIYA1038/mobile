import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

/// 大きな主ボタン。押すと縮んで弾む（app_polish の Pressable）。
class NekoButton extends StatelessWidget {
  const NekoButton({
    super.key,
    required this.label,
    required this.onTap,
    this.color = nekoOrange,
    this.busy = false,
    this.height = 58,
  });

  final String label;
  final VoidCallback? onTap;
  final Color color;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: enabled ? onTap : null,
        child: Container(
          height: height,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: enabled ? color : color.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(18),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
    );
  }
}
