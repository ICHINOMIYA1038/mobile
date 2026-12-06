import 'dart:math';

/// ネタのレア度。引くたびに抽選する（ネタそのものには付けない）。
///
/// ネタごとに固定にすると、話したネタが後回しになる抽選や自分のネタ・表示しないテーマで
/// 母数が変わるたびに割合がずれる。引くたびの抽選なら、いつでも目安どおりの割合になる。
/// 引く回数を売る仕組みは作らない（演出の楽しみだけ）。
enum Rarity {
  n('N', 50),
  r('R', 30),
  sr('SR', 15),
  ssr('SSR', 5);

  const Rarity(this.label, this.weight);

  final String label;

  /// 出る割合の目安（合計 100）。
  final int weight;

  static final int _total = Rarity.values.fold(0, (s, r) => s + r.weight);

  /// 割合の目安どおりに 1 つ選ぶ。
  static Rarity roll(Random random) {
    var x = random.nextInt(_total);
    for (final r in Rarity.values) {
      if (x < r.weight) return r;
      x -= r.weight;
    }
    return Rarity.n;
  }
}
