import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sound_shield/logic/inspection_scorer.dart';
import 'package:sound_shield/models/inspection.dart';
import 'package:sound_shield/models/measurement_result.dart';
import 'package:sound_shield/ui/widgets/floor_plan_view.dart';
import 'package:sound_shield/ui/widgets/property_card.dart';

void main() {
  final inspection = Inspection(
    id: 'a',
    name: 'グランドメゾン西荻窪駅前レジデンス 東棟 1203号室',
    createdAt: DateTime(2026, 12, 1),
    ambient: const MeasurementResult(
      durationSeconds: 15,
      overallLeqDb: 25,
      overallPeakDb: 35,
      overallMinDb: 20,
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
      // 点数「100」が 2 段に割れない(1 行の高さに収まる)。
      final scoreText = const InspectionScorer().score(inspection).scoreText;
      expect(scoreText, '100');
      expect(
        tester.getSize(find.text(scoreText)).height,
        lessThan(38 * scale * 1.3),
      );
    });
  }

  Widget scaled(double scale, Widget child) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('文字 1.35 倍でも「いちばん静か」の印は丸の中に 2 行で収まる', (tester) async {
    await tester.pumpWidget(scaled(1.35, const BestStamp()));
    final text = tester.getRect(find.text('いちばん\n静か'));
    final stamp = tester.getRect(find.byType(BestStamp));
    expect(
      stamp.contains(text.topLeft) && stamp.contains(text.bottomRight),
      isTrue,
    );
    // 3 行に割れていない(56 の丸の文字は 11.2 の 2 行ぶん以下)。
    expect(text.height, lessThanOrEqualTo(2 * 11.2 * 1.35 * 1.15 + 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('狭い幅・文字 1.35 倍でも部屋の型「ワンルーム」は 1 行に縮む', (tester) async {
    // SE で 3 つ並べたときの 1 つ分より狭い幅。
    await tester.pumpWidget(
      scaled(
        1.35,
        const SizedBox(width: 60, child: RoomLayoutLabel(RoomLayout.oneRoom)),
      ),
    );
    final label = tester.getRect(find.text('ワンルーム'));
    expect(label.height, lessThan(14 * 1.35 * 1.6));
    expect(label.width, lessThanOrEqualTo(60.5));
  });
}
