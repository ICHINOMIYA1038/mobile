// 動きの見本の動画を撮るためのテスト。人が触る速さで、進行表 → 縛りのテープ → 役を引く → 公演モードの幕とタイマー → 振り返り（種明かし）、と進める。
// 「DEMO START」「DEMO END」の間を xcrun simctl io recordVideo で録る。テスト広告を写さないため、広告を読まずに流す。
import 'package:etude_generator/data/ad_service.dart';
import 'package:etude_generator/data/purchase_repository.dart';
import 'package:etude_generator/main.dart';
import 'package:etude_generator/ui/show_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 実時間で待ちながら画面を描き続ける
Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

Future<void> _tapText(WidgetTester tester, String text, {double before = 0.8, double after = 1.2}) async {
  final f = find.text(text);
  await tester.ensureVisible(f);
  await _wait(tester, before);
  await tester.tap(f);
  await _wait(tester, after);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  /// 役を全員分引いて、配役を終える
  Future<void> drawAllRoles(WidgetTester tester, {double hold = 1.2}) async {
    if (find.text('わかりました').evaluate().isNotEmpty) {
      await _tapText(tester, 'わかりました', before: 0.4, after: 0.6);
    }
    for (var i = 0; i < 4; i++) {
      final draw = find.textContaining('の役を引く');
      if (draw.evaluate().isEmpty) break;
      await _wait(tester, 0.4);
      await tester.tap(draw);
      await _wait(tester, i == 0 ? hold : 0.5);
      final next = find.text('次の人へ').evaluate().isNotEmpty ? '次の人へ' : '配役完了';
      await _tapText(tester, next, before: 0.2, after: 0.5);
    }
  }

  testWidgets('demo reel', (tester) async {
    // 広告は読まない（買い切りを隠している間は「広告を消す」が効かないため、広告そのものを止める）
    AdService.disableForTests = true;
    final purchases = PurchaseRepository();
    await tester.pumpWidget(EtudeApp(purchases: purchases));
    await tester.pumpAndSettle();
    debugPrint('DEMO START');
    await _wait(tester, 1.5);

    // 稽古の進行表：名前回し → ワンワード
    await _tapText(tester, '始める：名前回し');
    await _tapText(tester, '済んだ：次へ', after: 1.0);
    await _tapText(tester, '始める：ワンワード・ストーリー', after: 1.6);
    await _tapText(tester, '済んだ：次へ', after: 1.0);

    // お題に縛りのテープを重ねる
    await _tapText(tester, '次へ：A組のお題を引く', after: 1.5);
    await _tapText(tester, '＋ 縛りをもう 1 枚', after: 1.3);
    await _tapText(tester, '＋ 縛りをもう 1 枚', before: 0.4, after: 1.5);

    // 役を引く
    await _tapText(tester, '役を配る', after: 1.0);
    await drawAllRoles(tester, hold: 1.8);

    // 公演モード：幕が開いてタイマーが動く
    await _tapText(tester, '公演モードで始める', after: 1.2);
    await _tapText(tester, '幕を開けてスタート', after: 4.5);

    // 時間切れの後の「種明かし」と同じ振り返りの画面へ（待ち時間を詰めるため、ここだけ直接開く）
    final show = tester.widget<ShowScreen>(find.byType(ShowScreen));
    Navigator.of(tester.element(find.byType(ShowScreen))).pushReplacement(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'reflection'),
        builder: (_) => ReflectionScreen(prompt: show.prompt, onFinished: show.onFinished),
      ),
    );
    await _wait(tester, 2.5);
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isNotEmpty) {
      for (var i = 0; i < 20; i++) {
        await tester.drag(scrollable.first, const Offset(0, -30), warnIfMissed: false);
        await _wait(tester, 0.05);
      }
      await _wait(tester, 1.5);
    }
    debugPrint('DEMO END');
    await _wait(tester, 1.0);
  });
}
