import 'dart:convert';

import 'package:etude_generator/data/purchase_repository.dart';
import 'package:etude_generator/data/session_plan.dart';
import 'package:etude_generator/data/ties.dart';
import 'package:etude_generator/main.dart';
import 'package:etude_generator/models/etude_prompt.dart';
import 'package:etude_generator/theme/app_colors.dart';
import 'package:etude_generator/ui/show_screen.dart';
import 'package:etude_generator/ui/tie_screen.dart';
import 'package:etude_generator/ui/widgets/ad_banner_slot.dart';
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

Widget _host(Widget home, {PurchaseRepository? purchases}) => MaterialApp(
  theme: ThemeData(extensions: const [AppColors.light]),
  builder: (context, child) => PurchaseScope(
    repository: purchases ?? PurchaseRepository(),
    child: child!,
  ),
  home: home,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('15分の進行表を最後まで回すと、済の印と今月の回数がつく', (tester) async {
    // スマホの画面で回す（iPad 幅では中身が 640 に収まり、縦に長くなる）。
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const EtudeApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('15分'));
    await tester.pumpAndSettle();
    expect(find.text('エチュード A組'), findsOneWidget);
    expect(find.text('エチュード B組'), findsNothing);

    // 名前回し：始めると残り時間が出て、済ませると印がつく。
    await tapText(tester, '始める：名前回し');
    expect(find.text('3:00'), findsOneWidget);
    await tapText(tester, '済んだ：次へ');
    expect(find.text('済'), findsOneWidget);

    // A組：お題と縛り → 役 → 実演 → 振り返り → 進行表に戻る。
    await tapText(tester, '次へ：A組のお題を引く');
    expect(find.text('お題と縛り'), findsOneWidget);
    await tapText(tester, '＋ 縛りをもう 1 枚');
    await tapText(tester, '役を配る');
    if (find.text('わかりました').evaluate().isNotEmpty) {
      await tapText(tester, 'わかりました');
    }
    for (var i = 0; i < 3; i++) {
      final finder = find.textContaining('の役を引く');
      if (finder.evaluate().isEmpty) break;
      await tester.tap(finder);
      await tester.pumpAndSettle();
      final next = find.text('次の人へ').evaluate().isNotEmpty ? '次の人へ' : '配役完了';
      await tapText(tester, next);
    }
    expect(find.text('配役が決まりました。'), findsOneWidget);
    await tester.ensureVisible(find.text('エチュードを始める'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('エチュードを始める'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('終了する'));
    await tester.pumpAndSettle();
    await tapText(tester, '進行表に戻る');

    expect(find.text('今日の稽古'), findsOneWidget);
    expect(find.text('済'), findsNWidgets(2));
    expect(find.text('0 回'), findsOneWidget);

    // 振り返りを済ませると、進行表は終わり。
    await tapText(tester, '始める：振り返り');
    await tapText(tester, '済んだ：次へ');
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('済'), findsNWidgets(3));
    expect(find.text('おつかれさまでした：もう一度'), findsOneWidget);
    expect(find.text('1 回'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('practice_days_v1'), hasLength(1));
  });

  testWidgets('縛りは 3 枚まで重ねられ、タップで外せる', (tester) async {
    await tester.pumpWidget(_host(const TieScreen(prompt: _prompt)));
    await tester.pumpAndSettle();

    expect(find.text('基本の制約'), findsOneWidget);
    for (var i = 0; i < maxTies; i++) {
      await tester.tap(find.text('＋ 縛りをもう 1 枚'));
      await tester.pumpAndSettle();
    }
    expect(find.text('＋ 縛りをもう 1 枚'), findsNothing);

    final added = find.textContaining('（タップで外す）');
    expect(find.bySemanticsLabel(RegExp('タップで外す')), findsNWidgets(maxTies));
    expect(added, findsNothing); // 文字としては出さない
    await tester.tap(find.bySemanticsLabel(RegExp('タップで外す')).first);
    await tester.pumpAndSettle();
    expect(find.text('＋ 縛りをもう 1 枚'), findsOneWidget);
  });

  testWidgets('公演モードは幕を開けると時間が動き、時間で幕が閉じる', (tester) async {
    await tester.pumpWidget(
      _host(ShowScreen(prompt: _prompt.withTies(const ['台詞は 1 回 3 語まで']))),
    );
    await tester.pump();

    expect(find.text('駅前の交番'), findsOneWidget);
    expect(find.text('台詞は 1 回 3 語まで'), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);
    await tester.tap(find.text('幕を開けてスタート'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('一時停止'), findsOneWidget);

    await tester.pump(const Duration(seconds: 181));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('種明かし'), findsOneWidget);
  });

  testWidgets('買い切りを売っていない間は、上級の縛りの鍵・広告を消す入口を出さず、広告は出す', (tester) async {
    // 定数を true にしても、売っていないときの動きを確かめられるようにする
    debugPurchasesEnabled = false;
    addTearDown(() => debugPurchasesEnabled = null);
    final purchases = PurchaseRepository();
    await purchases.init();
    expect(purchases.advancedUnlocked, isTrue);
    expect(purchases.adsRemoved, isFalse);

    await tester.pumpWidget(
      _host(const TieScreen(prompt: _prompt), purchases: purchases),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('上級の縛り'), findsNothing);
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);

    AdBannerSlot.debugLoadRequests = 0;
    await tester.pumpWidget(_host(const AdBannerSlot(), purchases: purchases));
    await tester.pump();
    expect(AdBannerSlot.debugLoadRequests, 1);

    await tester.pumpWidget(EtudeApp(purchases: purchases));
    await tester.pumpAndSettle();
    expect(find.byTooltip('広告を消す'), findsNothing);
    expect(find.text('広告を消す'), findsNothing);
  });

  group('買い切りを売るとき（kPurchasesEnabled = true）', () {
    setUp(() => debugPurchasesEnabled = true);
    tearDown(() => debugPurchasesEnabled = null);

    testWidgets('未購入なら上級の縛りは引かれず、入口が出る', (tester) async {
      await tester.pumpWidget(_host(const TieScreen(prompt: _prompt)));
      await tester.pumpAndSettle();
      expect(find.text('上級の縛り ${advancedTies.length} 枚'), findsOneWidget);
      for (var i = 0; i < maxTies; i++) {
        await tester.tap(find.text('＋ 縛りをもう 1 枚'));
        await tester.pumpAndSettle();
      }
      for (final tie in advancedTies) {
        expect(find.text(tie), findsNothing);
      }
    });

    testWidgets('広告を消すシート：ストアにつながらなくても壊れない', (tester) async {
      await tester.pumpWidget(const EtudeApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('広告を消す'));
      await tester.pumpAndSettle();
      expect(find.text('広告なし＋上級の縛り'), findsOneWidget);
      expect(find.text('購入する'), findsOneWidget);

      await tester.tap(find.text('購入する'));
      await tester.pumpAndSettle();
      expect(find.text('いまはストアに接続できません'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('購入を復元'));
      await tester.pumpAndSettle();
      expect(find.text('いまはストアに接続できません'), findsOneWidget);
    });

    testWidgets('広告を消す買い切りを持っていれば、広告を読み込まない', (tester) async {
      final purchases = PurchaseRepository();
      await purchases.debugSetAdsRemoved(true);
      AdBannerSlot.debugLoadRequests = 0;
      await tester.pumpWidget(
        _host(const AdBannerSlot(), purchases: purchases),
      );
      await tester.pump();
      expect(AdBannerSlot.debugLoadRequests, 0);
      expect(find.text('広告'), findsNothing);

      await purchases.debugSetAdsRemoved(false);
      await tester.pumpWidget(
        _host(const AdBannerSlot(), purchases: purchases),
      );
      await tester.pump();
      expect(AdBannerSlot.debugLoadRequests, 1);
    });

    testWidgets('購入済みなら広告を消す入口が出ない', (tester) async {
      final purchases = PurchaseRepository();
      await purchases.debugSetAdsRemoved(true);
      await tester.pumpWidget(EtudeApp(purchases: purchases));
      await tester.pumpAndSettle();
      expect(find.byTooltip('広告を消す'), findsNothing);
      expect(find.text('広告を消す'), findsNothing);
    });
  });

  testWidgets('お題を引く画面から進行表に入れられる', (tester) async {
    await tester.pumpWidget(const EtudeApp());
    await tester.pumpAndSettle();
    expect(find.text('エチュード C組'), findsNothing);

    await tester.tap(find.byTooltip('お題を引く'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('お題をつくる'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('進行表に入れる'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('進行表に入れる'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('進行表に入れました'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('エチュード C組'), findsOneWidget);
  });

  test('進行表は保存でき、日が変わると済の印が消える', () {
    final plan = SessionPlan.template(30, day: '2026-12-06');
    plan.items.first.done = true;
    final restored = SessionPlan.fromJson(
      jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>,
    );
    expect(restored.items.length, plan.items.length);
    expect(restored.items.first.done, isTrue);
    expect(restored.totalMinutes, 30);
    expect(SessionPlan.template(15, day: 'd').totalMinutes, 15);
    expect(SessionPlan.template(45, day: 'd').totalMinutes, 45);
    restored.resetProgress();
    expect(restored.started, isFalse);
  });

  test('縛りはお題といっしょに保存される', () {
    final withTies = _prompt.withTies(const ['全員、座ったまま']);
    final restored = EtudePrompt.decode(withTies.encode());
    expect(restored.ties, ['全員、座ったまま']);
    expect(EtudePrompt.decode(_prompt.encode()).ties, isEmpty);
  });
}
