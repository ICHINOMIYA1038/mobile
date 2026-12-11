// 操作性の確かめ。初めて入れた人になって、利用者の仕事を 1 つずつ通しで触り、1 操作ごとに画面を撮る。
// 「SHOT 名前」が出たところで xcrun simctl io screenshot する（tool/usability_shots.sh）。押した回数は「TAPS 仕事 回数」で出す。
// 作品名・劇団名・推しの名前は架空。劇場は同梱のカタログの実在の劇場（劇場スタンプが付くか見るため）。
// ログインしないので記録はサーバーへ送られない。カタログの取りに行く先も「変わりなし」を返す偽物にする。
// 通知の許可の画面は、聞いた印を先に付けて出さない（システムの画面はテストから押せないため）。
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:theater_log/account/auth_service.dart';
import 'package:theater_log/app_scope.dart';
import 'package:theater_log/catalog/log_photos.dart';
import 'package:theater_log/catalog/theater_log.dart';
import 'package:theater_log/catalog/theater_plans.dart';
import 'package:theater_log/catalog/ticket_scan.dart';
import 'package:theater_log/main.dart';
import 'package:theater_log/screens/quick_log_sheet.dart';
import 'package:theater_log/shell_tab.dart';

/// 動かす仕事。空なら全部（--dart-define=JOBS=first,plan のように絞る）
const _jobs = String.fromEnvironment('JOBS');
bool _run(String job) => _jobs.isEmpty || _jobs.split(',').contains(job);

var _taps = 0;

Future<void> _wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await tester.pump();
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await _wait(tester, 0.8);
  debugPrint('SHOT $name');
  await _wait(tester, 1.6);
}

Future<void> _tap(WidgetTester tester, Finder finder, {double after = 0.9}) async {
  await tester.ensureVisible(finder.first);
  await _wait(tester, 0.2);
  await tester.tap(finder.first, warnIfMissed: false);
  _taps++;
  await _wait(tester, after);
}

Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await _tap(tester, field, after: 0.6);
  await tester.enterText(field.first, text);
  await _wait(tester, 0.6);
}

/// 一覧をいちばん上へ戻す（上の見出しは、離れると作られないため）
Future<void> _toTop(WidgetTester tester, Key list) async {
  tester.state<ScrollableState>(find.descendant(of: find.byKey(list), matching: find.byType(Scrollable)).first).position.jumpTo(0);
  await _wait(tester, 0.6);
}

void _hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

/// 日付の画面で、今日のまま OK を押す
Future<void> _pickTodayInPicker(WidgetTester tester) async {
  await _tap(tester, find.text('OK'));
}

/// カメラの代わりの、紙のチケットの写真
Future<String> _fakeTicket() async {
  const w = 1400.0, h = 820.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF6B6255));
  c.save();
  c.translate(w / 2, h / 2);
  c.rotate(-0.04);
  c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 1180, height: 600), const Radius.circular(14)), Paint()..color = const Color(0xFFF7F1E3));
  var y = -250.0;
  for (final (t, size) in [('ユニット灯台 第12回公演', 34.0), ('雨宿りの研究', 64.0), ('2026年11月12日(木) 14:00開演', 36.0), ('会場 本多劇場', 36.0), ('座席 A列 12番　一般 ¥4,500', 36.0)]) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontSize: size, color: const Color(0xFF222222), fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, Offset(-540, y));
    y += size + 44;
  }
  c.restore();
  final image = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${Directory.systemTemp.path}/usability_ticket.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}

