import 'theater_log.dart';

/// 記録を表（CSV）にする。Excel や Numbers で開けるよう、先頭に BOM を付ける
String logsToCsv(Iterable<TheaterLogEntry> entries) {
  String cell(Object? v) {
    final s = v?.toString() ?? '';
    return s.contains(RegExp(r'[",\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  const head = ['観た日', '昼夜', '作品', '劇団', '劇場', '座席', '推し', '評価', 'チケット代', '遠征', 'グッズ', '感想'];
  final rows = [
    head.join(','),
    for (final e in entries.toList()..sort((a, b) => a.watchedOn.compareTo(b.watchedOn)))
      [
        ymd(e.watchedOn),
        switch (e.showTime) { 'matinee' => 'マチネ', 'soiree' => 'ソワレ', _ => '' },
        e.title,
        e.group,
        e.venue,
        e.seat,
        e.oshi.join('・'),
        e.rating,
        e.price,
        e.travel,
        e.goods,
        e.note,
      ].map(cell).join(','),
  ];
  return '﻿${rows.join('\r\n')}\r\n';
}
