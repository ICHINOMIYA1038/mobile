import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sc_talk/api/client.dart';
import 'package:sc_talk/screens/items/item_set_screen.dart';
import 'package:sc_talk/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 科目B の記述: 字数を数え、答え合わせで要点ごとの目安と解答例を出す
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'}));

  http.Response ok(Object b) => http.Response.bytes(utf8.encode(jsonEncode(b)), 200, headers: {'content-type': 'application/json'});

  testWidgets('書く → 字数 → 答え合わせで要点と解答例', (tester) async {
    Map? sent;
    final api = ApiClient(
      baseUrl: 'http://test',
      client: MockClient((req) async {
        if (req.url.path.endsWith('/item-answer')) {
          sent = jsonDecode(req.body) as Map;
          return ok({
            'correct': false,
            'score': 0,
            'explanation': 'ログの値と比べて書く。',
            'parts': [
              {
                'label': '設問3',
                'response': '送信元が怪しいから',
                'ok': false,
                'answer': '送信元が192.0.2.10ではないから',
                'over': false,
                'keys': [
                  {'label': '送信元に触れる', 'hit': true},
                  {'label': '違うことを示す', 'hit': false},
                ],
              },
            ],
          });
        }
        return ok({
          'key': 'ch01',
          'label': '第1章',
          'kind': 'chapter',
          'items': [
            {
              'id': 'x',
              'format': 'blank',
              'stem': '理由を述べよ。',
              'parts': [
                {'label': '設問3', 'kind': 'essay', 'maxChars': 40},
              ],
            },
          ],
          'cases': <String, Object>{},
        });
      }),
    );
    await api.ensureUser();
    await tester.pumpWidget(AppScope(state: AppState(api), child: const MaterialApp(home: ItemSetScreen(set: 'ch01', label: '第1章'))));
    await tester.pumpAndSettle();
    expect(find.text('0 / 40字'), findsOneWidget);
    expect(find.byKey(const Key('calc-toggle')), findsNothing);
    await tester.enterText(find.byKey(const Key('part-設問3')), '送信元が怪しいから');
    await tester.pump();
    expect(find.text('9 / 40字'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('item-grade')));
    await tester.tap(find.byKey(const Key('item-grade')));
    await tester.pumpAndSettle();
    expect((sent!['parts'] as Map)['設問3'], '送信元が怪しいから');
    expect(find.text('要点 1 / 2'), findsOneWidget);
    expect(find.text('違うことを示す'), findsOneWidget);
    expect(find.text('送信元が192.0.2.10ではないから'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
