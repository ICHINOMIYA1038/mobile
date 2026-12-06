/// 猫の育ち具合。正解数と、続けた日数（いちばん長かった連続日数）で決まる。
class CatGrowth {
  const CatGrowth({
    required this.level,
    required this.points,
    required this.currentStreak,
  });

  /// 段階の名前と、その段階に必要なポイント。
  static const stages = <(String, int)>[
    ('こねこ', 0),
    ('見習い', 20),
    ('助手', 60),
    ('研究員', 150),
    ('先生', 300),
    ('博士', 500),
  ];

  /// 続けた 1 日は正解 5 問ぶん。
  static const pointsPerStreakDay = 5;

  factory CatGrowth.from({
    required int totalCorrect,
    required int bestStreak,
    required int currentStreak,
  }) {
    final points = totalCorrect + bestStreak * pointsPerStreakDay;
    var level = 0;
    for (var i = 0; i < stages.length; i++) {
      if (points >= stages[i].$2) level = i;
    }
    return CatGrowth(
      level: level,
      points: points,
      currentStreak: currentStreak,
    );
  }

  final int level;
  final int points;
  final int currentStreak;

  String get name => stages[level].$1;
  bool get isMax => level >= stages.length - 1;
  int? get nextAt => isMax ? null : stages[level + 1].$2;
  String? get nextName => isMax ? null : stages[level + 1].$1;

  /// 次の段階までの進み具合（0〜1）。
  double get progress {
    if (isMax) return 1;
    final from = stages[level].$2;
    return ((points - from) / (nextAt! - from)).clamp(0, 1).toDouble();
  }

  /// 猫の大きさ（こねこ 0.62 → 博士 1.0）。
  double get scale => 0.62 + 0.076 * level;

  /// 続けていれば目を細めた顔。
  bool get happy => currentStreak > 0;

  /// 7 日以上つづいていれば頭にハート。
  bool get heart => currentStreak >= 7;
}
