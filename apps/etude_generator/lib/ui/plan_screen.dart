import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ad_service.dart';
import '../data/prompt_generator.dart';
import '../data/purchase_repository.dart';
import '../data/session_plan.dart';
import '../data/ties.dart';
import '../main.dart' show GeneratorScreen;
import '../models/etude_prompt.dart';
import '../theme/app_colors.dart';
import 'remove_ads_sheet.dart';
import 'tie_screen.dart';
import 'widgets/ad_banner_slot.dart';
import 'widgets/block_button.dart';

/// 稽古の進行表。名前回し → ワンワード → 組ごとのエチュード → 振り返り を時間つきで回す。
/// 稽古のたびに開く最初の画面。
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  final _store = SessionStore();
  SessionPlan? _plan;
  Set<String> _days = {};
  bool _privacyOptionsRequired = false;

  // 名前回しなどのウォームアップのタイマー。終了予定時刻から残りを出す。
  Timer? _timer;
  DateTime? _endsAt;
  int _secondsLeft = 0;
  bool _running = false;

  /// 済の印を弾ませるのは、いま済ませた行だけ（開き直したときは静かに出す）。
  final Set<PlanItem> _justDone = {};

  /// 行を順に出す動きは、開いた直後に一度だけ。送って作り直された行まで
  /// 遅れて出ると、長い進行表を下へ送ったときに一瞬空白に見える。
  DateTime? _shownAt;
  bool get _introOver {
    final shownAt = _shownAt;
    return shownAt != null &&
        clock.now().difference(shownAt) > const Duration(milliseconds: 900);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _prepareAds();
  }

  Future<void> _load() async {
    final plan = await _store.loadPlan();
    final days = await _store.loadDays().catchError((_) => <String>{});
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _days = days;
    });
    _shownAt = clock.now();
  }

  // 広告を出す画面に着く前に、同意の確認（UMP）と SDK の準備を済ませておく。
  Future<void> _prepareAds() async {
    await AdService.ensureInitialized();
    final required = await AdService.isPrivacyOptionsRequired();
    if (mounted) setState(() => _privacyOptionsRequired = required);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _save() async {
    final plan = _plan;
    if (plan == null) return;
    try {
      await _store.savePlan(plan);
    } catch (_) {}
  }

  void _update(VoidCallback change) {
    setState(change);
    _save();
  }

  // ---- ウォームアップのタイマー ----

  void _startWarmup(PlanItem item) {
    HapticFeedback.selectionClick();
    setState(() {
      _running = true;
      _secondsLeft = item.minutes * 60;
      _endsAt = clock.now().add(Duration(minutes: item.minutes));
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  void _tick() {
    final endsAt = _endsAt;
    if (!mounted || endsAt == null) return;
    final remaining = endsAt.difference(clock.now()).inSeconds;
    if (remaining <= 0) {
      _timer?.cancel();
      HapticFeedback.heavyImpact();
      setState(() => _secondsLeft = 0);
    } else if (remaining != _secondsLeft) {
      setState(() => _secondsLeft = remaining);
    }
  }

  void _stopWarmup() {
    _timer?.cancel();
    _running = false;
    _endsAt = null;
  }

  // ---- 進める ----

  void _markDone(PlanItem item) {
    final plan = _plan;
    if (plan == null || !mounted) return;
    setState(() {
      item.done = true;
      _justDone.add(item);
      _stopWarmup();
    });
    _save();
    if (plan.finished) _complete(plan);
  }

  Future<void> _complete(SessionPlan plan) async {
    Celebration.burst(
      context,
      colors: [for (final c in tapeColors) Color(c), stageRed],
    );
    AppInsights.logEvent(
      'session_complete',
      parameters: {'length': plan.length, 'items': plan.items.length},
    );
    try {
      final days = await _store.addDay(dayKey(clock.now()));
      if (mounted) setState(() => _days = days);
    } catch (_) {}
    // 進行表を 1 本回し終えた直後。流れが切れない所なので、ここでだけ依頼の候補にする。
    unawaited(ReviewPrompter.instance.recordWin());
  }

  void _openEtude(PlanItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'ties'),
        builder: (_) => TieScreen(
          prompt: item.prompt,
          players: item.players,
          genre: item.genre,
          minutes: item.minutes,
          onFinished: () => _markDone(item),
          onPromptChanged: (prompt) {
            if (mounted) _update(() => item.prompt = prompt);
          },
        ),
      ),
    );
  }

  void _openGenerator() {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'generator'),
        builder: (_) => GeneratorScreen(onAddToPlan: _addPrompt),
      ),
    );
  }

  void _addPrompt(EtudePrompt prompt) {
    final plan = _plan;
    if (plan == null) return;
    _update(() => plan.addEtude(plan.newEtude(prompt: prompt)));
  }

  Future<void> _changeLength(int length) async {
    final plan = _plan;
    if (plan == null || plan.length == length) return;
    // 済の印や、組・時間の変更が黙って消えないよう、手を入れた後は確かめる。
    if (plan.started || !plan.isTemplate) {
      final ok = await showDialog<bool>(
        context: context,
        routeSettings: const RouteSettings(name: 'plan_reset_confirm'),
        builder: (context) => AlertDialog(
          title: const Text('進行表を組み直しますか？'),
          content: Text(plan.started ? '済の印と、組や時間の変更は消えます。' : '組や時間の変更は消えます。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('やめる'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('組み直す'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    _stopWarmup();
    _update(() => _plan = SessionPlan.template(length, day: plan.day));
  }

  void _restart() {
    _stopWarmup();
    _justDone.clear();
    _update(() => _plan!.resetProgress());
  }

  Future<void> _editItem(PlanItem item) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      routeSettings: const RouteSettings(name: 'plan_item_edit'),
      backgroundColor: context.colors.background,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          void change(VoidCallback c) {
            setSheet(c);
            _update(() {});
          }

          return _ItemEditor(
            item: item,
            onChanged: change,
            onRemove: () {
              Navigator.pop(sheetContext);
              _removeItem(item);
            },
          );
        },
      ),
    );
  }

  void _removeItem(PlanItem item) {
    final plan = _plan;
    if (plan == null) return;
    final index = plan.items.indexOf(item);
    if (index < 0) return;
    _update(() => plan.items.removeAt(index));
    final title = item.isEtude ? 'エチュード ${item.title}' : item.title;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$titleを外しました'),
          // 取り消しのボタンがあっても、下の「始める」を隠したまま残さない。
          persist: false,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: '元に戻す',
            onPressed: () {
              if (!mounted || _plan != plan) return;
              _update(
                () =>
                    plan.items.insert(index.clamp(0, plan.items.length), item),
              );
            },
          ),
        ),
      );
  }

  // ---- 表示 ----

  static const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final plan = _plan;
    final adsRemoved = PurchaseScope.adsRemoved(context);
    final now = clock.now();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.background,
        toolbarHeight: 48,
        actions: [
          if (_privacyOptionsRequired && !adsRemoved)
            IconButton(
              tooltip: '広告の同意設定',
              icon: const Icon(Icons.privacy_tip_outlined),
              onPressed: () => AdService.showPrivacyOptionsForm(),
            ),
          if (purchasesEnabled && !adsRemoved)
            IconButton(
              tooltip: '広告を消す',
              icon: const Icon(Icons.workspace_premium_outlined),
              onPressed: () => showRemoveAdsSheet(context),
            ),
          // 前の版はお題を引くだけのアプリだった。その入口がさいころだけだと
          // 見つけにくいので、字を添える。
          Tooltip(
            message: 'お題を引く',
            child: TextButton.icon(
              onPressed: _openGenerator,
              style: TextButton.styleFrom(
                foregroundColor: colors.textPrimary,
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.casino_rounded, size: 22),
              label: const Text(
                'お題だけ',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                maxLines: 1,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: plan == null
          ? const SizedBox.expand()
          : SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(child: _buildBody(plan, now)),
                  Padding(
                    padding: readablePadding(
                      context,
                      const EdgeInsets.fromLTRB(22, 0, 22, 10),
                    ),
                    child: _buildMainButton(plan),
                  ),
                  const AdBannerSlot(),
                  if (purchasesEnabled && !adsRemoved)
                    TextButton(
                      onPressed: () => showRemoveAdsSheet(context),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.textMuted,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text(
                        '広告を消す',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  // 見出し・行・足すボタンを 1 本の CustomScrollView に並べる。以前は ListView の中に
  // shrinkWrap の ReorderableListView を入れていて、組が多いと下まで送ったときに行が
  // 描かれず空白になっていた（2026-12-07 の操作性の確かめ）。
  Widget _buildBody(SessionPlan plan, DateTime now) {
    final colors = context.colors;
    final pad = readablePadding(
      context,
      const EdgeInsets.fromLTRB(22, 0, 22, 20),
    );
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: pad.copyWith(bottom: 14),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        '今日の稽古',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Text(
                      '${now.month}/${now.day}（${_weekdays[now.weekday - 1]}）',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _LengthSegment(value: plan.length, onChanged: _changeLength),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: pad.copyWith(top: 0, bottom: 0),
          sliver: _buildList(plan),
        ),
        SliverPadding(
          padding: pad.copyWith(top: 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!plan.finished)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          _update(() => plan.addEtude(plan.newEtude())),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('エチュードを足す'),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                _PracticeCalendar(days: _days, today: now),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildList(SessionPlan plan) {
    final current = plan.currentIndex;
    return SliverReorderableList(
      itemCount: plan.items.length,
      onReorderItem: (from, to) =>
          _update(() => plan.items.insert(to, plan.items.removeAt(from))),
      itemBuilder: (context, i) {
        final item = plan.items[i];
        final isCurrent = i == current;
        final row = _PlanRow(
          item: item,
          colorIndex: i,
          current: isCurrent,
          running: isCurrent && _running,
          secondsLeft: _secondsLeft,
          animateSeal: _justDone.contains(item),
          onTap: item.done ? null : () => _editItem(item),
        );
        return ReorderableDelayedDragStartListener(
          key: ObjectKey(item),
          index: i,
          enabled: !item.done,
          child: _introOver ? row : FadeSlideIn(index: i, child: row),
        );
      },
    );
  }

  Widget _buildMainButton(SessionPlan plan) {
    final index = plan.currentIndex;
    if (plan.items.isEmpty) {
      // 行を全部外したとき。「おつかれさまでした」ではなく、組み直す道を出す。
      return Pressable(
        onTap: () {
          _stopWarmup();
          _update(
            () => _plan = SessionPlan.template(plan.length, day: plan.day),
          );
        },
        child: const BlockButton(label: '進行表を組み直す', filled: false),
      );
    }
    if (index == null) {
      return Pressable(
        onTap: _restart,
        child: const BlockButton(label: 'おつかれさまでした：もう一度', filled: false),
      );
    }
    final item = plan.items[index];
    final (String label, VoidCallback onTap) = item.isEtude
        ? ('次へ：${item.title}のお題を引く', () => _openEtude(item))
        : !_running
        ? ('始める：${item.title}', () => _startWarmup(item))
        : ('済んだ：次へ', () => _markDone(item));
    return Pressable(
      onTap: onTap,
      child: BlockButton(label: label, filled: true),
    );
  }
}

class _LengthSegment extends StatelessWidget {
  const _LengthSegment({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: colors.textPrimary, width: 2),
      ),
      child: Row(
        children: [
          for (final length in SessionPlan.lengths)
            Expanded(
              child: Semantics(
                button: true,
                selected: length == value,
                child: GestureDetector(
                  onTap: () => onChanged(length),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    color: length == value
                        ? colors.textPrimary
                        : Colors.transparent,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    alignment: Alignment.center,
                    child: Text(
                      '$length分',
                      style: TextStyle(
                        color: length == value
                            ? colors.background
                            : colors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.item,
    required this.colorIndex,
    required this.current,
    required this.running,
    required this.secondsLeft,
    required this.animateSeal,
    required this.onTap,
  });

  final PlanItem item;
  final int colorIndex;
  final bool current;
  final bool running;
  final int secondsLeft;
  final bool animateSeal;
  final VoidCallback? onTap;

  // 行の色は種類で決める（ウォームアップ＝黄・青、エチュード＝赤、振り返り＝緑）。
  Color get _tapeColor => switch (item.kind) {
    PlanKind.warmup => Color(tapeColors[colorIndex.isEven ? 0 : 1]),
    PlanKind.etude => Color(tapeColors[2]),
    PlanKind.wrap => Color(tapeColors[3]),
  };

  String get _title => item.isEtude ? 'エチュード ${item.title}' : item.title;

  String get _note {
    if (!item.isEtude) return item.note;
    final prompt = item.prompt;
    if (prompt != null) return prompt.title;
    return '${item.players}人・${item.genre}・お題はその場で引く';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final muted = item.done;
    final m = secondsLeft ~/ 60;
    final s = (secondsLeft % 60).toString().padLeft(2, '0');
    final total = item.minutes * 60;

    Widget trailing;
    if (item.done) {
      final seal = Transform.rotate(
        angle: -.21,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: sealRed, width: 2.5),
          ),
          child: const Text(
            '済',
            style: TextStyle(
              color: sealRed,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      );
      trailing = animateSeal ? PopIn(child: seal) : seal;
    } else if (running) {
      trailing = Text(
        '$m:$s',
        style: const TextStyle(
          color: stageRed,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
    } else {
      trailing = Text(
        '${item.minutes}分',
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }

    return Material(
      color: current ? const Color(0xFFFFF3C4) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.borderSoft)),
          ),
          child: Row(
            children: [
              Transform(
                transform: Matrix4.skewY(-.105),
                child: Container(width: 10, height: 46, color: _tapeColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title,
                      style: TextStyle(
                        color: muted
                            ? colors.textMuted
                            : current
                            ? const Color(0xFF282528)
                            : colors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    Text(
                      _note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: current
                            ? const Color(0xFF746D68)
                            : colors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    if (running) ...[
                      const SizedBox(height: 6),
                      ClipRect(
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : 1 - secondsLeft / total,
                          minHeight: 6,
                          color: stageRed,
                          backgroundColor: const Color(0xFFE7DDD0),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// 今月の稽古の回数と、直近 10 日の印。
class _PracticeCalendar extends StatelessWidget {
  const _PracticeCalendar({required this.days, required this.today});
  final Set<String> days;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final month = '${today.year}-${today.month.toString().padLeft(2, '0')}';
    final count = days.where((d) => d.startsWith(month)).length;
    final todayKey = dayKey(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${today.month}月の稽古',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
            ),
            CountUp(
              value: count,
              format: (v) => '$v 回',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 9; i >= 0; i--) ...[
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Builder(
                    builder: (context) {
                      final key = dayKey(today.subtract(Duration(days: i)));
                      final done = days.contains(key);
                      final isToday = key == todayKey;
                      return Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: done ? stageRed : Colors.transparent,
                          border: Border.all(
                            color: done || isToday
                                ? stageRed
                                : colors.borderStrong,
                            width: isToday && !done ? 2.5 : 1.5,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (i > 0) const SizedBox(width: 6),
            ],
          ],
        ),
      ],
    );
  }
}

class _ItemEditor extends StatelessWidget {
  const _ItemEditor({
    required this.item,
    required this.onChanged,
    required this.onRemove,
  });

  final PlanItem item;
  final void Function(VoidCallback) onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget choices<T>(
      List<T> values,
      T selected,
      String Function(T) label,
      void Function(T) pick,
    ) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(label(v)),
            selected: v == selected,
            onSelected: (_) => onChanged(() => pick(v)),
          ),
      ],
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(
        text,
        style: TextStyle(color: colors.textMuted, fontSize: 12),
      ),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.isEtude ? 'エチュード ${item.title}' : item.title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            heading('時間'),
            choices<int>(
              item.isEtude ? PromptGenerator.durations : const [2, 3, 5, 10],
              item.minutes,
              (v) => '$v分',
              (v) {
                item.minutes = v;
                if (item.prompt != null) item.prompt = null;
              },
            ),
            if (item.isEtude) ...[
              heading('人数'),
              choices<int>(const [2, 3, 4], item.players, (v) => '$v人', (v) {
                item.players = v;
                item.prompt = null;
              }),
              heading('ジャンル'),
              choices<String>(PromptGenerator.genres, item.genre, (v) => v, (
                v,
              ) {
                item.genre = v;
                item.prompt = null;
              }),
            ],
            const SizedBox(height: 18),
            TextButton.icon(
              onPressed: onRemove,
              icon: const Icon(Icons.remove_circle_outline_rounded),
              label: const Text('この行を外す'),
              style: TextButton.styleFrom(foregroundColor: colors.accentDeep),
            ),
          ],
        ),
      ),
    );
  }
}
