/// 日本語の答えを、語の途中で折り返さないようにする。
///
/// Flutter は日本語をどの字の間でも折り返すので、「風車職人」が「風｜車職人」と割れる。
/// 「の」「・」と空白の後ろだけを折り返してよい所にし、それ以外の字の間には
/// 折り返さない印（U+2060 WORD JOINER）を挟む。1 つの句が 1 行に収まらないときは、
/// Flutter がその句の中で折り返す。
String keepPhrases(String text) {
  const joiner = '⁠';
  final out = StringBuffer();
  final chars = text.characters;
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    out.write(c);
    if (i == chars.length - 1) break;
    if (c == 'の' || c == '・' || c == ' ' || c == '　') continue;
    out.write(joiner);
  }
  return out.toString();
}

extension on String {
  List<String> get characters => runes.map(String.fromCharCode).toList();
}
