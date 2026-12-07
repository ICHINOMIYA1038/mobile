import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/widgets.dart'
    show BuildContext, Offset, Rect, RenderBox;

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/inspection.dart';
import 'floor_plan.dart';
import 'inspection_scorer.dart';

/// 共有ボタンの位置(iPad のポップオーバー用)。ボタンの context を渡す。
/// 取れなければ画面右上あたりを返す。
Rect? shareAnchor(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  final origin = box.localToGlobal(Offset.zero);
  return Rect.fromLTWH(origin.dx + box.size.width - 44, origin.dy, 44, 44);
}

const _ink = PdfColor.fromInt(0xFF2B2820);
const _good = PdfColor.fromInt(0xFF4C7A63);
const _fair = PdfColor.fromInt(0xFFB9792E);
const _weak = PdfColor.fromInt(0xFFB44F34);

/// 内見診断のレポート(1件でも複数件の比較でも同じ体裁)を PDF にして共有シートへ渡す。
class InspectionPdf {
  const InspectionPdf._();

  /// [anchor] は iPad の共有ポップオーバーの出所(共有ボタンの位置)。
  static Future<void> share(
    List<Inspection> inspections, {
    Rect? anchor,
  }) async {
    final bytes = await build(inspections);
    await Printing.sharePdf(
      bytes: bytes,
      bounds: anchor,
      filename: inspections.length == 1
          ? 'sound_shield_${_safe(inspections.first.name)}.pdf'
          : 'sound_shield_report.pdf',
    );
  }

