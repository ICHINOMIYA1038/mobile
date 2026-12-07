import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_shield/data/app_scope.dart';
import 'package:sound_shield/data/ar_noise_map_service.dart';
import 'package:sound_shield/data/calibration_repository.dart';
import 'package:sound_shield/data/impulse_probe_service.dart';
import 'package:sound_shield/data/inspection_repository.dart';
import 'package:sound_shield/data/sound_meter_service.dart';
import 'package:sound_shield/logic/floor_plan.dart';
import 'package:sound_shield/logic/inspection_pdf.dart';
import 'package:sound_shield/logic/inspection_scorer.dart';
import 'package:sound_shield/models/inspection.dart';
import 'package:sound_shield/models/measurement_result.dart';
import 'package:sound_shield/ui/screens/inspection_result_screen.dart';
import 'package:sound_shield/ui/widgets/floor_plan_view.dart';

MeasurementResult _m(double leq) => MeasurementResult(
  durationSeconds: 6,
  overallLeqDb: leq,
  overallPeakDb: leq + 10,
  overallMinDb: leq - 10,
  bands: const [],
  soundLabels: const [],
  timeSeries: const [],
);

Inspection _inspection({NeighborSide side = NeighborSide.right}) => Inspection(
  id: '1',
  name: '部屋1',
  createdAt: DateTime(2026, 12, 7),
  neighborSide: side,
  ambient: _m(35),
  window: _m(50),
  neighbor: _m(48),
);

Future<AppServices> _services(List<Inspection> list) async {
  final repo = InspectionRepository();
  await repo.load();
  for (final i in list) {
    await repo.saveInspection(i);
  }
  final meter = SoundMeterService();
  return AppServices(
    soundMeter: meter,
    impulseProbe: ImpulseProbeService(),
    arNoiseMap: ArNoiseMapService(),
    inspections: repo,
    calibration: CalibrationRepository(soundMeter: meter),
  );
}

