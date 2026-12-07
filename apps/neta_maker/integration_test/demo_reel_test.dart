import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_maker/data/purchase_repository.dart';
import 'package:neta_maker/data/summon_prefs.dart';
import 'package:neta_maker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 動きの見本の動画を撮るための流れ（人が触る速さで進める）。
///
///   xcrun simctl io <端末> recordVideo ... を裏で動かしながら
///   flutter test integration_test/demo_reel_test.dart -d <端末>
///
/// 「DEMO START」と出たら録画を始め、「DEMO END」で止める。
/// 名前を入れる → 召喚の動画（SSR） → カード → パーティ診断。
/// いちか・とうまは SSR、ゆうと・こはるは SR になる名前（screenshots_test.dart と同じ）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// 実時間で待つ（動画はホスト側で進むので、テストの時計ではなく本当の時間で待つ）。
  Future<void> wait(WidgetTester tester, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 30));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  /// 1 文字ずつ入れて、打っているように見せる。
  Future<void> type(WidgetTester tester, Finder field, String text) async {
    await tester.tap(field);
    await wait(tester, 400);
    final controller = tester.widget<TextField>(field).controller!;
    for (var i = 1; i <= text.length; i++) {
      controller.text = text.substring(0, i);
      await wait(tester, 260);
    }
    await wait(tester, 400);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await wait(tester, 1200);
  }

  testWidgets('動きの見本', (tester) async {
    // 広告除去を買った状態にして、テスト広告の枠を写さない
    // （課金の入口は今は閉じているので、テストの間だけ開ける）。
    debugPurchasesEnabled = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('neta_maker_ads_removed_v1', true);
    await prefs.setBool('neta_maker_summon_sound_v1', false);
    await SummonSound.load(); // main() を通らないので、保存値をここで読む
    final purchases = PurchaseRepository();
    await purchases.init();

    await tester.pumpWidget(NetaMakerApp(purchases: purchases));
    await tester.pumpAndSettle();
    await wait(tester, 1500);

    debugPrint('DEMO START');
    await wait(tester, 1200);

    // 二つ名カード: 名前を入れて召喚。
    await tester.tap(find.text('二つ名カード'));
    await wait(tester, 800);
    await type(tester, find.byType(TextField), 'いちか');
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(tester, 600);
    await tester.tap(find.byKey(const Key('goButton')));
    await wait(tester, 9000);
    expect(find.text('いちか の二つ名'), findsWidgets);
    await wait(tester, 1500);
    await back(tester);

    // パーティ診断: 4 人の名前で。
    await tester.tap(find.text('パーティ診断'));
    await wait(tester, 800);
    await type(tester, find.byType(TextField), 'とうま');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.tap(find.byKey(const Key('goButton')));
    await wait(tester, 1200);
    await type(tester, find.byKey(const Key('partyName1')), 'ゆうと');
    await type(tester, find.byKey(const Key('partyName2')), 'こはる');
    await type(tester, find.byKey(const Key('partyName3')), 'さくら');
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(tester, 600);
    await tester.tap(find.byKey(const Key('partyGo')));
    await wait(tester, 5000);
    debugPrint('DEMO END');
    await wait(tester, 500);
  });
}
