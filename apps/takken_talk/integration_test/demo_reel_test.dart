import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/daily_reminder.dart';
import 'package:takken_talk/main.dart';
import 'package:takken_talk/screens/pro/mock_result_screen.dart';
import 'package:takken_talk/screens/pro/mock_screen.dart';
import 'package:takken_talk/screens/study_screen.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/today.dart';

/// 動きを見せる動画（20〜40秒）の素材を、人が触る速さで流す。録画は外から（「DEMO START」で始め、終わったら止める）。
/// 「MARK keep|skip 名前」は編集の目印（skip の区間は動画から切る）。
/// 本番には向けない: store_shots_test.dart と同じく、手元のサイト（pairof-shikaku の pnpm dev）と、そこで作った Pro の学習者で流す。
///   flutter test integration_test/demo_reel_test.dart -d UDID --dart-define=API_BASE=http://localhost:3130 \
///     --dart-define=PRO_TOKEN=… --dart-define=PRO_USER=… --dart-define=TODAY_KEY=… --dart-define=MOCK_KEY=…
/// TODAY_KEY は ○× の正答（「問題ID:1か0」をカンマで）。MOCK_KEY は 4択模試の正答（「m4-…:番号」をカンマで）。
const _proToken = String.fromEnvironment('PRO_TOKEN');
const _proUser = String.fromEnvironment('PRO_USER');
const _todayKey = String.fromEnvironment('TODAY_KEY');
const _mockKey = String.fromEnvironment('MOCK_KEY');

