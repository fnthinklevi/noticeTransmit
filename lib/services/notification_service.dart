import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import 'archive_worker.dart';
import 'channel_display.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../models/delivery_status.dart';
import '../models/notification_record.dart';
import 'filter_service.dart';
import 'history_group_store.dart';
import 'platform_channel.dart';
import 'active_channels.dart';
import 'repush_eligibility.dart';

class NotificationService {
  static const _channel = AppChannels.notification;

  /// 一次启动最多排空多少批离线交接（批大小住在原生，这里只管"排到原生说没了为止"）。
  /// 200 批 × 原生一批 500 条 = 十万条仍未排完，只可能是队列里在写坏行；到上限就停手，
  /// **余下的仍留在原生队列**，下次启动接着排 —— 这个上限不删任何东西。
  static const _maxDrainRounds = 200;

  /// 一次 `drainOfflineCache` 通道调用最多等多久。
  ///
  /// ⚠ 这枚超时是**必需**的，不是保险：原生那一发在编码失败时（`StandardMessageCodec` 不认
  /// `org.json.JSONArray` 之类）会把异常吞在 `postSuccess` 里 ⇒ Dart 这一侧**永远收不到回包**。
  /// 没有这枚超时，`_drainOfflineCache` 会挂死，`hydrateOfflineData()` 每次启动都返回同一个
  /// 挂死的 Future，连带把 `drainPendingDeliveries()` 也一起饿死（2026-12-11「转发历史未存入」）。
  ///
  /// 超时按"本批没交接成"处理：记录仍留在原生队列文件里，下次启动接着排 —— 什么都不丢。
  /// 20 秒对"读一份 ≤4MB 的行文件 + 解析 + 回传"是宽裕的。
  static const _defaultOfflineDrainCallTimeout = Duration(seconds: 20);

  /// 实际生效的那一枚。生产永远走 [_defaultOfflineDrainCallTimeout]；
  /// 测试注入一个极小的值来钉"原生永不回包时不许挂死"这条不变量。
  final Duration _offlineDrainCallTimeout;

  NotificationService({Duration? offlineDrainCallTimeout})
    : _offlineDrainCallTimeout =
          offlineDrainCallTimeout ?? _defaultOfflineDrainCallTimeout;

  final List<NotificationRecord> _records = [];

  /// 新通知首次成功落库后的回调（可选账号体系·第三期「网页只读收信」接在这里）。
  ///
  /// 只对**本次真的插入成功**的记录触发一次；重复投递（库里已有）不重复触发，
  /// 与归档服务端的幂等键一起保证网页归档不会因为补库重投多出一份。
  void Function(Map<String, dynamic> record)? onRecordInserted;
  bool _serviceRunning = false;
  bool _serviceManuallyStopped = false;

  List<NotificationRecord> get records => _records;
  bool get serviceRunning => _serviceRunning;
  bool get serviceManuallyStopped => _serviceManuallyStopped;

  /// 推送开关（原生 `push_toggle_state/push_active`）：**与"监听在不在跑"是两件事**。
  /// 用户可以从常驻通知或桌面小部件把发送单独暂停，此时监听继续、通知照旧记进历史，
  /// 只是不发 webhook。null = 还没读到/读失败 ⇒ 界面不许猜（见 `homeServiceTone`）。
  bool? _pushActive;
  bool? get pushActive => _pushActive;

  /// 本次启动从原生带来的「离线期间因缓存已满被丢弃」条数（#94-A）。
  ///
  /// 原生在交付时已把计数清零 ⇒ 它天然只会报一次，不需要"已读"状态。历史页显示后调
  /// [ackOfflineDrops] 清掉内存值；进程若在此之前被杀，下次启动也不会重复（原生已清）。
  int pendingOfflineDrops = 0;

  /// 历史页收下调 ⇒ 清内存值（不动原生，那边已经清过）。
  /// 不 notifyListeners：历史页是自己持有这份读数的（它本来就不监听本服务）。
  void ackOfflineDrops() {
    pendingOfflineDrops = 0;
  }

  /// 启动页那一步只做**轻量、有界**的装载。
  ///
  /// T133 量级①：内存列表不再是 DB 的全量镜像，历史页走分页读口；
  /// 这里只剩一次旧的 prefs→DB 迁移（键不存在时直接返回）。
  ///
  /// ⚠ 离线补库与送达补偿**不在这里**：长后台后原生队列可能有成千上万条，
  /// 逐条查库+写库放在启动页的 8 秒步里必然超时（真机表现为卡在「加载通知记录」）。
  /// 它们由首页首帧后的 [hydrateOfflineData] 分片补，失败留在原生队列下次再来。
  Future<void> loadRecords() async {
    try {
      await DatabaseHelper().migrateFromSharedPreferences();
    } catch (e) {
      debugPrint('数据库迁移失败: $e');
    }

    // T175 ②的超时清扫**不在这里**：它必须排在「发件回执看守取回回执」之后，
    // 否则会把一条其实已送达、只是还没人取回执的记录标成 no-receipt。
    // 观察点已挪到 `main_page` 的 `_syncReceiptsThenSweep`（冷启动与回前台共用那一条链）。
  }

  /// 首帧之后才做的"离线补库 + 送达补偿"（冷启动与回前台会各来一次）。
  ///
  /// 顺序是判据：
  /// 1. [migrateInterceptedRecords] 是存量修复（flag 记过就返回），但它是全表扫描，
  ///    不能放在启动页；
  /// 2. [_drainOfflineCache] 把原生离线队列**确认落库后**才 ack（见该方法）；
  /// 3. [drainPendingDeliveries] 补偿 Activity 销毁期间的送达结果。
  ///
  /// ⚠ 并发调用**返回同一轮 Future**，而不是像旧写法那样直接 `return`：
  ///   首页冷启动的 `_hydrateOfflineThenSync` 与回前台/测试里的第二次调用会撞在一起，
  ///   旧写法让后者在补库落库前就往下跑（刷新计数读到旧值）；冒烟测试里更直接：
  ///   上一条用例的 hydrate 还在飞，下一条已经 `clearAllNotifications` 并启动，
  ///   旧链随后插入的 `smoke_offline_1` 会让新链 `_mergeOfflineBatch` 查到"库里已有"
  ///   而跳过内存注入 ⇒ 2/4 在 CI 的慢渲染下红、本机快时绿（run #26 实测）。
  Future<void> hydrateOfflineData() {
    final inFlight = _hydratingFuture;
    if (inFlight != null) return inFlight;
    final future = _hydrateOfflineDataOnce();
    _hydratingFuture = future;
    return future;
  }

  Future<void>? _hydratingFuture;

  Future<void> _hydrateOfflineDataOnce() async {
    try {
      await migrateInterceptedRecords();
      // 应用过滤的存量账：拦截回传可能先于入库到达、也可能丢在 Activity 销毁的
      // 窗口里，记录于是永远停在 pending。这里只处理「当前应用过滤命中 + 已过
      // 60 秒 + 仍有 pending 格子」的记录，把它改回 intercepted（不是 failed）。
      await repairAppFilteredPendingDeliveries();
      // 202 存量修复必须先于清扫：修完的那一格重新落进「未终态」以外的桶，
      // 下一轮清扫不会再看它；反过来先扫一次也不会伤它（新判据已经放过 202），
      // 但顺序写死能保证"用户看到的第一眼"就是对的账。
      await migrateSweptAcceptedDeliveries();
      await _drainOfflineCache();
      await drainPendingDeliveries();
    } finally {
      _hydratingFuture = null;
    }
  }

