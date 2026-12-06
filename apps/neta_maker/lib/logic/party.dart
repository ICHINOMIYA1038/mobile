import 'name_card.dart';
import 'seeded_random.dart';

/// パーティ診断に入れられる人数。
const partyMinMembers = 2;
const partyMaxMembers = 4;

const _roles = ['前衛', '魔法', '参謀', '守り', '回復', '斥候', '召喚', '遊撃'];

// 「このパーティは」に続く一言。悪口にならない、みんなで笑える癖だけにする。
const _verdicts = [
  '夜にだけ強い',
  '朝がとても弱い',
  'ボスの前で必ず寄り道する',
  '宝箱を全部開けるまで進まない',
  '全員が先頭を歩きたがる',
  '地図を読める人がいない',
  '回復役がいちばん攻撃的',
  '作戦会議がとにかく長い',
  '運だけでラスボスに勝つ',
  '打ち上げのほうが本番',
  '雨の日に本気を出す',
  '迷うと全員が別の道へ行く',
  'パーティ名を決めるのに3日かかる',
  '3回目の挑戦で必ず勝つ',
  '誰かが必ず忘れ物をする',
  '休憩所から出られない',
  '最初の村でレベルを上げすぎる',
  '敵とすぐ仲良くなる',
  '伝説の装備より見た目を選ぶ',
  '隠し通路をすぐ見つける',
  'おやつの時間だけは守る',
  '負けても楽しそう',
  'ピンチになるほど笑い出す',
  '寄り道で世界を救う',
];

class PartyMember {
  const PartyMember({required this.card, required this.role});

  final NameCard card;
  final String role;
}

class PartyResult {
  const PartyResult({
    required this.members,
    required this.verdict,
    required this.bestPair,
  });

  /// 入れた順のまま。
  final List<PartyMember> members;
  final String verdict;

  /// 最強の組（2 人の名前）。
  final (String, String) bestPair;
}

/// 入れた名前の空欄と重複を除く。
List<String> cleanPartyNames(Iterable<String> raw) {
  final seen = <String>{};
  return [
    for (final n in raw.map((e) => e.trim()))
      if (n.isNotEmpty && seen.add(n)) n,
  ];
}

/// 同じ顔ぶれなら、入れた順に関係なく同じ結果になる。
/// 二つ名は二つ名カードと同じもの（カードとパーティで食い違わない）。
PartyResult generateParty(List<String> names) {
  final cleaned = cleanPartyNames(names);
  assert(
    cleaned.length >= partyMinMembers && cleaned.length <= partyMaxMembers,
  );
  final sorted = [...cleaned]..sort();
  final random = seededRandomFor(
    category: 'party',
    input: sorted.join('\u0001'),
  );

  final roles = pickDistinct(random, _roles, sorted.length);
  final roleOf = {for (var i = 0; i < sorted.length; i++) sorted[i]: roles[i]};
  final verdict = _verdicts[random.nextInt(_verdicts.length)];

  final pairs = <(String, String)>[
    for (var i = 0; i < sorted.length; i++)
      for (var j = i + 1; j < sorted.length; j++) (sorted[i], sorted[j]),
  ];
  final pair = pairs[random.nextInt(pairs.length)];
  // 表示は入れた順に合わせる。
  final best = cleaned.indexOf(pair.$1) <= cleaned.indexOf(pair.$2)
      ? pair
      : (pair.$2, pair.$1);

  return PartyResult(
    members: [
      for (final n in cleaned)
        PartyMember(card: NameCard.forName(n), role: roleOf[n]!),
    ],
    verdict: verdict,
    bestPair: best,
  );
}
