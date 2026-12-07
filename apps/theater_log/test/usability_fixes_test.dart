// 操作性の確かめ（2026-12-07）で見つけた不具合の再発を防ぐ
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/main.dart';
import 'package:theater_log/screens/log_edit_screen.dart';
import 'package:theater_log/screens/log_screen.dart';
import 'package:theater_log/screens/plan_edit_sheet.dart';
import 'package:theater_log/screens/plan_screen.dart';
import 'package:theater_log/theme.dart';

import 'test_support.dart';

Widget _scope(TheaterLog log, TheaterPlans plans, Widget child) => AppScope(
  catalog: Catalog(generatedAt: DateTime.utc(2026), categories: const [], plays: const [], venues: const []),
  log: log,
  auth: offlineAuth(),
  sync: offlineSync(offlineAuth(), log),
  plans: plans,
  child: MaterialApp(theme: buildTheme(), home: child),
);

/// 押すと [open] を開くだけの画面
class _Opener extends StatelessWidget {
  const _Opener(this.open);
  final void Function(BuildContext) open;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: TextButton(key: const Key('open'), onPressed: () => open(context), child: const Text('開く'))),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('落選の予定を「予定から外す」と一覧から消えるが、当選率と申込の履歴には落選のまま残る', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final plans = TheaterPlans();
    final on = DateTime.now().add(const Duration(days: 20));
    await plans.upsert(TheaterPlan(id: 'a', title: 'ふたりの終電', watchOn: on, done: 1, createdAt: DateTime.now()));
    await tester.pumpWidget(_scope(TheaterLog(), plans, const PlanScreen()));
    await tester.tap(find.byKey(const Key('plan-lost')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-remove')));
    await tester.pumpAndSettle();
    expect(find.byType(PlanCard), findsNothing);
    expect(plans.lotteryOf(on.year), (0, 1));
    expect(plans.all.single.lost, isTrue);
  });

  testWidgets('予定を入れかけて × を押すと確かめ、「続ける」で入力が残る', (tester) async {
    final plans = TheaterPlans();
    await tester.pumpWidget(_scope(TheaterLog(), plans, _Opener((c) => PlanEditSheet.open(c))));
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    // 何も入れていなければ、そのまま閉じる
    await tester.tap(find.byKey(const Key('plan-close')));
    await tester.pumpAndSettle();
    expect(find.byType(PlanEditSheet), findsNothing);

    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-title')), 'しろい灯台の歌');
    await tester.tap(find.byKey(const Key('plan-close')));
    await tester.pumpAndSettle();
    expect(find.text('予定に入れずに閉じますか？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-keep')));
    await tester.pumpAndSettle();
    expect(find.text('しろい灯台の歌'), findsOneWidget);

    await tester.tap(find.byKey(const Key('plan-close')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-discard')));
    await tester.pumpAndSettle();
    expect(find.byType(PlanEditSheet), findsNothing);
    expect(plans.all, isEmpty);
  });

  testWidgets('記録を直しかけて × を押すと確かめる。何も変えていなければそのまま閉じる', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final log = TheaterLog();
    final e = TheaterLogEntry(id: 'a', title: '夜明けの待合室', watchedOn: DateTime(2026, 11, 3), rating: 3, note: '');
    await log.upsert(e);
    await tester.pumpWidget(_scope(log, TheaterPlans(), _Opener((c) => LogEditScreen.open(c, entry: log.entries.single))));

    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(LogEditScreen), findsNothing);

    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('star-5')));
    await tester.pump();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('保存せずに閉じますか？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit-keep')));
    await tester.pumpAndSettle();
    expect(find.byType(LogEditScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('log-save')));
    await tester.pumpAndSettle();
    expect(find.byType(LogEditScreen), findsNothing);
    expect(log.entries.single.rating, 5);

    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('star-1')));
    await tester.pump();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-discard')));
    await tester.pumpAndSettle();
    expect(find.byType(LogEditScreen), findsNothing);
    expect(log.entries.single.rating, 5);
  });

  testWidgets('カメラの許可を断っている人には、設定アプリで許可し直すことを伝える', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'camera_access_denied'));
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(_scope(TheaterLog(), TheaterPlans(), const Scaffold(body: LogScreen())));
    await tester.tap(find.byKey(const Key('first-stub')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scan-camera')));
    await tester.pumpAndSettle();
    expect(find.textContaining('設定アプリの「ゲキポン」から許可'), findsOneWidget);
  });

  testWidgets('予定のシートは、キーボードが出ても × が時刻や電池の表示に重ならない', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_scope(TheaterLog(), TheaterPlans(), _Opener((c) => PlanEditSheet.open(c))));
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    // iOS ではキーボードが出ると下の余白は 0 になる
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    tester.view.padding = const FakeViewPadding(top: 59);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('plan-close'))).dy, greaterThanOrEqualTo(59));
    expect(tester.takeException(), isNull);
  });

  for (final scale in const [1.0, 1.35]) {
    testWidgets('iPhone SE で文字を大きくしても、初めての人の「最初の半券を切る」が下のタブに隠れない（@$scale）', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 20);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_scope(TheaterLog(), TheaterPlans(), const Shell()));
      await tester.pump(const Duration(seconds: 1));
      final button = tester.getRect(find.byKey(const Key('first-stub')));
      final tabs = tester.getRect(find.byType(NavigationBar));
      expect(button.bottom, lessThanOrEqualTo(tabs.top - 4));
    });
  }

  testWidgets('予定の「今どこまで」で選んだ札は白い字、選んでいない札は墨の字', (tester) async {
    await tester.pumpWidget(_scope(TheaterLog(), TheaterPlans(), _Opener((c) => PlanEditSheet.open(c))));
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-done-1')));
    await tester.pumpAndSettle();
    Color? colorOf(String label) => tester.widget<Text>(find.descendant(of: find.byType(ChoiceChip), matching: find.text(label))).style?.color;
    expect(colorOf('申込済み'), Colors.white);
    expect(colorOf('当選'), Palette.ink);
  });

  for (final scale in const [1.0, 1.35]) {
    testWidgets('写真の無い記録の表紙で、縦の題名が下の横書きの題名に重ならない（SE @$scale）', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 20);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const title = 'まよなかの郵便局は、きょうも誰かの手紙をあずかっている（再演・完全版）';
      final log = TheaterLog();
      await log.upsert(TheaterLogEntry(id: 'a', title: title, watchedOn: DateTime(2026, 6, 8), venue: 'ザ・スズナリ', seat: 'A列 2番', group: '劇団あおぞら座（第2回本公演）', rating: 2));
      await tester.pumpWidget(_scope(log, TheaterPlans(), const Scaffold(body: LogScreen())));
      await tester.pump(const Duration(seconds: 1));
      final vertical = tester.getRect(find.byWidgetPredicate((w) => w is Wrap && w.direction == Axis.vertical));
      final horizontal = tester.getRect(find.text(title));
      final date = tester.getRect(find.textContaining('2026年6月8日'));
      expect(vertical.bottom, lessThanOrEqualTo(date.top));
      expect(vertical.bottom, lessThanOrEqualTo(horizontal.top));
    });
  }
}
