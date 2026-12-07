import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../data/sound_settings_repository.dart';
import '../../models/rarity.dart';

/// Blender で描いたガチャ演出の動画 1 本分の決まり。
///
/// 数字は reports/2026-12-07-app-quality/gacha-fx/neta_gacha/v2/handoff.json から写した。
/// 札の位置は動画の画面に対する割合（左上原点）。動画を作り直したらここも合わせる。
@immutable
class GachaFxSpec {
  const GachaFxSpec({
    required this.rarity,
    required this.frames,
    required this.burstFrame,
    required this.settleFrame,
    this.landFrame = 30,
  });

  final Rarity rarity;

  /// コマ数（30fps）。最後のコマは frames - 1。
  final int frames;
  final int landFrame;
  final int burstFrame;

  /// 札が止まるコマ。ここから文字を重ねる。
  final int settleFrame;

  static const fps = 30;
  static const videoSize = Size(1080, 1920);

  /// 札の紙の部分。
  static const card = Rect.fromLTWH(0.1095, 0.3536, 0.781, 0.2929);

  /// 札の縁まで。
  static const cardWithRim = Rect.fromLTWH(0.0867, 0.3408, 0.8265, 0.3185);

  /// 画面に合わせて切り抜いても必ず見せる所（札の紙と、縁の内側の半分）。
  /// [card] と [cardWithRim] の中間。
  static const keepVisible = Rect.fromLTRB(0.0981, 0.3472, 0.9019, 0.6529);

  /// 文字を置いてよい所（札の内側の細い線の内側）。
  static const textSafe = Rect.fromLTWH(0.1876, 0.3946, 0.6248, 0.2109);

  String get _name => 'assets/gacha_fx/neta_gacha-${rarity.name}';
  String get video => '$_name.mp4';
  String get sound => '$_name.m4a';

  /// 最後のコマの静止画。飛ばしたときと終わったあとは、これを出して札の位置を確実にそろえる。
  String get endStill => '$_name-end.jpg';

  Duration frameTime(int frame) =>
      Duration(microseconds: (frame * 1000000 / fps).round());
  Duration get duration => frameTime(frames);

  static GachaFxSpec of(Rarity r) => switch (r) {
    Rarity.n => const GachaFxSpec(
      rarity: Rarity.n,
      frames: 96,
      burstFrame: 62,
      settleFrame: 84,
    ),
    Rarity.r => const GachaFxSpec(
      rarity: Rarity.r,
      frames: 96,
      burstFrame: 62,
      settleFrame: 84,
    ),
    Rarity.sr => const GachaFxSpec(
      rarity: Rarity.sr,
      frames: 96,
      burstFrame: 62,
      settleFrame: 84,
    ),
    Rarity.ssr => const GachaFxSpec(
      rarity: Rarity.ssr,
      frames: 165,
      burstFrame: 97,
      settleFrame: 127,
    ),
  };
}

/// 動画を画面のどこに置くか（9:16 の動画を、縦横比の違う画面に合わせる）。
///
/// 基本は cover（隙間なく埋めて、はみ出しを切る）。iPhone は左右を約 1 割ずつ、iPad は上下を切る。
/// ただし札の縁の幅の半分（[GachaFxSpec.keepVisible]）より内側が切れるほどは拡大しない。
/// そのときだけ上下か左右に黒い帯が出る（今の iPhone・iPad では出ない）。
/// 札の位置は返した四角に対する割合で決まるので、どの画面でも動画の札とずれない。
/// 札の文字を組む幅の上限（いちばん大きな電話の札の幅 336 に少し足したもの）。これより大きな札では、この幅で組んで拡大する。
const gachaFxFaceWidth = 340.0;

Rect gachaFxVideoRect(Size screen, {Size video = GachaFxSpec.videoSize}) {
  const keep = GachaFxSpec.keepVisible;
  final cover = math.max(
    screen.width / video.width,
    screen.height / video.height,
  );
  // 札は動画の左右・上下のほぼ真ん中にあるので、縁が画面に収まる倍率の上限を幅・高さで求める。
  final keepW = screen.width / (video.width * keep.width);
  final keepH = screen.height / (video.height * keep.height);
  final s = math.min(cover, math.min(keepW, keepH));
  final w = video.width * s;
  final h = video.height * s;
  return Rect.fromLTWH((screen.width - w) / 2, (screen.height - h) / 2, w, h);
}

