import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/screens/items/item_set_screen.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 応用編の欄に書きかけ（答え合わせ前）のまま戻ろうとしたら、消してよいか聞く（黙って消えない）
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'}));

  final set = {
    'key': 'x',
    'label': '応用編',
    'kind': 'sitting',
    'items': [
      {
        'id': 'fp1-x-53',
        'format': 'calc',
        'stem': '老齢基礎年金の額を求めなさい。',
        'parts': [
          {'label': '①', 'kind': 'amount', 'unit': '円', 'showProcess': true},
        ],
      },
    ],
    'cases': <String, Object>{},
  };

  Future<void> open(WidgetTester tester) async {
    final api = ApiClient(baseUrl: 'http://test', client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode(set)), 200, headers: {'content-type': 'application/json'})));
    await api.ensureUser();
    await tester.pumpWidget(AppScope(
      state: AppState(api),
      child: MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const ItemSetScreen(set: 'x', label: '応用編'))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('何も書いていなければ、そのまま戻れる', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('part-①')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('書きかけで戻ると聞く。「続ける」なら書いた答えが残る', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('part-①')), '797874');
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('書いた答えを消して戻りますか？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('discard-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('797874'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('discard-ok')));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });
}
