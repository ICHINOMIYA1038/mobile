import 'dart:ui' show Offset, Rect;

import '../models/inspection.dart';
import 'inspection_scorer.dart';

/// 間取り図の形。画面(CustomPainter)と PDF の両方がこの座標で描く。
///
/// 座標は [width]×[height] の箱の中。定数は隣の部屋が右の形(上が窓〈バルコニー・道路側〉、
/// 左下が玄関)で書き、隣が左の部屋では [place] で左右に写して描く。
/// どの形でも主の部屋は上側([roomArea])にあり、印の位置は共通。
class FloorPlan {
  const FloorPlan._({
    required this.layout,
    required this.partitions,
    required this.rooms,
    this.counter,
    this.side = NeighborSide.right,
  });

  static const width = 330.0;
  static const height = 262.0;
  static const outer = Rect.fromLTRB(16, 24, 296, 248);

  /// 印を置く主の部屋。
  static const roomArea = Rect.fromLTRB(16, 24, 296, 170);

  /// 窓(上の外壁の一部)。
  static const windowFrom = Offset(66, 24);
  static const windowTo = Offset(246, 24);

  /// 玄関ドア(左の外壁、下の端)。
  static const doorFrom = Offset(16, 204);
  static const doorTo = Offset(16, 244);

  /// 隣の部屋側(右の外壁)の上半分と下半分。上は隣室側の計測、下はノック。
  static const neighborFrom = Offset(296, 30);
  static const neighborTo = Offset(296, 96);
  static const wallFrom = Offset(296, 104);
  static const wallTo = Offset(296, 166);

  final RoomLayout layout;

  /// 隣の部屋の側。左なら図全体を左右に写す(玄関は右下になる)。
  final NeighborSide side;

  bool get mirrored => side == NeighborSide.left;

  /// 定数の座標(隣が右の形)を、この図の座標に写す。
  Offset place(Offset p) => mirrored ? Offset(width - p.dx, p.dy) : p;

  /// 計測の場所(1〜5)の、この図での位置。
  Offset stepPoint(InspectionStep step) => place(stepPoints[step]!);

  /// 図の外の目印「窓・道路側」「隣の部屋」の位置(文字の中心)。
  Offset get windowLabelAt => place(const Offset(156, 10));
  Offset get neighborLabelAt => place(const Offset(314, 98));

  /// 間仕切り(細い線)。
  final List<(Offset, Offset)> partitions;

  /// 部屋の名前と位置。先頭が主の部屋。
  final List<(String, Offset)> rooms;

  /// 台所の流し台(ワンルームだけ)。
  final Rect? counter;

  static FloorPlan of(
    RoomLayout layout, {
    NeighborSide side = NeighborSide.right,
  }) => _shapes(layout)._withSide(side);

  FloorPlan _withSide(NeighborSide side) => side == this.side
      ? this
      : FloorPlan._(
          layout: layout,
          partitions: partitions,
          rooms: rooms,
          counter: counter,
          side: side,
        );

  static FloorPlan _shapes(RoomLayout layout) => switch (layout) {
    RoomLayout.oneRoom => const FloorPlan._(
      layout: RoomLayout.oneRoom,
      partitions: [
        (Offset(216, 180), Offset(296, 180)),
        (Offset(216, 180), Offset(216, 248)),
      ],
      rooms: [
        ('洋室', Offset(212, 100)),
        ('キッチン', Offset(110, 196)),
        ('浴室', Offset(256, 216)),
      ],
      counter: Rect.fromLTRB(56, 214, 170, 240),
    ),
    RoomLayout.oneK => const FloorPlan._(
      layout: RoomLayout.oneK,
      partitions: [
        (Offset(16, 170), Offset(140, 170)),
        (Offset(184, 170), Offset(296, 170)),
        (Offset(92, 170), Offset(92, 248)),
        (Offset(212, 170), Offset(212, 248)),
      ],
      rooms: [
        ('洋室', Offset(212, 100)),
        ('玄関', Offset(54, 188)),
        ('キッチン', Offset(152, 212)),
        ('浴室', Offset(254, 212)),
      ],
    ),
    RoomLayout.oneLdk => const FloorPlan._(
      layout: RoomLayout.oneLdk,
      partitions: [
        (Offset(186, 24), Offset(186, 118)),
        (Offset(186, 158), Offset(186, 170)),
        (Offset(16, 170), Offset(160, 170)),
        (Offset(200, 170), Offset(296, 170)),
        (Offset(92, 170), Offset(92, 248)),
        (Offset(212, 170), Offset(212, 248)),
      ],
      rooms: [
        ('LDK', Offset(240, 100)),
        ('洋室', Offset(44, 150)),
        ('玄関', Offset(54, 188)),
        ('水回り', Offset(254, 212)),
      ],
    ),
  };

  /// 計測する場所(内見の手順 1〜5 の順)。
  static const stepPoints = <InspectionStep, Offset>{
    InspectionStep.ambient: Offset(160, 108),
    InspectionStep.window: Offset(160, 46),
    InspectionStep.knock: Offset(274, 136),
    InspectionStep.clap: Offset(96, 136),
    InspectionStep.neighbor: Offset(274, 62),
  };

  /// 採点の項目([ScoreComponent.key])ごとの印の位置。
  static const markAnchors = <String, Offset>{
    'window': Offset(110, 52),
    'neighbor': Offset(232, 62),
    'wall': Offset(232, 136),
    'ambient': Offset(96, 104),
    'reverb': Offset(150, 146),
  };

  /// 図の上の短い名前。
  static const markLabels = <String, String>{
    'window': '窓',
    'neighbor': '隣室側',
    'wall': '壁',
    'ambient': '室内',
    'reverb': '響き',
  };
}

/// 図の上に置く 1 つの印。
class PlanMark {
  const PlanMark({
    required this.key,
    required this.label,
    required this.penalty,
    required this.anchor,
  });

  final String key;
  final String label;
  final double penalty;

  /// 隣が右の形での位置。描くときは [FloorPlan.place] で図の向きに写す。
  final Offset anchor;

  MarkLevel get level => levelOf(penalty);

  /// 「窓 −20」「壁 良」。
  String get text => penalty <= 0 ? '$label 良' : '$label −${penalty.round()}';

  static MarkLevel levelOf(double penalty) => penalty <= 0
      ? MarkLevel.good
      : penalty < 10
      ? MarkLevel.fair
      : MarkLevel.weak;

  /// 測った項目を印にする。弱いものほど後に(最後に灯る)。
  static List<PlanMark> fromScore(InspectionScore score) {
    final marks = [
      for (final c in score.components)
        if (FloorPlan.markAnchors[c.key] case final anchor?)
          PlanMark(
            key: c.key,
            label: FloorPlan.markLabels[c.key] ?? c.label,
            penalty: c.penalty,
            anchor: anchor,
          ),
    ]..sort((a, b) => a.penalty.compareTo(b.penalty));
    return marks;
  }
}

enum MarkLevel { good, fair, weak }
