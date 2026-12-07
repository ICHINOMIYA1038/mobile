// 操作性の確かめ。初めて入れた人（データ空）になって、利用者の仕事を 1 操作ずつ進め、画面を撮る。
// 撮り方は screenshots_test と同じ（tmp にマーカーを置き、外の常駐プロセスが simctl で撮る）。
// 広告は読まない。タイマーは clock をずらして早送りする（10 分待たない）。
//
//   flutter test integration_test/usability_test.dart -d <UDID> \
//     --dart-define=DEVICE=pro --dart-define=VARIANTS=base,dark
//
// 条件: base（ふつう）・dark（ダークモード）・large（文字 1.35 倍）・land（横向き。iPad 用）。
// 入力欄の無いアプリなので、キーボードの条件は無い。
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:etude_generator/data/ad_service.dart';
import 'package:etude_generator/data/favorites_repository.dart';
import 'package:etude_generator/data/prompt_generator.dart';
import 'package:etude_generator/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _device = String.fromEnvironment('DEVICE', defaultValue: 'pro');
const _only = String.fromEnvironment('VARIANTS', defaultValue: 'base');

/// 早送りのぶん。clock.now() にだけ効く。
Duration _skip = Duration.zero;

/// 実時間で待ちながら画面を描き続ける。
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
    if (job.isNotEmpty) debugPrint('TAPS $_device/$variant/$job = $taps');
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

  /// 文字で探して押す（見えるところまで送る）。
  Future<void> tapText(
    WidgetTester tester,
    String text, {
    double after = 0.9,
    bool contains = false,
  }) async {
    Finder f() => contains ? find.textContaining(text) : find.text(text);
    if (f().evaluate().isEmpty &&
        find.byType(Scrollable).evaluate().isNotEmpty) {
      for (final delta in [150.0, -150.0]) {
        try {
          await tester.scrollUntilVisible(
            f(),
            delta,
            scrollable: find.byType(Scrollable).last,
            maxScrolls: 40,
          );
          break;
        } catch (e) {
          debugPrint('SCROLL FAIL $text ($delta)');
        }
      }
    }
    await tester.ensureVisible(f().last);
    await _wait(tester, 0.25);
    taps++;
    await tester.tap(f().last, warnIfMissed: false);
    await _wait(tester, after);
  }

  Future<void> tapFinder(
    WidgetTester tester,
    Finder f, {
    double after = 0.9,
  }) async {
    taps++;
    await tester.tap(f, warnIfMissed: false);
    await _wait(tester, after);
  }

  Future<void> back(WidgetTester tester, {double after = 0.9}) async {
    taps++;
    await tester.pageBack();
    await _wait(tester, after);
  }
}

Future<void> _scrollBy(WidgetTester tester, double by) async {
  await tester.drag(
    find.byType(Scrollable).first,
    Offset(0, -by),
    warnIfMissed: false,
  );
  await _wait(tester, 0.5);
}

/// 役を全員分引いて、配役を終える。1 人目の役と配役完了を撮る。
Future<void> _drawAll(
  WidgetTester tester,
  _Shooter s, {
  bool shots = true,
}) async {
  if (find.text('わかりました').evaluate().isNotEmpty) {
    if (shots) await s.shoot(tester, 'role_intro');
    await s.tapText(tester, 'わかりました');
  }
  for (var i = 0; i < 4; i++) {
    final draw = find.textContaining('の役を引く');
    if (draw.evaluate().isEmpty) break;
    if (shots && i == 0) await s.shoot(tester, 'role_before');
    await s.tapFinder(tester, draw);
    if (shots && i == 0) await s.shoot(tester, 'role_revealed');
    final next = find.text('次の人へ').evaluate().isNotEmpty ? '次の人へ' : '配役完了';
    await s.tapText(tester, next);
  }
  if (shots) await s.shoot(tester, 'role_ready');
}

class _Variant {
  const _Variant(
    this.name, {
    this.textScale = 1.0,
    this.dark = false,
    this.landscape = false,
  });
  final String name;
  final double textScale;
  final bool dark;
  final bool landscape;
}

const _variants = [
  _Variant('base'),
  _Variant('dark', dark: true),
  _Variant('large', textScale: 1.35),
  _Variant('land', landscape: true),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final enabled = _only.split(',');
  for (final v in _variants) {
    if (!enabled.contains(v.name)) continue;
    testWidgets('usability ${v.name}', (tester) async {
      _skip = Duration.zero;
      await withClock(
        Clock(() => DateTime.now().add(_skip)),
        () => _run(tester, v),
      );
    });
  }
}

