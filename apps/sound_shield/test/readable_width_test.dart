import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sound_shield/ui/readable_width.dart';

void main() {
  Future<EdgeInsets> paddingAt(WidgetTester tester, Size size) async {
    late EdgeInsets result;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: size),
        child: Builder(
          builder: (context) {
            result = readablePadding(
              context,
              const EdgeInsets.fromLTRB(20, 4, 20, 24),
            );
            return const SizedBox();
          },
        ),
      ),
    );
    return result;
  }

  testWidgets('iPhone の幅ではもとの余白のまま', (tester) async {
    final p = await paddingAt(tester, const Size(440, 956));
    expect(p, const EdgeInsets.fromLTRB(20, 4, 20, 24));
  });

  testWidgets('iPad 13 インチでは中身が 640 幅に収まる(間取り図が横いっぱいに伸びない)', (tester) async {
    final p = await paddingAt(tester, const Size(1032, 1376));
    expect(p.left, 20 + (1032 - 640) / 2);
    expect(p.right, p.left);
    expect(p.top, 4);
    expect(p.bottom, 24);
    expect(1032 - p.horizontal, 640 - 40);
  });
}
