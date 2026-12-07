import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/progress_repository.dart';
import '../../logic/cat_growth.dart';
import '../theme.dart';
import '../widgets/cat_mascot.dart';
import '../widgets/growing_cat.dart';
import 'accessory_screen.dart';
import 'progress_screen.dart';

/// 猫の部屋。続けた日数と正解数で猫が育ち、部屋の物が増える。
class CatRoomScreen extends StatefulWidget {
  const CatRoomScreen({super.key});

  @override
  State<CatRoomScreen> createState() => _CatRoomScreenState();
}

class _CatRoomScreenState extends State<CatRoomScreen> {
  final _repo = ProgressRepository();
  CatGrowth? _growth;
  StreakData _streak = const StreakData();
  int _correct = 0;
  CatAccessory _accessory = CatAccessory.none;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final streak = await _repo.loadStreak();
    final correct = await _repo.loadTotalCorrect();
    final acc = await _repo.loadSelectedAccessory();
    if (!mounted) return;
    setState(() {
      _streak = streak;
      _correct = correct;
      _accessory = CatAccessory.fromId(acc);
      _growth = CatGrowth.from(
        totalCorrect: correct,
        bestStreak: streak.best,
        currentStreak: streak.current,
      );
    });
  }

  void _push(String name, Widget screen) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            settings: RouteSettings(name: name),
            builder: (_) => screen,
          ),
        )
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final g = _growth;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('猫の部屋')),
      body: g == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: readablePadding(context, const EdgeInsets.fromLTRB(20, 0, 20, 24)),
              children: [
                Center(
                  child: GrowingCat(
                    growth: g,
                    accessory: _accessory,
                    size: 300,
                    showRoom: true,
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: PopIn(
                    key: ValueKey(g.level),
                    child: Text(
                      g.name,
                      key: const ValueKey('cat_stage'),
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium?.copyWith(fontSize: 30),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (!g.isMax) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: g.progress),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 10,
                        color: nekoOrange,
                        backgroundColor: nekoOrange.withValues(alpha: 0.15),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      '「${g.nextName}」まで あと ${g.nextAt! - g.points}',
                      style: TextStyle(
                        color: colors.textPrimary.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        icon: Icons.pets,
                        value: _streak.current,
                        unit: '日つづいてる',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Stat(
                        icon: Icons.check_circle,
                        value: _correct,
                        unit: '問 正解',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _LinkTile(
                  icon: Icons.checkroom,
                  title: 'きせかえ',
                  onTap: () => _push('accessory', AccessoryScreen()),
                ),
                _LinkTile(
                  icon: Icons.bar_chart,
                  title: '進捗',
                  onTap: () => _push('progress', ProgressScreen()),
                ),
              ],
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.unit});
  final IconData icon;
  final int value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: nekoOrange, size: 20),
          const SizedBox(height: 4),
          CountUp(
            value: value,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w900,
              color: colors.textPrimary,
            ),
          ),
          Text(
            unit,
            style: TextStyle(
              fontSize: 13,
              color: colors.textPrimary.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          leading: Icon(icon, color: nekoOrange),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    );
  }
}
