import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api/client.dart';

/// 日本時間の日付（YYYY-MM-DD）。サイトの jstDay と同じ。1日の区切りは日本時間の0時
String jstDay([DateTime? now]) => (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9)).toIso8601String().substring(0, 10);

/// 今日の分（端末に残す）。問は本試験形式の四答択一（items/{set} の形のまま）、答え合わせの結果は問の id ごと
class TodaySession {
  TodaySession({required this.userId, required this.day, required this.items, Map<String, Map<String, dynamic>>? results, this.review = 0})
      : results = results ?? {};

  final String userId;
  final String day;
  final List<Map<String, dynamic>> items;

  /// 問の id → item-answer の結果（choice・answer・explanation・optionNotes）
  final Map<String, Map<String, dynamic>> results;

  /// 頭に入れた「前にまちがえた問」の数
  final int review;

  int get answered => items.where((i) => results.containsKey(i['id'])).length;
  int get correct => items.where((i) => results[i['id']]?['correct'] == true).length;
  bool get complete => items.isNotEmpty && answered == items.length;

  Map<String, dynamic> toJson() => {'day': day, 'items': items, 'results': results, 'review': review};

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(Today.storageKey(userId), jsonEncode(toJson()));

  /// 端末に残した今日の分。日付が違う・形が崩れていれば null
  static Future<TodaySession?> stored(String userId, String day) async {
    try {
      final text = (await SharedPreferences.getInstance()).getString(Today.storageKey(userId));
      if (text == null) return null;
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (j['day'] != day) return null;
      final items = (j['items'] as List).map((e) => (e as Map).cast<String, dynamic>()).toList();
      final ids = items.map((i) => i['id']).toSet();
      final results = (j['results'] as Map).map((k, v) => MapEntry(k as String, (v as Map).cast<String, dynamic>()));
      if (items.isEmpty || items.length > Today.sizes.last || ids.length != items.length || !results.keys.every(ids.contains)) return null;
      return TodaySession(userId: userId, day: day, items: items, results: results, review: (j['review'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return null;
    }
  }
}

/// ホームの「今日の10問」。基礎編の四答択一から組む。前にまちがえた問を少し頭に入れ、残りはまだ解いていない問（カリキュラムの章の順）。
/// 組んだ問は日付ごとに端末に残し、1日のあいだは入れ替えない。
/// （宅建アプリの today.dart と同じ考え方。FP1 は本試験の基礎編が四答択一なので、○×ではなく四答択一で組む）
class Today {
  Today._();

  static const sizes = [5, 10, 20];
  static const defaultSize = 10;
  static const _prefSize = 'today_size';
  static const _prefOnboarded = 'onboarding_done';
  static String storageKey(String userId) => 'fp1_today_$userId';
  static String _doneKey(String userId) => 'fp1_today_done_$userId';

  /// 四答択一の形（個数・組合せも選択肢から1つ選ぶ）
  static const choiceFormats = {'choice', 'count', 'combination'};

  /// 今日の分に入れる問か（基礎編の四答択一。設例の問は入れない）
  static bool isChoice(Map<String, dynamic> it) => choiceFormats.contains(it['format']) && it['caseId'] == null && ((it['options'] as List?)?.isNotEmpty ?? false);

  static Future<int> size() async {
    try {
      final v = (await SharedPreferences.getInstance()).getInt(_prefSize);
      return sizes.contains(v) ? v! : defaultSize;
    } catch (_) {
      return defaultSize;
    }
  }

  static Future<void> setSize(int n) async => (await SharedPreferences.getInstance()).setInt(_prefSize, n);

  /// 次の学科試験の目安（サーバーの日付が無いとき）。例年 1 月・5 月は第4日曜日、9 月は第2日曜日
  /// （2024-09-08・2025-01-26・2025-05-25・2025-09-14・2026-01-25 など）
  static DateTime guessExamDay(DateTime today) {
    DateTime sunday(int y, int m, int nth) {
      final first = DateTime(y, m, 1);
      return first.add(Duration(days: (7 - first.weekday) % 7 + 7 * (nth - 1)));
    }

    for (var y = today.year; y <= today.year + 1; y++) {
      for (final (m, nth) in const [(1, 4), (5, 4), (9, 2)]) {
        final d = sunday(y, m, nth);
        if (!d.isBefore(today)) return d;
      }
    }
    return sunday(today.year + 2, 1, 4);
  }

  static Future<bool> onboarded() async => (await SharedPreferences.getInstance()).getBool(_prefOnboarded) == true;
  static Future<void> markOnboarded() async => (await SharedPreferences.getInstance()).setBool(_prefOnboarded, true);

  /// 目安の時間（四答択一は1問 約1分半）
  static int minutes(int n) => (n * 1.5).round().clamp(1, 99);

  /// 頭に入れる「前にまちがえた問」の数
  static int reviewCount(int size) => (size / 3).floor().clamp(1, 5);

  /// 今日の分。端末に残っていればそれを、無ければ組んで残す。組めなければ null
  static Future<TodaySession?> load(ApiClient api, {required List<String> chapterOrder, Map<String, dynamic>? index}) async {
    final userId = api.userId;
    if (userId == null) return null;
    final day = jstDay();
    final saved = await TodaySession.stored(userId, day);
    if (saved != null) return saved;
    final s = await compose(api, userId: userId, day: day, size: await size(), chapterOrder: chapterOrder, index: index);
    await s?.save();
    return s;
  }

  /// まちがえた問（items/wrong）→ まだ解いていない問（章の順。items/{章}）で [size] 問にする
  static Future<TodaySession?> compose(
    ApiClient api, {
    required String userId,
    required String day,
    required int size,
    required List<String> chapterOrder,
    Map<String, dynamic>? index,
  }) async {
    final picked = <Map<String, dynamic>>[];
    final ids = <String>{};
    void add(Iterable<Map<String, dynamic>> its, int upTo) {
      for (final it in its) {
        final id = it['id'] as String?;
        if (picked.length >= upTo) return;
        if (id == null || ids.contains(id) || !isChoice(it)) continue;
        ids.add(id);
        picked.add(it);
      }
    }

    try {
      final wrong = await api.itemSet('wrong');
      add(_items(wrong), reviewCount(size));
    } catch (_) {
      // まちがえた問が読めなくても、新しい問で組む
    }
    final review = picked.length;
    // 章ごとの数（answered < total の章だけ開く）。無ければ章の順に開いてみる
    final counts = {for (final c in (index?['chapters'] as List?) ?? const []) (c as Map)['key'] as String: c.cast<String, dynamic>()};
    final order = [...chapterOrder.where((id) => counts.isEmpty || counts.containsKey(id)), ...counts.keys.where((k) => !chapterOrder.contains(k))];
    var opened = 0;
    for (final ch in order) {
      if (picked.length >= size || opened >= 8) break;
      final c = counts[ch];
      if (c != null && ((c['answered'] as num?) ?? 0) >= ((c['total'] as num?) ?? 0)) continue;
      opened++;
      try {
        final set = await api.itemSet(ch);
        add(_items(set).where((it) => it['lastScore'] == null), size);
      } catch (_) {
        break;
      }
    }
    if (picked.isEmpty) return null;
    return TodaySession(userId: userId, day: day, items: picked, review: review);
  }

  static List<Map<String, dynamic>> _items(Map<String, dynamic> set) => ((set['items'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();

  /// 基礎編（四答択一）の問の数と、答えた数（items の sittings の「…-kiso」を足す）
  static (int answered, int total) kisoProgress(Map<String, dynamic>? index) {
    var a = 0;
    var t = 0;
    for (final s in (index?['sittings'] as List?) ?? const []) {
      final m = (s as Map).cast<String, dynamic>();
      if (!(m['key'] as String? ?? '').endsWith('-kiso')) continue;
      a += (m['answered'] as num?)?.toInt() ?? 0;
      t += (m['total'] as num?)?.toInt() ?? 0;
    }
    return (a, t);
  }

  /// 今日の分を終えた日（新しい順、最大60日）
  static Future<List<String>> doneDays(String userId) async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(_doneKey(userId)) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// 終えた日に足す。初めて足したら true
  static Future<bool> markDone(String userId, String day) async {
    final prefs = await SharedPreferences.getInstance();
    final days = prefs.getStringList(_doneKey(userId)) ?? <String>[];
    if (days.contains(day)) return false;
    final next = ([day, ...days]..sort((a, b) => b.compareTo(a))).take(60).toList();
    await prefs.setStringList(_doneKey(userId), next);
    return true;
  }

  /// 「今日の N 問」を終えたお祝いを、その日にもう出したか。初めてなら true（出してよい）
  static Future<bool> markCheered(String userId, String day) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'fp1_today_cheered_$userId';
    if (prefs.getString(key) == day) return false;
    await prefs.setString(key, day);
    return true;
  }

  /// 続けた日数。今日か昨日から数える（今日がまだでも、昨日までの続きは切らない）
  static int streak(List<String> days, String today) {
    final set = days.toSet();
    var d = DateTime.parse(today);
    if (!set.contains(today)) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (set.contains(ymd(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  static String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 毎日 [perDay] 問で残りを解くと、1周し終わる日
  static DateTime? finishDay(String today, {required int total, required int seen, required int perDay}) {
    if (total <= 0 || perDay <= 0) return null;
    final left = (total - seen).clamp(0, total);
    return DateTime.parse(today).add(Duration(days: (left / perDay).ceil()));
  }

  static Future<void> clear(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey(userId));
    await prefs.remove(_doneKey(userId));
  }
}
