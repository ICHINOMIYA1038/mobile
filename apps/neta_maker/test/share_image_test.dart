import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/ui/share_image.dart';

void main() {
  testWidgets('共有の画像は、カードの周りに紙の地の余白をつけた PNG になる', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          child: const SizedBox(
            width: 100,
            height: 140,
            child: ColoredBox(color: Color(0xFF5B1A2E)),
          ),
        ),
      ),
    );
    final bytes = await tester.runAsync(
      () => captureBoundaryPng(key, pixelRatio: 2, padding: 10),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final same = await tester.runAsync(
      () => renderBoundaryPng(boundary, pixelRatio: 2, padding: 10),
    );
    expect(bytes, isNotNull);
    expect(same, isNotNull);
    final image = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(bytes!);
      return (await codec.getNextFrame()).image;
    });
    // (100 + 10 × 2) × 2、(140 + 10 × 2) × 2
    expect(image!.width, 240);
    expect(image.height, 320);
  });
}
