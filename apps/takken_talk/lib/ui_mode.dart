import 'package:app_insights/app_insights.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 画面の種類。town = 2.0 の「窓あかりの町」、classic = 1.x からの画面
enum UiMode { town, classic }

/// どちらの画面で開くか。前から使っている人は classic のまま始まり、自分で選んだときだけ変わる
class UiModeStore {
  UiModeStore._();
  static const _pref = 'ui_mode';
  static const _prefInvite = 'ui_town_invite_closed';

  /// null は、まだ決めていない（初回の判定の前）
  static final ValueNotifier<UiMode?> mode = ValueNotifier(null);

  static bool get isTown => mode.value == UiMode.town;

  /// 保存があればそれ。無ければ、初めて開いた人だけ town にして残す
  static Future<UiMode> decide({required bool newcomer}) async {
    var m = newcomer ? UiMode.town : UiMode.classic;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = UiMode.values.asNameMap()[prefs.getString(_pref)];
      if (saved == null) {
        await prefs.setString(_pref, m.name);
      } else {
        m = saved;
      }
    } catch (_) {}
    return mode.value = m;
  }

  static Future<void> set(UiMode m, {required String from}) async {
    if (mode.value == m) return;
    AppInsights.logEvent('ui_mode', parameters: {'mode': m.name, 'from': from});
    await (await SharedPreferences.getInstance()).setString(_pref, m.name);
    mode.value = m;
  }

  /// 元の画面のホームに出す「新しい画面」の案内を閉じたか
  static Future<bool> inviteClosed() async => (await SharedPreferences.getInstance()).getBool(_prefInvite) == true;
  static Future<void> closeInvite() async => (await SharedPreferences.getInstance()).setBool(_prefInvite, true);
}
