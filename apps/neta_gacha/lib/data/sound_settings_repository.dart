import 'package:shared_preferences/shared_preferences.dart';

/// ガチャ演出の効果音のオン・オフ。既定はオン（鳴らすかどうかは端末のマナーモードにも従う）。
class SoundSettingsRepository {
  static const _key = 'sfx_enabled_v1';

  Future<bool> loadEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
  }
}
