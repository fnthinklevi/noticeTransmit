import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../models/delivery_status.dart';
import 'channel_display.dart';

/// `messageId → 本地通知记录 id` 的映射（T154 片1 的端到端回执）。
///
/// 为什么需要它：转发那一路只把 `messageId` 交给服务端，而本机历史那一格挂在
/// **通知记录 id** 上。服务端把「对端取走了」的回执按 `messageId` 交回来
/// （`/poll` 的 `receipts`），没有这枚映射就对不上本地那一行。
///
/// 存储走 Dart SharedPreferences（不新增 DB 列）：
///  - 后台转发 isolate 写、收货 isolate 读 ⇒ 读之前 `reload()`（跨 isolate 的
///    SharedPreferences 各有一份缓存，不 reload 会永远读不到对方刚写的那一条）；
///  - 上限 500 条，最旧的先丢：一条消息的回执正常几轮内就到；没到的（对端一直不上线、
///    或本机没开接收循环）也不该让 prefs 无界增长。
///
/// ## 为什么是**两本账**（R30）
/// 原来只有 [prefsKey] 一本：`link` 往里加、`forgetRecordId` 从里删，而两者都是
/// 「`reload()` → 读整表 → 改 → 写整表」。转发 isolate 与收货 isolate 并发时这就是
/// 经典的 lost update：实测「转发那一路 `link(m_new)` 与收货那一路
/// `forgetRecordId(m_old)` 同时飞」⇒ **后写的那本整表把对方那一笔抹掉**，
/// `m_new` 的映射凭空消失。而服务端 `receiptsForSender` 只给一次回执
/// （`receiptSentAt` 在响应写出**之前**就落盘），所以那条映射丢了之后，那条消息的
/// 送达格**永久**停在 `queued`，而对面早已收下 —— 与 P1-4 治的「状态幽灵」同一个
/// 后果，成因不同（P1-4 是 DB 写失败，这里是并发覆盖）。
///
/// `reload()` 只**缩小**窗口，消不掉它。真正消掉的办法是让两本账各有一个作者：
///  - [prefsKey] 只有 [link] 写（转发 isolate 串行）；
///  - [settledKey] 只有 [forgetRecordId] 写（收货侧串行）；
///  - [peekRecordId] 读两本，按时刻判「这条映射是不是已经被后来那次结清盖掉了」。
///
/// **零迁移**：旧设备上只有 [prefsKey]，`_readSettled` 返回空表 ⇒ 行为与现在完全一致。
class FnthinkDeliveryLinkStore {
  FnthinkDeliveryLinkStore({
    Future<SharedPreferences> Function()? prefs,
    int Function()? nowMs,
  }) : _prefs = prefs ?? SharedPreferences.getInstance,
       _nowMs = nowMs ?? _systemNowMs;

  /// 映射本体。**只有 [link] 写它**（R30）。
  static const String prefsKey = 'fnthink.delivery.links.v1';

  /// 已结清的 `messageId` 名单。**只有 [forgetRecordId] 写它**（R30）。
  ///
  /// 丢了最旧的几条无害：那条映射复活后 `applyFnthinkReceiptToDelivery` 会判成
  /// 「已经是那个状态」返回 null，再被 forget 一次 —— 幂等的那一半。
  static const String settledKey = 'fnthink.delivery.settled.v1';

  static const int maxLinks = 500;

  final Future<SharedPreferences> Function() _prefs;

  /// 注入点只为用例（`FnthinkPersistRetryQueue` 同款）：两本账的先后是**毫秒**时刻判的，
  /// 真跑墙钟时「同一条重新 link 再结清」那一条守卫会时绿时红。
  final int Function() _nowMs;

  static int _systemNowMs() => DateTime.now().millisecondsSinceEpoch;

  Future<void> link({
    required String messageId,
    required String recordId,
  }) async {
    if (messageId.isEmpty || recordId.isEmpty) return;
    try {
      final prefs = await _prefs();
      // 另一个 isolate 可能刚写过；先 reload 再读改写，别把它的映射覆盖掉。
      await prefs.reload();
      final links = _read(prefs);
      links.removeWhere((e) => e.messageId == messageId);
      links.add(_Link(messageId: messageId, recordId: recordId, at: _nowMs()));
      if (links.length > maxLinks) {
        links.removeRange(0, links.length - maxLinks);
      }
      await prefs.setString(
        prefsKey,
        jsonEncode([for (final e in links) e.toJson()]),
      );
    } catch (e) {
      debugPrint('[fnthink] 送达映射写入失败（端到端那一格暂缺）: $e');
    }
  }

