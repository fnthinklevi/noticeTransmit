import 'package:shared_preferences/shared_preferences.dart';

/// 各模块初次使用引导的稳定标识与内容版本。
///
/// 每个模块独立记一枚 `module_guide_seen_<id>`（值为当前内容版本）：
/// - 首次进入 ⇒ 值缺失 ⇒ 自动展示一次并写入版本；
/// - 再次进入 ⇒ 版本相同 ⇒ 不再打扰；
/// - 内容升级 ⇒ 提升该模块的 [contentVersion] ⇒ 只对新版内容重弹一次；
/// - 旧版布尔记账键通过 [legacyKeys] 迁移：老用户已看过就不再重弹。
enum ModuleGuideTopic {
  home('home', '1'),
  history('history', '1'),
  rules('rules', '1', legacyKeys: ['rule_engine_guide_seen']),
  channels('channels', '1', legacyKeys: ['channel_status_guide_seen']),
  appFilter('app_filter', '1'),
  keywords('keywords', '1'),
  permissions('permissions', '1'),
  engineHub('engine_hub', '1'),
  fnthinkPair('fnthink_pair', '1'),
  receiveSettings('receive_settings', '1'),
  remoteControl('remote_control', '1'),
  endpoint('endpoint', '1'),
  shortcuts('shortcuts', '1'),
  readCaps('read_caps', '1'),
  backup('backup', '1'),
  stats('stats', '1'),
  temperature('temperature', '1'),
  battery('battery', '1'),
  deviceState('device_state', '1'),
  notificationForwarding('notification_forwarding', '1'),
  bypassWake('bypass_wake', '1');

  const ModuleGuideTopic(
    this.id,
    this.contentVersion, {
    this.legacyKeys = const <String>[],
  });

  /// 用于 prefs 键与测试锚点的稳定英文标识（snake_case）。
  final String id;

  /// 当前文案/结构版本；改版时只提升对应模块这一项。
  final String contentVersion;

  /// 统一机制之前的老布尔键；只用于迁移读取，不再作为新真值。
  final List<String> legacyKeys;

  String get seenKey => 'module_guide_seen_$id';
}

/// 纯判定：给定已存版本、当前版本与旧键是否已读，是否应当自动展示。
///
/// 独立出来是为了让「版本升级只重弹一次」可以被单元测试直接反证，
/// 而不是只能靠改源码里的版本常量来验证。
bool moduleGuideShouldAutoShow({
  required String? seenVersion,
  required String currentVersion,
  bool legacySeen = false,
}) {
  if (seenVersion == currentVersion) return false;
  // 老版本只记了布尔 true：视为已经看过当前这版，不再补弹一次。
  if (seenVersion == null && legacySeen) return false;
  return true;
}

/// 引导已读状态的读写入口（唯一装配点）。
class ModuleGuideStore {
  const ModuleGuideStore._();

  /// 进入模块时调用：返回是否应该展示自动引导条。
  ///
  /// 只要命中「应展示」或「旧键迁移」，就立刻写入当前版本 —— 展示过一次即算已读，
  /// 同一版本再次进入不再打扰；同时补写旧布尔键，兼容老版本回退或旧测试读取。
  static Future<bool> consumeAutoShow(ModuleGuideTopic topic) async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getString(topic.seenKey);
    final legacySeen =
        seen == null &&
        topic.legacyKeys.any((key) => prefs.getBool(key) ?? false);
    final show = moduleGuideShouldAutoShow(
      seenVersion: seen,
      currentVersion: topic.contentVersion,
      legacySeen: legacySeen,
    );
    if (show || legacySeen) {
      await prefs.setString(topic.seenKey, topic.contentVersion);
      for (final key in topic.legacyKeys) {
        if (!(prefs.getBool(key) ?? false)) {
          await prefs.setBool(key, true);
        }
      }
    }
    return show;
  }

  /// 当前是否已经看过本版引导（测试与诊断用）。
  static Future<bool> isSeen(ModuleGuideTopic topic) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(topic.seenKey) == topic.contentVersion;
  }
}
