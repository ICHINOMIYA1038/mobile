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
import 'package:fp1_talk/ads/ad_service.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/config.dart';
import 'package:fp1_talk/daily_reminder.dart';
import 'package:fp1_talk/main.dart';
import 'package:fp1_talk/purchase_service.dart';
import 'package:fp1_talk/screens/kakomon/explain_sheet.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 動かす仕事。空なら全部（--dart-define=JOBS=first,ouyou のように絞る）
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
    if (capChat && (path.endsWith('explain') || path.endsWith('/chat')) && request.method == 'POST') {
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

/// 押せる所が画面の中にあるか（下の広告・タブに隠れていないかは画像で見る）
void _onScreen(WidgetTester tester, Finder f, String where) {
  if (f.evaluate().isEmpty) {
    debugPrint('VIS $_tag $where missing');
    return;
  }
  final r = tester.getRect(f.first);
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  debugPrint('VIS $_tag $where top=${r.top.toStringAsFixed(0)} bottom=${r.bottom.toStringAsFixed(0)} screen=${size.height.toStringAsFixed(0)}');
}

void _count(String job) => debugPrint('TAPS $_tag $job $_taps');

Finder _tab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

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
  // 前の仕事の学習者の「なぜ？」の会話を持ち越さない（アプリを入れ直した人と同じに）
  ExplainThread.reset();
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

Package _package({IntroductoryPrice? intro}) => Package(
  r'$rc_monthly',
  PackageType.monthly,
  StoreProduct(AppConfig.proProductId, '', 'Pro', 3000, '¥3,000', 'JPY', introductoryPrice: intro),
  const PresentedOfferingContext('default', null, null),
);

Finder get _opt1 => find.byKey(const Key('option-1'));

/// 今日の分を、まちがえるまで 1 番で解き進める。まちがえたら止まる（true）
Future<bool> _answerUntilWrong(WidgetTester tester, {int max = 10}) async {
  for (var i = 0; i < max; i++) {
    if (!await _waitFor(tester, _opt1)) return false;
    await _tap(tester, _opt1, after: 2.5);
    if (find.byKey(const ValueKey('ask_why')).evaluate().isNotEmpty) return true;
    final next = find.byKey(const Key('item-next'));
    if (next.evaluate().isEmpty) return false;
    await _tap(tester, next, after: 1.5);
  }
  return false;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    PurchaseService.offeringsForTest = null;
    PurchaseService.introEligibleForTest = null;
  });

  // 仕事 1: 初めて入れて試験日（1・5・9 月の既定）を決め、今日の 10 問を解く（選択肢ごとの解説 → なぜ？ → 通知を断る）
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
      expect(await _waitFor(tester, _opt1), isTrue);
      await _shot(tester, 'j1_04_firstq');
      _onScreen(tester, find.byKey(const Key('option-1')), 'firstq_option1');
      _onScreen(tester, find.byKey(const Key('option-4')), 'firstq_option4');
      debugPrint('INFO $_tag firstq_more_hint=${find.byIcon(Icons.keyboard_arrow_down).evaluate().isNotEmpty}');
      await _tap(tester, _opt1, after: 2.5);
      await _shot(tester, 'j1_05_firstgraded');
      await _tap(tester, find.text('次へ'), after: 2);
      await _shot(tester, 'j1_06_done');
      await _tap(tester, find.textContaining('残りの'), after: 2.5);
      await _shot(tester, 'j1_07_q2');
      final wrong = await _answerUntilWrong(tester);
      debugPrint('INFO $_tag wrong=$wrong');
      if (wrong) {
        await _shot(tester, 'j1_08_graded_wrong');
        final why = find.byKey(const ValueKey('ask_why'));
        await tester.ensureVisible(why);
        await _wait(tester, 0.5);
        await _shot(tester, 'j1_09_option_notes');
        await _tap(tester, why, after: 0.3);
        // 返答が流れてくる途中を何度も読む（記号が見えないか）
        for (var i = 0; i < 160; i++) {
          await _wait(tester, 0.25);
          _scanMarks('j1_stream');
          if (i == 8) debugPrint('SHOT ${_tag}_j1_10_streaming');
          if (i > 12 && find.text('AI が考えています…').evaluate().isEmpty && find.byType(ActionChip).evaluate().isNotEmpty) break;
        }
        await _shot(tester, 'j1_11_why');
        _dump('j1_why');
        final back = find.text('問題に戻る');
        if (back.evaluate().isNotEmpty) {
          await _tap(tester, back);
        } else {
          await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
          _taps++;
          await _wait(tester, 1);
        }
        await _shot(tester, 'j1_12_back');
      }
      // 残りを解く
      for (var i = 0; i < 30; i++) {
        if (find.byKey(const Key('today-home')).evaluate().isNotEmpty || find.text('知らせる').evaluate().isNotEmpty) break;
        await _waitFor(tester, find.byKey(const Key('item-next')).hitTestable(), 5);
        if (_opt1.evaluate().isNotEmpty && find.byKey(const Key('item-result')).evaluate().isEmpty) {
          await _tap(tester, _opt1, after: 2.5);
        } else if (find.byKey(const Key('today-result')).evaluate().isNotEmpty) {
          await _tap(tester, find.byKey(const Key('today-result')), after: 2.5);
        } else if (find.byKey(const Key('item-next')).evaluate().isNotEmpty) {
          await _tap(tester, find.byKey(const Key('item-next')), after: 1.5);
        }
      }
      _dump('j1_after_loop');
      // 通知を聞くシート（今日の分を初めて終えた直後）
      await _wait(tester, 2);
      await _shot(tester, 'j1_13_reminder');
      if (find.text('知らせる').evaluate().isNotEmpty) {
        _onScreen(tester, find.text('今はしない'), 'reminder_later');
        await _tap(tester, find.text('知らせる'), after: 1.2);
        await _shot(tester, 'j1_14_denied');
      }
      await _shot(tester, 'j1_15_summary');
      await _tap(tester, find.byKey(const Key('today-home')), after: 3);
      await _shot(tester, 'j1_16_home_done');
      _count('first');
      // 断ったあとの設定の画面
      await _tap(tester, _tab('設定'), after: 2);
      await _shot(tester, 'j1_17_settings');
      final sw = find.byType(Switch);
      if (sw.evaluate().isNotEmpty) {
        await _tap(tester, sw, after: 1.2);
        await _shot(tester, 'j1_18_settings_denied');
      }
    });
  }

  // 仕事 2: 応用編の計算問題を、電卓で確かめて答え合わせ（キーボードが出た状態も）
  if (_run('ouyou')) {
    testWidgets('ouyou', (tester) async {
      await _start(tester, onboarded: true);
      await _shot(tester, 'j2_01_home');
      await _tap(tester, _tab('本試験形式'), after: 3);
      await _shot(tester, 'j2_02_items');
      final ouyou = find.byKey(const Key('items-2026-09-ouyou'));
      await tester.scrollUntilVisible(ouyou, 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, ouyou, after: 4);
      await _shot(tester, 'j2_03_case');
      await _tap(tester, find.byKey(const Key('case-toggle')), after: 1);
      await _shot(tester, 'j2_04_case_folded');
      for (var i = 0; i < 2; i++) {
        await _tap(tester, find.byKey(const Key('item-next')), after: 2);
      }
      await _shot(tester, 'j2_05_calc_q');
      await _tap(tester, find.byKey(const Key('calc-toggle')), after: 1);
      await _shot(tester, 'j2_06_calculator');
      for (final k in '8 4 7 3 0 0 × 4 5 2 ÷ 4 8 0 ='.split(' ')) {
        await tester.tap(find.byKey(Key('calc-$k')));
        _taps++;
        await tester.pump(const Duration(milliseconds: 80));
      }
      await _shot(tester, 'j2_07_calculated');
      await _tap(tester, find.byKey(const Key('calc-toggle')), after: 1);
      // 欄に書く（キーボードが出た状態）
      await _tap(tester, find.byKey(const Key('part-①')), after: 1.2);
      await tester.enterText(find.byKey(const Key('part-①')), '797874');
      await _shot(tester, 'j2_08_keyboard_part');
      await _tap(tester, find.byKey(const Key('process-①')), after: 1.2);
      await tester.enterText(find.byKey(const Key('process-①')), '847,300×452/480＝797,874');
      await _shot(tester, 'j2_09_keyboard_process');
      FocusManager.instance.primaryFocus?.unfocus();
      await _wait(tester, 1);
      await _tap(tester, find.byKey(const Key('item-grade')), after: 4);
      await _waitFor(tester, find.byKey(const Key('item-result')));
      await tester.ensureVisible(find.byKey(const Key('item-result')));
      await _wait(tester, 0.6);
      await _shot(tester, 'j2_10_result');
      final model = find.text('模範の計算過程');
      if (model.evaluate().isNotEmpty) {
        await _tap(tester, model, after: 1);
        await tester.ensureVisible(model.first);
        await _wait(tester, 0.6);
        await _shot(tester, 'j2_11_model');
      }
      _count('ouyou');
      // 入力途中で戻る
      await _tap(tester, find.byKey(const Key('item-next')), after: 2);
      final field = find.byType(TextField);
      if (field.evaluate().isNotEmpty) {
        await _tap(tester, field, after: 1);
        await tester.enterText(field.first, '123');
        await _wait(tester, 0.5);
      }
      await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
      await _wait(tester, 1.5);
      await _shot(tester, 'j2_12_back_midway');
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
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      // 設定から Pro へ
      await _tap(tester, _tab('設定'), after: 1.5);
      await _shot(tester, 'j3_01_settings');
      final proEntry = find.text('広告をなくす・AI と話せる回数を増やす');
      await tester.scrollUntilVisible(proEntry, 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, proEntry, after: 3);
      await _shot(tester, 'j3_02_pro_trial');
      tester.state<ScrollableState>(find.byType(Scrollable).last).position.jumpTo(600);
      await _wait(tester, 0.8);
      await _shot(tester, 'j3_03_pro_trial_more');
      tester.state<ScrollableState>(find.byType(Scrollable).last).position.jumpTo(5000);
      await _wait(tester, 0.8);
      await _shot(tester, 'j3_04_pro_trial_end');
      _count('pro_from_settings');
      nav.popUntil((r) => r.isFirst);
      await _wait(tester, 1);
      // 体験を使った人（価格だけ）
      PurchaseService.introEligibleForTest = (_) async => false;
      await tester.scrollUntilVisible(proEntry, 300, scrollable: find.byType(Scrollable).first);
      await _tap(tester, proEntry, after: 3);
      await _shot(tester, 'j3_05_pro_notrial');
      nav.popUntil((r) => r.isFirst);
      await _wait(tester, 1.5);
      // 無料の回数を使い切った: ホーム
      _Gate.capHome = true;
      await _tap(tester, _tab('学ぶ'), after: 1);
      await AppScopeRead.refresh(tester);
      await _wait(tester, 2);
      await _shot(tester, 'j3_06_home_cap');
      _Gate.capHome = false;
      // AI に聞こうとして止まる
      _Gate.capChat = true;
      await _tap(tester, find.byKey(const Key('today-start')), after: 2.5);
      await _answerUntilWrong(tester);
      final ask = find.byKey(const Key('item-ask'));
      if (ask.evaluate().isNotEmpty) {
        await _tap(tester, ask, after: 1.5);
        await _shot(tester, 'j3_07_ask_sheet');
        final why = find.textContaining(RegExp(r'^(なぜ|どこをまちがえたの)'));
        if (why.evaluate().isNotEmpty) await _tap(tester, why.last, after: 3);
        await _shot(tester, 'j3_08_ask_cap');
        _dump('j3_cap');
      }
    });
  }

  // 仕事 4: 解いた数が溜まった人（30 問）が、ホーム・復習・本試験形式の一覧・設定の試験日を見る
  if (_run('many')) {
    testWidgets('many', (tester) async {
      await _start(tester, onboarded: true, before: (api) async {
        final set = await api.itemSet('2026-09-kiso');
        var i = 0;
        for (final it in ((set['items'] as List?) ?? const []).take(30)) {
          await api.itemAnswer((it as Map)['id'] as String, choice: i++ % 4 + 1);
        }
      });
      await _shot(tester, 'j4_01_home');
      _onScreen(tester, find.byKey(const Key('today-start')), 'home_start');
      tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(700);
      await _wait(tester, 0.8);
      await _shot(tester, 'j4_02_home_more');
      await _tap(tester, _tab('復習'), after: 3);
      await _shot(tester, 'j4_03_review');
      await _tap(tester, _tab('本試験形式'), after: 3);
      await _shot(tester, 'j4_04_items');
      await _tap(tester, _tab('設定'), after: 2);
      await _shot(tester, 'j4_05_settings');
      final exam = find.text('変える');
      if (exam.evaluate().isNotEmpty) {
        await _tap(tester, exam, after: 1.5);
        await _shot(tester, 'j4_06_exam_picker');
      }
    });
  }
}

/// ホームを読み直す（上限の差し替えを効かせる）
class AppScopeRead {
  static Future<void> refresh(WidgetTester tester) async {
    final ctx = tester.element(find.byType(NavigationBar));
    await AppScope.read(ctx).refresh();
  }
}
