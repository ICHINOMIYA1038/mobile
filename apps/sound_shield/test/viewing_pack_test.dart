import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_shield/data/app_scope.dart';
import 'package:sound_shield/data/ar_noise_map_service.dart';
import 'package:sound_shield/data/calibration_repository.dart';
import 'package:sound_shield/data/impulse_probe_service.dart';
import 'package:sound_shield/data/inspection_repository.dart';
import 'package:sound_shield/data/sound_meter_service.dart';
import 'package:sound_shield/data/viewing_pack.dart';
import 'package:sound_shield/logic/floor_plan.dart';
import 'package:sound_shield/logic/inspection_pdf.dart';
import 'package:sound_shield/logic/inspection_scorer.dart';
import 'package:sound_shield/models/inspection.dart';
import 'package:sound_shield/models/measurement_result.dart';
import 'package:sound_shield/ui/screens/inspection_list_screen.dart';
import 'package:sound_shield/ui/screens/inspection_result_screen.dart';

MeasurementResult _m(double leq) => MeasurementResult(
  durationSeconds: 6,
  overallLeqDb: leq,
  overallPeakDb: leq + 10,
  overallMinDb: leq - 10,
  bands: const [],
  soundLabels: const [],
  timeSeries: const [],
);

Inspection _inspection(String id, {double ambient = 35, double window = 50}) =>
    Inspection(
      id: id,
      name: '部屋$id',
      createdAt: DateTime(2026, 12, 7, int.parse(id)),
      ambient: _m(ambient),
      window: _m(window),
    );

Future<AppServices> _services(
  List<Inspection> list, {
  bool unlocked = false,
}) async {
  final repo = InspectionRepository();
  await repo.load();
  // 保存は新しい順(先頭に入る)。
  for (final i in list) {
    await repo.saveInspection(i);
  }
  final pack = ViewingPack.offline();
  await pack.init();
  if (unlocked) await pack.debugSetOwned(true);
  final meter = SoundMeterService();
  return AppServices(
    soundMeter: meter,
    impulseProbe: ImpulseProbeService(),
    arNoiseMap: ArNoiseMapService(),
    inspections: repo,
    calibration: CalibrationRepository(soundMeter: meter),
    viewingPack: pack,
  );
}