  /// T175 ②：把超过 [olderThan] 仍是 `pending`/`queued` 的送达格改成
  /// `failed(no-receipt)`。返回改动了几条记录。
  ///
  /// 这是**观察时**的清扫（启动 / 回前台），不是服务端超时：本机没有后台定时器去
  /// 为一条历史记录续命，而用户能看到它的时候一定已经回到了前台。清扫前落库、
  /// 清扫后把内存里那一条一并换掉 —— 否则同一进程里还会读到旧值。
  Future<int> sweepStaleDeliveries({
    Duration olderThan = kDeliveryNoReceiptAfter,
    int limit = 500,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - olderThan.inMilliseconds;
    // R5：还在延迟队列里排队的行不算「超时未回执」——它们是「还没到发的时候」。
    // 豁免集由组映射给出（判据在 awaitingDelayMemberIds，裁决在 sweepStaleDelivery）。
    final awaiting = awaitingDelayMemberIds(
      await HistoryGroupStore().list(),
      nowMs: now,
    );
    List<Map<String, dynamic>> rows;
    try {
      rows = await DatabaseHelper().getNotificationsWithUnsettledDelivery(
        beforeMs: cutoff,
        limit: limit,
      );
    } catch (e) {
      debugPrint('送达超时清扫读库失败: $e');
      return 0;
    }
    var changed = 0;
    var skippedAwaitingDelay = 0;
    for (final row in rows) {
      try {
        final record = NotificationRecord.fromMap(row);
        final isAwaitingDelay = awaiting.contains(record.id);
        if (isAwaitingDelay) skippedAwaitingDelay++;
        final next = sweepStaleDelivery(
          record.deliveryStatus,
          postTimeMs: record.postTime,
          nowMs: now,
          olderThan: olderThan,
          awaitingDelayedPush: isAwaitingDelay,
        );
        if (next == null) continue;
        await DatabaseHelper().updateNotificationDelivery(record.id, next);
        final idx = _records.indexWhere((r) => r.id == record.id);
        if (idx >= 0) {
          _records[idx] = _records[idx].copyWith(deliveryStatus: next);
        }
        changed++;
      } catch (e) {
        debugPrint('送达超时清扫单条失败 id=${row['id'] ?? ''}: $e');
      }
    }
    if (changed > 0) {
      debugPrint('[delivery] 超时清扫：$changed 条记录的未终态格子已标为 no-receipt');
    }
    if (skippedAwaitingDelay > 0) {
      debugPrint('[delivery] 超时清扫：$skippedAwaitingDelay 条仍在延迟队列里的记录未清扫');
    }
    return changed;
  }

  /// 存量修复（T133 量级① 改为 DB 驱动）：早期版本把拦截结果写到独立的拦截键下、
  /// **不动真实通道**，导致记录的真实通道永远停留 pending（"发送中"）。将含拦截项的
  /// 记录统一迁移为 intercepted 状态：停留发送中的通道改为拦截并标注原因，已有终态不覆盖。
  ///
  /// 读的是 DB 而不是内存列表 —— 镜像退役后内存里根本没有老记录。一次性：完成后记
  /// `intercepted_migration_done`，之后启动直接跳过（这枚缺陷的写入路径早已修掉，
  /// 新记录不会再长出旧形状）。DB 不可用时**不记 flag** —— 下次启动再试，宁可多跑
  /// 一次全表也不能静默少修。
  Future<void> migrateInterceptedRecords() async {
    bool alreadyDone = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      alreadyDone = prefs.getBool('intercepted_migration_done') ?? false;
    } catch (e) {
      // prefs 读不了（测试环境无桩/极端故障）就当作还没做过：全表过一遍是幂等的，
      // 宁可多跑也不静默少修；flag 写不进同理（每次启动多查一遍而已）。
      debugPrint('拦截记录迁移 flag 读取失败，按未迁移处理: $e');
    }
    if (alreadyDone) return;
    List<Map<String, dynamic>> rows;
    try {
      rows = await DatabaseHelper().getAllNotifications();
    } catch (e) {
      debugPrint('拦截记录迁移读 DB 失败（flag 不记，下次启动再试）: $e');
      return;
    }
    var migrated = 0;
    for (final row in rows) {
      final record = NotificationRecord.fromMap(row);
      final status = record.deliveryStatus;
      // 拦截项的键随版本有三种拼写（'过滤拦截' / 'Blocked' / 'chan:blocked'），
      // 按规范键识别而非字面量相等——否则迁移静默不命中，缺陷原样保留。
      String? blockedKey;
      for (final k in status.keys) {
        if (channelKey(k) == kBlockedChannelKey) {
          blockedKey = k;
          break;
        }
      }
      final legacy = blockedKey == null ? null : status[blockedKey];
      if (legacy is! Map) continue;
      final message = legacy['message']?.toString() ?? '';
      final updated = <String, dynamic>{};
      for (final k in status.keys) {
        if (k == blockedKey) continue;
        final info = status[k];
        if (info is Map && info['status'] == 'pending') {
          updated[k] = {'status': 'intercepted', 'message': message};
        } else {
          updated[k] = info;
        }
      }
      // 无真实通道时保留拦截标记本身（历史页对 channels 为空的记录回退按 key 渲染）
      if (updated.isEmpty) {
        updated[deliveryKeyBlocked] = {
          'status': 'intercepted',
          'message': message,
        };
      }
      try {
        await DatabaseHelper().updateNotificationDelivery(record.id, updated);
        migrated++;
      } catch (e) {
        debugPrint('迁移拦截记录状态到 DB 失败: $e');
      }
    }
    if (migrated > 0) {
      debugPrint('[迁移] 修复 $migrated 条拦截记录的送达状态');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('intercepted_migration_done', true);
    } catch (e) {
      debugPrint('拦截记录迁移 flag 写入失败（下次启动会再过一遍全表）: $e');
    }
  }

  /// 把「应用过滤命中、但送达结果没落上」的存量记录改回 `intercepted`。
  ///
  /// 写入路径已在原生 `sendBroadcast` 里带 `suppressSendReason`，新记录入库即终态；
  /// 这一条只修旧账：包名当前被应用过滤命中、通知已发出超过 [olderThan]、且送达
  /// 表里仍有 `pending`。不碰 `queued`（幻念 202 已受理，说明确实发出去了）。
  ///
  /// 为什么不是 [sweepStaleDeliveries]：那套 30 分钟后写 `failed(no-receipt)`，
  /// 会把「规则决定不发」误记成发送失败 —— 与黑名单那次修的是同一条病。
  /// 返回改动的记录数。
  Future<int> repairAppFilteredPendingDeliveries({
    Duration olderThan = const Duration(seconds: 60),
    int limit = 500,
  }) async {
    final FilterService filter;
    try {
      filter = FilterService();
      await filter.loadSettings();
    } catch (e) {
      debugPrint('应用过滤存量修复读取筛选设置失败: $e');
      return 0;
    }
    if (filter.enabledPackages.isEmpty) return 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    List<Map<String, dynamic>> rows;
    try {
      rows = await DatabaseHelper().getNotificationsWithUnsettledDelivery(
        beforeMs: now - olderThan.inMilliseconds,
        limit: limit,
      );
    } catch (e) {
      debugPrint('应用过滤存量修复读库失败: $e');
      return 0;
    }
    var changed = 0;
    for (final row in rows) {
      try {
        final record = NotificationRecord.fromMap(row);
        // 短信/电话不走应用过滤（与原生 FilterEngine 的 sourceType 分支一致）。
        if (record.type == 'sms' || record.type == 'call') continue;
        final pkg = record.packageName;
        if (pkg.isEmpty || pkg == 'com.fnthink.notice') continue;
        final blocked = filter.appFilterMode == 'block'
            ? filter.enabledPackages.contains(pkg)
            : !filter.enabledPackages.contains(pkg);
        if (!blocked) continue;
        final next = interceptPendingDelivery(
          record.deliveryStatus,
          reason: _appFilterBlockReason,
        );
        if (next == null) continue;
        await DatabaseHelper().updateNotificationDelivery(record.id, next);
        final idx = _records.indexWhere((r) => r.id == record.id);
        if (idx >= 0) {
          _records[idx] = _records[idx].copyWith(deliveryStatus: next);
        }
        changed++;
      } catch (e) {
        debugPrint('应用过滤存量修复单条失败 id=${row['id'] ?? ''}: $e');
      }
    }
    if (changed > 0) {
      debugPrint('[delivery] 应用过滤存量修复：$changed 条记录从发送中改为未推送');
    }
    return changed;
  }

  String get _appFilterBlockReason =>
      PlatformDispatcher.instance.locale.languageCode == 'en'
      ? 'Blocked by app filter'
      : '应用过滤';

