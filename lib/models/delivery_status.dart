/// 「这条**送达了吗**」的口径（T133 片3 立词表，T133 走 (c) 起也是**桶值唯一作者**）。
///
/// 这一层现在有两位：两张状态词表（[deliveredStatuses] / [notDeliveredStatuses]）与
/// 一句"这条落哪个桶"（[deliveryBucketOf]）。SQL 那一层不再自己判 —— 它筛的是
/// `notifications.delivery_bucket` 这个**存好的值**（写入时算、迁移时回填，两处都调 [deliveryBucketOf]），
/// 所以"粗筛宽、精筛窄"那一族缺陷从形状上消失了。
///
/// 来历（为什么这里曾经漂开过）：片1 之前 SQL 只 `LIKE '%failed%'`，而精筛认 `failed || intercepted`，
/// 于是只有拦截通道的记录永远进不了候选集，精筛那一半是死的。当时的修法是"LIKE 参数由这张表生成"；
/// 那是**同一条判据抄两遍再想办法让它们相等**，走 (c) 之后只留一遍。
///
/// ⚠ 这一位与「这条**可以再发一次吗**」（`lib/services/repush_eligibility.dart`）
/// 是两个问题，成员集合**故意不同**：
///
/// | 状态 | 算没送达吗（本表） | 可再发吗（那位） | 为什么可以不同 |
/// |---|---|---|---|
/// | `failed` | 算 | 可 | 发失败了，本来就该能重来 |
/// | `paused` | 算 | 可 | 用户暂停期间根本没发出去 |
/// | `intercepted` | 算 | **不可** | 没送达是事实，但那是用户自己定的过滤规则，替他推翻它不叫重推 |
/// | `sending` / `pending` | 不算 | 不可 | 还在途，既没有结果也不该再发一次 |
/// | `success` | 不算 | 不可 | 已经送达，再发一遍 = 同一条通知推两次 |
/// | `delivered` | 不算 | 不可 | 对端已经取走（`messageId` 回执），再发一遍 = 同一条通知推两次 |
library;

/// 唯一算"已送达"的那个状态词。
const String deliveredStatus = 'success';

/// 端到端「已送达」：对端**取走并 ack 了**（T154 片1 的 `messageId ↔ 通知 id` 回执）。
///
/// 与 [deliveredStatus] 都是"成了"，但主语不同：
/// `success` = 本机把它交给了通道（webhook/邮件的终态；或旧的幻念发送口径）；
/// `delivered` = 对端已经收下（服务端 `/poll` 的 `receipts` 回执）。
/// 分开是因为界面要能回答"发出去了"与"对面收下了"这两件事；筛选与统计把它们都算"送达"。
const String peerDeliveredStatus = 'delivered';

/// 端到端「已展示」：对端**把它显示出来了**（P2-1）。
///
/// 与 [peerDeliveredStatus] 的区别是接收端那一侧的两条路：显示成功报 `displayed`、
/// 显示失败（渠道/通知栏抛异常）报 `delivered`（`fnthink_receive_loop` 的不变量 ⑤）。
/// 协议这两个词本来就分开，但服务端一度把两者都压成 `delivered`（`resultToEvent`
/// 把它们推进同一个 `ack_ok`，回执取自 `step.receipt`）⇒ 发送端永远看不到区别。
///
/// P2-1 之后服务端存**设备原话**，于是这里要把两个词分成两格：
/// 「进了收件表但没弹出来」与「用户真的看见了」是两件事，前者说明接收端的显示路有故障。
const String peerDisplayedStatus = 'displayed';

/// 算"已送达"的三枚状态词（[deliveryBucketOf] 与历史页统计共用这一张表）。
///
/// `displayed` 也算送达：它比 `delivered` **更强**（对端不仅收下、还显示出来了），
/// 把它排除在外会让最成功的那一档落进"在途"，用户反而看不到它。
const List<String> deliveredStatuses = <String>[
  deliveredStatus,
  peerDeliveredStatus,
  peerDisplayedStatus,
];

