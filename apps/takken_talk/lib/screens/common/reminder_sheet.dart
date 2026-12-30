import 'package:app_insights/app_insights.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../daily_reminder.dart';
import '../../state/app_state.dart';
import '../../study_draft.dart';
import '../../theme.dart';
import '../../today.dart';
import '../../ui_mode.dart';
import '../town/town_data.dart';

String hhmm(int h, int m) => '$h:${m.toString().padLeft(2, '0')}';

/// 今の状態で通知を予約し直す（今日の分を終えたか・1日の量・試験日）
Future<void> syncReminder(AppState state, {DateTime? examDate}) async {
  final userId = state.api.userId;
  if (userId == null) return;
  try {
    final home = state.home;
    final day = ((home?['study'] as Map?)?['day'] as String?) ?? jstDay();
    var done = (await Today.doneDays(userId)).contains(day);
    if (!done) {
      final d = await StudyDraft.load(userId, {'day': day, 'kind': 'today', 'questions': const []}, storageKey: Today.storageKey(userId), maxQuestions: Today.sizes.last);
      done = d.complete;
    }
    final town = UiModeStore.isTown ? await TownDay.load(userId, day, const {}) : null;
    final recall = (home?['study'] as Map?)?['recall'] != null || (town?.wrong.isNotEmpty ?? false);
    await DailyReminder.instance.sync(town: town != null, recall: recall, doneToday: done, size: await Today.size(), examDate: examDate ?? DateTime.tryParse(home?['examDate'] as String? ?? ''));
  } catch (_) {
    // 通知が無くても学習はできる
  }
}

/// 今日の分を初めて終えた直後に1回だけ「毎日この時間に知らせる？」を聞く
Future<void> offerReminderOnce(BuildContext context) async {
  final r = DailyReminder.instance;
  if (!r.supported || await r.isOn() || !await r.takeAsk() || !context.mounted) return;
  var (h, m) = await r.time();
  if (!context.mounted) return;
  AppInsights.logEvent('reminder_offer');
  final yes = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Palette.paper,
    routeSettings: const RouteSettings(name: 'reminder_offer'),
    // 文字を大きくした小さい画面では、下の「今はしない」が切れないように高さを内容に合わせ、入りきらなければ送れるようにする
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.notifications_active_outlined, size: 36, color: Palette.primary),
              const SizedBox(height: 8),
              const Text(
                '毎日この時間に知らせますか？',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Palette.ink),
              ),
              const SizedBox(height: 12),
              Center(
                child: ActionChip(
                  avatar: const Icon(Icons.schedule, size: 18, color: Palette.primary),
                  label: Text(
                    hhmm(h, m),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.primary, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  tooltip: '時刻を変える',
                  onPressed: () async {
                    final t = await pickReminderTime(ctx, h, m);
                    if (t != null) setSheet(() => (h, m) = t);
                  },
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '終えた日は鳴りません',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Palette.inkSoft),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('知らせる')),
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('今はしない')),
            ],
          ),
        ),
      ),
    ),
  );
  AppInsights.logEvent('reminder_offer_answer', parameters: {'yes': yes == true ? 1 : 0});
  if (yes != true) return;
  await r.setTime(h, m);
  final on = await r.setOn(true);
  if (!context.mounted) return;
  if (on) {
    await syncReminder(AppScope.read(context));
  } else {
    ScaffoldMessenger.of(context).showSnackBar(notifyDeniedSnackBar());
  }
}

/// 時刻を回して選ぶ（5分きざみ）
Future<(int, int)?> pickReminderTime(BuildContext context, int hour, int minute) {
  var picked = DateTime(2000, 1, 1, hour, minute - minute % 5);
  return showModalBottomSheet<(int, int)>(
    context: context,
    backgroundColor: Palette.paper,
    routeSettings: const RouteSettings(name: 'reminder_time'),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('知らせる時刻', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            SizedBox(
              height: 200,
              child: CupertinoDatePicker(mode: CupertinoDatePickerMode.time, use24hFormat: true, minuteInterval: 5, initialDateTime: picked, onDateTimeChanged: (v) => picked = v),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => Navigator.pop(ctx, (picked.hour, picked.minute)), child: const Text('この時刻にする')),
          ],
        ),
      ),
    ),
  );
}

/// 通知の許可が無くて入れられなかったときの知らせ。「設定」アプリのこのアプリの画面へ行けるようにする
SnackBar notifyDeniedSnackBar() => SnackBar(
  // 文字を大きくした小さい画面でも下のボタンを長く覆わないよう、短く
  content: const Text('通知が許可されていません'),
  duration: const Duration(seconds: 6),
  action: SnackBarAction(label: '設定を開く', onPressed: () => launchUrl(Uri.parse('app-settings:'))),
);
