import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import 'channel_config_codec.dart';
import 'channel_probe_service.dart';
import 'platform_channel.dart';
import 'secure_storage_service.dart';

/// Webhook 通道持久化服务
///
/// 存储策略（v1.5.46+）：
///   1. 主存储 → 加密 SQLCipher 数据库（webhook_channels 表，AES-256）
///   2. 同步到原生端 → MethodChannel（供后台 NotificationMonitorService 读取 URL）
class WebhookService {
  final WebhookChannelStore _db;

  /// [store] 用于测试注入伪存储；默认使用 SQLCipher 加密库 [DatabaseHelper]
  WebhookService({WebhookChannelStore? store})
    : _db = store ?? DatabaseHelper();

  List<Map<String, dynamic>> _channels = [];
  List<Map<String, dynamic>> get channels => _channels;

  /// 这一族**该探哪些**（6e 的口径：URL 为空的通道不给探测目标 —— 让它去探会把徽标钉成
  /// "不可达"，而那其实是"配置没填完"，缺失字段有 T04 的标记负责）。
  ///
  /// ⚠ 构造只在这一处：族页的进页刷新与"全族扫一遍"（#174：状态页进页 / 回前台）读同一份 ——
  /// 抄第二份的下场是两条路探的东西不一样（一条探三条、另一条探两条，而谁也不报错）。
  /// 它读的是**内存列表**（不做 IO）：调用方要保证 `loadChannels()` 已经跑过（启动链跑过）。
  List<ChannelProbeTarget> get probeTargets => [
    for (final c in _channels)
      if ((c['url']?.toString() ?? '').isNotEmpty)
        ChannelProbeTarget(
          id: ChannelConfigCodec.nullableText(c['id']) ?? '',
          enabled: c['enabled'] == true,
          method: 'probeChannelHealth',
          args: {
            'url': c['url'].toString(),
            // R374：探测成功后原生按 `webhook:<channelId>` 清连续失败计数。
            'channelId': ChannelConfigCodec.nullableText(c['id']) ?? '',
          },
        ),
  ];

  /// 从加密数据库加载 Webhook 通道，若无数据则从旧存储迁移
  Future<void> loadChannels() async {
    _channels = await _db.getWebhookChannels();
    if (_channels.isEmpty) {
      _channels = await _migrateFromLegacyStorage();
    }
    _channels = _channels.map((row) => _dbRowToUi(row)).toList();
    // 同步完整通道到原生端（含 secret/type/template），确保后台服务始终能读到
    await _syncToNative();
  }

  /// 同步完整通道配置 + 启用 URL 到原生端
  Future<void> _syncToNative() async {
    // 写加密副本（C2）：flutter_secure_storage 加密文件（EncryptedSharedPreferences），
    // 原生端 SecurePrefs 用同一文件/主密钥读取 `secure_webhook_channels`，含 secret。
    // 与原生 setWebhookChannels 的写入同 key 同值（幂等），双端均保持最新 ——
    // 「同值」由下面两处都走 [ChannelConfigCodec.webhookToNative] 保证，不再各发一份。
    final native = _channels
        .map<Map<String, dynamic>>(ChannelConfigCodec.webhookToNative)
        .toList();
    try {
      await SecureStorageService().saveWebhookChannels(jsonEncode(native));
    } catch (e) {
      debugPrint('WebhookService: 写入加密副本失败: $e');
    }
    try {
      await AppChannels.notification.invokeMethod('setWebhookChannels', {
        'channels': native,
      });
    } catch (e) {
      debugPrint('WebhookService: 同步通道到原生端失败: $e');
    }
    await _syncEnabledUrls();
  }

  /// 从旧存储（flutter_secure_storage / SharedPreferences）迁移到加密数据库
  Future<List<Map<String, dynamic>>> _migrateFromLegacyStorage() async {
    List<Map<String, dynamic>> channels = [];

    // 1. 尝试 flutter_secure_storage
    try {
      final ss = SecureStorageService();
      final jsonStr = await ss.loadWebhookChannels();
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final list = jsonDecode(jsonStr) as List<dynamic>;
        channels = list.map((e) => Map<String, dynamic>.from(e)).toList();
        if (channels.isNotEmpty) {
          await _db.saveWebhookChannels(channels);
          return channels;
        }
      }
    } catch (_) {}

    // 2. 尝试 SharedPreferences 旧格式
    try {
      final prefs = await SharedPreferences.getInstance();
      final urlsJson = prefs.getString('webhook_channels');
      if (urlsJson != null) {
        final list = jsonDecode(urlsJson) as List<dynamic>;
        channels = list.map((e) {
          final m = Map<String, dynamic>.from(e);
          m['channel_type'] = m['type']?.toString() ?? 'generic';
          m['url'] = m['url'] ?? '';
          m['name'] = m['name'] ?? '';
          return m;
        }).toList();
        if (channels.isNotEmpty) {
          await _db.saveWebhookChannels(channels);
          // 迁移完成后清理明文源头，避免 webhook 密钥以明文 XML 永久残留
          await prefs.remove('webhook_channels');
          return channels;
        }
      }
    } catch (_) {}

