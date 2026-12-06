import 'package:app_insights/app_insights.dart';
import 'package:flutter/material.dart';

import '../../logic/name_card.dart';
import '../../theme/app_colors.dart';
import '../remove_ads_sheet.dart';
import '../share_image.dart';
import '../widgets/action_button.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/card_reveal.dart';
import '../widgets/paper_background.dart';
import '../widgets/trading_card.dart';

/// 二つ名カードを引く画面。同じ名前なら何度でも同じカード。
/// 広告はカードが表を向いたあとに、画面の下にだけ出す。
class CardScreen extends StatefulWidget {
  const CardScreen({super.key, required this.name});

  final String name;

  @override
  State<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends State<CardScreen> {
  late final NameCard _card = NameCard.forName(widget.name);
  final _boundary = GlobalKey();
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    AppInsights.logEvent(
      'card_draw',
      parameters: {'rarity': _card.rarity.label},
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: colors.background,
        foregroundColor: colors.textPrimary,
      ),
      body: PaperBackground(
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final width = [
                      c.maxWidth - 64,
                      (c.maxHeight - 24) * cardDesignSize.aspectRatio,
                      420.0,
                    ].reduce((a, b) => a < b ? a : b);
                    return Center(
                      child: SizedBox(
                        width: width,
                        child: CardReveal(
                          rarity: _card.rarity,
                          onRevealed: () => setState(() => _revealed = true),
                          front: RepaintBoundary(
                            key: _boundary,
                            child: TradingCard(
                              key: const Key('tradingCard'),
                              card: _card,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              AnimatedOpacity(
                opacity: _revealed ? 1 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                child: IgnorePointer(
                  ignoring: !_revealed,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: Row(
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
                                fileName: 'futatsuna_card',
                                kind: 'card',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 5,
                          child: ActionButton(
                            label: '友達も引く',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_revealed) ...[
                const SizedBox(height: 8),
                const AdBannerSlot(),
                const RemoveAdsLink(),
              ] else
                const SizedBox(height: 56),
            ],
          ),
        ),
      ),
    );
  }
}
