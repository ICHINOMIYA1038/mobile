// 操作性の確かめ。初めて入れた人になって、利用者の仕事を 1 つずつ通しで触り、1 操作ごとに画面を撮る。
// 「SHOT 名前」が出たところで xcrun simctl io screenshot する（tool/usability_shots.sh）。押した回数は「TAPS 仕事 回数」で出す。
// 本番には向けない: 手元のサイト（pairof-shikaku の pnpm dev。store_shots_test.dart の先頭と同じ起動のしかた）で、毎回新しい匿名の学習者を作る。
// 「なぜ？」は本物の AI で返答が流れてくる途中を何度も読み、`**` などの記号が画面に出ていないかを「MARK」で出す。
// 購入は押さない。Pro の画面の価格・7 日の体験は、商品の読み込みを差し替えて出す。
// 通知の許可は、許可の画面を出さずに「断られた」扱いにする（システムの画面はテストから押せないため）。
// 無料の範囲を超えたときは、AI に聞く・ホームの回数を、通信の途中で「上限」に差し替えて出す。
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/ads/ad_service.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/config.dart';
import 'package:takken_talk/daily_reminder.dart';
import 'package:takken_talk/main.dart';
import 'package:takken_talk/purchase_service.dart';
import 'package:takken_talk/state/app_state.dart';

/// 動かす仕事。空なら全部（--dart-define=JOBS=first,mock のように絞る）
const _jobs = String.fromEnvironment('JOBS');
bool _run(String job) => _jobs.isEmpty || _jobs.split(',').contains(job);

/// 撮る名前の頭（端末の条件）
const _tag = String.fromEnvironment('TAG', defaultValue: 'pro_base');

var _taps = 0;

/// 通信の途中で差し替える（上限の表示を出すため）
class _Gate extends http.BaseClient {
  _Gate(this._inner);
  final http.Client _inner;
  static bool capChat = false;
  static bool capHome = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (capChat && (path.endsWith('/explain') || path.endsWith('/chat')) && request.method == 'POST') {
      final body = utf8.encode(jsonEncode({'error': 'user_cap', 'message': '今日 AI に聞ける回数を使い切りました。明日の0時にまた聞けます。'}));
      return http.StreamedResponse(Stream.value(body), 429, headers: {'content-type': 'application/json'});
    }
    final res = await _inner.send(request);
    if (capHome && path.endsWith('/home') && res.statusCode == 200) {
      final j = jsonDecode(utf8.decode(await res.stream.toBytes())) as Map<String, dynamic>;
      j['usedToday'] = j['capToday'] ?? 40;
      return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(j))), 200, headers: res.headers);
    }
    return res;
  }
}

/// 通知の許可を断った人
class _DeniedReminder extends DailyReminder {
  @override
  Future<bool> requestPermission() async => false;
}

Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

/// 画面に出ている字の中から、Markdown の記号が残ったものを探す
final _markRe = RegExp(r'\*\*|＊＊|^\s*#{1,6}\s|==|＝＝|```|^\s*[-*]\s', multiLine: true);
final _seenMarks = <String>{};
void _scanMarks(String where) {
  for (final e in find.byType(RichText).evaluate()) {
    final t = (e.widget as RichText).text.toPlainText();
    final m = _markRe.firstMatch(t);
    if (m == null) continue;
    final s = t.substring((m.start - 20).clamp(0, t.length), (m.end + 20).clamp(0, t.length)).replaceAll('\n', '⏎');
    if (_seenMarks.add('$where|$s')) debugPrint('MARK $_tag $where 「$s」');
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await _wait(tester, 0.8);
  _scanMarks(name);
  debugPrint('SHOT ${_tag}_$name');
  await _wait(tester, 1.4);
}

Future<void> _tap(WidgetTester tester, Finder finder, {double after = 0.9}) async {
  await tester.ensureVisible(finder.first);
  await _wait(tester, 0.2);
  await tester.tap(finder.first, warnIfMissed: false);
  _taps++;
  await _wait(tester, after);
}

Future<bool> _waitFor(WidgetTester tester, Finder f, [double seconds = 20]) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    if (f.evaluate().isNotEmpty) return true;
    await _wait(tester, 0.1);
  }
  return f.evaluate().isNotEmpty;
}

