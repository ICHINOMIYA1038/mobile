import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/log_export.dart';
import 'package:theater_log/catalog/log_flow_prefs.dart';
import 'package:theater_log/catalog/summary_stats.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/gakuya_pass.dart';
import 'package:theater_log/screens/log_screen.dart';
import 'package:theater_log/screens/summary_screen.dart';
import 'package:theater_log/shell_tab.dart';
import 'package:theater_log/theme.dart';

import 'test_support.dart';

TheaterLogEntry _e(String id, DateTime on, {String? venue, int? price, int? travel, int? goods, List<String> oshi = const []}) =>
    TheaterLogEntry(id: id, title: '舞台$id', watchedOn: on, venue: venue, price: price, travel: travel, goods: goods, oshi: oshi);

Widget _scope(TheaterLog log, Widget child, {TheaterPlans? plans, GakuyaPass? pass, List<Venue> venues = const []}) {
  final app = MaterialApp(theme: buildTheme(), home: Scaffold(body: child));
  return AppScope(
    catalog: Catalog(generatedAt: DateTime.utc(2026), categories: const [], plays: const [], venues: venues),
    log: log,
    auth: offlineAuth(),
    sync: offlineSync(offlineAuth(), log),
    plans: plans ?? TheaterPlans(),
    child: pass == null ? app : PassScope(pass: pass, child: app),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('記録の形', () {
    test('推し・遠征・グッズの無い前の記録もそのまま読め、空で始まる', () async {
      final old = {'id': 'a', 'title': '前の記録', 'watchedOn': '2026-11-03T00:00:00.000', 'price': 5500, 'photos': <String>[], 'dirty': false};
      SharedPreferences.setMockInitialValues({'theater_log': jsonEncode([old])});
      final log = TheaterLog();
      await log.load();
      final e = log.entries.single;
      expect([e.title, e.price, e.oshi, e.travel, e.goods, e.spend], ['前の記録', 5500, isEmpty, null, null, 5500]);
    });

    test('推しと内訳は端末に保存し、サーバーへは送らず、サーバーの行で上書きしても残る', () async {
      final log = TheaterLog();
      final e = _e('a', DateTime(2026, 11, 3), price: 5000, travel: 3000, goods: 2000, oshi: const ['水瀬 遥']);
      await log.upsert(e);
      final again = TheaterLog();
      await again.load();
      expect(again.entries.single.oshi, ['水瀬 遥']);
      expect(again.entries.single.spend, 10000);
      expect(e.toServerJson().containsKey('oshi'), isFalse);
      expect(e.toServerJson().containsKey('travel'), isFalse);
      final merged = TheaterLogEntry.fromServer({'clientId': 'a', 'title': '舞台a', 'watchedOn': '2026-11-03', 'price': 5000}, e);
      expect([merged.oshi, merged.travel, merged.goods], [['水瀬 遥'], 3000, 2000]);
    });
  });

  group('まとめの数字', () {
    test('年ごと：本数・劇場・都道府県・観劇費・月ごと', () {
      final entries = [
        _e('a', DateTime(2026, 3, 1), venue: '本多劇場', price: 5000),
        _e('b', DateTime(2026, 3, 9), venue: '本多劇場', price: 4000, travel: 1000),
        _e('c', DateTime(2026, 11, 2), venue: 'ABCホール', goods: 3000),
        _e('d', DateTime(2025, 12, 2), venue: '遠い劇場', price: 9999),
      ];
      final s = YearSummary.of(entries, 2026, {'本多劇場': '東京都', 'ABCホール': '大阪府'});
      expect([s.count, s.venueCount, s.prefectureCount, s.spend], [3, 2, 2, 13000]);
      expect([s.ticket, s.travel, s.goods], [9000, 1000, 3000]);
      expect(s.monthlySpend[2], 10000);
      expect(s.monthlyCount[2], 2);
      expect(s.monthlyCount[10], 1);
      expect(yen(68400), '¥68,400');
    });

    test('推しごと：回数の多い順、初めて観た日は前の年も数える', () {
      final entries = [
        _e('old', DateTime(2024, 3, 5), oshi: const ['水瀬 遥']),
        _e('a', DateTime(2026, 1, 5), venue: '甲', price: 5000, oshi: const ['水瀬 遥', 'ユニット灯台']),
        _e('b', DateTime(2026, 2, 5), venue: '乙', price: 6000, oshi: const ['水瀬 遥']),
        _e('c', DateTime(2026, 3, 5), venue: '甲', oshi: const ['相良 一馬']),
      ];
      final list = oshiSummaries(entries, 2026);
      expect(list.map((o) => o.name), ['水瀬 遥', 'ユニット灯台', '相良 一馬']);
      final top = list.first;
      expect([top.count, top.venueCount, top.spend], [2, 2, 11000]);
      expect(top.firstSeen, DateTime(2024, 3, 5));
    });

    test('表（CSV）は区切りと改行を含む値を囲み、Excel で開けるよう BOM を付ける', () {
      final csv = logsToCsv([TheaterLogEntry(id: 'a', title: '赤い, 鬼', watchedOn: DateTime(2026, 1, 2), note: '一行目\n「二行目」"引用"', oshi: const ['甲', '乙'], price: 5000)]);
      expect(csv.startsWith('﻿観た日,'), isTrue);
      expect(csv, contains('2026-01-02,,"赤い, 鬼",,,,甲・乙,,5000,,,"一行目\n「二行目」""引用"""'));
    });
  });

  group('まとめの画面', () {
    Future<void> show(WidgetTester tester, TheaterLog log, {GakuyaPass? pass}) async {
      tester.view.physicalSize = const Size(430, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_scope(log, const SummaryScreen(), pass: pass));
      await tester.pumpAndSettle();
    }

    testWidgets('開くと今年の本数と観劇費が数え上がる', (tester) async {
      final now = DateTime.now();
      final log = TheaterLog();
      await log.upsert(_e('a', DateTime(now.year, 1, 1), venue: '甲', price: 5000));
      await log.upsert(_e('b', DateTime(now.year, 1, 2), venue: '乙', price: 3400));
      await show(tester, log);
      expect(tester.widget<Text>(find.descendant(of: find.byKey(const Key('summary-count')), matching: find.byType(Text))).data, '2');
      expect(find.text('¥8,400'), findsOneWidget);
      expect(find.text('月ごとの観劇費'), findsOneWidget);
    });

    testWidgets('推しがまだ無ければ、付け方を絵と 1 行で', (tester) async {
      final log = TheaterLog();
      await log.upsert(_e('a', DateTime(DateTime.now().year, 1, 1)));
      await show(tester, log);
      await tester.tap(find.byKey(const Key('summary-view-oshi')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('oshi-empty')), findsOneWidget);
    });

    testWidgets('楽屋パスを売っていない間は、推しごとも内訳も鍵なしで全員に開き、案内は出ない', (tester) async {
      // 定数を true にしても、売っていないときの動きを確かめられるようにする
      debugPurchasesEnabled = false;
      addTearDown(() => debugPurchasesEnabled = null);
      final now = DateTime.now();
      final log = TheaterLog();
      await log.upsert(_e('a', DateTime(now.year, 1, 1), oshi: const ['水瀬 遥', '相良 一馬'], price: 5000, travel: 2000));
      final pass = GakuyaPass();
      await pass.init();
      await show(tester, log, pass: pass);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.textContaining('楽屋パス'), findsNothing);
      await tester.tap(find.byKey(const Key('open-breakdown')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pass-buy')), findsNothing);
      expect(find.byKey(const Key('breakdown-table')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('summary-view-oshi')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('oshi-locked')), findsNothing);
      expect(find.byKey(const Key('oshi-相良 一馬')), findsOneWidget);
    });

    group('楽屋パスを売るとき（kPurchasesEnabled = true）', () {
      setUp(() => debugPurchasesEnabled = true);
      tearDown(() => debugPurchasesEnabled = null);

      testWidgets('推しごと：無料は 1 人目まで。2 人目からは楽屋パスの案内。パスがあれば全員', (tester) async {
        final now = DateTime.now();
        final log = TheaterLog();
        await log.upsert(_e('a', DateTime(now.year, 1, 1), oshi: const ['水瀬 遥', '相良 一馬']));
        await log.upsert(_e('b', DateTime(now.year, 1, 2), oshi: const ['水瀬 遥']));
        final pass = GakuyaPass();
        await show(tester, log, pass: pass);
        await tester.tap(find.byKey(const Key('summary-view-oshi')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('oshi-水瀬 遥')), findsOneWidget);
        expect(find.byKey(const Key('oshi-locked')), findsOneWidget);
        // 商品が無い・ストアにつながらなくても、押して壊れない
        await tester.tap(find.byKey(const Key('oshi-unlock')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pass-buy')), findsOneWidget);
        await tester.tap(find.byKey(const Key('pass-buy')));
        await tester.pumpAndSettle();
        expect(find.text('いまはストアに接続できません'), findsOneWidget);
        await tester.tap(find.byKey(const Key('pass-restore')));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await pass.debugSetOwned(true);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('oshi-locked')), findsNothing);
        expect(find.byKey(const Key('oshi-相良 一馬')), findsOneWidget);
      });

      testWidgets('内訳・当選の履歴・書き出しは楽屋パス。無ければ案内のシート、あれば開く', (tester) async {
        final log = TheaterLog();
        await log.upsert(_e('a', DateTime(DateTime.now().year, 1, 1), price: 5000, travel: 2000));
        final pass = GakuyaPass();
        await show(tester, log, pass: pass);
        await tester.tap(find.byKey(const Key('open-breakdown')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pass-buy')), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await pass.debugSetOwned(true);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open-breakdown')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('breakdown-table')), findsOneWidget);
        expect(find.text('¥7,000'), findsWidgets);
      });
    });
  });

  group('次の観劇', () {
    TheaterPlan plan(String id, DateTime on, {bool lost = false, int done = 0}) => TheaterPlan(id: id, title: '予定$id', watchOn: on, venue: 'ほとり座', lost: lost, done: done, createdAt: DateTime(2026));

    test('落選と過ぎた予定は除き、いちばん近いもの', () async {
      final plans = TheaterPlans();
      final now = DateTime(2026, 12, 7, 10);
      await plans.upsert(plan('past', DateTime(2026, 12, 1)));
      await plans.upsert(plan('lost', DateTime(2026, 12, 8), lost: true));
      await plans.upsert(plan('far', DateTime(2027, 1, 20)));
      await plans.upsert(plan('near', DateTime(2026, 12, 10)));
      expect(plans.nextShow(now)?.id, 'near');
      expect(plans.nextShow(DateTime(2027, 2, 1)), isNull);
    });

    testWidgets('半券帳の一覧の上に出て、押すと予定のタブへ', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime.now();
      final plans = TheaterPlans();
      await plans.upsert(plan('n', DateUtils.dateOnly(now).add(const Duration(days: 3)), done: 2));
      final log = TheaterLog();
      shellTab.value = 0;
      await tester.pumpWidget(_scope(log, const LogScreen(), plans: plans));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('next-show')), findsOneWidget);
      expect(find.text('あと3日'), findsOneWidget);
      await tester.tap(find.byKey(const Key('next-show')));
      await tester.pumpAndSettle();
      expect(shellTab.value, 1);
    });
  });

  test('初めての手順は、1 本記録したら次から出ない', () async {
    expect(await LogFlowPrefs.firstDone(), isFalse);
    await LogFlowPrefs.markFirstDone();
    expect(await LogFlowPrefs.firstDone(), isTrue);
  });

  testWidgets('まとめを開いたまま記録が増えたら、劇場スタンプとスタンプ帳の数も変わる', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final log = TheaterLog();
    final venues = [Venue(1, '下北沢ほとり座', '東京都')];
    await tester.pumpWidget(_scope(log, const SummaryScreen(), venues: venues));
    await tester.pumpAndSettle();
    expect(find.text('0 / 1'), findsOneWidget);
    await log.upsert(_e('a', DateTime(2026, 11, 3), venue: '下北沢ほとり座'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
  });
}
