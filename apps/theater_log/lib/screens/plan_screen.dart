import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../catalog/theater_plans.dart';
import '../plan_notifications.dart';
import '../theme.dart';
import '../widgets/illustrations.dart';
import '../widgets/pon_stamp.dart';
import 'plan_edit_sheet.dart';
import 'quick_log_sheet.dart';

const _week = ['月', '火', '水', '木', '金', '土', '日'];
String _mdw(DateTime d) => '${d.month}/${d.day}（${_week[d.weekday - 1]}）';
String _hm(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';

/// 観る予定の公演を、点線の半券で並べる。申込から観劇までを押印欄で追う
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> with WidgetsBindingObserver {
  /// 今足した予定。軽く弾ませて見せる
  String? _justAdded;
  Timer? _ask;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PlanNotifications.instance.refreshDenied();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ask?.cancel();
    super.dispose();
  }

  /// 設定で許可して戻ってきたら、知らせを消す
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) PlanNotifications.instance.refreshDenied();
  }

  Future<void> _add() async {
    final added = await PlanEditSheet.open(context);
    if (added == null || !mounted) return;
    HapticFeedback.lightImpact();
    setState(() => _justAdded = added.id);
    // 半券が出てから、通知の許可を 1 回だけ聞く
    _ask = Timer(const Duration(milliseconds: 700), PlanNotifications.instance.askOnce);
  }

  @override
  Widget build(BuildContext context) {
    final plans = AppScope.of(context).plans;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: plans,
        builder: (context, _) {
          final list = plans.active;
          final year = DateTime.now().year;
          final (won, applied) = plans.lotteryOf(year);
          return Scaffold(
            floatingActionButton: list.isEmpty
                ? null
                : FloatingActionButton.extended(
                    key: const Key('plan-add'),
                    heroTag: 'plan-add',
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: const Text('予定を足す'),
                  ),
            body: SafeArea(
              bottom: false,
              child: ListView(
                key: const Key('plan-list'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text(
                      '予定',
                      style: TextStyle(fontFamily: displayFont, fontSize: 28, fontWeight: FontWeight.w800, height: 1.1, color: Palette.sumi),
                    ),
                  ),
                  if (applied > 0)
                    Text.rich(
                      key: const Key('plan-lottery'),
                      TextSpan(
                        style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
                        children: [
                          const TextSpan(text: '当選 '),
                          TextSpan(text: '$won', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Palette.sumi)),
                          TextSpan(text: ' / 申込 $applied（$year年）'),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  ValueListenableBuilder<bool>(
                    valueListenable: PlanNotifications.instance.denied,
                    builder: (context, denied, _) => denied ? const Padding(padding: EdgeInsets.only(bottom: 14), child: _NotificationsOff()) : const SizedBox.shrink(),
                  ),
                  if (list.isEmpty) _EmptyPlans(onAdd: _add),
                  for (final p in list)
                    Padding(
                      key: ValueKey(p.id),
                      padding: const EdgeInsets.only(bottom: 14),
                      child: p.id == _justAdded ? PopIn(rotation: -0.06, child: PlanCard(plan: p)) : PlanCard(plan: p),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 通知の許可を断った人への 1 行。押すと端末の設定を開く
class _NotificationsOff extends StatelessWidget {
  const _NotificationsOff();

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.kinari,
    borderRadius: BorderRadius.circular(6),
    child: InkWell(
      key: const Key('plan-notify-off'),
      borderRadius: BorderRadius.circular(6),
      onTap: () {
        AppInsights.logEvent('plan_notify_settings');
        launchUrl(Uri.parse('app-settings:'));
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              Icon(Icons.notifications_off_outlined, size: 20, color: Palette.kaki),
              SizedBox(width: 8),
              Expanded(child: Text('通知が切れています', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.ink))),
              Text('設定を開く', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Palette.kaki)),
              Icon(Icons.chevron_right, size: 20, color: Palette.kaki),
            ],
          ),
        ),
      ),
    ),
  );
}

class _EmptyPlans extends StatelessWidget {
  const _EmptyPlans({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 28, 8, 0),
    child: Column(
      children: [
        StageArt.reception(key: const Key('art-reception'), width: 200),
        const SizedBox(height: 20),
        const Text(
          '申込から観劇の日まで、\n期限の日にお知らせします',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: titleFont, fontSize: 18, fontWeight: FontWeight.w700, height: 1.5, color: Palette.ink),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('plan-first'),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
          onPressed: onAdd,
          child: const Text('観る予定を入れる', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

/// 予定の半券。点線の枠、左に観る日、下に押印欄
class PlanCard extends StatefulWidget {
  const PlanCard({super.key, required this.plan, this.now});
  final TheaterPlan plan;

  /// テスト用の今
  final DateTime? now;

  @override
  State<PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<PlanCard> {
  /// 今押した段。その印だけ弾ませる
  int? _popped;

  TheaterPlan get p => widget.plan;

  Future<void> _stamp() async {
    final next = p.next;
    if (next == null) return;
    HapticFeedback.mediumImpact();
    setState(() => _popped = next.index);
    await AppScope.of(context).plans.stamp(p.id);
  }

  Future<void> _lose() async {
    HapticFeedback.mediumImpact();
    setState(() => _popped = PlanStage.lottery.index);
    await AppScope.of(context).plans.lose(p.id);
  }

  void _undo() {
    HapticFeedback.selectionClick();
    setState(() => _popped = null);
    AppScope.of(context).plans.unstamp(p.id);
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final today = DateUtils.dateOnly(now);
    final days = DateUtils.dateOnly(p.watchOn).difference(today).inDays;
    final countdown = p.lost
        ? '落選'
        : days > 1
        ? 'あと$days日'
        : days == 1
        ? '明日'
        : days == 0
        ? '今日'
        : '観劇済み';
    final sub = [if (p.openAt != null) '${p.openAt} 開演', ?p.venue, ?p.group].join('　');
    final due = p.nextDeadline();
    final ink = p.lost ? Palette.inkSoft : Palette.ink;
    return Semantics(
      container: true,
      child: CustomPaint(
        painter: const _DashedStub(),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: Key('plan-card-${p.id}'),
            onTap: () => PlanEditSheet.open(context, plan: p),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: _DashedStub.tearAt,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('${p.watchOn.year}', style: const TextStyle(fontSize: 11, color: Palette.inkSoft)),
                          // 文字を大きくしても「12.28」を 2 行に割らない
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${p.watchOn.month}.${p.watchOn.day}',
                              maxLines: 1,
                              style: TextStyle(fontFamily: displayFont, fontSize: 21, fontWeight: FontWeight.w800, color: ink),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            countdown,
                            key: const Key('plan-countdown'),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: !p.lost && days >= 0 && days <= 3 ? Palette.vermilion : Palette.inkSoft),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (due != null && due.$1 != PlanStage.watch) ...[
                            _DueTag(stage: due.$1, at: due.$2, now: now),
                            const SizedBox(height: 6),
                          ],
                          Text(
                            p.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: titleFont, fontSize: 17, fontWeight: FontWeight.w700, height: 1.3, color: ink),
                          ),
                          if (sub.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
                          ],
                          const SizedBox(height: 10),
                          _SealRow(plan: p, popped: _popped, onUndo: _undo),
                          const SizedBox(height: 10),
                          _Actions(plan: p, now: now, onStamp: _stamp, onLose: _lose),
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

/// 次の期限の札。30 日以内は朱、それより先は墨
class _DueTag extends StatelessWidget {
  const _DueTag({required this.stage, required this.at, required this.now});
  final PlanStage stage;
  final DateTime at;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final soon = at.difference(now).inDays < 30;
    final time = at.hour == 0 && at.minute == 0 ? '' : ' ${_hm(at)}';
    final text = switch (stage) {
      PlanStage.lottery => '当落 ${_mdw(at)}$time',
      _ => '${stage.label} ${_mdw(at)}$time まで',
    };
    return Container(
      key: const Key('plan-due'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      color: soon ? Palette.vermilion : Palette.sumi,
      child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
    );
  }
}

/// 回覧板のような押印欄。済んだ段に朱の印、落選は「落」で閉じる
class _SealRow extends StatelessWidget {
  const _SealRow({required this.plan, required this.popped, required this.onUndo});
  final TheaterPlan plan;
  final int? popped;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    // 最後に押した印だけ、押すと取り消せる
    final last = plan.lost ? PlanStage.lottery.index : plan.done - 1;
    return Container(
      decoration: BoxDecoration(color: Palette.card, border: Border.all(color: Palette.ink, width: 1.2)),
      child: Row(
        children: [
          for (final s in PlanStage.values)
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: s == PlanStage.watch ? null : const Border(right: BorderSide(color: Palette.ink, width: 0.8)),
                ),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Palette.ink, width: 0.8))),
                      child: Text(s.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Palette.ink)),
                    ),
                    GestureDetector(
                      key: Key('plan-seal-${s.name}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: s.index == last && plan.active ? onUndo : null,
                      child: SizedBox(height: 38, child: Center(child: _cell(s))),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget? _cell(PlanStage s) {
    final lostHere = plan.lost && s == PlanStage.lottery;
    if (!lostHere && !plan.isDone(s)) return null;
    final seal = Transform.rotate(
      angle: -0.18,
      child: PonSeal(key: Key('plan-stamped-${s.name}'), size: 30, label: lostHere ? '落' : s.seal, fontSize: 14, color: lostHere ? Palette.inkSoft : Palette.vermilion),
    );
    return s.index == popped ? PopIn(key: ValueKey('pop-${s.name}-${plan.done}-${plan.lost}'), child: seal) : seal;
  }
}

/// 次に押す段のボタン。観劇の日が来たら、記録へ移す
class _Actions extends StatelessWidget {
  const _Actions({required this.plan, required this.now, required this.onStamp, required this.onLose});
  final TheaterPlan plan;
  final DateTime now;
  final VoidCallback onStamp;
  final VoidCallback onLose;

  static final _small = OutlinedButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    minimumSize: const Size(0, 38),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
  );

  @override
  Widget build(BuildContext context) {
    final next = plan.next;
    if (plan.lost) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('落選として当選率に残します', key: Key('plan-lost-note'), style: TextStyle(fontSize: 12, color: Palette.inkSoft)),
          const SizedBox(height: 6),
          OutlinedButton(
            key: const Key('plan-remove'),
            style: _small,
            onPressed: () => AppScope.of(context).plans.dismissLost(plan.id),
            child: const Text('予定から外す'),
          ),
        ],
      );
    }
    return switch (next) {
      PlanStage.lottery => Row(
        children: [
          OutlinedButton(key: const Key('plan-won'), style: _small, onPressed: onStamp, child: const Text('当選した')),
          const SizedBox(width: 8),
          OutlinedButton(key: const Key('plan-lost'), style: _small, onPressed: onLose, child: const Text('落選')),
        ],
      ),
      PlanStage.apply || PlanStage.payment || PlanStage.ticket => OutlinedButton(
        key: const Key('plan-stamp'),
        style: _small,
        onPressed: onStamp,
        child: Text(switch (next!) {
          PlanStage.apply => '申し込んだ',
          PlanStage.payment => '入金した',
          _ => '発券した',
        }),
      ),
      PlanStage.watch when plan.canPon(now) => FilledButton.icon(
        key: const Key('plan-pon'),
        style: FilledButton.styleFrom(backgroundColor: Palette.vermilion, minimumSize: const Size(0, 40)),
        onPressed: () => ponPlan(context, plan),
        icon: const Icon(Icons.local_activity, size: 18),
        label: const Text('観た！ ポンと押す', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// 予定を記録（半券）に移し、ハンコを押す画面へ
Future<void> ponPlan(BuildContext context, TheaterPlan plan) async {
  final scope = AppScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final before = scope.log.entries;
  final entry = plan.toEntry(DateTime.now().microsecondsSinceEpoch.toString());
  await scope.log.upsert(entry);
  await scope.plans.markRecorded(plan.id, entry.id);
  HapticFeedback.mediumImpact();
  AppInsights.logEvent('plan_pon');
  StubStampedScreen.show(navigator, scope, entry, before);
}

/// 観劇の翌朝の通知から開いたときの確かめ。押すのは 1 回
class PonPlanSheet extends StatelessWidget {
  const PonPlanSheet({super.key, required this.plan});
  final TheaterPlan plan;

  static Future<void> open(BuildContext context, TheaterPlan plan) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Palette.paper,
    routeSettings: const RouteSettings(name: 'plan_pon'),
    builder: (_) => PonPlanSheet(plan: plan),
  );

  @override
  Widget build(BuildContext context) {
    final d = plan.watchOn;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${d.month}月${d.day}日（${_week[d.weekday - 1]}）', style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
            const SizedBox(height: 2),
            Text(plan.title, style: const TextStyle(fontFamily: displayFont, fontSize: 24, fontWeight: FontWeight.w800, height: 1.3, color: Palette.sumi)),
            if (plan.venue != null) Text(plan.venue!, style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('plan-pon-sheet'),
              style: FilledButton.styleFrom(backgroundColor: Palette.vermilion, padding: const EdgeInsets.symmetric(vertical: 15)),
              onPressed: () {
                final nav = Navigator.of(context);
                final host = nav.context;
                nav.pop();
                ponPlan(host, plan);
              },
              icon: const Icon(Icons.local_activity),
              label: const Text('半券にポンと押す', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 4),
            TextButton(key: const Key('plan-pon-later'), onPressed: () => Navigator.of(context).pop(), child: const Text('あとで')),
          ],
        ),
      ),
    );
  }
}

/// 点線の半券の枠。左の日付の欄との間に切り取り線
class _DashedStub extends CustomPainter {
  const _DashedStub();
  static const tearAt = 78.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF9A9A94)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    final outline = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)));
    _dash(canvas, outline, paint);
    _dash(canvas, Path()..moveTo(tearAt, 8)..lineTo(tearAt, size.height - 8), paint);
  }

  void _dash(Canvas canvas, Path path, Paint paint) {
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedStub old) => false;
}
