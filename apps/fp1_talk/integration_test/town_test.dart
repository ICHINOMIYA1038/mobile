// 2.0 の「きょうのクイズ」の画面を、初めて開いた人として通しで触って撮る（tool/first_lesson_shots.sh に TEST=town_test）。
// 本物の返答で見るために本番へつなぐ。作るのは匿名の学習者1人だけで、最後に学習データごと消す。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fp1_talk/ads/ad_service.dart';
import 'package:fp1_talk/api/client.dart';
import 'package:fp1_talk/main.dart';
import 'package:fp1_talk/screens/town/town_data.dart';
import 'package:fp1_talk/state/app_state.dart';
import 'package:fp1_talk/ui_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester t, int ms) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 900);
    debugPrint('SHOT $name');
    await Future<void>.delayed(const Duration(milliseconds: 2500));
  }

  Future<void> until(WidgetTester t, bool Function() ok, {int seconds = 60}) async {
    for (var i = 0; i < seconds * 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
      if (ok()) return;
    }
    await shot(t, 'failed');
    fail('待っても出なかった');
  }

  bool has(Finder f) => f.evaluate().isNotEmpty;

  /// 画面の外にあれば寄せてから押す（文字を大きくした設定では、答えるボタンが下に回る）
  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(f.first);
  }

  testWidgets('きょうのクイズ: 最初の問い → 6回 → 終わりの画面 → 試験日 → ホーム', (t) async {
    await (await SharedPreferences.getInstance()).clear();
    AdService.instance.markLaunched();
    final api = ApiClient();
    await api.forgetUser();
    final state = AppState(api);
    await t.pumpWidget(AppScope(state: state, child: const App()));
    state.init();
    try {
      await until(t, () => has(find.text('もらえる')));
      await shot(t, '01_first');
      await press(t, find.text('もらえる'));
      await wait(t, 300);
      final finish = find.byKey(const ValueKey('town_finish'));
      // 数に入らない返事（ヒントなど）が挟まることがあるので、終えるボタンが出るまで多めに回す
      for (var i = 1; i <= TownDay.goal + 4; i++) {
        await until(t, () => !has(find.text('考えています')) && (has(find.text('わからない')) || has(find.text('○ 正しい')) || has(find.text('つぎへ')) || has(finish)));
        await shot(t, '02_talk$i');
        if (has(finish)) break;
        if (has(find.text('○ 正しい'))) {
          await press(t, find.text(i.isEven ? '○ 正しい' : '× 誤り'));
        } else if (has(find.text('わからない'))) {
          // 「わからない」の1つ前（最後の選択肢）を選ぶ
          final all = t.widgetList<Text>(find.byType(Text)).map((w) => w.data).toList();
          await press(t, find.text(all[all.indexOf('わからない') - 1]!).last);
        } else {
          await press(t, find.text('つぎへ'));
        }
        await wait(t, 300);
      }
      await press(t, finish);
      await until(t, () => has(find.byKey(const ValueKey('town_end_done'))));
      await shot(t, '03_end');
      await press(t, find.byKey(const ValueKey('town_end_done')));
      await wait(t, 800);
      await shot(t, '04_date');
      await press(t, find.byKey(const ValueKey('onboarding_next')));
      await until(t, () => has(find.byKey(const ValueKey('town_start'))));
      await wait(t, 1500);
      await shot(t, '05_home');
      await press(t, find.byKey(const ValueKey('town_start')));
      await wait(t, 3500);
      await shot(t, '05b_resume');
      await press(t, find.byIcon(Icons.close));
      await wait(t, 2000);
      await t.ensureVisible(find.byKey(const ValueKey('town_map')));
      await t.pump();
      await press(t, find.byKey(const ValueKey('town_map')));
      await wait(t, 800);
      await shot(t, '06_map');
      await press(t, find.byKey(const ValueKey('building_ch01')));
      await wait(t, 800);
      await shot(t, '07_building');
      // 小さい画面・大きい文字ではシートが画面いっぱいになり、外側を押して閉じられない。ホームに戻るまで「戻る」をくり返す
      for (var i = 0; i < 3 && find.byKey(const ValueKey('town_more')).evaluate().isEmpty; i++) {
        await t.binding.handlePopRoute();
        await wait(t, 600);
      }
      await t.ensureVisible(find.byKey(const ValueKey('town_more')));
      await t.pump();
      await press(t, find.byKey(const ValueKey('town_more')));
      await wait(t, 800);
      await shot(t, '08_more');
      await press(t, find.byKey(const ValueKey('more_classic')));
      await wait(t, 1500);
      expect(UiModeStore.isTown, isFalse);
      await shot(t, '09_classic');
      await press(t, find.text('設定'));
      await wait(t, 2500);
      await shot(t, '10_settings');
    } finally {
      await api.deleteMe();
      debugPrint('DELETED');
    }
  }, timeout: const Timeout(Duration(minutes: 12)));
}
