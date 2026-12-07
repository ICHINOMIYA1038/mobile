import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../logic/name_card.dart';
import '../../logic/party.dart';
import '../../theme/app_colors.dart';
import '../remove_ads_sheet.dart';
import '../share_image.dart';
import '../widgets/action_button.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/paper_background.dart';
import '../widgets/trading_card.dart';

/// パーティ診断の結果。同じ顔ぶれなら、入れた順に関係なく同じ結果。
class PartyScreen extends StatefulWidget {
  const PartyScreen({super.key, required this.names});

  final List<String> names;

  @override
  State<PartyScreen> createState() => _PartyScreenState();
}

class _PartyScreenState extends State<PartyScreen> {
  late final PartyResult _party = generateParty(widget.names);
  final _boundary = GlobalKey();

  @override
  void initState() {
    super.initState();
    AppInsights.logEvent(
      'party_draw',
      parameters: {'members': _party.members.length},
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
                child: ListView(
                  padding: readablePadding(
                    context,
                    const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  ),
                  children: [
                    RepaintBoundary(
                      key: _boundary,
                      child: MediaQuery.withNoTextScaling(
                        child: _PartySheet(party: _party),
                      ),
                    ),
                  ],
                ),
              ),
              // ボタンは下に留める。3〜4 人だと小さい画面でカードが縦に長くなり、
              // 送らないとボタンが見えなかった。
              Padding(
                padding: readablePadding(
                  context,
                  const EdgeInsets.fromLTRB(24, 8, 24, 8),
                ),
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
                            fileName: 'futatsuna_party',
                            kind: 'party',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: ActionButton(
                        label: '入れ替える',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
              ),
              const AdBannerSlot(),
              const Center(child: RemoveAdsLink()),
            ],
          ),
        ),
      ),
    );
  }
}

/// 画像に撮る部分。見出し・仲間のカード・一言・アプリ名。
class _PartySheet extends StatelessWidget {
  const _PartySheet({required this.party});

  final PartyResult party;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (a, b) = party.bestPair;
    return ColoredBox(
      color: colors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'パーティ編成',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.98,
            children: [
              for (final (i, m) in party.members.indexed)
                FadeSlideIn(
                  index: i,
                  stagger: const Duration(milliseconds: 120),
                  child: _MemberCard(member: m),
                ),
            ],
          ),
          const SizedBox(height: 16),
          PopIn(
            rotation: -0.04,
            delay: Duration(milliseconds: 120 * party.members.length + 200),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border.symmetric(
                  horizontal: BorderSide(color: colors.textPrimary, width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'このパーティは',
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                  Text(
                    party.verdict,
                    key: const Key('partyVerdict'),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      height: 1.35,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    '最強の組：$a × $b',
                    style: TextStyle(fontSize: 14, color: colors.textPrimary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              appDisplayName,
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member});

  final PartyMember member;

  @override
  Widget build(BuildContext context) {
    final card = member.card;
    final style = RarityStyle.of(card.rarity);
    final (first, second) = card.titleLines;
    return CardFrame(
      rarity: card.rarity,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    card.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: cardMuted),
                  ),
                ),
                Text(
                  card.rarity.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: style.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: Text(
                  second.isEmpty ? first : '$first\n$second',
                  style: GoogleFonts.shipporiMinchoB1(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    color: cardInk,
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              color: cardInk,
              child: Text(
                member.role,
                style: const TextStyle(fontSize: 12, color: cardPaper),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
