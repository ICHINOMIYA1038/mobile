import 'package:shared_preferences/shared_preferences.dart';

import 'api/client.dart';
import 'state/app_state.dart';
import 'study_draft.dart';

/// ホームの「今日の10問」。サーバーの今日の3問（初日ははじめの3問、2日目からはまちがえた問題・復習の時期の問題）に、
/// まだ解いていない問題を足して1日の量にそろえる。組んだ問題は日付ごとに端末に残し、1日のあいだは入れ替えない。
class Today {
  Today._();

  static const sizes = [5, 10, 20];
  static const defaultSize = 10;
  static const _prefSize = 'today_size';
  static const _prefOnboarded = 'onboarding_done';
  static String storageKey(String userId) => 'study_today_$userId';
  static String _doneKey(String userId) => 'study_today_done_$userId';

  /// 1日の量（初回に選ぶ。5・10・20問）
  static Future<int> size() async {
    try {
      final v = (await SharedPreferences.getInstance()).getInt(_prefSize);
      return sizes.contains(v) ? v! : defaultSize;
    } catch (_) {
      return defaultSize;
    }
  }

  static Future<void> setSize(int n) async => (await SharedPreferences.getInstance()).setInt(_prefSize, n);

  static Future<bool> onboarded() async => (await SharedPreferences.getInstance()).getBool(_prefOnboarded) == true;
  static Future<void> markOnboarded() async => (await SharedPreferences.getInstance()).setBool(_prefOnboarded, true);

  /// 目安の時間（1問 約35秒）
  static int minutes(int n) => (n * 0.6).round().clamp(1, 99);

  /// 今日の分。端末に残っていればそれを、無ければ組んで残す。組めなければ null
  static Future<StudyDraft?> load(ApiClient api, Map<String, dynamic>? home) async {
    final userId = api.userId;
    if (userId == null) return null;
    final study = (home?['study'] as Map?)?.cast<String, dynamic>();
    final day = study?['day'] as String? ?? jstDay();
    final n = await size();
    final key = storageKey(userId);
    final saved = await StudyDraft.load(userId, {'day': day, 'kind': 'today', 'questions': const []}, storageKey: key, maxQuestions: sizes.last);
    if (saved.questions.isNotEmpty) return saved;
    final session = await compose(api, study, day: day, size: n);
    if (session == null) return null;
    final d = StudyDraft(userId: userId, session: session, storageKey: key);
    await d.save();
    return d;
  }

  /// 今日の3問 → まだ解いていない問題（カリキュラムの順）で [size] 問にする。
  /// 解いてから説明を読む流れにするため、問題の前の説明（lesson）は外す
  static Future<Map<String, dynamic>?> compose(ApiClient api, Map<String, dynamic>? study, {required String day, required int size}) async {
    final picked = <Map<String, dynamic>>[];
    final ids = <String>{};
    void add(Iterable<dynamic> qs) {
      for (final q in qs.whereType<Map>()) {
        final id = q['id'] as String?;
        if (id == null || ids.contains(id) || picked.length >= size) continue;
        ids.add(id);
        picked.add({...q.cast<String, dynamic>()}..remove('lesson'));
      }
    }

    final from = study?['kind'] as String? ?? 'starter';
    add((study?['questions'] as List?) ?? const []);
    final review = from == 'daily' ? picked.length : 0;
    // 初日は今日の3問の続きから、2日目からは最初の未回答から
    String? after = from == 'daily' ? null : picked.lastOrNull?['pointId'] as String?;
    for (var i = 0; i < 8 && picked.length < size; i++) {
      Map<String, dynamic>? next;
      try {
        next = await api.nextStudy(after);
      } catch (_) {
        break;
      }
      final qs = (next?['questions'] as List?) ?? const [];
      if (qs.isEmpty) break;
      final before = picked.length;
      add(qs);
      final last = (qs.last as Map)['pointId'] as String?;
      if (picked.length == before && last == after) break;
      after = last;
    }
    if (picked.isEmpty) return null;
    return {'day': day, 'kind': 'today', 'from': from, 'review': review, 'questions': picked};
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

  /// 次の本試験の日（10月の第3日曜日）
  static DateTime nextExamDay([DateTime? now]) {
    final n = now ?? DateTime.now();
    DateTime third(int y) {
      final first = DateTime(y, 10, 1);
      return first.add(Duration(days: (7 - first.weekday) % 7 + 14));
    }

    final d = third(n.year);
    return d.isBefore(DateTime(n.year, n.month, n.day)) ? third(n.year + 1) : d;
  }

  static Future<void> clear(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey(userId));
    await prefs.remove(_doneKey(userId));
  }
}
