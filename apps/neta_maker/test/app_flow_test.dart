import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neta_maker/logic/phrase_break.dart';
import 'package:neta_maker/logic/name_card.dart';
import 'package:neta_maker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 紙吹雪・カードの回転は時間で動くので、pumpAndSettle ではなく十分な時間を進める。
Future<void> _settle(WidgetTester tester, [int ms = 900]) async {
  await tester.pump();
  await tester.pump(Duration(milliseconds: ms));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // iPhone 15 ぐらいの画面で確かめる。
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('名前を入れてカードを引くと、裏から表に返ってボタンが出る', (tester) async {
    phone(tester);
    await tester.pumpWidget(const NetaMakerApp());
    await _settle(tester);

    expect(find.text('二つ名メーカー'), findsWidgets);

    // 空欄のままだと進まない。
    await tester.tap(find.byKey(const Key('goButton')));
    await _settle(tester);
    expect(find.text('名前を入れてください'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'たろう');
    await tester.tap(find.byKey(const Key('goButton')));
    await _settle(tester, 400);

    // 回っている間、ボタンは透明で押せない。
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.text('画像で保存・共有'),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity,
      0,
    );
    await _settle(tester, 3200);
    await _settle(tester, 1400); // SSR の紙吹雪が消えるまで

    final card = NameCard.forName('たろう');
    expect(find.byKey(const Key('tradingCard')), findsOneWidget);
    expect(find.text(keepPhrases(card.zensei.answer)), findsOneWidget);
    expect(find.text(card.rarity.label), findsOneWidget);

    // 友達も引く → 最初の画面に戻り、最近の名前に残る。
    await tester.tap(find.text('友達も引く'));
    await _settle(tester);
    expect(find.widgetWithText(ActionChip, 'たろう'), findsOneWidget);
  });

  testWidgets('前世だけ: もう一度で結果が変わり、同じ名前なら最初は同じ', (tester) async {
    phone(tester);
    await tester.pumpWidget(const NetaMakerApp());
    await _settle(tester);

    Future<String> answer() async => tester
        .widget<Text>(find.byKey(const Key('resultAnswer')))
        .semanticsLabel!;

    await tester.tap(find.text('前世だけ'));
    await tester.enterText(find.byType(TextField), '花子');
    await tester.tap(find.byKey(const Key('goButton')));
    await _settle(tester);

    final first = await answer();
    expect(first, NameCard.forName('花子').zensei.answer);

    var changed = false;
    for (var i = 0; i < 5 && !changed; i++) {
      await tester.tap(find.text('もう一度'));
      await _settle(tester);
      changed = await answer() != first;
    }
    expect(changed, isTrue);
  });

  testWidgets('パーティ診断: 2 人入れると編成と一言が出る', (tester) async {
    phone(tester);
    await tester.pumpWidget(const NetaMakerApp());
    await _settle(tester);

    await tester.tap(find.text('パーティ診断'));
    await tester.enterText(find.byType(TextField), 'けんた');
    await tester.tap(find.byKey(const Key('goButton')));
    await _settle(tester);

    expect(find.byKey(const Key('partyName0')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('partyName1')), 'はなこ');
    await tester.tap(find.byKey(const Key('partyGo')));
    await _settle(tester, 1600);

    expect(find.text('パーティ編成'), findsOneWidget);
    expect(find.byKey(const Key('partyVerdict')), findsOneWidget);
    expect(find.textContaining('最強の組'), findsOneWidget);
  });

  testWidgets('動きを減らす設定ではすぐに表が出る', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: NetaMakerApp(),
      ),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'じろう');
    await tester.tap(find.byKey(const Key('goButton')));
    await _settle(tester, 400);
    expect(find.byKey(const Key('tradingCard')), findsOneWidget);
  });
}
