import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/main.dart';
import 'package:takken_talk/screens/pro/mock_screen.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/today.dart';

/// ストアの画像の素材を撮る。「SHOT 名前」で外から撮る（tool/store_shots.sh）。
/// 本番には向けない: 手元のサイト（pairof-shikaku の pnpm dev）と、そこで作った Pro の学習者で撮る。
/// 会話と「なぜ？」は本物の AI で撮りたいので、手元のサイトは鍵を入れて起動する（AI の鍵だけ。記録は手元の D1）:
///   CLOUDFLARE_INCLUDE_PROCESS_ENV=true bws-run --app PAIROF_SHIKAKU all -- pnpm dev --port 3130
///   tool/store_shots.sh UDID 出力先 --dart-define=API_BASE=http://localhost:3130 --dart-define=PRO_TOKEN=… --dart-define=PRO_USER=… --dart-define=MOCK_KEY=…
/// MOCK_KEY は 4択模試の正答（「m4-…:番号」をカンマで）。結果の画面を合格の点数で撮るため。
/// 価格・「無料」が写る画面は撮らない（Guideline 2.3.7）。
const _proToken = String.fromEnvironment('PRO_TOKEN');
const _proUser = String.fromEnvironment('PRO_USER');
const _mockKey = String.fromEnvironment('MOCK_KEY');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, [int seconds = 4]) async {
    for (var i = 0; i < seconds * 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    // ignore: avoid_print
    print('SHOT $name');
    await settle(tester, 3);
  }

  Future<bool> waitFor(WidgetTester tester, Finder f, [int seconds = 20]) async {
    for (var i = 0; i < seconds * 10; i++) {
      if (f.evaluate().isNotEmpty) return true;
      await tester.pump(const Duration(milliseconds: 100));
    }
    return f.evaluate().isNotEmpty;
  }

  /// 本物の AI の返答を待つ（次に聞ける問いのチップが出て、考え中の表示が消えるまで）
  Future<void> waitReply(WidgetTester tester, {int seconds = 90}) async {
    await settle(tester, 4);
    for (var i = 0; i < seconds; i++) {
      await settle(tester, 1);
      final busy = find.byType(CircularProgressIndicator).evaluate().isNotEmpty || find.text('AI が考えています…').evaluate().isNotEmpty;
      if (!busy && find.byType(ActionChip).evaluate().isNotEmpty) return;
    }
  }

  Future<void> say(WidgetTester tester, String text) async {
    await tester.tap(find.byType(TextField).first);
    await settle(tester, 1);
    await tester.enterText(find.byType(TextField).first, text);
    await settle(tester, 1);
    String typed() => tester.widget<TextField>(find.byType(TextField).first).controller?.text ?? '';
    for (var i = 0; i < 20 && typed().isNotEmpty; i++) {
      await tester.tap(find.widgetWithText(FilledButton, '送る'), warnIfMissed: false);
      await settle(tester, 3);
    }
    await settle(tester, 6);
    await waitReply(tester);
    await settle(tester, 4);
    final jump = find.text('↓ 最新の返答へ');
    if (jump.evaluate().isNotEmpty) {
      await tester.tap(jump.first);
      await settle(tester, 2);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 2);
  }

  Future<void> scrollTo(WidgetTester tester, Finder f, [double alignment = 0.05]) async {
    await tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    // ignore: use_build_context_synchronously
    Scrollable.ensureVisible(tester.element(f), alignment: alignment);
    await settle(tester, 1);
  }

  testWidgets('ストアの画像', (tester) async {
    expect(_proToken, isNotEmpty, reason: '--dart-define=PRO_TOKEN=… が要る');
    expect(const String.fromEnvironment('API_BASE'), startsWith('http://localhost'), reason: '本番に記録しない');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ps_token', _proToken);
    await prefs.setString('ps_user_id', _proUser);
    await Today.clear(_proUser);
    await Today.markOnboarded();
    final state = AppState(ApiClient());
    await tester.pumpWidget(AppScope(state: state, child: const App()));
    await state.init();
    await settle(tester, 6);
    expect(state.me?['pro'], isTrue);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);

    // 1. ホーム（試験までの日数・今週の花丸・今日の10問・1周目）
    await shot(tester, 'today');

    // 2. 今日の10問: まちがえる → 赤ペンと5段の解説 → 先生に「なぜ？」
    await tester.tap(find.text('解き始める'));
    expect(await waitFor(tester, find.text('○ 正しい', findRichText: true)), isTrue);
    for (var i = 0; i < 10; i++) {
      await tester.ensureVisible(find.text('○ 正しい', findRichText: true).first);
      await tester.tap(find.text('○ 正しい', findRichText: true).first);
      await settle(tester, 3);
      if (find.byKey(const ValueKey('ask_why')).evaluate().isNotEmpty) break;
      await tester.ensureVisible(find.textContaining(RegExp('次の問題|結果を見る')).first);
      await tester.tap(find.textContaining(RegExp('次の問題|結果を見る')).first);
      await settle(tester, 3);
    }
    final why = find.byKey(const ValueKey('ask_why'));
    expect(why, findsOneWidget);
    // 「なぜ？」のボタンが画面の下のほうに来るように（上に赤ペンの丸と解説）
    // ignore: use_build_context_synchronously
    Scrollable.ensureVisible(tester.element(why), alignment: 0.92);
    await settle(tester, 1);
    await shot(tester, 'redpen');
    await tester.ensureVisible(why);
    await settle(tester, 1);
    await tester.tap(why);
    await waitReply(tester);
    await settle(tester, 3);
    await shot(tester, 'why');
    nav.popUntil((r) => r.isFirst);
    await settle(tester, 3);

    // 3. 模擬試験（4択・50問・2時間）: 11問塗って12問目、見直しの印
    final key = {for (final p in _mockKey.split(',').where((s) => s.contains(':'))) p.split(':')[0]: int.parse(p.split(':')[1])};
    final exam = await state.api.startMock4();
    final qs = (exam['questions'] as List).map((q) => (q as Map)['id'] as String).toList();
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => MockExamScreen(exam: exam),
        settings: const RouteSettings(name: 'pro_mock_exam'),
      ),
    );
    expect(await waitFor(tester, find.byKey(const ValueKey('mock_opt_1'))), isTrue);
    // 合格ラインを少し越える点に（権利関係で何問か落とす）
    var wrong = 0;
    int pick(int i) {
      final right = key[qs[i]] ?? 1;
      if (wrong < 11 && i % 4 == 1) {
        wrong++;
        return right % 4 + 1;
      }
      return right;
    }

    for (var i = 0; i < 11; i++) {
      final opt = find.byKey(ValueKey('mock_opt_${pick(i)}'));
      await tester.ensureVisible(opt);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(opt);
      await settle(tester, 1);
    }
    await settle(tester, 2);
    await shot(tester, 'mock');
    for (var i = 11; i < qs.length; i++) {
      final opt = find.byKey(ValueKey('mock_opt_${pick(i)}'));
      await tester.ensureVisible(opt);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(opt);
      await settle(tester, 1);
    }
    await tester.tap(find.byKey(const ValueKey('mock_submit')));
    await settle(tester, 2);
    if (find.byKey(const ValueKey('mock_submit_ok')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('mock_submit_ok')));
    }
    expect(await waitFor(tester, find.text('問ごとの答え'), 60), isTrue);
    await settle(tester, 2);
    await shot(tester, 'result');
    nav.popUntil((r) => r.isFirst);
    await settle(tester, 3);

    // 4. 苦手分析（予測点・AI の学習プラン）
    await tester.scrollUntilVisible(find.text('苦手分析と学習プラン'), 200, scrollable: find.byType(Scrollable).first);
    await settle(tester, 1);
    await tester.tap(find.text('苦手分析と学習プラン'));
    expect(await waitFor(tester, find.text('AI の学習プラン'), 120), isTrue);
    await settle(tester, 3);
    await shot(tester, 'forecast');
    await scrollTo(tester, find.text('AI の学習プラン'));
    await shot(tester, 'plan');
    nav.popUntil((r) => r.isFirst);
    await settle(tester, 3);

    // 5. 先生との会話: 第1章 → 図 → ○×
    await tester.scrollUntilVisible(find.text('第1章').first, 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('第1章').first);
    await waitReply(tester);
    await say(tester, '図で見せてください');
    await shot(tester, 'chat_figure');
    await say(tester, '宅地に当たる。次は○×の問題を出してください');
    await shot(tester, 'chat_question');
    nav.popUntil((r) => r.isFirst);
    await settle(tester, 2);

    // 6. 過去問の一覧（回ごと）
    await tester.tap(find.text('過去問').last);
    await settle(tester, 4);
    await tester.tap(find.text('回ごと'));
    await settle(tester, 2);
    await shot(tester, 'kakomon');
    expect(tester.takeException(), isNull);
  });
}
