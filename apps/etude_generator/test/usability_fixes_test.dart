// 操作性の確かめ（2026-12-07）で見つけた不具合の再発を防ぐ。
import 'package:app_polish/app_polish.dart';
import 'package:etude_generator/data/purchase_repository.dart';
import 'package:etude_generator/data/session_plan.dart';
import 'package:etude_generator/main.dart';
import 'package:etude_generator/models/etude_prompt.dart';
import 'package:etude_generator/theme/app_colors.dart';
import 'package:etude_generator/ui/show_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prompt = EtudePrompt(
  id: 'p',
  players: 2,
  genre: '日常',
  durationMinutes: 3,
  characters: ['A\n目的：a', 'B\n目的：b'],
  relationship: '関係の説明',
  place: '駅前の交番',
  situation: '状況の説明',
  secret: '本当のこと',
  constraint: '基本の制約',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const EtudeApp());
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(20, 80));
    await tester.pumpAndSettle();
  }

  testWidgets('組に手を入れた後に長さを変えると、組み直す前に確かめる', (tester) async {
    await phone(tester);
    await tapText(tester, 'エチュード A組');
    await tapText(tester, '4人');
    await closeSheet(tester);
    expect(find.textContaining('4人・日常'), findsOneWidget);

    await tapText(tester, '45分');
    expect(find.text('進行表を組み直しますか？'), findsOneWidget);
    await tapText(tester, 'やめる');
    expect(find.textContaining('4人・日常'), findsOneWidget);
    expect(find.text('エチュード C組'), findsNothing);

    await tapText(tester, '45分');
    await tapText(tester, '組み直す');
    expect(find.text('エチュード C組'), findsOneWidget);
    expect(find.textContaining('4人・日常'), findsNothing);
  });

  testWidgets('手を入れていなければ、長さはすぐ変わる', (tester) async {
    await phone(tester);
    await tapText(tester, '45分');
    expect(find.text('進行表を組み直しますか？'), findsNothing);
    expect(find.text('エチュード C組'), findsOneWidget);
  });

  testWidgets('行を外しても「元に戻す」で同じ場所に戻る', (tester) async {
    await phone(tester);
    await tapText(tester, 'エチュード A組');
    await tapText(tester, 'この行を外す');
    expect(find.text('エチュード A組'), findsNothing);
    expect(find.text('元に戻す'), findsOneWidget);

    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(find.text('エチュード A組'), findsOneWidget);
    final a = tester.getTopLeft(find.text('エチュード A組')).dy;
    final b = tester.getTopLeft(find.text('エチュード B組')).dy;
    expect(a, lessThan(b));

    // お知らせは下の「始める」を隠したまま残らない。
    await tapText(tester, 'エチュード B組');
    await tapText(tester, 'この行を外す');
    expect(find.text('元に戻す'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('元に戻す'), findsNothing);
  });

  testWidgets('行を全部外したら、組み直す道が出る', (tester) async {
    await phone(tester);
    for (final title in [
      '名前回し',
      'ワンワード・ストーリー',
      'エチュード A組',
      'エチュード B組',
      '振り返り',
    ]) {
      await tapText(tester, title);
      await tapText(tester, 'この行を外す');
    }
    expect(find.text('おつかれさまでした：もう一度'), findsNothing);
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tapText(tester, '進行表を組み直す');
    expect(find.text('エチュード A組'), findsOneWidget);
    expect(find.text('始める：名前回し'), findsOneWidget);
  });

  testWidgets('貼った縛りは、進行表に戻ってから開き直しても残る', (tester) async {
    await phone(tester);
    await tapText(tester, '15分');
    await tapText(tester, '始める：名前回し');
    await tapText(tester, '済んだ：次へ');
    await tapText(tester, '次へ：A組のお題を引く');
    await tapText(tester, '＋ 縛りをもう 1 枚');
    expect(find.bySemanticsLabel(RegExp('タップで外す')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapText(tester, '次へ：A組のお題を引く');
    expect(find.bySemanticsLabel(RegExp('タップで外す')), findsOneWidget);

    // はがした分も覚える。
    await tester.tap(find.bySemanticsLabel(RegExp('タップで外す')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapText(tester, '次へ：A組のお題を引く');
    expect(find.bySemanticsLabel(RegExp('タップで外す')), findsNothing);
  });

  group('公演モード', () {
    Widget host({VoidCallback? onFinished}) => MaterialApp(
      theme: ThemeData(extensions: const [AppColors.light]),
      builder: (context, child) =>
          PurchaseScope(repository: PurchaseRepository(), child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ShowScreen(prompt: _prompt, onFinished: onFinished),
                ),
              ),
              child: const Text('開く'),
            ),
          ),
        ),
      ),
    );

    testWidgets('幕が開いている間に × を押すと、確かめてから閉じる', (tester) async {
      await tester.pumpWidget(host());
      await tester.tap(find.text('開く'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('幕を開けてスタート'));
      await tester.pump(const Duration(seconds: 2));

      await tester.tap(find.byTooltip('閉じる'));
      await tester.pumpAndSettle();
      expect(find.text('公演をやめますか？'), findsOneWidget);
      await tester.tap(find.text('続ける'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('一時停止'), findsOneWidget);

      await tester.tap(find.byTooltip('閉じる'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('やめる'));
      await tester.pumpAndSettle();
      expect(find.text('開く'), findsOneWidget);
    });

    testWidgets('幕を開ける前の × はすぐ閉じる', (tester) async {
      await tester.pumpWidget(host());
      await tester.tap(find.text('開く'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('閉じる'));
      await tester.pumpAndSettle();
      expect(find.text('公演をやめますか？'), findsNothing);
      expect(find.text('開く'), findsOneWidget);
    });

    testWidgets('演じ終える前に「次の組」を押すと、済にする前に確かめる', (tester) async {
      var finished = 0;
      await tester.pumpWidget(host(onFinished: () => finished++));
      await tester.tap(find.text('開く'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('次の組'));
      await tester.pumpAndSettle();
      expect(find.text('この組を済にして次へ進みますか？'), findsOneWidget);
      await tester.tap(find.text('続ける'));
      await tester.pumpAndSettle();
      expect(finished, 0);
      expect(find.text('幕を開けてスタート'), findsOneWidget);

      await tester.tap(find.text('次の組'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('済にする'));
      await tester.pumpAndSettle();
      expect(finished, 1);
      expect(find.text('開く'), findsOneWidget);
    });

    testWidgets('時間が来た後の「次の組」は確かめずに進む', (tester) async {
      var finished = 0;
      await tester.pumpWidget(host(onFinished: () => finished++));
      await tester.tap(find.text('開く'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('幕を開けてスタート'));
      await tester.pump(const Duration(seconds: 181));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('種明かし'), findsOneWidget);
      await tester.tap(find.text('次の組'));
      await tester.pumpAndSettle();
      expect(finished, 1);
    });
  });

  test('決まった流れのままかどうかを見分けられる', () {
    final plan = SessionPlan.template(30, day: 'd');
    expect(plan.isTemplate, isTrue);
    plan.items[2].players = 4;
    expect(plan.isTemplate, isFalse);
    final added = SessionPlan.template(30, day: 'd');
    added.addEtude(added.newEtude());
    expect(added.isTemplate, isFalse);
  });

  testWidgets('お気に入りを消しても「元に戻す」で戻る', (tester) async {
    await phone(tester);
    await tester.tap(find.byTooltip('お題を引く'));
    await tester.pumpAndSettle();
    await tapText(tester, 'お題をつくる');
    await tester.ensureVisible(find.byTooltip('お気に入りに追加'));
    await tester.tap(find.byTooltip('お気に入りに追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('お気に入り'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('削除'), findsOneWidget);

    await tester.tap(find.byTooltip('削除'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('削除'), findsNothing);
    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('削除'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip('お気に入りから削除'), findsOneWidget);
  });

  testWidgets('長い進行表を下へ送っても、行が遅れて出てこない（出す動きは開いた直後だけ）', (tester) async {
    await phone(tester);
    for (var i = 0; i < 17; i++) {
      await tester.ensureVisible(find.text('エチュードを足す'));
      await tester.tap(find.text('エチュードを足す'));
      await tester.pump(const Duration(milliseconds: 80));
    }
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
    await tester.pump();
    final row = find.text('振り返り');
    expect(row, findsOneWidget);
    expect(
      find.ancestor(of: row, matching: find.byType(FadeSlideIn)),
      findsNothing,
    );
  });
}
