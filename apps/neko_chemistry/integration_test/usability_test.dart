// 操作性の確かめ。初めて入れた人（データ空）になって、高校生の仕事を 1 操作ずつ進め、画面を撮る。
// 撮り方は screenshots_test と同じ（tmp にマーカーを置き、外の常駐プロセスが simctl で撮る）。
//
//   flutter test integration_test/usability_test.dart -d <UDID> \
//     --dart-define=DEVICE=pro --dart-define=VARIANTS=base,dark
//
// 条件: base（ふつう）・dark（ダークモード）・large（文字 1.35 倍）・ads（テスト広告。
// --dart-define=TEST_ADS=true を付ける）。
// 「翌日」は日付を進める仕組みが無いので、保存した今日の分の日付を昨日に、出し直しの日を今日に書き換えて作る。
// このアプリは音を出さない。広告は音を消して読む。
import 'dart:convert';
import 'dart:io';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neko_chemistry/data/ad_service.dart';
import 'package:neko_chemistry/data/calc_problems.dart';
import 'package:neko_chemistry/data/progress_repository.dart';
import 'package:neko_chemistry/data/question_repository.dart';
import 'package:neko_chemistry/data/study_store.dart';
import 'package:neko_chemistry/main.dart';
import 'package:neko_chemistry/models/question.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _device = String.fromEnvironment('DEVICE', defaultValue: 'pro');
const _only = String.fromEnvironment('VARIANTS', defaultValue: 'base');

Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(
    Duration(milliseconds: (seconds * 1000).round()),
  );
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

class _Shooter {
  _Shooter(this.variant);
  final String variant;
  String job = '';
  int n = 0;
  int taps = 0;

  void startJob(String name) {
    if (job.isNotEmpty) endJob();
    job = name;
    n = 0;
    taps = 0;
  }

  void endJob() {
    debugPrint('TAPS $_device/$variant/$job = $taps');
    job = '';
  }

  Future<void> shoot(
    WidgetTester tester,
    String what, {
    double settle = 0.7,
  }) async {
    await _wait(tester, settle);
    n++;
    final name =
        '${_device}_${variant}_${job}_${n.toString().padLeft(2, '0')}_$what';
    final dir = Directory.systemTemp;
    final request = File('${dir.path}/shot_$name.request');
    final done = File('${dir.path}/shot_$name.done');
    if (done.existsSync()) done.deleteSync();
    request.writeAsStringSync('go');
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done.existsSync() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> tap(WidgetTester tester, Finder f, {double after = 0.9}) async {
    taps++;
    if (f.evaluate().isEmpty) {
      debugPrint('MISSING $job: $f');
      return;
    }
    await tester.tap(f.first, warnIfMissed: false);
    await _wait(tester, after);
  }

  Future<void> tapText(
    WidgetTester tester,
    String text, {
    double after = 0.9,
  }) => tap(tester, find.text(text).last, after: after);

  Future<void> tab(WidgetTester tester, String label) => tap(
    tester,
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
    after: 1.2,
  );

  Future<void> back(WidgetTester tester, {double after = 0.9}) =>
      tap(tester, find.byType(BackButton).last, after: after);

  /// 一覧を下へ送って [f] を見えるところに出す（払う回数も手数に数える）。
  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 12 && f.hitTestable().evaluate().isEmpty; i++) {
      taps++;
      final list = find.byType(Scrollable).hitTestable();
      if (list.evaluate().isEmpty) break;
      await tester.drag(list.first, const Offset(0, -250));
      await _wait(tester, 0.5);
    }
  }
}

class _Variant {
  const _Variant(this.name, {this.textScale = 1.0, this.dark = false});
  final String name;
  final double textScale;
  final bool dark;
}

const _variants = [
  _Variant('base'),
  _Variant('dark', dark: true),
  _Variant('large', textScale: 1.35),
  _Variant('ads'),
];

late List<Question> _questions;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final enabled = _only.split(',');
  for (final v in _variants) {
    if (!enabled.contains(v.name)) continue;
    testWidgets('usability ${v.name}', (tester) async {
      // 結果の画面のレビュー依頼は出さない（撮影中に App Store の画面を出さない）。
      ReviewPrompter.instance = ReviewPrompter(requester: () async => false);
      _questions = await QuestionRepository().loadAll();
      final dispatcher = tester.platformDispatcher;
      dispatcher.platformBrightnessTestValue = v.dark
          ? Brightness.dark
          : Brightness.light;
      dispatcher.textScaleFactorTestValue = v.textScale;
      addTearDown(() {
        dispatcher.clearPlatformBrightnessTestValue();
        dispatcher.clearTextScaleFactorTestValue();
      });
      if (v.name == 'ads') {
        await _runAds(tester);
      } else {
        AdService.disableForTests = true;
        await _run(tester, v);
      }
    });
  }
}

