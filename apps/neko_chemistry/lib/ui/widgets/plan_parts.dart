import 'package:flutter/material.dart';

import '../../data/units.dart';
import '../../logic/daily_planner.dart';
import '../theme.dart';

const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];

/// 12月18日（木）
String jpDate(DateTime d) =>
    '${d.month}月${d.day}日（${_weekdays[d.weekday - 1]}）';

/// 12/18
String shortDate(DateTime d) => '${d.month}/${d.day}';

/// 範囲の見通しを 1 文で。
String planSentence(PlanOutlook o, DateTime? testDate) {
  if (o.newPerDay == 0) return '範囲はひと通り解きました。苦手の戻りで仕上げます。';
  if (finishesBeforeTest(o, testDate)) {
    return '1 日 $kDailySize 問で、${shortDate(o.finishDate)} に範囲の ${o.rangeTotal} 問をひと通り解けます。';
  }
  return 'テストまで毎日 $kDailySize 問。新しい問題を多めに出します。';
}

/// 単元を選ぶ一覧。空の集合は「ぜんぶ」。
class UnitPicker extends StatelessWidget {
  const UnitPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final all = selected.isEmpty;
    Widget chip(String label, bool on, VoidCallback onTap, {Key? key}) {
      return Semantics(
        key: key,
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: on
                  ? labMint.withValues(alpha: 0.16)
                  : colors.cardBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: on
                    ? labMint
                    : colors.textPrimary.withValues(alpha: 0.15),
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  on ? Icons.check_circle : Icons.circle_outlined,
                  size: 18,
                  color: on
                      ? labMint
                      : colors.textPrimary.withValues(alpha: 0.3),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(
          'ぜんぶ',
          all,
          () => onChanged(<String>{}),
          key: const ValueKey('unit_all'),
        ),
        for (final u in kAllUnits)
          chip(u, !all && selected.contains(u), () {
            final next = {...selected};
            if (!next.remove(u)) next.add(u);
            if (next.length == kAllUnits.length) next.clear();
            onChanged(next);
          }, key: ValueKey('unit_$u')),
      ],
    );
  }
}

/// テストの日を選ぶ。null は「決まっていない」。
Future<DateTime?> pickTestDate(BuildContext context, DateTime? current) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return showDatePicker(
    context: context,
    initialDate: current ?? today.add(const Duration(days: 14)),
    firstDate: today,
    lastDate: today.add(const Duration(days: 365)),
    helpText: 'テストの日',
    routeSettings: const RouteSettings(name: 'test_date_picker'),
  );
}
