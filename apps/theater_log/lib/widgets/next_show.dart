import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../catalog/theater_plans.dart';
import '../shell_tab.dart';
import '../theme.dart';
import 'pon_stamp.dart';

const _week = ['月', '火', '水', '木', '金', '土', '日'];

/// 半券帳の上に置く「次の観劇」。予定からいちばん近いもの。押すと予定のタブへ
class NextShow extends StatelessWidget {
  const NextShow({super.key, this.dark = false, this.now});

  /// 写真表示（黒地）の上に重ねる小さな札にする
  final bool dark;

  /// テスト用の今
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final plans = AppScope.of(context).plans;
    return ListenableBuilder(
      listenable: plans,
      builder: (context, _) {
        final now = this.now ?? DateTime.now();
        final p = plans.nextShow(now);
        if (p == null) return const SizedBox.shrink();
        final days = DateUtils.dateOnly(p.watchOn).difference(DateUtils.dateOnly(now)).inDays;
        final countdown = days == 0 ? '今日' : days == 1 ? '明日' : 'あと$days日';
        final due = p.nextDeadline();
        final dueText = due == null || due.$1 == PlanStage.watch
            ? null
            : due.$1 == PlanStage.lottery
            ? '当落 ${due.$2.month}/${due.$2.day}'
            : '${due.$1.label} ${due.$2.month}/${due.$2.day} まで';
        final when = '${p.watchOn.month}/${p.watchOn.day}（${_week[p.watchOn.weekday - 1]}）${p.openAt == null ? '' : ' ${p.openAt}'}';
        return dark ? _pill(context, p, countdown, when) : _card(context, p, countdown, when, dueText, days);
      },
    );
  }

  void _open() => shellTab.value = 1;

  Widget _pill(BuildContext context, TheaterPlan p, String countdown, String when) => Pressable(
    key: const Key('next-show'),
    onTap: _open,
    child: Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
      decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(countdown, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFF1C24B))),
          const SizedBox(width: 8),
          Flexible(
            child: Text('『${p.title}』$when', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ],
      ),
    ),
  );

  Widget _card(BuildContext context, TheaterPlan p, String countdown, String when, String? dueText, int days) {
    final sub = [?p.group, ?p.venue].join('／');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: FadeSlideIn(
        child: Pressable(
          key: const Key('next-show'),
          onTap: _open,
          child: Container(
            decoration: BoxDecoration(color: Palette.card, border: Border.all(color: Palette.ink, width: 1.5), borderRadius: BorderRadius.circular(6)),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 82,
                    color: Palette.sumi,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(countdown, key: const Key('next-show-countdown'), style: TextStyle(fontFamily: displayFont, fontSize: days >= 10 ? 15 : 19, fontWeight: FontWeight.w800, color: days <= 3 ? const Color(0xFFF1C24B) : Colors.white)),
                        const SizedBox(height: 2),
                        Text('${p.watchOn.month}.${p.watchOn.day}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text('次の観劇', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Palette.inkSoft)),
                              const Spacer(),
                              if (dueText != null)
                                Container(
                                  key: const Key('next-show-due'),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  color: Palette.vermilion,
                                  child: Text(dueText, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: titleFont, fontSize: 16, fontWeight: FontWeight.w800, color: Palette.ink)),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text([if (sub.isNotEmpty) sub, when].join('　'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
                              ),
                              // 済んだ段の印を小さく
                              for (final s in PlanStage.values.take(4))
                                if (p.isDone(s))
                                  Padding(
                                    padding: const EdgeInsets.only(left: 2),
                                    child: PonSeal(size: 20, label: s.seal, fontSize: 10),
                                  ),
                            ],
                          ),
                        ],
                      ),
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