Future<void> _clear() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
}

/// アプリを閉じて開き直す（保存した記録だけが残る）。
Future<void> _relaunch(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await _wait(tester, 0.3);
  await tester.pumpWidget(NekoChemistryApp(key: UniqueKey()));
  await _wait(tester, 2.5);
}

/// 画面に出ている問題と、正しい選択肢の位置。
(Question, int)? _current() {
  for (final q in _questions) {
    if (find.text(q.question).evaluate().isEmpty) continue;
    final answer = q.choices[q.answerIndex];
    for (var j = 0; j < q.choices.length; j++) {
      final hit = find.descendant(
        of: find.byKey(ValueKey('choice_$j')),
        matching: find.text(answer),
      );
      if (hit.evaluate().isNotEmpty) return (q, j);
    }
  }
  return null;
}

/// 1 問に答える。[wrong] ならわざと外す。
Future<void> _answer(
  WidgetTester tester,
  _Shooter s, {
  bool wrong = false,
}) async {
  final cur = _current();
  final right = cur?.$2 ?? 0;
  final n = cur?.$1.choices.length ?? 4;
  final pick = wrong ? (right + 1) % n : right;
  // 文字が大きいと選択肢がカードの下に隠れるので、カードの中を送って出す（送る手数も数える）。
  final choice = find.byKey(ValueKey('choice_$pick'));
  if (choice.evaluate().isNotEmpty && choice.hitTestable().evaluate().isEmpty) {
    s.taps++;
    await tester.ensureVisible(choice);
    await _wait(tester, 0.4);
  }
  await s.tap(tester, find.byKey(ValueKey('choice_$pick')), after: 0.8);
}

Future<void> _next(WidgetTester tester, _Shooter s) async {
  final next = find.text('つぎへ');
  if (next.evaluate().isNotEmpty && next.hitTestable().evaluate().isEmpty) {
    s.taps++;
    await tester.ensureVisible(next);
    await _wait(tester, 0.4);
  }
  await s.tap(tester, next, after: 0.8);
}

