import 'package:app_polish/app_polish.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  late int requests;
  late bool available;
  late String version;

  ReviewPrompter make({int threshold = 3}) => ReviewPrompter(
    winThreshold: threshold,
    clock: () => now,
    requester: () async {
      if (!available) return false;
      requests++;
      return true;
    },
    appVersion: () async => version,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 1);
    requests = 0;
    available = true;
    version = '1.0.0';
  });

  test('初回から2日たつまでは勝ちが溜まっても依頼しない', () async {
    final p = make();
    await p.markLaunch();
    for (var i = 0; i < 5; i++) {
      expect(await p.recordWin(), isFalse);
    }
    now = now.add(const Duration(days: 1, hours: 23));
    expect(await p.recordWin(), isFalse);
    now = now.add(const Duration(hours: 1));
    expect(await p.recordWin(), isTrue);
    expect(requests, 1);
  });

  test('勝ちが閾値に届くまで依頼しない（閾値は変えられる）', () async {
    final p = make();
    await p.markLaunch();
    now = now.add(const Duration(days: 3));
    expect(await p.recordWin(), isFalse);
    expect(await p.recordWin(), isFalse);
    expect(await p.recordWin(), isTrue);

    SharedPreferences.setMockInitialValues({});
    final q = make(threshold: 1);
    await q.markLaunch();
    now = now.add(const Duration(days: 3));
    expect(await q.recordWin(), isTrue);

    SharedPreferences.setMockInitialValues({});
    final r = make();
    await r.markLaunch();
    now = now.add(const Duration(days: 3));
    expect(await r.recordWin(threshold: 2), isFalse);
    expect(await r.recordWin(threshold: 2), isTrue);
  });

  test('同じバージョンでは1回まで、別バージョンでも120日あける', () async {
    final p = make(threshold: 1);
    await p.markLaunch();
    now = now.add(const Duration(days: 3));
    expect(await p.recordWin(), isTrue);

    now = now.add(const Duration(days: 200));
    expect(await p.recordWin(), isFalse, reason: '同じバージョン');

    version = '1.1.0';
    final last = now;
    now = last.add(const Duration(days: 0));
    // 前回の依頼は 200 日前なので新しいバージョンでは出せる。
    expect(await p.recordWin(), isTrue);

    version = '1.2.0';
    now = last.add(const Duration(days: 119));
    expect(await p.recordWin(), isFalse, reason: '前回から120日未満');
    now = last.add(const Duration(days: 120));
    expect(await p.recordWin(), isTrue);
    expect(requests, 3);
  });

  test('OSが依頼を出せなかったときは記録せず、次の機会に出す', () async {
    final p = make(threshold: 1);
    await p.markLaunch();
    now = now.add(const Duration(days: 3));
    available = false;
    expect(await p.recordWin(), isFalse);
    available = true;
    expect(await p.recordWin(), isTrue);
  });

  test('markLaunch を呼ばなくても最初の recordWin を初回として扱う', () async {
    final p = make(threshold: 1);
    expect(await p.recordWin(), isFalse);
    now = now.add(const Duration(days: 2));
    expect(await p.recordWin(), isTrue);
  });

  test('依頼で例外が出ても false を返す', () async {
    final p = ReviewPrompter(
      winThreshold: 1,
      minInstallAge: Duration.zero,
      clock: () => now,
      requester: () async => throw Exception('x'),
      appVersion: () async => version,
    );
    expect(await p.recordWin(), isFalse);
  });
}
