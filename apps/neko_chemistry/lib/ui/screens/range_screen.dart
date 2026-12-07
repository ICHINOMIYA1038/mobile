import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/progress_repository.dart';
import '../../data/study_store.dart';
import '../../logic/daily_planner.dart';
import '../../logic/quiz_controller.dart';
import '../../logic/today_service.dart';
import '../../models/question.dart';
import '../pro.dart';
import '../theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/neko_button.dart';
import '../widgets/plan_parts.dart';
import 'glossary_screen.dart';
import 'quiz_screen.dart';
import 'quiz_setup_screen.dart';

/// テストの日と範囲を決める。下に、自由に解く入口（ランダム・分野・苦手・ブックマーク・用語集）。
class RangeScreen extends StatefulWidget {
  const RangeScreen({super.key});

  @override
  State<RangeScreen> createState() => _RangeScreenState();
}

class _RangeScreenState extends State<RangeScreen> {
  final _service = TodayService();
  final _store = StudyStore();
  final _progress = ProgressRepository();

  bool _loaded = false;
  DateTime? _testDate;
  Set<String> _units = {};
  List<Question> _questions = const [];
  Map<String, bool> _seen = const {};
  int _weakCount = 0;
  int _bookmarkCount = 0;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final plan = await _store.loadPlan();
    final questions = await _service.allQuestions();
    final seen = await _store.loadSeen();
    final weak = await _progress.loadWeakQuestionIds();
    final bookmarks = await _progress.loadBookmarkedQuestionIds();
    if (!mounted) return;
    setState(() {
      if (!_dirty) {
        _testDate = plan?.testDate;
        _units = {...?plan?.units};
      }
      _questions = questions;
      _seen = seen;
      _weakCount = weak.length;
      _bookmarkCount = bookmarks.length;
      _loaded = true;
    });
  }

  /// 選んだ日付・単元はその場で保存する。「この範囲で決める」を押さずに
  /// ほかのタブへ移っても、選んだ範囲が消えないように。
  Future<void> _saving = Future.value();
  void _autoSave() {
    final plan = TestPlan(testDate: _testDate, units: _units);
    final pro = ProScope.isPro(context);
    _saving = _saving.then((_) => _service.savePlan(plan, pro: pro));
  }

  Future<void> _save() async {
    final pro = ProScope.isPro(context);
    await _saving;
    await _service.savePlan(
      TestPlan(testDate: _testDate, units: _units),
      pro: pro,
    );
    if (!mounted) return;
    setState(() => _dirty = false);
    ShellTabs.select(context, 0);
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
    final colors = AppColors.of(context);
    final o = outlook(
      all: _questions,
      plan: TestPlan(testDate: _testDate, units: _units),
      seen: _seen,
      today: DateTime.now(),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('テスト範囲')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: readablePadding(
                context,
                const EdgeInsets.fromLTRB(20, 4, 20, 28),
              ),
              children: [
                Material(
                  color: colors.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                  child: ListTile(
                    key: const ValueKey('test_date_row'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    leading: const Icon(Icons.event, color: nekoOrange),
                    title: const Text('テストの日'),
                    trailing: Text(
                      _testDate == null ? '決まっていない' : jpDate(_testDate!),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: colors.textPrimary,
                      ),
                    ),
                    onTap: () async {
                      final d = await pickTestDate(context, _testDate);
                      if (d != null) {
                        setState(() {
                          _testDate = d;
                          _dirty = true;
                        });
                        _autoSave();
                      }
                    },
                  ),
                ),
                if (_testDate != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        setState(() {
                          _testDate = null;
                          _dirty = true;
                        });
                        _autoSave();
                      },
                      child: const Text('日付を外す'),
                    ),
                  )
                else
                  const SizedBox(height: 12),
                UnitPicker(
                  selected: _units,
                  onChanged: (u) {
                    setState(() {
                      _units = u;
                      _dirty = true;
                    });
                    _autoSave();
                  },
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: labMint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    planSentence(o, _testDate),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                NekoButton(
                  key: const ValueKey('save_plan'),
                  label: 'この範囲で決める',
                  onTap: _save,
                ),
                const SizedBox(height: 32),
                Text('自由に解く', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 0,
                  child: _FreeTile(
                    icon: Icons.shuffle,
                    title: 'ランダムに挑戦',
                    color: nekoOrange,
                    onTap: () => _push(
                      'quiz_setup',
                      const QuizSetupScreen(byUnit: false),
                    ),
                  ),
                ),
                FadeSlideIn(
                  index: 1,
                  child: _FreeTile(
                    icon: Icons.category,
                    title: '分野を選んで挑戦',
                    color: labMint,
                    onTap: () => _push(
                      'quiz_setup',
                      const QuizSetupScreen(byUnit: true),
                    ),
                  ),
                ),
                FadeSlideIn(
                  index: 2,
                  child: _FreeTile(
                    icon: Icons.replay,
                    title: _weakCount == 0
                        ? '苦手問題はまだありません'
                        : '苦手問題を復習する($_weakCount問)',
                    color: Colors.redAccent,
                    onTap: _weakCount == 0
                        ? null
                        : () => _push(
                            'quiz',
                            QuizScreen(
                              controller: QuizController(weakReviewOnly: true),
                            ),
                          ),
                  ),
                ),
                FadeSlideIn(
                  index: 3,
                  child: _FreeTile(
                    icon: Icons.star,
                    title: _bookmarkCount == 0
                        ? 'ブックマークはまだありません'
                        : 'ブックマークを復習する($_bookmarkCount問)',
                    color: nekoOrange,
                    onTap: _bookmarkCount == 0
                        ? null
                        : () => _push(
                            'quiz',
                            QuizScreen(
                              controller: QuizController(bookmarkOnly: true),
                            ),
                          ),
                  ),
                ),
                FadeSlideIn(
                  index: 4,
                  child: _FreeTile(
                    icon: Icons.menu_book,
                    title: '用語集・周期表',
                    color: labMint,
                    onTap: () => _push('glossary', const GlossaryScreen()),
                  ),
                ),
              ],
            ),
    );
  }
}

class _FreeTile extends StatelessWidget {
  const _FreeTile({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: title,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: colors.cardBackground,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: enabled ? 0.15 : 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: enabled ? color : color.withValues(alpha: 0.4),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: enabled
                          ? colors.textPrimary
                          : colors.textPrimary.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                if (enabled)
                  Icon(
                    Icons.chevron_right,
                    color: colors.textPrimary.withValues(alpha: 0.4),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