/// 画面の字を出す（テストが止まったときに、何が出ていたかを見る）
void _dump(String where) {
  final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '').where((t) => t.isNotEmpty).take(40).join(' | ');
  debugPrint('DUMP $_tag $where: $texts');
}

/// 1 つ前の画面へ（戻るボタンがあれば押す。下から出た画面は閉じる）
Future<void> _back(WidgetTester tester) async {
  final b = find.byType(BackButton);
  if (b.evaluate().isNotEmpty) {
    await _tap(tester, b);
  } else {
    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    _taps++;
    await _wait(tester, 1);
  }
}

/// 解説の下の「次の問題」まで送って押す（一覧は画面の外を作らないので、送ってから探す）
Future<bool> _tapNext(WidgetTester tester) async {
  try {
    await tester.scrollUntilVisible(_nextQ, 300, scrollable: find.byType(Scrollable).first, maxScrolls: 30);
  } catch (_) {
    return false;
  }
  await _tap(tester, _nextQ, after: 1.5);
  return true;
}

void _count(String job) => debugPrint('TAPS $_tag $job $_taps');

Finder get _ox => find.text('○ 正しい', findRichText: true);
Finder get _nextQ => find.textContaining(RegExp('^(次の問題|今回の結果を見る)\$'));

Future<AppState> _start(WidgetTester tester, {bool onboarded = false, Future<void> Function(ApiClient api)? before}) async {
  expect(AppConfig.apiBase, startsWith('http://localhost'), reason: '本番に記録しない');
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  if (onboarded) await prefs.setBool('onboarding_done', true);
  _Gate.capChat = false;
  _Gate.capHome = false;
  PurchaseService.offeringsForTest = null;
  PurchaseService.introEligibleForTest = null;
  // 撮影中に全画面広告を出さない（音が鳴る広告があるため）。バナーはそのまま
  AdService.instance.policy.launchedAt = DateTime.now().add(const Duration(days: 1));
  DailyReminder.instance = _DeniedReminder();
  final api = ApiClient(client: _Gate(http.Client()));
  await api.ensureUser();
  if (before != null) await before(api);
  final state = AppState(api);
  _taps = 0;
  await tester.pumpWidget(AppScope(state: state, child: const App()));
  await state.init();
  await _wait(tester, 3);
  return state;
}

Package _package({IntroductoryPrice? intro}) =>
    Package(r'$rc_monthly', PackageType.monthly, StoreProduct(AppConfig.proProductId, '', 'Pro', 3000, '¥3,000', 'JPY', introductoryPrice: intro), const PresentedOfferingContext('default', null, null));

