import 'dart:convert';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sc_talk/api/client.dart';
import 'package:sc_talk/daily_reminder.dart';
import 'package:sc_talk/screens/common/reminder_sheet.dart';
import 'package:sc_talk/screens/home/today_section.dart';
import 'package:sc_talk/screens/onboarding_screen.dart';
import 'package:sc_talk/state/app_state.dart';
import 'package:sc_talk/today.dart';

/// 操作性の確かめ（2026-12-07）で見つけた、小さい画面で文字を大きくしたときのはみ出し
class _AskReminder extends DailyReminder {
  @override
  bool get supported => true;
  @override
  Future<bool> isOn() async => false;
  @override
  Future<bool> takeAsk() async => true;
}

Future<void> _seSize(WidgetTester tester) async {
  tester.view.physicalSize = const Size(750, 1334);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Widget _app(Widget child, {AppState? state, double scale = 1.35}) {
  final s = state ?? AppState(ApiClient(baseUrl: 'http://test', client: MockClient((_) async => http.Response.bytes(utf8.encode('{}'), 200))));
  return AppScope(
    state: s,
    child: MaterialApp(
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
      home: child,
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'}));

  // テストの字は実機の日本語の書体より背が低いので、実機の 1.35 倍で切れた所を 2 倍で確かめる
  testWidgets('SE・文字を大きく: 通知を聞くシートの「今はしない」が切れない', (tester) async {
    await _seSize(tester);
    final before = DailyReminder.instance;
    DailyReminder.instance = _AskReminder();
    addTearDown(() => DailyReminder.instance = before);
    await tester.pumpWidget(_app(Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => offerReminderOnce(c), child: const Text('open'))))), scale: 2));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final no = find.text('今はしない');
    expect(no, findsOneWidget);
    await tester.ensureVisible(no);
    await tester.pumpAndSettle();
    expect(tester.getRect(no).bottom, lessThanOrEqualTo(667));
  });

  testWidgets('SE・文字 1.35 倍: 初回の試験日の「ほかの日を選ぶ」「まだ決めていない」がはみ出さない', (tester) async {
    await _seSize(tester);
    final state = AppState(ApiClient(baseUrl: 'http://test', client: MockClient((_) async => http.Response('', 500))));
    await tester.pumpWidget(_app(OnboardingScreen(onDone: () {}), state: state));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('ほかの日を選ぶ'), findsOneWidget);
    expect(find.text('まだ決めていない'), findsOneWidget);
    expect(tester.getRect(find.text('まだ決めていない')).right, lessThanOrEqualTo(375));
  });

  testWidgets('SE・文字 1.35 倍: ホームの試験までの日数は大きくしすぎない（「解き始める」を押し下げない）', (tester) async {
    await _seSize(tester);
    final state = AppState(ApiClient(baseUrl: 'http://test', client: MockClient((_) async => http.Response('', 500))));
    state.home = {'daysToExam': 314, 'examDate': '2027-05-23', 'progress': <String, Object>{}};
    await tester.pumpWidget(_app(const Scaffold(body: SingleChildScrollView(child: TodaySection())), state: state));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getSize(find.byType(CountUp)).height, lessThanOrEqualTo(60));
  });

  testWidgets('通知を断ったときの知らせから「設定」アプリを開ける', (tester) async {
    final bar = notifyDeniedSnackBar();
    expect(bar.action?.label, '設定を開く');
  });

  test('試験日の目安: 令和8年度後期の科目B の初日。過ぎたら 2027年秋（新制度の開始見込み）を仮に置く', () {
    expect(Today.guessExamDay(DateTime(2026, 12, 30)), DateTime(2027, 3, 16));
    expect(Today.guessExamDay(DateTime(2027, 3, 16)), DateTime(2027, 3, 16));
    expect(Today.guessExamDay(DateTime(2027, 3, 17)), DateTime(2027, 10, 1));
  });
}