  /// 取走并删除这一条映射。null = 没有映射（手动发的/旧版本发的/已被取走）。
  ///
  /// ⚠ P1-4 之后**生产代码不再走它**：它先消耗再交给调用方，而调用方接下来那一步
  /// （写 DB）会失败 —— DB 写失败时映射已经没了，那条回执就再也改不动历史那一行
  /// （审计叫"状态幽灵"）。生产走 [peekRecordId] + 写成功后再 [forgetRecordId]。
  /// 这里保留是因为它表达的"一次消耗"语义本身没有错，只是不该由回执那条路用。
  ///
  /// R30：实现改成 [peekRecordId] + [forgetRecordId] 两步 —— 「读」与「结清」各写各的
  /// 账，不再碰 [prefsKey] 那一本。
  Future<String?> takeRecordId(String messageId) async {
    final recordId = await peekRecordId(messageId);
    if (recordId == null) return null;
    await forgetRecordId(messageId);
    return recordId;
  }

  /// **读**这一条映射但**不删**它（P1-4）。
  ///
  /// 与 [takeRecordId] 的差别只有一处：调用方拿到 recordId 之后还要落一次 DB，
  /// 那一步可能失败。先删再写的话，写失败时这一条回执就永远对不上历史那一行了。
  /// 现在只在**DB 写成功之后**才 [forgetRecordId]。
  ///
  /// 重复回执不会因此重复改历史：`applyFnthinkReceiptToDelivery` 对"已经是那个状态"
  /// 返回 null（不降级、不重写），所以留着映射是安全的。
  ///
  /// R30：判据是**两本账的时刻**——[settledKey] 里那条的 `at` **不早于**映射那条的
  /// `at` 才算已结清。反过来（重新 link 过同一条）映射复活，语义与旧实现一致。
  Future<String?> peekRecordId(String messageId) async {
    if (messageId.isEmpty) return null;
    try {
      final prefs = await _prefs();
      await prefs.reload();
      final links = _read(prefs);
      final at = links.indexWhere((e) => e.messageId == messageId);
      if (at < 0) return null;
      final link = links[at];
      final settledAt = _readSettled(prefs)[messageId];
      if (settledAt != null && settledAt >= link.at) return null;
      return link.recordId.isEmpty ? null : link.recordId;
    } catch (e) {
      debugPrint('[fnthink] 送达映射读取失败（按没有映射处理）: $e');
      return null;
    }
  }

  /// 结清这一条映射（P1-4：只在**历史那一行真的写成功之后**调）。
  ///
  /// R30：它**不再改 [prefsKey]**，只往 [settledKey] 里记一笔 —— 与 [link] 分账，
  /// 所以转发 isolate 的 `link` 与收货 isolate 的 `forget` 并发时谁也抹不掉谁。
  ///
  /// 结清不掉不算错：最坏后果是同一条回执下次再被读一次，而那时
  /// `applyFnthinkReceiptToDelivery` 会判成"已经是那个状态"返回 null。
  ///
  /// ⚠ **结清时刻必须每次都重写**，不许「已经结清过就短路」：同一条 `messageId`
  /// 重新 link 过之后（`at` 变新），旧的结清时刻比它早 ⇒ [peekRecordId] 会判成
  /// 「映射复活」而那一格其实已经结清过了。第一版就是短路写成这样，红在
  /// 「那一格已经是终态 ⇒ 映射也清掉」。
  Future<void> forgetRecordId(String messageId) async {
    if (messageId.isEmpty) return;
    try {
      final prefs = await _prefs();
      await prefs.reload();
      final settled = _readSettled(prefs);
      settled[messageId] = _nowMs();
      final rows = <_Settled>[
        for (final entry in settled.entries)
          _Settled(messageId: entry.key, at: entry.value),
      ]..sort((a, b) => a.at - b.at);
      if (rows.length > maxLinks) rows.removeRange(0, rows.length - maxLinks);
      await prefs.setString(
        settledKey,
        jsonEncode([for (final e in rows) e.toJson()]),
      );
    } catch (e) {
      debugPrint('[fnthink] 送达映射清理失败（下次那条回执还会被读一次，无害）: $e');
    }
  }

