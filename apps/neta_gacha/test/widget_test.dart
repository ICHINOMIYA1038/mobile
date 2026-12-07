import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/main.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/gacha/neta_card.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/ui/screens/live_mode_screen.dart';
import 'package:neta_gacha/ui/screens/settings_screen.dart';
import 'package:neta_gacha/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    // 前のテストの偽の時間の中で読んだ asset のキャッシュを、runAsync から待つと終わらない。
    rootBundle.clear();
    SharedPreferences.setMockInitialValues({});
    PurchaseRepository.instance = PurchaseRepository();
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
  });

  /// 札の 30 秒の時計を止めてからテストを終える（タイマーが残ると失敗になる）。
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('起動するとガチャの機械と場面のチップが出る', (tester) async {
    await tester.pumpWidget(const NetaGachaApp());
    await tester.pumpAndSettle();

    expect(find.text('ネタガチャ'), findsOneWidget);
    expect(find.byType(GachaStage), findsOneWidget);
    expect(find.text('開始'), findsOneWidget);
    expect(find.text('無言になった'), findsOneWidget);
    expect(find.text('ノブをまわす'), findsOneWidget);
    expect(find.text('配信モード'), findsOneWidget);
  });

  testWidgets('ノブを押すと演出のあと札が出て、「話した」で印が付き残り数が減る', (tester) async {
    final controller = GachaController();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: GachaScreen(controller: controller),
      ),
    );
    await tester.runAsync(controller.load);
    await tester.pumpAndSettle();
    final total = controller.poolSize;

    await tester.tap(find.byType(GachaStage));
    await tester.pump();
    await tester.pump(GachaStage.duration);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NetaCard), findsOneWidget);
    expect(find.byType(TalkedStamp), findsNothing);

    await tester.tap(find.text('話した'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(TalkedStamp), findsOneWidget);
    expect(controller.remainingCount, total - 1);
    expect(find.text('今日 1'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('場面のチップで引くネタの場面が変わる', (tester) async {
    final controller = GachaController();
    await tester.pumpWidget(
      MaterialApp(home: GachaScreen(controller: controller)),
    );
    await tester.runAsync(controller.load);
    await tester.pumpAndSettle();

    await tester.tap(find.text('無言になった'));
    await tester.pumpAndSettle();
    expect(controller.situationId, 'silence');
    await tester.runAsync(controller.draw);
    expect(controller.currentSituationId, 'silence');
    await tester.pump(GachaStage.duration);
    await finish(tester);
  });

  testWidgets('配信モードは緑の地。回すと札が出る', (tester) async {
    tester.view.physicalSize = const Size(2532, 1170);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final controller = GachaController();
    await tester.runAsync(controller.load);
    await tester.pumpWidget(
      MaterialApp(home: LiveModeScreen(controller: controller)),
    );
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, liveGreen);
    await tester.tap(find.text('回す'));
    await tester.pumpAndSettle();
    expect(find.text(controller.currentPrompt!.text), findsOneWidget);

    await tester.tap(find.text('話した'));
    await tester.pumpAndSettle();
    expect(find.byType(TalkedStamp), findsOneWidget);
    await finish(tester);
  });

  testWidgets('広告を消す買い切りを売っていない間は、設定に購入・復元が出ない', (tester) async {
    // 定数を true にしても、売っていないときの動きを確かめられるようにする
    debugPurchasesEnabled = false;
    addTearDown(() => debugPurchasesEnabled = null);
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('広告なし'), findsNothing);
    expect(find.text('広告を消す'), findsNothing);
    expect(find.text('購入を復元'), findsNothing);
    expect(PurchaseRepository.instance.adsRemoved, isFalse);
  });

  group('広告を消す買い切りを売るとき（kPurchasesEnabled = true）', () {
    setUp(() => debugPurchasesEnabled = true);
    tearDown(() => debugPurchasesEnabled = null);

    testWidgets('設定に広告を消す買い切りと復元がある（商品が無くても落ちない）', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('広告を消す'), findsOneWidget);
      expect(find.text('購入を復元'), findsOneWidget);

      await tester.tap(find.text('広告を消す'));
      await tester.pumpAndSettle();
      expect(find.text('この端末では購入できません'), findsOneWidget);
    });
  });

  testWidgets('動きを減らす設定では演出を飛ばしてすぐ札を出す', (tester) async {
    final controller = GachaController();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: GachaScreen(controller: controller),
      ),
    );
    await tester.runAsync(controller.load);
    await tester.pump();
    await tester.tap(find.byType(GachaStage));
    await tester.pump();
    await tester.pump();
    expect(find.byType(NetaCard), findsOneWidget);
    await finish(tester);
  });
}
