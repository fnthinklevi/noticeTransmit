import 'package:shared_preferences/shared_preferences.dart';

/// 幻念旁路唤醒（通知监听门铃）的设备侧设置：三把新键，默认全关 / 全空 = fail-closed。
///
/// 不复用转发面的 `enabled_packages` / `app_filter_mode`：这里语义是「门铃源」，
/// 不是「要转发的应用」，复用会把推送名单一起改了。
/// 也不派生 `fnthink.receive_enabled`：门铃只写自己的开关，是否真的叫醒由原生
/// `FnthinkPresenceWake.enqueueRound` 里的接收总开关闸判。
/// 原生 `FnthinkDoorbell.kt` 读的是同一组键（带 `flutter.` 前缀，由 Kotlin 守卫钉住）。
class FnthinkBypassWakeSettings {
  const FnthinkBypassWakeSettings();

  static const keyBypassWakeEnabled = 'fnthink.bypass_wake.enabled';
  static const keyBypassWakePackage = 'fnthink.bypass_wake.package';
  static const keyBypassWakeKeyword = 'fnthink.bypass_wake.keyword';

  Future<bool> get enabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyBypassWakeEnabled) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyBypassWakeEnabled, value);
  }

  Future<String> get package async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(keyBypassWakePackage) ?? '';
  }

  Future<void> setPackage(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyBypassWakePackage, value.trim());
  }

  Future<String> get keyword async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(keyBypassWakeKeyword) ?? '';
  }

  Future<void> setKeyword(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyBypassWakeKeyword, value.trim());
  }
}
