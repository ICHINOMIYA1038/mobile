import 'dart:convert';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/funnel.dart';
import 'package:takken_talk/screens/home/today_section.dart';
import 'package:takken_talk/screens/onboarding_screen.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/study_draft.dart';
import 'package:takken_talk/theme.dart';
import 'package:takken_talk/today.dart';

http.Response ok(Object data) => http.Response.bytes(utf8.encode(jsonEncode(data)), 200, headers: {'content-type': 'application/json'});

Map<String, dynamic> q(String id, {String point = 'p1'}) => {
  'id': id,
  'chapterId': 'ch01',
  'pointId': point,
  'topic': '免許',
  'statement': '問題$id',
  'difficulty': 1,
  'lesson': {'title': '説明', 'text': '先に読む説明'},
};

/// study/next: after の次の論点の3問を返す（p1 → p2 → p3 …）。after が無ければ最初の未回答（n1 から）
MockClient nextServer(List<String?> afters, {int max = 30, Map<String, dynamic>? home, List<String>? answered}) {
  return MockClient((req) async {
    switch (req.url.path) {
      case '/api/v1/takken/study/next':
        final after = req.url.queryParameters['after'];
        afters.add(after);
        final k = after == null ? 1 : int.parse(after.substring(1)) + 1;
        if (k * 3 > max) return ok({'session': null});
        return ok({
          'session': {
            'day': '2026-12-07',
            'kind': 'next',
            'questions': [for (var i = 0; i < 3; i++) q('n${k}_$i', point: 'p$k')],
          },
        });
      case '/api/v1/takken/answer':
        answered?.add((jsonDecode(req.body) as Map)['questionId'] as String);
        return ok({'correct': true, 'explanation': '大臣免許です。2つ以上の都道府県なら大臣。', 'reference': ''});
      case '/api/v1/takken/settings':
        return ok({});
      case '/api/v1/takken/home':
        return ok(home ?? {});
      case '/api/v1/me':
        return ok({'pro': false});
      case '/api/v1/takken/review':
        return ok({'bookmarked': <String>[]});
      case '/api/v1/takken/figure-bookmarks':
        return ok({'ids': <String>[]});
    }
    return http.Response('not found', 404);
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u1'});
    Funnel.log = (name, {parameters}) async {};
  });

  group('今日の10問を組む', () {
    test('2日目からは復習の3問に、最初の未回答から足して10問。説明は外す', () async {
      final afters = <String?>[];
      final api = ApiClient(baseUrl: 'http://test', client: nextServer(afters));
      await api.ensureUser();
      final study = {'day': '2026-12-07', 'kind': 'daily', 'questions': [q('r1'), q('r2'), q('r3')]};
      final s = (await Today.compose(api, study, day: '2026-12-07', size: 10))!;
      final qs = (s['questions'] as List).cast<Map>();
      expect(qs, hasLength(10));
      expect(qs.take(3).map((e) => e['id']), ['r1', 'r2', 'r3']);
      expect(qs.any((e) => e.containsKey('lesson')), isFalse);
      expect(s['review'], 3);
      expect(s['kind'], 'today');
      expect(afters.first, isNull);
    });

    test('初日ははじめの3問の続きから。足りなければある分だけ', () async {
      final afters = <String?>[];
      final api = ApiClient(baseUrl: 'http://test', client: nextServer(afters, max: 6));
      await api.ensureUser();
      final study = {'day': '2026-12-07', 'kind': 'starter', 'questions': [q('s1'), q('s2'), q('s3')]};
      final s = (await Today.compose(api, study, day: '2026-12-07', size: 10))!;
      expect(afters.first, 'p1');
      expect((s['questions'] as List), hasLength(6));
      expect(s['review'], 0);
    });

    test('1日のあいだは端末に残した問題を使い、翌日は組み直す', () async {
      final afters = <String?>[];
      final api = ApiClient(baseUrl: 'http://test', client: nextServer(afters));
      await api.ensureUser();
      final home = {'study': {'day': '2026-12-07', 'kind': 'daily', 'questions': [q('r1')]}};
      final a = (await Today.load(api, home))!;
      a.answers['r1'] = {'answer': true, 'correct': true};
      await a.save();
      final calls = afters.length;
      final b = (await Today.load(api, home))!;
      expect(afters.length, calls);
      expect(b.answers.keys, ['r1']);
      expect(b.questions, hasLength(10));
      final c = (await Today.load(api, {'study': {'day': '2026-12-08', 'kind': 'daily', 'questions': [q('r9')]}}))!;
      expect(c.answers, isEmpty);
      expect(c.questions.first['id'], 'r9');
      // ホームの3問の途中経過とは別の場所
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('study_draft_u1'), isFalse);
    });
  });

  test('続けた日数は今日か昨日から数える。休んだ日で切れる', () {
    expect(Today.streak(['2026-12-07', '2026-12-06', '2026-12-05', '2026-12-03'], '2026-12-07'), 3);
    expect(Today.streak(['2026-12-06', '2026-12-05'], '2026-12-07'), 2);
    expect(Today.streak(['2026-12-04'], '2026-12-07'), 0);
  });

  test('次の本試験の日は10月の第3日曜。1周の日は残りの問数から', () {
    expect(Today.ymd(Today.nextExamDay(DateTime(2026, 12, 7))), '2027-10-17');
    expect(Today.ymd(Today.nextExamDay(DateTime(2026, 5, 1))), '2026-10-18');
    expect(Today.ymd(Today.finishDay('2026-12-07', total: 100, seen: 0, perDay: 10)!), '2026-12-17');
  });

  testWidgets('初回: 試験日 → 1日の量 → 説明なしで1問 → 花丸と試験までの日数', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final answered = <String>[];
    final home = {
      'daysToExam': 314,
      'examDate': '2027-10-17',
      'progress': {'seen': 0, 'totalQuestions': 2820},
      'study': {'day': '2026-12-07', 'kind': 'starter', 'questions': [q('s1'), q('s2'), q('s3')]},
    };
    final api = ApiClient(baseUrl: 'http://test', client: nextServer([], home: home, answered: answered));
    await api.ensureUser();
    var done = false;
    await tester.pumpWidget(
      AppScope(
        state: AppState(api)..home = home,
        child: MaterialApp(theme: buildTheme(), home: OnboardingScreen(onDone: () => done = true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('試験日は\nいつですか'), findsOneWidget);
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('1日に\nどれくらい？'), findsOneWidget);
    await tester.tap(find.text('5問'));
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('まずは1問。'), findsOneWidget);
    expect(find.text('先に読む説明'), findsNothing);
    await tester.tap(find.text('○ 正しい'));
    await tester.pumpAndSettle();
    expect(answered, ['s1']);
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('正解です'), findsOneWidget);
    expect(find.text('314'), findsOneWidget);
    expect(find.text('残りの4問を解く'), findsOneWidget);
    expect(tester.getBottomRight(find.text('残りの4問を解く')).dy, lessThan(844));
    expect(await Today.size(), 5);
    final saved = await StudyDraft.load('u1', {'day': '2026-12-07', 'kind': 'today', 'questions': []}, storageKey: Today.storageKey('u1'), maxQuestions: 20);
    expect(saved.questions, hasLength(5));
    expect(saved.answers.keys, ['s1']);
    await tester.tap(find.text('あとで'));
    expect(done, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ホーム: 試験までの日数と今日の10問。終えて戻ると花丸とレビュー依頼', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var wins = 0;
    ReviewPrompter.instance = _CountingPrompter(() => wins++);
    addTearDown(() => ReviewPrompter.instance = ReviewPrompter());
    final home = {
      'daysToExam': 314,
      'examDate': '2027-10-17',
      'progress': {'seen': 12, 'totalQuestions': 2820},
      'study': {'day': '2026-12-07', 'kind': 'daily', 'questions': [q('r1'), q('r2')]},
    };
    final api = ApiClient(baseUrl: 'http://test', client: nextServer([], home: home));
    await api.ensureUser();
    final state = AppState(api)..home = home;
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(),
          navigatorObservers: [todayRouteObserver],
          home: const Scaffold(body: SingleChildScrollView(child: TodaySection())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('314'), findsOneWidget);
    expect(find.text('今日の10問'), findsOneWidget);
    expect(find.text('復習の2問を含みます'), findsOneWidget);
    expect(find.text('解き始める'), findsOneWidget);

    // 解く画面で全部答えた（ここでは端末の記録を書き換えて、上に重ねた画面を閉じる）
    final d = (await Today.load(api, home))!;
    for (final x in d.questions) {
      d.answers[x['id'] as String] = {'answer': true, 'correct': true};
    }
    await d.save();
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(settings: const RouteSettings(name: 'x'), builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('今日の10問 おわり'), findsOneWidget);
    expect(find.byType(Hanamaru), findsWidgets);
    expect(wins, 1);
    expect(await Today.doneDays('u1'), ['2026-12-07']);
    expect(tester.takeException(), isNull);
  });
}

class _CountingPrompter extends ReviewPrompter {
  _CountingPrompter(this.onWin);
  final VoidCallback onWin;

  @override
  Future<bool> recordWin({int? threshold}) async {
    onWin();
    return false;
  }

  @override
  Future<void> markLaunch() async {}
}