Map<String, int> _parseKey(String s) => {for (final p in s.split(',').where((p) => p.contains(':'))) p.substring(0, p.lastIndexOf(':')): int.parse(p.substring(p.lastIndexOf(':') + 1))};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// 実時間で待つ（pumpAndSettle だと動きが一瞬で終わる）
  Future<void> wait(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 20).round(); i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  void mark(String kind, String name) {
    // ignore: avoid_print
    print('MARK $kind $name');
  }

  Future<bool> waitFor(WidgetTester tester, Finder f, [int seconds = 30]) async {
    for (var i = 0; i < seconds * 20; i++) {
      if (f.evaluate().isNotEmpty) return true;
      await tester.pump(const Duration(milliseconds: 50));
    }
    return f.evaluate().isNotEmpty;
  }

  Future<void> tapAt(WidgetTester tester, Finder f, {double before = 0.9, double after = 1.2}) async {
    await tester.ensureVisible(f);
    await wait(tester, before);
    await tester.tap(f);
    await wait(tester, after);
  }

  testWidgets('動きの動画', (tester) async {
    expect(_proToken, isNotEmpty, reason: '--dart-define=PRO_TOKEN=… が要る');
    expect(const String.fromEnvironment('API_BASE'), startsWith('http://localhost'), reason: '本番に記録しない');
    final todayKey = _parseKey(_todayKey);
    final mockKey = _parseKey(_mockKey);
    expect(todayKey, isNotEmpty, reason: '--dart-define=TODAY_KEY=… が要る');
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ps_token', _proToken);
    await prefs.setString('ps_user_id', _proUser);
    await Today.clear(_proUser);
    await Today.markOnboarded();
    await DailyReminder.instance.takeAsk(); // 結果の画面で通知の案内を出さない
    final now = DateTime.parse(jstDay());
    for (var d = 1; d <= 4; d++) {
      await Today.markDone(_proUser, Today.ymd(now.subtract(Duration(days: d))));
    }
    final state = AppState(ApiClient());
    await tester.pumpWidget(AppScope(state: state, child: const App()));
    await state.init();
    expect(await waitFor(tester, find.text('解き始める')), isTrue);
    await wait(tester, 1);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);

    // ホーム（試験までの日数・今週の花丸・今日の10問）
    // ignore: avoid_print
    print('DEMO START');
    await wait(tester, 2.0); // 録画が立ち上がるまで
    mark('keep', 'home');
    await wait(tester, 2.0);

    // 今日の10問: 1問目は正解の丸 → 2問目をまちがえて揺れと段の解説 → 「なぜ？」
    await tapAt(tester, find.text('解き始める'), before: 0.3, after: 0.5);
    expect(await waitFor(tester, find.text('○ 正しい', findRichText: true)), isTrue);
    final draft = tester.widget<StudyScreen>(find.byType(StudyScreen)).draft;
    final n = draft.questions.length;
    for (var i = 0; i < n; i++) {
      final id = draft.questions[i]['id'] as String;
      final right = (todayKey[id] ?? 1) == 1;
      final pick = i == 1 ? !right : right;
      if (i >= 3 && i < n - 1) {
        mark('skip', 'q$i');
      } else {
        mark('keep', 'q$i');
      }
      final fast = i >= 3 && i < n - 1;
      final choice = find.text(pick ? '○ 正しい' : '× 誤り', findRichText: true).first;
      await tapAt(tester, choice, before: fast ? 0.2 : 1.0, after: fast ? 0.6 : 1.6);
      if (i == 1) {
        // 段の解説を見せてから「なぜ？」
        final why = find.byKey(const ValueKey('ask_why'));
        await wait(tester, 0.6);
        await tester.scrollUntilVisible(
          why,
          120,
          scrollable: find.descendant(of: find.byType(StudyScreen), matching: find.byType(Scrollable)).first,
          duration: const Duration(milliseconds: 120),
        );
        await wait(tester, 1.6);
        await tapAt(tester, why, before: 0.8, after: 1.0);
        mark('skip', 'why_wait');
        for (var s = 0; s < 90 && find.text('AI が考えています…').evaluate().isNotEmpty; s++) {
          await wait(tester, 0.5);
        }
        // 返答が流れ始めたところから見せる
        mark('keep', 'why');
        await wait(tester, 3.5);
        await tapAt(tester, find.text('問題に戻る'), before: 0.3, after: 0.8);
      }
      final next = find.textContaining(RegExp('次の問題|今回の結果を見る'));
      // 解説が長いとボタンは画面の外（まだ組み立てられていない）にあるので、見えるまで下へ送る
      await tester.scrollUntilVisible(
        next,
        300,
        scrollable: find.descendant(of: find.byType(StudyScreen), matching: find.byType(Scrollable)).first,
      );
      await tapAt(tester, next.first, before: fast ? 0.1 : 0.5, after: fast ? 0.3 : 0.5);
    }
    // 結果: 花丸・正解数の数え上げ・続けた日数
    mark('keep', 'today_result');
    await wait(tester, 3.2);
    await tapAt(tester, find.text('ホームに戻る').first, before: 0.6, after: 0.2);
    // ホームで今日に花丸と紙吹雪
    await wait(tester, 3.0);

    // 4択の模擬試験: 何問か塗る → 出す → 結果（点数の数え上げと合格ライン）
    mark('skip', 'mock_prepare');
    final exam = await state.api.startMock4();
    final qs = (exam['questions'] as List).map((q) => (q as Map)['id'] as String).toList();
    var wrong = 0;
    int pickMock(int i) {
      final right = mockKey[qs[i]] ?? 1;
      if (wrong < 11 && i % 4 == 1) {
        wrong++;
        return right % 4 + 1;
      }
      return right;
    }

    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => MockExamScreen(exam: exam),
        settings: const RouteSettings(name: 'pro_mock_exam'),
      ),
    );
    expect(await waitFor(tester, find.byKey(const ValueKey('mock_opt_1'))), isTrue);
    await wait(tester, 0.4);
    mark('keep', 'mock');
    for (var i = 0; i < 2; i++) {
      // 塗ると少し置いて次の問へ進む
      await tapAt(tester, find.byKey(ValueKey('mock_opt_${pickMock(i)}')), before: 1.0, after: 1.0);
    }
    mark('skip', 'mock_fill');
    for (var i = 2; i < qs.length; i++) {
      final opt = find.byKey(ValueKey('mock_opt_${pickMock(i)}'));
      await tester.ensureVisible(opt);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(opt);
      await wait(tester, 0.6);
    }
    await tester.tap(find.byKey(const ValueKey('mock_submit')));
    await wait(tester, 1);
    if (find.byKey(const ValueKey('mock_submit_ok')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('mock_submit_ok')));
    }
    expect(await waitFor(tester, find.byType(MockResultScreen), 60), isTrue);
    mark('keep', 'mock_result');
    await wait(tester, 5.0);
    mark('end', 'done');
    await wait(tester, 0.5);
    expect(tester.takeException(), isNull);
  });
}