/// 真正交给通道试过、拿到结果的送达状态（成功三档 + 真失败 `failed`）。
///
/// 通道健康统计只能拿这一族当分母/失败集合：
/// - `intercepted`（黑名单/应用过滤/按规则仅记录）、`paused`（用户暂停）、
///   `backup_disabled` / `not_routed`（主备路由未选中）都是**规则决定的未发送**，
///   不是通道失败，不能算进成功率或失败原因；
/// - `queued`（已受理/排队中）同样不是失败，且还没到"成功送达"终态，不参与成败分母。
const List<String> attemptDeliveryStatuses = <String>[
  'failed',
  ...deliveredStatuses,
];

/// 端到端两个终态的**强弱次序**（数字越大越强）。
///
/// 回执会迟到、重复、乱序：后到的 `delivered` 不许把 `displayed` 降级 ——
/// 那等于把"用户看见了"改口说成"只是进了表"。反过来 `displayed` 可以覆盖 `delivered`。
const Map<String, int> peerReceiptRank = <String, int>{
  peerDeliveredStatus: 1,
  peerDisplayedStatus: 2,
};

/// 这一格是不是已经拿到了端到端终态（`delivered` / `displayed` 都算）。
bool isPeerConcludedStatus(String status) =>
    peerReceiptRank.containsKey(status);

/// 算"没发出去的"那几个状态词 —— 筛选档「没发出去的」与 SQL 粗筛共用这一张表。
const List<String> notDeliveredStatuses = <String>[
  'failed',
  'intercepted',
  'paused',
];

/// 还没有终态的几档（T175 超时清扫只动这几档；202 已受理那一种 `queued` 除外，
/// 它是终态 —— 判据见 [deliveryCellIsAcceptedOnly]）。
const List<String> unsettledStatuses = <String>['pending', 'queued'];

/// 主备路由判定没有选中这一格时，原生回传的两个**未参与终态**：
/// - [backupDisabledStatus]：备用通道本轮未启用（主通道存在且未开启主备自动切换等）；
/// - [notRoutedStatus]：其他已启用但本轮没被路由到的通道。
///
/// 它们不是"没发出去"的失败，也不该让一条已由主通道送到的记录在筛选里掉进
/// "没发出去的"；算桶与统计时按"不参与送达判定"处理，但历史详情里的那一格仍照实显示，
/// 不让它永远停在 `pending`（「发送中」）。
const String backupDisabledStatus = 'backup_disabled';
const String notRoutedStatus = 'not_routed';
const List<String> routingSkippedStatuses = <String>[
  backupDisabledStatus,
  notRoutedStatus,
];

/// 超时清扫写下的原因（历史详情会原样显示）。
const String deliveryNoReceiptReason = 'no-receipt';

/// 这一格是不是「被**黑名单**拦下、根本没发出去」——不是一次发送失败。
///
/// 两件事必须分开说：`intercepted` 是"规则决定不发"（用户自己的词表/应用过滤），
/// `failed` 才是"发了、没成"。前者里"黑名单"这一种要单独说成「黑名单未推送」；
/// 其余拦截说「未推送」并原样带出原因，不能一律写成「推送失败」。
///
/// 词表只有原生 `FilterEngine.blockReason()` 那一处（中文 `黑名单（命中: …）`、
/// 英文 `Blocked by blacklist…`；旧版还写过 `命中关键词`）。判据只看**开头**，
/// 不猜整句 —— 括号里的关键词仍由理由那一行原样带出，不在这里第二次加工。
bool deliveryInterceptIsBlacklist({
  required String status,
  required String message,
}) {
  if (status != 'intercepted') return false;
  return message.startsWith('黑名单') ||
      message.startsWith('Blocked by blacklist') ||
      message.startsWith('命中关键词');
}

/// 这一格是不是**真失败**（发了、没成），与"规则决定不发"的 `intercepted` 分开。
///
/// 只认 `failed` 一个词；`intercepted`/`paused` 属于"根本没发出去"那一族
/// （见 [deliveryCellIsBlacklistBlocked] 与 `history_channel_chips.dart` 的统计）。
bool deliveryCellIsFailed(Object? info) {
  if (info is! Map) return false;
  return info['status']?.toString() == 'failed';
}

