import 'package:flutter_test/flutter_test.dart';
import 'package:neko_chemistry/data/calc_problems.dart';

/// + - * / ( ) と 1.2e23 の形の数だけを読む、小さな計算器。
double _eval(String src) {
  var i = 0;
  final s = src.replaceAll(' ', '');
  late double Function() expr;

  double number() {
    final m = RegExp(r'\d+(\.\d+)?(e-?\d+)?').matchAsPrefix(s, i);
    if (m == null) throw FormatException('数が読めない: $s @ $i');
    i = m.end;
    return double.parse(m.group(0)!);
  }

  double factor() {
    if (s[i] == '(') {
      i++;
      final v = expr();
      i++; // ')'
      return v;
    }
    return number();
  }

  double term() {
    var v = factor();
    while (i < s.length && (s[i] == '*' || s[i] == '/')) {
      final op = s[i++];
      final r = factor();
      v = op == '*' ? v * r : v / r;
    }
    return v;
  }

  expr = () {
    var v = term();
    while (i < s.length && (s[i] == '+' || s[i] == '-')) {
      final op = s[i++];
      final r = term();
      v = op == '+' ? v + r : v - r;
    }
    return v;
  };
  final v = expr();
  if (i != s.length) throw FormatException('読み残し: $s @ $i');
  return v;
}

/// 画面に出す式（0.50 × 6.0×10²³ など）を計算器の式に直す。
String _fromDisplay(String d) {
  const sup = {
    '⁰': '0', '¹': '1', '²': '2', '³': '3', '⁴': '4', //
    '⁵': '5', '⁶': '6', '⁷': '7', '⁸': '8', '⁹': '9', '⁻': '-',
  };
  var s = d.replaceAllMapped(
    RegExp('×10([⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+)'),
    (m) => 'e${m.group(1)!.split('').map((c) => sup[c]).join()}',
  );
  return s.replaceAll('×', '*').replaceAll('÷', '/');
}

void main() {
  test('問題は 20〜30 問、ID は重複しない、分野は決めたものだけ', () {
    expect(kCalcProblems.length, inInclusiveRange(20, 30));
    expect(kCalcProblems.map((p) => p.id).toSet().length, kCalcProblems.length);
    final cats = kCalcCategories.map((c) => c.id).toSet();
    for (final p in kCalcProblems) {
      expect(cats, contains(p.category), reason: p.id);
    }
    for (final c in kCalcCategories) {
      expect(
        calcProblemsOf(c.id).length,
        greaterThan(kFreeCalcPerCategory),
        reason: '${c.id} は無料の数より多くないと Pro の意味がない',
      );
    }
  });

  for (final p in kCalcProblems) {
    test('${p.id}: 正解の式を計算すると答えになる', () {
      final scale = p.exp == 0 ? 1.0 : double.parse('1e${p.exp}');
      final fromExpr = _eval(p.expr) / scale;
      expect(p.accepts(fromExpr), isTrue, reason: '${p.expr} = $fromExpr');

      // 画面に出す「数を入れた式」も同じ値になる。
      final shown =
          _eval(_fromDisplay(p.substitutions[p.substitution])) / scale;
      expect(
        p.accepts(shown),
        isTrue,
        reason: '${p.substitutions[p.substitution]} = $shown',
      );

      // 答えの表記と数値が一致する。
      expect(double.parse(p.answerText), closeTo(p.answer, 1e-9));

      // まちがいの選択肢は、正解と違う値になる（同じなら問題として成り立たない）。
      for (final (i, d) in p.substitutions.indexed) {
        if (i == p.substitution) continue;
        final v = _eval(_fromDisplay(d)) / scale;
        expect(p.accepts(v), isFalse, reason: '${p.id} の選択肢 $d');
      }

      expect(p.relations.toSet().length, p.relations.length);
      expect(p.substitutions.toSet().length, p.substitutions.length);
      expect(kCalcUnits, contains(p.unit));
    });
  }

  test('入力の許容は ±1.5%（4.48 に 4.5 は可、4.6 は不可）', () {
    final g5 = kCalcProblems.firstWhere((p) => p.id == 'g5');
    expect(g5.accepts(4.48), isTrue);
    expect(g5.accepts(4.5), isTrue);
    expect(g5.accepts(4.6), isFalse);
  });
}