Future<void> _run(WidgetTester tester, _Variant v) async {
  AdService.disableForTests = true;
  SharedPreferences.setMockInitialValues({});
  final dispatcher = tester.platformDispatcher;
  dispatcher.platformBrightnessTestValue = v.dark
      ? Brightness.dark
      : Brightness.light;
  dispatcher.textScaleFactorTestValue = v.textScale;
  addTearDown(() {
    dispatcher.clearPlatformBrightnessTestValue();
    dispatcher.clearTextScaleFactorTestValue();
  });
  await SystemChrome.setPreferredOrientations([
    v.landscape
        ? DeviceOrientation.landscapeLeft
        : DeviceOrientation.portraitUp,
  ]);

  await tester.pumpWidget(const EtudeApp());
  await _wait(tester, 2.0);
  final s = _Shooter(v.name);

  // ── 仕事 1: 初めて入れて、30 分の進行表を組む ──
  s.startJob('j1plan');
  await s.shoot(tester, 'first_open');
  await s.tapText(tester, '45分');
  await s.shoot(tester, 'len45');
  await s.tapText(tester, '30分');
  // A 組を 4 人・コメディ・5 分に。
  await s.tapText(tester, 'エチュード A組');
  await s.shoot(tester, 'edit_sheet');
  await s.tapText(tester, '4人');
  await s.tapText(tester, 'コメディ');
  await s.tapText(tester, '5分');
  await s.shoot(tester, 'edit_changed');
  // シートの外側（上の暗い所）を押して閉じる。
  s.taps++;
  await tester.tapAt(const Offset(30, 120));
  await _wait(tester, 0.9);
  await s.shoot(tester, 'after_edit');
  // 組を足す → C 組を外す。
  await s.tapText(tester, 'エチュードを足す');
  await s.shoot(tester, 'added_c');
  await s.tapText(tester, 'エチュード C組');
  await s.tapText(tester, 'この行を外す');
  await s.shoot(tester, 'removed_c');
  // 30 分のまま組み直す前に 45 分を押してみる（手を入れた後）。
  await s.tapText(tester, '45分');
  await s.shoot(tester, 'len45_after_edit');
  if (find.text('やめる').evaluate().isNotEmpty) {
    await s.tapText(tester, 'やめる');
  } else {
    await s.tapText(tester, '30分');
  }
  s.endJob();

  // 「外しました」のお知らせが消えるのを待つ（下のボタンに重なるため）。
  await _wait(tester, 3.0);

  // ── 仕事 2: ウォームアップを進めて済にする ──
  s.startJob('j2warmup');
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
  await _wait(tester, 0.4);
  await s.tapText(tester, '始める：名前回し');
  await s.shoot(tester, 'running');
  _skip += const Duration(minutes: 3);
  await _wait(tester, 1.2);
  await s.shoot(tester, 'time_up');
  await s.tapText(tester, '済んだ：次へ');
  await s.shoot(tester, 'done_one');
  await s.tapText(tester, '始める：ワンワード・ストーリー', contains: true);
  await s.tapText(tester, '済んだ：次へ');
  await s.shoot(tester, 'done_two');
  s.endJob();

  // ── 仕事 3: お題と縛りのテープを貼る・はがす ──
  s.startJob('j3ties');
  await s.tapText(tester, 'A組のお題を引く', contains: true);
  await s.shoot(tester, 'tie_first');
  await s.tapText(tester, '＋ 縛りをもう 1 枚');
  await s.shoot(tester, 'tie_one');
  await s.tapText(tester, '＋ 縛りをもう 1 枚');
  await s.tapText(tester, '＋ 縛りをもう 1 枚');
  await s.shoot(tester, 'tie_max');
  // 2 枚目のテープを押してはがす。
  final tapes = find.bySemanticsLabel(RegExp('タップで外す'));
  if (tapes.evaluate().length >= 2) {
    await s.tapFinder(tester, tapes.at(1));
  }
  await s.shoot(tester, 'tie_peeled');
  // お題の札を押して全文を見る。
  await s.tapFinder(tester, find.textContaining('状況').first);
  await s.shoot(tester, 'card_expanded');
  // 一度進行表に戻って、もう一度開く（貼ったテープが残っているか）。
  await s.back(tester);
  await s.shoot(tester, 'plan_after_back');
  await s.tapText(tester, 'A組のお題を引く', contains: true);
  await s.shoot(tester, 'tie_reopened');
  s.endJob();

  // ── 仕事 4: 役を引く ──
  s.startJob('j4roles');
  await s.tapText(tester, '役を配る');
  await _drawAll(tester, s);
  s.endJob();

  // ── 仕事 5: 公演モードで幕を開け、タイマーを回し終える ──
  s.startJob('j5show');
  await s.tapText(tester, '公演モードで始める');
  await s.shoot(tester, 'curtain_closed');
  await s.tapText(tester, '幕を開けてスタート', after: 1.6);
  await s.shoot(tester, 'running');
  await s.tapText(tester, '一時停止');
  await s.shoot(tester, 'paused');
  await s.tapText(tester, '再開');
  _skip += const Duration(minutes: 20);
  await _wait(tester, 2.0);
  await s.shoot(tester, 'ended');
  await s.tapText(tester, '種明かし');
  s.endJob();

  // ── 仕事 6: 振り返り → 進行表へ → B 組はふつうの実演 → 最後の振り返りまで ──
  s.startJob('j6reflect');
  await s.shoot(tester, 'reflection_top');
  await _scrollBy(tester, 500);
  await s.shoot(tester, 'reflection_bottom');
  await s.tapText(tester, '進行表に戻る');
  await s.shoot(tester, 'plan_a_done');
  await s.tapText(tester, 'B組のお題を引く', contains: true);
  await s.tapText(tester, '役を配る');
  await _drawAll(tester, s, shots: false);
  await s.tapText(tester, 'エチュードを始める');
  await s.shoot(tester, 'performance');
  await _scrollBy(tester, 500);
  await s.shoot(tester, 'performance_bottom');
  await s.tapText(tester, '終了する');
  await s.tapText(tester, '進行表に戻る');
  await s.shoot(tester, 'plan_b_done');
  await s.tapText(tester, '始める：振り返り');
  await s.tapText(tester, '済んだ：次へ', after: 0.4);
  await s.shoot(tester, 'all_done', settle: 0.3);
  await _wait(tester, 1.5);
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
  await s.shoot(tester, 'all_done_bottom');
  s.endJob();

  // ── 仕事 7: お題だけ引きたい（前の版から来た人）──
  s.startJob('j7quick');
  await s.tapText(tester, 'おつかれさまでした：もう一度');
  await s.shoot(tester, 'plan_again');
  await s.tapFinder(tester, find.byTooltip('お題を引く'));
  await s.shoot(tester, 'generator');
  await s.tapText(tester, 'お題をつくる', contains: true);
  await s.shoot(tester, 'generated');
  await _scrollBy(tester, 500);
  await s.shoot(tester, 'generated_bottom');
  await s.tapFinder(tester, find.byTooltip('お気に入りに追加'));
  await s.tapFinder(tester, find.byTooltip('進行表に入れる'));
  await s.shoot(tester, 'added_to_plan');
  await s.tapText(tester, 'このエチュードを実行する');
  await s.shoot(tester, 'quick_ties');
  await s.tapText(tester, '役を配る');
  await _drawAll(tester, s, shots: false);
  await s.tapText(tester, '公演モードで始める');
  await s.tapText(tester, '幕を開けてスタート', after: 1.6);
  _skip += const Duration(minutes: 20);
  await _wait(tester, 2.0);
  await s.tapText(tester, '種明かし');
  await _scrollBy(tester, 600);
  await s.shoot(tester, 'quick_reflection');
  await s.tapText(tester, '新しいお題を作る');
  await s.shoot(tester, 'back_to_generator');
  await s.tapFinder(tester, find.byTooltip('お気に入り'));
  await s.shoot(tester, 'favorites');
  await s.back(tester);
  await s.back(tester);
  await s.shoot(tester, 'plan_with_added');
  s.endJob();

  // ── 仕事 8: データが溜まった状態（組 20 本・お気に入り 22 件）──
  s.startJob('j8many');
  for (var i = 0; i < 17; i++) {
    await tester.ensureVisible(find.text('エチュードを足す'));
    await tester.tap(find.text('エチュードを足す'));
    await tester.pump(const Duration(milliseconds: 80));
  }
  await _wait(tester, 1.0);
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
  await s.shoot(tester, 'many_top');
  await _scrollBy(tester, 900);
  await s.shoot(tester, 'many_mid');
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
  await s.shoot(tester, 'many_bottom');
  final gen = PromptGenerator();
  await FavoritesRepository().save([
    for (var i = 0; i < 22; i++)
      gen.generate(
        players: 2 + i % 3,
        genre: PromptGenerator.genres[i % 5],
        durationMinutes: PromptGenerator.durations[i % 4],
      ),
  ]);
  await s.tapFinder(tester, find.byTooltip('お題を引く'));
  await s.tapFinder(tester, find.byTooltip('お気に入り'));
  await s.shoot(tester, 'favorites_many');
  await _scrollBy(tester, 1500);
  await s.shoot(tester, 'favorites_many_mid');
  s.endJob();

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
}
