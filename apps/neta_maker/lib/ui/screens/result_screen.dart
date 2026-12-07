import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../logic/phrase_break.dart';
import '../../logic/maker_engine.dart';
import '../../logic/name_card.dart';
import '../../models/maker_result.dart';
import '../../theme/app_colors.dart';
import '../remove_ads_sheet.dart';
import '../share_image.dart';
import '../widgets/action_button.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/paper_background.dart';
import '../widgets/trading_card.dart';

/// 前世だけ・脳内だけの結果。
///
/// [category] + [input] が同じなら、最初の結果は常に同じ（二つ名カードの前世・脳内とも同じ）。
/// 「もう一度」は [_rerollNonce] を増やしたときだけ別の結果を出す。
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.category, required this.input});

  final MakerCategory category;
  final String input;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  int _rerollNonce = 0;
  final _boundary = GlobalKey();

  MakerResult get _result => generateMakerResult(
    category: widget.category,
    input: widget.input,
    rerollNonce: _rerollNonce,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final result = _result;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: colors.background,
        foregroundColor: colors.textPrimary,
      ),
      body: PaperBackground(
        child: SafeArea(
          top: false,
          child: ListView(
            padding: readablePadding(
              context,
              const EdgeInsets.fromLTRB(24, 0, 24, 24),
            ),
            children: [
              RepaintBoundary(
                key: _boundary,
                child: MediaQuery.withNoTextScaling(
                  child: PopIn(
                    key: ValueKey(_rerollNonce),
                    rotation: -0.05,
                    child: _ResultCard(
                      category: widget.category,
                      result: result,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    flex: 7,
                    child: Builder(
                      builder: (buttonContext) => ActionButton(
                        label: '画像で保存・共有',
                        primary: true,
                        onTap: () => shareBoundaryImage(
                          buttonContext: buttonContext,
                          boundaryKey: _boundary,
                          fileName: 'futatsuna_${widget.category.name}',
                          kind: widget.category.name,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: ActionButton(
                      label: 'もう一度',
                      onTap: () => setState(() => _rerollNonce++),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const AdBannerSlot(),
              const Center(child: RemoveAdsLink()),
            ],
          ),
        ),
      ),
    );
  }
}

/// 結果を 1 枚の札に。縁と色は二つ名カードと同じ（SR の葡萄色と金）。
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.category, required this.result});

  final MakerCategory category;
  final MakerResult result;

  @override
  Widget build(BuildContext context) {
    final label = switch (category) {
      MakerCategory.zensei => 'の前世',
      MakerCategory.nounai => 'の脳内',
      MakerCategory.futatsuna => 'の二つ名',
    };
    final gothic = GoogleFonts.zenKakuGothicAntique(color: cardInk);
    return CardFrame(
      rarity: Rarity.sr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${result.input} $label',
              style: gothic.copyWith(fontSize: 14, color: cardMuted),
            ),
            const SizedBox(height: 4),
            Text(
              keepPhrases(result.answer),
              semanticsLabel: result.answer,
              key: const Key('resultAnswer'),
              style: GoogleFonts.shipporiMinchoB1(
                fontSize: result.answer.length > 12 ? 28 : 38,
                fontWeight: FontWeight.w800,
                height: 1.25,
                color: cardInk,
              ),
            ),
            if (result.keywords.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final k in result.keywords)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          k.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: gothic.copyWith(fontSize: 13),
                        ),
                      ),
                      Text(
                        '理',
                        style: gothic.copyWith(fontSize: 11, color: cardMuted),
                      ),
                      const SizedBox(width: 4),
                      Expanded(flex: 2, child: _Meter(value: k.instinctRatio)),
                      const SizedBox(width: 4),
                      Text(
                        '本',
                        style: gothic.copyWith(fontSize: 11, color: cardMuted),
                      ),
                    ],
                  ),
                ),
            ],
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: cardGold, width: 1.5)),
              ),
              child: Text(
                result.detail,
                key: const Key('resultDetail'),
                style: GoogleFonts.shipporiMincho(
                  fontSize: 14,
                  height: 1.7,
                  color: cardInk,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                appDisplayName,
                style: gothic.copyWith(
                  fontSize: 11,
                  color: const Color(0xFF8C7A80),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 理性（左）から本能（右）までのどこにあるかを点で示す。数字は出さない。
class _Meter extends StatelessWidget {
  const _Meter({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 10,
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          children: [
            const Positioned.fill(
              top: 3,
              bottom: 3,
              child: ColoredBox(color: Color(0xFFE8DCCB)),
            ),
            Positioned(
              left: (c.maxWidth - 10) * value.clamp(0.0, 1.0),
              width: 10,
              height: 10,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: cardWine,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
