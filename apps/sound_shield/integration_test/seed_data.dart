// ストア画像（screenshots_test）と動きの動画（demo_reel_test）で使う架空の計測データ。
// シミュレーターではマイク入力・AR が使えないため、計測のチャネルをこのデータでモックする。
import 'package:flutter/services.dart';
import 'package:sound_shield/models/band_level.dart';
import 'package:sound_shield/models/countermeasure_record.dart';
import 'package:sound_shield/models/detected_sound.dart';
import 'package:sound_shield/models/impulse_result.dart';
import 'package:sound_shield/models/inspection.dart';
import 'package:sound_shield/models/measurement_result.dart';
import 'package:sound_shield/models/sound_segment.dart';
import 'package:sound_shield/models/time_series_point.dart';

const meterMethodChannel = MethodChannel('jp.pairof.sound_shield/sound_meter');
const meterEventChannel = EventChannel('jp.pairof.sound_shield/sound_meter/live');

MeasurementResult seedMeasurement({
  required double leq,
  required List<double> bands,
  List<DetectedSound> labels = const [],
}) {
  const centers = [
    31.5,
    63.0,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];
  return MeasurementResult(
    durationSeconds: 15,
    overallLeqDb: leq,
    overallPeakDb: leq + 14,
    overallMinDb: leq - 18,
    bands: [
      for (var i = 0; i < bands.length; i++)
        BandLevel(
          centerHz: centers[i],
          leqDb: bands[i],
          peakDb: bands[i] + 10,
          minDb: bands[i] - 8,
        ),
    ],
    soundLabels: labels,
    timeSeries: [
      for (var t = 0; t <= 15; t++)
        TimeSeriesPoint(t: t.toDouble(), db: leq - 8 + 12 * ((t * 7) % 5) / 4),
    ],
    soundTimeline: const [
      SoundSegment(
        startSeconds: 2,
        endSeconds: 9,
        identifier: 'traffic_vehicle',
        confidence: 0.8,
      ),
      SoundSegment(
        startSeconds: 10,
        endSeconds: 13,
        identifier: 'speech',
        confidence: 0.6,
      ),
    ],
  );
}

final seedTraffic = [
  const DetectedSound(
    identifier: 'traffic_vehicle',
    activeShare: 0.62,
    avgConfidence: 0.81,
  ),
  const DetectedSound(
    identifier: 'speech',
    activeShare: 0.18,
    avgConfidence: 0.55,
  ),
];

final seedMeterResult = seedMeasurement(
  leq: 62,
  bands: [38, 42, 48, 55, 60, 62, 57, 50, 44, 36],
  labels: seedTraffic,
);

Map<String, Object?> seedMeterResultMap() => {
  ...seedMeterResult.toJson(),
  'soundTimeline': seedMeterResult.soundTimeline
      .map(
        (s) => {
          'startSeconds': s.startSeconds,
          'endSeconds': s.endSeconds,
          'identifier': s.identifier,
          'confidence': s.confidence,
        },
      )
      .toList(),
};

ImpulseResult seedImpulse({
  required double centroid,
  required double t20,
  double? rt60,
}) {
  return ImpulseResult(
    peakDb: 82,
    floorDb: 44,
    snrDb: 38,
    t10: t20 / 2,
    t20: t20,
    rt60: rt60 ?? t20 * 3,
    spectralCentroidHz: centroid,
    lowShare: 0.5,
    highShare: 0.2,
    peakHz: centroid,
  );
}

/// 3物件分のダミー診断(スコアが散るように)。
List<Inspection> seedInspections() {
  final now = DateTime(2026, 8, 28, 14);
  return [
    Inspection(
      id: 'a',
      name: 'サンライズ荻窪 302',
      createdAt: now,
      ambient: seedMeasurement(
        leq: 41,
        bands: [30, 33, 36, 38, 40, 39, 36, 32, 28, 24],
      ),
      window: seedMeasurement(
        leq: 54,
        bands: [40, 44, 47, 50, 52, 51, 47, 42, 36, 30],
        labels: seedTraffic,
      ),
      knock: seedImpulse(centroid: 1650, t20: 0.19),
      clap: seedImpulse(centroid: 900, t20: 0.24, rt60: 0.7),
      neighbor: seedMeasurement(
        leq: 43,
        bands: [31, 34, 37, 40, 42, 41, 38, 33, 28, 24],
      ),
    ),
    Inspection(
      id: 'b',
      name: 'パークコート中野 805',
      createdAt: now.subtract(const Duration(days: 1)),
      ambient: seedMeasurement(
        leq: 35,
        bands: [26, 28, 30, 32, 34, 33, 30, 26, 22, 20],
      ),
      window: seedMeasurement(
        leq: 37,
        bands: [28, 30, 32, 34, 36, 35, 32, 28, 24, 20],
      ),
      knock: seedImpulse(centroid: 520, t20: 0.05),
      clap: seedImpulse(centroid: 900, t20: 0.15, rt60: 0.45),
      neighbor: seedMeasurement(
        leq: 36,
        bands: [27, 29, 31, 33, 35, 34, 31, 27, 23, 20],
      ),
    ),
    Inspection(
      id: 'c',
      name: 'メゾン高円寺 201',
      createdAt: now.subtract(const Duration(days: 2)),
      ambient: seedMeasurement(
        leq: 48,
        bands: [36, 40, 43, 45, 47, 46, 42, 38, 32, 28],
      ),
      window: seedMeasurement(
        leq: 51,
        bands: [38, 42, 45, 48, 50, 49, 45, 40, 34, 30],
      ),
      knock: seedImpulse(centroid: 1100, t20: 0.11),
      neighbor: seedMeasurement(
        leq: 55,
        bands: [40, 44, 48, 52, 54, 53, 49, 44, 38, 32],
      ),
    ),
  ];
}

List<CountermeasureRecord> seedRecords() {
  final before = seedMeasurement(
    leq: 58,
    bands: [34, 38, 44, 50, 55, 57, 54, 48, 42, 34],
    labels: const [
      DetectedSound(
        identifier: 'speech',
        activeShare: 0.55,
        avgConfidence: 0.7,
      ),
    ],
  );
  return [
    CountermeasureRecord(
      id: 'r1',
      measureId: 'curtain',
      measureName: '防音カーテン',
      createdAt: DateTime(2026, 8, 20),
      before: before,
      after: seedMeasurement(
        leq: 54,
        bands: [34, 38, 44, 49, 53, 54, 50, 43, 36, 28],
      ),
      predictedDeltaDb: 3.4,
      place: '寝室・窓側',
    ),
    CountermeasureRecord(
      id: 'r2',
      measureId: 'door_seal',
      measureName: 'ドアの隙間塞ぎ(戸当たりテープ+ドア下ストッパー)',
      createdAt: DateTime(2026, 8, 27),
      before: before,
      predictedDeltaDb: 2.1,
      place: '寝室・ドア側',
    ),
  ];
}
