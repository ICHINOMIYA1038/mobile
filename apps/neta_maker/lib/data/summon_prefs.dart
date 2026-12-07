import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 召喚の効果音を鳴らすか（既定はオン）。端末の中だけに保存する。
class SummonSound {
  SummonSound._();

  static const _key = 'neta_maker_summon_sound_v1';

  /// 今の設定。画面はこれを見て、切り替えたらすぐ音量に効かせる。
  static final on = ValueNotifier<bool>(true);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      on.value = prefs.getBool(_key) ?? true;
    } catch (_) {}
  }

  static Future<void> set(bool value) async {
    on.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }

  static const _session = MethodChannel('neta_maker/audio_session');

  /// iOS の音の扱いを「消音スイッチに従い、ほかのアプリの音楽を止めない」にする。
  /// video_player は最初の再生の準備で消音中でも鳴る設定にするので、その後に呼ぶ。
  static Future<void> followSilentSwitch() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _session.invokeMethod<void>('useAmbient');
    } catch (_) {}
  }
}

/// 一度カードを見た名前。2 回目からは召喚の動画を途中（カードが降りてくる所）から流す。
class SeenCards {
  SeenCards._();

  static const _key = 'neta_maker_seen_cards_v1';
  static const _max = 300;

  static Future<bool> contains(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_key) ?? const []).contains(name.trim());
    } catch (_) {
      return false;
    }
  }

  static Future<void> add(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_key) ?? <String>[];
      final n = name.trim();
      list
        ..remove(n)
        ..insert(0, n);
      await prefs.setStringList(_key, list.take(_max).toList());
    } catch (_) {}
  }
}
