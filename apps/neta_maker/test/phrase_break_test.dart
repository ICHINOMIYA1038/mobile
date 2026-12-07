import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/logic/phrase_break.dart';

void main() {
  test('「の」の後ろだけを折り返せる所にする', () {
    expect(
      keepPhrases('室町時代の街の風車職人'),
      '室⁠町⁠時⁠代⁠の'
      '街⁠の'
      '風⁠車⁠職⁠人',
    );
    expect(keepPhrases('A・B'), 'A⁠・B');
    expect(keepPhrases(''), '');
  });

  testWidgets('狭い幅でも「風車職人」の途中で折り返さない', (tester) async {
    const style = TextStyle(fontSize: 20);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 150,
            child: Text(keepPhrases('室町時代の街の風車職人'), style: style),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    // 「風」と「車」は同じ行にある。
    final text = keepPhrases('室町時代の街の風車職人');
    final kaze = text.indexOf('風');
    final kuruma = text.indexOf('車');
    final kazeBox = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: kaze, extentOffset: kaze + 1),
        )
        .first;
    final kurumaBox = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: kuruma, extentOffset: kuruma + 1),
        )
        .first;
    expect(kazeBox.top, kurumaBox.top);
  });
}