    // 3. 尝试最旧单 URL 格式
    try {
      final prefs = await SharedPreferences.getInstance();
      final singleUrl = prefs.getString('webhook_url');
      if (singleUrl != null && singleUrl.isNotEmpty) {
        channels = [
          {
            'id': 'legacy_1',
            'url': singleUrl,
            'name': '旧配置',
            'channel_type': 'generic',
            'enabled': true,
          },
        ];
        await _db.saveWebhookChannels(channels);
        // 迁移完成后清理明文源头，避免 webhook URL 以明文 XML 永久残留
        await prefs.remove('webhook_url');
        return channels;
      }
    } catch (_) {}

    return [];
  }

  /// 保存所有 Webhook 通道到加密数据库
  Future<void> saveChannels(List<Map<String, dynamic>> channels) async {
    // DB 行契约（列名、'null' 脏数据清洗）统一在 ChannelConfigCodec
    final dbRows = channels
        .map<Map<String, dynamic>>(ChannelConfigCodec.webhookToDb)
        .toList();
    await _db.saveWebhookChannels(dbRows);

    // ⚠ 内存里必须存**归一化后的形状**，不是调用方传进来的原始 Map：
    // 调用方可能是备份恢复（文件里的形状不可信：`enabled` 可能是 0/1、键可能是 snake_case），
    // 而设置页按 UI 形状读它并做过硬转型 —— 一旦 DB 形状漏进内存，页面直接打死、
    // 表现为"恢复备份后打不开 webhook 设置页"。走一遍 codec 就等于复用 loadChannels 的归一化。
    _channels = dbRows
        .map<Map<String, dynamic>>(ChannelConfigCodec.webhookFromDb)
        .toList();

    // 同步到原生端（完整通道 + 启用 URL）
    await _syncToNative();
  }

  /// 保存/新增**一条**通道（T07-B：与 `AppChannelService.saveChannel` 同一形状的写入咽喉）。
  ///
  /// 底层仍是整表 delete+insert（`webhook_channels.id` 是 PRIMARY KEY，DB 层没有按 id 的
  /// UPDATE 路径），但**调用方只描述一条**：同 id 就地替换（与已有行合并，载荷没提到的键
  /// 保留原值），id 为空则追加。此前设置页自己攥着九条并行列表拼出整表、保存时整表重写 ⇒
  /// "只想改这一条"没有安全路径，别的通道会被这份快照覆盖。
  Future<void> saveChannel(Map<String, dynamic> channel) async {
    final id = ChannelConfigCodec.nullableText(channel['id']) ?? '';
    final next = List<Map<String, dynamic>>.from(_channels);
    final at = id.isEmpty
        ? -1
        : next.indexWhere(
            (c) => (ChannelConfigCodec.nullableText(c['id']) ?? '') == id,
          );
    if (at >= 0) {
      next[at] = <String, dynamic>{...next[at], ...channel};
    } else {
      next.add(channel);
    }
    await saveChannels(next);
  }

  /// 删除一条通道（按 id）。找不到就什么都不做 —— 静默"删除成功"比不删更糟。
  /// 返回值供调用方决定是否连带清健康缓存。
  Future<bool> deleteChannel(String id) async {
    if (id.isEmpty) return false;
    final next = _channels
        .where((c) => (ChannelConfigCodec.nullableText(c['id']) ?? '') != id)
        .toList();
    if (next.length == _channels.length) return false;
    await saveChannels(next);
    return true;
  }

  /// 启停一条通道（列表页开关用，不碰其它行）。
  Future<void> setEnabled(String id, bool enabled) async {
    final next = _channels
        .map<Map<String, dynamic>>(
          (c) => (ChannelConfigCodec.nullableText(c['id']) ?? '') == id
              ? <String, dynamic>{...c, 'enabled': enabled}
              : c,
        )
        .toList();
    await saveChannels(next);
  }

  /// 同步启用的 URL 到原生端
  Future<void> _syncEnabledUrls() async {
    final enabledUrls = _channels
        .where((c) => c['enabled'] == true)
        .map((c) => c['url'] as String)
        .toList();

    try {
      await AppChannels.notification.invokeMethod('setWebhookUrls', {
        'urls': enabledUrls,
      });
    } catch (e) {
      debugPrint('WebhookService: 同步启用URL失败: $e');
    }
  }

  /// DB 行格式 → UI 使用的 camelCase 格式（映射规则见 [ChannelConfigCodec]）
  Map<String, dynamic> _dbRowToUi(Map<String, dynamic> row) =>
      ChannelConfigCodec.webhookFromDb(row);
}
