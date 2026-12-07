import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/ad_service.dart';
import '../../data/situations.dart';
import '../../logic/gacha_controller.dart';
import '../../models/rarity.dart';
import '../gacha/gacha_fx.dart';
import '../gacha/gacha_stage.dart';
import '../gacha/neta_card.dart';
import '../theme.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/dot_pattern_background.dart';
import 'custom_prompt_screen.dart';
import 'favorites_screen.dart';
import 'live_mode_screen.dart';
import 'settings_screen.dart';

/// 起動して最初の画面。機械が画面の半分を占め、場面のチップから選んでノブを回す。
class GachaScreen extends StatefulWidget {
  const GachaScreen({super.key, this.controller, this.fx});

  /// テスト用。省略時は画面が自分で作る。
  final GachaController? controller;

  /// テスト用。省略時は画面が自分で作り、動画を先に読み込む。
  final GachaFxLibrary? fx;

  @override
  State<GachaScreen> createState() => _GachaScreenState();
}

const _confettiColors = [
  Color(0xFFFF6B4A),
  Color(0xFF7C5CFF),
  Color(0xFFFFCB5C),
  Color(0xFF6FDDB9),
  Color(0xFFFFA8C5),
];

/// 場面のチップの並び。配信中によく使う「締め」を、横に送らずに押せる前のほう
/// （「開始」と「無言になった」の間）へ置く。「無言になった」の後ろでは SE で切れる。
/// カプセルの色は [kSituations] の並びで決まるので、そちらは変えない。
const _chipFront = ['opening', 'closing', 'silence', 'no_comments'];
final List<Situation> _chipOrder = [
  for (final id in _chipFront) situationById(id),
  for (final s in kSituations)
    if (!_chipFront.contains(s.id)) s,
];

Color capsuleColorFor(String situationId) {
  final i = kSituations.indexWhere((s) => s.id == situationId);
  return kCapsuleColors[(i < 0 ? 0 : i) % kCapsuleColors.length];
}

