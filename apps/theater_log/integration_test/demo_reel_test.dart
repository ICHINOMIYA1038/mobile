// 動きの見本の動画を撮るためのテスト。人が触る速さで、初めての 1 本のポン → 半券帳 → 予定の 5 段 → 年のまとめ、と進める。
// 「DEMO START」「DEMO END」の間を xcrun simctl io recordVideo で録る。データは store_shots_test と同じ架空のもの。
// ログインしないので記録はサーバーへ送られない。カタログの取りに行く先も「変わりなし」を返す偽物にする。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/account/auth_service.dart';
import 'package:theater_log/catalog/log_photos.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/gakuya_pass.dart';
import 'package:theater_log/main.dart';
import 'package:theater_log/shell_tab.dart';

/// 実時間で待ちながら画面を描き続ける
Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder, {double before = 0.8, double after = 1.2}) async {
  await _wait(tester, before);
  await tester.tap(finder);
  await _wait(tester, after);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo reel', (tester) async {
    SharedPreferences.setMockInitialValues({'community_rules_v2': true});
    final real = await CatalogRepository().load();
    const fictional = [
      ('下北沢ほとり座', '東京都'), ('中野こもれび劇場', '東京都'), ('高円寺あかり小劇場', '東京都'), ('横浜みなと座', '神奈川県'),
      ('京都いとへん劇場', '京都府'), ('大阪ともしびホール', '大阪府'), ('名古屋ひだまり座', '愛知県'), ('福岡なぎさ劇場', '福岡県'),
    ];
    final catalog = Catalog(
      generatedAt: real.generatedAt,
      categories: real.categories,
      plays: const [],
      venues: [for (final (i, v) in fictional.indexed) Venue(9001 + i, v.$1, v.$2)],
    );
    const photoDir = String.fromEnvironment('PHOTOS');
    Future<List<String>> photos(List<String> names) async => [
      for (final n in names)
        if (photoDir.isNotEmpty) await LogPhotos.save(File('$photoDir/$n.jpg')),
    ];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final y = now.year;
    DateTime d(int days) => today.add(Duration(days: days));

    final plans = TheaterPlans();
    for (final p in [
      TheaterPlan(id: 'p1', title: 'ひかりの渡し舟', watchOn: d(5), openAt: '18:30', showTime: 'soiree', group: 'ユニット灯台', venue: '下北沢ほとり座', done: 2, applyBy: d(-20), resultAt: d(-9), payBy: d(2), createdAt: d(-30)),
      TheaterPlan(id: 'p2', title: 'まよなかの郵便局', watchOn: d(19), openAt: '13:00', showTime: 'matinee', group: '劇団あおぞら座', venue: '横浜みなと座', done: 1, applyBy: d(-4), resultAt: d(3), payBy: d(6), createdAt: d(-12)),
      TheaterPlan(id: 'p3', title: 'しろい灯台の歌', watchOn: d(41), openAt: '14:00', showTime: 'matinee', group: '東風舎', venue: '京都いとへん劇場', applyBy: d(9), resultAt: d(16), payBy: d(20), createdAt: d(-2)),
    ]) {
      await plans.upsert(p);
    }
    final pass = GakuyaPass();
    await pass.debugSetOwned(true);

    final log = TheaterLog();
    final offline = CatalogRepository(client: MockClient((_) async => http.Response('', 304)));
    await tester.pumpWidget(App(repository: offline, catalog: catalog, log: log, auth: AuthService(), plans: plans, pass: pass));
    await tester.pumpAndSettle();
    debugPrint('DEMO START');
    await _wait(tester, 1.5);

    // 初めての 1 本：「何を」「いつ」の 2 問でポン
    await _tap(tester, find.byKey(const Key('first-stub')));
    await tester.enterText(find.byKey(const Key('quick-title')), '星を数える部屋');
    await _wait(tester, 1.0);
    FocusManager.instance.primaryFocus?.unfocus();
    await _tap(tester, find.byKey(const Key('flow-next')), before: 0.6);
    await _tap(tester, find.byKey(const Key('flow-day-1')), before: 0.6, after: 0.6);
    await _tap(tester, find.byKey(const Key('flow-time-soiree')), before: 0.2, after: 0.6);
    await _tap(tester, find.byKey(const Key('quick-finish')), before: 0.4, after: 4.0);
    await tester.ensureVisible(find.byKey(const Key('stamped-close')));
    await _tap(tester, find.byKey(const Key('stamped-close')), before: 0.2, after: 0.8);
    for (final e in log.entries) {
      await log.remove(e.id);
    }

    // 1 年ぶんの半券（架空）
    const rows = [
      ('夜明けの待合室', 1, 18, '下北沢ほとり座', 'ユニット灯台', 5, 'soiree', '駅の待合室だけで、ひと晩の人生が見えてくる。', ['stage_blue'], ['汐見 すばる'], 4500, 0, 1500),
      ('港町クロニクル', 3, 14, '横浜みなと座', '劇団あおぞら座', 4, 'matinee', '', ['flyer_minato'], ['七尾 ほたる'], 5800, 1200, 0),
      ('さよならの温度', 4, 5, '中野こもれび劇場', '劇団ひとつぶ', 4, 'soiree', '台詞の少ない場面ほど、ずっと覚えている。', ['stage_amber'], <String>[], 3800, 0, 0),
      ('月曜日の鯨', 5, 11, '下北沢ほとり座', 'ユニット灯台', 5, 'matinee', '笑って、最後に少し泣いた。', ['flyer_kujira'], ['汐見 すばる'], 4500, 0, 2800),
      ('三番線のベンチ', 7, 26, '京都いとへん劇場', '東風舎', 4, 'matinee', '京都まで遠征。小さな劇場の近さがいい。', ['stage_red'], ['汐見 すばる'], 5000, 24800, 1800),
      ('ひとりぼっちの合唱', 8, 30, '大阪ともしびホール', '劇団つきよみ', 4, 'soiree', '', <String>[], ['灯里 まこと'], 6800, 18600, 3000),
      ('星を数える部屋', 9, 14, '名古屋ひだまり座', '東風舎', 4, 'matinee', '', ['flyer_hoshi'], ['七尾 ほたる'], 5500, 12400, 0),
      ('灯台守の娘', 10, 4, '福岡なぎさ劇場', '劇団つきよみ', 5, 'soiree', '最後の明かりがずっと目に残っている。', ['flyer_tomoshibi'], ['汐見 すばる'], 7200, 31500, 2500),
      ('雨宿りの研究', 11, 3, '下北沢ほとり座', 'ユニット灯台', 5, 'matinee', '同じ劇団を観るのは 3 回目。毎回ちがう顔がある。', ['stage_amber'], ['汐見 すばる'], 4500, 0, 3500),
    ];
    for (final (i, r) in rows.indexed) {
      await log.upsert(TheaterLogEntry(
        id: 'demo$i',
        title: r.$1,
        watchedOn: DateTime(y, r.$2, r.$3),
        venue: r.$4,
        group: r.$5,
        rating: r.$6,
        showTime: r.$7,
        note: r.$8,
        photos: await photos(r.$9),
        oshi: r.$10,
        price: r.$11,
        travel: r.$12 == 0 ? null : r.$12,
        goods: r.$13 == 0 ? null : r.$13,
      ));
    }
    await _wait(tester, 2.0);

    // 予定：申込〜観劇の 5 段に印を押していく
    shellTab.value = 1;
    await _wait(tester, 1.5);
    final p2 = find.byKey(const Key('plan-card-p2'));
    await _tap(tester, find.descendant(of: p2, matching: find.byKey(const Key('plan-won'))), after: 1.4);
    await _tap(tester, find.descendant(of: p2, matching: find.byKey(const Key('plan-stamp'))), before: 0.4, after: 1.4);
    await _tap(tester, find.descendant(of: p2, matching: find.byKey(const Key('plan-stamp'))), before: 0.4, after: 1.4);

    // 年のまとめ（数字のカウントアップと月の棒）
    shellTab.value = 2;
    await _wait(tester, 4.0);
    await _tap(tester, find.byKey(const Key('summary-view-oshi')), before: 0.3, after: 3.0);
    await _tap(tester, find.byKey(const Key('summary-view-year')), before: 0.3, after: 1.0);
    final list = find.descendant(of: find.byKey(const Key('summary-list')), matching: find.byType(Scrollable)).first;
    for (var i = 0; i < 30; i++) {
      await tester.drag(list, const Offset(0, -40));
      await _wait(tester, 0.05);
    }
    await _wait(tester, 2.0);
    debugPrint('DEMO END');
    await _wait(tester, 1.0);
  });
}
