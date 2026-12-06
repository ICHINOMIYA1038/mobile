import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/log_flow_prefs.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/screens/log_screen.dart';
import 'package:theater_log/theme.dart';

import 'test_support.dart';

Widget _scope(TheaterLog log, {List<Venue> venues = const []}) => AppScope(
  catalog: Catalog(generatedAt: DateTime.utc(2026), categories: const [], plays: const [], venues: venues),
  log: log,
  auth: offlineAuth(),
  sync: offlineSync(offlineAuth(), log),
  plans: TheaterPlans(),
  child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: LogScreen())),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, TheaterLog log, {Size size = const Size(430, 932)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_scope(log));
    await tester.tap(find.byKey(const Key('first-stub')));
    await tester.pumpAndSettle();
  }

  Future<void> pon(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('quick-finish')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('初めての人は「何を」「いつ」の 2 問でポン。劇場・評価・推しはポンのあとに書き足す', (tester) async {
    final log = TheaterLog();
    await open(tester, log);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('最近観た舞台は？'), findsOneWidget);
    expect(find.byKey(const Key('first-plan')), findsOneWidget);
    // 途中で半券を切るボタンは出さない（2 問だけなので）
    await tester.enterText(find.byKey(const Key('quick-title')), '雨宿りの研究');
    await tester.pump();
    expect(find.byKey(const Key('quick-save')), findsNothing);
    await tester.tap(find.byKey(const Key('flow-next')));
    await tester.pumpAndSettle();

    // 2. いつ。劇場は聞かない
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byKey(const Key('venue-open')), findsNothing);
    await tester.tap(find.byKey(const Key('flow-day-1')));
    await tester.tap(find.byKey(const Key('flow-time-soiree')));
    await tester.pump();
    expect(find.text('ポンと押す'), findsOneWidget);
    await pon(tester);

    final e = log.entries.single;
    expect(e.title, '雨宿りの研究');
    expect(e.showTime, 'soiree');
    expect(e.watchedOn, DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 1)));
    expect(await LogFlowPrefs.firstDone(), isTrue);

    // ポンのあと：本数とスタンプ、書き足す欄
    expect(find.byKey(const Key('stamped-nth')), findsOneWidget);
    expect(find.byKey(const Key('earned-first')), findsOneWidget);
    expect(find.byKey(const Key('stamped-add-more')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('stamped-star-4')));
    await tester.tap(find.byKey(const Key('stamped-star-4')));
    await tester.pumpAndSettle();
    expect(log.entries.single.rating, 4);

    // 推しを付ける
    await tester.ensureVisible(find.byKey(const Key('stamped-oshi')));
    await tester.tap(find.byKey(const Key('stamped-oshi')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('oshi-input')), '水瀬 遥');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.byKey(const Key('oshi-chip-水瀬 遥')), findsOneWidget);
    await tester.tap(find.byKey(const Key('oshi-save')));
    await tester.pumpAndSettle();
    expect(log.entries.single.oshi, ['水瀬 遥']);
    expect(log.entries.single.rating, 4);

    await tester.ensureVisible(find.byKey(const Key('stamped-close')));
    await tester.tap(find.byKey(const Key('stamped-close')));
    await tester.pumpAndSettle();

    // 2 本目からは今までどおりの手順
    await tester.tap(find.byKey(const Key('log-add')));
    await tester.pumpAndSettle();
    expect(find.text('何を観ましたか？'), findsOneWidget);
    expect(find.text('1 / 4'), findsOneWidget);
  });

  testWidgets('先週末も 1 タップで選べる', (tester) async {
    final log = TheaterLog();
    await open(tester, log);
    await tester.enterText(find.byKey(const Key('quick-title')), '週末の舞台');
    await tester.pump();
    await tester.tap(find.byKey(const Key('flow-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('flow-weekend')));
    await tester.pump();
    await pon(tester);
    final d = log.entries.single.watchedOn;
    expect(d.weekday, DateTime.saturday);
    final ago = DateUtils.dateOnly(DateTime.now()).difference(d).inDays;
    expect(ago >= 2 && ago <= 8, isTrue);
  });

  testWidgets('記録がある人は、手順を記録したことの印が無くても、初めての 2 問にはしない', (tester) async {
    final log = TheaterLog();
    await log.upsert(TheaterLogEntry(id: 'a', title: '前の記録', watchedOn: DateTime(2026, 1, 1)));
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_scope(log));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log-add')));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsNothing);
    expect(find.text('何を観ましたか？'), findsOneWidget);
  });

  testWidgets('iPhone SE で文字を大きくしても、2 問目とポンのあとがはみ出さない', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final log = TheaterLog();
    await open(tester, log, size: const Size(375, 667));
    await tester.enterText(find.byKey(const Key('quick-title')), 'とても長い題名の公演 第二部 ふたたびの夜');
    await tester.pump();
    await tester.tap(find.byKey(const Key('flow-next')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await pon(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('stamped-add-more')), findsOneWidget);
  });
}
