import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/logic/maker_engine.dart';
import 'package:neta_maker/logic/name_card.dart';
import 'package:neta_maker/logic/party.dart';
import 'package:neta_maker/models/maker_result.dart';

void main() {
  test('同じ名前なら同じカード（前後の空白は無視）', () {
    final a = NameCard.forName('けんた');
    final b = NameCard.forName('  けんた ');
    expect(b.rarity, a.rarity);
    expect(b.number, a.number);
    expect(b.futatsuna.answer, a.futatsuna.answer);
    expect(b.zensei.answer, a.zensei.answer);
    expect(b.nounai.answer, a.nounai.answer);
  });

  test('カードの中身は、単体の診断の最初の結果と同じ', () {
    final card = NameCard.forName('さくら');
    expect(
      card.zensei.answer,
      generateMakerResult(category: MakerCategory.zensei, input: 'さくら').answer,
    );
  });

  test('二つ名は「〜の」と後ろの 2 行に分かれる', () {
    for (final n in ['a', 'b', 'たろう', 'はなこ', 'こはる']) {
      final (first, second) = NameCard.forName(n).titleLines;
      expect(first.endsWith('の'), isTrue, reason: n);
      expect(second, isNotEmpty, reason: n);
    }
  });

  test('レア度は 4 種とも出て、SSR は少なめ', () {
    final counts = {for (final r in Rarity.values) r: 0};
    for (var i = 0; i < 4000; i++) {
      counts[rarityFor('name$i')] = counts[rarityFor('name$i')]! + 1;
    }
    for (final r in Rarity.values) {
      expect(counts[r]! > 200, isTrue, reason: '$r: ${counts[r]}');
    }
    expect(counts[Rarity.ssr]! < counts[Rarity.r]!, isTrue);
  });

  test('パーティは入れた順に関係なく同じ結果、役割は重ならない', () {
    final a = generateParty(['けんた', 'はなこ', 'さくら', 'こはる']);
    final b = generateParty(['こはる', 'さくら', 'けんた', 'はなこ']);
    expect(b.verdict, a.verdict);
    final roleA = {for (final m in a.members) m.card.name: m.role};
    final roleB = {for (final m in b.members) m.card.name: m.role};
    expect(roleB, roleA);
    expect(roleA.values.toSet().length, 4);
    expect({b.bestPair.$1, b.bestPair.$2}, {a.bestPair.$1, a.bestPair.$2});
    // 表示は入れた順。
    expect(b.members.first.card.name, 'こはる');
  });

  test('パーティの二つ名はカードと同じ', () {
    final p = generateParty(['けんた', 'はなこ']);
    expect(
      p.members.first.card.futatsuna.answer,
      NameCard.forName('けんた').futatsuna.answer,
    );
  });

  test('空欄と重複を除く', () {
    expect(cleanPartyNames([' a ', '', 'a', 'b', '  ']), ['a', 'b']);
  });
}
