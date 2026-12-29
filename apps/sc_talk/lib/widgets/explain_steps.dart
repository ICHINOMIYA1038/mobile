import '../models/core.dart';

/// 答えたあとの解説の段（結論・根拠・ひっかけ・覚え方）。
/// サーバーの解説は1つの文（「正しい。…。…。」）なので、文の頭の判定と、文の中の言葉で振り分ける。
/// 中身は解説の文と根拠の条文だけで、足したり書き換えたりしない。当てはまる文が無い段は null（画面に出さない）。
class ExplainSteps {
  const ExplainSteps({required this.verdict, required this.conclusion, this.basis, this.trap, this.memo});

  /// 「正しい」「誤り」など、解説の最初の判定（無ければ空）
  final String verdict;

  /// 結論の本文（ひっかけ・覚え方に回した文を除いた残り）
  final String conclusion;

  /// 根拠の条文（例「宅建業法3条2項」）
  final String? basis;
  final String? trap;
  final String? memo;

  static const _verdicts = ['正しい', '誤り', '適当', '不適当', '適切', '不適切'];
  static const _trapWords = ['ひっかけ', '引っかけ', '混同', '注意', '間違えやすい', 'まちがえやすい', '紛らわし', 'まぎらわし'];
  static const _memoWords = ['覚え', '語呂', 'ゴロ', 'そろえて', 'セットで'];

  factory ExplainSteps.of(Graded g) => ExplainSteps.fromText(g.explanation, g.reference);

  /// 本試験形式の問（item-answer の explanation）からも同じ段に分ける
  factory ExplainSteps.fromText(String explanation, [String reference = '']) {
    final text = explanation.trim();
    final sentences = <String>[];
    for (final m in RegExp(r'[^。]+。?').allMatches(text)) {
      final s = m.group(0)!.trim();
      if (s.isNotEmpty) sentences.add(s);
    }
    var verdict = '';
    if (sentences.isNotEmpty) {
      final head = sentences.first.replaceAll('。', '');
      if (_verdicts.contains(head)) {
        verdict = head;
        sentences.removeAt(0);
      }
    }
    final trap = <String>[];
    final memo = <String>[];
    final rest = <String>[];
    for (final s in sentences) {
      if (_memoWords.any(s.contains)) {
        memo.add(s);
      } else if (_trapWords.any(s.contains)) {
        trap.add(s);
      } else {
        rest.add(s);
      }
    }
    // 振り分けで結論が空になるときは、最初の文を結論に戻す
    if (rest.isEmpty && (trap.isNotEmpty || memo.isNotEmpty)) rest.add((trap.isNotEmpty ? trap : memo).removeAt(0));
    String? join(List<String> l) => l.isEmpty ? null : l.join();
    final ref = reference.trim();
    return ExplainSteps(
      verdict: verdict,
      conclusion: rest.join(),
      basis: ref.isEmpty ? null : ref,
      trap: join(trap),
      memo: join(memo),
    );
  }
}
