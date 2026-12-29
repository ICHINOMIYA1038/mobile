import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sc_talk/api/client.dart';
import 'package:sc_talk/main.dart';
import 'package:sc_talk/state/app_state.dart';
import 'package:sc_talk/today.dart';

/// 通しの確認: 起動 → 下のタブを全部開く → 本試験形式（科目A-2の四択・科目Bの記述）。
/// 手元のサイトに向けて動かす（AI はモックの定型文。サイトの worktree で `pnpm dev --port 3150`）:
///   tool/shots.sh <シミュレーターの UDID> tool/shots integration_test/sc_flow_test.dart --dart-define=API_BASE=http://localhost:3150
/// 「SHOT 名前」を出したところで tool/shots.sh が画面を撮る。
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

  Finder tab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester, 1);
    await tester.tap(f);
  }

  testWidgets('タブ・本試験形式（四択・事例の記述）', (tester) async {
    final state = AppState(ApiClient());
    await Today.markOnboarded(); // 初回の画面は飛ばす
    await tester.pumpWidget(AppScope(state: state, child: const App()));
    await state.init();
    await settle(tester);
    expect(find.text('pAIrOf 支援士'), findsOneWidget);
    await shot(tester, '01_home');
    for (final t in ['復習', '図解', '設定', '本試験形式']) {
      await tester.tap(tab(t));
      await settle(tester, 3);
      expect(tester.takeException(), isNull, reason: t);
      await shot(tester, 'tab_$t');
    }
    await tapVisible(tester, find.byKey(const Key('items-ch01')));
    await settle(tester, 3);
    await shot(tester, '02_choice');
    // 四択6問と語句1問を送って、事例1の設問3（記述）へ
    for (var i = 0; i < 8; i++) {
      await tapVisible(tester, find.byKey(const Key('item-next')));
      await settle(tester, 1);
    }
    final field = find.byKey(const Key('part-設問3'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '怪しい送信元からアクセスされているから');
    await settle(tester, 1);
    expect(find.text('19 / 40字'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('item-grade')));
    await settle(tester, 3);
    expect(find.text('解答例'), findsOneWidget);
    await tester.ensureVisible(find.text('解答例'));
    await shot(tester, '03_essay');
    expect(tester.takeException(), isNull);
  });
}
