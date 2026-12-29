import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sc_talk/screens/pro/mock_result_screen.dart';

void main() {
  // 4問塗って時間切れ: 1問正解・3問まちがい・46問未回答
  Map<String, dynamic> result() => {
    'score': 2,
    'max': 100,
    'passLine': 60,
    'section': {'label': '科目A-2'},
    'bySubject': const [],
    'items': [
      for (var i = 0; i < 50; i++)
        {
          'stem': '問${i + 1}',
          'points': [2],
          'response': i < 4 ? {'choice': 1} : null,
          'result': {'correct': i == 0, 'choice': i < 4 ? 1 : null, 'answer': 1},
        },
    ],
  };

  testWidgets('結果の絞り込みは、まちがえた と 未回答 を分けて数える', (tester) async {
    await tester.pumpWidget(MaterialApp(home: MockResultScreen(result: result())));
    await tester.pump();
    expect(find.text('すべて 50'), findsOneWidget);
    expect(find.text('まちがえた 3'), findsOneWidget);
    expect(find.text('未回答 46'), findsOneWidget);
  });
}