/// 把一格送达信息交给 [deliveryInterceptIsBlacklist] 的适配口（统计与文案共用）。
bool deliveryCellIsBlacklistBlocked(Object? info) {
  if (info is! Map) return false;
  return deliveryInterceptIsBlacklist(
    status: info['status']?.toString() ?? '',
    message: info['message']?.toString() ?? '',
  );
}

/// 一条记录多久仍没有终态就当 `failed(no-receipt)`（T175 ②）。
///
/// ⚠ 刻意写成 `Duration(seconds: 30 * 60)` 而不是 `Duration(minutes: 30)`：
/// 通道健康度那条守卫把后者钉成**全 lib 唯一出处**（`channel_health_store.dart`），
/// 而这两个 30 分钟是两件事（健康度时效 vs 送达清扫时限）—— 借那个字面量会让
/// 守卫把两个无关的数字当成一个，改一处时另一处被误伤。
const Duration kDeliveryNoReceiptAfter = Duration(seconds: 30 * 60);

/// 历史详情里的**补行**档（T175 ③）：记录快照里有这一族，送达表里却没有这一格。
///
/// 它只用于显示，不落库、不进桶值：真正的问题是"这一格从来没被谁写过"，
/// 补一个假状态进库会让下一次真回执对不上。（判据见 `_channelRowsOf`。）
const String notAccountedStatus = 'not_accounted';

/// 这一格是不是「**202 已受理**」——服务端收下了，但这条路上不会再有回执。
///
/// 202 的语义是"收下了"，不是"送到了"（`WebhookResponseParser` 那段注释、服务端
/// `endpointintake` 的 `statusCode(contract,'queued')` 都是这一条）。它与"本机待发队列"
/// 的 `queued` 共用同一个状态词，却少一条能把它推离的链：
///
/// | 写入者 | 码 | 还能不能等到回执 |
/// |---|---|---|
/// | 端点 webhook（`dispatchFnthinkHook` → `NetworkClient`） | 202 | 不能：端点面不产回执 |
/// | 本机待发队列（`NetworkClient` / `FnthinkFanout`） | 0 | 能：重放结果 / `/poll` 回执 |
///
/// ⚠ 判据**不能按通道族写**：同一个 `chan:fnthink` 格子里，端点档（webhook 目标）与
///   设备档（`FnthinkFanout` 目标）都在写 —— 按族分不出来，按"这一发拿到了哪个码"
///   才分得出来。这也正是它放在这里而不是 `notification_service` 的原因：清扫、
///   存量修复、测试读的是同一句判据。
///
/// 结论：这一格是**终态**（就停在"已受理"），超时清扫不许把它改成 `failed`。
/// 但保留一次翻案机会：真回执到了，`applyFnthinkReceiptToDelivery` 仍可把它升级成
/// `delivered`/`displayed`（`queued` 在 [peerReceiptRank] 里没有名次，弱于那两个）。
bool deliveryCellIsAcceptedOnly(Object? info) {
  if (info is! Map) return false;
  if (info['status']?.toString() != 'queued') return false;
  return (info['httpCode'] as num?)?.toInt() == 202;
}

/// 把被**旧版清扫**改写成 `failed(no-receipt)` 的 202 已受理格改回 `queued`。
///
/// 旧版 `sweepStaleDelivery` 不认识 [deliveryCellIsAcceptedOnly]，于是把 202 那格在
/// 30 分钟后写成了 `failed(no-receipt)`；那次改写**原样保留了 `httpCode`**，所以
/// 存量仍然认得出（这是这次能修存量、而不只是"新记录不再错"的原因）。
///
/// 只改这一种组合（`failed` + 原因恰为 [reason] + `httpCode == 202`）：
/// 别的失败格要么带着别的码、要么根本没有码，动了就是替真正的失败翻案。
/// 返回 null = 这一条没有可修的格（调用方据此跳过写库）。
Map<String, dynamic>? restoreAcceptedNoReceiptDelivery(
  Map<String, dynamic> delivery, {
  String reason = deliveryNoReceiptReason,
}) {
  var changed = false;
  final next = <String, dynamic>{};
  for (final entry in delivery.entries) {
    final info = entry.value;
    if (info is Map &&
        info['status']?.toString() == 'failed' &&
        info['message']?.toString() == reason &&
        (info['httpCode'] as num?)?.toInt() == 202) {
      next[entry.key] = <String, dynamic>{
        ...Map<String, dynamic>.from(info),
        'status': 'queued',
        // 原先那句「已受理」在旧清扫里被 no-receipt 覆盖了；状态词本身已经说完这句话，
        // 不替它编一句新的（编了就是第二份措辞）。
        'message': '',
      };
      changed = true;
      continue;
    }
    next[entry.key] = info;
  }
  return changed ? next : null;
}

