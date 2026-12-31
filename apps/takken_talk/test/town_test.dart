import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/daily_reminder.dart';
import 'package:takken_talk/funnel.dart';
import 'package:takken_talk/models/core.dart';
import 'package:takken_talk/screens/home/town_invite.dart';
import 'package:takken_talk/screens/settings_screen.dart';
import 'package:takken_talk/screens/town/town_data.dart';
import 'package:takken_talk/screens/town/town_home.dart';
import 'package:takken_talk/screens/town/town_map.dart';
import 'package:takken_talk/screens/town/town_talk.dart';
import 'package:takken_talk/screens/town/town_theme.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/today.dart';
import 'package:takken_talk/ui_mode.dart';

http.StreamedResponse _json(Object data) => http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(data))), 200, headers: {'content-type': 'application/json'});

Map<String, dynamic> _q(String id, String ch) => {'id': id, 'chapterId': ch, 'topic': '定義', 'statement': '自己の所有する建物を自ら賃貸する行為を業として行う場合、宅地建物取引業の免許を受ける必要はない。', 'difficulty': 1};

/// 会話だけを持つ偽のサーバー。1回目からずっと、短い文と2択を返す
class _Server {
  final sent = <Map<String, dynamic>>[];
  int lit = 0;
  Map<String, dynamic>? recall;
  int? failNext;
  bool failLearn = false;

  /// ホームの取り直しを失敗させる（通信が切れたとき）
  bool failHome = false;

  /// 次の返事を、終わりの合図（done）の前で切る
  bool cutNext = false;

  /// 言葉で答えた発言を、AI が採点して返す
  String? gradeMessage;

  Map<String, dynamic> chapter(String id, int order, int topics) => {
    'id': id,
    'order': order,
    'subject': 'gyo',
    'title': '宅建業の免許と宅建士 $order',
    'short': '免許と宅建士$order',
    'goal': '',
    'examWeight': '',
    'questionCount': 9,
    'figureCount': 0,
    'pointCount': 9,
    'topics': [
      for (var i = 0; i < topics; i++) {'key': 't$i', 'title': '宅建業とは何か（定義と免許が要らない人）$i', 'questionCount': 3, 'figureCount': 0, 'pointCount': 3},
    ],
  };

