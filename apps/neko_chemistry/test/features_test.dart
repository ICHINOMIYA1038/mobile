import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:neko_chemistry/data/calc_problems.dart';
import 'package:neko_chemistry/data/purchase_repository.dart';
import 'package:neko_chemistry/data/study_store.dart';
import 'package:neko_chemistry/logic/quiz_controller.dart';
import 'package:neko_chemistry/logic/today_service.dart';
import 'package:neko_chemistry/main.dart';
import 'package:neko_chemistry/ui/pro.dart';
import 'package:neko_chemistry/ui/screens/calc_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show NoStoreIap;

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// アセットの読み込みは実時間とフレームの両方が要るので、交互に進めて待つ。
Future<T> _settle<T>(WidgetTester tester, Future<T> future) async {
  T? value;
  var done = false;
  future.then((v) {
    value = v;
    done = true;
  });
  for (var i = 0; i < 200 && !done; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(done, isTrue, reason: '時間内に終わらなかった');
  return value as T;
}

Widget _trainer(CalcCategory c, PurchaseRepository repo) => ProScope(
  purchases: repo,
  child: MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                settings: const RouteSettings(name: 'calc_trainer'),
                builder: (_) => CalcTrainerScreen(category: c),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ),
);

Future<void> _tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => rootBundle.clear());

  testWidgets('計算トレーナー：間違えた段で猫が指し、4 段そろうと解けた記録が残る', (tester) async {
    final repo = PurchaseRepository(iap: NoStoreIap());
    await tester.pumpWidget(_trainer(kCalcCategories[2], repo)); // 気体の体積
    await tester.tap(find.text('open'));
    await tester.pump();
    await _pumpUntil(tester, find.byKey(const ValueKey('calc_q_g1')));

    // 段 1：まちがい → 猫のヒント
    await _tapKey(tester, 'rel_0');
    expect(find.text('L から mol は 22.4 で割る'), findsOneWidget);
    await _tapKey(tester, 'rel_1');
    expect(find.text('数を入れよう'), findsOneWidget);

    // 段 2
    await _tapKey(tester, 'sub_0');

    // 段 3：2.0 と入れて決定
    await _tapKey(tester, 'key_3');
    await _tapKey(tester, 'key_ok');
    expect(find.text('式をもう一度計算してみて'), findsOneWidget);
    await _tapKey(tester, 'key_⌫');
    await _tapKey(tester, 'key_2');
    await _tapKey(tester, 'key_.');
    await _tapKey(tester, 'key_0');
    await _tapKey(tester, 'key_ok');

    // 段 4：単位
    await _tapKey(tester, 'unit_${kCalcUnits.indexOf('L')}');
    expect(find.text('物質量の単位は mol'), findsOneWidget);
    await _tapKey(tester, 'unit_${kCalcUnits.indexOf('mol')}');

    expect(find.byKey(const ValueKey('calc_next')), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(await StudyStore().loadCalcSolved(), contains('g1'));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Pro を売っていない間は、案内も「3 問無料」も出ず 4 問目もそのまま解ける', (tester) async {
    // 定数を true にしても、売っていないときの動きを確かめられるようにする
    debugPurchasesEnabled = false;
    addTearDown(() => debugPurchasesEnabled = null);
    SharedPreferences.setMockInitialValues({
      'calc_solved_v1': '{"ids":["g1","g2","g3"]}',
    });
    final repo = PurchaseRepository(iap: NoStoreIap());
    await repo.init();
    expect(repo.isPro, isTrue);
    await tester.pumpWidget(_trainer(kCalcCategories[2], repo));
    await tester.tap(find.text('open'));
    await tester.pump();
    await _pumpUntil(tester, find.byKey(const ValueKey('calc_q_g4')));
    expect(find.text('Pro'), findsNothing);
    expect(find.textContaining('購入'), findsNothing);
  });

  group('Pro を売るとき（kPurchasesEnabled = true）', () {
    setUp(() => debugPurchasesEnabled = true);
    tearDown(() => debugPurchasesEnabled = null);

    testWidgets('無料のまま 4 問目に来ると Pro の案内。ストアが無くても壊れず一覧へ戻る', (tester) async {
      SharedPreferences.setMockInitialValues({
        'calc_solved_v1': '{"ids":["g1","g2","g3"]}',
      });
      final repo = PurchaseRepository(iap: NoStoreIap());
      await repo.init();
      await tester.pumpWidget(_trainer(kCalcCategories[2], repo));
      await tester.tap(find.text('open'));
      await tester.pump();
      await _pumpUntil(tester, find.text('Pro'));

      expect(find.text('Pro'), findsOneWidget);
      expect(find.text('¥480・買い切り'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600)); // 案内が上がりきるまで

      await tester.tap(find.byKey(const ValueKey('buy_pro')));
      await tester.pump();
      await _pumpUntil(tester, find.textContaining('いまは購入できません'));
      expect(find.textContaining('いまは購入できません'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('購入を復元'));
      await tester.pump();
      await _pumpUntil(tester, find.textContaining('いまは購入できません'));

      // 閉じると一覧（ここでは元の画面）へ戻る。
      Navigator.of(tester.element(find.text('Pro'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('Pro なら 4 問目もそのまま解ける', (tester) async {
      SharedPreferences.setMockInitialValues({
        'calc_solved_v1': '{"ids":["g1","g2","g3"]}',
      });
      final repo = PurchaseRepository(iap: NoStoreIap());
      await repo.debugSetPro(true);
      await tester.pumpWidget(_trainer(kCalcCategories[2], repo));
      await tester.tap(find.text('open'));
      await tester.pump();
      await _pumpUntil(tester, find.byKey(const ValueKey('calc_q_g4')));
      expect(find.byKey(const ValueKey('calc_q_g4')), findsOneWidget);
      expect(find.text('Pro'), findsNothing);
    });
  });

  testWidgets('今日の 12 問：作られ、解くと残りが減り、終えると「できた」になる', (tester) async {
    final service = TodayService();
    final snap = await _settle(tester, service.load(pro: false));
    expect(snap.daily.ids.length, 12);

    final controller = QuizController(
      dailyIds: snap.daily.remaining,
      dailyTotal: snap.daily.ids.length,
    );
    await _settle(tester, controller.init());
    expect(controller.totalCount, 12);

    for (var i = 0; i < 12; i++) {
      // 半分はわざと間違える。
      final q = controller.currentQuestion;
      controller.selectAnswer(
        i.isEven ? q.answerIndex : (q.answerIndex + 1) % 4,
      );
      controller.nextQuestion();
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );

    final daily = (await _settle(tester, StudyStore().loadDaily()))!;
    expect(daily.isDone, isTrue);
    expect(daily.correct, 6);

    // 間違えた 6 問は明日の出し直しに入る。
    final reviews = await _settle(tester, StudyStore().loadReviews());
    expect(reviews.length, 6);

    // もう 12 問：今日の分と重ならない。
    await _settle(tester, service.addRound(pro: false));
    final next = (await _settle(tester, StudyStore().loadDaily()))!;
    expect(next.ids.length, 12);
    expect(next.ids.toSet().intersection(daily.ids.toSet()), isEmpty);
    expect(next.extraRounds, 1);
  });

  for (final size in const [Size(390, 844), Size(320, 568)]) {
    testWidgets(
      '${size.width.toInt()}×${size.height.toInt()} で各タブと計算画面がはみ出さない',
      (tester) async {
        SharedPreferences.setMockInitialValues({'onboarding_seen_v1': true});
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          NekoChemistryApp(purchases: PurchaseRepository(iap: NoStoreIap())),
        );
        await _pumpUntil(tester, find.text('今日の 12 問'));
        expect(find.text('12 問をはじめる'), findsOneWidget);

        for (final tab in ['範囲', '計算', '猫']) {
          await tester.tap(find.widgetWithText(NavigationDestination, tab));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          await _pumpUntil(tester, find.byType(ListView));
          expect(tester.takeException(), isNull, reason: tab);
        }

        await tester.tap(find.widgetWithText(NavigationDestination, '計算'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.text('気体の体積'));
        await tester.pump();
        await _pumpUntil(tester, find.byKey(const ValueKey('calc_q_g1')));
        await _tapKey(tester, 'rel_1');
        await _tapKey(tester, 'sub_0');
        expect(find.byKey(const ValueKey('key_ok')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 1));
      },
    );
  }
}
