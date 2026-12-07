import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../logic/name_card.dart';
import '../../theme/app_colors.dart';
import '../remove_ads_sheet.dart';
import '../share_image.dart';
import '../widgets/action_button.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/card_reveal.dart';
import '../widgets/paper_background.dart';
import '../widgets/summon_video.dart';
import '../widgets/trading_card.dart';

/// 二つ名カードを引く画面。同じ名前なら何度でも同じカード。
/// 広告はカードが表を向いたあとに、画面の下にだけ出す。
///
/// ふだんは召喚の動画（[SummonVideoStage]）を全画面で流す。動きを減らす設定のときと、
/// 動画が読めなかったときは、紙の地で Flutter の動き（[CardReveal]）にする。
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

  /// 動画で出すか。最初に 1 回だけ決め、読めなかったら false に落とす。
  bool? _video;

  /// 動画の上に重ねた下のボタン・広告の高さ（安全域を含む）。カードをこの上に収める。
  double _actionsHeight = 0;

  @override
  void initState() {
    super.initState();
    AppInsights.logEvent(
      'card_draw',
      parameters: {'rarity': _card.rarity.label},
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _video ??= !MediaQuery.disableAnimationsOf(context);
  }

  void _onRevealed() {
    if (mounted) setState(() => _revealed = true);
  }

  Widget get _shareCard => RepaintBoundary(
    key: _boundary,
    child: TradingCard(key: const Key('tradingCard'), card: _card),
  );

  @override
  Widget build(BuildContext context) =>
      _video! ? _buildVideo(context) : _buildPaper(context);

  Widget _buildVideo(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: SummonVideoLayout.backdrop,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        actions: const [SoundToggleButton()],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: SummonVideoStage(
              card: _card,
              shareCard: _shareCard,
              safeTop: MediaQuery.paddingOf(context).top + kToolbarHeight,
              safeBottom: _actionsHeight,
              onRevealed: _onRevealed,
              onFailed: () {
                if (mounted) setState(() => _video = false);
              },
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Theme(
              // 夜空の上なので、薄い文字（「広告を消す」）を明るくする。
              data: Theme.of(context).copyWith(
                extensions: [
                  colors.copyWith(textMuted: const Color(0xCCFFFFFF)),
                ],
              ),
              child: _MeasureHeight(
                onChange: (h) {
                  if (mounted && h != _actionsHeight) {
                    setState(() => _actionsHeight = h);
                  }
                },
                child: SafeArea(top: false, child: _actions(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaper(BuildContext context) {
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
                          onRevealed: _onRevealed,
                          front: _shareCard,
                        ),
                      ),
                    );
                  },
                ),
              ),
              _actions(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedOpacity(
          opacity: _revealed ? 1 : 0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
          child: IgnorePointer(
            ignoring: !_revealed,
            child: Padding(
              padding: readablePadding(
                context,
                const EdgeInsets.fromLTRB(24, 8, 24, 0),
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
    );
  }
}

/// 子の高さが変わるたびに知らせる（広告の読み込みで下の高さが変わるため）。
class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onChange, required super.child});

  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureHeight renderObject,
  ) => renderObject.onChange = onChange;
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onChange);

  ValueChanged<double> onChange;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChange(h));
  }
}