  List<_Link> _read(SharedPreferences prefs) {
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return <_Link>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <_Link>[];
      final out = <_Link>[];
      for (final item in decoded) {
        final link = _Link.fromJson(item);
        if (link != null) out.add(link);
      }
      return out;
    } catch (e) {
      debugPrint('[fnthink] 送达映射不是合法 JSON（按没有处理）: $e');
      return <_Link>[];
    }
  }

  /// 已结清名单（`messageId → 结清时刻`）。空表 = 旧设备 / 从没结清过（零迁移）。
  Map<String, int> _readSettled(SharedPreferences prefs) {
    final raw = prefs.getString(settledKey);
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String, int>{};
      final out = <String, int>{};
      for (final item in decoded) {
        final row = _Settled.fromJson(item);
        if (row != null) out[row.messageId] = row.at;
      }
      return out;
    } catch (e) {
      debugPrint('[fnthink] 送达结清名单不是合法 JSON（按没有处理）: $e');
      return <String, int>{};
    }
  }
}

class _Settled {
  const _Settled({required this.messageId, required this.at});

  final String messageId;
  final int at;

  Map<String, Object?> toJson() => <String, Object?>{'m': messageId, 't': at};

  static _Settled? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final messageId = '${raw['m'] ?? ''}'.trim();
    if (messageId.isEmpty) return null;
    return _Settled(messageId: messageId, at: (raw['t'] as num?)?.toInt() ?? 0);
  }
}

class _Link {
  const _Link({
    required this.messageId,
    required this.recordId,
    required this.at,
  });

  final String messageId;
  final String recordId;
  final int at;

  Map<String, Object?> toJson() => <String, Object?>{
    'm': messageId,
    'r': recordId,
    't': at,
  };