Future<void> _start(WidgetTester tester, {TheaterLog? log, TheaterPlans? plans, Map<String, Object> prefs = const {}}) async {
  // 通知の許可は聞いた扱いにする。前の版から来た人の分は呼び出し側で prefs に入れる
  SharedPreferences.setMockInitialValues({'community_rules_v3': true, 'plan_notify_asked_v1': true, ...prefs});
  final theLog = log ?? TheaterLog();
  await theLog.load();
  final thePlans = plans ?? TheaterPlans();
  await thePlans.load();
  final offline = CatalogRepository(client: MockClient((_) async => http.Response('', 304)));
  final catalog = await offline.load();
  _taps = 0;
  await tester.pumpWidget(App(repository: offline, catalog: catalog, log: theLog, auth: AuthService(), plans: thePlans));
  await _wait(tester, 1.5);
}

void _count(String job) => debugPrint('TAPS $job $_taps');

/// 1 年と少しぶんの記録。長い題名・絵文字・感想の長いものを混ぜる
List<Map<String, Object?>> _heavyRows() {
  final now = DateTime.now();
  final y = now.year;
  const venues = ['本多劇場', 'ザ・スズナリ', '駅前劇場', '東京芸術劇場', 'シアタートラム', 'KAAT神奈川芸術劇場', '紀伊國屋ホール', 'こまばアゴラ劇場'];
  const titles = [
    '夜明けの待合室',
    'まよなかの郵便局は、きょうも誰かの手紙をあずかっている（再演・完全版）',
    '🌙 月曜日の鯨 🐋',
    '三番線のベンチ',
    'さよならの温度',
    'ひとりぼっちの合唱～The Last Chorus of Lonely Hearts～',
    '星を数える部屋',
    '灯台守の娘',
    '雨宿りの研究',
    '港町クロニクル',
    'ふたりの終電',
    'しろい灯台の歌',
    '🎭✨ 仮面舞踏会はおわらない ✨🎭',
    '透明な隣人',
    'ひかりの渡し舟',
    '冬の水族館',
    '屋上庭園で会いましょう',
    '紙ひこうき',
    'エンドロールのあとで',
    '台風の目',
    '百年後の手紙',
    '青い椅子',
    '鍵のない部屋',
    '最終電車と、まだ名前のない気持ちについての三つの短編（オムニバス公演 Vol.3）',
  ];
  return [
    for (final (i, t) in titles.indexed)
      {
        'id': 'h$i',
        'title': t,
        'watchedOn': DateTime(i < 18 ? y : y - 1, 1 + (i * 5) % 11, 1 + (i * 7) % 27).toIso8601String(),
        'venue': venues[i % venues.length],
        'group': i.isEven ? 'ユニット灯台' : '劇団あおぞら座（第${i + 1}回本公演）',
        'rating': 1 + i % 5,
        'note': i % 3 == 0 ? '最後の場面の明かりがずっと目に残っている。台詞の少ない場面ほど、あとから思い出す。帰りの電車でもずっと考えていた。もう一度観たい。' * (i % 2 + 1) : '',
        'showTime': i.isEven ? 'matinee' : 'soiree',
        'seat': 'A列 ${i + 1}番',
        'price': 4500 + i * 300,
        'photos': <String>[],
        'oshi': i % 4 == 0 ? ['汐見 すばる'] : (i % 4 == 1 ? ['七尾 ほたる', '灯里 まこと'] : <String>[]),
        'visibility': 'private',
        'hidden': false,
        'dirty': false,
        'deleted': false,
        'onServer': false,
      },
  ];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 仕事 1：初めて入れて、最初の 1 件をチケットを撮って記録する
  testWidgets('first', (tester) async {
    if (!_run('first')) return;
    await _start(tester);
    await _shot(tester, 'first-01-empty');
    await _tap(tester, find.byKey(const Key('first-stub')));
    await _shot(tester, 'first-02-title');
    // 偽の写真で読み取る（撮った扱い）
    final ticket = await _fakeTicket();
    TicketScanner.override = (_) async => ['ユニット灯台 第12回公演', '雨宿りの研究', '2026年11月12日(木) 14:00開演', '会場 本多劇場', '座席 A列 12番', '一般 ¥4,500'];
    final sheet = tester.state<QuickLogSheetState>(find.byType(QuickLogSheet));
    _taps++; // チケットを撮る
    await sheet.scanPath(ticket, AppScope.of(tester.element(find.byType(QuickLogSheet))));
    sheet.adoptTicketPhoto(await LogPhotos.save(File(ticket)));
    TicketScanner.override = null;
    await _wait(tester, 1.0);
    await _shot(tester, 'first-04-scanned');
    // 題名の候補から選ぶ（公演が分からなかったとき）
    final candidate = find.byKey(const Key('scan-title-0'));
    if (candidate.evaluate().isNotEmpty) {
      await _tap(tester, find.text('雨宿りの研究').last);
      await _shot(tester, 'first-05-candidate');
    }
    final next = find.byKey(const Key('flow-next'));
    if (next.evaluate().isNotEmpty) await _tap(tester, next);
    await _shot(tester, 'first-06-when');
    await _tap(tester, find.byKey(const Key('quick-finish')), after: 3.5);
    await _shot(tester, 'first-07-stamped');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
    await _wait(tester, 0.8);
    await _shot(tester, 'first-08-stamped-more');
    _count('first');
    await _tap(tester, find.byKey(const Key('stamped-close')).last, after: 1.5);
    await _shot(tester, 'first-09-stub-book');
  });

  // 仕事 1b：初めての人が、題名を打って 2 問で記録する（チケットなし）
  testWidgets('first-typed', (tester) async {
    if (!_run('first')) return;
    await _start(tester);
    await _tap(tester, find.byKey(const Key('first-stub')));
    await _type(tester, find.byKey(const Key('quick-title')), '夜明けの待合室');
    await _shot(tester, 'firsttyped-01-keyboard');
    _hideKeyboard();
    await _wait(tester, 0.5);
    await _tap(tester, find.byKey(const Key('flow-next')));
    await _tap(tester, find.byKey(const Key('flow-day-1')));
    await _shot(tester, 'firsttyped-02-when');
    await _tap(tester, find.byKey(const Key('quick-finish')), after: 3.5);
    _count('first-typed');
    await _tap(tester, find.byKey(const Key('stamped-close')).last, after: 1.5);
    await _shot(tester, 'firsttyped-03-done');
  });

  // 仕事 2：2 本目からを手で記録する（劇場・評価・感想・写真の画面を通る）。途中でやめるときも
  testWidgets('manual', (tester) async {
    if (!_run('manual')) return;
    final log = TheaterLog();
    await _start(tester, log: log, prefs: {
      'log_flow_first_done': true,
      'theater_log': '[{"id":"m0","title":"夜明けの待合室","watchedOn":"${DateTime.now().subtract(const Duration(days: 20)).toIso8601String()}","venue":"本多劇場","rating":4,"note":"","photos":[],"visibility":"private","hidden":false,"dirty":false,"deleted":false,"onServer":false}]',
    });
    await _shot(tester, 'manual-01-story');
    await _tap(tester, find.byKey(const Key('log-add')));
    await _shot(tester, 'manual-02-title');
    await _type(tester, find.byKey(const Key('quick-title')), '三番線のベンチ');
    await _shot(tester, 'manual-03-title-typed');
    _hideKeyboard();
    await _tap(tester, find.byKey(const Key('flow-next')));
    await _shot(tester, 'manual-04-place');
    await _tap(tester, find.byKey(const Key('venue-open')));
    await tester.enterText(find.byKey(const Key('venue-query')), 'スズナリ');
    await _wait(tester, 0.6);
    await _shot(tester, 'manual-05-venue-search');
    await _tap(tester, find.byKey(const Key('venue-hit-10')));
    await _shot(tester, 'manual-06-place-set');
    await _tap(tester, find.byKey(const Key('flow-next')));
    await _tap(tester, find.byKey(const Key('quick-star-4')));
    await _type(tester, find.byKey(const Key('quick-note')), '駅のベンチひとつで、こんなに遠くまで行ける。');
    await _shot(tester, 'manual-07-rating-keyboard');
    _hideKeyboard();
    await _wait(tester, 0.5);
    await _tap(tester, find.byKey(const Key('flow-next')));
    await _shot(tester, 'manual-08-photos');
    await _tap(tester, find.byKey(const Key('quick-finish')), after: 3.5);
    await _shot(tester, 'manual-09-stamped');
    _count('manual');
    await _tap(tester, find.byKey(const Key('stamped-close')).last, after: 1.5);
    await _shot(tester, 'manual-10-story');
    // 途中でやめる
    await _tap(tester, find.byKey(const Key('log-add')));
    await _type(tester, find.byKey(const Key('quick-title')), 'やめる予定の舞台');
    _hideKeyboard();
    await _tap(tester, find.byKey(const Key('flow-back')));
    await _shot(tester, 'manual-11-quit-confirm');
    await _tap(tester, find.byKey(const Key('flow-quit')));
    await _shot(tester, 'manual-12-after-quit');
  });

  // 仕事 3：観る予定を足して、申込→当落→入金→発券→観劇と進め、最後に半券にする
  testWidgets('plan', (tester) async {
    if (!_run('plan')) return;
    final log = TheaterLog();
    await _start(tester, log: log, prefs: {'log_flow_first_done': true});
    await _tap(tester, find.text('予定'));
    await _shot(tester, 'plan-01-empty');
    await _tap(tester, find.byKey(const Key('plan-first')));
    await _shot(tester, 'plan-02-sheet');
    await _type(tester, find.byKey(const Key('plan-title')), 'ひかりの渡し舟');
    await _shot(tester, 'plan-03-keyboard');
    _hideKeyboard();
    await _wait(tester, 0.5);
    await _tap(tester, find.byKey(const Key('plan-day')));
    await _shot(tester, 'plan-04-datepicker');
    await _pickTodayInPicker(tester);
    await _shot(tester, 'plan-05-filled');
    await _tap(tester, find.byKey(const Key('plan-save')), after: 1.5);
    await _shot(tester, 'plan-06-added');
    await _tap(tester, find.byKey(const Key('plan-stamp')));
    await _shot(tester, 'plan-07-applied');
    await _tap(tester, find.byKey(const Key('plan-won')));
    await _shot(tester, 'plan-08-won');
    await _tap(tester, find.byKey(const Key('plan-stamp')));
    await _tap(tester, find.byKey(const Key('plan-stamp')));
    await _shot(tester, 'plan-09-ticketed');
    await _tap(tester, find.byKey(const Key('plan-pon')), after: 3.5);
    await _shot(tester, 'plan-10-stamped');
    _count('plan');
    await _tap(tester, find.byKey(const Key('stamped-close')).last, after: 1.5);
    await _shot(tester, 'plan-11-stub-book');
    await _tap(tester, find.text('予定'));
    await _shot(tester, 'plan-12-plans-after');
  });

  // 仕事 4：落選したとき
  testWidgets('lost', (tester) async {
    if (!_run('lost')) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final plans = TheaterPlans();
    await _start(tester, plans: plans, prefs: {
      'log_flow_first_done': true,
      'theater_plans_v1':
          '[{"id":"w1","title":"まよなかの郵便局","watchOn":"${today.add(const Duration(days: 30)).toIso8601String()}","done":2,"startedAt":0,"lost":false,"createdAt":"${today.toIso8601String()}"}]',
    });
    await _tap(tester, find.text('予定'));
    await _tap(tester, find.byKey(const Key('plan-add')));
    await _type(tester, find.byKey(const Key('plan-title')), 'しろい灯台の歌');
    _hideKeyboard();
    await _tap(tester, find.byKey(const Key('plan-day')));
    await _pickTodayInPicker(tester);
    await _tap(tester, find.byKey(const Key('plan-done-1')));
    await _shot(tester, 'lost-01-sheet');
    await _tap(tester, find.byKey(const Key('plan-save')), after: 1.5);
    await _shot(tester, 'lost-02-added');
    final card = find.byKey(Key('plan-card-${plans.active.firstWhere((p) => p.title == 'しろい灯台の歌').id}'));
    await _tap(tester, find.descendant(of: card, matching: find.byKey(const Key('plan-lost'))));
    await _shot(tester, 'lost-03-lost');
    _count('lost');
    await _tap(tester, find.byKey(const Key('plan-remove')));
    await _shot(tester, 'lost-04-removed');
    debugPrint('LOTTERY ${plans.lotteryOf(today.year)}');
  });

  // 仕事 5：記録を直す・消す（データが溜まった状態）
  testWidgets('edit', (tester) async {
    if (!_run('edit')) return;
    final log = TheaterLog();
    await _start(tester, log: log, prefs: {'log_flow_first_done': true, 'theater_log': _encode(_heavyRows())});
    await _shot(tester, 'edit-01-story');
    await _tap(tester, find.byKey(const Key('log-view-toggle')));
    await _shot(tester, 'edit-02-list');
    await tester.drag(find.byKey(const Key('log-list')), const Offset(0, -600));
    await _wait(tester, 0.8);
    await _shot(tester, 'edit-03-list-scrolled');
    await _toTop(tester, const Key('log-list'));
    await _tap(tester, find.byKey(const Key('log-calendar-toggle')));
    await _shot(tester, 'edit-04-calendar');
    await _tap(tester, find.byKey(const Key('log-calendar-toggle')));
    await _type(tester, find.byKey(const Key('log-search')), '灯台');
    await _shot(tester, 'edit-05-search');
    _hideKeyboard();
    _taps = 0;
    // 探して 1 本開いて直す
    await _type(tester, find.byKey(const Key('log-search')), 'まよなか');
    _hideKeyboard();
    await _wait(tester, 0.5);
    await _tap(tester, find.textContaining('まよなかの郵便局').first);
    await _shot(tester, 'edit-06-story-open');
    await _tap(tester, find.byKey(const Key('story-edit')));
    await _shot(tester, 'edit-07-edit');
    await _tap(tester, find.byKey(const Key('star-5')));
    await _tap(tester, find.byKey(const Key('log-save')), after: 1.2);
    await _shot(tester, 'edit-08-saved');
    _count('edit-fix');
    // 直しかけて保存せずに閉じる
    await _tap(tester, find.byKey(const Key('story-edit')));
    await tester.scrollUntilVisible(find.byKey(const Key('log-note')), 300, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await _type(tester, find.byKey(const Key('log-note')), '書きかけの感想。保存せずに閉じたらどうなる？');
    await _shot(tester, 'edit-09-note-keyboard');
    _hideKeyboard();
    await _tap(tester, find.byTooltip(MaterialLocalizations.of(tester.element(find.byType(Scaffold).last)).closeButtonTooltip));
    await _shot(tester, 'edit-10-closed-unsaved');
    await _tap(tester, find.byKey(const Key('edit-discard')));
    await _shot(tester, 'edit-10b-discarded');
    debugPrint('UNSAVED-NOTE-KEPT ${log.entries.any((e) => e.note.contains('書きかけ'))}');
    // 消す
    _taps = 0;
    await _tap(tester, find.byKey(const Key('story-edit')));
    // 削除は編集の画面のいちばん下。下まで送る（1 操作に数える）
    await tester.scrollUntilVisible(find.text('この記録を削除'), 400, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    _taps++;
    await _wait(tester, 0.6);
    await _shot(tester, 'edit-10c-bottom');
    await _tap(tester, find.text('この記録を削除'));
    await _shot(tester, 'edit-11-delete-confirm');
    await _tap(tester, find.text('削除'));
    await _shot(tester, 'edit-12-deleted');
    _count('edit-delete');
  });

  // 仕事 6：年と推しのまとめ・劇場スタンプ・みんな（データが溜まった状態）
  testWidgets('summary', (tester) async {
    if (!_run('summary')) return;
    await _start(tester, prefs: {'log_flow_first_done': true, 'theater_log': _encode(_heavyRows())});
    await _tap(tester, find.text('まとめ'), after: 3.0);
    await _shot(tester, 'summary-01-year');
    await tester.drag(find.byKey(const Key('summary-list')), const Offset(0, -500));
    await _wait(tester, 1.0);
    await _shot(tester, 'summary-02-year-scrolled');
    await tester.drag(find.byKey(const Key('summary-list')), const Offset(0, -700));
    await _wait(tester, 1.0);
    await _shot(tester, 'summary-03-stamps');
    await tester.drag(find.byKey(const Key('summary-list')), const Offset(0, -700));
    await _wait(tester, 1.0);
    await _shot(tester, 'summary-04-stampbook');
    await _toTop(tester, const Key('summary-list'));
    await _tap(tester, find.byKey(const Key('summary-view-oshi')), after: 2.5);
    await _shot(tester, 'summary-05-oshi');
    await _toTop(tester, const Key('summary-list'));
    await _tap(tester, find.byKey(const Key('summary-prev-year')), after: 2.0);
    await _shot(tester, 'summary-06-prev-year');
    await _tap(tester, find.byKey(const Key('summary-view-year')), after: 1.0);
    final tokyo = find.byKey(const Key('pref-東京都'));
    if (tokyo.evaluate().isNotEmpty) {
      await _tap(tester, tokyo, after: 1.5);
      await _shot(tester, 'summary-07-venue-list');
      await tester.pageBack();
      await _wait(tester, 1.0);
    }
    await _tap(tester, find.text('みんな'), after: 4.0);
    await _shot(tester, 'summary-08-feed');
  });

  // 仕事 7：前の版（タブが 半券帳・みんな・スタンプ の 3 つ）から来た人
  testWidgets('upgrade', (tester) async {
    if (!_run('upgrade')) return;
    // 前の版の形の記録（推し・遠征・グッズの欄がない）
    final old = [
      for (final r in _heavyRows().take(9))
        {for (final k in ['id', 'title', 'watchedOn', 'playId', 'author', 'group', 'venue', 'rating', 'note', 'showTime', 'seat', 'price', 'photos', 'productionId', 'visibility', 'hidden', 'dirty', 'deleted', 'onServer']) k: r[k]},
    ];
    await _start(tester, prefs: {'log_flow_first_done': true, 'theater_log': _encode(old)});
    await _shot(tester, 'upgrade-01-launch');
    // スタンプを探す：前は 3 つめのタブ
    await _tap(tester, find.text('まとめ'), after: 3.0);
    await _shot(tester, 'upgrade-02-summary');
    await tester.drag(find.byKey(const Key('summary-list')), const Offset(0, -900));
    await _wait(tester, 1.0);
    await _shot(tester, 'upgrade-03-stamps-found');
    await _tap(tester, find.text('予定'));
    await _shot(tester, 'upgrade-04-plans');
    await _tap(tester, find.text('みんな'), after: 3.0);
    await _shot(tester, 'upgrade-05-feed');
    shellTab.value = 0;
    await _wait(tester, 1.0);
  });

  // 最後に流す：「チケットを撮る」を押したときのカメラの許可の画面（一度出ると、閉じるまで後の画面に重なるため）
  testWidgets('camera', (tester) async {
    if (!_run('camera')) return;
    await _start(tester);
    await _tap(tester, find.byKey(const Key('first-stub')));
    await _tap(tester, find.byKey(const Key('scan-camera')), after: 2.5);
    await _shot(tester, 'zcamera-01-permission');
  });
}

String _encode(List<Map<String, Object?>> rows) => jsonEncode(rows);
