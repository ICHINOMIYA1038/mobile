import 'dart:convert';
import 'dart:io';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/daily_reminder.dart';
import 'package:takken_talk/screens/common/reminder_sheet.dart';
import 'package:takken_talk/screens/home/today_section.dart';
import 'package:takken_talk/screens/onboarding_screen.dart';
import 'package:takken_talk/screens/pro/mark_sheet.dart';
import 'package:takken_talk/state/app_state.dart';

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
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: w!,
      ),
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
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(onPressed: () => offerReminderOnce(c), child: const Text('open')),
            ),
          ),
        ),
        scale: 2,
      ),
    );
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
    // 会話を読み込めなくても「あとで」で先へ進める
    await tester.tap(find.byType(TextButton).first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('ほかの日を選ぶ'), findsOneWidget);
    expect(find.text('まだ決めていない'), findsOneWidget);
    expect(tester.getRect(find.text('まだ決めていない')).right, lessThanOrEqualTo(375));
  });

  testWidgets('SE・文字 1.35 倍: ホームの試験までの日数は大きくしすぎない（「解き始める」を押し下げない）', (tester) async {
    await _seSize(tester);
    final state = AppState(ApiClient(baseUrl: 'http://test', client: MockClient((_) async => http.Response('', 500))));
    state.home = {'daysToExam': 314, 'examDate': '2027-10-17', 'progress': <String, Object>{}};
    await tester.pumpWidget(
      _app(
        const Scaffold(body: SingleChildScrollView(child: TodaySection())),
        state: state,
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getSize(find.byType(CountUp)).height, lessThanOrEqualTo(60));
  });

  testWidgets('通知を断ったときの知らせから「設定」アプリを開ける', (tester) async {
    final bar = notifyDeniedSnackBar();
    expect(bar.action?.label, '設定を開く');
  });

  testWidgets('文字を大きく: 解答用紙の楕円の数字が楕円からはみ出さない', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(body: Center(child: MarkOval(n: 3, marked: false))), scale: 2));
    // 楕円の大きさは決まっているので、数字には文字の拡大を効かせない（実機の 1.35 倍で下にはみ出していた）
    expect(tester.widget<Text>(find.text('3')).textScaler, TextScaler.noScaling);
  });
}