  /// 存量修复（202 清扫误判）：把被**旧版**超时清扫写成 `failed(no-receipt)` 的
  /// 「202 已受理」格改回 `queued`。
  ///
  /// 为什么要修存量：判据修好只保证"新记录不再错"，而昨天以来已经攒下的那批红格子
  /// （以及「没发出去的」筛选把它们算进去的那份账）不会自己消失。旧清扫**保留了**
  /// `httpCode`，所以这批还认得出（判据见 `restoreAcceptedNoReceiptDelivery`）。
  ///
  /// 一次性：完成后记 `accepted_202_migration_done`；DB 读失败、或没扫到底时**不记 flag**，
  /// 下次启动接着修 —— 宁可多查一遍也不能静默少修。
  ///
  /// 分页用 **rowid 键集**（不是 OFFSET）：修好的行会离开"失败"这一桶，OFFSET 会因此
  /// 越过还没看的行。
  Future<int> migrateSweptAcceptedDeliveries({int limit = 500}) async {
    bool alreadyDone = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      alreadyDone = prefs.getBool('accepted_202_migration_done') ?? false;
    } catch (e) {
      debugPrint('202 已受理存量修复 flag 读取失败，按未修复处理: $e');
    }
    if (alreadyDone) return 0;
    var repaired = 0;
    var cursor = 0;
    var complete = true;
    // 上限只防"查询本身出了问题"时死循环：500×200 = 10 万行，任何真实历史都在内。
    for (var batch = 0; batch < 200; batch++) {
      List<Map<String, dynamic>> rows;
      try {
        rows = await DatabaseHelper().getNotDeliveredBucketNotifications(
          afterRowId: cursor,
          limit: limit,
        );
      } catch (e) {
        debugPrint('202 已受理存量修复读 DB 失败（flag 不记，下次启动再试）: $e');
        complete = false;
        break;
      }
      if (rows.isEmpty) break;
      for (final row in rows) {
        final rowId = (row['row_id'] as num?)?.toInt() ?? 0;
        if (rowId > cursor) cursor = rowId;
        try {
          final record = NotificationRecord.fromMap(row);
          final next = restoreAcceptedNoReceiptDelivery(record.deliveryStatus);
          if (next == null) continue;
          await DatabaseHelper().updateNotificationDelivery(record.id, next);
          final idx = _records.indexWhere((r) => r.id == record.id);
          if (idx >= 0) {
            _records[idx] = _records[idx].copyWith(deliveryStatus: next);
          }
          repaired++;
        } catch (e) {
          debugPrint('202 已受理存量修复单条失败 id=${row['id'] ?? ''}: $e');
        }
      }
      if (rows.length < limit) break;
      if (batch == 199) complete = false;
    }
    if (repaired > 0) {
      debugPrint('[delivery] 存量修复：$repaired 条 202 已受理记录不再算失败');
    }
    if (complete) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('accepted_202_migration_done', true);
      } catch (e) {
        debugPrint('202 已受理存量修复 flag 写入失败（下次启动会再过一遍）: $e');
      }
    }
    return repaired;
  }

  /// 补偿拉取 DeliveryResultStore 中未消费的送达结果并逐条补更新。
  /// 送达结果实时走广播链路（依赖 MainActivity 存活），Activity 被销毁期间的结果
  /// 由原生持久化兜底，此处拉取后按记录幂等补更新（成功/失败/暂停状态写回）。
  Future<void> drainPendingDeliveries() async {
    try {
      final results = await _channel.invokeMethod<List<dynamic>>(
        'drainDeliveryResults',
      );
      if (results == null || results.isEmpty) return;
      for (final item in results) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        await updateDelivery(
          map['notificationId']?.toString() ?? '',
          map['webhookType']?.toString() ?? '',
          map['status']?.toString() ?? '',
          map['message']?.toString() ?? '',
          httpCode: (map['httpCode'] as num?)?.toInt() ?? 0,
          channelUrl: map['channelUrl']?.toString() ?? '',
          channelId: map['channelId']?.toString() ?? '',
          viaBackup: map['viaBackup'] == true,
          // T220：原生这一发试了几次、花了多久。旧版原生不带这两枚键 ⇒ 0，按"没报"处理。
          attempts: (map['attempts'] as num?)?.toInt() ?? 0,
          elapsedMs: (map['elapsedMs'] as num?)?.toInt() ?? 0,
        );
      }
      debugPrint('[DeliveryResultStore] 补更新 ${results.length} 条送达结果');
    } catch (e) {
      debugPrint('补偿拉取送达结果失败: $e');
    }
  }

  /// 拉取原生 HistoryCache 缓存的离线通知，**确认落库后才 ack**。
  ///
  /// #94-A：原生回的是 `{records: [...], dropped: N, truncated: bool}` 而不是裸数组 —— 记录与
  /// "因资源预算而丢弃最旧"的条数必须**一次交付**（分开读之间原生可能又丢了新的，计数就漏了）。
  ///
  /// T133 量级②：原生那道「500 条」的存储闸拆了之后，交接改成分批 —— `truncated` 为真就是
  /// "原生手里还有"，必须继续拉，否则一次启动只入库一批、余下的要等下次打开（那是新的静默丢失）。
  /// [_maxDrainRounds] 只是防"原生一直报 truncated"的兜底：**它不丢记录**，没拉走的仍躺在原生
  /// 队列文件里，下次启动接着排。
  ///
  /// ⚠ 交接协议是**确认制**（`ack` 参数）：本次取走的这批在 Dart 落库成功（或库里本来就有）
  /// 之前不会从原生队列删除。中途写库失败就停手，已落库的照常 ack、失败的那条留在原生，
  /// 下次启动再交 —— 旧写法"先删再交"正是"关闭软件再进丢一部分转发历史"的来源。
  Future<void> _drainOfflineCache() async {
    var pendingAck = <String>[];
    try {
      var rounds = 0;
      var totalMerged = 0;
      while (rounds < _maxDrainRounds) {
        rounds++;
        final raw = await _channel
            .invokeMethod<Object?>('drainOfflineCache', {'ack': pendingAck})
            .timeout(_offlineDrainCallTimeout);
        pendingAck = const [];
        if (raw != null && raw is! Map) {
          // 不静默跳过：原生侧改了形状而这里没跟上时，"离线通知再也不进来"是最难查的症状
          debugPrint(
            '[HistoryCache] drainOfflineCache 形状不对：${raw.runtimeType}',
          );
          return;
        }
        final payload = raw is Map ? raw : const <Object?, Object?>{};
        final dropped = (payload['dropped'] as num?)?.toInt() ?? 0;
        if (dropped > 0) {
          pendingOfflineDrops = dropped;
          debugPrint('[HistoryCache] 离线队列撑到资源预算（$dropped 条最旧记录被丢弃）');
        }
        final batch = await _mergeOfflineBatch(
          payload['records'] as List<dynamic>?,
        );
        totalMerged += batch.merged;
        pendingAck = batch.ackable;
        if (batch.failed) {
          debugPrint('[HistoryCache] 本批有记录未落库，停手；余下的仍留在原生队列');
          break;
        }
        if (payload['truncated'] != true) {
          if (totalMerged > 0) {
            debugPrint('[HistoryCache] 合并 $totalMerged 条离线通知（$rounds 批）');
          }
          break;
        }
      }
      if (rounds >= _maxDrainRounds) {
        debugPrint('[HistoryCache] 交接到达 $_maxDrainRounds 批上限，余下的仍留在原生队列');
      }
    } catch (e) {
      debugPrint('拉取离线缓存失败: $e');
    } finally {
      // 最后一批（或中途失败前已落库的那部分）也要确认掉；`limit: 0` = 只确认、不取货。
      // ⚠ 这一发同样要带超时：它挂死的话，`_hydrateOfflineDataOnce` 的 finally 永远不跑，
      // `_hydratingFuture` 就一直非空 —— 之后的每次启动都拿到同一个挂死的 Future。
      if (pendingAck.isNotEmpty) {
        try {
          await _channel
              .invokeMethod<Object?>('drainOfflineCache', {
                'ack': pendingAck,
                'limit': 0,
              })
              .timeout(_offlineDrainCallTimeout);
        } catch (e) {
          // 确认失败不影响数据：这些记录还会在下次交付时按 id 查库去重。
          debugPrint('[HistoryCache] 确认已落库记录失败（下次会去重）: $e');
        }
      }
    }
  }

  /// 一批交接记录入库，并回"哪些 id 可以 ack"。
  ///
  /// 去重必须**查 DB**（T133 量级① 之后内存只是会话工作副本，老记录不在里面）；
  /// 命中即跳过，绝不能用一份新的 pending 快照把已有序的送达状态 REPLACE 掉。
  /// 一条写失败就停：继续把后面的也写一遍只会多等几个锁超时，
  /// 而失败那条和它后面的都必须留在原生队列里。
  Future<({int merged, List<String> ackable, bool failed})> _mergeOfflineBatch(
    List<dynamic>? cached,
  ) async {
    if (cached == null || cached.isEmpty) {
      return (merged: 0, ackable: const <String>[], failed: false);
    }
    // 本轮内自去重（同一批里同 id 出现两次只入库一次）+ DB 已有即跳过。
    final seenThisRun = <String>{};
    final ackable = <String>[];

    var merged = 0;
    for (final item in cached) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = map['id']?.toString() ?? '';
      if (id.isEmpty) {
        // 无 id 的记录无法按 id 确认：照旧入库，但会一直留在原生队列（正常链路不会出现）。
        debugPrint('[HistoryCache] 离线记录缺 id，无法确认交接');
      } else if (!seenThisRun.add(id)) {
        continue;
      }
      if (id.isNotEmpty) {
        bool existed;
        try {
          existed = await DatabaseHelper().getNotificationById(id) != null;
        } catch (e) {
          // 查不成就当"库里没有"照插：原生交付后这条记录在本机只剩这一份，
          // 静默跳过就是丢记录；插错的代价（覆盖一份送达状态）比整条丢失轻。
          debugPrint('离线缓存去重查 DB 失败，按新记录照插: $e');
          existed = false;
        }
        if (existed) {
          ackable.add(id);
          continue;
        }
      }

      final channels = _broadcastRoutedChannels(map) ?? _getActiveChannels();
      map['channels'] = channels;
      final suppressedReason = map['suppressSendReason']?.toString() ?? '';
      map['deliveryStatus'] = _buildInitialDeliveries(
        channels,
        interceptedReason: suppressedReason,
      );
      final record = NotificationRecord.fromMap(map);
      _records.insert(0, record);
      try {
        await DatabaseHelper().insertNotification(record.toMap());
      } catch (e) {
        debugPrint('离线缓存入库失败（留在原生队列，下次再交）: $e');
        return (merged: merged, ackable: ackable, failed: true);
      }
      // Activity 销毁 / 进程被杀期间到达的通知只落在原生 HistoryCache，
      // 下次启动由这里补库 —— 它和实时入库一样是「本条首次成功落库」，
      // 必须触发 onRecordInserted，否则网页归档永远收不到这类通知。
      _notifyRecordInserted(record.toMap());
      if (id.isNotEmpty) ackable.add(id);
      merged++;
    }
    return (merged: merged, ackable: ackable, failed: false);
  }

  /// 全量历史搜索（P1；T133 量级① 起也是历史页**唯一**读路；T133 走 (c) 起是**一层**筛）：
  /// 送达状态那一档由 SQL 等值筛 `notifications.delivery_bucket` 完成。
  ///
  /// 桶值这一列由 `lib/models/delivery_status.dart` 的 `deliveryBucketOf` 算（写入咽喉
  /// `insertNotification`／`updateNotificationDelivery` 就地算，v25 迁移把存量回填一遍），
  /// 所以"筛出来的行"与"这句判据认为该出现的行"是同一件事 —— 这里**不再补第二刀精筛**：
  /// 补了也不会更准（同一句判据），只会把"这一页为什么少了几条"变成两件不同的事
  /// （SQL 说 200 行、内存说 6 行），而那正是这一片要消掉的形状。
  ///
  /// ⚠ 认不出的档名（如漂掉的旧 id `'failed'`）仍然**fail-closed**：SQL 那句是
  ///   `delivery_bucket = ?` 拿档名当值，陌生串不在值域里 ⇒ 一行都不匹配 ——
  ///   与走 (c) 之前那句精筛对陌生档名返回 false 逐字同形（宁可看不见，也不要"筛了个寂寞"）。
  ///   这一条由 `test/database/delivery_bucket_backfill_test.dart` 拿真库量着钉，
  ///   别把它改成"未知档名当 all 处理"：那会把一个漂掉的 id 读成"筛选坏了"以外的东西。
  ///
  /// 返回 `(记录, 是否未取尽, 本页行数)`：走 (c) 之后三位一体 —— 第三项既是取回的行数
  /// 也是筛中的行数，翻页游标按它累加从此没有歧义。
  Future<(List<NotificationRecord>, bool, int)> searchRecords({
    String? keyword,
    int? startTime,
    int? endTime,
    String? appName,
    String? packageName,
    String? deliveryFilter,
    int limit = 200,
    int offset = 0,
  }) async {
    final rows = await DatabaseHelper().searchNotifications(
      keyword: keyword,
      startTime: startTime,
      endTime: endTime,
      appName: appName,
      packageName: packageName,
      deliveryFilter: deliveryFilter,
      limit: limit,
      offset: offset,
    );
    final hasMore = rows.length >= limit;
    final records = rows.map((e) => NotificationRecord.fromMap(e)).toList();
    return (records, hasMore, rows.length);
  }

  Future<void> loadServiceState() async {
    final prefs = await SharedPreferences.getInstance();
    _serviceManuallyStopped = prefs.getBool('service_manually_stopped') ?? true;
    try {
      _serviceRunning =
          await _channel.invokeMethod('isServiceRunning') as bool? ?? false;
    } catch (e) {
      _serviceRunning = false;
    }
    // 推送开关单独读：原生那份状态可以被通知栏/小部件改，而这两处都不往 Dart 推事件
    //（没有 EventChannel），所以"回前台/下拉刷新时重读一次"就是它唯一的跟上时机。
    // ⚠ 读失败留 null，不许退化成 true：那一格要说的是"这台此刻到底发不发"。
    try {
      _pushActive = await _channel.invokeMethod('isPushActive') as bool?;
    } catch (e) {
      _pushActive = null;
    }
  }

  /// 新到一条通知：先进会话副本，再把**落库结果**交回调用方。
  ///
  /// 返回值是原生能否把这条从离线队列里删掉的判据：`false` = 库没写成（被锁/异常），
  /// 原生必须把它留在 HistoryCache 里，下次启动再交一遍 —— 这样"关闭软件再进丢一部分
  /// 转发历史"就不会再发生。旧写法是 fire-and-forget，写没写成原生永远不知道。
  Future<bool> addRecord(Map<String, dynamic> record) async {
    // T147②：原生随广播带来的组 id（只有 delay/merge 两条路有）。这里只记映射，
    // 不往 notifications 表加列 —— 历史页把成员行折叠成一条组行。
    final groupId = '${record['historyGroupId'] ?? ''}'.trim();
    if (groupId.isNotEmpty) {
      unawaited(
        HistoryGroupStore().noteMember(
          groupId: groupId,
          kind: '${record['historyGroupKind'] ?? ''}',
          record: record,
        ),
      );
    }
    final channels = _broadcastRoutedChannels(record) ?? _getActiveChannels();
    record['channels'] = channels;
    // 原生在“根本没发出去”的入库广播里带这句原因（应用过滤 / 黑名单 / 仅记录）。
    // 有它就直接落 intercepted：不能把“规则决定不发”先写成发送中，再赌一发
    // FILTER 回传能赶上入库 —— 赶不上就永远停在发送中。
    final suppressedReason = record['suppressSendReason']?.toString() ?? '';
    record['deliveryStatus'] = _buildInitialDeliveries(
      channels,
      interceptedReason: suppressedReason,
    );
    final notificationRecord = NotificationRecord.fromMap(record);
    // 同一会话里重复投递（广播 + 补库重交）只留一条：内存去重不挡落库，
    // 库里的去重由 [_saveRecordIfNew] 的查库完成。
    if (notificationRecord.id.isNotEmpty &&
        _records.any((r) => r.id == notificationRecord.id)) {
      return _saveRecordIfNew(notificationRecord.toMap());
    }
    // 取消保存上限（P1）：新记录全量保留，不再截断内存列表
    _records.insert(0, notificationRecord);
    return _saveRecordIfNew(notificationRecord.toMap());
  }

  /// 落库前先查一次：同 id 已经存在 ⇒ 视为成功（可以 ack），且**不覆盖**已有的送达状态。
  ///
  /// 交接改成确认制之后，一条记录可能在"库已写入、ack 还没回到原生"的窗口里再交一次；
  /// 此时 `insertNotification` 的 REPLACE 会把 success 洗回 pending —— 那是用一份新快照
  /// 抹掉真实结果。查一次库比事后修状态便宜。
  Future<bool> _saveRecordIfNew(Map<String, dynamic> record) async {
    final id = record['id']?.toString() ?? '';
    try {
      if (id.isNotEmpty &&
          await DatabaseHelper().getNotificationById(id) != null) {
        return true;
      }
      await DatabaseHelper().insertNotification(record);
      _notifyRecordInserted(record);
      return true;
    } catch (e) {
      debugPrint('保存通知记录到 DB 失败: $e');
      return false;
    }
  }

  /// 通知首次成功落库后触发 [onRecordInserted]（实时入库与离线缓存补库共用）。
  ///
  /// 回调是旁路能力（网页归档），它抛错不得影响本地历史入库或离线 ack。
  void _notifyRecordInserted(Map<String, dynamic> record) {
    final callback = onRecordInserted;
    if (callback == null) return;
    try {
      callback(record);
    } catch (e) {
      debugPrint('通知落库回调失败（不影响本地历史）: $e');
    }
  }

  /// 入库瞬间的通道快照：返回**送达键**（`chan:<slug>`），与 [applyDelivery]
  /// 由原生回传算出的键同源。快照里存的是键不是文案——显示名随时可改、随语言变，
  /// 键必须稳定，否则送达结果写进新键而快照里的旧键永远停留「发送中」。
  ///
  /// 「哪些通道算启用」不在这里判 —— 与首页显示的清单同一来源（`collectActiveChannels`），
  /// 否则会出现「首页三条、记录按两条算」。
  List<String> _getActiveChannels() => deliveryKeysOfActiveChannels();

  /// 广播里「本轮真正路由到的通道类型」→ 入库快照的送达键。
  ///
  /// 缺这一格（旧原生、延时/聚合的调度时刻、手动补推）返回 null，沿用
  /// [deliveryKeysOfActiveChannels] 的旧口径；带这一格时**只**给真正会发出去的通道
  /// 建 `pending` —— 主备路由没选中的那条永远等不到回执，预置它只会让历史停在「在途」。
  List<String>? _broadcastRoutedChannels(Map<String, dynamic> record) {
    final raw = record['routedChannels'];
    if (raw is! List) return null;
    final keys = <String>[];
    for (final value in raw) {
      final type = value?.toString().trim() ?? '';
      if (type.isEmpty) continue;
      final key = channelDeliveryKey(type);
      if (!keys.contains(key)) keys.add(key);
    }
    return keys;
  }

  /// 初始送达状态：所有启用通道标记为 pending（发送中）。
  ///
  /// [interceptedReason] 非空 = 这条通知**根本没交给发送器**（应用过滤 / 黑名单 /
  /// 按规则仅记录）。它在入库瞬间就该是终态 `intercepted`，不能先写 pending 再等
  /// 一条可能先于入库到达、也可能永远丢掉的 FILTER 回传 —— 那个时序窗口正是
  /// 「应用过滤的未转发一直显示发送中」的来源。
  Map<String, dynamic> _buildInitialDeliveries(
    List<String> channels, {
    String interceptedReason = '',
  }) {
    final result = <String, dynamic>{};
    for (final c in channels) {
      result[c] = interceptedReason.isEmpty
          ? {'status': 'pending', 'message': ''}
          : {'status': 'intercepted', 'message': interceptedReason};
    }
    return result;
  }

  /// 送达回传 → 新的 `deliveryStatus` 映射（纯函数；内存命中与 DB 兜底两条路径共用）。
  ///
  /// 键由 [channelDeliveryKey] 从 [kotlinType] 推导，**不由调用方传入**：
  /// 历史上键是显示名，两处各写一份字面量就会永不相等（首页曾写 `'自建应用:企微'`）。
  ///
  /// - 拦截伪通道（原生回传 `FILTER` / `SMS`，规范键同为 `blocked`）：通知实际不会
  ///   投递，把该记录**所有**真实通道统一置为 `intercepted` 并带上原因，否则真实通道
  ///   永远停留 pending、历史一直显示"发送中"。
  /// - `MERGE` 是聚合伪通道回传：成员在窗口期内停留 pending，到点按聚合推送的
  ///   **真实结果**批量转终态。必须按传入 `normalized` 映射而**不是写死 success**——
  ///   失败却标成"已合并推送"等于让用户以为已送达而内容已丢（原生侧对应
  ///   `MergePushManager.markMembersDelivered`）。
  /// - 其余为普通通道结果：只更新自己那条键，保留其他通道状态，否则 webhook 的
  ///   结果会误覆盖邮件等通道的真实状态。
  /// - [viaBackup]：本轮是主备路由（T12）降级走备用通道的投递。**一旦标过就不再清掉**
  ///   （粘滞）：一条通知可能先后收到多个结果（失败 → 重放队列补一次成功），
  ///   后到的结果不带轮次上下文，若允许覆盖会把"当时确实走了备用"这段历史抹掉。
  ///   会清掉标记的只有手动补推那种**整表重建**（`_buildInitialDeliveries`）—— 那是新的一轮。
  /// - [attempts] / [elapsedMs]（T220）：原生这一发**实际试了几次、共花了多少毫秒**。回传 0
  ///   表示「这条链没报」（短信/邮件那几条链的重试口径不同），与 [httpCode] 同一条粘滞规则：
  ///   0 时保留上一次的值 —— 别让一条后来不带取证的结果把失败证据擦掉。
  /// ⚠ 这两个读数只写在**单通道**分支上：伪通道（`FILTER` / `SMS` / `MERGE`）那一发是聚合
  ///   投递，把它试了几次记到成员通道名下等于给每个通道编一个它没做过的事实。
  /// - [onlyIfUnsettled]：这一发是**「原生队列把它丢了」的条件回传**（B6：重试队列的
  ///   `purge` / `applyCap`，状态词 `DROPPED`）。丢掉 ≠ 该记录该变失败 —— 手动补推成功的
  ///   记录其队列条目可能还在队列里（补推不清队列），无条件覆盖会把一条**已经送达**的格子
  ///   改回失败，那比停在 `queued` 等 30 分钟清扫更坏。所以这一发**只在那一格仍未终态时
  ///   才写**（判据 [deliveryCellStillUnsettled]）；已是终态 ⇒ **原样返回传入的那个实例**，
  ///   调用方据 `identical` 认「这一次什么都不该写」，连送达日志也不落。
  static Map<String, dynamic> applyDelivery({
    required String kotlinType,
    required Map<String, dynamic> existing,
    required String normalized,
    required String message,
    bool viaBackup = false,
    int httpCode = 0,
    int attempts = 0,
    int elapsedMs = 0,
    bool onlyIfUnsettled = false,
  }) {
    final key = channelDeliveryKey(kotlinType);
    final slug = channelKey(kotlinType);
    if (slug == kBlockedChannelKey) {
      return _fanOutToAllChannels(
        existing,
        key,
        'intercepted',
        message,
        viaBackup,
        httpCode,
        onlyIfUnsettled,
      );
    }
    if (slug == kMergedChannelKey) {
      return _fanOutToAllChannels(
        existing,
        key,
        normalized,
        message,
        viaBackup,
        httpCode,
        onlyIfUnsettled,
      );
    }
    if (onlyIfUnsettled && !deliveryCellStillUnsettled(existing[key])) {
      return existing;
    }
    // 对端回执终态（delivered / displayed）是粘滞的：同一条通知可能同时推了
    // 端点 webhook 与设备档，202 的 queued、重放结果或后台转发的 queued 可能晚于
    // 回执到达。弱状态不许把「对方已取走/已展示」改回「待目标设备上线」。
    final current = existing[key];
    if (current is Map) {
      final currentStatus = current['status']?.toString() ?? '';
      if (isPeerConcludedStatus(currentStatus)) {
        final currentRank = peerReceiptRank[currentStatus] ?? 0;
        final nextRank = peerReceiptRank[normalized] ?? 0;
        if (nextRank <= currentRank) return existing;
      }
    }
    final updated = Map<String, dynamic>.from(existing);
    updated[key] = _entry(
      normalized,
      message,
      existing[key],
      viaBackup,
      httpCode,
      attempts,
      elapsedMs,
    );
    return updated;
  }

  /// 这一格是不是**仍未终态**（B6 条件回传的唯一判据）。
  ///
  /// 认 [unsettledStatuses]（`pending` / `queued`）两档，但 **202 已受理的 `queued` 不算**：
  /// 它已经是终态（判据见 [deliveryCellIsAcceptedOnly]），再被「队列把它丢了」改写成失败，
  /// 会把一条已经被服务端收下的通知写进「没发出去的」，还会让重推资格把它算成可以再发一次。
  ///
  /// **没有这一格**（null / 不是 Map）算仍未终态：这一发本来就是来给它定终态的，
  /// 判成「已终态」等于让这一格永远停在「发送中」。
  static bool deliveryCellStillUnsettled(Object? info) {
    if (info is! Map) return true;
    final status = info['status']?.toString() ?? '';
    if (!unsettledStatuses.contains(status)) return false;
    return !deliveryCellIsAcceptedOnly(info);
  }

  /// 单个通道的送达条目：`{status, message}`（+ 粘滞的 `viaBackup` / `httpCode` /
  /// `attempts` / `elapsedMs`）。
  ///
  /// `viaBackup` 只在为真时写入、且优先保留旧值：键少一个，历史 JSON 就小一点，
  /// 也不必为「绝大多数通知没降级」这件事在每行里存一个 false。
  /// `httpCode` 同理：回传 0 时保留上一次的值，别让一条后续状态把失败证据擦掉。
  /// `attempts` / `elapsedMs` 与 `httpCode` 同一条规则（T220）：0 即「这一发没报」，留着旧值。
  static Map<String, dynamic> _entry(
    String status,
    String message,
    Object? previous,
    bool viaBackup,
    int httpCode, [
    int attempts = 0,
    int elapsedMs = 0,
  ]) {
    final before = previous is Map ? previous : const {};
    final marked = viaBackup || before['viaBackup'] == true;
    final code = httpCode > 0
        ? httpCode
        : (before['httpCode'] as num?)?.toInt() ?? 0;
    final tried = attempts > 0
        ? attempts
        : (before['attempts'] as num?)?.toInt() ?? 0;
    final spent = elapsedMs > 0
        ? elapsedMs
        : (before['elapsedMs'] as num?)?.toInt() ?? 0;
    return <String, dynamic>{
      'status': status,
      'message': message,
      if (marked) 'viaBackup': true,
      if (code > 0) 'httpCode': code,
      if (tried > 0) 'attempts': tried,
      if (spent > 0) 'elapsedMs': spent,
    };
  }

  /// 伪通道回传的展开：已有通道全部置同一终态；无已有通道时以 [key] 建一条占位。
  ///
  /// [onlyIfUnsettled]（B6 条件回传）时逐格判：已是终态的那一格**原样保留**，全部已是
  /// 终态 ⇒ 原样返回传入的实例（调用方据此不写库、不落送达日志）。
  static Map<String, dynamic> _fanOutToAllChannels(
    Map<String, dynamic> existing,
    String key,
    String status,
    String message,
    bool viaBackup,
    int httpCode, [
    bool onlyIfUnsettled = false,
  ]) {
    if (existing.isEmpty) {
      return <String, dynamic>{
        key: _entry(status, message, null, viaBackup, httpCode),
      };
    }
    if (onlyIfUnsettled &&
        existing.values.every((v) => !deliveryCellStillUnsettled(v))) {
      return existing;
    }
    return <String, dynamic>{
      for (final k in existing.keys)
        k: onlyIfUnsettled && !deliveryCellStillUnsettled(existing[k])
            ? existing[k]
            : _entry(status, message, existing[k], viaBackup, httpCode),
    };
  }

  /// 更新单条记录的送达状态（Kotlin 端 onDeliveryResult 回传），
  /// 真正尝试过的结果写入 webhook_delivery_log 送达日志；黑名单/应用过滤/仅记录等
  /// 拦截回传（`FILTER`/`SMS` 伪通道）、暂停、主备未路由/备份未启用都不落日志，
  /// 它们不是通道失败。
  ///
  /// [viaBackup]：原生本轮主备路由（T12）降级走了备用通道，标在该通道的送达条目上。
  /// [attempts] / [elapsedMs]（T220）：原生这一发试了几次、花了多久；0 = 该链路没报。
  Future<void> updateDelivery(
    String notificationId,
    String kotlinType,
    String status,
    String message, {
    int httpCode = 0,
    String channelUrl = '',
    String channelId = '',
    bool viaBackup = false,
    int attempts = 0,
    int elapsedMs = 0,
  }) async {
    if (notificationId.isEmpty) return;
    final idx = _records.indexWhere((r) => r.id == notificationId);
    // N9-诊断：idx<0 时此前静默跳过（只写送达日志、不更新状态）——
    // 合并成员卡「发送中」这类问题因此不可观测。此处记录被跳过的 id 供排查。
    // SUCCESS → 成功；QUEUED（已入本机待发队列）→ queued；
    // PAUSED（用户暂停推送，未实际发送）→ paused；其余 → failed
    //
    // B6：原生重试队列把这一条**丢掉**（purge 超预算/超期、applyCap 挤出）时回传 `DROPPED`。
    // 它落到 `failed`，但走**条件回传** —— 那一格若已终态（典型：用户手动补推成功，
    // 而补推不清队列）就什么都不写。理由见 [applyDelivery] 的 [onlyIfUnsettled]。
    final onlyIfUnsettled = status == 'DROPPED';
    final normalized = switch (status) {
      'SUCCESS' => 'success',
      'QUEUED' => 'queued',
      'PAUSED' => 'paused',
      // 幻念端点 202 之后由原生 FnthinkReceiptPoller 查 /status 得到的终态。
      // 与发送层的 SUCCESS 分开：这两档说的是「对端已经取走/显示」，不是「本机交出去了」。
      'DELIVERED' => peerDeliveredStatus,
      'DISPLAYED' => peerDisplayedStatus,
      'DROPPED' => 'failed',
      // 主备路由未选中这个通道：原生给的真实终态（避免快照里的 pending 永远「发送中」）。
      'BACKUP_DISABLED' => backupDisabledStatus,
      'NOT_ROUTED' => notRoutedStatus,
      _ => 'failed',
    };
    // 送达键：deliveryStatus 的键与 webhook_delivery_log.tag 共用同一串，
    // 同一通道在历史页与送达健康统计里才是同一个身份。
    final deliveryKey = channelDeliveryKey(kotlinType);
    // B6：条件回传判定「这一格已是终态」时 [applyDelivery] 原样返回传入的实例 ——
    // 这时**什么都不该写**：送达格不动，送达日志也不落（落一条 failed 等于替一条
    // 已经送达的记录记一次失败）。
    var skipped = false;
    if (idx >= 0) {
      final before = _records[idx].deliveryStatus;
      final updated = applyDelivery(
        kotlinType: kotlinType,
        existing: before,
        normalized: normalized,
        message: message,
        viaBackup: viaBackup,
        httpCode: httpCode,
        attempts: attempts,
        elapsedMs: elapsedMs,
        onlyIfUnsettled: onlyIfUnsettled,
      );
      if (identical(updated, before)) {
        skipped = true;
      } else {
        final newRecord = _records[idx].copyWith(deliveryStatus: updated);
        _records[idx] = newRecord;
        try {
          await DatabaseHelper().updateNotificationDelivery(
            newRecord.id,
            updated,
          );
        } catch (e) {
          // DB 持久化失败不影响内存送达状态显示
          debugPrint('更新送达状态到 DB 失败: $e');
        }
      }
    } else {
      // N9-兜底：内存未命中（分页未加载 / 内存裁剪 / 时序竞态）不等于记录不存在——
      // 合并成员在入组前已写历史（DB 必有该行）。直接按 id 从 DB 读取、合并
      // 通道终态写回，修复「合并成员卡发送中」且跨重启不自愈的问题。
      try {
        final row = await DatabaseHelper().getNotificationById(notificationId);
        if (row != null) {
          final rec = NotificationRecord.fromMap(row);
          // 与内存命中分支共用同一份纯函数裁决（历史上这里是逐分支手抄的第二份，
          // 只靠注释维系同步 —— 改一处忘另一处即静默分叉）。
          final before = rec.deliveryStatus;
          final updated = applyDelivery(
            kotlinType: kotlinType,
            existing: before,
            normalized: normalized,
            message: message,
            viaBackup: viaBackup,
            httpCode: httpCode,
            attempts: attempts,
            elapsedMs: elapsedMs,
            onlyIfUnsettled: onlyIfUnsettled,
          );
          if (identical(updated, before)) {
            skipped = true;
          } else {
            await DatabaseHelper().updateNotificationDelivery(
              notificationId,
              updated,
            );
            debugPrint(
              '[updateDelivery] 兜底更新 DB 记录 id=$notificationId → $normalized',
            );
          }
        }
      } catch (e) {
        debugPrint('送达状态 DB 兜底更新失败: $e');
      }
    }
    if (skipped) {
      debugPrint(
        '[updateDelivery] 条件回传跳过（该格已终态）id=$notificationId type=$kotlinType',
      );
      return;
    }
    // 送达日志只记真正交给通道试过的结果：黑名单/应用过滤/按规则仅记录（FILTER/SMS
    // 伪通道）、暂停、主备未路由/备份未启用都没实际发送，不落日志；否则会被健康统计
    // 与失败计数误当成一次通道失败（用户 2026-12-19：限制规则导致的未发送不算通道失败）。
    final blockedPseudo = channelKey(kotlinType) == kBlockedChannelKey;
    final nonAttempted =
        blockedPseudo ||
        normalized == 'intercepted' ||
        normalized == 'paused' ||
        routingSkippedStatuses.contains(normalized);
    if (!nonAttempted) {
      try {
        await DatabaseHelper().insertDeliveryLog(
          channelUrl: channelUrl,
          channelId: channelId,
          notificationId: notificationId,
          tag: deliveryKey,
          status: normalized,
          httpCode: httpCode,
          message: message,
        );
      } catch (e) {
        debugPrint('写入送达日志失败: $e');
      }
    }
  }

  /// 本机自己造一条信息并立刻送进推送链（T18「推送设备信息」）。
  ///
  /// 顺序必须是**先建记录、再补推**：`pushRecordNow` 只把送达状态重置成 pending 并通知
  /// 原生，它假定这条记录已经在历史里 —— 没有记录，原生回传的送达结果就没有落点，
  /// 历史里会留下一条永远不更新的记录（或干脆什么都看不到）。
  ///
  /// 这里**不选通道**：走哪些通道、主备怎么切，只有原生 `dispatchToChannels` 那一份判据
  /// （T12 的结论）。Dart 再算一遍就会漂出第二套路由。
  Future<NotificationRecord> pushSynthesizedRecord({
    required String title,
    required String content,
    required String deviceName,
  }) async {
    final now = DateTime.now();
    final record = NotificationRecord(
      id: 'devinfo_${now.microsecondsSinceEpoch}',
      title: title,
      content: content,
      subText: '',
      packageName: '',
      appName: title,
      type: 'normal',
      postTime: now.millisecondsSinceEpoch,
      time:
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      deviceName: deviceName,
    );
    await addRecord(record.toMap());
    // addRecord 会在插入时补上 channels / deliveryStatus 两份快照，取列表里那条推出去的
    // 才是与历史页同一条（自己新造的那份这两项还是空的）。
    final stored = _records.first;
    await pushRecordNow(stored);
    return stored;
  }

  /// 手动"现在推送"：把该记录状态重置为发送中，并通知原生立即补推。
  /// 用于历史记录中"用户暂停推送"状态下未实际发送的消息。
  ///
  /// ⚠ [onlyDeliveryKeys] 决定**这一发的范围**（T133 片4），三档各有各的读者：
  /// - `null` = 全部启用通道整表重建（`_buildInitialDeliveries`）。给"欠的就是全部通道各一发"那
  ///   两条用（[pushSynthesizedRecord] 刚落库就要发出去；[repushRecord] 的"这条整条没送达记录"
  ///   那一档）：它们没有"哪一族失败了"可言。
  /// - 非空 = 只把列出来的那几位置为待发，**其余通道的送达状态原样保留**，原生同范围扇出。
  ///   给历史记录的「重推」用（[repushRecord]）：一条只有钉钉失败、邮件成功的通知，点一下
  ///   不该把邮件再发一遍 —— 收件端多出的是重复消息，不是补发。
  /// - 空集合 = **什么都不做并直接返回**。空集不能当"不限定"：那样"这一条没有可再发的通道"
  ///   会变成"把全部通道重发一遍"，正是本片要修的行为（原生侧 [RepushScope] 同口径）。
  ///
  /// 为什么窄口径不整表重建：`_buildInitialDeliveries` 会把**所有**启用通道抹成 pending，
  /// 而原生这一轮并不发给不在范围里的那些 —— 已经送达的那几族就被抹成"发送中"且永远停在
  /// 那里（没有回执会来覆盖它）。窄口径必须只改要重发的那几格。
  Future<void> pushRecordNow(
    NotificationRecord record, {
    List<String>? onlyDeliveryKeys,
  }) async {
    if (onlyDeliveryKeys != null && onlyDeliveryKeys.isEmpty) return;
    final idx = _records.indexWhere((r) => r.id == record.id);
    // F2 修复：记录不在内存列表（典型场景：全量历史搜索打开的旧记录、
    // 或内存已裁剪）时，此前会 `return` 静默不补推。现改为不依赖内存列表：
    // 直接将送达状态重置为 pending 落库 + 调原生补推。
    final source = idx >= 0 ? _records[idx] : record;
    final updated = onlyDeliveryKeys == null
        ? _buildInitialDeliveries(_getActiveChannels())
        : _mergePendingOnly(source.deliveryStatus, onlyDeliveryKeys);
    final target = source.copyWith(deliveryStatus: updated);
    if (idx >= 0) _records[idx] = target;
    try {
      await DatabaseHelper().updateNotificationDelivery(
        target.id,
        target.deliveryStatus,
      );
    } catch (e) {
      debugPrint('更新送达状态到 DB 失败: $e');
    }
    try {
      await _channel.invokeMethod('pushRecordNow', {
        'record': target.toMap(),
        // 跨语言传的是 **slug**（`chan:dingtalk` → `dingtalk`），不是送达键本身：
        // 原生侧的族标识就是那一段（`ChannelSpec.slug`），键前缀是 Dart 的存储形状，
        // 把它递过去等于让原生去拆别人的前缀。
        if (onlyDeliveryKeys != null)
          'onlySlugs': onlyDeliveryKeys.map(channelKey).toList(),
      });
    } catch (e) {
      debugPrint('调用原生 pushRecordNow 失败: $e');
    }
  }

  /// 历史行那一枚出口的实际一发（T133 片4 定范围、片9 给每一行都开口）。
  ///
  /// 范围与文案**同源**：都出自 `repush_eligibility.dart` 的 [repushScopeKeys]（内部按
  /// [repushIntentOf] 分三档）—— 页面只负责把这一枚钮画出来，它不重算"该发哪几族"。
  ///
  /// ⚠ 再与**当前启用通道**取交集：判据看的是这条记录历史上的那一格，而原生只会给现在配置着的
  ///   通道回执。把"已经删掉的钉钉"放进范围，表现就是那一格被抹成 pending 后永远停在那里
  ///   （没有人会回执它）—— 那比留着"失败"更误导人。交集为空时 [pushRecordNow] 什么都不做。
  Future<void> repushRecord(NotificationRecord record) async {
    final keys = repushScopeKeys(record.deliveryStatus);
    if (keys == null) {
      // 「这条整条没送达记录」那一档：它欠的是当前启用通道各一发，正是"不限定"。
      await pushRecordNow(record);
      return;
    }
    // 空集合 = 谁都不发（不能读成"不限定"，那会把全部通道重发一遍）。
    if (keys.isEmpty) return;
    final active = _getActiveChannels();
    await pushRecordNow(
      record,
      onlyDeliveryKeys: keys.where(active.contains).toList(),
    );
  }

  /// 逐格那一枚「重推此通道」的**可用性**（T154 片3，唯一作者）。
  ///
  /// ⚠ 判据是**这一族现在还配着没有**，不是那一格的状态 —— 状态那一半在这里
  /// **刻意不设限**：子页是「用户当场对着这一格做一次决定」那一层，而行内那一枚
  /// （[RepushIntent.again]）本来就含 `success` 与 `intercepted`。逐格比行内更严的话，
  /// 界面上会出现「我能一次重推全部，却不能只重推其中一条」——
  /// 那是本片要修的那条形状的**反方向**，与本片同一句话的两半。
  ///
  /// ⚠ 为什么不设限的那一半**仍必须先答「还在不在」**：[_mergePendingOnly] 会把那一格写成
  /// `pending`，而原生只对**配着的**通道扇出（`routeChannels` 里逐族 `inScope(...)`）
  /// ⇒ 给一枚按了不动的钮，恰好会造出「那一格永远停在发送中」——
  /// T150 片1 修的正是这一族，本片不许把它从另一个方向再装回来。
  bool canRepushChannelIndividually(String channel) {
    return _getActiveChannels().contains(channel);
  }

  /// 逐格／逐子页「全部重推」那一发的落口（T154 片3）：范围就是 [channels] 那几格，一格不多。
  ///
  /// ⚠ 与 [repushRecord] 的差别只有「范围从哪来」：那边由 [RepushIntent] 算出来，
  ///   这边由用户指着的那几格给定。交集与空集那两句判据**不重写一遍**——
  ///   仍走 [pushRecordNow]（空集 = 谁都不发，与「不限定」是两件事）。
  /// ⚠ 与行内那一枚共用这一发：批量那一圈同样是反复调它、每次给一格。
  Future<void> repushChannels(
    NotificationRecord record,
    List<String> channels,
  ) async {
    final keys = channels.where(canRepushChannelIndividually).toList();
    if (keys.isEmpty) return;
    await pushRecordNow(record, onlyDeliveryKeys: keys);
  }

  /// 窄口径合并：只把 [keys] 那几位置为待发，其余条目原样保留。
  ///
  /// 这几位上一轮的 `viaBackup` 标记会被**清掉**：那是"上一轮走了备用"的陈述，
  /// 而这一轮正要重发它们（见 [applyDelivery] 头注释里"只有整表重建才清标记"那一句 ——
  /// 窄口径重建的正是这几位，所以同等适用）。不在范围里的通道保留原标记，不受影响。
  static Map<String, dynamic> _mergePendingOnly(
    Map<String, dynamic> existing,
    List<String> keys,
  ) {
    final updated = Map<String, dynamic>.from(existing);
    for (final key in keys) {
      updated[key] = _entry('pending', '', null, false, 0);
    }
    return updated;
  }

  /// 统一统计：总数（DB），三处统计共用同一数据源
  Future<int> getTotalCount() async {
    try {
      return await DatabaseHelper().getNotificationCount();
    } catch (e) {
      debugPrint('获取总记录数失败: $e');
      return _records.length;
    }
  }

  /// 统一统计：今日数（DB，本地时区），三处统计共用同一数据源
  Future<int> getTodayCount() async {
    try {
      return await DatabaseHelper().getTodayCount();
    } catch (e) {
      debugPrint('获取今日记录数失败: $e');
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      return _records.where((r) => r.time.startsWith(today)).length;
    }
  }

  Future<void> clearRecords() async {
    try {
      await _channel.invokeMethod('clearNotificationRecords');
    } catch (e) {
      // ignore
    }

    await DatabaseHelper().clearAllNotifications();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('notification_records');
    _records.clear();
  }

  /// 构建导出 JSON 字符串。
  /// 全量数据直读 DB（不受内存 500 条上限约束）；DB 不可用时回退内存记录。
  /// 与旧 exportRecords 双轨实现已合并为本方法，字段统一为 recordCount。
  Future<String> buildExportJson(
    String deviceName,
    String deviceModel,
    String manufacturer,
  ) async {
    List<Map<String, dynamic>> records;
    try {
      records = (await DatabaseHelper().getAllNotifications())
          .map((e) => NotificationRecord.fromMap(e).toMap())
          .toList();
    } catch (e) {
      debugPrint('导出读取 DB 失败，回退内存记录: $e');
      records = _records.map((r) => r.toMap()).toList();
    }
    final data = {
      '_warning': '此文件包含设备通知记录，请妥善保管。',
      'exportTime': DateTime.now().toIso8601String(),
      'deviceName': deviceName,
      'deviceModel': deviceModel,
      'manufacturer': manufacturer,
      'recordCount': records.length,
      'records': records,
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<List<Map<String, dynamic>>> getStats() async {
    return await DatabaseHelper().getNotificationStats();
  }

  Future<List<Map<String, dynamic>>> getDailyStats(int days) async {
    return await DatabaseHelper().getDailyStats(days);
  }

  /// 送达健康：通道成功率 / 失败原因 TOP / 高峰时段（webhook_delivery_log + notifications 聚合）
  /// 通道健康统计只认真正尝试过的结果：限制规则导致的未发送（被拦截/暂停/主备未路由）
  /// 与排队中都不计入成功率或失败原因。
  Future<List<Map<String, dynamic>>> getChannelSuccessRates({int days = 7}) =>
      DatabaseHelper().getChannelSuccessRates(days: days);

  Future<List<Map<String, dynamic>>> getTopFailureReasons({int days = 7}) =>
      DatabaseHelper().getTopFailureReasons(days: days);

  Future<List<Map<String, dynamic>>> getHourlyDistribution({int days = 7}) =>
      DatabaseHelper().getHourlyDistribution(days: days);

  Future<int> getCount({String? type}) async {
    return await DatabaseHelper().getNotificationCount(type: type);
  }

  Future<bool> startService() async {
    try {
      await _channel.invokeMethod('startNotificationListener');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('service_manually_stopped', false);
      _serviceRunning = true;
      _serviceManuallyStopped = false;
      return true;
    } catch (e) {
      debugPrint('启动服务失败: $e');
      return false;
    }
  }

  // ========== 每日自动归档 ==========
  // 使用 WorkManager 替代 Timer.periodic，支持 Doze 模式唤醒
  // 幂等保护：SharedPreferences 中记录 lastArchiveDate，防止重复归档

  void startDailyExport() {
    Workmanager().registerPeriodicTask(
      kArchiveTaskName,
      kArchiveTaskName,
      frequency: const Duration(hours: 1),
      constraints: Constraints(networkType: NetworkType.notRequired),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      initialDelay: const Duration(minutes: 1),
    );
    debugPrint('[Archive] WorkManager 任务已注册');
    // 前台兜底：App 启动后立即检查并执行一次归档
    performArchiveOnBoot();
  }

  void dispose() {
    Workmanager().cancelByUniqueName(kArchiveTaskName);
  }

  // ========== 多种清除方式 ==========

  /// 清除今日通知（T133 量级① 改 DB 驱动）：镜像退役后"今天有哪些"只有 DB 说得准，
  /// 内存里那几条只是会话工作副本。判据与 [DatabaseHelper.deleteTodayNotifications]
  /// 同一条（post_time 本地半开区间，与 getTodayCount 一致）—— 会话副本的修剪也用
  /// 同一判据，不认 `time` 那个显示串（两者不一致时以 post_time 为准）。
  Future<int> clearToday() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final end = DateTime(
      now.year,
      now.month,
      now.day + 1,
    ).millisecondsSinceEpoch;
    final deleted = await DatabaseHelper().deleteTodayNotifications();
    _records.removeWhere((r) => r.postTime >= start && r.postTime < end);
    return deleted;
  }

  /// 清除指定日期段内的通知（DB 驱动，含头含尾，与原内存判据同口径）。
  Future<int> clearDateRange(DateTime start, DateTime end) async {
    final deleted = await DatabaseHelper().deleteNotificationsInRange(
      start.millisecondsSinceEpoch,
      end.millisecondsSinceEpoch,
    );
    final startMs = start.millisecondsSinceEpoch;
    final endMs = end.millisecondsSinceEpoch;
    _records.removeWhere((r) => r.postTime >= startMs && r.postTime <= endMs);
    return deleted;
  }

  /// 清除最近 N 条通知（DB 驱动）："最新的 N 条"由 SQL 按 post_time DESC 定，
  /// 不再是"内存列表头 N 个"—— 镜像退役后内存里未必有最新的那几条之外的东西。
  Future<int> clearLastN(int n) async {
    if (n <= 0) return 0;
    final deleted = await DatabaseHelper().deleteNewestNotifications(n);
    // 同步修剪会话副本：按同一条"最新在前"的排序截掉头 N 个（只多不少地近似 ——
    // 副本里的条目本就是本会话新落的，DB 那边删谁这里跟着删谁，不一致处以 DB 为准）。
    if (_records.isNotEmpty) {
      final sorted = List.of(_records)
        ..sort((a, b) => b.postTime.compareTo(a.postTime));
      final doomed = sorted.take(n).map((r) => r.id).toSet();
      _records.removeWhere((r) => doomed.contains(r.id));
    }
    return deleted;
  }

  /// 删除单条通知记录。
  Future<void> deleteRecord(String id) async {
    await DatabaseHelper().deleteNotification(id);
    _records.removeWhere((r) => r.id == id);
  }

  /// 批量按 id 删除通知记录。返回实际删除的行数。
  Future<int> deleteRecords(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final deleted = await DatabaseHelper().deleteNotificationsMany(ids);
    final doomed = ids.toSet();
    _records.removeWhere((r) => doomed.contains(r.id));
    return deleted;
  }

  Future<bool> stopService() async {
    try {
      await _channel.invokeMethod('stopNotificationListener');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('service_manually_stopped', true);
      _serviceRunning = false;
      _serviceManuallyStopped = true;
      return true;
    } catch (e) {
      debugPrint('停止服务失败: $e');
      return false;
    }
  }

  /// 恢复推送（首页那颗圈在"监听开着、推送暂停"那一态下的那一下点击）。
  ///
  /// ⚠ 这里**不**碰 `service_manually_stopped`，也不调 start/stopNotificationListener：
  ///   那一发点的是"把发送打开"，监听此刻本来就开着。把它做成"重启监听"就是替用户
  ///   多做了一件他没要的事（还会打断正在跑的那一轮）。
  /// ⚠ 状态取原生回的那一份，不本地假定 true：那一发之后界面说的必须是"现在真的恢复了"。
  Future<bool> resumePush() async {
    try {
      final active = await _channel.invokeMethod('resumePush') as bool?;
      _pushActive = active;
      return active ?? false;
    } catch (e) {
      debugPrint('恢复推送失败: $e');
      return false;
    }
  }
}