Future<void> _run(WidgetTester tester, _Variant v) async {
  await _clear();
  // 初めての今日の分を終えると、iOS の通知の許可の画面が出る。テストからは押せず、
  // 後の画面を全部覆うので、聞いた済みにしておく（許可の画面は実機で確かめる）。
  await ProgressRepository().markAskedNotificationPermission();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await tester.pumpWidget(const NekoChemistryApp());
  await _wait(tester, 2.5);
  final s = _Shooter(v.name);

  // ── 仕事 1: 初めて入れて、テストの日と範囲を決め、今日の 12 問を解く ──
  s.startJob('j1first');
  await s.shoot(tester, 'launch_date');
  await s.tapText(tester, '2 週間後');
  await s.shoot(tester, 'units');
  await s.tap(tester, find.byKey(const ValueKey('unit_物質量')));
  await s.tap(tester, find.byKey(const ValueKey('unit_酸と塩基')));
  await s.shoot(tester, 'units_picked');
  await s.tapText(tester, '次へ');
  await s.shoot(tester, 'plan');
  await s.tapText(tester, 'はじめる', after: 1.5);
  await s.shoot(tester, 'home_first');
  await s.tap(tester, find.byKey(const ValueKey('start_daily')), after: 1.2);
  await s.shoot(tester, 'q1');
  await _answer(tester, s, wrong: true);
  await s.shoot(tester, 'q1_wrong');
  await _next(tester, s);
  await _answer(tester, s);
  await s.shoot(tester, 'q2_right');
  await _next(tester, s);
  // 3 問目で戻ろうとする（やめるか聞かれる → 続ける）
  await s.back(tester);
  await s.shoot(tester, 'leave_dialog');
  await s.tapText(tester, '続ける');
  for (var i = 3; i <= 12; i++) {
    await _answer(tester, s, wrong: i == 6 || i == 9);
    if (i == 12) await s.shoot(tester, 'q12_answered');
    await _next(tester, s);
  }
  await s.shoot(tester, 'result', settle: 1.5);
  await s.shoot(tester, 'result_later', settle: 2.5);
  await s.tap(tester, find.byKey(const ValueKey('daily_home')), after: 1.5);
  await s.shoot(tester, 'home_done');

  // ── 仕事 2: 翌日、まちがえた問題が戻ってくる ──
  s.startJob('j2nextday');
  await _toNextDay();
  await _relaunch(tester);
  await s.shoot(tester, 'home_next_day');
  await s.tap(tester, find.byKey(const ValueKey('start_daily')), after: 1.2);
  await s.shoot(tester, 'review_q1');
  await _answer(tester, s);
  await _next(tester, s);
  await s.back(tester);
  await s.tapText(tester, 'やめる', after: 1.2);
  await s.shoot(tester, 'home_resume');

  // ── 仕事 3: mol の計算トレーナー（関係 → 数 → 計算をキーで入れる → 単位） ──
  s.startJob('j3calc');
  await s.tab(tester, '計算');
  await s.shoot(tester, 'calc_list');
  await s.tapText(tester, '粒子の数', after: 1.2);
  await s.shoot(tester, 'p1_start');
  final p1 = kCalcProblems.firstWhere((p) => p.id == 'p1');
  await s.tap(
    tester,
    find.byKey(ValueKey('rel_${(p1.relation + 1) % p1.relations.length}')),
  );
  await s.shoot(tester, 'rel_wrong');
  await s.tap(tester, find.byKey(ValueKey('rel_${p1.relation}')));
  await s.shoot(tester, 'rel_ok');
  await s.tap(tester, find.byKey(ValueKey('sub_${p1.substitution}')));
  await s.shoot(tester, 'keypad');
  for (final k in ['0', '.', '5']) {
    await s.tap(tester, find.byKey(ValueKey('key_$k')), after: 0.3);
  }
  await s.shoot(tester, 'typed_wrong');
  await s.tap(tester, find.byKey(const ValueKey('key_ok')));
  await s.shoot(tester, 'num_wrong');
  for (var i = 0; i < 3; i++) {
    await s.tap(tester, find.byKey(const ValueKey('key_⌫')), after: 0.2);
  }
  for (final k in p1.answerText.split('')) {
    await s.tap(tester, find.byKey(ValueKey('key_$k')), after: 0.3);
  }
  await s.shoot(tester, 'typed_right');
  await s.tap(tester, find.byKey(const ValueKey('key_ok')));
  await s.shoot(tester, 'units');
  await s.tap(
    tester,
    find.byKey(ValueKey('unit_${kCalcUnits.indexOf(p1.unit)}')),
    after: 1.5,
  );
  await s.shoot(tester, 'p1_done');
  await s.scrollTo(tester, find.byKey(const ValueKey('calc_next')));
  await s.tap(tester, find.byKey(const ValueKey('calc_next')));
  await s.shoot(tester, 'p2_start');
  await s.back(tester);
  await s.shoot(tester, 'calc_list_after');

  // ── 仕事 4: 猫の部屋を見る（きせかえ・進捗） ──
  s.startJob('j4cat');
  await s.tab(tester, '猫');
  await s.shoot(tester, 'room', settle: 1.5);
  await s.scrollTo(tester, find.text('きせかえ'));
  await s.shoot(tester, 'room_bottom');
  await s.tapText(tester, 'きせかえ', after: 1.2);
  await s.shoot(tester, 'accessory');
  await s.back(tester);
  await s.scrollTo(tester, find.text('進捗'));
  await s.tapText(tester, '進捗', after: 1.2);
  await s.shoot(tester, 'progress');
  await s.scrollTo(tester, find.text('__none__'));
  await s.shoot(tester, 'progress_bottom');
  await s.back(tester);

  // ── 仕事 5: 用語集で調べる（検索・周期表・暗記カード） ──
  s.startJob('j5glossary');
  await s.tab(tester, '範囲');
  await s.scrollTo(tester, find.text('用語集・周期表'));
  await s.tapText(tester, '用語集・周期表', after: 1.2);
  await s.shoot(tester, 'terms');
  await s.tap(tester, find.byType(TextField));
  // シミュレーターはハードのキーボードがつながっていると画面のキーボードを出さないので、
  // キーボードの高さだけ画面の下を空けて、隠れ方を確かめる。
  final kb = (_device == 'ipad' ? 400.0 : 336.0) * tester.view.devicePixelRatio;
  tester.view.viewInsets = FakeViewPadding(bottom: kb);
  await tester.enterText(find.byType(TextField), 'モル');
  await s.shoot(tester, 'search_keyboard');
  tester.view.resetViewInsets();
  FocusManager.instance.primaryFocus?.unfocus();
  await _wait(tester, 0.5);
  await tester.enterText(find.byType(TextField), 'イオン化傾向');
  await s.shoot(tester, 'search_hit');
  await s.tapText(tester, '元素周期表', after: 1.2);
  await s.shoot(tester, 'periodic');
  await s.tap(tester, find.text('Fe').last, after: 1.0);
  await s.shoot(tester, 'element_detail');
  await tester.tapAt(const Offset(20, 120));
  await _wait(tester, 0.8);
  await s.tapText(tester, '暗記カード', after: 1.2);
  await s.shoot(tester, 'flashcard');
  await s.back(tester);

  // ── 仕事 6: 範囲を変える（日付・単元。決めずにタブを替えるとどうなるか） ──
  s.startJob('j6range');
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
  await _wait(tester, 0.6);
  await s.shoot(tester, 'range');
  await s.tap(tester, find.byKey(const ValueKey('test_date_row')), after: 1.2);
  await s.shoot(tester, 'date_picker');
  await s.tapText(tester, 'キャンセル');
  await s.tap(tester, find.byKey(const ValueKey('unit_化学結合')));
  await s.shoot(tester, 'range_changed');
  await s.tab(tester, '今日');
  await s.shoot(tester, 'home_after_unsaved');
  await s.tab(tester, '範囲');
  await s.shoot(tester, 'range_again');
  final saved = await StudyStore().loadPlan();
  debugPrint('RANGE saved after tab switch: ${saved?.units}');
  await s.tap(tester, find.byKey(const ValueKey('unit_無機化学')));
  await s.scrollTo(tester, find.byKey(const ValueKey('save_plan')));
  await s.tap(tester, find.byKey(const ValueKey('save_plan')), after: 1.2);
  await s.shoot(tester, 'home_after_save');

  // ── 仕事 7: 前の版から来た人（苦手・ブックマークの記録あり、範囲はまだ無い） ──
  s.startJob('j7old');
  await _seedOldVersion();
  await _relaunch(tester);
  await s.shoot(tester, 'home_old');
  await s.tab(tester, '範囲');
  await s.shoot(tester, 'range_old');
  await s.scrollTo(tester, find.textContaining('苦手問題を復習'));
  await s.shoot(tester, 'range_old_free');
  await s.tab(tester, '今日');
  await s.tap(tester, find.byKey(const ValueKey('start_daily')), after: 1.2);
  await s.shoot(tester, 'old_q1');
  await s.back(tester);

  // ── 仕事 8: 記録が溜まった状態（2 週間・ブックマーク 25・計算 20 問済み） ──
  s.startJob('j8many');
  await _seedMany();
  await _relaunch(tester);
  await s.shoot(tester, 'home_many');
  await s.tab(tester, '範囲');
  await s.scrollTo(tester, find.textContaining('ブックマークを復習'));
  await s.shoot(tester, 'range_many');
  await s.tab(tester, '計算');
  await s.shoot(tester, 'calc_many');
  await s.tab(tester, '猫');
  await s.shoot(tester, 'room_many', settle: 1.5);
  await s.scrollTo(tester, find.text('進捗'));
  await s.tapText(tester, '進捗', after: 1.2);
  await s.shoot(tester, 'progress_many');
  await s.scrollTo(tester, find.text('__none__'));
  await s.shoot(tester, 'progress_many_bottom');
  await s.back(tester);
  await s.tab(tester, '今日');
  await s.tap(tester, find.byTooltip('設定'), after: 1.2);
  await s.shoot(tester, 'settings');
  await s.scrollTo(tester, find.text('__none__'));
  await s.shoot(tester, 'settings_bottom');
  s.endJob();
}

