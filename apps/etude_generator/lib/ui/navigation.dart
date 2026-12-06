import 'package:flutter/material.dart';

/// お題を引く画面（あれば）か、最初の画面（進行表）まで戻る。
void popToStart(BuildContext context) => Navigator.of(
  context,
).popUntil((route) => route.settings.name == 'generator' || route.isFirst);

/// 進行表の 1 行を済ませて、進行表まで戻る。
void finishPlanItem(BuildContext context, VoidCallback onFinished) {
  onFinished();
  Navigator.of(context).popUntil((route) => route.isFirst);
}
