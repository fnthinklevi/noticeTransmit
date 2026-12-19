import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'platform_channel.dart';

/// 短信/电话监听配置。
///
/// Dart 与原生读同一份 SharedPreferences（原生 key 带 `flutter.` 前缀），
/// 原生短信/电话链路每次事件都新建 ConfigManager 实时读取，开关秒级生效。
class SmsService {
  static const _channel = AppChannels.notification;

  /// 短信监听总开关（关闭后三条短信链路全部短路：不读、不推、不入历史）
  ///
  /// ⚠ **默认关**（维护者 2026-10-06 指令）。这一族读的是短信正文，属于要用户主动
  ///   开启的能力；原生 `ConfigManager.getSmsMonitorEnabled()` 的默认值必须与这里
  ///   一致 —— 两侧各写一份、没有编译器管，见 `test/architecture/sms_default_off_test.dart`。
  bool _smsMonitorEnabled = false;

  /// 监听卡选择：'all' | '1' | '2'（同时作用于短信和电话）
  String _simFilter = 'all';

  /// 「监听验证码」开关（关闭后包含验证码的短信整条拦截）
  ///
  /// ⚠ 默认关，与总开关同一口径：这是同一族读取短信正文的权限，不预授权。
  bool _codeMonitorEnabled = false;

  /// T205：监听总开关关掉时，是否仍只转发电话与短信（独立开关，默认关）。
  ///
  /// ⚠ 它不是第二把总开关：只在 `monitoring_enabled == false` 那一刻起作用，
  /// 通知管道仍被监听总开关挡住；短信自己那枚 `smsMonitorEnabled` 继续独立生效。
  bool _callSmsForwarding = false;

  /// 1.9：亮屏时不转发通知（默认关）。
  ///
  /// ⚠ 原生口径是「解锁且亮屏」才跳过普通通知；锁屏状态下的亮屏不算亮屏。
  /// 原生 `ForwardingPrefs.unlockedScreenNoForward` 缺键也取 false，两侧一致。
  /// 只作用于通知监听管道，电话/短信独立链路不受影响。
  bool _unlockedScreenNoForward = false;

  /// 当前可用 SIM 卡数量（<=1 时"监听卡"选项置灰；读取失败默认 2 不误伤双卡用户）
  int _simCardCount = 2;

  bool get smsMonitorEnabled => _smsMonitorEnabled;
  String get simFilter => _simFilter;
  bool get codeMonitorEnabled => _codeMonitorEnabled;
  bool get callSmsForwarding => _callSmsForwarding;
  bool get unlockedScreenNoForward => _unlockedScreenNoForward;
  int get simCardCount => _simCardCount;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _smsMonitorEnabled = prefs.getBool('sms_monitor_enabled') ?? false;
    _simFilter = prefs.getString('sms_sim_filter') ?? 'all';
    _codeMonitorEnabled = prefs.getBool('sms_code_monitor_enabled') ?? false;
    _callSmsForwarding = prefs.getBool('call_sms_forwarding') ?? false;
    _unlockedScreenNoForward =
        prefs.getBool('unlocked_screen_no_forward') ?? false;
    try {
      _simCardCount = await _channel.invokeMethod<int>('getSimCardCount') ?? 2;
    } catch (e) {
      debugPrint('SmsService: 查询 SIM 卡数量失败: $e');
    }
  }

  Future<void> saveSmsMonitorEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sms_monitor_enabled', value);
    _smsMonitorEnabled = value;
    await _sync('sms_monitor_enabled', value);
  }

  Future<void> saveSimFilter(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sms_sim_filter', value);
    _simFilter = value;
    await _sync('sms_sim_filter', value);
  }

  Future<void> saveCodeMonitorEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sms_code_monitor_enabled', value);
    _codeMonitorEnabled = value;
    await _sync('sms_code_monitor_enabled', value);
  }

  Future<void> saveCallSmsForwarding(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('call_sms_forwarding', value);
    _callSmsForwarding = value;
    await _sync('call_sms_forwarding', value);
  }

  Future<void> saveUnlockedScreenNoForward(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('unlocked_screen_no_forward', value);
    _unlockedScreenNoForward = value;
    await _sync('unlocked_screen_no_forward', value);
  }

  Future<void> _sync(String key, dynamic value) async {
    try {
      await _channel.invokeMethod('setSmsSetting', {
        'key': key,
        'value': value,
      });
    } catch (e) {
      debugPrint('SmsService: 同步短信监听配置失败: $e');
    }
  }
}
