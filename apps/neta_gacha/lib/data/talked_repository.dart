import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/prompt.dart';

/// 「話した」の印を付けたお題の記録。
///
/// 履歴（HistoryRepository、直近に出しただけのお題）とは別に、実際に配信で話した
/// お題を覚えておく。次の抽選では話していないお題を先に出し、残り数のメーターにも使う。
/// 今日話した一覧を出すため、日付と本文も一緒に持つ。
class TalkedEntry {
  const TalkedEntry({required this.id, required this.text, required this.at});

  final String id;
  final String text;
  final DateTime at;
}

class TalkedRepository {
  static const _key = 'talked_v1';

  Future<Map<String, TalkedEntry>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, TalkedEntry>{};
      decoded.forEach((id, value) {
        final map = value as Map<String, dynamic>;
        final at = DateTime.tryParse(map['at'] as String? ?? '');
        if (at == null) return;
        result[id] = TalkedEntry(
          id: id,
          text: map['text'] as String? ?? '',
          at: at,
        );
      });
      return result;
    } catch (_) {
      // 破損していたら記録なしとして扱う。抽選が止まる方が実害が大きい。
      return {};
    }
  }

  Future<void> _save(Map<String, TalkedEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        for (final e in entries.values)
          e.id: {'text': e.text, 'at': e.at.toIso8601String()},
      }),
    );
  }

  Future<TalkedEntry> mark(Prompt prompt, {DateTime? now}) async {
    final entries = await load();
    final entry = TalkedEntry(
      id: prompt.id,
      text: prompt.text,
      at: now ?? DateTime.now(),
    );
    entries[prompt.id] = entry;
    await _save(entries);
    return entry;
  }

  Future<void> unmark(String id) async {
    final entries = await load();
    if (entries.remove(id) != null) await _save(entries);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
