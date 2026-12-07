import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 画面の中身の幅の上限。iPad で札やボタンが横いっぱいに伸びて間延びしないようにする。
const double readableMaxWidth = 640;

/// [base] の左右に、画面が [maxWidth] より広い分の余白を足す。
/// スクロールの範囲は画面いっぱいのまま、中身だけを中央の幅に収める。スマホ幅では何もしない。
EdgeInsets readablePadding(
  BuildContext context,
  EdgeInsets base, {
  double maxWidth = readableMaxWidth,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final extra = math.max(0.0, (width - maxWidth) / 2);
  return base.copyWith(left: base.left + extra, right: base.right + extra);
}

/// 子を [maxWidth] までの幅で中央に置く。padding で包めない中身（Column・下の固定ボタンなど）に使う。
/// 左右に余白を足すだけなので、受け取った制約（高さ・幅のきつさ）は変えない。スマホ幅では何もしない。
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({
    super.key,
    required this.child,
    this.maxWidth = readableMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final extra = constraints.hasBoundedWidth
          ? math.max(0.0, (constraints.maxWidth - maxWidth) / 2)
          : 0.0;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: extra),
        child: child,
      );
    },
  );
}
