import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

/// [boundaryKey] の RepaintBoundary を、明るい紙の地に余白を付けた PNG にする。
/// 角の透けた所が SNS で黒くならないよう、地を塗ってから重ねる。
Future<Uint8List?> captureBoundaryPng(
  GlobalKey boundaryKey, {
  double pixelRatio = 3,
  Color background = const Color(0xFFF1EEF5),
  double padding = 20,
}) async {
  final boundary =
      boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null || !boundary.hasSize) return null;
  return renderBoundaryPng(
    boundary,
    pixelRatio: pixelRatio,
    background: background,
    padding: padding,
  );
}

/// [captureBoundaryPng] の中身。ストア画像の撮影でも、共有と同じ画像を作るのに使う。
Future<Uint8List?> renderBoundaryPng(
  RenderRepaintBoundary boundary, {
  double pixelRatio = 3,
  Color background = const Color(0xFFF1EEF5),
  double padding = 20,
}) async {
  final inner = await boundary.toImage(pixelRatio: pixelRatio);
  final pad = padding * pixelRatio;
  final w = inner.width + pad * 2;
  final h = inner.height + pad * 2;
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = background)
    ..drawImage(inner, Offset(pad, pad), Paint());
  final image = await recorder.endRecording().toImage(w.round(), h.round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  inner.dispose();
  image.dispose();
  return data?.buffer.asUint8List();
}

/// 画像を共有シートで渡す（「画像を保存」もここから選べる）。
/// 保存・共有まで済んだら、レビュー依頼の「うまくいった 1 回」に数える。
Future<void> shareBoundaryImage({
  required BuildContext buttonContext,
  required GlobalKey boundaryKey,
  required String fileName,
  required String kind,
}) async {
  final box = buttonContext.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  final messenger = ScaffoldMessenger.maybeOf(buttonContext);
  final bytes = await captureBoundaryPng(boundaryKey);
  if (bytes == null) {
    messenger?.showSnackBar(
      const SnackBar(content: Text('画像を作れませんでした。もう一度お試しください')),
    );
    return;
  }
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(bytes, mimeType: 'image/png', name: '$fileName.png'),
      ],
      fileNameOverrides: ['$fileName.png'],
      sharePositionOrigin: origin,
    ),
  );
  if (result.status == ShareResultStatus.success) {
    AppInsights.logEvent('share_image', parameters: {'kind': kind});
    await ReviewPrompter.instance.recordWin();
  }
}
