import 'theater_log.dart';

/// まとめの「年」の数字。記録から計算するだけで、作った数字は入れない
class YearSummary {
  const YearSummary({
    required this.year,
    required this.count,
    required this.venueCount,
    required this.prefectureCount,
    required this.spend,
    required this.ticket,
    required this.travel,
    required this.goods,
    required this.monthlySpend,
    required this.monthlyCount,
  });

  final int year;
  final int count;
  final int venueCount;
  final int prefectureCount;

  /// 観劇費（チケット・遠征・グッズの合計）と、その内訳
  final int spend;
  final int ticket;
  final int travel;
  final int goods;

  /// 1 月〜12 月
  final List<int> monthlySpend;
  final List<int> monthlyCount;

  factory YearSummary.of(Iterable<TheaterLogEntry> entries, int year, Map<String, String> prefectureOfVenue) {
    final inYear = entries.where((e) => e.watchedOn.year == year).toList();
    final venues = inYear.map((e) => e.venue).whereType<String>().toSet();
    final monthlySpend = List<int>.filled(12, 0);
    final monthlyCount = List<int>.filled(12, 0);
    var ticket = 0, travel = 0, goods = 0;
    for (final e in inYear) {
      monthlySpend[e.watchedOn.month - 1] += e.spend;
      monthlyCount[e.watchedOn.month - 1]++;
      ticket += e.price ?? 0;
      travel += e.travel ?? 0;
      goods += e.goods ?? 0;
    }
    return YearSummary(
      year: year,
      count: inYear.length,
      venueCount: venues.length,
      prefectureCount: venues.map((v) => prefectureOfVenue[v]).whereType<String>().toSet().length,
      spend: ticket + travel + goods,
      ticket: ticket,
      travel: travel,
      goods: goods,
      monthlySpend: monthlySpend,
      monthlyCount: monthlyCount,
    );
  }
}

/// 推し 1 人（または 1 劇団）の数字
class OshiSummary {
  const OshiSummary({required this.name, required this.count, required this.venueCount, required this.spend, required this.firstSeen, required this.titles});
  final String name;

  /// その年に観た回数
  final int count;
  final int venueCount;
  final int spend;

  /// これまでの記録で初めて観た日（年をまたいで数える）
  final DateTime firstSeen;
  final List<String> titles;
}

/// その年の推しを、観た回数の多い順に。同じ回数なら先に観た順
List<OshiSummary> oshiSummaries(Iterable<TheaterLogEntry> entries, int year) {
  final all = entries.toList();
  final names = <String>{for (final e in all.where((e) => e.watchedOn.year == year)) ...e.oshi.map((n) => n.trim()).where((n) => n.isNotEmpty)};
  final list = <OshiSummary>[];
  for (final name in names) {
    final withOshi = all.where((e) => e.oshi.any((n) => n.trim() == name)).toList();
    final inYear = withOshi.where((e) => e.watchedOn.year == year).toList();
    final first = withOshi.map((e) => e.watchedOn).reduce((a, b) => a.isBefore(b) ? a : b);
    list.add(
      OshiSummary(
        name: name,
        count: inYear.length,
        venueCount: inYear.map((e) => e.venue).whereType<String>().toSet().length,
        spend: inYear.fold(0, (a, e) => a + e.spend),
        firstSeen: first,
        titles: inYear.map((e) => e.title).toSet().toList(),
      ),
    );
  }
  list.sort((a, b) {
    final c = b.count - a.count;
    return c != 0 ? c : a.firstSeen.compareTo(b.firstSeen);
  });
  return list;
}

/// 記録のある年（新しい順）。今年は記録が無くても入れる
List<int> yearsOf(Iterable<TheaterLogEntry> entries, int thisYear) {
  final years = {thisYear, for (final e in entries) e.watchedOn.year}.toList()..sort((a, b) => b - a);
  return years;
}

/// ¥68,400
String yen(int v) => '¥${v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+\b)'), (_) => ',')}';
