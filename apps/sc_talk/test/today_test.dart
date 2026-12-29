import 'dart:convert';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sc_talk/api/client.dart';
import 'package:sc_talk/daily_reminder.dart';
import 'package:sc_talk/screens/home/today_section.dart';
import 'package:sc_talk/screens/items/item_set_screen.dart';
import 'package:sc_talk/screens/onboarding_screen.dart';
import 'package:sc_talk/state/app_state.dart';
import 'package:sc_talk/theme.dart';
import 'package:sc_talk/today.dart';
import 'package:sc_talk/widgets/choice_options.dart';
import 'package:sc_talk/widgets/hanamaru.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response ok(Object data) => http.Response.bytes(utf8.encode(jsonEncode(data)), 200, headers: {'content-type': 'application/json'});

/// 本試験形式の四択（items/{set} の形）
Map<String, dynamic> item(String id, {String chapter = 'ch01', String format = 'choice', String? caseId, double? lastScore}) => {
      'id': id,
      'format': format,
      'section': caseId == null ? 'a2' : 'b',
      'chapterId': chapter,
      'ask': 'most-appropriate',
      'stem': '問題$id',
      'options': ['選択肢1', '選択肢2', '選択肢3', '選択肢4'],
      'caseId': caseId,
      'lastScore': lastScore,
    };

/// 章ごとに 4 問（未回答 3・答えた 1・事例 1）。wrong はまちがえた問 4 つ
MockClient itemServer({List<String>? opened, List<String>? answered, Map<String, dynamic>? home}) => MockClient((req) async {
      final path = req.url.path;
      if (path == '/api/v1/sc/items/wrong') {
        return ok({'items': [for (var i = 0; i < 4; i++) item('w$i', chapter: 'ch0${i + 1}', lastScore: 0)]});
      }
      if (path.startsWith('/api/v1/sc/items/')) {
        final ch = path.split('/').last;
        opened?.add(ch);
        return ok({
          'items': [
            item('${ch}_done', chapter: ch, lastScore: 1),
            for (var i = 0; i < 3; i++) item('${ch}_$i', chapter: ch),
            item('${ch}_case', chapter: ch, format: 'calc', caseId: 'c1'),
          ],
        });
      }
      switch (path) {
        case '/api/v1/sc/item-answer':
          final b = jsonDecode(req.body) as Map;
          answered?.add(b['itemId'] as String);
          final choice = b['choice'] as int;
          return ok({'correct': choice == 2, 'score': choice == 2 ? 1 : 0, 'answer': 2, 'choice': choice, 'explanation': '2が適切。3年と混同しないよう注意。', 'optionNotes': ['不適切。', '適切。', '不適切。', '不適切。']});
        case '/api/v1/sc/home':
          return ok(home ?? {});
        case '/api/v1/sc/settings':
          return ok({});
        case '/api/v1/me':
          return ok({'pro': false});
        case '/api/v1/sc/review':
          return ok({'bookmarked': <String>[]});
        case '/api/v1/sc/figure-bookmarks':
          return ok({'ids': <String>[]});
        case '/api/v1/sc/items':
          return ok({'sittings': [], 'chapters': []});
      }
      return http.Response('not found', 404);
    });

Future<ApiClient> api(MockClient c) async {
  final a = ApiClient(baseUrl: 'http://test', client: c);
  await a.ensureUser();
  return a;
}

