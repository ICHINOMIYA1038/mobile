import 'package:shared_preferences/shared_preferences.dart';

/// 最近入れた名前（新しい順、6 件まで）。友達の名前を続けて引けるようにする。
/// 端末の中だけに保存し、外へは送らない。
class RecentNames {
  RecentNames._();

  static const _key = 'neta_maker_recent_names_v1';
  static const _max = 6;

  static Future<List<String>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_key) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> add(Iterable<String> names) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_key) ?? <String>[];
      for (final n in names.map((e) => e.trim()).where((e) => e.isNotEmpty)) {
        list
          ..remove(n)
          ..insert(0, n);
      }
      await prefs.setStringList(_key, list.take(_max).toList());
    } catch (_) {}
  }
}
