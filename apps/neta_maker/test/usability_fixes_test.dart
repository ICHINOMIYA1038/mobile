import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/ui/screens/party_input_screen.dart';
import 'package:neta_maker/ui/screens/party_screen.dart';
import 'package:neta_maker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 操作性の確かめ（2026-12-07）で見つけた不具合の再発を防ぐ。
void main() {
  // iPhone SE（第 3 世代）の画面。キーボード（約 260pt）が出た状態も作る。
  void se(WidgetTester tester, {bool keyboard = false}) {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    if (keyboard) {
      tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 2);
    }
    addTearDown(tester.view.reset);
  }

  Future<void> openPartyInput(WidgetTester tester) async {
    await tester.pumpWidget(const NetaMakerApp());
    await tester.pump(const Duration(seconds: 1));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(builder: (_) => const PartyInputScreen()),
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('キーボードが出ていても、最近の名前を押して仲間に足せる', (tester) async {
    SharedPreferences.setMockInitialValues({
      'neta_maker_recent_names_v1': ['いちか', 'とうま', 'ゆうと'],
    });
    se(tester, keyboard: true);
    await openPartyInput(tester);

    final chip = find.widgetWithText(ActionChip, 'いちか');
    final chipRect = tester.getRect(chip);
    final goRect = tester.getRect(find.byKey(const Key('partyGo')));
    expect(chipRect.bottom, lessThan(goRect.top), reason: 'ボタンの陰に入らない');
    // ボタンより上で、入力欄のある画面の中に見えている。
    expect(chipRect.top, greaterThan(0));

    await tester.tap(chip);
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('partyName0')))
          .controller!
          .text,
      'いちか',
    );
  });

  testWidgets('仲間が 2 人に満たないまま押すと、理由を出して進まない', (tester) async {
    SharedPreferences.setMockInitialValues({});
    se(tester);
    await openPartyInput(tester);

    expect(find.byKey(const Key('partyShortHint')), findsNothing);
    await tester.enterText(find.byKey(const Key('partyName0')), 'さくら');
    await tester.tap(find.byKey(const Key('partyGo')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('名前を 2 人以上入れてください'), findsOneWidget);
    expect(find.byType(PartyScreen), findsNothing);

    // 同じ名前を 2 回入れても 1 人と数える（案内は残る）。
    await tester.enterText(find.byKey(const Key('partyName1')), 'さくら');
    await tester.tap(find.byKey(const Key('partyGo')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('partyShortHint')), findsOneWidget);

    // 2 人そろえば案内は消え、結果へ進む。
    await tester.enterText(find.byKey(const Key('partyName1')), 'いちか');
    await tester.pump();
    expect(find.byKey(const Key('partyShortHint')), findsNothing);
    await tester.tap(find.byKey(const Key('partyGo')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(PartyScreen), findsOneWidget);
  });

  testWidgets('小さい画面・大きな文字でも、4 人のパーティの結果でボタンが送らずに見える', (tester) async {
    SharedPreferences.setMockInitialValues({});
    se(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const NetaMakerApp());
    await tester.pump(const Duration(seconds: 1));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const PartyScreen(names: ['アレクサンドリーナ三世', 'いちか', 'とうま', 'ゆうと']),
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));

    for (final label in ['画像で保存・共有', '入れ替える']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.bottom, lessThanOrEqualTo(667), reason: '$label が画面の中');
    }
  });

  testWidgets('キーボードが出ていても、最近の名前で埋めた欄が見える所まで送られる', (tester) async {
    SharedPreferences.setMockInitialValues({
      'neta_maker_recent_names_v1': ['いちか', 'とうま', 'ゆうと', 'こはる'],
    });
    se(tester, keyboard: true);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openPartyInput(tester);

    for (final n in ['いちか', 'とうま', 'ゆうと']) {
      await tester.tap(find.widgetWithText(ActionChip, n));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
    }
    final goTop = tester.getRect(find.byKey(const Key('partyGo'))).top;
    final field = tester.getRect(find.byKey(const Key('partyName2')));
    expect(field.bottom, lessThanOrEqualTo(goTop), reason: '3 人目の欄がボタンの陰に入らない');
  });
}
