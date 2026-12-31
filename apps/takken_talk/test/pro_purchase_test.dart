import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/config.dart';
import 'package:takken_talk/funnel.dart';
import 'package:takken_talk/purchase_service.dart';
import 'package:takken_talk/screens/pro_screen.dart';
import 'package:takken_talk/state/app_state.dart';

const _price = '¥3,000';

Package _package({double price = 3000, String label = _price, IntroductoryPrice? intro}) =>
    Package(r'$rc_monthly', PackageType.monthly, StoreProduct(AppConfig.proProductId, '', 'Pro', price, label, 'JPY', introductoryPrice: intro), const PresentedOfferingContext('default', null, null));

void main() {
  late bool serverPro;

  setUp(() {
    serverPro = false;
    SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'});
    PurchaseService.storeWait = const Duration(seconds: 60);
    PurchaseService.offeringsForTest = () async => Offerings({
      'default': Offering('default', '', const {}, [_package()]),
    });
  });
  tearDown(() {
    PurchaseService.offeringsForTest = null;
    PurchaseService.purchaseForTest = null;
    PurchaseService.introEligibleForTest = null;
  });

  Future<void> open(WidgetTester tester, {String priceLabel = _price, Map<String, dynamic>? homeData}) async {
    final state = AppState(
      ApiClient(
        baseUrl: 'http://test',
        client: MockClient((req) async {
          final body = req.url.path.endsWith('/me') ? {'pro': serverPro} : <String, Object>{'bookmarked': <Object>[], 'favorites': <Object>[]};
          return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});
        }),
      ),
    );
    state.home = homeData;
    await tester.runAsync(state.api.ensureUser);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: ProScreen(reason: 'settings')),
      ),
    );
    await tester.pump();
    await tester.pump();
    if (priceLabel.isNotEmpty) expect(find.text(priceLabel), findsOneWidget);
  }

  bool canClose(WidgetTester tester) => tester.widget<PopScope>(find.descendant(of: find.byType(ProScreen), matching: find.byWidgetPredicate((w) => w is PopScope))).canPop;

  testWidgets('古いサーバーでは解答数が多くても新しい体験への入口を表示しない', (tester) async {
    await open(
      tester,
      homeData: {
        'progress': {'seen': 10},
      },
    );
    expect(find.text('自分の学習プランを1回体験する'), findsNothing);
  });

  testWidgets('価格と購入開始の計測はストアの金額を使い、キャンセルを区別する', (tester) async {
    final previous = Funnel.log;
    final events = <(String, Map<String, Object>?)>[];
    Funnel.log = (name, {parameters}) async {
      events.add((name, parameters));
    };
    addTearDown(() => Funnel.log = previous);
    PurchaseService.offeringsForTest = () async => Offerings({
      'default': Offering('default', '', const {}, [_package(price: 2000, label: '¥2,000')]),
    });
    PurchaseService.purchaseForTest = (_) async => throw PurchaseCancelledException();
    await open(tester, priceLabel: '¥2,000');
    expect(find.text(_price), findsNothing);
    await tester.tap(find.text('¥2,000'));
    await tester.pumpAndSettle();
    expect(events.where((e) => e.$1 == 'purchase_price_loaded'), hasLength(1));
    expect(events.firstWhere((e) => e.$1 == 'begin_checkout').$2, containsPair('value', 2000.0));
    expect(events.where((e) => e.$1 == 'purchase_cancelled'), hasLength(1));
    expect(events.where((e) => e.$1 == 'purchase_failed'), isEmpty);
  });

  testWidgets('App Store が応答しなくても、閉じられて、時間が来ればボタンが戻る', (tester) async {
    final never = Completer<void>();
    PurchaseService.purchaseForTest = (_) => never.future;
    await open(tester);
    await tester.tap(find.text(_price));
    await tester.pump();
    expect(find.text(_price), findsNothing, reason: '押したあとは回っている');
    expect(canClose(tester), isTrue, reason: '応答待ちで閉じ込めない');

    await tester.pump(const Duration(seconds: 61));
    expect(find.text('App Store から応答がありません'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text(_price), findsOneWidget);
  });

  testWidgets('待つのをやめたあとで支払いが終わっても、Pro に切り替わる', (tester) async {
    final late = Completer<void>();
    PurchaseService.purchaseForTest = (_) => late.future;
    await open(tester);
    await tester.tap(find.text(_price));
    await tester.pump();
    await tester.pump(const Duration(seconds: 61));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    serverPro = true;
    late.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Pro になりました'), findsOneWidget);
  });

  testWidgets('支払いのあとの確認中だけは閉じられず、確認は時間内に終わる', (tester) async {
    PurchaseService.purchaseForTest = (_) async {};
    await open(tester);
    await tester.tap(find.text(_price));
    await tester.pump();
    await tester.pump();
    expect(canClose(tester), isFalse);

    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(find.text('購入を受け付けました'), findsOneWidget);
    expect(canClose(tester), isTrue);
  });

  group('無料体験', () {
    const week = IntroductoryPrice(0, '¥0', 'P1W', 1, PeriodUnit.week, 1);
    setUp(() {
      PurchaseService.offeringsForTest = () async => Offerings({
        'default': Offering('default', '', const {}, [_package(intro: week)]),
      });
    });

    testWidgets('無料の導入オファーがあり使えるなら「7日間 無料で試す」と、その後の価格・自動更新を出す', (tester) async {
      PurchaseService.introEligibleForTest = (_) async => true;
      Package? bought;
      PurchaseService.purchaseForTest = (p) async {
        bought = p;
        throw PurchaseCancelledException();
      };
      await open(tester, priceLabel: '');
      expect(find.text('7日間 無料で試す'), findsOneWidget);
      expect(find.text('その後 月額 $_price（自動更新）'), findsOneWidget);
      expect(find.textContaining('月額 $_price で自動更新されます'), findsOneWidget);
      await tester.tap(find.text('7日間 無料で試す'));
      await tester.pumpAndSettle();
      expect(bought?.storeProduct.identifier, AppConfig.proProductId);
    });

    testWidgets('使えない人（または分からないとき）は今までの表示', (tester) async {
      PurchaseService.introEligibleForTest = (_) async => false;
      await open(tester);
      expect(find.textContaining('無料で試す'), findsNothing);
    });
  });

  test('無料体験の長さの表示', () {
    expect(freeTrialLength(const IntroductoryPrice(0, '¥0', 'P1W', 1, PeriodUnit.week, 1)), '7日間');
    expect(freeTrialLength(const IntroductoryPrice(0, '¥0', 'P3D', 1, PeriodUnit.day, 3)), '3日間');
    expect(freeTrialLength(const IntroductoryPrice(100, '¥100', 'P1M', 1, PeriodUnit.month, 1)), isNull, reason: '有料の導入価格は無料と言わない');
    expect(freeTrialLength(null), isNull);
  });
}