Widget _app(AppServices services, Widget home) => AppScope(
  services: services,
  child: MaterialApp(
    // 動きを止めた状態で中身を確かめる。
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: home,
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('課金を出さない間に使い始めた人', () {
    test('起動後に診断を保存すると印が付き、のちに売り始めても無料のまま', () async {
      debugPurchasesEnabled = false;
      addTearDown(() => debugPurchasesEnabled = null);
      final repo = InspectionRepository();
      await repo.load();
      final pack = ViewingPack.offline();
      await pack.init();
      await pack.followRecords(repo);
      expect(pack.legacyUser, isFalse);
      await repo.saveInspection(_inspection('1'));
      await Future<void>.delayed(Duration.zero);
      expect(pack.legacyUser, isTrue);

      // 売り始めた版の起動：最初の判定で記録が無くても、印は残る。
      debugPurchasesEnabled = true;
      final later = ViewingPack.offline();
      await later.init();
      await later.grandfatherIfNeeded(hadData: false);
      expect(later.unlocked, isTrue);
    });

    test('前の起動で記録を作っていれば、起動時の判定で印が付く', () async {
      debugPurchasesEnabled = false;
      addTearDown(() => debugPurchasesEnabled = null);
      final first = InspectionRepository();
      await first.load();
      await first.saveInspection(_inspection('1'));
      // 前の版で「判定済み・記録なし」になっていた人でも付く。
      await (await SharedPreferences.getInstance()).setBool(
        ViewingPack.legacyCheckedKey,
        true,
      );
      final repo = InspectionRepository();
      await repo.load();
      expect(repo.inspections, isNotEmpty);
      final pack = ViewingPack.offline();
      await pack.init();
      await pack.followRecords(repo);
      expect(pack.legacyUser, isTrue);
    });

    test('記録を作らないまま売り始めた人は、パックなし', () async {
      debugPurchasesEnabled = false;
      addTearDown(() => debugPurchasesEnabled = null);
      final repo = InspectionRepository();
      await repo.load();
      final pack = ViewingPack.offline();
      await pack.init();
      await pack.followRecords(repo);
      expect(pack.legacyUser, isFalse);
      debugPurchasesEnabled = true;
      expect(pack.unlocked, isFalse);
      // 売っている間に作った記録では付かない。
      await pack.markFreePeriodUserIfNeeded(hasData: true);
      expect(pack.unlocked, isFalse);
    });
  });

  group('ViewingPack の前から使っている人（kPurchasesEnabled = true）', () {
    setUp(() => debugPurchasesEnabled = true);
    tearDown(() => debugPurchasesEnabled = null);

    test('記録がある人は無料のまま残り、2 回目の判定では変わらない', () async {
      final pack = ViewingPack.offline();
      await pack.init();
      expect(pack.unlocked, isFalse);
      await pack.grandfatherIfNeeded(hadData: true);
      expect(pack.unlocked, isTrue);
      expect(pack.legacyUser, isTrue);

      // 次の起動でも残る。
      final again = ViewingPack.offline();
      await again.init();
      await again.grandfatherIfNeeded(hadData: false);
      expect(again.unlocked, isTrue);
    });

    test('新しく入れた人は、あとで記録ができてもパックなし', () async {
      final pack = ViewingPack.offline();
      await pack.init();
      await pack.grandfatherIfNeeded(hadData: false);
      expect(pack.unlocked, isFalse);
      await pack.grandfatherIfNeeded(hadData: true);
      expect(pack.unlocked, isFalse);
    });

    test('ストアにつながらなくても購入・復元は落ちない', () async {
      final pack = ViewingPack.offline();
      await pack.init();
      expect(await pack.buy(), PackOutcome.unavailable);
      expect(await pack.restore(), PackOutcome.unavailable);
      expect(pack.priceLabel, isNull);
    });
  });

  group('間取り図の印', () {
    test('測った項目だけ印になり、弱いものほど後に並ぶ', () {
      final score = const InspectionScorer().score(
        _inspection('1', window: 50),
      );
      final marks = PlanMark.fromScore(score);
      expect(marks.map((m) => m.key), ['ambient', 'window']);
      expect(marks.last.level, MarkLevel.weak);
      expect(marks.last.text, '窓 −20');
      expect(marks.first.text, '室内 良');
    });

    test('部屋の形は保存され、古い記録は 1K として読む', () {
      final i = _inspection('1').copyWith(layout: RoomLayout.oneLdk);
      expect(Inspection.fromJson(i.toJson()).layout, RoomLayout.oneLdk);
      final old = i.toJson()..remove('layout');
      expect(Inspection.fromJson(old).layout, RoomLayout.oneK);
    });
  });

  testWidgets('結果に点と、図の上の弱点の印が出る', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = await _services([]);
    await tester.pumpWidget(
      _app(services, InspectionResultScreen(inspection: _inspection('1'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('80'), findsOneWidget);
    expect(find.text('窓 −20'), findsOneWidget);
    expect(find.text('室内 良'), findsOneWidget);
    // 部屋の形を変えられる。
    await tester.tap(find.text('1LDK'));
    await tester.pumpAndSettle();
    expect(services.inspections.inspections.single.layout, RoomLayout.oneLdk);
  });

  testWidgets('内見パックを売っていない間は、全件を並べ、案内も鍵も出さず PDF もそのまま', (tester) async {
    // 定数を true にしても、売っていないときの動きを確かめられるようにする
    debugPurchasesEnabled = false;
    addTearDown(() => debugPurchasesEnabled = null);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = await _services([
      _inspection('1', window: 40),
      _inspection('2', window: 45),
      _inspection('3', window: 60),
    ]);
    await services.viewingPack.grandfatherIfNeeded(hadData: false);
    expect(services.viewingPack.unlocked, isTrue);
    await tester.pumpWidget(_app(services, const InspectionListScreen()));
    await tester.pumpAndSettle();
    expect(find.text('ほか 1 件も並べる'), findsNothing);
    expect(find.text('内見パック'), findsNothing);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    for (final name in ['部屋1', '部屋2', '部屋3']) {
      expect(find.text(name), findsOneWidget);
    }
  });

  group('内見パックを売るとき（kPurchasesEnabled = true）', () {
    setUp(() => debugPurchasesEnabled = true);
    tearDown(() => debugPurchasesEnabled = null);

    testWidgets('パックが無いと比較は新しい 2 件だけ、3 件目からは案内', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final services = await _services([
        _inspection('1', window: 40),
        _inspection('2', window: 45),
        _inspection('3', window: 60),
      ]);
      await tester.pumpWidget(_app(services, const InspectionListScreen()));
      await tester.pumpAndSettle();
      expect(find.text('ほか 1 件も並べる'), findsOneWidget);
      expect(find.textContaining('いちばん'), findsOneWidget);

      // PDF はパックの案内が出る(書き出さない)。
      await tester.tap(find.text('内見レポートを書き出す(PDF)'));
      await tester.pumpAndSettle();
      expect(find.text('内見パック'), findsWidgets);
      expect(find.text('購入を復元'), findsOneWidget);
      expect(find.text('ただいま購入できません'), findsOneWidget);
    });

    testWidgets('パックがあれば全件を札で並べる', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final services = await _services([
        _inspection('1', window: 40),
        _inspection('2', window: 45),
        _inspection('3', window: 60),
      ], unlocked: true);
      await tester.pumpWidget(_app(services, const InspectionListScreen()));
      await tester.pumpAndSettle();
      expect(find.text('ほか 1 件も並べる'), findsNothing);
      for (final name in ['部屋1', '部屋2', '部屋3']) {
        expect(find.text(name), findsOneWidget);
      }
    });
  });

  test('内見レポートの PDF が作れる', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bytes = await InspectionPdf.build([
      _inspection('1'),
      _inspection('2', window: 60).copyWith(layout: RoomLayout.oneRoom),
    ]);
    expect(bytes.length, greaterThan(1000));
    final scored = [
      for (final i in [
        _inspection('1', window: 40),
        _inspection('2', window: 60),
      ])
        (i, const InspectionScorer().score(i)),
    ]..sort((a, b) => InspectionScore.compareByScore(a.$2, b.$2));
    expect(InspectionPdf.summary(scored), contains('いちばん静かなのは 部屋1'));
  });
}
