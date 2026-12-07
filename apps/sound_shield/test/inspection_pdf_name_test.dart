import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:sound_shield/logic/inspection_pdf.dart';

void main() {
  // PDF に使う書体(NotoSansJP)に絵文字は無い。そのまま書くと四角(□)になる。
  final glyphs = TtfParser(
    ByteData.sublistView(
      File('assets/fonts/NotoSansJP-Regular.ttf').readAsBytesSync(),
    ),
  ).charToGlyphIndexMap;
  String name(String s) => InspectionPdf.printableName(s, glyphs.containsKey);

  test('PDF の名前から書体に無い絵文字を除く', () {
    expect(name('🏠 実家の近く 2F'), '実家の近く 2F');
    expect(name('ﾃﾗｽﾊｳｽ吉祥寺🌸'), 'ﾃﾗｽﾊｳｽ吉祥寺');
    expect(name('線路沿い🚃🚃🚃 もう一回見に行く？'), '線路沿い もう一回見に行く？');
  });

  test('日本語・英数字・記号はそのまま、何も残らなければ「物件」', () {
    expect(name('サンライズ荻窪 302（角部屋・南向き）'), 'サンライズ荻窪 302（角部屋・南向き）');
    expect(name('🏠🌸'), '物件');
  });
}
