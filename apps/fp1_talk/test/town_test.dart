import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/daily_reminder.dart';
import 'package:fp1_talk/funnel.dart';
import 'package:fp1_talk/models/core.dart';
import 'package:fp1_talk/screens/home/town_invite.dart';
import 'package:fp1_talk/screens/settings_screen.dart';
import 'package:fp1_talk/screens/town/town_data.dart';
import 'package:fp1_talk/screens/town/town_home.dart';
import 'package:fp1_talk/screens/town/town_map.dart';
import 'package:fp1_talk/screens/town/town_onboarding.dart';
import 'package:fp1_talk/screens/town/town_talk.dart';
import 'package:fp1_talk/screens/town/town_theme.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:fp1_talk/today.dart';
import 'package:fp1_talk/ui_mode.dart';

http.StreamedResponse _json(Object data) => http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(data))), 200, headers: {'content-type': 'application/json'});

Map<String, dynamic> _q(String id, String ch) => {'id': id, 'chapterId': ch, 'topic': '教育資金の準備', 'statement': '児童手当は、高校生年代（18歳到達後最初の3月31日まで）の児童を養育する者に、所得制限なく支給される。', 'difficulty': 1};

/// 会話だけを持つ偽のサーバー。1回目からずっと、短い文と2択を返す
class _Server {
  final sent = <Map<String, dynamic>>[];
  int lit = 0;

  /// 呼ばれた道（順に）
  final paths = <String>[];
  Map<String, dynamic>? recall;
  int? failNext;
  bool failLearn = false;

  /// ホームの取り直しを失敗させる（通信が切れたとき）
  bool failHome = false;

  /// 次の返事を、終わりの合図（done）の前で切る
  bool cutNext = false;

  /// 言葉で答えた発言を、AI が採点して返す
  String? gradeMessage;

  /// 初めての人に出す最初の1問（ホームの study.opening）
  Map<String, dynamic>? opening;

  /// 本試験形式の問題がある章（空なら /items は読めない扱い）
  List<String> itemChapters = const [];

  Map<String, dynamic> chapter(String id, int order, int topics) => {
    'id': id,
    'order': order,
    'subject': 'life',
    'title': 'ライフプランニングと資金計画の基礎 $order',
    'short': '資金計画$order',
    'goal': '',
    'examWeight': '',
    'questionCount': 9,
    'figureCount': 0,
    'pointCount': 9,
    'topics': [
      for (var i = 0; i < topics; i++) {'key': 't$i', 'title': '教育資金の準備（奨学金と子育ての支援）$i', 'questionCount': 3, 'figureCount': 0, 'pointCount': 3},
    ],
  };

  Map<String, dynamic> get home => {
    'daysToExam': 291,
    'usedToday': 0,
    'capToday': 60,
    'subjects': [
      {
        'key': 'life',
        'name': 'ライフプランニングと資金計画',
        'examQuestions': 20,
        'summary': '',
        'chapterIds': ['ch01', 'ch02'],
      },
    ],
    'chapters': [chapter('ch01', 1, 7), chapter('ch02', 2, 5)],
    'resume': {'chapterId': 'ch01', 'order': 1, 'title': '資金計画'},
    'progress': {
      'seen': 1,
      'totalQuestions': 18,
      'chapters': [
        {
          'chapterId': 'ch01',
          'topics': [
            for (var i = 0; i < 7; i++) {'key': 't$i', 'title': '教育資金の準備（奨学金と子育ての支援）$i', 'points': 3, 'pointsLit': i == 0 ? lit : 0, 'pointsFading': 0},
          ],
        },
        {
          'chapterId': 'ch02',
          'topics': [
            for (var i = 0; i < 5; i++) {'key': 't$i', 'title': '35条書面$i', 'points': 3, 'pointsLit': 2, 'pointsFading': 2},
          ],
        },
      ],
    },
    'study': {'day': '2026-12-30', 'kind': 'daily', 'questions': [], 'recall': ?recall, 'opening': ?opening},
  };