/// 把一条记录里所有仍停在 `pending` 的格子改成 `intercepted` 并写入原因。
///
/// 只用于**规则决定不发、但拦截回传没赶上入库**的存量记录：应用过滤/黑名单/
/// 仅记录这类格子从来没交给发送器，不能套用 [sweepStaleDelivery] 的
/// `failed(no-receipt)`（那是"发出去但没等到回执"的账）。已有终态原样保留；
/// 返回 null = 没有任何 pending 格子可改。
Map<String, dynamic>? interceptPendingDelivery(
  Map<String, dynamic> delivery, {
  required String reason,
}) {
  var changed = false;
  final next = <String, dynamic>{};
  for (final entry in delivery.entries) {
    final info = entry.value;
    if (info is Map && info['status']?.toString() == 'pending') {
      next[entry.key] = <String, dynamic>{
        ...Map<String, dynamic>.from(info),
        'status': 'intercepted',
        'message': reason,
      };
      changed = true;
      continue;
    }
    next[entry.key] = info;
  }
  return changed ? next : null;
}

/// 一条记录的**超时清扫**（T175 ②）：超过 [olderThan] 仍是 `pending`/`queued` 的格子
/// 改成 `failed(no-receipt)`。返回 null = 这一条没有要改的格子。
///
/// 为什么只动这两档：`success`/`delivered` 是终态；`failed`/`paused`/`intercepted`
/// 也是终态。只有"还在路上"会永远停在发送中 —— 而它缺的是一次真实的回执，
/// 不是再来一轮发送。
///
/// ⚠ **202 已受理的格子不动**：它不是"还在路上"，是"已经到了、只是没有回执可等"
///   （判据见 [deliveryCellIsAcceptedOnly]）。把它标成失败会把一条已经被服务端收下的
///   通知写进"没发出去的"，还会让重推资格把它算成可以再发一次 —— 重复推送的来源。
///
/// 判据放在这里而不是页面：历史页、启动清扫、回前台清扫要读同一份规则。
Map<String, dynamic>? sweepStaleDelivery(
  Map<String, dynamic> delivery, {
  required int postTimeMs,
  required int nowMs,
  required Duration olderThan,
  String reason = deliveryNoReceiptReason,
  bool awaitingDelayedPush = false,
}) {
  // R5：延迟推送**入队时**就写了 pending 历史行（原生 `NotificationMonitorService`
  // 的 `Delay` 分支），到点才真发。这条还在延迟队列里排队时不是「在路上等回执」，
  // 是「压根还没到发的时候」——按 postTime 算超时会把它标成 failed(no-receipt)：
  // 历史页说它没发出去，而它其实在等；进了「没发出去的」桶之后，手动补推还会在
  // 到点时造成重复推送。豁免集由 `awaitingDelayMemberIds` 给出。
  if (awaitingDelayedPush) return null;
  if (postTimeMs <= 0 || nowMs - postTimeMs < olderThan.inMilliseconds) {
    return null;
  }
  var changed = false;
  final next = <String, dynamic>{};
  for (final entry in delivery.entries) {
    final info = entry.value;
    if (info is Map) {
      final status = info['status']?.toString() ?? '';
      if (unsettledStatuses.contains(status) &&
          !deliveryCellIsAcceptedOnly(info)) {
        next[entry.key] = <String, dynamic>{
          ...Map<String, dynamic>.from(info),
          'status': 'failed',
          'message': reason,
        };
        changed = true;
        continue;
      }
    }
    next[entry.key] = info;
  }
  return changed ? next : null;
}

