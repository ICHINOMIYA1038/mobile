import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

double _scaleOf(WidgetTester tester) =>
    tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

void main() {
  late List<String> haptics;

  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
  });

  group('Pressable', () {
    testWidgets('押している間は縮み、離すと戻ってonTapと振動', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          Pressable(
            onTap: () => taps++,
            child: const SizedBox(width: 100, height: 50, child: Text('押す')),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('押す')),
      );
      await tester.pump();
      expect(_scaleOf(tester), 0.96);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_scaleOf(tester), 1.0);
      expect(taps, 1);
      expect(haptics, [endsWith('.selectionClick')]);
    });

    testWidgets('haptic: false なら振動しない、動きを減らす設定なら縮まない', (tester) async {
      await tester.pumpWidget(
        _wrap(
          Pressable(
            onTap: () {},
            haptic: false,
            child: const SizedBox(width: 100, height: 50, child: Text('押す')),
          ),
          reduceMotion: true,
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('押す')),
      );
      await tester.pump();
      expect(_scaleOf(tester), 1.0);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);
    });
  });

  group('FadeSlideIn', () {
    testWidgets('index に応じて遅れて出る', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              FadeSlideIn(child: Text('a')),
              FadeSlideIn(index: 5, child: Text('b')),
            ],
          ),
        ),
      );
      double opacity(String t) => tester
          .widget<Opacity>(
            find.ancestor(of: find.text(t), matching: find.byType(Opacity)),
          )
          .opacity;
      await tester.pump(const Duration(milliseconds: 150));
      expect(opacity('a'), greaterThan(0));
      expect(opacity('b'), 0);
      await tester.pumpAndSettle();
      expect(opacity('a'), 1);
      expect(opacity('b'), 1);
    });

    testWidgets('動きを減らす設定ならすぐそのまま表示', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const FadeSlideIn(index: 9, child: Text('a')),
          reduceMotion: true,
        ),
      );
      expect(
        find.ancestor(of: find.text('a'), matching: find.byType(Opacity)),
        findsNothing,
      );
    });
  });

  group('CountUp', () {
    testWidgets('値が変わると途中の数を経て新しい値になる', (tester) async {
      await tester.pumpWidget(_wrap(const CountUp(value: 0)));
      expect(find.text('0'), findsOneWidget);
      await tester.pumpWidget(_wrap(CountUp(value: 100, format: (v) => '$v点')));
      await tester.pump(const Duration(milliseconds: 200));
      final mid = tester.widget<Text>(find.byType(Text)).data!;
      expect(mid, isNot('0点'));
      expect(mid, isNot('100点'));
      await tester.pumpAndSettle();
      expect(find.text('100点'), findsOneWidget);
    });

    testWidgets('動きを減らす設定ならすぐ新しい値', (tester) async {
      await tester.pumpWidget(
        _wrap(const CountUp(value: 0), reduceMotion: true),
      );
      await tester.pumpWidget(
        _wrap(const CountUp(value: 42), reduceMotion: true),
      );
      expect(find.text('42'), findsOneWidget);
    });
  });

  group('PopIn', () {
    testWidgets('弾んで 1.0 に落ち着く', (tester) async {
      await tester.pumpWidget(_wrap(const PopIn(child: Text('済'))));
      await tester.pumpAndSettle();
      expect(find.text('済'), findsOneWidget);
      final scale = tester.widget<Transform>(
        find
            .ancestor(of: find.text('済'), matching: find.byType(Transform))
            .first,
      );
      expect(scale.transform.getMaxScaleOnAxis(), closeTo(1.0, 1e-6));
    });

    testWidgets('delay 付きでも破棄で落ちない', (tester) async {
      await tester.pumpWidget(
        _wrap(const PopIn(delay: Duration(seconds: 1), child: Text('済'))),
      );
      await tester.pumpWidget(_wrap(const SizedBox()));
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('ShakeX', () {
    testWidgets('trigger が変わると揺れて元に戻る', (tester) async {
      Offset pos() => tester.getTopLeft(find.text('答'));
      await tester.pumpWidget(
        _wrap(const ShakeX(trigger: 0, child: Text('答'))),
      );
      final start = pos();
      await tester.pumpWidget(
        _wrap(const ShakeX(trigger: 1, child: Text('答'))),
      );
      await tester.pump(const Duration(milliseconds: 30));
      expect(pos().dx, isNot(start.dx));
      await tester.pumpAndSettle();
      expect(pos(), start);
    });

    testWidgets('動きを減らす設定なら揺れない', (tester) async {
      Offset pos() => tester.getTopLeft(find.text('答'));
      await tester.pumpWidget(
        _wrap(const ShakeX(trigger: 0, child: Text('答')), reduceMotion: true),
      );
      final start = pos();
      await tester.pumpWidget(
        _wrap(const ShakeX(trigger: 1, child: Text('答')), reduceMotion: true),
      );
      await tester.pump(const Duration(milliseconds: 30));
      expect(pos(), start);
    });
  });

  group('Celebration', () {
    testWidgets('紙吹雪を出して約1.2秒で消え、振動する', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        _wrap(Builder(builder: (c) => (ctx = c, const SizedBox()).$2)),
      );
      final before = find.byType(CustomPaint).evaluate().length;
      Celebration.burst(ctx, origin: const Offset(100, 100));
      await tester.pump();
      expect(find.byType(CustomPaint).evaluate().length, before + 1);
      expect(haptics, [endsWith('.mediumImpact')]);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
      expect(find.byType(CustomPaint).evaluate().length, before);
    });

    testWidgets('動きを減らす設定なら振動だけ', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        _wrap(
          Builder(builder: (c) => (ctx = c, const SizedBox()).$2),
          reduceMotion: true,
        ),
      );
      final before = find.byType(CustomPaint).evaluate().length;
      Celebration.burst(ctx);
      await tester.pump();
      expect(find.byType(CustomPaint).evaluate().length, before);
      expect(haptics, [endsWith('.mediumImpact')]);
    });
  });
}
