import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/daily_reminder.dart';
import 'package:fp1_talk/main.dart';
import 'package:fp1_talk/screens/items/item_set_screen.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:fp1_talk/today.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 動きを見せる動画（20〜40秒）の素材を、人が触る速さで流す。録画は外から（「DEMO START」で始め、終わったら止める）。
/// 「MARK keep|skip 名前」は編集の目印（skip の区間は動画から切る）。
/// 本番には向けない: store_shots_test.dart と同じく、手元のサイト（pairof-shikaku の pnpm dev）と、そこで作った Pro の学習者で流す。
///   flutter test integration_test/demo_reel_test.dart -d UDID --dart-define=API_BASE=http://localhost:3171 \
///     --dart-define=PRO_TOKEN=… --dart-define=PRO_USER=… --dart-define=TODAY_KEY=…
/// TODAY_KEY は基礎編の四答択一の正答（「fp1-…:番号」をカンマで）。
const _proToken = String.fromEnvironment('PRO_TOKEN');
const _proUser = String.fromEnvironment('PRO_USER');
const _todayKey = String.fromEnvironment('TODAY_KEY');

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
    final key = {for (final p in _todayKey.split(',').where((s) => s.contains(':'))) p.split(':')[0]: int.parse(p.split(':')[1])};
    expect(key, isNotEmpty, reason: '--dart-define=TODAY_KEY=… が要る');
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ps_token', _proToken);
    await prefs.setString('ps_user_id', _proUser);
    await Today.markOnboarded();
    await Today.clear(_proUser);
    await DailyReminder.instance.takeAsk(); // 結果の画面で通知の案内を出さない
    final now = DateTime.parse(jstDay());
    for (var d = 1; d <= 4; d++) {
      await Today.markDone(_proUser, Today.ymd(now.subtract(Duration(days: d))));
    }
    final state = AppState(ApiClient());
    await tester.pumpWidget(AppScope(state: state, child: const App()));
    await state.init();
    expect(await waitFor(tester, find.byKey(const Key('today-start'))), isTrue);
    await wait(tester, 1);

    // ホーム（試験までの日数・今週の花丸・今日の N 問）
    // ignore: avoid_print
    print('DEMO START');
    await wait(tester, 2.0); // 録画が立ち上がるまで
    mark('keep', 'home');
    await wait(tester, 2.0);

    // 今日の N 問: 1問目は正解の赤ペンの丸 → 2問目をまちがえて選択肢ごとの解説 → 「なぜ？」→ 残り → 結果の花丸
    await tapAt(tester, find.byKey(const Key('today-start')), before: 0.3, after: 0.5);
    expect(await waitFor(tester, find.byKey(const Key('option-1'))), isTrue);
    final today = (tester.state(find.byType(ItemSetScreen)).widget as ItemSetScreen).today!;
    final n = today.items.length;
    for (var i = 0; i < n; i++) {
      final fast = i >= 2 && i < n - 1;
      mark(fast ? 'skip' : 'keep', 'q$i');
      final right = key[today.items[i]['id']] ?? 1;
      final pick = i == 1 ? right % 4 + 1 : right;
      await tapAt(tester, find.byKey(Key('option-$pick')), before: fast ? 0.2 : 1.2, after: fast ? 0.4 : 0.2);
      expect(await waitFor(tester, find.byKey(const Key('item-result'))), isTrue);
      await wait(tester, fast ? 0.3 : 1.6);
      if (i == 1) {
        // 正しい番号の赤ペンの丸・選んだ番号の斜線・選択肢ごとの解説を見せてから「なぜ？」
        // ignore: use_build_context_synchronously
        Scrollable.ensureVisible(tester.element(find.byKey(const Key('option-1'))), alignment: 0.08, duration: const Duration(milliseconds: 600));
        await wait(tester, 1.8);
        final why = find.byKey(const ValueKey('ask_why'));
        expect(why, findsOneWidget);
        await tapAt(tester, why, before: 0.8, after: 1.0);
        mark('skip', 'why_wait');
        for (var s = 0; s < 180 && find.text('AI が考えています…').evaluate().isNotEmpty; s++) {
          await wait(tester, 0.5);
        }
        mark('keep', 'why');
        await wait(tester, 3.5);
        await tapAt(tester, find.text('問題に戻る'), before: 0.3, after: 0.8);
      }
      final next = find.byKey(Key(i == n - 1 ? 'today-result' : 'item-next'));
      await tapAt(tester, next, before: fast ? 0.1 : 0.5, after: fast ? 0.3 : 0.4);
    }
    // 結果: 花丸・正解数の数え上げ
    expect(await waitFor(tester, find.byKey(const Key('today-home'))), isTrue);
    mark('keep', 'today_result');
    await wait(tester, 3.2);
    await tapAt(tester, find.byKey(const Key('today-home')), before: 0.6, after: 0.2);
    // ホームで今日に花丸と紙吹雪
    await wait(tester, 3.2);
    mark('end', 'done');
    await wait(tester, 0.5);
    expect(tester.takeException(), isNull);
  });
}
