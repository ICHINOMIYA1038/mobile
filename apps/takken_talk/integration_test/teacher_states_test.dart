import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:takken_talk/api/client.dart';
import 'package:takken_talk/config.dart';
import 'package:takken_talk/main.dart';
import 'package:takken_talk/state/app_state.dart';
import 'package:takken_talk/today.dart';
import 'package:takken_talk/widgets/teacher.dart';

/// めったに出ない先生の表情（今日の分おわり・今日の上限）を撮る。
/// 手元のサイトの USER_DAILY_TURN_CAP=2 で、tool/first_lesson_shots.sh と同じように SHOT の行で撮る
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, [int seconds = 4]) async {
    for (var i = 0; i < seconds * 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Finder mood(TeacherMood m) => find.byWidgetPredicate((w) => w is TeacherAvatar && w.mood == m);

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t, 1);
    debugPrint('SHOT $name');
    await settle(t, 3);
  }

  testWidgets('今日の分おわりは笑顔、上限は眠っている顔', (t) async {
    expect(AppConfig.apiBase, contains('localhost'), reason: '本番に向けて動かさない');
    final api = ApiClient();
    await api.forgetUser();
    final state = AppState(api);
    await Today.markOnboarded();
    await state.init();
    final d = (await Today.load(api, state.home!))!;
    for (final x in d.questions) {
      d.answers[x['id'] as String] = {'answer': true, 'correct': true};
    }
    await d.save();
    await t.pumpWidget(AppScope(state: state, child: const App()));
    await settle(t);
    expect(mood(TeacherMood.joy), findsOneWidget);
    await shot(t, 'done');

    await t.tap(find.widgetWithText(FilledButton, '先生と話す'));
    await settle(t, 8);
    for (var i = 0; i < 4 && mood(TeacherMood.sleep).evaluate().isEmpty; i++) {
      final f = t.widget<TextField>(find.byType(TextField).first);
      f.controller!.text = 'つづけて';
      f.onChanged?.call('つづけて');
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, '送る'), warnIfMissed: false);
      await settle(t, 12);
    }
    expect(mood(TeacherMood.sleep), findsOneWidget);
    await t.ensureVisible(mood(TeacherMood.sleep));
    await shot(t, 'limit');
  });
}