/// 動画の中の割合の四角を、画面の四角へ写す。
Rect gachaFxMap(Rect videoRect, Rect fraction) => Rect.fromLTWH(
  videoRect.left + fraction.left * videoRect.width,
  videoRect.top + fraction.top * videoRect.height,
  fraction.width * videoRect.width,
  fraction.height * videoRect.height,
);

/// 1 本の演出を流す道具。テストでは偽物に差し替える。
abstract class GachaFxClip {
  GachaFxSpec get spec;

  /// 最初から流す（[withSound] なら効果音も同時に）。
  Future<void> start({required bool withSound});

  /// 止める（飛ばしたとき・終わったとき）。
  Future<void> stop();

  /// 次に備えて頭へ戻しておく（黒いコマを出さないため）。
  Future<void> rewind();

  Widget buildView();
}

/// 4 本の動画と効果音を先に読み込んでおく。ガチャ画面が 1 個持つ。
class GachaFxLibrary {
  GachaFxLibrary({SoundSettingsRepository? soundSettings})
    : _soundSettings = soundSettings ?? SoundSettingsRepository();

  /// テストでは動画の再生器（端末の機能）を呼ばない。
  static bool disableForTests = false;

  final SoundSettingsRepository _soundSettings;
  final Map<Rarity, GachaFxClip> _clips = {};
  bool _started = false;
  bool _disposed = false;

  /// 読み込み済みの 1 本。まだなら null（そのときは Flutter の演出で代わりに見せる）。
  GachaFxClip? clipFor(Rarity r) => _clips[r];

  Future<bool> soundEnabled() => _soundSettings.loadEnabled();

  Future<void> preload() async {
    if (_started || disableForTests) return;
    _started = true;
    // SSR は出る割合が低いので最後。よく出る順に読む。
    for (final r in Rarity.values) {
      final clip = await _VideoClip.load(GachaFxSpec.of(r));
      if (_disposed) {
        await clip?.dispose();
        return;
      }
      if (clip != null) _clips[r] = clip;
    }
    // 動画の再生器は読み込むと「マナーモードでも鳴る」設定に変えるので、ここで戻す。
    await GachaFxAudioSession.useAmbient();
  }

  /// テスト用。読み込んだことにする。
  @visibleForTesting
  void debugSetClip(Rarity r, GachaFxClip clip) => _clips[r] = clip;

  Future<void> dispose() async {
    _disposed = true;
    for (final c in _clips.values) {
      if (c is _VideoClip) await c.dispose();
    }
    _clips.clear();
  }
}

/// iOS の音の扱い。ambient にするとマナーモードでは鳴らず、ほかのアプリの音（配信の BGM）も止めない。
class GachaFxAudioSession {
  static const _channel = MethodChannel('neta_gacha/audio_session');

  static Future<void> useAmbient() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _channel.invokeMethod<void>('useAmbient');
    } on Object catch (e) {
      debugPrint('audio session: $e');
    }
  }
}

class _VideoClip implements GachaFxClip {
  _VideoClip(this.spec, this._video, this._sound);

  @override
  final GachaFxSpec spec;
  final VideoPlayerController _video;
  final VideoPlayerController? _sound;

  static final _options = VideoPlayerOptions(mixWithOthers: true);

  static Future<_VideoClip?> load(GachaFxSpec spec) async {
    final video = VideoPlayerController.asset(
      spec.video,
      videoPlayerOptions: _options,
    );
    try {
      await video.initialize();
      await video.setVolume(0);
    } on Object catch (e) {
      debugPrint('gacha fx video ${spec.video}: $e');
      await video.dispose();
      return null;
    }
    VideoPlayerController? sound = VideoPlayerController.asset(
      spec.sound,
      videoPlayerOptions: _options,
    );
    try {
      await sound.initialize();
    } on Object catch (e) {
      debugPrint('gacha fx sound ${spec.sound}: $e');
      await sound.dispose();
      sound = null;
    }
    return _VideoClip(spec, video, sound);
  }

  @override
  Future<void> start({required bool withSound}) async {
    await GachaFxAudioSession.useAmbient();
    final sound = _sound;
    if (withSound && sound != null) {
      await sound.setVolume(1);
      await Future.wait([_video.play(), sound.play()]);
    } else {
      await _video.play();
    }
  }

  @override
  Future<void> stop() async {
    await _video.pause();
    await _sound?.pause();
  }

