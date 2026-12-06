import '../models/maker_result.dart';
import 'maker_engine.dart';
import 'seeded_random.dart';

/// カードのレア度。名前だけで決まる（同じ名前なら同じレア度）。
enum Rarity { n, r, sr, ssr }

extension RarityInfo on Rarity {
  String get label => switch (this) {
    Rarity.n => 'N',
    Rarity.r => 'R',
    Rarity.sr => 'SR',
    Rarity.ssr => 'SSR',
  };

  int get stars => switch (this) {
    Rarity.n => 2,
    Rarity.r => 3,
    Rarity.sr => 4,
    Rarity.ssr => 5,
  };
}

/// 100 分率の出やすさ。N 25・R 35・SR 26・SSR 14。
/// SSR が出ると友達の名前も試したくなるよう、やや多めにしている。
Rarity rarityFor(String name) {
  final roll = stableHash('rarity::${name.trim()}') % 100;
  if (roll < 25) return Rarity.n;
  if (roll < 60) return Rarity.r;
  if (roll < 86) return Rarity.sr;
  return Rarity.ssr;
}

/// 二つ名・前世・脳内を 1 枚にまとめたカード。
///
/// 3 つとも「もう一度」をしない最初の結果（rerollNonce 0）を使うので、
/// 同じ名前なら何度引いても同じカードになる。
class NameCard {
  const NameCard({
    required this.name,
    required this.rarity,
    required this.number,
    required this.futatsuna,
    required this.zensei,
    required this.nounai,
  });

  factory NameCard.forName(String input) {
    final name = input.trim();
    return NameCard(
      name: name,
      rarity: rarityFor(name),
      number: stableHash('number::$name') % 10000,
      futatsuna: generateMakerResult(
        category: MakerCategory.futatsuna,
        input: name,
      ),
      zensei: generateMakerResult(category: MakerCategory.zensei, input: name),
      nounai: generateMakerResult(category: MakerCategory.nounai, input: name),
    );
  }

  final String name;
  final Rarity rarity;

  /// カードの通し番号（0〜9999）。飾り。
  final int number;
  final MakerResult futatsuna;
  final MakerResult zensei;
  final MakerResult nounai;

  String get numberLabel => 'No.${number.toString().padLeft(4, '0')}';

  /// 二つ名を「〜の」と後ろに分ける（カードでは 2 行に組む）。
  (String, String) get titleLines {
    final title = futatsuna.answer;
    final i = title.indexOf('の');
    if (i <= 0 || i == title.length - 1) return (title, '');
    return (title.substring(0, i + 1), title.substring(i + 1));
  }

  /// 脳内の 4 語の平均（0 = 理性、1 = 本能）。
  double get instinct {
    final k = nounai.keywords;
    if (k.isEmpty) return 0.5;
    return k.map((e) => e.instinctRatio).reduce((a, b) => a + b) / k.length;
  }
}
