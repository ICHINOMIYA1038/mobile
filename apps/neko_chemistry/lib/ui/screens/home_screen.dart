import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/progress_repository.dart';
import '../../data/units.dart';
import '../../logic/daily_planner.dart';
import '../../logic/quiz_controller.dart';
import '../../logic/today_service.dart';
import '../pro.dart';
import '../theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/cat_mascot.dart';
import '../widgets/growing_cat.dart';
import '../widgets/neko_button.dart';
import '../widgets/plan_parts.dart';
import 'quiz_screen.dart';
import 'settings_screen.dart';

/// 今日の 12 問。ホームの中心。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _service = TodayService();
  TodaySnapshot? _snap;
  CatAccessory _accessory = CatAccessory.none;
  bool _loadStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadStarted) {
      _loadStarted = true;
      _load();
    }
  }

  Future<void> _load() async {
    final snap = await _service.load(pro: ProScope.isPro(context));
    final accessoryId = await ProgressRepository().loadSelectedAccessory();
    if (!mounted) return;
    setState(() {
      _snap = snap;
      _accessory = CatAccessory.fromId(accessoryId);
    });
  }

  Future<void> _start() async {
    final s = _snap;
    if (s == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'daily_quiz'),
        builder: (_) => QuizScreen(
          controller: QuizController(
            dailyIds: s.daily.remaining,
            dailyTotal: s.daily.ids.length,
          ),
        ),
      ),
    );
    await _load();
  }

  Future<void> _addRound() async {
    await _service.addRound(pro: ProScope.isPro(context));
    await _load();
    if (mounted) await _start();
  }

  @override
  Widget build(BuildContext context) {
    final s = _snap;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: '設定',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context)
                .push(
                  MaterialPageRoute(
                    settings: const RouteSettings(name: 'settings'),
                    builder: (_) => const SettingsScreen(),
                  ),
                )
                .then((_) => _load()),
          ),
        ],
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: readablePadding(context, const EdgeInsets.fromLTRB(22, 0, 22, 24)),
                children: [
                  Text(
                    jpDate(s.today),
                    style: TextStyle(
                      color: AppColors.of(
                        context,
                      ).textPrimary.withValues(alpha: 0.6),
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    '今日の $kDailySize 問',
                    style: Theme.of(
                      context,
                    ).textTheme.headlineMedium?.copyWith(fontSize: 32),
                  ),
                  const SizedBox(height: 4),
                  _CatRow(snap: s, accessory: _accessory),
                  FadeSlideIn(
                    index: 0,
                    child: _TodayCard(
                      snap: s,
                      onStart: _start,
                      onMore: _addRound,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FadeSlideIn(index: 1, child: _RangeCard(snap: s)),
                  const SizedBox(height: 14),
                  FadeSlideIn(index: 2, child: _StreakRow(streak: s.streak)),
                ],
              ),
            ),
    );
  }
}

class _CatRow extends StatelessWidget {
  const _CatRow({required this.snap, required this.accessory});

  final TodaySnapshot snap;
  final CatAccessory accessory;

  String get _say {
    final d = snap.daily;
    if (d.isDone) return '今日の分、できたね！';
    if (d.answered.isNotEmpty) return 'あと ${d.remaining.length} 問！';
    if (snap.reviewCount > 0) return '苦手が ${snap.reviewCount} 問、戻ってきたよ';
    final days = snap.outlook.daysLeft;
    if (days != null && days >= 0 && days <= 3) return 'テストまで あと $days 日！';
    return 'いっしょに解こう';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        GrowingCat(growth: snap.growth, accessory: accessory, size: 128),
        const SizedBox(width: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 64),
            child: PopIn(
              key: ValueKey(_say),
              child: _Bubble(text: _say),
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.of(context).cardBackground,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomRight: Radius.circular(18),
          bottomLeft: Radius.circular(4),
        ),
        border: Border.all(color: nekoOrange.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.of(context).textPrimary,
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.snap,
    required this.onStart,
    required this.onMore,
  });