  @override
  Future<void> rewind() async {
    await _video.pause();
    await _video.seekTo(Duration.zero);
    await _sound?.pause();
    await _sound?.seekTo(Duration.zero);
  }

  @override
  Widget buildView() => VideoPlayer(_video);

  Future<void> dispose() async {
    await _video.dispose();
    await _sound?.dispose();
  }
}

/// 演出の最後の画面で選んだ次の一手。何も選ばずに閉じたら null。
enum GachaFxAction {
  /// 話した印を付けて戻る。
  talked,

  /// 印を付けずにもう 1 回引く。
  again,
}

/// 全画面で動画を流し、最後のコマで止めて札の文字を重ねる画面。
///
/// どこを押しても最後のコマへ飛ぶ。札が止まったあとに押すと閉じる。
/// 札の下の「話した」「もう 1 回」を押すと、その一手を結果として返して閉じる
/// （1 回引くたびの手数を減らすため）。
class GachaFxRoute extends PageRouteBuilder<GachaFxAction> {
  GachaFxRoute({
    required GachaFxClip clip,
    required bool withSound,
    required Widget face,
  }) : super(
         settings: const RouteSettings(name: 'gacha_fx'),
         opaque: true,
         transitionDuration: const Duration(milliseconds: 120),
         reverseTransitionDuration: const Duration(milliseconds: 220),
         pageBuilder: (context, _, _) =>
             GachaFxView(clip: clip, withSound: withSound, face: face),
         transitionsBuilder: (context, animation, _, child) =>
             FadeTransition(opacity: animation, child: child),
       );
}

class GachaFxView extends StatefulWidget {
  const GachaFxView({
    super.key,
    required this.clip,
    required this.withSound,
    required this.face,
  });

  final GachaFxClip clip;
  final bool withSound;

  /// 札に重ねる文字（場面の名前とネタ）。
  final Widget face;

  @override
  State<GachaFxView> createState() => _GachaFxViewState();
}