Widget _app(AppServices services, Widget home) => AppScope(
  services: services,
  child: MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: home,
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('左右の反転', () {
    const mid = FloorPlan.width / 2;

    test('隣が右なら座標はそのまま', () {
      final plan = FloorPlan.of(RoomLayout.oneK);
      expect(plan.mirrored, isFalse);
      expect(
        plan.stepPoint(InspectionStep.knock),
        FloorPlan.stepPoints[InspectionStep.knock],
      );
      expect(plan.neighborLabelAt.dx, greaterThan(FloorPlan.outer.right));
    });

    test('隣が左なら、ノック(3)と隣室側(5)の場所・印・目印が左の壁の側に移る', () {
      for (final layout in RoomLayout.values) {
        final plan = FloorPlan.of(layout, side: NeighborSide.left);
        expect(plan.mirrored, isTrue);
        for (final step in [InspectionStep.knock, InspectionStep.neighbor]) {
          final base = FloorPlan.stepPoints[step]!;
          expect(base.dx, greaterThan(mid));
          expect(
            plan.stepPoint(step),
            Offset(FloorPlan.width - base.dx, base.dy),
          );
          expect(plan.stepPoint(step).dx, lessThan(mid));
        }
        for (final key in ['neighbor', 'wall']) {
          expect(plan.place(FloorPlan.markAnchors[key]!).dx, lessThan(mid));
        }
        // 「隣の部屋」は左の外壁のさらに外。
        expect(
          plan.neighborLabelAt.dx,
          lessThan(plan.place(FloorPlan.outer.topRight).dx),
        );
        // 上下は変わらない(窓は上のまま)。
        expect(plan.windowLabelAt.dy, FloorPlan.of(layout).windowLabelAt.dy);
      }
    });

    test('2 回写すと元に戻る', () {
      final plan = FloorPlan.of(RoomLayout.oneLdk, side: NeighborSide.left);
      for (final p in FloorPlan.stepPoints.values) {
        expect(plan.place(plan.place(p)), p);
      }
    });
  });

  group('保存と読み込み', () {
    test('隣の向きは保存され、向きの無い古い記録は右として読む', () {
      final left = _inspection(side: NeighborSide.left);
      expect(
        Inspection.fromJson(left.toJson()).neighborSide,
        NeighborSide.left,
      );
      final old = left.toJson()..remove('neighborSide');
      expect(Inspection.fromJson(old).neighborSide, NeighborSide.right);
      expect(NeighborSide.fromName('up'), NeighborSide.right);
    });

    test('端末に保存して読み直しても左のまま', () async {
      final repo = InspectionRepository();
      await repo.load();
      await repo.saveInspection(_inspection(side: NeighborSide.left));
      final again = InspectionRepository();
      await again.load();
      expect(again.inspections.single.neighborSide, NeighborSide.left);
    });
  });

  testWidgets('隣が左の図では、計測の場所 3 と 5 が図の左半分に出る', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 330,
            child: FloorPlanView(
              layout: RoomLayout.oneK,
              side: NeighborSide.left,
              showSteps: true,
            ),
          ),
        ),
      ),
    );
    final left = tester.getTopLeft(find.byType(FloorPlanView)).dx;
    for (final n in ['3', '5']) {
      expect(tester.getCenter(find.text(n)).dx - left, lessThan(165));
    }
    expect(tester.getCenter(find.text('1')).dx - left, closeTo(170, 2));
  });

  testWidgets('結果の画面で隣を左に変えると、印が左に移って保存される', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = await _services([_inspection()]);
    await tester.pumpWidget(
      _app(services, InspectionResultScreen(inspection: _inspection())),
    );
    await tester.pumpAndSettle();

    Finder chip() => find.textContaining('隣室側 −');
    final plan = find.byType(FloorPlanView);
    double relX() =>
        (tester.getCenter(chip()).dx - tester.getTopLeft(plan).dx) /
        tester.getSize(plan).width;
    expect(relX(), greaterThan(0.5));
    expect(find.text('形は目安です。向きだけ合わせてください'), findsOneWidget);

    await tester.tap(find.text('左'));
    await tester.pumpAndSettle();
    expect(relX(), lessThan(0.5));
    expect(
      services.inspections.inspections.single.neighborSide,
      NeighborSide.left,
    );
  });

  group('PDF', () {
    // 図の中の印(Positioned)の左端を、印の名前ごとに返す。
    Map<String, double> chipLefts(NeighborSide side) {
      final score = const InspectionScorer().score(_inspection(side: side));
      final marks = PlanMark.fromScore(score);
      final image =
          InspectionPdf.planImage(
                RoomLayout.oneK,
                marks,
                width: FloorPlan.width,
                side: side,
              )
              as pw.SizedBox;
      final positioned = (image.child! as pw.Stack).children
          .whereType<pw.Positioned>()
          .toList();
      // 先頭は「隣の部屋」の目印、続いて印が marks の順に並ぶ。
      return {
        'label': positioned.first.left!,
        for (final (i, m) in marks.indexed) m.key: positioned[i + 1].left!,
      };
    }

    test('隣が左なら、PDF の図でも隣室側の印と「隣の部屋」が左に出る', () {
      const mid = FloorPlan.width / 2;
      final right = chipLefts(NeighborSide.right);
      final left = chipLefts(NeighborSide.left);
      expect(right['neighbor'], greaterThan(mid));
      expect(left['neighbor']! + 40, lessThan(mid));
      expect(right['label'], greaterThan(FloorPlan.outer.right));
      expect(left['label'], lessThan(FloorPlan.width - FloorPlan.outer.right));
    });

    test('左右どちらでも PDF を作れ、採点は向きで変わらない', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      for (final side in NeighborSide.values) {
        final bytes = await InspectionPdf.build([_inspection(side: side)]);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
      const scorer = InspectionScorer();
      expect(
        scorer.score(_inspection(side: NeighborSide.left)).score,
        scorer.score(_inspection()).score,
      );
    });
  });
}