class _GachaScreenState extends State<GachaScreen> {
  late final GachaController _controller =
      widget.controller ?? GachaController();
  late final GachaFxLibrary _fx = widget.fx ?? GachaFxLibrary();
  bool _spinning = false;
  bool _fxPreloaded = false;
  final _stageKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    if (widget.controller == null) _controller.load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 動きを減らす設定では動画を使わないので読み込まない。初回の再生で黒いコマが出ないよう、
    // 4 本の動画と最後のコマの静止画を先に読んでおく。
    if (_fxPreloaded || MediaQuery.disableAnimationsOf(context)) return;
    _fxPreloaded = true;
    if (widget.fx == null && !GachaFxLibrary.disableForTests) {
      for (final r in Rarity.values) {
        unawaited(
          precacheImage(AssetImage(GachaFxSpec.of(r).endStill), context),
        );
      }
    }
    unawaited(_fx.preload());
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    if (widget.controller == null) _controller.dispose();
    if (widget.fx == null) unawaited(_fx.dispose());
    super.dispose();
  }

  Future<void> _spin() async {
    if (_spinning || _controller.isLoading) return;
    final ok = await _controller.draw();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('引けるネタがありません。設定の「表示しないテーマ」を見直してください。')),
      );
      return;
    }
    setState(() => _spinning = true);
    unawaited(
      AppInsights.logEvent(
        'neta_draw',
        parameters: {
          'scene': _controller.situationId,
          'rarity': _controller.currentRarity.label,
        },
      ),
    );
  }

  /// 演出の最後の画面で選ばれた一手。札が出きったら（[_onRevealed]）実行する。
  GachaFxAction? _pendingFxAction;

  Future<void> _onRevealed() async {
    if (!mounted) return;
    setState(() => _spinning = false);
    final action = _pendingFxAction;
    _pendingFxAction = null;
    if (action == GachaFxAction.talked && !_controller.currentIsTalked) {
      unawaited(_toggleTalked());
    }
    // 全画面広告は札が出きってから、この画面が表示中のときだけ出す（配信モード中は出さない）。
    if (_controller.takeInterstitialDue()) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      if (!AdService.liveMode) await _controller.showInterstitial();
    }
    if (action == GachaFxAction.again &&
        mounted &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      await _spin();
    }
  }

  Future<void> _toggleTalked() async {
    final marked = await _controller.toggleTalked();
    if (!mounted || !marked) return;
    final box = _stageKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box?.localToGlobal(
      Offset(box.size.width * 0.8, box.size.height * 0.7),
    );
    Celebration.burst(context, origin: origin, colors: _confettiColors);
    unawaited(
      AppInsights.logEvent(
        'neta_talked',
        parameters: {'scene': _controller.currentSituationId ?? ''},
      ),
    );
    // 印と紙吹雪を見せてから（流れを切らないよう少し待って）レビュー依頼の候補にする。
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    await ReviewPrompter.instance.recordWin();
  }

  void _share() {
    final prompt = _controller.currentPrompt;
    if (prompt == null) return;
    SharePlus.instance.share(ShareParams(text: '${prompt.text}\n#ネタガチャ'));
  }

  Future<void> _openLive() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'live_mode'),
        builder: (_) => LiveModeScreen(controller: _controller),
      ),
    );
    if (!mounted) return;
    // 配信中は全画面広告を 1 回も出さない。たくさん引いたときだけ、閉じたあとに 1 回まで。
    if (_controller.takeLiveCloseInterstitial()) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      await _controller.showInterstitial();
    }
  }

  Future<void> _push(String name, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: name),
        builder: (_) => screen,
      ),
    );
    await _controller.reload();
  }

  void _showTodayLog() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => _TodayLogSheet(controller: _controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final prompt = _controller.currentPrompt;
    final sceneId = _controller.currentSituationId ?? _controller.situationId;
    final card = prompt == null
        ? null
        : NetaCard(
            key: ValueKey(_controller.drawSequence),
            sceneLabel: situationById(sceneId).short,
            text: prompt.text,
            talked: _controller.currentIsTalked,
            rarity: _controller.currentRarity,
          );

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        // 文字を大きくしても名前が「ネタガ…」と切れないよう、入りきらなければ縮める。
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'ネタガチャ',
            style: TextStyle(
              fontFamily: uiFontFamily,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: gachaOrange,
            ),
          ),
        ),
        actions: [
          _LivePill(onTap: _openLive),
          IconButton(
            tooltip: 'とっておいたネタ',
            icon: const Icon(Icons.star_rounded),
            onPressed: () => _push('favorites', const FavoritesScreen()),
          ),
          PopupMenuButton<String>(
            tooltip: 'メニュー',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (v) {
              if (v == 'custom') {
                _push('custom_prompt', const CustomPromptScreen());
              } else {
                _push('settings', const SettingsScreen());
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'custom', child: Text('自分のネタ')),
              PopupMenuItem(value: 'settings', child: Text('設定')),
            ],
          ),
        ],
      ),
      body: DotPatternBackground(
        dotColor: colors.dotPattern,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _SceneChips(
                selectedId: _controller.situationId,
                onSelected: (id) {
                  _controller.selectSituation(id);
                  AppInsights.logEvent('neta_scene', parameters: {'scene': id});
                },
              ),
              Expanded(
                child: _controller.isLoading
                    ? const SizedBox.shrink()
                    : Semantics(
                        button: prompt == null,
                        label: prompt == null ? 'ノブをまわしてネタを引く' : null,
                        child: GachaStage(
                          key: _stageKey,
                          drawSequence: _controller.drawSequence,
                          card: card,
                          capsuleColor: capsuleColorFor(sceneId),
                          rarity: _controller.currentRarity,
                          fx: _fx,
                          face: prompt == null
                              ? null
                              : NetaCardFace(
                                  sceneLabel: situationById(sceneId).short,
                                  text: prompt.text,
                                ),
                          onKnob: _spin,
                          onRevealed: _onRevealed,
                          onFxAction: (a) => _pendingFxAction = a,
                        ),
                      ),
              ),
              _BottomPanel(
                hasPrompt: prompt != null,
                busy: _spinning,
                talked: _controller.currentIsTalked,
                favorite: _controller.currentIsFavorite,
                remaining: _controller.remainingCount,
                total: _controller.poolSize,
                today: _controller.todayTalked.length,
                onTalked: _toggleTalked,
                onKeep: _controller.toggleFavorite,
                onSpin: _spin,
                onShare: _share,
                onToday: _showTodayLog,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AdBannerSlot(),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.of(context).textPrimary;
    final bg = AppColors.of(context).pageBackground;
    return Pressable(
      onTap: onTap,
      child: Semantics(
        button: true,
        child: Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: ink,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cast_rounded, size: 16, color: bg),
              const SizedBox(width: 4),
              Text(
                '配信モード',
                style: TextStyle(
                  fontFamily: uiFontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: bg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SceneChips extends StatelessWidget {
  const _SceneChips({required this.selectedId, required this.onSelected});

  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = colors.textPrimary;
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        itemCount: _chipOrder.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final s = _chipOrder[i];
          final on = s.id == selectedId;
          final hot = kHotSituationIds.contains(s.id);
          return Semantics(
            selected: on,
            button: true,
            child: Pressable(
              haptic: false,
              onTap: () => onSelected(s.id),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? ink : colors.cardBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: hot && !on ? gachaOrange : ink,
                    width: 2,
                  ),
                ),
                child: Text(
                  s.short,
                  style: TextStyle(
                    fontFamily: uiFontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: on
                        ? colors.pageBackground
                        : (hot ? const Color(0xFFE5502F) : ink),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.hasPrompt,
    required this.busy,
    required this.talked,
    required this.favorite,
    required this.remaining,
    required this.total,
    required this.today,
    required this.onTalked,
    required this.onKeep,
    required this.onSpin,
    required this.onShare,
    required this.onToday,
  });

  final bool hasPrompt;
  final bool busy;
  final bool talked;
  final bool favorite;
  final int remaining;
  final int total;
  final int today;
  final VoidCallback onTalked;
  final VoidCallback onKeep;
  final VoidCallback onSpin;
  final VoidCallback onShare;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = colors.textPrimary;
    return Padding(
      padding: readablePadding(
        context,
        const EdgeInsets.fromLTRB(20, 4, 20, 12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 56,
            child: !hasPrompt
                ? Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.rotate_right_rounded,
                          size: 26,
                          color: liveViolet,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'ノブをまわす',
                          style: TextStyle(
                            fontFamily: uiFontFamily,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  )
                : AnimatedOpacity(
                    opacity: busy ? 0.35 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: busy,
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: _ActionButton(
                              label: '話した',
                              icon: talked
                                  ? Icons.check_circle_rounded
                                  : Icons.record_voice_over_rounded,
                              filled: true,
                              color: talked ? shu : gachaOrange,
                              onTap: onTalked,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: _ActionButton(
                              label: 'とっておく',
                              icon: favorite
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              onTap: onKeep,
                              onLongPress: onShare,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: _ActionButton(
                              label: '回す',
                              icon: Icons.refresh_rounded,
                              onTap: onSpin,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          SizedBox(height: today > 0 ? 4 : 12),
          Row(
            children: [
              // 小さい画面で文字を大きくすると数と並びきらないので、入りきらなければ縮める。
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'まだ話していないネタ',
                    style: TextStyle(
                      fontFamily: uiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              CountUp(
                value: remaining,
                style: const TextStyle(
                  fontFamily: uiFontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFE5502F),
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                format: (v) => '$v / $total',
              ),
              if (today > 0) ...[
                // 見た目の札は小さいまま、押せる所だけ上下左右に広げる（指で押しやすく）。
                Pressable(
                  haptic: false,
                  onTap: onToday,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 0, 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: shu, width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '今日 $today',
                        style: const TextStyle(
                          fontFamily: uiFontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: shu,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: today > 0 ? 0 : 6),
          _Meter(value: total == 0 ? 0 : remaining / total, ink: ink),
        ],
      ),
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({required this.value, required this.ink});

  final double value;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 12,
      decoration: BoxDecoration(
        color: AppColors.of(context).cardBackground,
        border: Border.all(color: ink, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      clipBehavior: Clip.antiAlias,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0, 1)),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: v,
          child: const ColoredBox(color: Color(0xFF6FDDB9)),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.filled = false,
    this.color,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool filled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = colors.textPrimary;
    final fg = filled ? Colors.white : ink;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? (color ?? gachaOrange) : colors.cardBackground,
              border: Border.all(color: ink, width: 2.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: uiFontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayLogSheet extends StatelessWidget {
  const _TodayLogSheet({required this.controller});

  final GachaController controller;

  @override
  Widget build(BuildContext context) {
    final entries = controller.todayTalked;
    final ink = AppColors.of(context).textPrimary;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              '今日話したネタ',
              style: TextStyle(
                fontFamily: uiFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: ink,
              ),
            ),
            const SizedBox(height: 8),
            for (final e in entries)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: ink.withValues(alpha: 0.15)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.text,
                        style: TextStyle(
                          fontFamily: uiFontFamily,
                          fontSize: 14,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const TalkedStamp(size: 34, label: '済'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