class _GachaFxViewState extends State<GachaFxView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  Duration _elapsed = Duration.zero;
  bool _ended = false;
  bool _closing = false;
  final Set<int> _hapticsDone = {};

  GachaFxSpec get _spec => widget.clip.spec;

  @override
  void initState() {
    super.initState();
    widget.clip.start(withSound: widget.withSound).whenComplete(() {
      if (mounted && !_ended) _ticker.start();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  int get _frame =>
      (_elapsed.inMicroseconds * GachaFxSpec.fps / 1000000).floor();

  bool get _settled => _ended || _frame >= _spec.settleFrame;

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    final f = _frame;
    _haptic(f, _spec.landFrame, HapticFeedback.lightImpact);
    _haptic(
      f,
      _spec.burstFrame,
      _spec.rarity.index >= Rarity.sr.index
          ? HapticFeedback.heavyImpact
          : HapticFeedback.mediumImpact,
    );
    if (f >= _spec.frames - 1) {
      _toEnd(stopClip: false);
    } else {
      setState(() {});
    }
  }

  void _haptic(int frame, int at, Future<void> Function() fn) {
    if (frame >= at && _hapticsDone.add(at)) fn();
  }

  void _toEnd({required bool stopClip}) {
    if (_ended) return;
    _ticker.stop();
    if (stopClip) widget.clip.stop();
    setState(() => _ended = true);
  }

  void _onTap() {
    if (!_settled) {
      _toEnd(stopClip: true);
      return;
    }
    _close(null);
  }

  void _close(GachaFxAction? action) {
    if (_closing) return;
    _closing = true;
    widget.clip.stop();
    Navigator.of(context).pop(action);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Semantics(
        button: true,
        label: _settled ? '閉じる' : '演出を飛ばす',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onTap,
          child: Material(
            color: Colors.black,
            child: LayoutBuilder(
              builder: (context, box) {
                final screen = Size(box.maxWidth, box.maxHeight);
                final videoRect = gachaFxVideoRect(screen);
                final textRect = gachaFxMap(videoRect, GachaFxSpec.textSafe);
                final rimRect = gachaFxMap(videoRect, GachaFxSpec.cardWithRim);
                return Stack(
                  children: [
                    Positioned.fromRect(
                      rect: videoRect,
                      child: widget.clip.buildView(),
                    ),
                    if (_ended)
                      Positioned.fromRect(
                        rect: videoRect,
                        child: Image.asset(
                          _spec.endStill,
                          key: const ValueKey('gacha_fx_end'),
                          fit: BoxFit.fill,
                          gaplessPlayback: true,
                        ),
                      ),
                    if (_settled) ...[
                      Positioned.fromRect(
                        rect: textRect,
                        child: _FadeUp(
                          // 札の文字は電話の幅で組み、iPad など札が大きい画面では札に合わせて拡大する
                          // （そのままだと大きな札の真ん中に小さな 1 行だけになる）。
                          child: FittedBox(
                            fit: textRect.width > gachaFxFaceWidth
                                ? BoxFit.contain
                                : BoxFit.scaleDown,
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: math.min(textRect.width, gachaFxFaceWidth),
                              child: widget.face,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: rimRect.left + rimRect.width * 0.04,
                        top: rimRect.top - 16,
                        child: _FadeUp(child: RarityBadge(_spec.rarity)),
                      ),
                      // 札が止まったあと、どこを押せば戻れるかを少し遅れて出す（初めての人が止まらないように）。
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: MediaQuery.paddingOf(context).bottom + 92,
                        child: const _BackHint(),
                      ),
                      Positioned(
                        left: 24,
                        right: 24,
                        bottom: MediaQuery.paddingOf(context).bottom + 24,
                        child: _FadeUp(
                          child: _NextActions(
                            onTalked: () => _close(GachaFxAction.talked),
                            onAgain: () => _close(GachaFxAction.again),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 札の下に置く「話した」「もう 1 回」。戻ってから押し直さずに済むようにする。
class _NextActions extends StatelessWidget {
  const _NextActions({required this.onTalked, required this.onAgain});

  final VoidCallback onTalked;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: _FxButton(
                key: const ValueKey('gacha_fx_talked'),
                label: '話した',
                icon: Icons.record_voice_over_rounded,
                background: const Color(0xFFFF6B4A),
                border: null,
                onTap: onTalked,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _FxButton(
                key: const ValueKey('gacha_fx_again'),
                label: 'もう 1 回',
                icon: Icons.refresh_rounded,
                background: const Color(0x33FFFFFF),
                border: const Color(0x99FFFFFF),
                onTap: onAgain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FxButton extends StatelessWidget {
  const _FxButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.border,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color? border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: background,
        shape: StadiumBorder(
          side: border == null ? BorderSide.none : BorderSide(color: border!),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              // 文字を大きくする設定でも 1 行に収める（入りきらなければ縮める）。
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 22, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: 'ZenMaruGothic',
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackHint extends StatefulWidget {
  const _BackHint();

  @override
  State<_BackHint> createState() => _BackHintState();
}

class _BackHintState extends State<_BackHint> {
  bool _shown = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: const Duration(milliseconds: 300),
        child: Center(
          child: Container(
            key: const ValueKey('gacha_fx_back_hint'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0x99000000),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.touch_app_rounded, size: 16, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'タップで戻る',
                  style: TextStyle(
                    fontFamily: 'ZenMaruGothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FadeUp extends StatelessWidget {
  const _FadeUp({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// レア度の札（N 白〜灰・R 青・SR 金・SSR 虹）。
class RarityBadge extends StatelessWidget {
  const RarityBadge(this.rarity, {super.key, this.size = 15});

  final Rarity rarity;
  final double size;

  static const _ssr = [
    Color(0xFFE8343F),
    Color(0xFFF59A1B),
    Color(0xFF2DB84C),
    Color(0xFF2F7BEA),
    Color(0xFF9A3FD6),
  ];

  @override
  Widget build(BuildContext context) {
    final (Color? fill, Gradient? gradient, Color fg) = switch (rarity) {
      Rarity.n => (const Color(0xFFE7E4EC), null, const Color(0xFF4A4558)),
      Rarity.r => (const Color(0xFF2F7BEA), null, Colors.white),
      Rarity.sr => (const Color(0xFFE0A21B), null, Colors.white),
      Rarity.ssr => (null, const LinearGradient(colors: _ssr), Colors.white),
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.6, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        gradient: gradient,
        borderRadius: BorderRadius.circular(size),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
      ),
      child: Text(
        rarity.label,
        style: TextStyle(
          fontFamily: 'ZenMaruGothic',
          fontSize: size,
          fontWeight: FontWeight.w900,
          color: fg,
          letterSpacing: 1,
          height: 1.2,
        ),
      ),
    );
  }
}
