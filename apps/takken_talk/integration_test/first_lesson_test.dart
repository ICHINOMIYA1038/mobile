// 初めて開いた人の最初の会話を通しで触り、画面を撮る。「SHOT 名前」で tool/first_lesson_shots.sh が撮影する。
// 本番には向けない: 手元のサイト（pairof-shikaku の pnpm dev）で、毎回新しい匿名の学習者を作る。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:takken_talk/ads/ad_service.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/config.dart';
import 'package:takken_talk/main.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/widgets/teacher.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> until(WidgetTester t, bool Function() ok, {int seconds = 40}) async {
    for (var i = 0; i < seconds * 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
      if (ok()) return;
    }
    debugPrint('SHOT failed');
    await Future<void>.delayed(const Duration(seconds: 3));
    fail('待っても出なかった');
  }

  Future<void> shot(WidgetTester t, String name) async {
    await t.pump(const Duration(milliseconds: 800));
    debugPrint('SHOT $name');
    await Future<void>.delayed(const Duration(seconds: 3));
  }

  testWidgets('開いてすぐ先生が話しかけ、答えると返ってくる', (t) async {
    expect(AppConfig.apiBase, isNot(contains('pairof.jp')), reason: '本番には向けない');
    (await SharedPreferences.getInstance()).clear();
    AdService.instance.markLaunched();
    final state = AppState(ApiClient());
    await t.pumpWidget(AppScope(state: state, child: const App()));
    final sw = Stopwatch()..start();
    state.init();
    await until(t, () => find.text('○ 正しい').evaluate().isNotEmpty);
    debugPrint('MS 最初の問いかけまで ${sw.elapsedMilliseconds}');
    expect(find.byType(TeacherAvatar), findsWidgets);
    await shot(t, '1_hello');
    // 最初の画面に札が全部見えている（スクロールしなくても答えられる）
    expect(t.getBottomRight(find.text('× 誤り')).dy, lessThan(t.getTopLeft(find.byType(TextField)).dy - 50));
    await t.tap(find.text('× 誤り'));
    sw.reset();
    await until(t, () => find.text('わからない').evaluate().isNotEmpty && find.text('いる').evaluate().isNotEmpty);
    debugPrint('MS 返答の終わりまで ${sw.elapsedMilliseconds}');
    await t.pump(const Duration(seconds: 2));
    await shot(t, '2_reply');
    await t.ensureVisible(find.text('いる'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('いる'));
    await t.pump(const Duration(seconds: 15));
    await shot(t, '3_next');
    await t.tap(find.text('ホームへ'));
    await t.pump(const Duration(seconds: 1));
    await shot(t, '4_date');
    await t.tap(find.text('次へ'));
    await t.pump(const Duration(seconds: 2));
    await shot(t, '5_amount');
    await t.tap(find.text('ホームへ'));
    await until(t, () => find.byKey(const ValueKey('home_teacher')).evaluate().isNotEmpty);
    await t.pump(const Duration(seconds: 2));
    await shot(t, '6_home');
    await t.tap(find.byKey(const ValueKey('home_teacher')));
    await until(t, () => find.textContaining('はじめまして').evaluate().isNotEmpty || find.byType(TeacherAvatar).evaluate().isNotEmpty);
    await t.pump(const Duration(seconds: 2));
    await shot(t, '7_resume');
  });
}
