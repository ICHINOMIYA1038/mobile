import 'dart:convert';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/daily_reminder.dart';
import 'package:takken_talk/funnel.dart';
import 'package:takken_talk/screens/home/today_section.dart';
import 'package:takken_talk/screens/onboarding_screen.dart';
import 'package:takken_talk/screens/study_screen.dart';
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
      final study = {
        'day': '2026-12-07',
        'kind': 'daily',
        'questions': [q('r1'), q('r2'), q('r3')],
      };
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
      final study = {
        'day': '2026-12-07',
        'kind': 'starter',
        'questions': [q('s1'), q('s2'), q('s3')],
      };
      final s = (await Today.compose(api, study, day: '2026-12-07', size: 10))!;
      expect(afters.first, 'p1');
      expect((s['questions'] as List), hasLength(6));
      expect(s['review'], 0);
    });

    test('1日のあいだは端末に残した問題を使い、翌日は組み直す', () async {
      final afters = <String?>[];
      final api = ApiClient(baseUrl: 'http://test', client: nextServer(afters));
      await api.ensureUser();
      final home = {
        'study': {
          'day': '2026-12-07',
          'kind': 'daily',
          'questions': [q('r1')],
        },
      };
      final a = (await Today.load(api, home))!;
      a.answers['r1'] = {'answer': true, 'correct': true};
      await a.save();
      final calls = afters.length;
      final b = (await Today.load(api, home))!;
      expect(afters.length, calls);
      expect(b.answers.keys, ['r1']);
      expect(b.questions, hasLength(10));
      final c = (await Today.load(api, {
        'study': {
          'day': '2026-12-08',
          'kind': 'daily',
          'questions': [q('r9')],
        },
      }))!;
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

  testWidgets('初回: 開いてすぐ先生が話しかけて1問 → 答えに先生が返す → 試験日 → 1日の量 → ホーム', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sent = <Map<String, dynamic>>[];
    final home = {
      'daysToExam': 314,
      'examDate': '2027-10-17',
      'progress': {'seen': 0, 'totalQuestions': 2820},
      'study': {
        'day': '2026-12-07',
        'kind': 'starter',
        'questions': [q('s1'), q('s2'), q('s3')],
        'opening': {'chapterId': 'ch01', 'text': 'はじめまして。宅建の先生です。', 'question': q('s9')},
      },
    };
    final base = nextServer([], home: home);
    var broken = true;
    final client = MockClient((req) async {
      if (req.url.path == '/api/v1/takken/learn/ch01') {
        return ok({
          'chapter': {'id': 'ch01', 'order': 1, 'title': '免許', 'short': '免許', 'goal': '', 'topics': <Object>[]},
          'messages': <Object>[],
        });
      }
      if (req.url.path == '/api/v1/takken/chat') {
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        if (broken) {
          broken = false;
          return http.Response.bytes(utf8.encode(jsonEncode({'error': 'x', 'message': '混み合っています'})), 500, headers: {'content-type': 'application/json'});
        }
        final events = [
          {'type': 'graded', 'questionId': 's9', 'answer': true, 'correct': true, 'explanation': '自分で貸すだけなら取引に当たりません。', 'reference': ''},
          {'type': 'text', 'delta': 'そのとおりです。'},
          {
            'type': 'done',
            'messageId': 'm1',
            'turn': {'usedToday': 1, 'capToday': 40},
          },
        ];
        return http.Response.bytes(utf8.encode(events.map((e) => 'data: ${jsonEncode(e)}\n\n').join()), 200, headers: {'content-type': 'text/event-stream; charset=utf-8'});
      }
      return http.Response.fromStream(await base.send(http.Request(req.method, req.url)..body = req.body));
    });
    final api = ApiClient(baseUrl: 'http://test', client: client);
    await api.ensureUser();
    var done = false;
    await tester.pumpWidget(
      AppScope(
        state: AppState(api)..home = home,
        child: MaterialApp(
          theme: buildTheme(),
          home: OnboardingScreen(onDone: () => done = true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 設定より先に先生。最初の問いかけは AI を待たずに出す
    expect(find.textContaining('はじめまして', findRichText: true), findsOneWidget);
    expect(find.text('試験日は\nいつですか'), findsNothing);
    expect(sent, isEmpty);
    expect(find.text('あとで'), findsOneWidget);
    expect(tester.getBottomRight(find.text('○ 正しい')).dy, lessThan(844));
    await tester.tap(find.text('○ 正しい'));
    await tester.pumpAndSettle();
    // 送れなかったあとの送り直しにも、最初の1往復の印が付く
    await tester.tap(find.text('もう一度送る'));
    await tester.pumpAndSettle();
    expect(sent, hasLength(2));
    expect(sent.last['opening'], isTrue);
    expect(sent.last['answer'], {'questionId': 's9', 'answer': true});
    // 先生の返事が、スクロールしなくても入力欄より上に見えている
    final said = find.textContaining('そのとおりです', findRichText: true);
    expect(tester.getBottomRight(said).dy, lessThan(tester.getTopLeft(find.byType(TextField)).dy));
    // 答えたあとの札は、中の印の幅に縮まない
    expect(tester.getSize(find.ancestor(of: find.text('○', skipOffstage: false), matching: find.byType(Container, skipOffstage: false)).first).width, greaterThan(100));
    await tester.tap(find.text('ホームへ'));
    await tester.pumpAndSettle();
    expect(find.text('試験日は\nいつですか'), findsOneWidget);
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('1日に\nどれくらい？'), findsOneWidget);
    await tester.tap(find.text('5問'));
    await tester.tap(find.text('ホームへ'));
    await tester.pumpAndSettle();
    expect(await Today.size(), 5);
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
      'study': {
        'day': '2026-12-07',
        'kind': 'daily',
        'questions': [q('r1'), q('r2')],
      },
    };
    final api = ApiClient(
      baseUrl: 'http://test',
      client: nextServer([], home: home),
    );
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
    nav.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'x'),
        builder: (_) => const Scaffold(),
      ),
    );
    await tester.pumpAndSettle();
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('今日の10問 おわり'), findsOneWidget);
    expect(find.byType(Hanamaru), findsWidgets);
    expect(wins, 1);
    expect(await Today.doneDays('u1'), ['2026-12-07']);
    expect(tester.takeException(), isNull);
  });

  group('毎日の通知', () {
    final exam = DateTime(2027, 10, 17);
    test('今日はまだで時刻が先なら今日から。3日先までは毎日、そのあとは週1回', () {
      final r = DailyReminder.plan(now: DateTime(2026, 12, 7, 9), hour: 20, minute: 0, doneToday: false, size: 10, examDate: exam);
      expect(r.map((x) => x.at.day), [7, 8, 9, 10, 17, 24, 31, 7]);
      expect(r.first.at, DateTime(2026, 12, 7, 20));
      expect(r.first.title, '今日の10問、約6分です');
      expect(r.first.body, '試験まであと314日。');
    });

    test('今日の分を終えた日・時刻を過ぎた日は、今日は鳴らさない', () {
      final done = DailyReminder.plan(now: DateTime(2026, 12, 7, 9), hour: 20, minute: 0, doneToday: true, size: 5, examDate: exam);
      expect(done.first.at, DateTime(2026, 12, 8, 20));
      final late = DailyReminder.plan(now: DateTime(2026, 12, 7, 21), hour: 20, minute: 0, doneToday: false, size: 5, examDate: exam);
      expect(late.first.at, DateTime(2026, 12, 8, 20));
    });

    test('試験の当日からあとは鳴らさない。試験日が無ければ日数は書かない', () {
      final r = DailyReminder.plan(now: DateTime(2027, 10, 15, 9), hour: 20, minute: 0, doneToday: false, size: 10, examDate: exam);
      expect(r.map((x) => x.at.day), [15, 16]);
      final none = DailyReminder.plan(now: DateTime(2026, 12, 7, 9), hour: 7, minute: 30, doneToday: false, size: 10);
      expect(none.first.at, DateTime(2026, 12, 8, 7, 30));
      expect(none.first.body, isNot(contains('試験')));
    });
  });

  testWidgets('解く画面: 題名と結果は「今日の N 問」。正解の数え上げと続けた日の花丸、通知は1回だけ聞く', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reminder = _FakeReminder();
    DailyReminder.instance = reminder;
    addTearDown(() => DailyReminder.instance = DailyReminder());
    final api = ApiClient(baseUrl: 'http://test', client: nextServer([]));
    await api.ensureUser();
    // きのうとおとといも終えている
    // 日付は実行日から作る（固定の日付だと翌日以降に「今日の分」と食い違う）
    final now = DateTime.now();
    final today = Today.ymd(now);
    await Today.markDone('u1', Today.ymd(now.subtract(const Duration(days: 1))));
    await Today.markDone('u1', Today.ymd(now.subtract(const Duration(days: 2))));
    final qs = [for (var i = 0; i < 5; i++) q('t$i')];
    final d = StudyDraft(userId: 'u1', session: {'day': today, 'kind': 'today', 'questions': qs}, storageKey: Today.storageKey('u1'));
    for (final x in qs.take(4)) {
      d.answers[x['id'] as String] = {'answer': true, 'correct': true, 'explanation': '説明'};
    }
    await d.save();
    await tester.pumpWidget(
      AppScope(
        state: AppState(api)..me = {'pro': true},
        child: MaterialApp(
          theme: buildTheme(),
          home: StudyScreen(draft: d),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('今日の5問'), findsOneWidget);
    await tester.ensureVisible(find.text('○ 正しい'));
    await tester.tap(find.text('○ 正しい'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('今回の結果を見る'));
    await tester.tap(find.text('今回の結果を見る'));
    await tester.pumpAndSettle();
    expect(find.text('今日の5問 おわり'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('3日つづいています'), findsOneWidget);
    expect(find.textContaining('3問'), findsNothing);
    // 通知を聞く（既定は 20:00）
    expect(find.text('毎日この時間に知らせますか？'), findsOneWidget);
    expect(find.text('20:00'), findsOneWidget);
    await tester.tap(find.text('知らせる'));
    await tester.pumpAndSettle();
    expect(reminder.on, isTrue);
    expect(reminder.synced, isNotEmpty);
    expect(reminder.synced.last, isTrue, reason: '今日の分を終えたので今日は鳴らさない');
    expect(await reminder.takeAsk(), isFalse, reason: '聞くのは1回だけ');
    expect(tester.takeException(), isNull);
  });
}

class _FakeReminder extends DailyReminder {
  bool on = false;
  final synced = <bool>[];

  @override
  bool get supported => true;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> isOn() async => on;

  @override
  Future<bool> setOn(bool v) async => on = v;

  @override
  Future<void> sync({required bool doneToday, required int size, DateTime? examDate, bool town = false, bool recall = false}) async => synced.add(doneToday);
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
