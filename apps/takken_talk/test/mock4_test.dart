import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/screens/pro/mock_draft.dart';
import 'package:takken_talk/screens/pro/mock_result_screen.dart';
import 'package:takken_talk/screens/pro/mock_screen.dart';
import 'package:takken_talk/state/app_state.dart';

// 4択の模擬試験（/mock4）。サーバーはモックの HTTP（本番に答えを記録しない）

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Map<String, Object?> _q(int no) => {
  'id': 'm$no',
  'no': no,
  'subject': no <= 2 ? 'gyoho' : 'kenri',
  'subjectLabel': no <= 2 ? '宅建業法' : '権利関係',
  'ask': 'correct',
  'stem': '次の記述のうち、正しいものはどれか。',
  'options': ['問$no の肢一', '問$no の肢二', '問$no の肢三', '問$no の肢四'],
  'origin': '令和6年度 問$no',
  'chapterId': 'ch01',
};

Map<String, Object?> _exam({int n = 3}) => {
  'id': 'x1',
  'kind': 'choice',
  'seconds': 7200,
  'minutes': 120,
  'total': n,
  'passLine': 36,
  'free': true,
  'freeLeft': 0,
  'questions': [for (var i = 1; i <= n; i++) _q(i)],
};

Map<String, Object?> _result(Map<String, dynamic> answers, {int score = 37}) => {
  ..._exam(),
  'finishedAt': 1000,
  'spentSeconds': 6120,
  'score': score,
  'total': 50,
  'passed': score >= 36,
  'bySubject': [
    {'key': 'gyoho', 'label': '宅建業法', 'correct': 2, 'total': 2},
    {'key': 'kenri', 'label': '権利関係', 'correct': 0, 'total': 1},
  ],
  'review': '50問中$score問正解。',
  'questions': [
    for (var i = 1; i <= 3; i++)
      {
        ..._q(i),
        'choice': answers['m$i'],
        'answer': i == 3 ? 4 : answers['m$i'],
        'correct': i != 3 && answers['m$i'] != null,
        'optionNotes': [
          for (var k = 1; k <= 4; k++) {'questionId': 'q$i$k', 'truth': k == (i == 3 ? 4 : answers['m$i']), 'explanation': '問$i 肢$k の解説', 'reference': '宅建業法3条', 'pointId': 'p1', 'chapterId': 'ch01'},
        ],
      },
  ],
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'}));

  group('入口のボタン', () {
    test('Pro は始める・無料の回があれば無料・使い切ったら Pro の案内', () {
      expect(mockStartKind({'pro': true, 'freeLeft': 0, 'canStart': true}), MockStartKind.start);
      expect(mockStartKind({'pro': false, 'freeLeft': 1, 'canStart': true}), MockStartKind.free);
      expect(mockStartKind({'pro': false, 'freeLeft': 0, 'canStart': false}), MockStartKind.pro);
      expect(mockStartKind(null), MockStartKind.start, reason: '読めなくても始められる（だめならサーバーが 403）');
    });

    test('残り時間の表示と、いちばん弱い科目', () {
      expect(mockClock(7092), '1:58:12');
      expect(mockClock(59), '0:00:59');
      expect(
        weakestSubject([
          {'label': '業法', 'correct': 16, 'total': 20},
          {'label': '権利', 'correct': 8, 'total': 14},
          {'label': '税', 'correct': 3, 'total': 3},
        ]),
        '権利',
      );
      expect(
        weakestSubject([
          {'label': '税', 'correct': 3, 'total': 3},
        ]),
        isNull,
      );
    });
  });

  group('画面', () {
    late List<String> calls;
    late Map<String, dynamic>? submitted;

    AppState stateWith({required bool pro, int freeLeft = 1, Map<String, Object?>? open}) {
      calls = [];
      submitted = null;
      return AppState(
        ApiClient(
          baseUrl: 'http://test',
          client: MockClient((req) async {
            calls.add('${req.method} ${req.url.path}');
            final path = req.url.path;
            if (path.endsWith('/mock4') && req.method == 'GET') {
              return _json({
                'pro': pro,
                'freeLeft': freeLeft,
                'canStart': pro || freeLeft > 0,
                'size': 50,
                'minutes': 120,
                'passLine': 36,
                'plan': [
                  {'key': 'gyoho', 'label': '宅建業法', 'planned': 20},
                ],
                'history': <Object>[],
                'open': open,
              });
            }
            if (path.endsWith('/mock4') && req.method == 'POST') {
              if (!pro && freeLeft <= 0) return _json({'error': 'pro_required', 'freeLeft': 0, 'message': '無料の模擬試験は1回までです。'}, 403);
              return _json(_exam());
            }
            if (path.endsWith('/mock4/x1') && req.method == 'POST') {
              submitted = (jsonDecode(req.body) as Map).cast<String, dynamic>();
              return _json(_result((submitted!['answers'] as Map).cast<String, dynamic>()));
            }
            if (path.endsWith('/mock4/x1')) return _json(_exam());
            return _json(<String, Object>{});
          }),
        ),
      )..me = {'pro': pro};
    }

    Future<void> pump(WidgetTester tester, AppState state, Widget home) async {
      await state.api.ensureUser();
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(home: home),
        ),
      );
      await tester.pump();
    }

    Future<void> wait(WidgetTester tester, [int ms = 600]) async {
      await Future<void>.delayed(Duration(milliseconds: ms));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('Pro でなくても無料で1回: 始めて、塗って、出すと点数と肢ごとの解説', (tester) async {
      await tester.runAsync(() async {
        final state = stateWith(pro: false);
        await pump(tester, state, const MockIntroScreen());
        await wait(tester, 100);
        expect(find.text('模擬試験を 1 回 無料で受ける'), findsOneWidget);
        expect(find.text('4択'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('mock_start')));
        await wait(tester, 100);
        expect(calls, contains('POST /api/v1/takken/mock4'));
        expect(find.text('問 1 / 3'), findsOneWidget);
        expect(find.text('問1 の肢二'), findsOneWidget);

        // 肢を押すと解答用紙が塗られ、少し置いて次の問へ
        await tester.tap(find.byKey(const ValueKey('mock_opt_2')));
        await tester.pump();
        expect(find.text('1問マーク済み'), findsOneWidget);
        await wait(tester);
        expect(find.text('問 2 / 3'), findsOneWidget);
        // 下の解答用紙の楕円でも塗れる。見直しの印
        await tester.tap(find.byKey(const ValueKey('mark_2_4')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('mock_flag')));
        await tester.pump();
        final draft = await MockDraft.load('u_1');
        expect(draft!.answers, {'m1': 2, 'm2': 4});
        expect(draft.flagged, {'m2'});
        await wait(tester);
        expect(find.text('問 3 / 3'), findsOneWidget);

        // 最後の問で出す（1問空いている・見直し1問）
        await tester.tap(find.byKey(const ValueKey('mock_submit')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('塗っていない問が 1問'), findsOneWidget);
        expect(find.textContaining('見直しの印が 1問'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('mock_submit_ok')));
        await wait(tester, 200);
        expect(submitted!['answers'], {'m1': 2, 'm2': 4, 'm3': null});
        expect(await MockDraft.load('u_1'), isNull, reason: '出したら端末の記録は消す');

        // 結果: 点数・合格ライン・科目・次にやること・無料の回のあとの Pro の案内
        await wait(tester, 1500);
        expect(find.byType(MockResultScreen), findsOneWidget);
        expect(find.text('合格ライン 36点  +1点'), findsOneWidget);
        // 塗っていない問は「まちがえた」に入れず「未回答」で数える（苦手の科目の見直しには入る）
        expect(find.text('権利関係の未回答 1問を見直す'), findsOneWidget);
        expect(find.text('まちがえた 0'), findsOneWidget);
        expect(find.text('未回答 1'), findsOneWidget);
        expect(find.byKey(const ValueKey('mock_pro')), findsOneWidget);
        expect(find.text('かかった時間 1時間42分'), findsOneWidget);

        // 1問ずつ: 肢ごとの ○× と解説
        await tester.tap(find.byKey(const ValueKey('mock_weak')));
        await wait(tester, 100);
        expect(find.text('問3（1/1）'), findsOneWidget);
        expect(find.text('未回答'), findsOneWidget);
        expect(find.text('問3 肢4 の解説'), findsOneWidget);
        expect(find.text('正解'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await Future<void>.delayed(const Duration(milliseconds: 1600));
      });
    });

    testWidgets('無料の回を使い切ったら、入口は Pro の案内', (tester) async {
      await tester.runAsync(() async {
        final state = stateWith(pro: false, freeLeft: 0);
        await pump(tester, state, const MockIntroScreen());
        await wait(tester, 100);
        expect(find.text('Pro で模擬試験を受ける'), findsOneWidget);
        expect(find.text('無料の1回は受け終わりました。'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    });

    testWidgets('無料の1回を解いている途中は「受け終わりました」と Pro の案内を出さない（続きからだけ）', (tester) async {
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 90)).millisecondsSinceEpoch;
        final state = stateWith(pro: false, freeLeft: 0, open: {'id': 'x1', 'startedAt': 0, 'deadline': deadline});
        await pump(tester, state, const MockIntroScreen());
        await wait(tester, 100);
        expect(find.text('途中の模擬試験があります'), findsOneWidget);
        expect(find.text('Pro で模擬試験を受ける'), findsNothing);
        expect(find.text('無料の1回は受け終わりました。'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    });

    testWidgets('端末に記録が無くてもサーバーの解きかけから続けられる', (tester) async {
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 90)).millisecondsSinceEpoch;
        final state = stateWith(pro: true, open: {'id': 'x1', 'startedAt': 0, 'deadline': deadline});
        await pump(tester, state, const MockIntroScreen());
        await wait(tester, 100);
        expect(find.text('途中の模擬試験があります'), findsOneWidget);
        expect(find.text('始める（2時間）'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('mock_resume_server')));
        await wait(tester, 100);
        expect(calls, contains('GET /api/v1/takken/mock4/x1'));
        expect(calls, isNot(contains('POST /api/v1/takken/mock4')));
        expect(find.text('問 1 / 3'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    });

    testWidgets('時間切れの結果: まちがえた と 未回答 を分けて数え、苦手の見直しは両方を含む', (tester) async {
      await tester.runAsync(() async {
        final state = stateWith(pro: true);
        // 4問塗って時間切れ: 1問正解・3問まちがい・46問未回答
        final r = {
          'id': 'x1',
          'score': 1,
          'total': 50,
          'passLine': 36,
          'bySubject': [
            {'key': 'gyoho', 'label': '宅建業法', 'correct': 1, 'total': 50},
          ],
          'questions': [
            for (var i = 1; i <= 50; i++) {..._q(i), 'subjectLabel': '宅建業法', 'choice': i <= 4 ? 1 : null, 'answer': 1, 'correct': i == 1},
          ],
        };
        await pump(tester, state, MockResultScreen(result: r));
        expect(find.text('すべて 50'), findsOneWidget);
        expect(find.text('まちがえた 3'), findsOneWidget);
        expect(find.text('未回答 46'), findsOneWidget);
        expect(find.text('宅建業法のまちがい・未回答 49問を見直す'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('mock_filter_wrong')));
        await tester.pump();
        expect(find.text('問2'), findsOneWidget);
        expect(find.text('問5'), findsNothing, reason: '「まちがえた」の一覧に未回答の問は出さない');
        await tester.pumpWidget(const SizedBox());
      });
    });

    testWidgets('解答用紙の一覧から塗れて、番号でその問へ', (tester) async {
      await tester.runAsync(() async {
        final state = stateWith(pro: true);
        await pump(tester, state, MockExamScreen(exam: _exam()));
        await tester.tap(find.byKey(const ValueKey('mock_sheet')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('解答用紙  0 / 3'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('mark_3_1')));
        await tester.pump();
        expect(find.text('解答用紙  1 / 3'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('mark_no_3')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('問 3 / 3'), findsOneWidget);
        // 同じ肢をもう一度押すと消える
        await tester.tap(find.byKey(const ValueKey('mock_opt_1')));
        await tester.pump();
        expect(find.text('0問マーク済み'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    });
  });
}
