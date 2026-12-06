import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 画面の中身の幅の上限。iPad で間取り図や札が横いっぱいに伸びて、
/// 点数やボタンが画面の外へ押し出されないようにする。
const double readableMaxWidth = 640;

/// [base] の左右に、画面が [maxWidth] より広い分の余白を足す。
EdgeInsets readablePadding(
  BuildContext context,
  EdgeInsets base, {
  double maxWidth = readableMaxWidth,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final extra = math.max(0.0, (width - maxWidth) / 2);
  return base.copyWith(left: base.left + extra, right: base.right + extra);
}
