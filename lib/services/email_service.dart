import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../models/email_channel.dart';
import 'channel_health_store.dart';
import 'channel_probe_service.dart';
import 'channel_test_budget.dart';
import 'platform_channel.dart';

/// 邮件通道持久化服务
///
/// 存储策略（v1.5.46+）：
///   1. 主存储 → 加密 SQLCipher 数据库（email_channels 表，AES-256）
///   2. 同步到原生端 → MethodChannel（供后台 NotificationMonitorService 读取）
class EmailService {
  final EmailChannelStore _db;

  /// [store] 用于测试注入伪存储；默认使用 SQLCipher 加密库 [DatabaseHelper]
  EmailService({EmailChannelStore? store}) : _db = store ?? DatabaseHelper();

  List<EmailChannel> cachedChannels = [];

  /// 最近一次同步到原生端时，原生是否把密码写进了**系统加密存储**。
  ///
  /// false 只来自原生明确回报的 `secure: false`（`EmailManager` 已 fail-closed：
  /// 加密存储不可用时拒绝落明文）。此时配置本身已存进本地加密库，但后台邮件推送
  /// 拿不到新密码 —— 页面必须把这件事说出来，而不是继续显示「已保存」。
  /// 通道不可用 / 旧版原生回 `null` 时保持 true：判断不了就不误报。
  bool lastNativeSyncSecure = true;

  /// 这一族**该探哪些**（6e：只握手，不真寄信）。凭据不完整的通道**不给探测目标** ——
  /// 握手必然失败，把那记成"不可达"会把"还没填完"糊弄成"配置坏了"（缺失字段有 T04 的标记）。
  ///
  /// ⚠ 构造只在这一处：族页的进页刷新与"全族扫一遍"（#174）读同一份；读内存列表、不做 IO。
  /// 参数化那一版：族页手上的 `_channels` 与这里的 `cachedChannels` 在编辑态可能不同，
  /// 所以「给哪一批」由调用方决定，而「怎么探」仍只在这一处（方法名与载荷的单一作者）。
  List<ChannelProbeTarget> get probeTargets => probeTargetsFor(cachedChannels);

  List<ChannelProbeTarget> probeTargetsFor(Iterable<EmailChannel> channels) => [
    for (final c in channels)
      if (c.smtpHost.isNotEmpty &&
          c.username.isNotEmpty &&
          (c.password?.isNotEmpty ?? false))
        ChannelProbeTarget(
          id: c.id,
          enabled: c.enabled,
          method: 'verifySmtp',
          // 与 testEmail 同一份载荷（模型自己序列化，含密码）：两条路必须读同一组凭据
          // R374：channelId 供原生在探测成功时按 `email:<id>` 清连续失败计数。
          args: {...c.toMap(includePassword: true), 'channelId': c.id},
        ),
  ];

  /// 测试结果落**健康度单点**（第 6 步）。此前这里是自己一个 `email_test_results`
  /// JSON Map：没有时间戳（说不出「多久以前」）也没有耗时，于是首页的邮件状态与
  /// webhook / 应用通道页的徽标是三套行为。旧键由 `ChannelHealthStore.load()` 读穿迁移。
  Future<void> saveTestResult(
    String channelId,
    bool success, {
    int latencyMs = 0,
  }) => GetIt.instance<ChannelHealthStore>().record(
    'email',
    channelId,
    reachable: success,
    latencyMs: latencyMs,
  );

  /// 保存所有邮件通道（含密码）到加密数据库
  Future<void> saveChannels(List<EmailChannel> channels) async {
    cachedChannels = List.from(channels);

    // 1. 主存储：加密 SQLCipher
    await _db.saveEmailChannels(
      channels.map((c) => c.toMap(includePassword: true)).toList(),
    );

    // 2. 同步到原生端（供后台服务分发使用）
    await _syncToNative(channels);
  }

  // ── 单条写入咽喉（T08-C2，与 webhook / 自建应用两族同形）────────────────
  //
  // 页面过去攥着整表快照做"只改一条"：任何一次列表错位都会覆盖别的通道，而邮件页
  // 的编辑弹层每次新建 9 个 controller、按下标写回（`_channels[index] = channel`），
  // 是同一类缺陷的另一个实例。底层仍是整表写（改 DB 会牵动迁移与备份格式），
  // 但**页面拿不到整表**：它只交出正在编辑的那一条。
  //
  // ⚠ 三个方法都以**数据库当前内容**为准做合并，不读 `cachedChannels`：
  // 内存缓存可能是空的（本进程从没 load 过），拿它当基线会把整表写成只剩这一条。

  /// 按 id 就地替换；id 不在表里（新增）则追加。
  Future<void> saveChannel(EmailChannel channel) async {
    final current = await loadChannels();
    final i = channel.id.isEmpty
        ? -1
        : current.indexWhere((c) => c.id == channel.id);
    if (i >= 0) {
      current[i] = channel;
    } else {
      current.add(channel);
    }
    await saveChannels(current);
  }

  /// 删除一条；**找不到就返回 false 且一个字都不写**（避免"删不掉却把表重写一遍"）。
  Future<bool> deleteChannel(String id) async {
    final current = await loadChannels();
    final before = current.length;
    current.removeWhere((c) => c.id == id);
    if (current.length == before) return false;
    await saveChannels(current);
    return true;
  }

  /// 只翻启停：其余字段原样（页面不再为了改一个开关重建整表）。
  Future<bool> setEnabled(String id, bool enabled) async {
    final current = await loadChannels();
    final i = current.indexWhere((c) => c.id == id);
    if (i < 0) return false;
    current[i] = current[i].copyWith(enabled: enabled);
    await saveChannels(current);
    return true;
  }