  /// [supported] で描ける文字だけを残す(絵文字などを除く)。何も残らなければ「物件」。
  static String printableName(String name, bool Function(int rune) supported) {
    final kept = String.fromCharCodes(
      name.runes.where((r) => r == 0x20 || r == 0x3000 || supported(r)),
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
    return kept.isEmpty ? '物件' : kept;
  }

  static String _safe(String s) =>
      s.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');

  static Future<Uint8List> build(List<Inspection> inspections) async {
    final fontData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final font = pw.Font.ttf(fontData);
    final theme = pw.ThemeData.withFont(base: font, bold: font);
    final doc = pw.Document(theme: theme);
    // 名前の絵文字は書体に無く四角(□)で出るので、書体にある文字だけで書く。
    final glyphs = TtfParser(fontData).charToGlyphIndexMap;
    inspections = [
      for (final i in inspections)
        i.copyWith(name: printableName(i.name, glyphs.containsKey)),
    ];
    const scorer = InspectionScorer();
    final scored = [for (final i in inspections) (i, scorer.score(i))]
      ..sort((a, b) => InspectionScore.compareByScore(a.$2, b.$2));

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 4),
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 2)),
            ),
            child: pw.Text(
              '内見レポート',
              style: pw.TextStyle(
                fontSize: 22,
                fontWeight: pw.FontWeight.bold,
                color: _ink,
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            summary(scored),
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'Sound Shield ・ ${_date(DateTime.now())} ・ 同一端末のマイクによる相対的な目安値(未校正)',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 16),
          if (scored.length >= 2) ...[
            _comparisonTable(scored),
            pw.SizedBox(height: 16),
          ],
          for (final (inspection, score) in scored) ...[
            _inspectionSection(inspection, score),
            pw.SizedBox(height: 14),
          ],
          pw.Divider(color: PdfColors.grey400),
          pw.Text(
            '判定基準: 室内の静けさは環境省「騒音に係る環境基準」で特に静穏を要する地域の夜間基準(40dB)を参考に'
            '40dB未満を「静か」とし、窓・隣室側は部屋中央との差分、壁はノック音のスペクトルと余韻、'
            '響きは手叩きの減衰時間(RT60換算)から評価しています。正式な音響測定・法的証明に代わるものではありません。',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _comparisonTable(List<(Inspection, InspectionScore)> rows) {
    String weak(InspectionScore s) {
      if (!s.isEvaluated) return '—';
      final marks = PlanMark.fromScore(
        s,
      ).where((m) => m.level == MarkLevel.weak);
      return marks.isEmpty
          ? 'なし'
          : marks.toList().reversed.map((m) => m.label).join('・');
    }

    return pw.TableHelper.fromTextArray(
      headers: ['物件', '点', '等級', '弱点'],
      data: [
        for (final (i, s) in rows) [i.name, s.scoreText, s.grade, weak(s)],
      ],
      headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
      cellStyle: const pw.TextStyle(fontSize: 10),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignment: pw.Alignment.centerLeft,
      columnWidths: const {
        0: pw.FlexColumnWidth(3),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(1),
        3: pw.FlexColumnWidth(3),
      },
    );
  }

  static pw.Widget _inspectionSection(Inspection i, InspectionScore s) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _ink, width: 1.2),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          planImage(
            i.layout,
            PlanMark.fromScore(s),
            width: 190,
            side: i.neighborSide,
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(child: _sectionBody(i, s)),
        ],
      ),
    );
  }

  static pw.Widget _sectionBody(Inspection i, InspectionScore s) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                i.name,
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Text(
              '${s.isEvaluated ? '${s.score}点 ・ ${s.grade} ' : ''}${s.gradeLabel}',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
        pw.Text(
          '${_date(i.createdAt)} ・ ${s.stepsText}'
          '${i.memo.isNotEmpty ? ' ・ ${i.memo}' : ''}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 6),
        for (final c in s.components)
          pw.Row(
            children: [
              pw.SizedBox(
                width: 80,
                child: pw.Text(c.label, style: const pw.TextStyle(fontSize: 9)),
              ),
              pw.Expanded(
                child: pw.Text(
                  c.detail,
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
              pw.Text(
                c.penalty <= 0 ? '±0' : '−${c.penalty.round()}',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        for (final note in s.notes)
          pw.Text(
            note,
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        if (s.weakest != null) ...[
          pw.SizedBox(height: 6),
          pw.Text(
            '弱点: ${s.weakest!.label} — ${s.weakest!.detail}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
        if (i.knock != null)
          pw.Text(
            '壁: ${s.wall.label} — ${s.wall.description}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        if (i.ambient?.soundLabels.isNotEmpty ?? false)
          pw.Text(
            '検出された音: ${i.ambient!.soundLabels.take(3).map((l) => l.identifier).join(', ')}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
      ],
    );
  }

  /// 「12月7日に 3 件を内見。いちばん静かなのは 角部屋 3階(81 点)」
  static String summary(List<(Inspection, InspectionScore)> scored) {
    if (scored.isEmpty) return '';
    final first = scored
        .map((e) => e.$1.createdAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final head = '${first.month}月${first.day}日から ${scored.length} 件を内見。';
    if (scored.length == 1) {
      final (i, s) = scored.first;
      return s.isEvaluated
          ? '${i.name}は ${s.score} 点(${s.grade})'
          : '${i.name}は評価できる項目がありません';
    }
    final (best, bestScore) = scored.first;
    if (!bestScore.isEvaluated) return head;
    return '$headいちばん静かなのは ${best.name}(${bestScore.score} 点)';
  }

  /// 間取り図と弱点の印(画面の FloorPlanView と同じ形)。
  static pw.Widget planImage(
    RoomLayout layout,
    List<PlanMark> marks, {
    required double width,
    NeighborSide side = NeighborSide.right,
  }) {
    final plan = FloorPlan.of(layout, side: side);
    final k = width / FloorPlan.width;
    final height = FloorPlan.height * k;
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(
        children: [
          pw.CustomPaint(
            size: PdfPoint(width, height),
            painter: (canvas, size) =>
                _paintPlan(canvas, plan, marks, k, size.y),
          ),
          // 隣の部屋の目印(縦書き)。向きを取り違えないよう、図の外に出す。
          pw.Positioned(
            left: plan.neighborLabelAt.dx * k - 6,
            top: plan.neighborLabelAt.dy * k - 24,
            child: pw.SizedBox(
              width: 12,
              child: pw.Text(
                '隣\nの\n部\n屋',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 9,
                  lineSpacing: -2.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _ink,
                ),
              ),
            ),
          ),
          for (final m in marks)
            pw.Positioned(
              left: plan.place(m.anchor).dx * k - _chipWidth(m.text) / 2,
              top: m.anchor.dy * k - 7,
              child: pw.Container(
                width: _chipWidth(m.text),
                height: 14,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  color: m.level == MarkLevel.weak
                      ? _levelColor(m.level)
                      : PdfColors.white,
                  border: pw.Border.all(
                    color: _levelColor(m.level),
                    width: 1.2,
                  ),
                ),
                child: pw.Text(
                  m.text,
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    color: m.level == MarkLevel.weak
                        ? PdfColors.white
                        : _levelColor(m.level),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static double _chipWidth(String text) {
    var w = 8.0;
    for (final r in text.runes) {
      w += r < 0x80 ? 5 : 8.5;
    }
    return w;
  }

  static PdfColor _levelColor(MarkLevel level) => switch (level) {
    MarkLevel.good => _good,
    MarkLevel.fair => _fair,
    MarkLevel.weak => _weak,
  };

  static void _paintPlan(
    PdfGraphics canvas,
    FloorPlan plan,
    List<PlanMark> marks,
    double k,
    double h,
  ) {
    // PDF は左下が原点なので、上下を返す。隣が左なら左右も返す(座標は隣が右の形で書く)。
    double x(double v) => plan.place(Offset(v, 0)).dx * k;
    double y(double v) => h - v * k;
    void line(Offset a, Offset b) {
      canvas
        ..moveTo(x(a.dx), y(a.dy))
        ..lineTo(x(b.dx), y(b.dy));
    }

    void rect(Rect r) => canvas.drawRect(
      math.min(x(r.left), x(r.right)),
      y(r.bottom),
      r.width * k,
      r.height * k,
    );

    for (final m in marks) {
      final c = _levelColor(m.level);
      switch (m.key) {
        case 'window':
          canvas.setFillColor(PdfColor(c.red, c.green, c.blue, 0.3));
          rect(
            Rect.fromPoints(
              FloorPlan.windowFrom.translate(-4, -8),
              FloorPlan.windowTo.translate(4, 8),
            ),
          );
          canvas.fillPath();
        case 'neighbor' || 'wall':
          final from = m.key == 'wall'
              ? FloorPlan.wallFrom
              : FloorPlan.neighborFrom;
          final to = m.key == 'wall' ? FloorPlan.wallTo : FloorPlan.neighborTo;
          canvas
            ..setStrokeColor(c)
            ..setLineWidth(8 * k);
          if (m.key == 'wall') canvas.setLineDashPattern([10 * k, 6 * k]);
          line(from, to);
          canvas
            ..strokePath()
            ..setLineDashPattern();
        case 'ambient' || 'reverb':
          canvas
            ..setFillColor(PdfColor(c.red, c.green, c.blue, 0.15))
            ..drawEllipse(x(m.anchor.dx), y(m.anchor.dy), 30 * k, 30 * k)
            ..fillPath();
      }
    }

    final o = FloorPlan.outer;
    canvas
      ..setStrokeColor(_ink)
      ..setLineWidth(5 * k);
    rect(o);
    canvas
      ..strokePath()
      ..setLineWidth(2.5 * k);
    for (final (a, b) in plan.partitions) {
      line(a, b);
    }
    canvas.strokePath();
    if (plan.counter case final r?) {
      canvas.setLineWidth(1.2 * k);
      rect(r);
      canvas.strokePath();
    }
    // 窓は外壁を白で抜いて 2 本線。ドアも外壁を抜く。
    canvas
      ..setStrokeColor(PdfColors.white)
      ..setLineWidth(7 * k);
    line(FloorPlan.windowFrom, FloorPlan.windowTo);
    line(FloorPlan.doorFrom, FloorPlan.doorTo);
    canvas
      ..strokePath()
      ..setStrokeColor(_ink)
      ..setLineWidth(1.2 * k);
    for (final d in [-3.0, 3.0]) {
      line(
        FloorPlan.windowFrom.translate(0, d),
        FloorPlan.windowTo.translate(0, d),
      );
    }
    final r = FloorPlan.doorTo.dy - FloorPlan.doorFrom.dy;
    line(FloorPlan.doorTo, FloorPlan.doorTo.translate(r, 0));
    canvas.strokePath();
    // 開き戸の弧(4 分の 1 円を折れ線で)。
    for (var i = 0; i <= 12; i++) {
      final t = i / 12 * math.pi / 2;
      final p = FloorPlan.doorTo + Offset(math.sin(t) * r, -math.cos(t) * r);
      if (i == 0) {
        canvas.moveTo(x(p.dx), y(p.dy));
      } else {
        canvas.lineTo(x(p.dx), y(p.dy));
      }
    }
    canvas.strokePath();
  }

  static String _date(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
}
