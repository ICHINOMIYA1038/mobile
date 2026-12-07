import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/ad_service.dart';
import '../../data/situations.dart';
import '../../logic/gacha_controller.dart';
import '../gacha/machine_painter.dart';
import '../gacha/neta_card.dart';
import '../theme.dart';
import 'gacha_screen.dart' show capsuleColorFor;

/// OBS で抜ける緑（クロマキー）。
const liveGreen = Color(0xFF00B140);

/// 配信画面に映すための横長の画面。緑の地にネタの札だけを出す。
///
/// 配信に映る・話が止まるので、この画面を開いている間は全画面広告もバナーも出さない。
/// 画面が暗くならないようにもしておく。
class LiveModeScreen extends StatefulWidget {
  const LiveModeScreen({super.key, required this.controller});

  final GachaController controller;

  @override
  State<LiveModeScreen> createState() => _LiveModeScreenState();
}

class _LiveModeScreenState extends State<LiveModeScreen>
    with SingleTickerProviderStateMixin {
  GachaController get _c => widget.controller;
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AdService.liveMode = true;
    _c.addListener(_onChanged);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(WakelockPlus.enable().catchError((_) {}));
    unawaited(AppInsights.logEvent('live_mode_open'));
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AdService.liveMode = false;
    _c.removeListener(_onChanged);
    _anim.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  Future<void> _spin() async {
    if (_busy) return;
    _busy = true;
    final ok = await _c.draw(live: true);
    _busy = false;
    if (!ok || !mounted) return;
    HapticFeedback.selectionClick();
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.value = 1;
    } else {
      _anim.forward(from: 0);
    }
  }

  Future<void> _talked() async {
    final marked = await _c.toggleTalked();
    // 配信中はレビュー依頼も紙吹雪も出さない（配信に映るため）。印と振動だけ。
    if (marked) HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    final prompt = _c.currentPrompt;
    final sceneId = _c.currentSituationId ?? _c.situationId;
    return Scaffold(
      backgroundColor: liveGreen,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final sideW = (box.maxWidth * 0.2).clamp(120.0, 170.0);
            return Stack(
              children: [
                if (prompt != null)
                  Positioned(
                    left: 28,
                    right: sideW + 48,
                    bottom: 28,
                    child: AnimatedBuilder(
                      animation: _anim,
                      builder: (context, child) {
                        final t = Curves.easeOutBack.transform(_anim.value);
                        return Opacity(
                          opacity: _anim.value.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, (1 - t) * 120),
                            child: child,
                          ),
                        );
                      },
                      child: _LowerThird(
                        key: ValueKey(_c.drawSequence),
                        scene: situationById(sceneId).short,
                        text: prompt.text,
                        talked: _c.currentIsTalked,
                        capsuleColor: capsuleColorFor(sceneId),
                        maxHeight: box.maxHeight * 0.55,
                      ),
                    ),
                  ),
                Positioned(
                  right: 24,
                  top: 16,
                  bottom: 16,
                  width: sideW,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ScenePicker(
                        selectedId: _c.situationId,
                        onSelected: _c.selectSituation,
                      ),
                      const SizedBox(height: 10),
                      _SideButton(label: '回す', onTap: _spin, main: true),
                      const SizedBox(height: 10),
                      _SideButton(
                        label: _c.currentIsTalked ? '話した ✓' : '話した',
                        onTap: prompt == null ? null : _talked,
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '緑は OBS で抜けます',
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: uiFontFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF004D26),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _SideButton(
                        label: '閉じる',
                        light: true,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LowerThird extends StatelessWidget {
  const _LowerThird({
    super.key,
    required this.scene,
    required this.text,
    required this.talked,
    required this.capsuleColor,
    required this.maxHeight,
  });

  final String scene;
  final String text;
  final bool talked;
  final Color capsuleColor;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          padding: const EdgeInsets.fromLTRB(92, 14, 22, 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF6),
            border: Border.all(color: machineInk, width: 4),
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(color: machineInk, offset: Offset(8, 8)),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, box) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: box.maxWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      scene,
                      style: const TextStyle(
                        fontFamily: uiFontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFE5502F),
                      ),
                    ),
                    Text(
                      text,
                      style: const TextStyle(
                        fontFamily: handwritingFontFamily,
                        fontSize: 30,
                        height: 1.35,
                        color: machineInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          top: 0,
          bottom: 0,
          child: Center(
            child: SizedBox(
              width: 60,
              height: 60,
              child: CustomPaint(
                painter: DropCapsulePainter(color: capsuleColor, open: 0),
              ),
            ),
          ),
        ),
        if (talked)
          const Positioned(
            right: -14,
            top: -26,
            child: PopIn(rotation: 0.4, child: TalkedStamp(size: 70)),
          ),
      ],
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.label,
    this.onTap,
    this.light = false,
    this.main = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool light;

  /// いちばん押すボタン（回す）。オレンジで大きく。
  final bool main;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Pressable(
        onTap: onTap,
        child: Semantics(
          button: true,
          child: Container(
            height: main ? 56 : 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: light ? Colors.white : (main ? gachaOrange : machineInk),
              border: Border.all(color: machineInk, width: 2.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: uiFontFamily,
                fontSize: main ? 18 : 15,
                fontWeight: FontWeight.w900,
                color: light ? machineInk : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScenePicker extends StatelessWidget {
  const _ScenePicker({required this.selectedId, required this.onSelected});

  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '場面',
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final s in kSituations)
          CheckedPopupMenuItem(
            value: s.id,
            checked: s.id == selectedId,
            child: Text(s.short),
          ),
      ],
      child: Container(
        height: 40,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: machineInk, width: 2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${situationById(selectedId).short} ▾',
            style: const TextStyle(
              fontFamily: uiFontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: machineInk,
            ),
          ),
        ),
      ),
    );
  }
}
