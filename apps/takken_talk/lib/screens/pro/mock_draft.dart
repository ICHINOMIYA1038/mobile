import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 解いている途中の 4択の模擬試験。マークするたびに端末に残す（iOS がアプリを終了させても、答えが消えないように）。
/// サーバーは出すまで答えを持たないので、端末が答えの正本。サーバーの open（時間内の解きかけ）は問と時間だけ。
class MockDraft {
  const MockDraft({required this.userId, required this.exam, required this.startedAtMs, required this.answers, this.flagged = const {}});

  final String userId;

  /// `POST /mock4`（または `GET /mock4/<id>`）の返り値（id・seconds・minutes・questions）
  final Map<String, dynamic> exam;

  /// exam を受け取った時刻（端末の時計）。残り時間は exam['seconds'] からここを起点に減らす
  final int startedAtMs;

  /// 問の id → 1〜4（null はまだ）
  final Map<String, int?> answers;

  /// 見直しの印を付けた問の id
  final Set<String> flagged;

  /// 以前の ○× の模擬試験の記録（形が違うので読まずに消す）
  static const _oldPref = 'mock_draft';
  static const _pref = 'mock4_draft';

  String get id => exam['id'] as String? ?? '';

  /// 受け取ったときの残り秒
  int get limitSeconds => (exam['seconds'] as num?)?.toInt() ?? 7200;

  /// 制限時間（全体の秒）
  int get totalSeconds => ((exam['minutes'] as num?)?.toInt() ?? 120) * 60;
  int get answeredCount => answers.values.where((a) => a != null).length;
  int leftSeconds(DateTime now) => (limitSeconds - now.difference(DateTime.fromMillisecondsSinceEpoch(startedAtMs)).inSeconds).clamp(0, limitSeconds);

  /// 始めてからかかった秒（サーバーに送る）
  int spentSeconds(DateTime now) => (totalSeconds - leftSeconds(now)).clamp(0, totalSeconds);

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pref, jsonEncode({'userId': userId, 'exam': exam, 'startedAtMs': startedAtMs, 'answers': answers, 'flagged': flagged.toList()}));
  }

  /// 別の学習者のものや、読めないものは無かったことにする
  static Future<MockDraft?> load(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_oldPref)) await prefs.remove(_oldPref);
    final raw = prefs.getString(_pref);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['userId'] != userId) return null;
      return MockDraft(
        userId: j['userId'] as String,
        exam: (j['exam'] as Map).cast<String, dynamic>(),
        startedAtMs: (j['startedAtMs'] as num).toInt(),
        answers: {for (final e in (j['answers'] as Map).entries) e.key as String: (e.value as num?)?.toInt()},
        flagged: {...((j['flagged'] as List?) ?? const []).cast<String>()},
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pref);
    await prefs.remove(_oldPref);
  }
}
