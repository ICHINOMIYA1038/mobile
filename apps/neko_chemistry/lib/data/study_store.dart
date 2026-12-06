import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// テストの日と範囲。テストの日が未定なら [testDate] は null。
class TestPlan {
  const TestPlan({this.testDate, this.units = const {}});

  final DateTime? testDate;

  /// 範囲の単元。空なら全単元。
  final Set<String> units;

  Map<String, dynamic> toJson() => {
    'testDate': testDate == null ? null : dateKey(testDate!),
    'units': units.toList(),
  };

  factory TestPlan.fromJson(Map<String, dynamic> json) {
    final raw = json['testDate'] as String?;
    return TestPlan(
      testDate: raw == null ? null : DateTime.tryParse(raw),
      units: ((json['units'] as List?) ?? const []).cast<String>().toSet(),
    );
  }
}

/// 間違えた問題の出し直しの段。1 = 翌日、2 = 3 日後、3 = 7 日後。
class ReviewCard {
  const ReviewCard({required this.stage, required this.due});

  final int stage;
  final DateTime due;
}

/// 今日の 12 問。日付が変わると作り直す。
class DailySet {
  const DailySet({
    required this.date,
    required this.ids,
    required this.reviewIds,
    this.answered = const [],
    this.correct = 0,
    this.extraRounds = 0,
  });

  final String date;
  final List<String> ids;

  /// [ids] のうち「苦手の戻り」として選んだもの。
  final Set<String> reviewIds;
  final List<String> answered;
  final int correct;

  /// 12 問を終えたあとに「もう 12 問」を何回足したか。
  final int extraRounds;

  bool get isDone => ids.isNotEmpty && answered.length >= ids.length;
  List<String> get remaining => [
    for (final id in ids)
      if (!answered.contains(id)) id,
  ];

  Map<String, dynamic> toJson() => {
    'date': date,
    'ids': ids,
    'reviewIds': reviewIds.toList(),
    'answered': answered,
    'correct': correct,
    'extraRounds': extraRounds,
  };

  factory DailySet.fromJson(Map<String, dynamic> json) => DailySet(
    date: json['date'] as String,
    ids: (json['ids'] as List).cast<String>(),
    reviewIds: ((json['reviewIds'] as List?) ?? const [])
        .cast<String>()
        .toSet(),
    answered: ((json['answered'] as List?) ?? const []).cast<String>(),
    correct: (json['correct'] as num?)?.toInt() ?? 0,
    extraRounds: (json['extraRounds'] as num?)?.toInt() ?? 0,
  );
}

String dateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// テストの計画・出し直し・今日の 12 問・計算トレーナーの記録を端末に保存する。
/// 進捗（ProgressRepository）とは鍵を分け、既存の記録の形を変えない。
class StudyStore {
  static const _planKey = 'test_plan_v1';
  static const _srsKey = 'srs_v1';
  static const _seenKey = 'seen_v1';
  static const _dailyKey = 'daily_v1';
  static const _calcKey = 'calc_solved_v1';
  static const _migratedKey = 'srs_migrated_v1';

  /// 出し直しの間隔（日）。段 1→2→3 と進み、段 3 で正解すると卒業。
  static const intervals = [1, 3, 7];

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<Map<String, dynamic>> _readMap(String key) async {
    try {
      final raw = (await _prefs).getString(key);
      if (raw == null) return {};
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeMap(String key, Map<String, dynamic> value) async {
    try {
      await (await _prefs).setString(key, jsonEncode(value));
    } catch (_) {
      // 保存できなくても学習は続けられる。
    }
  }

  /// 読み書きを直列化する（回答が続けて届いても記録が消えないように）。
  Future<void> _queue = Future.value();
  Future<T> _serialized<T>(Future<T> Function() op) {
    final result = _queue.then((_) => op());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  // ---- テストの計画 ----

  Future<TestPlan?> loadPlan() async {
    final map = await _readMap(_planKey);
    if (map.isEmpty) return null;
    return TestPlan.fromJson(map);
  }

  Future<void> savePlan(TestPlan plan) => _writeMap(_planKey, plan.toJson());

  // ---- 出し直し ----

  Future<Map<String, ReviewCard>> loadReviews() async {
    final map = await _readMap(_srsKey);
    return map.map((id, v) {
      final m = (v as Map).cast<String, dynamic>();
      return MapEntry(
        id,
        ReviewCard(
          stage: (m['s'] as num).toInt(),
          due: DateTime.parse(m['due'] as String),
        ),
      );
    });
  }

  /// 前の版で記録した「苦手」を、今日の出し直しに入れる（1 回だけ）。
  Future<void> migrateWeak(Set<String> weakIds, {DateTime? now}) =>
      _serialized(() async {
        final prefs = await _prefs;
        if (prefs.getBool(_migratedKey) ?? false) return;
        final map = await _readMap(_srsKey);
        final today = dateKey(now ?? DateTime.now());
        for (final id in weakIds) {
          map.putIfAbsent(id, () => {'s': 1, 'due': today});
        }
        await _writeMap(_srsKey, map);
        await prefs.setBool(_migratedKey, true);
      });

  /// 1 問の結果で出し直しの段と、最後の正誤を更新する。
  Future<void> recordAnswer(String id, bool correct, {DateTime? now}) =>
      _serialized(() async {
        final today = dayOnly(now ?? DateTime.now());
        final srs = await _readMap(_srsKey);
        final current = srs[id] as Map?;
        if (!correct) {
          srs[id] = {
            's': 1,
            'due': dateKey(today.add(Duration(days: intervals[0]))),
          };
        } else if (current != null) {
          final stage = (current['s'] as num).toInt();
          if (stage >= intervals.length) {
            srs.remove(id);
          } else {
            srs[id] = {
              's': stage + 1,
              'due': dateKey(today.add(Duration(days: intervals[stage]))),
            };
          }
        }
        await _writeMap(_srsKey, srs);

        final seen = await _readMap(_seenKey);
        seen[id] = correct;
        await _writeMap(_seenKey, seen);
      });

  /// 一度でも解いた問題と、その最後の正誤。
  Future<Map<String, bool>> loadSeen() async {
    final map = await _readMap(_seenKey);
    return map.map((k, v) => MapEntry(k, v == true));
  }

  // ---- 今日の 12 問 ----

  Future<DailySet?> loadDaily() async {
    final map = await _readMap(_dailyKey);
    if (map.isEmpty) return null;
    try {
      return DailySet.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDaily(DailySet set) => _writeMap(_dailyKey, set.toJson());

  Future<void> markDailyAnswered(String id, bool correct) =>
      _serialized(() async {
        final set = await loadDaily();
        if (set == null || !set.ids.contains(id) || set.answered.contains(id)) {
          return;
        }
        await saveDaily(
          DailySet(
            date: set.date,
            ids: set.ids,
            reviewIds: set.reviewIds,
            answered: [...set.answered, id],
            correct: set.correct + (correct ? 1 : 0),
            extraRounds: set.extraRounds,
          ),
        );
      });

  // ---- 計算トレーナー ----

  Future<Set<String>> loadCalcSolved() async {
    final map = await _readMap(_calcKey);
    return ((map['ids'] as List?) ?? const []).cast<String>().toSet();
  }

  Future<void> markCalcSolved(String id) => _serialized(() async {
    final solved = await loadCalcSolved();
    solved.add(id);
    await _writeMap(_calcKey, {'ids': solved.toList()});
  });

  Future<void> resetAll() async {
    try {
      final prefs = await _prefs;
      for (final k in [_planKey, _srsKey, _seenKey, _dailyKey, _calcKey]) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }
}
