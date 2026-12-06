import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../catalog/productions.dart';
import '../catalog/theater_plans.dart';
import '../theme.dart';
import '../widgets/form_parts.dart';

const _week = ['月', '火', '水', '木', '金', '土', '日'];
String _mdw(DateTime d) => '${d.year}年${d.month}月${d.day}日（${_week[d.weekday - 1]}）';
String _hm(TimeOfDay t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

/// 観る予定を足す・直す。1 画面で、題名と観る日だけあれば入れられる
class PlanEditSheet extends StatefulWidget {
  const PlanEditSheet({super.key, this.plan});
  final TheaterPlan? plan;

  /// 足した（直した）予定を返す。やめたら null
  static Future<TheaterPlan?> open(BuildContext context, {TheaterPlan? plan}) => showModalBottomSheet<TheaterPlan>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Palette.paper,
    routeSettings: RouteSettings(name: plan == null ? 'plan_add' : 'plan_edit'),
    builder: (_) => PlanEditSheet(plan: plan),
  );

  @override
  State<PlanEditSheet> createState() => _PlanEditSheetState();
}

class _PlanEditSheetState extends State<PlanEditSheet> {
  late final TheaterPlan? _old = widget.plan;
  late final _title = TextEditingController(text: _old?.title);
  late final _venue = TextEditingController(text: _old?.venue);
  late String? _group = _old?.group;
  late int? _productionId = _old?.productionId;
  late DateTime? _watchOn = _old?.watchOn;
  late TimeOfDay? _open = _parseTime(_old?.openAt);
  late int _done = _old?.done ?? 0;
  late DateTime? _applyBy = _old?.applyBy;
  late DateTime? _resultAt = _old?.resultAt;
  late DateTime? _payBy = _old?.payBy;
  bool _typing = false;

