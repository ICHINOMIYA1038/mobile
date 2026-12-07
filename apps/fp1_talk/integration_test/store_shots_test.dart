import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/daily_reminder.dart';
import 'package:fp1_talk/main.dart';
import 'package:fp1_talk/screens/items/item_set_screen.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:fp1_talk/today.dart';
import 'package:fp1_talk/widgets/figure/figure_view.dart';

/// ストアの画像の素材を撮る（本物の AI）。「SHOT 名前」で外から撮る（tool/store_shots.sh）。
/// 価格・「無料」が写る画面は撮らない（Guideline 2.3.7）。広告が写らないように Pro の学習者で撮る。
/// 本番には向けない: 手元のサイト（pairof-shikaku の pnpm dev）と、そこで作った Pro の学習者で撮る（docs/store-listing.md「撮り方」）。
/// 会話と「なぜ？」は本物の AI で撮りたいので、手元のサイトは AI の鍵を環境変数で渡して起動する（記録は手元の D1）:
///   CLOUDFLARE_INCLUDE_PROCESS_ENV=true bws-run --app PAIROF_SHIKAKU all -- pnpm dev --port 3171
///   tool/store_shots.sh UDID 出力先 --dart-define=API_BASE=http://localhost:3171 --dart-define=PRO_TOKEN=… --dart-define=PRO_USER=… --dart-define=TODAY_KEY=…
/// TODAY_KEY は基礎編の四答択一の正答（「fp1-…:番号」をカンマで）。今日の N 問を 2 問だけまちがえて花丸の結果で撮るため。
const _proToken = String.fromEnvironment('PRO_TOKEN');
const _proUser = String.fromEnvironment('PRO_USER');
const _todayKey = String.fromEnvironment('TODAY_KEY');
const _onlyToday = bool.fromEnvironment('ONLY_TODAY'); // 今日の N 問の 4 枚だけ撮り直すとき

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

  Finder tab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester, 1);
    await tester.tap(f);
  }

  /// 本物の AI の返答を待つ（送るボタンが使えて、選択肢のチップが出るまで）
  Future<void> waitReply(WidgetTester tester, {int seconds = 60}) async {
    await settle(tester, 4);
    for (var i = 0; i < seconds; i++) {
      await settle(tester, 1);
      final send = find.widgetWithText(FilledButton, '送る');
      if (send.evaluate().isNotEmpty && find.byType(CircularProgressIndicator).evaluate().isEmpty && find.byType(ActionChip).evaluate().isNotEmpty) return;
    }
  }

  /// 文字で送って返答を待ち、最新の返答まで送る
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

  testWidgets('ストアの画像', (tester) async {
    expect(_proToken, isNotEmpty, reason: '--dart-define=PRO_TOKEN=… が要る');
    expect(const String.fromEnvironment('API_BASE'), startsWith('http://localhost'), reason: '本番に記録しない');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ps_token', _proToken);
    await prefs.setString('ps_user_id', _proUser);
    final state = AppState(ApiClient());
    await Today.markOnboarded(); // 初回の画面（試験日・1日の量・1問目）は飛ばす
    // 今日の分は組み直し、きのうまでの 5 日は終えた日にする（今週の花丸）
    await Today.clear(_proUser);
    await DailyReminder.instance.takeAsk(); // 結果の画面で毎日の通知の案内を出さない（1回だけ聞く分をここで使う）
    final now = DateTime.parse(jstDay());
    for (var d = 1; d <= 5; d++) {
      await Today.markDone(_proUser, Today.ymd(now.subtract(Duration(days: d))));
    }
    await tester.pumpWidget(AppScope(state: state, child: const App()));
    await state.init();
    await settle(tester, 6);
    expect(state.me?['pro'], isTrue);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);

    // 1. ホーム（試験までの日数・今週の花丸・今日の N 問・1周目）
    await shot(tester, 'today');

    // 2. 今日の N 問: 2問目をまちがえる → 赤ペンの丸 → 先生に「なぜ？」→ 残りを解いて結果（花丸）
    final key = {for (final p in _todayKey.split(',').where((s) => s.contains(':'))) p.split(':')[0]: int.parse(p.split(':')[1])};
    expect(key, isNotEmpty, reason: '--dart-define=TODAY_KEY=… が要る');
    await tapVisible(tester, find.byKey(const Key('today-start')));
    expect(await waitFor(tester, find.byKey(const Key('option-1'))), isTrue);
    final screen = tester.state(find.byType(ItemSetScreen));
    final today = (screen.widget as ItemSetScreen).today!;
    for (var i = 0; i < today.items.length; i++) {
      final right = key[today.items[i]['id']] ?? 1;
      final pick = i == 1 || i == 6 ? right % 4 + 1 : right;
      await tapVisible(tester, find.byKey(Key('option-$pick')));
      expect(await waitFor(tester, find.byKey(const Key('item-result'))), isTrue);
      await settle(tester, 3);
      if (i == 1) {
        final why = find.byKey(const ValueKey('ask_why'));
        expect(why, findsOneWidget);
        // 選択肢の 1 が画面の上に来るように（正しい番号の赤ペンの丸・選んだ番号の斜線・選択肢ごとの解説）
        // ignore: use_build_context_synchronously
        Scrollable.ensureVisible(tester.element(find.byKey(const Key('option-1'))), alignment: 0.08);
        await settle(tester, 2);
        await shot(tester, 'redpen');
        await tapVisible(tester, why);
        await settle(tester, 6);
        for (var s = 0; s < 90 && find.byType(ActionChip).evaluate().isEmpty; s++) {
          await settle(tester, 1);
        }
        await settle(tester, 3);
        await shot(tester, 'why');
        await tester.tap(find.text('問題に戻る'));
        await settle(tester, 2);
      }
      final next = find.byKey(Key(i == today.items.length - 1 ? 'today-result' : 'item-next'));
      await tapVisible(tester, next);
      await settle(tester, 2);
    }
    expect(await waitFor(tester, find.byKey(const Key('today-home'))), isTrue);
    await settle(tester, 4);
    await shot(tester, 'today_result');
    await tester.tap(find.byKey(const Key('today-home')));
    await settle(tester, 6);
    await shot(tester, 'today_done');
    nav.popUntil((r) => r.isFirst);
    await settle(tester, 2);
    if (_onlyToday) return;

    // 会話: 最初の説明 → 図 → ○×
    // 章の会話はホームの下のカリキュラムから（上は今日の10問）
    await tester.ensureVisible(find.text('第1章').first);
    await tester.tap(find.text('第1章').first);
    await waitReply(tester);
    await shot(tester, 'chat_first');
    // 「図で見せて」のチップ（まだ見ていない図がある論点で出る）。無ければ文字で頼む
    final figChip = find.widgetWithText(ActionChip, '図で見せて');
    if (figChip.evaluate().isNotEmpty) {
      await tester.tap(figChip.first);
      await settle(tester, 6);
      await waitReply(tester);
      await settle(tester, 3);
    } else {
      await say(tester, 'この論点を図で見せてください');
    }
    await shot(tester, 'chat_figure');
    // 返答が流れて図が上に隠れていたら、図が画面の上の方に来るまで戻す
    final fig = find.byType(FigureView);
    if (fig.evaluate().isNotEmpty) {
      // ignore: use_build_context_synchronously
      Scrollable.ensureVisible(tester.element(fig.last), alignment: 0.15);
      await settle(tester, 2);
      await shot(tester, 'chat_figure_view');
    }
    await say(tester, 'わかりました。次は○×の問題を出してください');
    await shot(tester, 'chat_question');
    await tester.pageBack();
    await settle(tester, 2);

    // 本試験形式: 一覧 → 基礎編（選択肢ごとの解説）→ AIに聞く
    await tester.tap(tab('本試験形式'));
    await settle(tester, 3);
    await shot(tester, 'items');
    await tapVisible(tester, find.byKey(const Key('items-2026-09-kiso')));
    expect(await waitFor(tester, find.byKey(const Key('option-1'))), isTrue);
    await shot(tester, 'kiso_question');
    await tapVisible(tester, find.byKey(const Key('option-1')));
    expect(await waitFor(tester, find.byKey(const Key('item-result'))), isTrue);
    await tester.ensureVisible(find.byKey(const Key('item-result')));
    await settle(tester, 2);
    await shot(tester, 'kiso_result');
    await tapVisible(tester, find.byKey(const Key('item-ask')));
    expect(await waitFor(tester, find.byKey(const Key('explain-cta'))), isTrue);
    await tester.tap(find.byKey(const Key('explain-cta')));
    await settle(tester, 45);
    await shot(tester, 'kiso_ask');
    await tester.tap(find.text('問題に戻る'));
    await settle(tester, 2);
    await tester.pageBack();
    await settle(tester, 3);

    // 応用編: 設例 → 計算問題（電卓・計算過程・欄ごとの採点）
    await tapVisible(tester, find.byKey(const Key('items-2026-09-ouyou')));
    await settle(tester, 4);
    await shot(tester, 'ouyou_case');
    await tester.tap(find.byKey(const Key('case-toggle')));
    await settle(tester, 1);
    await tapVisible(tester, find.byKey(const Key('item-next')));
    await settle(tester, 2);
    await tapVisible(tester, find.byKey(const Key('item-next')));
    await settle(tester, 2);
    await tapVisible(tester, find.byKey(const Key('part-①')));
    await tester.enterText(find.byKey(const Key('part-①')), '797874');
    await tapVisible(tester, find.byKey(const Key('process-①')));
    await tester.enterText(find.byKey(const Key('process-①')), '847,300×452/480＝797,874');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('calc-toggle')));
    await settle(tester, 1);
    for (final k in '8 4 7 3 0 0 × 4 5 2 ÷ 4 8 0 ='.split(' ')) {
      await tester.tap(find.byKey(Key('calc-$k')));
      await tester.pump(const Duration(milliseconds: 80));
    }
    await settle(tester, 1);
    await shot(tester, 'ouyou_calc');
    await tester.tap(find.byKey(const Key('calc-toggle')));
    await settle(tester, 1);
    await tapVisible(tester, find.byKey(const Key('part-②')));
    await tester.enterText(find.byKey(const Key('part-②')), '1498822');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 1);
    await tapVisible(tester, find.byKey(const Key('item-grade')));
    await settle(tester, 4);
    await tester.ensureVisible(find.byKey(const Key('item-result')));
    await settle(tester, 2);
    await shot(tester, 'ouyou_result');
    await tester.pageBack();
    await settle(tester, 3);

    // 図解ライブラリ・復習
    await tester.tap(tab('図解'));
    await settle(tester, 4);
    await shot(tester, 'library');
    await tester.tap(tab('復習'));
    await settle(tester, 4);
    await shot(tester, 'review');

    // Pro: 苦手分析（200点満点の予測点・AI の学習プラン）
    await tester.tap(tab('学ぶ'));
    await settle(tester, 3);
    await tester.scrollUntilVisible(find.byKey(const Key('tool-analysis')), 200, scrollable: find.byType(Scrollable).first);
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('tool-analysis')));
    expect(await waitFor(tester, find.text('AI の学習プラン'), 90), isTrue);
    await settle(tester, 3);
    await shot(tester, 'analysis_top');
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
      await settle(tester, 2);
      await shot(tester, 'analysis_$i');
    }
    await tester.pageBack();
    await settle(tester, 3);

    // Pro: 模擬試験（入口 → 基礎編を解く画面と電卓）
    await tester.scrollUntilVisible(find.byKey(const Key('tool-mock')), 200, scrollable: find.byType(Scrollable).first);
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('tool-mock')));
    expect(await waitFor(tester, find.byKey(const Key('mock-start-kiso'))), isTrue);
    await settle(tester, 2);
    await shot(tester, 'mock_intro');
    await tapVisible(tester, find.byKey(const Key('mock-start-kiso')));
    expect(await waitFor(tester, find.byKey(const Key('mock-clock'))), isTrue);
    await tapVisible(tester, find.byKey(const Key('option-2')));
    await settle(tester, 2);
    await shot(tester, 'mock_kiso');
    await tester.tap(find.byKey(const Key('mock-list')));
    await settle(tester, 2);
    await shot(tester, 'mock_list');
    expect(tester.takeException(), isNull);
  });
}
