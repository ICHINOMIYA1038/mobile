import 'package:flutter/material.dart';

/// iPad では、スマホの幅（[phoneWidth]）で組んだ中身を、受け取った幅いっぱいまで丸ごと拡大する。
/// 出題カード（quiz_screen の _ScaleUpOnTablet）と同じ考え方で、文字・キー・マスが同じ割合で大きくなる。
/// スマホでは何もしない。ReadableWidth の内側に置くと、640 幅まで拡大される。
class TabletZoom extends StatelessWidget {
  const TabletZoom({super.key, required this.child});

  final Widget child;

  /// この幅で組んでから拡大する
  static const phoneWidth = 400.0;

  /// 拡大の上限。出題カードと同じ
  static const maxScale = 1.6;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // iPad の短い辺は最小でも 744（mini）。iPhone は 440 まで。
    if (media.size.shortestSide < 700) return child;
    return LayoutBuilder(
      builder: (context, c) {
        if (!c.hasBoundedWidth || !c.hasBoundedHeight) return child;
        final scale = (c.maxWidth / phoneWidth).clamp(1.0, maxScale);
        if (scale == 1.0) return child;
        final w = c.maxWidth / scale;
        final h = c.maxHeight / scale;
        return SizedBox(
          width: c.maxWidth,
          height: c.maxHeight,
          child: FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: w,
              height: h,
              // 中から見た画面もスマホの大きさにする（readablePadding などが余白を足し直さないように）
              child: MediaQuery(
                data: media.copyWith(
                  size: Size(w, media.size.height / scale),
                  padding: media.padding / scale,
                  viewPadding: media.viewPadding / scale,
                  viewInsets: media.viewInsets / scale,
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