/// 今日の分の日付を昨日に、出し直しの日を今日にする（＝翌日に開いた状態）。
Future<void> _toNextDay() async {
  final prefs = await SharedPreferences.getInstance();
  final today = dayOnly(DateTime.now());
  final yesterday = dateKey(today.subtract(const Duration(days: 1)));
  final daily =
      jsonDecode(prefs.getString('daily_v1')!) as Map<String, dynamic>;
  daily['date'] = yesterday;
  await prefs.setString('daily_v1', jsonEncode(daily));
  final srs =
      jsonDecode(prefs.getString('srs_v1') ?? '{}') as Map<String, dynamic>;
  for (final v in srs.values) {
    (v as Map)['due'] = dateKey(today);
  }
  await prefs.setString('srs_v1', jsonEncode(srs));
  // 続けた日数も 1 日ずらす（昨日やった記録にする）
  final streak = prefs.getString('streak_v1');
  if (streak != null) {
    await prefs.setString(
      'streak_v1',
      streak.replaceAll(dateKey(today), yesterday),
    );
  }
}

/// 1.0.x の記録: 初回の説明は見た、苦手 9・ブックマーク 3、範囲の記録は無い。
Future<void> _seedOldVersion() async {
  await _clear();
  final prefs = await SharedPreferences.getInstance();
  final weak = [for (var i = 0; i < 9; i++) _questions[i * 31].id];
  await prefs.setBool('onboarding_seen_v1', true);
  await prefs.setBool('notification_asked_v1', true);
  await prefs.setString(
    'progress_v1',
    jsonEncode({
      'weak': weak,
      'bookmarks': [for (var i = 0; i < 3; i++) _questions[i * 47 + 5].id],
      'unitStats': {
        '物質の構成': {'answered': 30, 'correct': 21},
        '物質量': {'answered': 20, 'correct': 12},
      },
      'totalAnswered': 50,
      'totalCorrect': 33,
      'studyLog': {
        dateKey(DateTime.now().subtract(const Duration(days: 40))): 30,
        dateKey(DateTime.now().subtract(const Duration(days: 39))): 20,
      },
      'knownTerms': <String>[],
    }),
  );
}

