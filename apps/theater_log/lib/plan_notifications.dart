import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'catalog/plan_reminders.dart';
import 'catalog/theater_plans.dart';

/// 予定の通知（端末の中だけで予約する。サーバーからは送らない）
class PlanNotifications {
  PlanNotifications._();
  static final instance = PlanNotifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  static const _askedKey = 'plan_notify_asked_v1';

  /// 通知を押して開いたときの行き先（`pon:<id>`）。受け取った画面が null に戻す
  final tapped = ValueNotifier<String?>(null);

  bool get _supported => !kIsWeb && Platform.isIOS;

  /// 許可を聞いたうえで断られている（設定で切られた）とき true。予定のタブで知らせる
  final denied = ValueNotifier<bool>(false);

  /// 許可の今を読み直す。まだ聞いていない人には知らせない
  Future<void> refreshDenied() async {
    if (!_supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) != true) return;
      await init();
      final options = await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.checkPermissions();
      if (options != null) denied.value = !options.isEnabled;
    } catch (_) {
      // 判定できないときは知らせない
    }
  }

  Future<void> init() async {
    if (_ready || !_supported) return;
    _ready = true;
    try {
      tz.initializeTimeZones();
      // 端末の今のずれを持つ場所を tz.local にする（時刻は端末の時計どおりに鳴らす）
      final offset = DateTime.now().timeZoneOffset;
      tz.setLocalLocation(tz.Location('device', [tz.minTime], [0], [tz.TimeZone(offset.inMilliseconds, isDst: false, abbreviation: 'LOCAL')]));
      await _plugin.initialize(
        // 許可は予定を初めて足したときに聞く
        const InitializationSettings(
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) => tapped.value = r.payload,
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) tapped.value = launch!.notificationResponse?.payload;
    } catch (e) {
      debugPrint('PlanNotifications.init: $e');
    }
  }

  /// 予定を初めて足したときに 1 回だけ許可を聞く
  Future<void> askOnce() async {
    if (!_supported) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_askedKey) == true) return;
    await prefs.setBool(_askedKey, true);
    await init();
    try {
      await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: false, sound: true);
    } catch (_) {
      // 許可が無くても予定は使える
    }
    await refreshDenied();
  }

  /// 予定が変わるたびに、全部を予約し直す
  Future<void> reschedule(List<TheaterPlan> plans) async {
    if (!_supported) return;
    await init();
    try {
      await _plugin.cancelAll();
      for (final r in remindersFor(plans, DateTime.now())) {
        await _plugin.zonedSchedule(
          r.id,
          'ゲキポン',
          r.body,
          tz.TZDateTime.from(r.at, tz.local),
          const NotificationDetails(iOS: DarwinNotificationDetails()),
          payload: r.payload,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.wallClockTime,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('PlanNotifications.reschedule: $e');
    }
  }
}
