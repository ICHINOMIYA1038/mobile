import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sound_shield/logic/inspection_scorer.dart';
import 'package:sound_shield/models/inspection.dart';
import 'package:sound_shield/models/measurement_result.dart';
import 'package:sound_shield/ui/widgets/property_card.dart';

void main() {
  final inspection = Inspection(
    id: 'a',
    name: 'グランドメゾン西荻窪駅前レジデンス 東棟 1203号室',
    createdAt: DateTime(2026, 12, 1),
    ambient: const MeasurementResult(
      durationSeconds: 15,
      overallLeqDb: 48,
      overallPeakDb: 60,
      overallMinDb: 35,
      bands: [],
      soundLabels: [],
    ),
  );

  for (final scale in [1.0, 1.35, 2.0]) {
    testWidgets('文字 $scale 倍でも比較の札の中身がはみ出さない', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Builder(
                builder: (context) => SizedBox(
                  width: 350,
                  height: PropertyCard.heightOf(context),
                  child: PropertyCard(
                    inspection: inspection,
                    score: const InspectionScorer().score(inspection),
                    best: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
