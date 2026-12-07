import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/screens/kakomon/explain_sheet.dart';

/// 自分の回数を使い切って止まったら、「今日あと N 回」は 0 になる（上限の知らせと食い違わない）
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'});
    ExplainThread.reset();
  });

  ApiClient api(int status) => ApiClient(
        baseUrl: 'http://test',
        client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({'error': status == 429 ? 'user_cap' : 'global_cap', 'message': '使い切りました'})), status, headers: {'content-type': 'application/json'})),
      );

  test('自分の上限（429）で止まったら、残りは 0', () async {
    final a = api(429);
    await a.ensureUser();
    ExplainThread.left = 39;
    final t = ExplainThread.of('q1');
    await t.ask(a);
    expect(t.limit, '使い切りました');
    expect(ExplainThread.left, 0);
  });

  test('混雑（503）では自分の残りは変えない', () async {
    final a = api(503);
    await a.ensureUser();
    ExplainThread.left = 39;
    final t = ExplainThread.of('q1');
    await t.ask(a);
    expect(t.limit, isNotNull);
    expect(ExplainThread.left, 39);
  });
}
