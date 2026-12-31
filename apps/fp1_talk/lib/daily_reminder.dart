import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// 1件の予約（鳴らす時刻と文）
class Reminder {
  const Reminder(this.at, this.title, this.body);
  final DateTime at;
  final String title;
  final String body;
}

/// 毎日の「今日の N 問」の通知。端末の中だけで予約する（サーバーからは送らない）。
/// 1日1回まで。その日の分を終えていたらその日は鳴らさない。
/// 開くたびに予約し直すので、3日続けて開かなければ、そのあとは週1回に減る
class DailyReminder {
  DailyReminder();
  static DailyReminder instance = DailyReminder();

  static const defaultHour = 20;
  static const defaultMinute = 0;
  static const _prefOn = 'reminder_on';
  static const _prefAsked = 'reminder_asked_v1';
  static const _prefTime = 'reminder_time';

  /// 今日から何日先に鳴らすか。4日目からは週1回（休んでいる人をせかさない）
  static const offsets = [0, 1, 2, 3, 10, 17, 24, 31];

  /// 通知を押して開いた（`today`）。受け取った画面が null に戻す
  final tapped = ValueNotifier<String?>(null);

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get supported => !kIsWeb && Platform.isIOS;

  Future<void> init() async {
    if (_ready || !supported) return;
    _ready = true;
    try {
      tz.initializeTimeZones();
      // 端末の今のずれを持つ場所を tz.local にする（端末の時計どおりに鳴らす）
      final offset = DateTime.now().timeZoneOffset;
      tz.setLocalLocation(tz.Location('device', [tz.minTime], [0], [tz.TimeZone(offset.inMilliseconds, isDst: false, abbreviation: 'LOCAL')]));
      await _plugin.initialize(
        // 許可は今日の分を初めて終えたときに聞く
        const InitializationSettings(
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) => tapped.value = r.payload,
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) tapped.value = launch!.notificationResponse?.payload;
    } catch (e) {
      debugPrint('DailyReminder.init: $e');
    }
  }

  Future<bool> isOn() async => (await SharedPreferences.getInstance()).getBool(_prefOn) == true;

  /// 鳴らす時刻（時・分）
  Future<(int, int)> time() async {
    final v = (await SharedPreferences.getInstance()).getInt(_prefTime);
    if (v == null || v < 0 || v >= 24 * 60) return (defaultHour, defaultMinute);
    return (v ~/ 60, v % 60);
  }

  Future<void> setTime(int hour, int minute) async => (await SharedPreferences.getInstance()).setInt(_prefTime, hour * 60 + minute);

  /// まだ聞いていなければ true にして返す（聞くのは1回だけ）
  Future<bool> takeAsk() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefAsked) == true) return false;
    await prefs.setBool(_prefAsked, true);
    return true;
  }

  /// 通知の許可を求める。許可されたら true
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: false, sound: true) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 入れる・切る。入れるときは許可を求め、もらえなければ false（切ったまま）
  Future<bool> setOn(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    if (on && !await requestPermission()) {
      await prefs.setBool(_prefOn, false);
      return false;
    }
    await prefs.setBool(_prefOn, on);
    if (!on) await cancel();
    return true;
  }

  Future<void> cancel() async {
    if (!supported) return;
    await init();
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  /// 予約し直す。起動・アプリに戻ったとき・今日の分を終えたとき・設定を変えたときに呼ぶ
  Future<void> sync({required bool doneToday, required int size, DateTime? examDate, bool town = false, bool recall = false, bool recallTomorrow = false}) async {
    if (!supported) return;
    if (!await isOn()) return cancel();
    final (h, m) = await time();
    final list = plan(now: DateTime.now(), hour: h, minute: m, doneToday: doneToday, size: size, examDate: examDate, town: town, recall: recall, recallTomorrow: recallTomorrow);
    await init();
    try {
      await _plugin.cancelAll();
      for (final (i, r) in list.indexed) {
        await _plugin.zonedSchedule(
          100 + i,
          r.title,
          r.body,
          tz.TZDateTime.from(r.at, tz.local),
          const NotificationDetails(iOS: DarwinNotificationDetails()),
          payload: 'today',
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.wallClockTime,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('DailyReminder.sync: $e');
    }
  }

  /// 鳴らす予定。今日は、まだ終えていなくて時刻が先のときだけ
  static List<Reminder> plan({
    required DateTime now,
    required int hour,
    required int minute,
    required bool doneToday,
    required int size,
    DateTime? examDate,
    bool town = false,
    bool recall = false,
    bool recallTomorrow = false,
  }) {
    // 四答択一は1問 約1分半（today.dart の Today.minutes と同じ）
    final minutes = (size * 1.5).round().clamp(1, 99);
    final out = <Reminder>[];
    for (final o in offsets) {
      final at = DateTime(now.year, now.month, now.day + o, hour, minute);
      if (o == 0 && (doneToday || !at.isAfter(now))) continue;
      final left = examDate == null ? null : DateTime(examDate.year, examDate.month, examDate.day).difference(DateTime(at.year, at.month, at.day)).inDays;
      // 試験の当日とそのあとは鳴らさない
      if (left != null && left <= 0) continue;
      final lead = left == null ? '' : '試験まであと$left日。';
      if (town) {
        // 新しい画面の人には「きょうのクイズ」で知らせる。まちがえた問題がある日だけ、そのことを先に言う。休みが続いても責めない
        out.add((o == 0 ? recall : o == 1 && (recall || recallTomorrow)) ? Reminder(at, 'もう1回だけ、聞かせてください', '前にまちがえた1問から。きょうは6問です。') : Reminder(at, 'きょうのクイズ、6問です', '$lead先生と話しながら答えます。'));
        continue;
      }
      out.add(Reminder(at, '今日の$size問、約$minutes分です', o > 3 ? '$leadまた少しずつ。' : (lead.isEmpty ? '花丸をつなげましょう。' : lead)));
    }
    return out;
  }
}