  final TodaySnapshot snap;
  final VoidCallback onStart;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final d = snap.daily;
    final remaining = d.remaining.length;
    final minutes = (remaining * 40 / 60).ceil();

    Widget dotLabel(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(t, style: TextStyle(fontSize: 14, color: colors.textPrimary)),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: d.isDone
          ? Column(
              children: [
                Row(
                  children: [
                    const PopIn(child: _DoneStamp()),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        '${d.ids.length} 問中 ${d.correct} 問 正解',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                NekoButton(
                  key: const ValueKey('more_round'),
                  label: 'もう $kDailySize 問',
                  color: labMint,
                  onTap: onMore,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    CountUp(
                      value: remaining,
                      style: const TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                        color: nekoOrange,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '問',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '約 $minutes 分',
                      style: TextStyle(
                        color: colors.textPrimary.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    if (snap.reviewCount > 0)
                      dotLabel(Colors.redAccent, '苦手の戻り ${snap.reviewCount}'),
                    dotLabel(labMint, '範囲から ${snap.newCount}'),
                  ],
                ),
                if (d.answered.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _ProgressDots(total: d.ids.length, done: d.answered.length),
                ],
                const SizedBox(height: 16),
                NekoButton(
                  key: const ValueKey('start_daily'),
                  label: d.answered.isEmpty
                      ? '${d.ids.length} 問をはじめる'
                      : 'つづきから（${d.answered.length + 1} 問目）',
                  onTap: d.ids.isEmpty ? null : onStart,
                ),
              ],
            ),
    );
  }
}

class _DoneStamp extends StatelessWidget {
  const _DoneStamp();

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.15,
      child: Container(
        width: 76,
        height: 76,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFD9433B), width: 4),
        ),
        // 文字を大きくする設定でも丸の中で割れないように縮める。
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'できた',
            style: TextStyle(
              color: Color(0xFFD9433B),
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  const _ProgressDots({required this.total, required this.done});
  final int total;
  final int done;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < total; i++)
          Expanded(
            child: Container(
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: i < done
                    ? nekoOrange
                    : nekoOrange.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    );
  }
}

class _RangeCard extends StatelessWidget {
  const _RangeCard({required this.snap});
  final TodaySnapshot snap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final plan = snap.plan;
    final o = snap.outlook;
    final days = o.daysLeft;
    final units = plan == null || plan.units.isEmpty
        ? 'ぜんぶの単元'
        : [
            for (final u in kAllUnits)
              if (plan.units.contains(u)) u,
          ].join('・');

    return Pressable(
      onTap: () => ShellTabs.select(context, 1),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: labMint.withValues(alpha: 0.4), width: 1.5),
        ),
        child: plan == null
            ? Row(
                children: [
                  const Icon(Icons.event, color: labMint),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'テストの日と範囲を決める',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: colors.textPrimary.withValues(alpha: 0.4),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          plan.testDate == null
                              ? 'テストの範囲'
                              : 'テスト ${shortDate(plan.testDate!)} まで',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      if (days != null)
                        Text(
                          days > 0
                              ? 'あと $days 日'
                              : days == 0
                              ? '今日！'
                              : 'おつかれさま',
                          style: const TextStyle(
                            color: nekoOrange,
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    units,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.textPrimary.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: o.rangeTotal == 0
                                  ? 0
                                  : o.rangeDone / o.rangeTotal,
                            ),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 8,
                              color: labMint,
                              backgroundColor: labMint.withValues(alpha: 0.15),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${o.rangeDone} / ${o.rangeTotal}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _StreakRow extends StatelessWidget {
  const _StreakRow({required this.streak});
  final StreakData streak;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final n = streak.current;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              Icons.pets,
              size: 18,
              color: i < (n % 7 == 0 && n > 0 ? 7 : n % 7)
                  ? nekoOrange
                  : nekoOrange.withValues(alpha: 0.18),
            ),
          ),
        const SizedBox(width: 8),
        Text(
          n > 0 ? '$n 日つづいてる' : '今日からはじめよう',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: colors.textPrimary.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}
