import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/config.dart';
import 'package:fp1_talk/purchase_service.dart';
import 'package:fp1_talk/screens/pro_screen.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _price = '¥3,000';
const _week = IntroductoryPrice(0, '¥0', 'P1W', 1, PeriodUnit.week, 1);

Package _package({IntroductoryPrice? intro}) => Package(
      r'$rc_monthly',
      PackageType.monthly,
      StoreProduct(AppConfig.proProductId, '', 'Pro', 3000, _price, 'JPY', introductoryPrice: intro),
      const PresentedOfferingContext('fp1', null, null),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'});
    PurchaseService.offeringsForTest = () async => Offerings({'fp1': Offering('fp1', '', const {}, [_package(intro: _week)])});
  });
  tearDown(() {
    PurchaseService.offeringsForTest = null;
    PurchaseService.introEligibleForTest = null;
  });

  Future<void> open(WidgetTester tester) async {
    final state = AppState(ApiClient(
      baseUrl: 'http://test',
      client: MockClient((req) async => http.Response.bytes(utf8.encode(jsonEncode({'pro': false})), 200, headers: {'content-type': 'application/json'})),
    ));
    await tester.runAsync(state.api.ensureUser);
    await tester.pumpWidget(AppScope(state: state, child: const MaterialApp(home: ProScreen(reason: 'settings'))));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('FP1 の Pro に無料の導入オファーがあり使えるなら「7日間 無料で試す」と、その後の価格・自動更新を出す', (tester) async {
    String? asked;
    PurchaseService.introEligibleForTest = (id) async {
      asked = id;
      return true;
    };
    await open(tester);
    expect(asked, 'jp.pairof.fp1.talk.pro.monthly');
    expect(find.text('7日間 無料で試す'), findsOneWidget);
    expect(find.text('その後 月額 $_price（自動更新）'), findsOneWidget);
    expect(find.textContaining('月額 $_price で自動更新されます'), findsOneWidget);
  });

  testWidgets('使えない人（または分からないとき）は今までの表示', (tester) async {
    PurchaseService.introEligibleForTest = (_) async => false;
    await open(tester);
    expect(find.textContaining('無料で試す'), findsNothing);
    expect(find.text(_price), findsOneWidget);
  });

  test('無料体験の長さの表示', () {
    expect(freeTrialLength(_week), '7日間');
    expect(freeTrialLength(const IntroductoryPrice(0, '¥0', 'P3D', 1, PeriodUnit.day, 3)), '3日間');
    expect(freeTrialLength(const IntroductoryPrice(100, '¥100', 'P1M', 1, PeriodUnit.month, 1)), isNull, reason: '有料の導入価格は無料と言わない');
    expect(freeTrialLength(null), isNull);
  });
}
