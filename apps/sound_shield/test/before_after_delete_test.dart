import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_shield/data/app_scope.dart';
import 'package:sound_shield/data/ar_noise_map_service.dart';
import 'package:sound_shield/data/calibration_repository.dart';
import 'package:sound_shield/data/impulse_probe_service.dart';
import 'package:sound_shield/data/inspection_repository.dart';
import 'package:sound_shield/data/sound_meter_service.dart';
import 'package:sound_shield/models/countermeasure_record.dart';
import 'package:sound_shield/models/measurement_result.dart';
import 'package:sound_shield/ui/screens/before_after_screen.dart';

CountermeasureRecord _record(String id, String name) => CountermeasureRecord(
  id: id,
  measureId: 'curtain',
  measureName: name,
  createdAt: DateTime(2026, 12, 1),
  before: const MeasurementResult(
    durationSeconds: 15,
    overallLeqDb: 55,
    overallPeakDb: 70,
    overallMinDb: 40,
    bands: [],
    soundLabels: [],
    timeSeries: [],
  ),
  predictedDeltaDb: 3,
);

void main() {
  testWidgets('対策の記録はごみ箱 1 回で消えるが、「元に戻す」で元の位置に戻る', (tester) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final repo = InspectionRepository();
    // 保存は新しい順(先頭に入る)。
    await repo.saveRecord(_record('r2', '二つ目'));
    await repo.saveRecord(_record('r1', '一つ目'));

    await tester.pumpWidget(
      AppScope(
        services: AppServices(
          soundMeter: SoundMeterService(),
          impulseProbe: ImpulseProbeService(),
          arNoiseMap: ArNoiseMapService(),
          inspections: repo,
          calibration: CalibrationRepository(soundMeter: SoundMeterService()),
        ),
        child: const MaterialApp(home: BeforeAfterScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline).last);
    await tester.pumpAndSettle();
    expect(repo.records.map((r) => r.id), ['r1']);
    expect(find.text('元に戻す'), findsOneWidget);

    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(repo.records.map((r) => r.id), ['r1', 'r2']);
  });
}