Future<void> _seedMany() async {
  await _clear();
  final repo = ProgressRepository();
  final store = StudyStore();
  await repo.markOnboardingSeen();
  await repo.markAskedNotificationPermission();
  await store.migrateWeak({});
  final today = DateTime.now();
  await store.savePlan(
    TestPlan(
      testDate: DateTime(today.year, today.month, today.day + 3),
      units: const {'物質の構成', '物質量', '化学結合', '酸と塩基', '酸化還元', '無機化学'},
    ),
  );
  var k = 0;
  for (var day = 14; day >= 1; day--) {
    final date = today.subtract(Duration(days: day));
    for (var i = 0; i < 24; i++) {
      final q = _questions[(k++ * 37) % _questions.length];
      final ok = i % 4 != 3;
      await repo.recordAnswer(
        questionId: q.id,
        unit: q.unit,
        correct: ok,
        now: date,
      );
      await store.recordAnswer(q.id, ok, now: date);
    }
    await repo.markStudiedToday(now: date);
  }
  await repo.checkMilestones(
    streak: await repo.loadStreak(),
    totalCorrect: await repo.loadTotalCorrect(),
  );
  for (var i = 0; i < 25; i++) {
    await repo.toggleBookmark(_questions[i * 19 + 3].id);
  }
  for (final p in kCalcProblems.take(20)) {
    await store.markCalcSolved(p.id);
  }
}

/// テスト広告: 出す所（今日の分の結果・用語集の一覧）と、出さない所（解いている最中・計算）。
Future<void> _runAds(WidgetTester tester) async {
  AdService.disableForTests = false;
  await _clear();
  await AdService.ensureInitialized();
  await MobileAds.instance.setAppMuted(true);
  await MobileAds.instance.setAppVolume(0);
  // 2 回目以降の今日の分（はじめての今日の分では結果に広告を出さない）
  final repo = ProgressRepository();
  final store = StudyStore();
  await repo.markOnboardingSeen();
  await repo.markAskedNotificationPermission();
  await store.migrateWeak({});
  final yesterday = DateTime.now().subtract(const Duration(days: 1));
  for (var i = 0; i < 24; i++) {
    final q = _questions[i * 13];
    await repo.recordAnswer(
      questionId: q.id,
      unit: q.unit,
      correct: i % 3 != 0,
      now: yesterday,
    );
  }
  await repo.markStudiedToday(now: yesterday);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await tester.pumpWidget(const NekoChemistryApp());
  await _wait(tester, 3.0);
  final s = _Shooter('ads');
  s.startJob('j9ads');
  await s.shoot(tester, 'home_no_ad');
  await s.tap(tester, find.byKey(const ValueKey('start_daily')), after: 1.2);
  await _answer(tester, s, wrong: true);
  await s.shoot(tester, 'quiz_no_ad', settle: 3.0);
  await _next(tester, s);
  for (var i = 2; i <= 12; i++) {
    await _answer(tester, s);
    await _next(tester, s);
  }
  await s.shoot(tester, 'result_banner', settle: 8.0);
  await s.tap(tester, find.byKey(const ValueKey('daily_home')), after: 1.5);
  await s.tab(tester, '範囲');
  await s.scrollTo(tester, find.text('用語集・周期表'));
  await s.tapText(tester, '用語集・周期表', after: 1.2);
  await s.shoot(tester, 'glossary_banner', settle: 8.0);
  await s.tapText(tester, '暗記カード', after: 1.2);
  await s.shoot(tester, 'flashcard_no_ad', settle: 2.0);
  await s.back(tester);
  await s.tab(tester, '計算');
  await s.tapText(tester, '質量', after: 1.2);
  await s.shoot(tester, 'calc_no_ad', settle: 3.0);
  s.endJob();
}