  Map<String, dynamic> get home => {
    'daysToExam': 291,
    'usedToday': 0,
    'capToday': 60,
    'subjects': [
      {
        'key': 'gyo',
        'name': '宅建業法',
        'examQuestions': 20,
        'summary': '',
        'chapterIds': ['ch01', 'ch02'],
      },
    ],
    'chapters': [chapter('ch01', 1, 7), chapter('ch02', 2, 5)],
    'resume': {'chapterId': 'ch01', 'order': 1, 'title': '免許'},
    'progress': {
      'seen': 1,
      'totalQuestions': 18,
      'chapters': [
        {
          'chapterId': 'ch01',
          'topics': [
            for (var i = 0; i < 7; i++) {'key': 't$i', 'title': '宅建業とは何か（定義と免許が要らない人）$i', 'points': 3, 'pointsLit': i == 0 ? lit : 0, 'pointsFading': 0},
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
    'study': {'day': '2026-12-30', 'kind': 'daily', 'questions': [], 'recall': ?recall},
  };

  late final client = MockClient.streaming((req, body) async {
    final p = req.url.path;
    if (p.endsWith('/home')) return failHome ? http.StreamedResponse(const Stream.empty(), 500) : _json(home);
    if (p.endsWith('/me')) return _json({'pro': false});
    if (p.endsWith('/settings')) return _json({'nickname': '', 'pace': 'standard'});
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
          'title': '免許',
          'topics': [
            {
              'key': 't0',
              'title': '定義',
              'points': [
                {
                  'id': 'p1',
                  'title': '業とは',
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
        {'type': 'text', 'delta': '自分の部屋を自分で貸すのは**取引**にあたらないので、何室持っていても免許は不要です。貸すのが自分の物件かどうかがポイントでした。返事${sent.length}'},
        {
          'type': 'choices',
          'question': '大家さんに頼まれ、借り手を探して紹介する仕事をくり返すなら、免許は？',
          'choices': ['いる', 'いらない', 'わからない'],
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
  'ask': 'はじめまして、マドミミです。\n\nアパートを10室持っていて、知らない人に次々と貸します。==不動産屋さんの免許、いると思う？==',
  'askChoices': [
    {'label': 'いる', 'answer': false},
    {'label': 'いらない', 'answer': true},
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

    testWidgets('案内から切り替えられ、閉じたら出ない', (t) async {
      await UiModeStore.decide(newcomer: false);
      await pump(t, _Server(), const Scaffold(body: TownInvite()));
      await tap(t, find.byKey(const ValueKey('town_invite')));
      expect(UiModeStore.isTown, isTrue);
      expect(await UiModeStore.inviteClosed(), isTrue);
    });
  });

  testWidgets('最初の問いは「いる・いらない」で答え、○×として送る', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening, onLeave: () {}));
    expect(find.text('○ 正しい'), findsNothing);
    await tap(t, find.text('いらない'));
    expect(s.sent.single, {
      'chapterId': 'ch01',
      'style': 'short',
      'answer': {'questionId': 'q1', 'answer': true},
      'opening': true,
    });
    expect(find.text('正解'), findsOneWidget);
    // 硬い試験の文は畳んであり、押すと読める
    expect(find.textContaining('自己の所有する建物'), findsNothing);
    expect(find.text('本試験ではどう聞かれる？'), findsOneWidget);
    await tap(t, find.text('いる'));
    expect(s.sent.last, {'chapterId': 'ch01', 'style': 'short', 'message': 'いる'});
  });

  testWidgets('言葉で聞いたあとも、最初の問いに答えられる', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening, onLeave: () {}));
    await t.enterText(find.byType(TextField), '何の免許？');
    await t.pump();
    await tap(t, find.byTooltip('送る'));
    expect(s.sent.single['opening'], isTrue);
    expect(find.text('いらない'), findsOneWidget);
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
    expect(find.text('いる'), findsNothing);
    await tap(t, find.text('つぎへ'));
    expect(s.sent.last, {'chapterId': 'ch01', 'style': 'short', 'start': true});
  });

  testWidgets('6回答えると相談を終えられ、お礼のひと言と合格の目安と、あした聞くことが出る', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch01', opening: _opening));
    await tap(t, find.text('いる')); // まちがい
    for (var i = 1; i < TownDay.goal; i++) {
      expect(find.byKey(const ValueKey('town_finish')), findsNothing);
      await tap(t, find.text('いらない'));
    }
    s.lit = 1;
    await tap(t, find.byKey(const ValueKey('town_finish')));
    expect(find.text('きょうのクイズ おわり'), findsOneWidget);
    expect(find.text('「どこから免許がいるのか、線が見えてきました。」'), findsOneWidget);
    expect(find.textContaining('合格点'), findsOneWidget);
    expect(find.text('きょうの記録'), findsOneWidget);
    expect(find.textContaining('1問ずつ聞き直します'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await tap(t, find.text('もう少し話す'));
    expect(find.text('いらない'), findsOneWidget);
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
      await tap(t, find.text('いらない'));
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
    await tap(t, find.text('いらない'));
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
      await tap(t, find.text('いらない'));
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
      await tap(t, find.text('いらない'));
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
    await tap(t, find.text('いる'));
    expect(s.sent.last.containsKey('recall'), isFalse);
  });

  testWidgets('最初の問いは、その章でだけ出す', (t) async {
    final s = _Server();
    await pump(t, s, TownTalkScreen(chapterId: 'ch02', opening: _opening));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('アパートを10室'), findsNothing);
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
    await t.enterText(find.byType(TextField), '業とは？');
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
    await t.enterText(find.byType(TextField), '業とは？');
    await t.pump();
    await tap(t, find.byTooltip('送る'));
    expect(find.text('今日はここまでです。'), findsOneWidget);
    expect(find.text('業とは？'), findsOneWidget);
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
      await tap(t, find.text('いらない'));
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
      await tap(t, find.text('いる')); // まちがい
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      for (var i = 1; i < TownDay.goal; i++) {
        await tap(t, find.text('いらない'));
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
      const Subject(key: 'gyo', name: '宅建業法', examQuestions: 20, summary: '', chapterIds: ['ch01', 'ch02']),
    ], town);
    // ch01: 21論点のうち3、ch02: 15論点のうち10が灯り10が復習の時期 → 確かなのは 3/36
    expect(score.total, 20);
    expect(score.expected, (20 * 3 / 36).floor());
    expect(town.first.doneCount, 1);
  });

  test('通知: 町の画面では、まちがえた問題があるときだけ翌日にそれを言う', () {
    final now = DateTime(2026, 12, 30, 21);
    List<Reminder> p({bool recall = false}) => DailyReminder.plan(now: now, hour: 20, minute: 0, doneToday: true, size: 10, town: true, recall: recall);
    expect(p(recall: true).first.title, 'もう1回だけ、聞かせてください');
    expect(p(recall: true)[1].title, 'きょうのクイズ、6問です');
    expect(p().first.title, 'きょうのクイズ、6問です');
  });
}