/// 送达状态筛选档的 id（跨层字符串：筛选面板 → service → DB 的 `deliveryFilter` 参数）。
///
/// 名字必须与"这一档回答哪个问题"一致：原先叫 `failed` 而那一档认两种状态，
/// 于是"筛得出、选不中"这类自相矛盾只能靠人记住口径 —— 现在档名直接说"没发出去的"。
const String deliveryFilterAll = 'all';
const String deliveryFilterDelivered = 'delivered';
const String deliveryFilterNotDelivered = 'not_delivered';

/// 一条记录的送达状态 map 落进哪一档（jsonDecode 已由 `NotificationRecord.fromMap` 完成）。
///
/// ⚠ 认不出的档名返回 false（fail-closed）：那一档**什么都不给看**。
/// 宁可看不见，也不要"看起来筛过了其实没筛" —— 后者会把没过滤的结果当成过滤后的读数。
bool matchDeliveryFilter(Map<String, dynamic> status, String filter) {
  // 判据不再在这里写第二遍：这一位只是把桶值与档名比一下（T133 走 (c)）。
  final bucket = deliveryBucketOf(status);
  return switch (filter) {
    deliveryFilterNotDelivered => bucket == deliveryBucketNotDelivered,
    deliveryFilterDelivered => bucket == deliveryBucketDelivered,
    _ => false,
  };
}

/// 送达状态这一问的**第三个去处**：既不是"已送达"也不是"没发出去的"（在途、空 map、脏数据）。
///
/// 它与 DB 列 `delivery_bucket` 的**默认值 `''` 不是一回事**：`''` 说的是"这一行没人算过桶"，
/// 而 `'none'` 说的是"算过了，两个档都不落"。把这两件事分开，写漏桶的 bug 才有被查出来的可能
/// （见 `test/architecture/delivery_bucket_in_sql_test.dart` ④）。
const String deliveryBucketNone = 'none';

/// 两个档各自的桶值 —— **直接复用档名那两颗常量**，不再造第三套词。
const String deliveryBucketDelivered = deliveryFilterDelivered;
const String deliveryBucketNotDelivered = deliveryFilterNotDelivered;

/// 一条记录的送达状态 map 落进哪个桶（T133 走 (c)：这一位是**唯一作者**）。
///
/// 为什么要把"算桶"这一发单独存在而不只是留 `matchDeliveryFilter`：
/// 历史页那一档筛选过去是**两层**的 —— SQL 拿 `delivery_info` 文本 LIKE 粗筛、Dart 再 jsonDecode
/// 精筛。粗筛必然宽于精筛 ⇒ 一页取回 200 行、精筛后只剩 6 行，而"还有没有下一页"是按那 200 行算的，
/// 用户翻到的每一页条数都在跳（分页游标还按粗筛行数列走，于是"第 3 页"根本没有定义）。
/// 把判定结果**存成一列**（写入时就地算、迁移时回填），SQL 那一层就能等值筛 `delivery_bucket`，
/// 两层合成一层 —— 而算桶的那句判据还是这里这一句，两边不可能漂开。
///
/// ⚠ 返回的三值之一就是 DB 里存的那一份，也是 `buildSearchSql` 拿去比的那一份：
///   改这一句的语义 = 改历史页每一档的行数；不改语义就不要动 `delivery_bucket` 的存量值
///   （存量是上一次回填算的，语义一变就得再回填一次，而那要有迁移号可花）。
String deliveryBucketOf(Map<String, dynamic> status) {
  if (status.isEmpty) return deliveryBucketNone;
  final states = status.values
      .whereType<Map>()
      .map((m) => m['status']?.toString())
      .where((s) => !routingSkippedStatuses.contains(s))
      .toList();
  // 顺序有意：先认"没发出去的"（任一命中）再认"已送达"（全部相等）。
  // 一条既有 failed 又有 success 的记录，用户要看到的是"它没全送出去"，不是"它送出去过"。
  if (states.any(notDeliveredStatuses.contains)) {
    return deliveryBucketNotDelivered;
  }
  if (states.isNotEmpty && states.every(deliveredStatuses.contains)) {
    return deliveryBucketDelivered;
  }
  return deliveryBucketNone;
}
