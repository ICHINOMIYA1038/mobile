import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:app_polish/app_polish.dart';

import '../widgets/illustrations.dart';
import '../app_scope.dart';
import '../catalog/achievements.dart';
import '../theme.dart';
import '../widgets/pon_stamp.dart';
import 'venue_stamps_screen.dart';

/// まとめの中のスタンプ帳。地図を主役に、押した印と「次の 1 つ」だけを並べる（まだの印を点線で並べ続けない）
class StampBookSection extends StatelessWidget {
  const StampBookSection({super.key});

  // まとめのタブは開いたまま残るので、記録が増えたら自分で描き直す（const のままだと親が描き直しても古い数のまま）
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppScope.of(context).log, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final log = AppScope.of(context).log;
    final items = achievementsOf(log.entries);
    final done = items.where((a) => a.earned).toList();
    final left = items.where((a) => !a.earned).toList()..sort((a, b) => (b.current / b.goal).compareTo(a.current / a.goal));
    final next = left.firstOrNull;
    final shown = [...done, ?next];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const VenueStampSummary(),
        const SizedBox(height: 26),
        const Divider(height: 1, thickness: 1.5, color: Palette.ink),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            StageArt.lanterns(key: const Key('art-lanterns'), width: 64),
            const SizedBox(width: 10),
            const Expanded(child: Text('スタンプ帳', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.ink))),
            Text('${done.length} / ${items.length}', key: const Key('stamp-count'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Palette.ink)),
          ],
        ),
        if (next != null) Text('次のスタンプ「${next.title}」まで あと${next.goal - next.current}', key: const Key('stamp-next'), style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, c) {
            const cols = 3;
            final w = (c.maxWidth - 8 * (cols - 1)) / cols;
            return Wrap(
              spacing: 8,
              runSpacing: 18,
              children: [
                for (final (i, a) in shown.indexed)
                  SizedBox(
                    width: w,
                    child: FadeSlideIn(index: i, child: _Stamp(a, size: math.min(96, w * 0.82))),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// ハンコの中での折り返し
const _sealLabels = {
  'five': '常連の\n入口',
  'ten': '客席の\n住人',
  'thirty': '劇場に\n住む',
  'hundred': '百本\nの幕',
  'venue3': '劇場\nめぐり',
  'venue10': '旅する\n観客',
  'group5': '劇団\nめぐり',
  'month3': '今月は\n当たり月',
  'script3': '台本にも\n興味',
  'note5': '語りたく\nなる',
};

/// 劇場や劇団に行くと押す印は角印、本数などは丸印
const _squareIds = {'venue3', 'venue10', 'group5'};

class _Stamp extends StatelessWidget {
  const _Stamp(this.a, {required this.size});
  final Achievement a;
  final double size;

  @override
  Widget build(BuildContext context) {
    final on = a.earned;
    final square = _squareIds.contains(a.id);
    // 押した向きを少しずつ変える（同じ印はいつも同じ向き）
    final tilt = ((a.id.codeUnits.fold(0, (x, y) => x + y) % 7) - 3) * 0.05;
    final left = a.goal - math.min(a.current, a.goal);
    return Tooltip(
      message: a.description,
      child: Column(
        children: [
          SizedBox.square(
            dimension: size,
            child: on
                ? Transform.rotate(
                    angle: tilt,
                    child: PonSeal(key: Key('stamp-${a.id}'), size: size, label: _sealLabels[a.id] ?? a.title, square: square, fontSize: size * 0.19),
                  )
                : CustomPaint(
                    key: Key('stamp-${a.id}'),
                    painter: _EmptySlot(square: square),
                    child: Center(
                      child: Text(
                        'あと$left',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFA3A39D)),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            a.title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: on ? Palette.ink : Palette.inkSoft),
          ),
          const SizedBox(height: 1),
          Text(
            a.description,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, height: 1.35, color: Palette.inkSoft),
          ),
        ],
      ),
    );
  }
}

/// まだ押していない印の場所。点線の枠だけを描く
class _EmptySlot extends CustomPainter {
  const _EmptySlot({required this.square});
  final bool square;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFC4C4BC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rect = (Offset.zero & size).deflate(2);
    final path = square ? (Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)))) : (Path()..addOval(rect));
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_EmptySlot old) => old.square != square;
}