  /// 从加密数据库加载邮件通道（含密码），若无数据则从旧存储迁移
  Future<List<EmailChannel>> loadChannels() async {
    var rows = await _db.getEmailChannels();
    var migrated = false;
    if (rows.isEmpty) {
      rows = await _migrateFromLegacyStorage();
      migrated = rows.isNotEmpty;
    }
    final channels = rows.map((row) => EmailChannel.fromDbRow(row)).toList();

    cachedChannels = List.from(channels);

    // B18（2026-12-13，维护者拍板方案 A）：**只有迁移那一条路**补一次原生同步。
    //
    // 病灶：`_migrateFromLegacyStorage` 只落库、不写原生镜像 ⇒ 老版本升级后，界面有通道
    // 而原生镜像还是旧的/空的 ⇒ 邮件一条都不发，直到用户下一次保存才自愈（从不编辑邮件
    // 通道的用户就一直不发）。
    //
    // 为什么不给 `loadChannels()` 整条读路径都加同步：那是给读路径加写副作用 ——
    // 进页 / 备份导出（`collectBackupData`）/ 冲突检测（`detectExisting`）都会写一次原生
    // 镜像（含密码）；而 `saveChannel` / `deleteChannel` / `setEnabled` 都是「先 load 再
    // save」，加了之后**每次单条写会同步两次**。迁移只在库为空时跑（一次性），精准且无副作用。
    if (migrated) await _syncToNative(channels);

    return channels;
  }

  /// 从旧 SharedPreferences 迁移到加密数据库
  Future<List<Map<String, dynamic>>> _migrateFromLegacyStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('email_channels');
      if (list == null || list.isEmpty) return [];

      final channels = list
          .map((s) => jsonDecode(s) as Map<String, dynamic>)
          .toList();
      if (channels.isNotEmpty) {
        await _db.saveEmailChannels(channels);
        // B18（2026-12-13）：**回读库里的行再返回**，不要交出上面这批原件。
        //
        // 上面那批是旧存储的 **camelCase** 形状（`toMap` 的产物），而 `loadChannels` 走的
        // 是 `fromDbRow`（**snake_case**）—— 直接交出去，迁移当次拿到的通道是
        // 「smtpHost / username / fromEmail / toEmail 全空、只剩 id、name 和 password」
        // 的残废行；`saveEmailChannels` 已经把它们归一化落库了，回读才是真行。
        // B18 新加的原生同步推的就是这一批 ⇒ 不回读就是拿残废配置去后台发信。
        return await _db.getEmailChannels();
      }
    } catch (_) {}
    return [];
  }

  /// 同步到原生端（含密码），供后台 NotificationMonitorService 分发邮件。
  ///
  /// 原生回报 `secure: false` = 密码没能写进系统加密存储（原生 fail-closed，
  /// 不会退化成明文）⇒ 记到 [lastNativeSyncSecure] 供页面提示。
  /// 其他形状（null / 旧版原生 / 通道异常）维持 true：只有明确的"拒绝"才报警。
  Future<void> _syncToNative(List<EmailChannel> channels) async {
    try {
      final reply = await AppChannels.notification.invokeMethod(
        'setEmailChannels',
        {
          'channels': channels
              .map((c) => c.toMap(includePassword: true))
              .toList(),
        },
      );
      lastNativeSyncSecure = !(reply is Map && reply['secure'] == false);
      if (!lastNativeSyncSecure) {
        debugPrint('EmailService: 原生加密存储不可用，密码未同步（已拒绝明文回退）');
      }
    } catch (e) {
      debugPrint('EmailService: 同步到原生端失败: $e');
    }
  }

  /// 测试邮件发送，返回 {success: bool, message: String}
  ///
  /// R15-C：这一发带上限（[kChannelTestBudget]）—— 原生可能永不回话（Activity 被回收 /
  /// 引擎 detach 时回包被丢弃），不带上限的话调用方永远等在 `await` 上，界面停在
  /// 「发送中」。超时走既有的 catch：返回 `{success: false, exception: ...}`，页面照样
  /// 有话可说、状态照样复位（三处调用点与自检链都不必各自再包一层）。
  /// 测试邮件。
  ///
  /// 返回值带 `answered`（B20，2026-12-13）＝ **原生有没有回话**，三档：
  /// ① 收到 Map ⇒ `answered: true`（原生回过话，`success` 就是它的结论）；
  /// ② 收到非 Map / null（版本错配 / 缺桩）⇒ `answered: false`；
  /// ③ 调用抛异常 / 超时（引擎 detach / Activity 被回收）⇒ `answered: false`。
  ///
  /// 调用方据此决定**要不要落健康单点**：②③ 是「这次没测到」，不是「端点不可达」——
  /// 写成不可达会被原生 `ChannelAvailability.readHealth` 读走、把一条好通道从主备路由里
  /// 摘掉，直到 30 分钟时效过期。与探测侧不变量 3、webhook 页、app 页（B16）同一口径。
  Future<Map<String, dynamic>?> testEmail(EmailChannel channel) async {
    try {
      final result = await AppChannels.notification
          .invokeMethod('testEmail', {
            ...channel.toMap(includePassword: true),
            // R374：原生测试成功时按 `email:<id>` 清连续失败计数；空 id 不传。
            if (channel.id.trim().isNotEmpty) 'channelId': channel.id.trim(),
          })
          .timeout(kChannelTestBudget);
      if (result is Map) {
        final message = result['message']?.toString();
        return {
          'success': result['success'] == true,
          if (message != null && message.isNotEmpty) 'message': message,
          'answered': true,
        };
      }
      return {'success': false, 'answered': false};
    } catch (e) {
      debugPrint('EmailService: 测试邮件失败: $e');
      return {'success': false, 'exception': e.toString(), 'answered': false};
    }
  }
}
