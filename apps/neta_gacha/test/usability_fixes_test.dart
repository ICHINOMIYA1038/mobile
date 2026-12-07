// 操作性の確かめ（2026-12-07）で直した所。
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_gacha/data/custom_prompt_repository.dart';
import 'package:neta_gacha/data/favorites_repository.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:neta_gacha/ui/gacha/gacha_stage.dart';
import 'package:neta_gacha/ui/gacha/neta_card.dart';
import 'package:neta_gacha/ui/screens/gacha_screen.dart';
import 'package:neta_gacha/models/prompt.dart';
import 'package:neta_gacha/ui/screens/custom_prompt_screen.dart';
import 'package:neta_gacha/ui/screens/favorites_screen.dart';
import 'package:neta_gacha/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: buildTheme(Brightness.light), home: home);

const _a = Prompt(id: 'a', situationId: 'opening', text: 'ネタA');
const _b = Prompt(id: 'b', situationId: 'opening', text: 'ネタB');

void main() {
  setUp(() {
    rootBundle.clear();
    SharedPreferences.setMockInitialValues({});
    PurchaseRepository.instance = PurchaseRepository();
    ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
  });

  testWidgets('自分のネタを払って消しても「元に戻す」で元の場所に戻る', (tester) async {
    await tester.runAsync(() => CustomPromptRepository().save([_a, _b]));
    await tester.pumpWidget(_app(const CustomPromptScreen()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('自分のネタ'), findsOneWidget);

    await tester.drag(find.text('ネタA'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('ネタA'), findsNothing);
    expect(find.text('元に戻す'), findsOneWidget);

    await tester.tap(find.text('元に戻す'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('ネタA'), findsOneWidget);
    final saved = await tester.runAsync(CustomPromptRepository().load);
    expect(saved!.map((p) => p.id), ['a', 'b']);
  });

  testWidgets('自分のネタを書きかけで外を押しても、入力が消えない', (tester) async {
    await tester.pumpWidget(_app(const CustomPromptScreen()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.textContaining('右下の＋で足せます'), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '書きかけ');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('自分のネタを足す'), findsOneWidget);
    expect(find.text('書きかけ'), findsOneWidget);
  });

  testWidgets('とっておいたネタを外しても「元に戻す」で戻り、空のときは入れ方が出る', (tester) async {
    await tester.runAsync(() => FavoritesRepository().save([_a]));
    await tester.pumpWidget(_app(const FavoritesScreen()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('とっておいたネタ'), findsOneWidget);

    await tester.tap(find.byTooltip('とっておくのをやめる'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('ネタA'), findsNothing);
    expect(find.textContaining('「とっておく」でここに入ります'), findsOneWidget);

    await tester.tap(find.text('元に戻す'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('ネタA'), findsOneWidget);
    final saved = await tester.runAsync(FavoritesRepository().load);
    expect(saved!.map((p) => p.id), ['a']);
  });
  testWidgets('「今日 N」の札は見た目より広く押せて、押すと今日話したネタが出る', (tester) async {
    final controller = GachaController();
    await tester.pumpWidget(_app(GachaScreen(controller: controller)));
    await tester.runAsync(controller.load);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GachaStage));
    await tester.pump();
    await tester.pump(GachaStage.duration);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('話した'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(seconds: 2));

    final pressable = find.ancestor(
      of: find.text('今日 1'),
      matching: find.byType(Pressable),
    );
    final size = tester.getSize(pressable.first);
    expect(size.height, greaterThanOrEqualTo(40));
    // 札の外側（上の余白）を押しても開く。
    final rect = tester.getRect(pressable.first);
    await tester.tapAt(Offset(rect.center.dx, rect.top + 3));
    await tester.pumpAndSettle();
    expect(find.text('今日話したネタ'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('文字を 1.35 倍にしても「話した」の印は 1 行、アプリ名は切れない', (tester) async {
    tester.view.physicalSize = const Size(750, 1334); // iPhone SE
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      _app(
        Scaffold(
          appBar: AppBar(title: const Text('x')),
          body: const Center(child: TalkedStamp(size: 70)),
        ),
      ),
    );
    final label = tester.getSize(find.text('話した'));
    expect(label.height, lessThan(70 * 0.23 * 1.6));

    final controller = GachaController();
    await tester.pumpWidget(_app(GachaScreen(controller: controller)));
    await tester.runAsync(controller.load);
    await tester.pumpAndSettle();
    final title = find.text('ネタガチャ');
    final p = tester.renderObject<RenderParagraph>(title);
    expect(p.didExceedMaxLines, isFalse);
    expect(
      find.ancestor(of: title, matching: find.byType(FittedBox)),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('小さい画面・文字 1.35 倍・キーボードありでも、自分のネタの入力欄がはみ出さない', (tester) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 2);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app(const CustomPromptScreen()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('追加'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