  late final client = MockClient.streaming((req, body) async {
    final p = req.url.path;
    paths.add(p);
    if (p.endsWith('/home')) return failHome ? http.StreamedResponse(const Stream.empty(), 500) : _json(home);
    if (p.endsWith('/me')) return _json({'pro': false});
    if (p.endsWith('/settings')) return _json({'nickname': '', 'pace': 'standard'});
    if (p.endsWith('/items')) {
      return itemChapters.isEmpty
          ? http.StreamedResponse(const Stream.empty(), 404)
          : _json({
              'sets': [],
              'chapters': [
                for (final c in itemChapters) {'key': c, 'total': 12},
              ],
            });
    }
    if (p.endsWith('/review')) return _json({'bookmarked': []});
    if (p.endsWith('/figure-bookmarks')) return _json({'ids': []});
    if (p.contains('/learn/')) {
      if (failLearn) {
        failLearn = false;
        return http.StreamedResponse(const Stream.empty(), 500);
      }
      return _json({
        'chapter': {
          'id': p.split('/').last,
          'order': 1,
          'title': '資金計画',
          'topics': [
            {
              'key': 't0',
              'title': '定義',
              'points': [
                {
                  'id': 'p1',
                  'title': '児童手当',
                  'questionIds': ['q1'],
                },
              ],
            },
          ],
        },
        'messages': [],
        'neighbors': {},
        'glossary': [],
      });
    }
    if (p.endsWith('/chat')) {
      final b = jsonDecode(await body.bytesToString()) as Map<String, dynamic>;
      sent.add(b);
      if (failNext case final code?) {
        failNext = null;
        return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode({'error': 'user_cap', 'message': '今日はここまでです。'}))), code, headers: {'content-type': 'application/json'});
      }
      final a = b['answer'] as Map?;
      final events = [
        if (gradeMessage != null && b['message'] != null) {'type': 'graded', 'questionId': gradeMessage, 'answer': true, 'correct': true, 'explanation': '', 'reference': ''},
        if (a != null) {'type': 'graded', 'questionId': a['questionId'], 'answer': a['answer'], 'correct': a['answer'] == true, 'explanation': '自ら貸借は取引ではない。', 'reference': '2条2号'},
        {'type': 'text', 'delta': '児童手当は2024年10月から**所得制限**がなくなり、高校生年代まで支給されます。年収にかかわらず受け取れるのがポイントでした。返事${sent.length}'},
        {
          'type': 'choices',
          'question': '中学生の子を育てる年収2,000万円の家庭は、児童手当を？',
          'choices': ['もらえない', 'もらえる', 'わからない'],
        },
        if (!cutNext) {'type': 'done', 'messageId': 'm${sent.length}'},
      ];
      cutNext = false;
      return http.StreamedResponse(Stream.value(utf8.encode(events.map((e) => 'data: ${jsonEncode(e)}\n\n').join())), 200);
    }
    return http.StreamedResponse(const Stream.empty(), 404);
  });
}

