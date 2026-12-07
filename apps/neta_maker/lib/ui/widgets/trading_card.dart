import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../logic/phrase_break.dart';
import '../../logic/name_card.dart';

/// アプリの表示名。カードの隅と共有画像に入れる。
const appDisplayName = '二つ名メーカー';

/// カードの設計上の大きさ（縦横比はトレカと同じ 63:88）。
/// 召喚動画のカードの枠（gacha-fx の handoff.json）とも同じ比になる。
const cardDesignSize = Size(300, 419);

const cardPaper = Color(0xFFFBF6EA);
const cardInk = Color(0xFF2B1A22);
const cardMuted = Color(0xFF6B5A63);
const cardWine = Color(0xFF5B1A2E);
const cardGold = Color(0xFFB8913A);

const rainbow = [
  Color(0xFFFF6B8B),
  Color(0xFFFFC23D),
  Color(0xFF6FDDB9),
  Color(0xFF3D8BFF),
  Color(0xFFB65CFF),
  Color(0xFFFF6B8B),
];

/// レア度ごとの色。召喚動画の陣の色（R は青、SR は金、SSR は虹）に合わせる。
class RarityStyle {
  const RarityStyle._(this.frame, this.accent, this.glow);

  final Color frame;
  final Color accent;
  final List<Color> glow;

  static RarityStyle of(Rarity r) => switch (r) {
    Rarity.n => const RarityStyle._(Color(0xFF6E6470), Color(0xFF9C939E), [
      Color(0x00FFFFFF),
    ]),
    Rarity.r => const RarityStyle._(Color(0xFF2E4A7D), Color(0xFF5E86C4), [
      Color(0x995E86C4),
    ]),
    Rarity.sr => const RarityStyle._(cardWine, cardGold, [Color(0xAAE8CF8F)]),
    Rarity.ssr => const RarityStyle._(cardWine, cardGold, rainbow),
  };

  /// 紙吹雪の色。
  static const confetti = [
    cardGold,
    Color(0xFFE8CF8F),
    cardWine,
    cardPaper,
    Color(0xFFC8321F),
  ];
}

/// 二つ名カードの表。幅に合わせて全体を縮める（中の配置は崩れない）。
class TradingCard extends StatelessWidget {
  const TradingCard({super.key, required this.card});

  final NameCard card;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: cardDesignSize.aspectRatio,
      child: FittedBox(
        child: MediaQuery.withNoTextScaling(
          child: SizedBox.fromSize(
            size: cardDesignSize,
            child: CardFrame(
              rarity: card.rarity,
              child: CardPanel(card: card),
            ),
          ),
        ),
      ),
    );
  }
}

/// カードの縁。SSR だけ虹の箔。
class CardFrame extends StatelessWidget {
  const CardFrame({super.key, required this.rarity, required this.child});

  final Rarity rarity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = RarityStyle.of(rarity);
    final ssr = rarity == Rarity.ssr;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: ssr ? null : style.frame,
        gradient: ssr
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: rainbow,
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: cardPaper,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: style.accent, width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// カードの生成りの面に載る中身。
///
/// 召喚動画を差し込むときは、動画の最後のコマの「panel」の位置にこれだけを重ねる
/// （縁は動画の側に描かれている）。
class CardPanel extends StatelessWidget {
  const CardPanel({super.key, required this.card});

  final NameCard card;

  @override
  Widget build(BuildContext context) {
    final style = RarityStyle.of(card.rarity);
    final (first, second) = card.titleLines;
    final gothic = GoogleFonts.zenKakuGothicAntique(color: cardInk);
    final mincho = GoogleFonts.shipporiMinchoB1(
      fontWeight: FontWeight.w800,
      fontSize: 42,
      height: 1.12,
      color: cardInk,
    );

    Widget fitLine(String text) => SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, style: mincho, maxLines: 1),
      ),
    );

    return Stack(
      children: [
        Positioned(
          right: -30,
          top: 92,
          width: 150,
          height: 150,
          child: CustomPaint(painter: _SigilPainter(style.accent)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    color: style.accent,
                    child: Text(
                      card.rarity.label,
                      style: gothic.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${'★' * card.rarity.stars}${'☆' * (5 - card.rarity.stars)}',
                    style: gothic.copyWith(
                      color: style.accent,
                      fontSize: 13,
                      letterSpacing: 2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${card.name} の二つ名',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gothic.copyWith(color: cardMuted, fontSize: 14),
              ),
              const SizedBox(height: 2),
              fitLine(first),
              if (second.isNotEmpty) fitLine(second),
              const Spacer(),
              _Row(
                label: '前世',
                accent: style.accent,
                child: Text(
                  keepPhrases(card.zensei.answer),
                  semanticsLabel: card.zensei.answer,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: gothic.copyWith(fontSize: 13, height: 1.5),
                ),
              ),
              const SizedBox(height: 10),
              _Row(
                label: '脳内　${card.nounai.answer}',
                accent: style.accent,
                child: _BrainMeter(card: card, accent: style.accent),
              ),
              const SizedBox(height: 10),
              DefaultTextStyle(
                style: gothic.copyWith(
                  fontSize: 11,
                  color: const Color(0xFF8C7A80),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(card.numberLabel),
                    const Text(appDisplayName),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.accent, required this.child});

  final String label;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: accent, width: 1.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.zenKakuGothicAntique(
              color: cardWine,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          child,
        ],
      ),
    );
  }
}

/// 理性と本能のどちら寄りかを 1 本の目盛りで見せ、脳内の言葉を 3 つ添える。
class _BrainMeter extends StatelessWidget {
  const _BrainMeter({required this.card, required this.accent});

  final NameCard card;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final small = GoogleFonts.zenKakuGothicAntique(
      fontSize: 11,
      color: cardMuted,
      fontWeight: FontWeight.w700,
    );
    final words = card.nounai.keywords.take(3).map((k) => k.label).join('・');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('理性', style: small),
            const SizedBox(width: 6),
            Expanded(
              child: SizedBox(
                height: 10,
                child: LayoutBuilder(
                  builder: (context, c) {
                    final x = (c.maxWidth - 10) * card.instinct.clamp(0.0, 1.0);
                    return Stack(
                      children: [
                        Positioned.fill(
                          top: 3,
                          bottom: 3,
                          child: const ColoredBox(color: Color(0xFFE8DCCB)),
                        ),
                        Positioned(
                          left: x,
                          width: 10,
                          height: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: cardWine,
                              shape: BoxShape.circle,
                              border: Border.all(color: accent, width: 1.5),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text('本能', style: small),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          words,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.zenKakuGothicAntique(fontSize: 12, color: cardInk),
        ),
      ],
    );
  }
}

/// 面の右に薄く描く陣（円・ひし形・円）。
class _SigilPainter extends CustomPainter {
  _SigilPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..color = Color.lerp(color, cardPaper, 0.55)!;
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r - 1, p..strokeWidth = 2);
    canvas.drawCircle(c, r - 40, p..strokeWidth = 1.5);
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * math.pi / 2;
      final o = c + Offset(math.cos(a), math.sin(a)) * (r - 6);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, p..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_SigilPainter old) => old.color != color;
}

/// カードの裏（葡萄色に金の陣）。
class CardBack extends StatelessWidget {
  const CardBack({super.key});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: cardDesignSize.aspectRatio,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: cardDesignSize,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: cardWine,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: cardGold, width: 2),
                ),
                child: Center(
                  child: SizedBox(
                    width: 160,
                    height: 160,
                    child: CustomPaint(painter: _SigilPainter(cardGold)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
