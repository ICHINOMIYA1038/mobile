import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:takken_talk/widgets/rich_text.dart';

/// AI の返答が流れてくる途中でも、`**` や `==` の印が画面に出ない
void main() {
  Future<String> shown(WidgetTester tester, String text) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RichBody(text))));
    return tester.widget<RichText>(find.byType(RichText).first).text.toPlainText();
  }

  Future<bool> boldAt(WidgetTester tester, String text, String word) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RichBody(text))));
    var bold = false;
    tester.widget<RichText>(find.byType(RichText).first).text.visitChildren((s) {
      if (s is TextSpan && s.text == word && s.style?.fontWeight == FontWeight.w700) bold = true;
      return true;
    });
    return bold;
  }

  testWidgets('閉じた印は太字・マーカーにして、印は出さない', (tester) async {
    expect(await shown(tester, '答えは**重要事項説明**です。==2週間==以内'), '答えは重要事項説明です。2週間以内');
    expect(await boldAt(tester, '答えは**重要事項説明**です。', '重要事項説明'), isTrue);
  });

  testWidgets('流れてくる途中の、閉じていない印・届きかけの印を出さない', (tester) async {
    for (final partial in ['答えは*', '答えは**', '答えは**重要', '答えは**重要事項説明*', '答えは＊＊重要', '期間は==2週', '期間は=', '期間は＝＝2']) {
      final s = await shown(tester, partial);
      expect(s, isNot(matches(RegExp(r'[*＊=＝]'))), reason: partial);
    }
    expect(await boldAt(tester, '答えは**重要', '重要'), isTrue, reason: '閉じる前から太字で見せる');
  });

  testWidgets('対になっていない印も出さない', (tester) async {
    expect(await shown(tester, 'a**b\nc**'), 'ab\nc');
  });
}
