import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<Size> cardSize(
    WidgetTester tester,
    Size screen,
    Widget Function() body,
  ) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: body())));
    return tester.getSize(find.byKey(const Key('card')));
  }

  testWidgets('iPad 幅では中身を 640 に収め、スマホ幅では変えない', (tester) async {
    Widget list() => Builder(
      builder: (context) => ListView(
        padding: readablePadding(context, const EdgeInsets.all(20)),
        children: const [SizedBox(key: Key('card'), height: 10)],
      ),
    );
    expect((await cardSize(tester, const Size(1024, 1366), list)).width, 600);
    expect((await cardSize(tester, const Size(390, 844), list)).width, 350);
  });

  testWidgets('ReadableWidth は幅を上限で止める', (tester) async {
    Widget box() => const ReadableWidth(
      child: SizedBox(key: Key('card'), width: double.infinity, height: 10),
    );
    expect((await cardSize(tester, const Size(1366, 1024), box)).width, 640);
    expect((await cardSize(tester, const Size(390, 844), box)).width, 390);
  });

  testWidgets('ReadableWidth はスマホ幅で受け取った制約を変えない', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> columnWidth(bool wrap) async {
      const column = Column(children: [SizedBox(width: 100, height: 10)]);
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox.expand(
            child: wrap ? const ReadableWidth(child: column) : column,
          ),
        ),
      );
      return tester.getSize(find.byType(Column)).width;
    }

    expect(await columnWidth(true), await columnWidth(false));
    expect(await columnWidth(true), 390);
  });
}