final _opening = {
  'chapterId': 'ch01',
  'text': '前の聞き方',
  'ask': 'はじめまして、マドミミです。\n\n高校生の子を育てている、年収1,500万円の会社員がいます。==児童手当、もらえると思う？==',
  'askChoices': [
    {'label': 'もらえない', 'answer': false},
    {'label': 'もらえる', 'answer': true},
  ],
  'question': _q('q1', 'ch01'),
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'ps_token': 't', 'ps_user_id': 'u1'});
    Funnel.log = (name, {parameters}) async {};
    UiModeStore.mode.value = null;
    UiModeStore.off = false;
  });

  Future<AppState> pump(WidgetTester t, _Server s, Widget child, {Size size = const Size(390, 844), double scale = 1}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final state = AppState(ApiClient(baseUrl: 'http://test', client: s.client));
    await state.init();
    await t.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          key: UniqueKey(),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
            child: w!,
          ),
          home: child,
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    return state;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    for (var i = 0; i < 12; i++) {
      // ストリームの終わりは、テストの時計の外で届く
      if (i < 3) await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  group('どちらの画面で始まるか', () {
    test('初めての人は町、前からの人は元の画面。選んだあとは変わらない', () async {
      expect(await UiModeStore.decide(newcomer: false), UiMode.classic);
      expect(await UiModeStore.decide(newcomer: true), UiMode.classic, reason: '一度決めたら、判定が変わっても動かさない');
      await UiModeStore.set(UiMode.town, from: 'test');
      expect(await UiModeStore.decide(newcomer: false), UiMode.town);
      SharedPreferences.setMockInitialValues({});
      expect(await UiModeStore.decide(newcomer: true), UiMode.town);
    });

    test('記録を読めなかった回は仮に元の画面にするだけで、残さない（次に開いたときに決め直す）', () async {
      expect(await UiModeStore.decide(newcomer: false, keep: false), UiMode.classic);
      expect(await UiModeStore.decide(newcomer: true), UiMode.town, reason: '仮決めは保存されていない');
    });

    testWidgets('案内から切り替えられ、閉じたら出ない', (t) async {
      await UiModeStore.decide(newcomer: false);
      await pump(t, _Server(), const Scaffold(body: TownInvite()));
      await tap(t, find.byKey(const ValueKey('town_invite')));
      expect(UiModeStore.isTown, isTrue);
      expect(await UiModeStore.inviteClosed(), isTrue);
    });
  });

  testWidgets('最初の問いは「もらえる・もらえない」で答え、○×として送る', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening, onLeave: () {}));
    expect(find.text('○ 正しい'), findsNothing);
    await tap(t, find.text('もらえる'));
    expect(s.sent.single, {
      'chapterId': 'ch01',
      'style': 'short',
      'answer': {'questionId': 'q1', 'answer': true},
      'opening': true,
    });
    expect(find.text('正解'), findsOneWidget);
    // 硬い試験の文は畳んであり、押すと読める
    expect(find.textContaining('自己の所有する建物'), findsNothing);
    expect(find.text('試験の言い方で読む'), findsOneWidget);
    await tap(t, find.text('もらえない'));
    expect(s.sent.last, {'chapterId': 'ch01', 'style': 'short', 'message': 'もらえない'});
  });

  testWidgets('言葉で聞いたあとも、最初の問いに答えられる', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening, onLeave: () {}));
    await t.enterText(find.byType(TextField), '所得制限って？');
    await t.pump();
    await tap(t, find.byTooltip('送る'));
    expect(s.sent.single['opening'], isTrue);
    expect(find.text('もらえる'), findsOneWidget);
    expect(find.text('わからない'), findsOneWidget, reason: '最初から「わからない」も選べる');
    await tap(t, find.text('わからない'));
    expect(s.sent.last, {'chapterId': 'ch01', 'style': 'short', 'message': 'わからない', 'opening': true}, reason: '答えにはせず、先生に聞く');
  });

  testWidgets('前にまちがえた1問がほかの章なら、返事のあと「つぎへ」でいまの章に移る', (t) async {
    final s = _Server()..recall = {'chapterId': 'ch02', 'text': '前にまちがえた1問です。', 'question': _q('q9', 'ch02'), 'count': 1};
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', recall: s.recall));
    await tap(t, find.text('× 誤り'));
    expect(s.sent.single['chapterId'], 'ch02');
    expect(s.sent.single['recall'], 'q9');
    expect(find.text('答えは ○ です。'), findsOneWidget);
    expect(find.text('もらえない'), findsNothing);
    await tap(t, find.text('つぎへ'));
    expect(s.sent.last, {'chapterId': 'ch01', 'style': 'short', 'start': true});
  });

  testWidgets('6回答えると相談を終えられ、お礼のひと言と合格の目安と、あした聞くことが出る', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    await tap(t, find.text('もらえない')); // まちがい
    for (var i = 1; i < TownDay.goal; i++) {
      expect(find.byKey(const ValueKey('town_finish')), findsNothing);
      await tap(t, find.text('もらえる'));
    }
    s.lit = 1;
    await tap(t, find.byKey(const ValueKey('town_finish')));
    expect(find.text('きょうのクイズ おわり'), findsOneWidget);
    expect(find.text('「子育ての支援のいまの形が、見えてきました。」'), findsOneWidget);
    expect(find.textContaining('黄色は6割'), findsOneWidget);
    expect(find.text('きょうの記録'), findsOneWidget);
    expect(find.textContaining('1問ずつ聞き直します'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await tap(t, find.text('もう少し話す'));
    expect(find.text('もらえる'), findsOneWidget);
    expect(find.byKey(const ValueKey('town_finish')), findsNothing);
    // 開き直しても、その日の数は残る
    final d = await TownDay.load('u1', '2026-12-30', const {});
    expect((d.steps, d.wrong.single, d.closed), (6, 'q1', true));
    expect((await TownDay.load('u1', '2026-12-31', const {})).steps, 0);
  });

  testWidgets('終わりに記録を取り直せなかったら、数字が古いことを伝え、読み直すと入る', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    for (var i = 0; i < TownDay.goal; i++) {
      await tap(t, find.text('もらえる'));
    }
    s
      ..lit = 1
      ..failHome = true;
    await tap(t, find.byKey(const ValueKey('town_finish')));
    expect(find.text('きょうのクイズ おわり'), findsOneWidget);
    expect(find.byKey(const ValueKey('town_end_stale')), findsOneWidget);
    expect(find.byType(TopicRow), findsNothing, reason: 'きょうの分はまだ入っていない');
    s.failHome = false;
    await tap(t, find.text('読み直す'));
    expect(find.byKey(const ValueKey('town_end_stale')), findsNothing);
    expect(find.byType(TopicRow), findsWidgets);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('返事が途中で切れたら答えた数に入れず、送り直して1つだけ数える', (t) async {
    final s = _Server()..cutNext = true;
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    await tap(t, find.text('もらえる'));
    expect(find.text('返答を最後まで受け取れませんでした。'), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect((await TownDay.load('u1', '2026-12-30', const {})).steps, 0);
    await tap(t, find.text('もう一度送る'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect((await TownDay.load('u1', '2026-12-30', const {})).steps, 1);
  });

  testWidgets('答えではない頼み（わからない）は、送り直しても答えた数に入れない', (t) async {
    final s = _Server()..cutNext = true;
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    await tap(t, find.text('わからない'));
    await tap(t, find.text('もう一度送る'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(find.text('返答を最後まで受け取れませんでした。'), findsNothing);
    expect((await TownDay.load('u1', '2026-12-30', const {})).steps, 0);
  });

  testWidgets('6回答えたあと閉じて開き直すと、終わりのボタンに戻らず続きを話せる', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    for (var i = 0; i < TownDay.goal; i++) {
      await tap(t, find.text('もらえる'));
    }
    expect(find.byKey(const ValueKey('town_finish')), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await pump(t, s, const TownTalkScreen(chapterId: 'ch01'));
    expect(find.byKey(const ValueKey('town_finish')), findsNothing);
  });

  test('科目ごとの数は、足すと合計になる', () {
    const score = TownScore([(name: 'a', questions: 20, ratio: .19), (name: 'b', questions: 14, ratio: .19), (name: 'c', questions: 8, ratio: .2), (name: 'd', questions: 8, ratio: .11)]);
    expect(score.parts.fold(0, (n, v) => n + v), score.expected);
  });

  testWidgets('6回答えたあと終わりの画面を見ずに閉じても、終えた日になる', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    for (var i = 0; i < TownDay.goal; i++) {
      await tap(t, find.text('もらえる'));
    }
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(await Today.doneDays('u1'), contains('2026-12-30'));
    expect(await TownPlace.get('u1'), 'ch01');
  });

  testWidgets('最初の読み込みに失敗しても、再試行で前にまちがえた1問から始まる', (t) async {
    final s = _Server()
      ..failLearn = true
      ..recall = {'chapterId': 'ch02', 'text': '前にまちがえた1問です。', 'question': _q('q9', 'ch02'), 'count': 1};
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', recall: s.recall));
    await tap(t, find.text('再試行'));
    expect(s.sent, isEmpty, reason: '章の会話を始めない');
    await tap(t, find.text('○ 正しい'));
    expect(s.sent.single['recall'], 'q9');
    // 復習の章は、ホームの「いまの章」にしない
    expect(await TownPlace.get('u1'), isNull);
  });

  testWidgets('○×に言葉で答えて採点されたら、同じ問題をもう一度出さず、1つに数える', (t) async {
    final s = _Server()
      ..recall = {'chapterId': 'ch01', 'text': '前にまちがえた1問です。', 'question': _q('q9', 'ch01'), 'count': 1}
      ..gradeMessage = 'q9';
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', recall: s.recall));
    await t.enterText(find.byType(TextField), 'マルだと思う');
    await t.pump();
    await tap(t, find.byTooltip('送る'));
    expect(find.text('正解'), findsOneWidget);
    expect(find.text('○ 正しい'), findsNothing);
    expect((await TownDay.load('u1', '2026-12-30', const {})).steps, 1);
    // 採点が済んだら、次の送信に復習の印を付けない
    await tap(t, find.text('もらえない'));
    expect(s.sent.last.containsKey('recall'), isFalse);
  });

  testWidgets('最初の問いは、その章でだけ出す', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch02', opening: _opening));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('高校生の子を育てている'), findsNothing);
    expect(s.sent.single, {'chapterId': 'ch02', 'style': 'short', 'start': true});
  });

  test('サーバーが新しい画面を止めている間は全員が元の画面で、選んだ設定は消さない', () async {
    SharedPreferences.setMockInitialValues({'ui_mode': 'town'});
    expect(await UiModeStore.decide(newcomer: true, off: true), UiMode.classic);
    await UiModeStore.set(UiMode.town, from: 'settings');
    expect(UiModeStore.isTown, isFalse);
    expect(await UiModeStore.inviteClosed(), isTrue);
    expect(await UiModeStore.decide(newcomer: false), UiMode.town);
  });

  test('自分で画面を切り替えた人には、元のホームの案内をもう出さない', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await UiModeStore.decide(newcomer: true), UiMode.town);
    expect(await UiModeStore.inviteClosed(), isFalse);
    await UiModeStore.set(UiMode.classic, from: 'settings');
    expect(await UiModeStore.inviteClosed(), isTrue);
  });

  testWidgets('会話を閉じたあとに届いた答えも、ホームの「○問まで」に入る', (t) async {
    final s = _Server();
    final state = await pump(t, s, const TownHomeScreen());
    expect(find.textContaining('問まで'), findsNothing);
    final day = ((state.home?['study'] as Map?)?['day'] as String?) ?? '';
    await TownDay(day: day, steps: 5).save(state.api.userId!);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('${TownDay.goal}問のうち 5問まで'), findsOneWidget);
  });

  testWidgets('小さい画面で上限に当たっても、理由の文が見える所に出る', (t) async {
    final s = _Server();
    await pump(
      t,
      s,
      TownTalkScreen(chapterId: 'ch01', opening: _opening),
      size: const Size(320, 568),
    );
    s.failNext = 429;
    await t.enterText(find.byType(TextField), '児童手当とは？');
    await t.pump();
    await tap(t, find.byTooltip('送る'));
    await t.pump();
    final r = t.getRect(find.text('今日はここまでです。'));
    expect(r.top >= 0 && r.bottom <= 568, isTrue, reason: '画面の中にある: $r');
    expect(find.text('今日はここまでです。').hitTestable(), findsOneWidget);
  });

  testWidgets('上限で止まると、書いた文は消えず、先生は眠る', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    s.failNext = 429;
    await t.enterText(find.byType(TextField), '児童手当とは？');
    await t.pump();
    await tap(t, find.byTooltip('送る'));
    expect(find.text('今日はここまでです。'), findsOneWidget);
    expect(find.text('児童手当とは？'), findsOneWidget);
    expect(find.text('きょうはここまで'), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('SE', const Size(320, 568), 1.0),
    ('SE・文字 1.35 倍', const Size(320, 568), 1.35),
    ('17 Pro', const Size(402, 874), 1.0),
    ('17 Pro・文字 2 倍', const Size(402, 874), 2.0),
    ('iPad', const Size(1024, 1366), 1.0),
    ('SE 第3世代・いちばん大きい文字（3.1 倍）', const Size(375, 667), 3.1),
    ('SE・いちばん大きい文字（3.1 倍）', const Size(320, 568), 3.1),
  ]) {
    testWidgets('$name: ホーム・町・建物・会話がはみ出さない', (t) async {
      final s = _Server();
      await pump(t, s, const TownHomeScreen(), size: size, scale: scale);
      expect(find.byKey(const ValueKey('town_start')), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('town_more')));
      await tap(t, find.byKey(const ValueKey('more_map')).evaluate().isEmpty ? find.byType(ListTile).last : find.byType(ListTile).first);
      await pump(t, s, const TownMapScreen(), size: size, scale: scale);
      await tap(t, find.byKey(const ValueKey('building_ch01')));
      expect(find.byKey(const ValueKey('building_talk')), findsOneWidget);
      await pump(
        t,
        s,
        TownTalkScreen(key: UniqueKey(), chapterId: 'ch01', opening: _opening),
        size: size,
        scale: scale,
      );
      await tap(t, find.text('もらえる'));
      expect(t.takeException(), isNull);
    });
  }

  // 小さい画面・大きい文字で、まちがえたあとの会話と終わりの画面（通信の知らせ入り）まで通す。読み上げの名前と押す所の大きさも見る
  for (final (name, size, scale) in [('SE・文字 1.35 倍', const Size(320, 568), 1.35), ('17 Pro・文字 2 倍', const Size(402, 874), 2.0), ('SE 第3世代・いちばん大きい文字（3.1 倍）', const Size(375, 667), 3.1)]) {
    testWidgets('$name: まちがえたあとの会話と終わりの画面がはみ出さず、押す所に名前と大きさがある', (t) async {
      final handle = t.ensureSemantics();
      final s = _Server();
      await pump(t, s, const TownHomeScreen(), size: size, scale: scale);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await pump(
        t,
        s,
        TownTalkScreen(key: UniqueKey(), chapterId: 'ch01', opening: _opening),
        size: size,
        scale: scale,
      );
      await tap(t, find.text('もらえない')); // まちがい
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      for (var i = 1; i < TownDay.goal; i++) {
        await tap(t, find.text('もらえる'));
      }
      s
        ..lit = 1
        ..failHome = true;
      await tap(t, find.byKey(const ValueKey('town_finish')));
      expect(find.byKey(const ValueKey('town_end_stale')), findsOneWidget);
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await t.pump(const Duration(seconds: 4));
      handle.dispose();
    });
  }

  testWidgets('設定の「ホームの画面」の切り替えは、小さい画面のいちばん大きい文字でも右にはみ出さない', (t) async {
    final s = _Server();
    await pump(t, s, const SettingsScreen(), size: const Size(320, 568), scale: 3.1);
    expect(find.text('短い会話'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('読み込みの失敗の知らせは、小さい画面のいちばん大きい文字でもはみ出さない', (t) async {
    final s = _Server()..failLearn = true;
    await pump(
      t,
      s,
      TownTalkScreen(key: UniqueKey(), chapterId: 'ch01', opening: _opening),
      size: const Size(320, 568),
      scale: 3.1,
    );
    expect(find.text('再試行'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('答えられる見込み: 復習の時期が来た論点と、当てずっぽうの分は入れない', () {
    final s = _Server()..lit = 3;
    final town = TownBuilding.listFrom(s.home);
    final score = TownScore.from([
      const Subject(key: 'life', name: 'ライフプランニングと資金計画', examQuestions: 20, summary: '', chapterIds: ['ch01', 'ch02']),
    ], town);
    // ch01: 21論点のうち3、ch02: 15論点のうち10が灯り10が復習の時期 → 確かなのは 3/36
    expect(score.total, 20);
    expect(score.expected, (20 * 3 / 36).floor());
    expect(town.first.doneCount, 1);
  });

  // ---- FP1級だけの確かめ ----
  test('章ごとのお題は29章すべてにあり、第1章は最初の1問と同じ場面', () {
    for (var i = 1; i <= 29; i++) {
      final c = TownClient.of('ch${i.toString().padLeft(2, '0')}', '章$i');
      expect(c.who.contains('で困っている人'), isFalse, reason: '第$i章のお題が無い');
      expect(c.ask.endsWith('？'), isTrue, reason: '第$i章は問いかけの形にする');
      for (final w in ['免許', '宅建']) {
        expect('${c.who}${c.ask}${c.thanks}'.contains(w), isFalse, reason: '第$i章に宅建アプリの言葉が残っている');
      }
    }
    expect(TownClient.of('ch01', '').ask, contains('児童手当'));
    expect(TownClient.of('ch30', '新しい章').who, '新しい章で困っている人');
  });

  test('合格の基準の印は6割。基礎編50問なら30問', () {
    expect(PassBar.line(50), 30);
    expect(PassBar.line(8), 5);
  });

  testWidgets('目安のカードは基礎編だけの数だと書き、宅建の合格点の幅は出さない', (t) async {
    final s = _Server();
    await pump(t, s, const TownHomeScreen());
    expect(find.text('pAIrOf FP1級'), findsOneWidget);
    expect(find.text('黄色は6割（12問）から。合否は応用編との合計で決まります'), findsOneWidget, reason: '見本の科目は20問なので、6割は12問');
    expect(find.textContaining('基礎編（四答択一50問）について'), findsOneWidget);
    for (final w in ['31', '38', '宅建', '免許']) {
      expect(find.textContaining(w), findsNothing, reason: '宅建アプリの言葉「$w」が残っている');
    }
    await tap(t, find.byKey(const ValueKey('town_score')));
    expect(find.textContaining('200点満点で120点以上'), findsOneWidget);
    expect(find.textContaining('応用編の計算は入っていません'), findsOneWidget);
  });

  testWidgets('ほかの学び方には、四答択一の今日の分・本試験形式・模擬試験が並ぶ', (t) async {
    final s = _Server();
    await pump(t, s, const TownHomeScreen());
    await tap(t, find.byKey(const ValueKey('town_more')));
    for (final k in ['today', 'items', 'mock', 'analysis', 'map', 'classic']) {
      expect(find.byKey(ValueKey('more_$k')), findsOneWidget);
    }
    expect(find.text('本試験形式（四答択一）をまとめて解く'), findsOneWidget);
    expect(find.text('基礎編・応用編 各150分（Pro の機能）'), findsOneWidget);
    expect(find.textContaining('○×だけ'), findsNothing);
    expect(find.textContaining('1回無料'), findsNothing);
  });

  testWidgets('章のシートの「本試験形式で解く」は、問題がある章にだけ出す', (t) async {
    final s = _Server()..itemChapters = ['ch01'];
    await pump(t, s, const TownMapScreen());
    await tap(t, find.byKey(const ValueKey('building_ch01')));
    expect(find.text('本試験形式で解く'), findsOneWidget);
    expect(find.text('過去問を解く'), findsNothing);
    await pump(t, s, const TownMapScreen());
    await tap(t, find.byKey(const ValueKey('building_ch02')));
    expect(find.byKey(const ValueKey('building_talk')), findsOneWidget);
    expect(find.text('本試験形式で解く'), findsNothing);
  });

  testWidgets('新しい画面の初回は、先生の1問 → 試験日 → ホーム。1日の量は聞かない', (t) async {
    final s = _Server()..opening = _opening;
    UiModeStore.mode.value = UiMode.town;
    await pump(t, s, TownOnboarding(onDone: () {}));
    expect(find.text('もらえる'), findsOneWidget);
    expect(find.text('もらえない'), findsOneWidget);
    await tap(t, find.text('もらえる'));
    expect(s.sent.last['opening'], true);
    expect(s.sent.last['answer'], {'questionId': 'q1', 'answer': true});
  });

  for (final (name, size, scale) in [('17 Pro・標準', const Size(402, 874), 1.0), ('SE・いちばん大きい文字（3.1 倍）', const Size(320, 568), 3.1)]) {
    testWidgets('$name: 初回の試験日の画面がはみ出さず、「ホームへ」で終わる', (t) async {
      final s = _Server();
      var done = 0;
      await pump(
        t,
        s,
        TownOnboarding(onDone: () => done++, startAtDate: true),
        size: size,
        scale: scale,
      );
      expect(find.text('試験日は\nいつですか'), findsOneWidget);
      expect(find.text('1日に\nどれくらい？'), findsNothing);
      // 小さい画面の大きい文字では下に隠れるので、送って届くことを確かめる
      await t.scrollUntilVisible(find.text('まだ決めていない'), 80, scrollable: find.byType(Scrollable).first);
      await tap(t, find.text('まだ決めていない'));
      await tap(t, find.byKey(const ValueKey('onboarding_next')));
      expect(done, 1);
      expect(t.takeException(), isNull);
    });
  }

  test('通知: 町の画面では、まちがえた問題があるときだけ翌日にそれを言う', () {
    final now = DateTime(2026, 12, 30, 21);
    List<Reminder> p({bool recall = false}) => DailyReminder.plan(now: now, hour: 20, minute: 0, doneToday: true, size: 10, town: true, recall: recall);
    expect(p(recall: true).first.title, 'もう1回だけ、聞かせてください');
    expect(p(recall: true)[1].title, 'きょうのクイズ、6問です');
    expect(p().first.title, 'きょうのクイズ、6問です');
  });

  test('通知: きょうまちがえた分は、きょうの通知では言わず、あしたの通知で言う', () {
    // 朝に開いて、まだ終えていない日
    final r = DailyReminder.plan(now: DateTime(2026, 12, 30, 9), hour: 20, minute: 0, doneToday: false, size: 10, town: true, recallTomorrow: true);
    expect(r[0].at.day, 30);
    expect(r[0].title, 'きょうのクイズ、6問です', reason: '聞き直すのは次の日から');
    expect(r[1].at.day, 31);
    expect(r[1].title, 'もう1回だけ、聞かせてください');
    expect(r[2].title, 'きょうのクイズ、6問です');
  });

  test('今日の N 問のお祝いは、その日に1回だけ。きょうのクイズで先に花丸が付いていても出せる', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await Today.markDone('u1', '2026-12-30'), isTrue, reason: 'きょうのクイズを終えた');
    expect(await Today.markDone('u1', '2026-12-30'), isFalse);
    expect(await Today.markCheered('u1', '2026-12-30'), isTrue, reason: '今日の N 問を終えた最初の1回');
    expect(await Today.markCheered('u1', '2026-12-30'), isFalse);
    expect(await Today.markCheered('u1', '2026-12-31'), isTrue);
  });

  test('会話のあとの取り直しは、自分とホームだけ（本試験形式の一覧は読み直さない）', () async {
    final s = _Server()..itemChapters = ['ch01'];
    final state = AppState(ApiClient(baseUrl: 'http://test', client: s.client));
    await state.init();
    final before = s.paths.where((p) => p.contains('/items')).length;
    expect(before, greaterThan(0));
    final all = s.paths.length;
    expect(await state.refreshQuietly(light: true), isTrue);
    expect(s.paths.where((p) => p.contains('/items')).length, before);
    expect(s.paths.length - all, 2);
  });
}
