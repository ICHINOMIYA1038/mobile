// App Store の画像の素材を撮る。iPhone 6.9 インチ（1320×2868）のシミュレーターで流し、
// 「SHOT 名前」が出たところで xcrun simctl io screenshot する（tool/store_compose/shoot.sh）。
// 作品名・劇団名・劇場名・推しの名前・写真はすべて架空（実在の公演や人と取り違えられないように）。カタログの劇場もこのテストの中だけ架空のものに差し替える。
// 写真は tool/store_compose/photos/ の JPEG を --dart-define=PHOTOS=<そのフォルダの絶対パス> で読む（シミュレーターは Mac のファイルを読める）。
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
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/log_photos.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/catalog/ticket_scan.dart';
import 'package:theater_log/gakuya_pass.dart';
import 'package:theater_log/main.dart';
import 'package:theater_log/screens/quick_log_sheet.dart';
import 'package:theater_log/screens/recap_screen.dart';
import 'package:theater_log/shell_tab.dart';

const _hold = Duration(seconds: 3);

Future<void> _shot(String name) async {
  debugPrint('SHOT $name');
  await Future<void>.delayed(_hold);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store shots', (tester) async {
    SharedPreferences.setMockInitialValues({'community_rules_v2': true});
    final repository = CatalogRepository();
    final real = await repository.load();
    // 架空の劇場（都道府県だけは実在。地図に足あとを付けるため）
    const fictional = [
      ('下北沢ほとり座', '東京都'), ('中野こもれび劇場', '東京都'), ('高円寺あかり小劇場', '東京都'), ('池袋まわり舞台', '東京都'),
      ('横浜みなと座', '神奈川県'), ('京都いとへん劇場', '京都府'), ('大阪ともしびホール', '大阪府'), ('名古屋ひだまり座', '愛知県'),
      ('福岡なぎさ劇場', '福岡県'), ('札幌ゆきあかり劇場', '北海道'), ('仙台けやき座', '宮城県'), ('金沢こはく劇場', '石川県'),
      ('広島みずべ劇場', '広島県'), ('松山いでゆ座', '愛媛県'), ('那覇あおぞら劇場', '沖縄県'), ('新潟こめどころ座', '新潟県'),
      ('静岡ちゃばたけ劇場', '静岡県'), ('神戸はとば座', '兵庫県'), ('岡山ももいろ劇場', '岡山県'), ('熊本ひのくに座', '熊本県'),
      ('長野やまなみ劇場', '長野県'), ('盛岡いわて座', '岩手県'), ('高松うどん座', '香川県'), ('鹿児島さくらじま劇場', '鹿児島県'),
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

    // 予定（次の観劇と、申込〜観劇の 5 段）。当選率の数字のため、記録に移した予定と落選も入れる
    final plans = TheaterPlans();
    DateTime d(int days) => today.add(Duration(days: days));
    final planRows = [
      TheaterPlan(id: 'p1', title: 'ひかりの渡し舟', watchOn: d(5), openAt: '18:30', showTime: 'soiree', group: 'ユニット灯台', venue: '下北沢ほとり座', done: 2, applyBy: d(-20), resultAt: d(-9), payBy: d(2), createdAt: d(-30)),
      TheaterPlan(id: 'p2', title: 'まよなかの郵便局', watchOn: d(19), openAt: '13:00', showTime: 'matinee', group: '劇団あおぞら座', venue: '横浜みなと座', done: 1, applyBy: d(-4), resultAt: d(3), payBy: d(6), createdAt: d(-12)),
      TheaterPlan(id: 'p3', title: 'しろい灯台の歌', watchOn: d(41), openAt: '14:00', showTime: 'matinee', group: '東風舎', venue: '京都いとへん劇場', applyBy: d(9), resultAt: d(16), payBy: d(20), createdAt: d(-2)),
      TheaterPlan(id: 'r1', title: '雨宿りの研究', watchOn: DateTime(y, 11, 3), done: 5, recordId: 'shot10', createdAt: DateTime(y, 9, 1)),
      TheaterPlan(id: 'r2', title: '灯台守の娘', watchOn: DateTime(y, 10, 4), done: 5, recordId: 'shot8', createdAt: DateTime(y, 8, 1)),
      TheaterPlan(id: 'r3', title: '透明な隣人', watchOn: DateTime(y, 10, 25), done: 5, recordId: 'shot9', createdAt: DateTime(y, 8, 20)),
      TheaterPlan(id: 'l1', title: 'ふたりの終電', watchOn: DateTime(y, 9, 20), done: 1, lost: true, recordId: 'lost', createdAt: DateTime(y, 7, 1)),
    ];
    for (final p in planRows) {
      await plans.upsert(p);
    }
    // 楽屋パスを持っている人の画面で撮る（推しごとを 2 人目から見せるため）。ストアには問い合わせない
    final pass = GakuyaPass();
    await pass.debugSetOwned(true);

    final log = TheaterLog();
    final offline = CatalogRepository(client: MockClient((_) async => http.Response('', 304)));
    await tester.pumpWidget(App(repository: offline, catalog: catalog, log: log, auth: AuthService(), plans: plans, pass: pass));
    await tester.pumpAndSettle();

    // 初めての 1 本：「何を」「いつ」の 2 問でポン
    await tester.tap(find.byKey(const Key('first-stub')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('quick-title')), '星を数える部屋');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('flow-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('flow-day-1')));
    await tester.tap(find.byKey(const Key('flow-time-soiree')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-finish')));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await _shot('first_pon');
    await tester.ensureVisible(find.byKey(const Key('stamped-close')));
    await tester.tap(find.byKey(const Key('stamped-close')));
    await tester.pumpAndSettle();
    // 初めての 1 本は見本の中に入れない（日付が今日に近く、本数がずれるため）
    for (final e in log.entries) {
      await log.remove(e.id);
    }

    // （題名, 月, 日, 劇場, 劇団, 評価, 昼夜, ひとこと, 写真, 推し, チケット代, 遠征, グッズ）
    const rows = [
      ('夜明けの待合室', 1, 18, '下北沢ほとり座', 'ユニット灯台', 5, 'soiree', '駅の待合室だけで、ひと晩の人生が見えてくる。', ['stage_blue'], ['汐見 すばる', 'ユニット灯台'], 4500, 0, 1500),
      ('港町クロニクル', 3, 14, '横浜みなと座', '劇団あおぞら座', 4, 'matinee', '', ['flyer_minato'], ['七尾 ほたる'], 5800, 1200, 0),
      ('さよならの温度', 4, 5, '中野こもれび劇場', '劇団ひとつぶ', 4, 'soiree', '台詞の少ない場面ほど、ずっと覚えている。', ['stage_amber'], <String>[], 3800, 0, 0),
      ('月曜日の鯨', 5, 11, '下北沢ほとり座', 'ユニット灯台', 5, 'matinee', '笑って、最後に少し泣いた。帰り道ずっと考えていた。', ['flyer_kujira', 'stage_green'], ['汐見 すばる', 'ユニット灯台'], 4500, 0, 2800),
      ('赤い傘の午後', 7, 2, '中野こもれび劇場', '劇団ひとつぶ', 3, 'soiree', '', ['flyer_kasa'], ['七尾 ほたる'], 3800, 0, 0),
      ('三番線のベンチ', 7, 26, '京都いとへん劇場', '東風舎', 4, 'matinee', '京都まで遠征。小さな劇場の近さがいい。', ['stage_red'], ['汐見 すばる'], 5000, 24800, 1800),
      ('ひとりぼっちの合唱', 8, 30, '大阪ともしびホール', '劇団つきよみ', 4, 'soiree', '大阪でもう一度。客席の笑いの起き方が違う。', <String>[], ['灯里 まこと'], 6800, 18600, 3000),
      ('星を数える部屋', 9, 14, '名古屋ひだまり座', '東風舎', 4, 'matinee', '', ['flyer_hoshi'], ['七尾 ほたる'], 5500, 12400, 0),
      ('灯台守の娘', 10, 4, '福岡なぎさ劇場', '劇団つきよみ', 5, 'soiree', '福岡で。最後の明かりがずっと目に残っている。', ['flyer_tomoshibi', 'stage_dawn'], ['汐見 すばる', '灯里 まこと'], 7200, 31500, 2500),
      ('透明な隣人', 10, 25, '高円寺あかり小劇場', '劇団ひとつぶ', 5, 'soiree', '', ['stage_green'], ['七尾 ほたる'], 4000, 0, 1200),
      ('雨宿りの研究', 11, 3, '下北沢ほとり座', 'ユニット灯台', 5, 'matinee', '同じ劇団を観るのは 3 回目。毎回ちがう顔がある。', ['stage_amber'], ['汐見 すばる', 'ユニット灯台'], 4500, 0, 3500),
    ];
    for (final (i, r) in rows.indexed) {
      await log.upsert(TheaterLogEntry(
        id: 'shot$i',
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
    await tester.pumpAndSettle();

    // 半券帳（1 枚ずつの表示。上に次の観劇）
    await _shot('story');
    // 半券帳（一覧。上に次の観劇）
    await tester.tap(find.byKey(const Key('log-view-toggle')).first);
    await tester.pumpAndSettle();
    await _shot('list');

    // 予定（申込〜観劇の 5 段と期限）
    shellTab.value = 1;
    await tester.pumpAndSettle();
    await _shot('plans');

    // まとめ（年）
    shellTab.value = 2;
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pumpAndSettle();
    await _shot('summary_year');
    // まとめ（推しごと）
    await tester.tap(find.byKey(const Key('summary-view-oshi')));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pumpAndSettle();
    await _shot('summary_oshi');
    // 劇場スタンプの地図（まとめの下）
    await tester.tap(find.byKey(const Key('summary-view-year')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('art-passport')), 300, scrollable: find.descendant(of: find.byKey(const Key('summary-list')), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    // 劇場スタンプの見出しを画面の上に
    await Scrollable.ensureVisible(tester.element(find.byKey(const Key('art-passport'))), alignment: 0.03);
    await tester.pumpAndSettle();
    await _shot('map');

    // ふりかえり
    final ctx = tester.element(find.byKey(const Key('summary-list')));
    RecapScreen.open(ctx);
    await tester.pumpAndSettle();
    await _shot('recap');
    Navigator.of(tester.element(find.byType(RecapScreen))).pop();
    await tester.pumpAndSettle();

    // チケットを撮って読み取ったところ。文字認識の結果は架空のチケット（photos/ticket_amayadori.jpg）に書いてある文字
    shellTab.value = 0;
    await tester.pumpAndSettle();
    QuickLogSheet.open(tester.element(find.byKey(const Key('log-add')).first));
    await tester.pumpAndSettle();
    TicketScanner.override = (_) async => ['ユニット灯台 第12回公演', '雨宿りの研究', '2026年11月12日(木) 14:00開演', '会場 下北沢ほとり座', '座席 A列 12番', '一般 ¥4,500'];
    final sheet = tester.state<QuickLogSheetState>(find.byType(QuickLogSheet));
    final ticket = photoDir.isEmpty ? null : '$photoDir/ticket_amayadori.jpg';
    await sheet.scanPath(ticket ?? '/dev/null', AppScope.of(tester.element(find.byType(QuickLogSheet))));
    if (ticket != null) sheet.adoptTicketPhoto(await LogPhotos.save(File(ticket)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '雨宿りの研究'));
    await tester.pumpAndSettle();
    await _shot('scan');
    TicketScanner.override = null;
  });
}
