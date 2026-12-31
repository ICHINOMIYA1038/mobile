import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/models/core.dart';
import 'package:takken_talk/screens/kakomon/explain_sheet.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/widgets/explain_steps.dart';
import 'package:takken_talk/widgets/question_card.dart';

const _q = PublicQuestion(id: 'gyo-1', chapterId: 'ch01', topic: '免許の有効期間', statement: '免許の有効期間は3年である。', difficulty: 1);

const _wrong = Graded(answer: true, correct: false, explanation: '誤り。免許の有効期間は5年である。「3年」と混同しないよう注意。宅建士証も5年とそろえて覚える。', reference: '宅建業法3条2項');

Widget _host(Widget child, {bool still = false}) => AppScope(
  state: AppState(ApiClient(baseUrl: 'http://test')),
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ExplainSteps', () {
    test('判定・結論・ひっかけ・覚え方・根拠に分ける（文は足さない）', () {
      final s = ExplainSteps.of(_wrong);
      expect(s.verdict, '誤り');
      expect(s.conclusion, '免許の有効期間は5年である。');
      expect(s.trap, '「3年」と混同しないよう注意。');
      expect(s.memo, '宅建士証も5年とそろえて覚える。');
      expect(s.basis, '宅建業法3条2項');
    });

    test('当てはまる文が無い段は null', () {
      final s = ExplainSteps.of(const Graded(answer: false, correct: true, explanation: '正しい。案内所は事務所等に当たる。'));
      expect(s.verdict, '正しい');
      expect(s.conclusion, '案内所は事務所等に当たる。');
      expect(s.trap, isNull);
      expect(s.memo, isNull);
      expect(s.basis, isNull);
    });

    test('全部の文がひっかけ扱いでも、結論は空にしない', () {
      final s = ExplainSteps.of(const Graded(answer: true, correct: false, explanation: '誤り。期間の混同に注意。'));
      expect(s.conclusion, '期間の混同に注意。');
      expect(s.trap, isNull);
    });
  });

  testWidgets('答える前は大きな○×、まちがえたら段と「なぜ？」を出し、押すと呼ぶ', (tester) async {
    bool? answered;
    var asked = 0;
    Widget card(Graded? g) => QuestionCard(question: _q, graded: g, onAnswer: (a) => answered = a, onAskWhy: () => asked++);
    await tester.pumpWidget(_host(card(null)));
    await tester.tap(find.text('○ 正しい'));
    expect(answered, isTrue);

    await tester.pumpWidget(_host(card(_wrong)));
    await tester.pumpAndSettle();
    expect(find.text('○ 正しい'), findsNothing);
    for (final label in ['結論', '根拠', 'ひっかけ', '覚え方']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('関連'), findsNothing, reason: '渡していない段は出さない');
    expect(find.text('あなたの答え'), findsOneWidget);
    await tester.tap(find.text('なぜ「×」なの？'));
    expect(asked, 1);
  });

  testWidgets('正解のときは「なぜ？」を出さず、関連の段を出す', (tester) async {
    await tester.pumpWidget(
      _host(
        QuestionCard(
          question: _q,
          graded: const Graded(answer: false, correct: true, explanation: '誤り。5年である。'),
          onAskWhy: () {},
          related: const Text('この論点を先生と学ぶ'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ask_why')), findsNothing);
    expect(find.text('関連'), findsOneWidget);
    expect(find.text('この論点を先生と学ぶ'), findsOneWidget);
  });

  testWidgets('動きを減らす設定でも、答えた結果がそのまま出る', (tester) async {
    await tester.pumpWidget(_host(QuestionCard(question: _q, onAnswer: (_) {}), still: true));
    await tester.pumpWidget(_host(QuestionCard(question: _q, graded: _wrong, onAnswer: (_) {}), still: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('結論'), findsOneWidget);
  });

  testWidgets('「なぜ？」から開いたシートは、押さなくても1回だけ聞く', (tester) async {
    ExplainThread.reset();
    SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u_1'});
    final sent = <Map<String, dynamic>>[];
    final api = ApiClient(
      baseUrl: 'http://test',
      client: MockClient.streaming((req, body) async {
        final r = req as http.Request;
        if (r.method == 'GET') return http.StreamedResponse(Stream.value(utf8.encode('{"messages":[]}')), 200);
        sent.add(jsonDecode(r.body) as Map<String, dynamic>);
        return http.StreamedResponse(Stream.value(utf8.encode('data: {"type":"text","delta":"5年です。"}\n\ndata: {"type":"done"}\n\n')), 200);
      }),
    );
    await tester.runAsync(api.ensureUser);
    await tester.pumpWidget(
      AppScope(
        state: AppState(api),
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showExplainSheet(ctx, questionId: _q.id, statement: _q.statement, where: 'テスト', graded: _wrong, askNow: true),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(sent, hasLength(1));
    expect(sent.single['answer'], isTrue);
    expect(sent.single.containsKey('message'), isFalse, reason: '最初の頼み（なぜ…）はサーバーが作る');
    expect(find.text('なぜ「×」なのか、解説してください。'), findsOneWidget);
    expect(find.text('5年です。'), findsOneWidget);
  });
}