  static TimeOfDay? _parseTime(String? s) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s ?? '');
    return m == null ? null : TimeOfDay(hour: int.parse(m[1]!), minute: int.parse(m[2]!));
  }

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    super.dispose();
  }

  bool get _ready => _title.text.trim().isNotEmpty && _watchOn != null;

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  Future<DateTime?> _pickDay(DateTime? current) => showDatePicker(
    context: context,
    initialDate: current ?? _today,
    firstDate: _today.subtract(const Duration(days: 60)),
    lastDate: _today.add(const Duration(days: 730)),
  );

  /// 日付を選んでから時刻。時刻を閉じたら [fallback] の時刻にする
  Future<DateTime?> _pickDeadline(DateTime? current, TimeOfDay fallback) async {
    final day = await _pickDay(current);
    if (day == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: current == null ? fallback : TimeOfDay.fromDateTime(current));
    final time = t ?? fallback;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  void _pick(CurrentProduction p) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _title.text = p.title;
      _venue.text = p.venueName;
      _group = p.groupName;
      _productionId = p.id;
      _typing = false;
    });
  }

  void _save() {
    if (!_ready) return;
    final open = _open;
    final old = _old;
    final plan = TheaterPlan(
      id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title.text.trim(),
      watchOn: _watchOn!,
      openAt: open == null ? null : _hm(open),
      // 16 時より前の開演は昼の回
      showTime: open == null ? null : (open.hour < 16 ? 'matinee' : 'soiree'),
      group: _group,
      venue: _venue.text.trim().isEmpty ? null : _venue.text.trim(),
      productionId: _productionId,
      done: _done,
      startedAt: old?.startedAt ?? _done,
      lost: old?.lost == true && _done == PlanStage.lottery.index,
      applyBy: _applyBy,
      resultAt: _resultAt,
      payBy: _payBy,
      createdAt: old?.createdAt ?? DateTime.now(),
    );
    AppScope.of(context).plans.upsert(plan);
    Navigator.of(context).pop(old == null ? plan : null);
  }

  Future<void> _delete() async {
    final old = _old;
    if (old == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('この予定を消しますか？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('やめる')),
          TextButton(key: const Key('plan-delete-ok'), onPressed: () => Navigator.pop(c, true), child: const Text('消す')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppScope.of(context).plans.remove(old.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final hits = _typing ? suggestProductions(ProductionStore.instance.rows, _title.text, _today, limit: 4) : const <ProductionHit>[];
    final open = _open;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _old == null ? '観る予定' : '予定を直す',
                      style: const TextStyle(fontFamily: displayFont, fontSize: 24, fontWeight: FontWeight.w800, color: Palette.sumi),
                    ),
                  ),
                  IconButton(tooltip: '閉じる', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 8),
              const FieldLabel('題名'),
              TextField(
                key: const Key('plan-title'),
                controller: _title,
                style: fieldStyle,
                textInputAction: TextInputAction.done,
                decoration: lineDecoration('観る舞台の題名'),
                onChanged: (_) => setState(() {
                  _typing = true;
                  _productionId = null;
                }),
              ),
              for (final h in hits)
                ListTile(
                  key: Key('plan-hit-${h.production.id}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(h.production.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([?h.production.groupName, h.production.venueName, h.production.dateLabel].where((s) => s.isNotEmpty).join('　')),
                  onTap: () => _pick(h.production),
                ),
              const SizedBox(height: 18),
              const FieldLabel('観る日'),
              LineRow(
                key: const Key('plan-day'),
                icon: Icons.event,
                text: _watchOn == null ? '日付を選ぶ' : _mdw(_watchOn!),
                placeholder: _watchOn == null,
                onTap: () async {
                  final d = await _pickDay(_watchOn);
                  if (d != null) setState(() => _watchOn = d);
                },
              ),
              LineRow(
                key: const Key('plan-open'),
                icon: Icons.schedule,
                text: open == null ? '開演の時刻（なくても）' : '${_hm(open)} 開演',
                placeholder: open == null,
                onTap: () async {
                  final t = await showTimePicker(context: context, initialTime: open ?? const TimeOfDay(hour: 13, minute: 0));
                  if (t != null) setState(() => _open = t);
                },
              ),
              const SizedBox(height: 18),
              const FieldLabel('劇場'),
              TextField(key: const Key('plan-venue'), controller: _venue, style: fieldStyle, decoration: lineDecoration('劇場の名前（なくても）')),
              const SizedBox(height: 22),
              const FieldLabel('今どこまで'),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, label) in const [(0, '申込まえ'), (1, '申込済み'), (2, '当選'), (3, '入金済み'), (4, '発券済み')])
                    ChoiceChip(
                      key: Key('plan-done-$i'),
                      label: Text(label),
                      selected: _done == i,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _done = i),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (_done < 1) _deadline('plan-apply-by', '申込の締切', _applyBy, const TimeOfDay(hour: 23, minute: 59), (v) => _applyBy = v),
              if (_done < 2) _deadline('plan-result-at', '当落の発表', _resultAt, const TimeOfDay(hour: 12, minute: 0), (v) => _resultAt = v),
              if (_done < 3) _deadline('plan-pay-by', '入金の期限', _payBy, const TimeOfDay(hour: 23, minute: 59), (v) => _payBy = v),
              const SizedBox(height: 22),
              FilledButton(
                key: const Key('plan-save'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
                onPressed: _ready ? _save : null,
                child: Text(_old == null ? '予定に入れる' : '直す', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              if (_old != null)
                TextButton(
                  key: const Key('plan-delete'),
                  style: TextButton.styleFrom(foregroundColor: Palette.inkSoft),
                  onPressed: _delete,
                  child: const Text('この予定を消す'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 期限の 1 行。押すと日付と時刻を選ぶ。× で外す
  Widget _deadline(String key, String label, DateTime? value, TimeOfDay fallback, void Function(DateTime?) set) {
    final time = value == null ? '' : ' ${value.hour}:${value.minute.toString().padLeft(2, '0')}';
    return LineRow(
      key: Key(key),
      icon: Icons.notifications_none,
      text: value == null ? '$label（あれば）' : '$label　${value.month}/${value.day}（${_week[value.weekday - 1]}）$time',
      placeholder: value == null,
      trailing: value == null
          ? null
          : IconButton(
              tooltip: '外す',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => set(null)),
              icon: const Icon(Icons.close, size: 18),
            ),
      onTap: () async {
        final v = await _pickDeadline(value, fallback);
        if (v != null) setState(() => set(v));
      },
    );
  }
}
