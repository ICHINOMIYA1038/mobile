import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/progress_repository.dart';
import '../../data/study_store.dart';
import '../../logic/cat_growth.dart';
import '../../logic/daily_planner.dart';
import '../../logic/today_service.dart';
import '../../models/question.dart';
import '../pro.dart';
import '../theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/growing_cat.dart';
import '../widgets/neko_button.dart';
import '../widgets/plan_parts.dart';

/// 初回だけ、テストの日と範囲を 1 画面 1 問で聞く。最後に 1 日の量を見せる。
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  final _service = TodayService();
  int _page = 0;
  DateTime? _testDate;
  Set<String> _units = {};
  List<Question>? _questions;

  static const _pageCount = 3;

  @override
  void initState() {
    super.initState();
    _service.allQuestions().then((q) {
      if (mounted) setState(() => _questions = q);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish({bool save = true}) async {
    if (save) {
      await _service.savePlan(
        TestPlan(testDate: _testDate, units: _units),
        pro: ProScope.isPro(context),
      );
    }
    await ProgressRepository().markOnboardingSeen();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'home'),
        builder: (_) => const AppShell(),
      ),
    );
  }

  void _go(int page) {
    setState(() => _page = page);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(page);
    } else {
      _pageController.animateToPage(
        page,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _setDate(DateTime? date) {
    setState(() => _testDate = date);
    _go(1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ReadableWidth(
          child: Column(
            children: [
              Row(
                children: [
                  if (_page > 0)
                    IconButton(
                      tooltip: '戻る',
                      onPressed: () => _go(_page - 1),
                      icon: const Icon(Icons.arrow_back),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => _finish(save: false),
                    child: const Text('スキップ'),
                  ),
                ],
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [_datePage(), _unitPage(), _planPage()],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_pageCount, (i) {
                    final active = i == _page;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: active ? 20 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: active
                            ? nekoOrange
                            : nekoOrange.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(String text) => Text(
    text,
    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30),
    textAlign: TextAlign.center,
  );

  Widget _datePage() {
    final today = dayOnly(DateTime.now());
    final options = <(String, DateTime?)>[
      ('1 週間後', today.add(const Duration(days: 7))),
      ('2 週間後', today.add(const Duration(days: 14))),
      ('1 か月後', today.add(const Duration(days: 30))),
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      children: [
        const SizedBox(height: 8),
        const Center(
          child: GrowingCat(
            growth: CatGrowth(level: 0, points: 0, currentStreak: 0),
            size: 130,
          ),
        ),
        const SizedBox(height: 20),
        _title('次のテストは\nいつ？'),
        const SizedBox(height: 28),
        for (final (i, (label, date)) in options.indexed)
          FadeSlideIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _OptionTile(
                label: label,
                trailing: shortDate(date!),
                onTap: () => _setDate(date),
              ),
            ),
          ),
        FadeSlideIn(
          index: 3,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OptionTile(
              label: '日付を選ぶ',
              icon: Icons.calendar_month,
              onTap: () async {
                final d = await pickTestDate(context, _testDate);
                if (d != null) _setDate(d);
              },
            ),
          ),
        ),
        FadeSlideIn(
          index: 4,
          child: _OptionTile(
            label: 'まだ決まっていない',
            muted: true,
            onTap: () => _setDate(null),
          ),
        ),
      ],
    );
  }

  /// 小さい画面や大きな文字でも押すボタンが一覧の下に隠れないよう、ボタンは下に固定する。
  Widget _withButton(Widget list, Widget button) => Column(
    children: [
      Expanded(child: list),
      Padding(padding: const EdgeInsets.fromLTRB(24, 8, 24, 12), child: button),
    ],
  );

  Widget _unitPage() {
    return _withButton(
      ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          const SizedBox(height: 8),
          _title('範囲は？'),
          const SizedBox(height: 20),
          UnitPicker(
            selected: _units,
            onChanged: (u) => setState(() => _units = u),
          ),
          const SizedBox(height: 16),
        ],
      ),
      NekoButton(label: '次へ', onTap: () => _go(2)),
    );
  }

  Widget _planPage() {
    final q = _questions;
    final o = q == null
        ? null
        : outlook(
            all: q,
            plan: TestPlan(testDate: _testDate, units: _units),
            seen: const {},
            today: DateTime.now(),
          );
    final days = daysUntil(_testDate, DateTime.now());
    return _withButton(
      ListView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        children: [
          const SizedBox(height: 8),
          const Center(
            child: GrowingCat(
              growth: CatGrowth(level: 0, points: 0, currentStreak: 1),
              size: 150,
            ),
          ),
          const SizedBox(height: 12),
          _title('毎日 $kDailySize 問'),
          const SizedBox(height: 16),
          if (days != null)
            Center(
              child: Text(
                'テストまで あと $days 日',
                style: const TextStyle(
                  color: nekoOrange,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (o != null)
            Text(
              planSentence(o, _testDate),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          const SizedBox(height: 12),
          const _ReviewSteps(),
          const SizedBox(height: 16),
        ],
      ),
      NekoButton(label: 'はじめる', onTap: _finish),
    );
  }
}

/// 「まちがえた問題は 翌日 → 3 日後 → 7 日後 に戻る」を絵で。
class _ReviewSteps extends StatelessWidget {
  const _ReviewSteps();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget box(String label, int i) => PopIn(
      delay: Duration(milliseconds: 200 + i * 160),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: nekoOrange.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: nekoOrange.withValues(alpha: 0.5)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: nekoOrange,
          ),
        ),
      ),
    );
    final arrow = Icon(
      Icons.arrow_forward,
      size: 16,
      color: colors.textPrimary.withValues(alpha: 0.4),
    );
    return Semantics(
      label: 'まちがえた問題は翌日、3日後、7日後に戻ってきます',
      excludeSemantics: true,
      child: Column(
        children: [
          // 小さい画面で文字を大きくすると横にはみ出すので、行ごと縮める。
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.close, color: Colors.redAccent, size: 20),
                const SizedBox(width: 6),
                arrow,
                const SizedBox(width: 6),
                box('翌日', 0),
                const SizedBox(width: 6),
                arrow,
                const SizedBox(width: 6),
                box('3 日後', 1),
                const SizedBox(width: 6),
                arrow,
                const SizedBox(width: 6),
                box('7 日後', 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.label,
    required this.onTap,
    this.trailing,
    this.icon,
    this.muted = false,
  });

  final String label;
  final String? trailing;
  final IconData? icon;
  final bool muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: muted ? Colors.transparent : colors.cardBackground,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: muted
                  ? colors.textPrimary.withValues(alpha: 0.15)
                  : nekoOrange.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: nekoOrange),
                const SizedBox(width: 10),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: muted
                      ? colors.textPrimary.withValues(alpha: 0.6)
                      : colors.textPrimary,
                ),
              ),
              const Spacer(),
              if (trailing != null)
                Text(
                  trailing!,
                  style: TextStyle(
                    color: colors.textPrimary.withValues(alpha: 0.5),
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