/// 今日の分を、まちがえるまで○で解き進める。まちがえたら止まる（true）
Future<bool> _answerUntilWrong(WidgetTester tester, String job, {int max = 10}) async {
  for (var i = 0; i < max; i++) {
    if (!await _waitFor(tester, _ox)) return false;
    await _tap(tester, _ox, after: 2.5);
    if (find.byKey(const ValueKey('ask_why')).evaluate().isNotEmpty) return true;
    if (!await _tapNext(tester)) return false;
  }
  return false;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    PurchaseService.offeringsForTest = null;
    PurchaseService.introEligibleForTest = null;
  });

  // 仕事 1: 初めて入れて試験日を決め、今日の 10 問を解く（まちがえて段の解説 → なぜ？ → 花丸 → 通知を断る）
  if (_run('first')) {
    testWidgets('first', (tester) async {
      await _start(tester);
      await _shot(tester, 'j1_01_date');
      await _tap(tester, find.text('ほかの日を選ぶ'));
      await _shot(tester, 'j1_02_picker');
      await _tap(tester, find.text('この日にする'));
      await _tap(tester, find.text('次へ'));
      await _shot(tester, 'j1_03_size');
      await _tap(tester, find.text('次へ'));
      expect(await _waitFor(tester, _ox), isTrue);
      await _shot(tester, 'j1_04_firstq');
      await _tap(tester, _ox, after: 2.5);
      await _shot(tester, 'j1_05_firstgraded');
      await _tap(tester, find.text('次へ'), after: 2);
      await _shot(tester, 'j1_06_hanamaru');
      await _tap(tester, find.textContaining('残りの'), after: 2);
      await _shot(tester, 'j1_07_q2');
      final wrong = await _answerUntilWrong(tester, 'first');
      debugPrint('INFO $_tag wrong=$wrong');
      if (wrong) {
        final why = find.byKey(const ValueKey('ask_why'));
        await tester.ensureVisible(why);
        await _wait(tester, 0.5);
        await _shot(tester, 'j1_08_redpen');
        // 段の解説（上から順に）
        Scrollable.ensureVisible(tester.element(why), alignment: 0.9);
        await _wait(tester, 0.6);
        await _shot(tester, 'j1_09_steps');
        await _tap(tester, why, after: 0.3);
        // 返答が流れてくる途中を何度も読む（記号が見えないか）
        for (var i = 0; i < 120; i++) {
          await _wait(tester, 0.25);
          _scanMarks('j1_stream');
          if (i == 6) debugPrint('SHOT ${_tag}_j1_10_streaming');
          if (i > 12 && find.text('AI が考えています…').evaluate().isEmpty && find.byType(ActionChip).evaluate().isNotEmpty) break;
        }
        await _shot(tester, 'j1_11_why');
        await _tap(tester, find.text('問題に戻る'));
        await _shot(tester, 'j1_12_back');
        await _tapNext(tester);
      }
      // 残りを解く
      for (var i = 0; i < 24; i++) {
        if (find.text('ホームに戻る').evaluate().isNotEmpty || find.text('知らせる').evaluate().isNotEmpty) break;
        await _waitFor(tester, find.textContaining(RegExp(r'正しい|次の問題|今回の結果を見る|ホームに戻る|知らせる'), findRichText: true), 10);
        if (_ox.evaluate().isNotEmpty) {
          await _tap(tester, _ox, after: 2.5);
        } else {
          await _tapNext(tester);
        }
      }
      _dump('j1_after_loop');
      // 通知を聞くシート（今日の分を初めて終えた直後）
      await _wait(tester, 2);
      await _shot(tester, 'j1_13_reminder');
      if (find.text('知らせる').evaluate().isNotEmpty) {
        await _tap(tester, find.text('知らせる'), after: 1.2);
        await _shot(tester, 'j1_14_denied');
      }
      await _shot(tester, 'j1_15_summary');
      await _tap(tester, find.text('ホームに戻る'), after: 3);
      await _shot(tester, 'j1_16_home_done');
      _count('first');
      // 断ったあとの設定の画面
      await _tap(tester, find.text('設定'), after: 2);
      await tester.scrollUntilVisible(find.text('毎日の通知'), 200, scrollable: find.byType(Scrollable).first);
      await _wait(tester, 0.6);
      await _shot(tester, 'j1_17_settings_notify');
      final sw = find.byType(Switch);
      if (sw.evaluate().isNotEmpty) {
        await _tap(tester, sw, after: 1.2);
        await _shot(tester, 'j1_18_settings_denied');
      }
    });
  }

  // 仕事 2: 4 択模試を 1 回（途中でやめる → 再開 → 時間切れ → 採点）
  if (_run('mock')) {
    testWidgets('mock', (tester) async {
      final state = await _start(tester, onboarded: true);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('home_mock')), 300, scrollable: find.byType(Scrollable).first);
      await _wait(tester, 0.5);
      await _shot(tester, 'j2_01_home_tools');
      await _tap(tester, find.byKey(const ValueKey('home_mock')), after: 2);
      await _shot(tester, 'j2_02_intro');
      await _tap(tester, find.byKey(const ValueKey('mock_start')), after: 3);
      expect(await _waitFor(tester, find.byKey(const ValueKey('mock_opt_1'))), isTrue);
      await _shot(tester, 'j2_03_q1');
      for (var i = 0; i < 3; i++) {
        await _tap(tester, find.byKey(ValueKey('mock_opt_${i % 4 + 1}')), after: 1);
      }
      await _tap(tester, find.byKey(const ValueKey('mock_flag')), after: 0.6);
      await _shot(tester, 'j2_04_q4_flag');
      await _tap(tester, find.byKey(const ValueKey('mock_sheet')), after: 1);
      await _shot(tester, 'j2_05_sheet');
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      await tester.tapAt(const Offset(20, 80));
      await _wait(tester, 0.8);
      if (find.text('答えを出す').evaluate().length > 1) nav.pop();
      await _wait(tester, 0.6);
      await _tap(tester, find.byTooltip('中断する'), after: 0.8);
      await _shot(tester, 'j2_06_quit_dialog');
      await _tap(tester, find.byKey(const ValueKey('mock_quit_ok')), after: 2);
      await _shot(tester, 'j2_07_intro_draft');
      await _tap(tester, find.byKey(const ValueKey('mock_resume')), after: 2);
      await _shot(tester, 'j2_08_resumed');
      await _tap(tester, find.byKey(const ValueKey('mock_opt_2')), after: 1);
      await _tap(tester, find.byTooltip('中断する'), after: 0.8);
      await _tap(tester, find.byKey(const ValueKey('mock_quit_ok')), after: 1.5);
      _count('mock_resume');
      // 2 時間と少し過ぎたことにする（端末の解きかけの始めた時刻を戻す）
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString('mock4_draft')!) as Map<String, dynamic>;
      raw['startedAtMs'] = DateTime.now().subtract(const Duration(hours: 2, minutes: 5)).millisecondsSinceEpoch;
      await prefs.setString('mock4_draft', jsonEncode(raw));
      nav.pop();
      await _wait(tester, 1.5);
      _taps = 0;
      await _tap(tester, find.byKey(const ValueKey('home_mock')), after: 2.5);
      await _shot(tester, 'j2_09_intro_timeup');
      await _tap(tester, find.byKey(const ValueKey('mock_resume')), after: 6);
      await _waitFor(tester, find.textContaining('点'), 30);
      await _wait(tester, 3);
      await _shot(tester, 'j2_10_result');
      tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(900);
      await _wait(tester, 1);
      await _shot(tester, 'j2_11_result_more');
      _count('mock_timeup');
      // 2 回目（無料を使い切った）
      nav.popUntil((r) => r.isFirst);
      await _wait(tester, 1.5);
      await _tap(tester, find.byKey(const ValueKey('home_mock')), after: 2.5);
      await _shot(tester, 'j2_12_intro_used');
      expect(state.api.userId, isNotNull);
    });
  }

  // 仕事 3: Pro の 7 日の体験の案内、無料の範囲を超えたときの表示（購入は押さない）
  if (_run('pro')) {
    testWidgets('pro', (tester) async {
      await _start(tester, onboarded: true);
      PurchaseService.offeringsForTest = () async => Offerings({
        'default': Offering('default', '', const {}, [_package(intro: const IntroductoryPrice(0, '¥0', 'P1W', 1, PeriodUnit.week, 1))]),
      });
      PurchaseService.introEligibleForTest = (_) async => true;
      // 苦手分析（Pro の印）から
      await tester.scrollUntilVisible(find.text('苦手分析と学習プラン'), 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, find.text('苦手分析と学習プラン'), after: 3);
      await _shot(tester, 'j3_01_analysis_free');
      final toPro = find.textContaining(RegExp('Pro'));
      debugPrint('INFO $_tag analysis_pro_links=${toPro.evaluate().length}');
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.popUntil((r) => r.isFirst);
      await _wait(tester, 1);
      // 設定から Pro へ
      _taps = 0;
      await _tap(tester, find.text('設定'), after: 1.5);
      await _shot(tester, 'j3_02_settings');
      final proEntry = find.text('広告をなくす・AI と話せる回数を増やす');
      await tester.scrollUntilVisible(proEntry, 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, proEntry, after: 3);
      await _shot(tester, 'j3_03_pro_trial');
      tester.state<ScrollableState>(find.byType(Scrollable).last).position.jumpTo(600);
      await _wait(tester, 0.8);
      await _shot(tester, 'j3_04_pro_trial_more');
      _count('pro_from_settings');
      nav.popUntil((r) => r.isFirst);
      await _wait(tester, 1);
      // 体験を使った人（価格だけ）
      PurchaseService.introEligibleForTest = (_) async => false;
      await _tap(tester, find.text('広告をなくす・AI と話せる回数を増やす'), after: 3);
      await _shot(tester, 'j3_05_pro_notrial');
      nav.popUntil((r) => r.isFirst);
      // 無料の回数を使い切った: ホーム
      _Gate.capHome = true;
      await _wait(tester, 1.5);
      _dump('j3_before_home');
      await _tap(tester, find.text('学ぶ'), after: 3);
      await _shot(tester, 'j3_06_home_cap');
      _Gate.capHome = false;
      // AI に聞こうとして止まる
      _Gate.capChat = true;
      await _tap(tester, find.text('解き始める'), after: 2);
      await _answerUntilWrong(tester, 'pro');
      final ask = find.text('わからないところを AI に聞く');
      await tester.scrollUntilVisible(ask, 300, scrollable: find.byType(Scrollable).first, maxScrolls: 30);
      await _tap(tester, ask, after: 1.5);
      await _shot(tester, 'j3_07_ask_sheet');
      await _tap(tester, find.textContaining(RegExp(r'^なぜ')).last, after: 3);
      await _shot(tester, 'j3_08_ask_cap');
      if (find.text('Pro で回数を増やす').evaluate().isNotEmpty) {
        await _tap(tester, find.text('Pro で回数を増やす'), after: 3);
        await _shot(tester, 'j3_09_cap_to_pro');
      }
    });
  }

  // 仕事 4: 前の版から来た人（もう何問か解いている）が、図解・過去問・苦手分析にたどり着く
  if (_run('old')) {
    testWidgets('old', (tester) async {
      await _start(
        tester,
        before: (api) async {
          final n = await api.nextStudy(null);
          for (final q in ((n?['questions'] as List?) ?? const []).take(3)) {
            await api.answer((q as Map)['id'] as String, true, via: 'kakomon');
          }
        },
      );
      await _shot(tester, 'j4_01_home');
      // 図解
      await _tap(tester, find.text('図解'), after: 3);
      await _shot(tester, 'j4_02_figures');
      final fig = find.byType(InkWell);
      if (fig.evaluate().length > 3) {
        await _tap(tester, fig.at(3), after: 2.5);
        await _shot(tester, 'j4_03_figure_open');
        await _back(tester);
      }
      _count('old_figures');
      // 過去問
      _taps = 0;
      await _tap(tester, find.text('過去問'), after: 3);
      await _shot(tester, 'j4_04_kakomon');
      await _tap(tester, find.text('回ごと'), after: 1.5);
      await _shot(tester, 'j4_05_kakomon_exam');
      _count('old_kakomon');
      // 苦手（復習のタブ → 学ぶ の苦手分析）
      _taps = 0;
      await _tap(tester, find.text('復習'), after: 3);
      await _shot(tester, 'j4_06_review');
      await _tap(tester, find.text('学ぶ'), after: 2);
      await tester.scrollUntilVisible(find.text('苦手分析と学習プラン'), 300, scrollable: find.byType(Scrollable).first);
      await _wait(tester, 0.5);
      await _shot(tester, 'j4_07_home_scrolled');
      await _tap(tester, find.text('苦手分析と学習プラン'), after: 3);
      await _shot(tester, 'j4_08_analysis');
      _count('old_analysis');
    });
  }
}