const _chapters = [
  {'id': 'ch01', 'order': 1, 'title': 'ライフプランニング', 'short': 'ライフ', 'topics': [], 'pointCount': 0, 'questionCount': 0, 'figureCount': 0},
  {'id': 'ch02', 'order': 2, 'title': '社会保険', 'short': '社会保険', 'topics': [], 'pointCount': 0, 'questionCount': 0, 'figureCount': 0},
  {'id': 'ch03', 'order': 3, 'title': '年金', 'short': '年金', 'topics': [], 'pointCount': 0, 'questionCount': 0, 'figureCount': 0},
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u1'}));

  group('今日の10問を組む', () {
    test('まちがえた問を3問、残りは章の順に未回答の四択。事例・答えた問・終えた章は入れない', () async {
      final opened = <String>[];
      final a = await api(itemServer(opened: opened));
      final index = {
        'chapters': [
          {'key': 'ch01', 'total': 5, 'answered': 5},
          {'key': 'ch02', 'total': 5, 'answered': 1},
          {'key': 'ch03', 'total': 5, 'answered': 0},
          {'key': 'ch04', 'total': 5, 'answered': 0},
        ],
      };
      final s = (await Today.compose(a, userId: 'u1', day: '2026-12-07', size: 10, chapterOrder: ['ch01', 'ch02', 'ch03', 'ch04'], index: index))!;
      expect(s.items.map((i) => i['id']), ['w0', 'w1', 'w2', 'ch02_0', 'ch02_1', 'ch02_2', 'ch03_0', 'ch03_1', 'ch03_2', 'ch04_0']);
      expect(s.review, 3);
      expect(opened, ['ch02', 'ch03', 'ch04'], reason: '終えた章（ch01）は開かない');
    });

    test('1日のあいだは端末に残した問を使い、翌日は組み直す', () async {
      final a = await api(itemServer());
      final first = (await Today.load(a, chapterOrder: ['ch01']))!;
      first.results[first.items.first['id'] as String] = {'correct': true, 'choice': 2, 'answer': 2};
      await first.save();
      final again = (await Today.load(a, chapterOrder: ['ch01']))!;
      expect(again.items.map((i) => i['id']), first.items.map((i) => i['id']));
      expect(again.answered, 1);
      expect(await TodaySession.stored('u1', '2000-01-01'), isNull, reason: '別の日の分は使わない');
    });
  });

  test('続けた日数は今日か昨日から数える。休んだ日で切れる', () {
    expect(Today.streak(['2026-12-06', '2026-12-05', '2026-12-03'], '2026-12-07'), 2);
    expect(Today.streak(['2026-12-07', '2026-12-06'], '2026-12-07'), 2);
    expect(Today.streak(['2026-12-04'], '2026-12-07'), 0);
  });

  test('1周目は章のまとまりを足す（回ごとのまとまりは数えない）', () {
    final (a, t) = Today.kisoProgress({
      'sittings': [
        {'key': '2026-09-a2', 'total': 50, 'answered': 12},
      ],
      'chapters': [
        {'key': 'ch01', 'total': 14, 'answered': 5},
        {'key': 'ch02', 'total': 12, 'answered': 0},
      ],
    });
    expect((a, t), (5, 26));
  });

  group('四択の札', () {
    Widget host(Widget child, {bool still = false}) => MaterialApp(
          home: MediaQuery(data: MediaQueryData(disableAnimations: still), child: Scaffold(body: SingleChildScrollView(child: child))),
        );

    testWidgets('押すと番号を返し、まちがえたら正解の番号に丸・選んだ番号に「あなたの答え」', (tester) async {
      int? picked;
      const opts = ['あ', 'い', 'う', 'え'];
      await tester.pumpWidget(host(ChoiceOptions(key: const ValueKey('q1'), options: opts, onPick: (n) => picked = n)));
      await tester.tap(find.text('う'));
      expect(picked, 3);
      await tester.pumpWidget(host(const ChoiceOptions(key: ValueKey('q1'), options: opts, answer: 2, chose: 3, notes: ['', '適切。', '不適切。', ''])));
      await tester.pumpAndSettle();
      expect(find.text('正解'), findsOneWidget);
      expect(find.text('あなたの答え'), findsOneWidget);
      expect(find.text('適切。'), findsOneWidget);
      // 答えたあとは押せない
      picked = null;
      await tester.tap(find.text('あ'));
      expect(picked, isNull);
    });

    testWidgets('動きを減らす設定では、揺れも丸の描き始めも待たずにそのまま出す', (tester) async {
      const opts = ['あ', 'い', 'う', 'え'];
      await tester.pumpWidget(host(const ChoiceOptions(key: ValueKey('q'), options: opts), still: true));
      await tester.pumpWidget(host(const ChoiceOptions(key: ValueKey('q'), options: opts, answer: 1, chose: 1), still: true));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('正解・あなたの答え'), findsOneWidget);
    });
  });

  group('毎日の通知', () {
    final exam = DateTime(2027, 1, 24);
    test('今日はまだで時刻が先なら今日から。3日先までは毎日、そのあとは週1回。四択は1問1分半で数える', () {
      final r = DailyReminder.plan(now: DateTime(2026, 12, 7, 9), hour: 20, minute: 0, doneToday: false, size: 10, examDate: exam);
      expect(r.map((x) => x.at.day), [7, 8, 9, 10, 17, 24, 31, 7]);
      expect(r.first.title, '今日の10問、約15分です');
      expect(r.first.body, '試験まであと48日。');
    });

    test('試験の当日からあとは鳴らさない', () {
      final r = DailyReminder.plan(now: DateTime(2027, 1, 22, 9), hour: 20, minute: 0, doneToday: false, size: 10, examDate: exam);
      expect(r.map((x) => x.at.day), [22, 23]);
    });
  });

  testWidgets('ホーム: 試験までの日数と今日の10問。終えて戻ると花丸とレビュー依頼', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var wins = 0;
    ReviewPrompter.instance = _CountingPrompter(() => wins++);
    addTearDown(() => ReviewPrompter.instance = ReviewPrompter());
    final home = {'daysToExam': 48, 'examDate': '2027-01-24', 'chapters': _chapters};
    final a = await api(itemServer(home: home));
    final state = AppState(a)
      ..home = home
      ..items = {
        'chapters': [
          {'key': 'ch01', 'total': 33, 'answered': 10},
          {'key': 'ch02', 'total': 33, 'answered': 0},
          {'key': 'ch03', 'total': 34, 'answered': 0},
        ],
      };
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: buildTheme(), navigatorObservers: [todayRouteObserver], home: const Scaffold(body: SingleChildScrollView(child: TodaySection()))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('48'), findsOneWidget);
    expect(find.text('今日の10問'), findsOneWidget);
    expect(find.text('まちがえた3問を含みます'), findsOneWidget);
    expect(find.text('解き始める'), findsOneWidget);
    expect(find.text('10 / 100問'), findsOneWidget);

    // 解く画面で全部答えた（端末の記録を書き換えて、上に重ねた画面を閉じる）
    final d = (await TodaySession.stored('u1', jstDay()))!;
    for (final x in d.items) {
      d.results[x['id'] as String] = {'correct': true, 'choice': 2, 'answer': 2};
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
    expect(await Today.doneDays('u1'), [jstDay()]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('解く画面: 四択で答え、最後に「結果を見る」。正解の数え上げと続けた日の花丸、通知は1回だけ聞く', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reminder = _FakeReminder();
    DailyReminder.instance = reminder;
    addTearDown(() => DailyReminder.instance = DailyReminder());
    final answered = <String>[];
    final a = await api(itemServer(answered: answered));
    final day = jstDay();
    final yesterday = Today.ymd(DateTime.parse(day).subtract(const Duration(days: 1)));
    await Today.markDone('u1', yesterday);
    final items = [for (var i = 0; i < 3; i++) item('t$i')];
    final s = TodaySession(userId: 'u1', day: day, items: items);
    s.results['t0'] = {'correct': true, 'choice': 2, 'answer': 2};
    s.results['t1'] = {'correct': true, 'choice': 2, 'answer': 2};
    await s.save();
    await tester.pumpWidget(AppScope(
      state: AppState(a)..home = {'chapters': _chapters},
      child: MaterialApp(theme: buildTheme(), home: ItemSetScreen.today(today: s)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('今日の3問'), findsOneWidget);
    expect(find.text('3 / 3問'), findsOneWidget, reason: '答えていない問から開く');

    // まちがえると「なぜ「2」なの？」
    await tester.ensureVisible(find.text('選択肢3'));
    await tester.tap(find.text('選択肢3'));
    await tester.pumpAndSettle();
    expect(answered, ['t2']);
    expect(find.text('なぜ「2」なの？'), findsOneWidget);
    expect(find.text('ひっかけ'), findsOneWidget);
    expect((await TodaySession.stored('u1', day))!.complete, isTrue, reason: '答えは端末に残す');

    await tester.ensureVisible(find.text('結果を見る'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('結果を見る'));
    await tester.pumpAndSettle();
    expect(find.text('今日の3問 おわり'), findsOneWidget);
    expect(find.text('2'), findsOneWidget, reason: '正解の数え上げ');
    expect(find.text('2日つづいています'), findsOneWidget);
    expect(find.text('毎日この時間に知らせますか？'), findsOneWidget);
    await tester.tap(find.text('知らせる'));
    await tester.pumpAndSettle();
    expect(reminder.on, isTrue);
    expect(reminder.synced.last, isTrue, reason: '今日の分を終えたので今日は鳴らさない');
    expect(tester.takeException(), isNull);
  });

  testWidgets('初回: 試験日 → 1日の量 → 説明なしで四択の1問 → 花丸と試験までの日数', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final answered = <String>[];
    final home = {'daysToExam': 48, 'examDate': '2099-01-24', 'chapters': _chapters};
    final a = await api(itemServer(answered: answered, home: home));
    var done = false;
    await tester.pumpWidget(AppScope(
      state: AppState(a)..home = home,
      child: MaterialApp(theme: buildTheme(), home: OnboardingScreen(onDone: () => done = true)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2099年1月24日（土）'), findsOneWidget);
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5問'));
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('まずは1問。'), findsOneWidget);
    await tester.tap(find.text('選択肢2'));
    await tester.pumpAndSettle();
    expect(answered, hasLength(1));
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('正解です'), findsOneWidget);
    expect(find.text('残りの4問を解く'), findsOneWidget);
    expect((await TodaySession.stored('u1', jstDay()))!.items, hasLength(5));
    await tester.tap(find.text('あとで'));
    expect(done, isTrue);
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
  Future<void> sync({required bool doneToday, required int size, DateTime? examDate}) async => synced.add(doneToday);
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