  static _Link? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final messageId = '${raw['m'] ?? ''}'.trim();
    final recordId = '${raw['r'] ?? ''}'.trim();
    if (messageId.isEmpty || recordId.isEmpty) return null;
    return _Link(
      messageId: messageId,
      recordId: recordId,
      at: (raw['t'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 这条回执是不是一个**终态**（服务端 `receiptsForSender` 只回终态）。
///
/// `displayed` 与 `delivered` 都算"对端收下了"：前者是阅读回执那一族的口径预留，
/// 后者是本仓投递状态机的终态。两个都不是终态的（`queued`/`waiting_online`/未知词）
/// 不许拿来改送达格 —— 那会把"还在路上"写成失败或成功。
bool fnthinkReceiptIsTerminal(String receipt) {
  return receipt == 'delivered' ||
      receipt == 'displayed' ||
      receipt == 'expired' ||
      receipt == 'dropped';
}

/// 把一条服务端回执落到通知记录的 `delivery_info` 上（T154 端到端）。
///
/// 返回 null = 这条回执不该改这一格（非终态 / 本地已是同级或更强的终态）。
/// 纯函数：只算新 map，不写库；写库由 [applyFnthinkDeliveryReceipt] 负责。
///
/// P2-1：`displayed` 与 `delivered` **分两格**。协议这两个词本来就分开
/// （接收端显示成功报 `displayed`、显示失败报 `delivered`），而服务端此前把两者
/// 都压成 `delivered` ⇒ 发送端看不出"用户真的看见了"与"只是进了收件表"。
/// 现在服务端存设备原话，这里就必须按强弱次序认：后到的 `delivered`
/// 不许把 `displayed` 降级（那等于对用户改口）。
Map<String, dynamic>? applyFnthinkReceiptToDelivery(
  Map<String, dynamic> delivery,
  String receipt,
) {
  if (!fnthinkReceiptIsTerminal(receipt)) {
    // 非终态回执（旧服务端/新状态）不猜：宁可不改，也不把「还在路上」写成失败。
    return null;
  }
  final key = channelDeliveryKey(kFnthinkChannelSlug);
  final previous = delivery[key];
  final String status;
  if (receipt == 'delivered' || receipt == 'displayed') {
    status = receipt;
  } else {
    status = 'failed';
  }
  // 终态之间按强弱比：已经是更强的那个就不动（多目标里一台成一台败是常态）。
  if (previous is Map) {
    final prevStatus = previous['status']?.toString() ?? '';
    final prevRank = isPeerConcludedStatus(prevStatus)
        ? peerReceiptRank[prevStatus]!
        : -1;
    final nextRank = isPeerConcludedStatus(status)
        ? peerReceiptRank[status]!
        : -1;
    // `failed` 之前对上一律不覆盖（"已送达"不许被后到的失败降级）；
    // `delivered`/`displayed` 之间只许由弱到强。
    if (prevRank >= 0 && nextRank <= prevRank) return null;
    if (nextRank < 0 && prevRank >= 0) return null;
  }
  final next = Map<String, dynamic>.from(delivery);
  next[key] = <String, dynamic>{
    'status': status,
    'message': 'receipt: $receipt',
    // 与 applyDelivery 同一条粘滞规矩：这一发确实走了备用，后续回执不许把它抹掉。
    if (previous is Map && previous['viaBackup'] == true) 'viaBackup': true,
  };
  return next;
}

/// 通知历史里幻念那一格是否还停在「在路上」（T194 发件回执看守的判据）。
///
/// 读的是**同一份送达模型**（`unsettledStatuses` 与 `channelDeliveryKey`），不在看守里
/// 自己解释一遍字符串 —— 那种第二份解释改一处忘一处，表现是「看守以为没有在等的，
/// 而历史页还画着发送中」。
bool fnthinkDeliveryStillAwaitingReceipt(Map<String, dynamic> delivery) {
  final info = delivery[channelDeliveryKey(kFnthinkChannelSlug)];
  if (info is! Map) return false;
  return unsettledStatuses.contains(info['status']?.toString() ?? '');
}

/// 端到端回执的落库口：`messageId → 记录 id → delivery_info`。
///
/// 生产装配给收件循环的 `recordDelivery`。失败只打印：一条回执写不进历史，
/// 不该让整轮收货停摆；那一格留在 `queued`（"本机交出去了，还不知道对面取没取"）
/// 仍然是一句真话。
///
/// P1-4：这里改成**先读映射 → 写 DB → 写成功才删映射**。原来是先 `takeRecordId`
/// 消耗映射再写 DB，DB 写失败时映射已经没了 ⇒ 那条回执再也改不动历史那一行
/// （审计叫"状态幽灵"：发送端历史永远停在 queued，而对面其实早已收下）。
Future<void> applyFnthinkDeliveryReceipt(
  String messageId,
  String receipt,
) async {
  // 先判词再取映射：一条非终态回执不该碰任何状态 —— 否则同一个 messageId
  // 后面那条真正的 delivered 就再也对不上本机那一行了。
  if (!fnthinkReceiptIsTerminal(receipt)) return;
  final store = FnthinkDeliveryLinkStore();
  final recordId = await store.peekRecordId(messageId);
  if (recordId == null) return;
  try {
    final db = DatabaseHelper();
    final row = await db.getNotificationById(recordId);
    if (row == null) {
      // 那一行已经不在（保留策略裁掉/用户删了）：映射留着也没用，可以清。
      // ⚠ 这是唯一一处"写没发生也删映射"的分支，因为它已经对不上任何行了。
      await store.forgetRecordId(messageId);
      return;
    }
    Map<String, dynamic> info = <String, dynamic>{};
    final raw = row['delivery_info'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          info = Map<String, dynamic>.from(decoded);
        }
      } catch (e) {
        debugPrint('[fnthink] 送达格里的旧值读不出来，按空表重写：$e');
      }
    }
    final next = applyFnthinkReceiptToDelivery(info, receipt);
    if (next == null) {
      // 这一格已经是那个状态（重复回执 / 已到终态不许降级）：账也结完了，删映射。
      await store.forgetRecordId(messageId);
      return;
    }
    await db.updateNotificationDelivery(recordId, next);
    // 写成功了才删映射 —— 这一行的顺序就是 P1-4 的整个要点。
    await store.forgetRecordId(messageId);
  } catch (e) {
    debugPrint('[fnthink] 端到端回执写不进历史（那一格留在原状态，映射保留待下轮重试）: $e');
  }
}
