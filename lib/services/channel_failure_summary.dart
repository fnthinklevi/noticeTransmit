import '../l10n/app_localizations.dart';
import 'channel_display.dart';

/// T220 片2b：一个通道「最近一次失败」怎么读 —— 分类词表与判据的**唯一作者**。
///
/// 为什么必须只有一个作者：同一条失败会同时出现在通道状态页、历史详情与导出里。
/// 三处各自拿 `httpCode` / `message` 猜一遍，用户就会看到"网络问题"和"平台拒绝"
/// 形容同一次投递 —— 而"偶发失败到底错在哪"正是这一片要回答的那个问题。
///
/// 判据输入只有送达日志里已有的三格（`http_code` / `message` / 归一化后的 `status`），
/// **不新开存储**：native 侧的 `DeliveryStatus` 早就把它分好了，只是没一路落下来；
/// 这里按它落到 Dart 之后剩下的痕迹重新归一次类，够回答"是哪一类"，且存量行也能读。
///
/// **B13（2026-12-13，维护者拍板方案 A）**：原来「网络没连上」那一格把五种**用户该做的事
/// 完全不同**的情况糊成一句 —— DNS 挂了（查域名）、超时（等）、连接被拒（对端没起）、
/// TLS 失败（查证书）、明文 HTTP 被拒（改 https）；探测侧 R9-A-1 早就细分成七类了，
/// 送达侧反而比探测侧粗。现在原生在 `NETWORK_FAIL` 的 message 头部打一个**已测过的**
/// cause 链分类标记（复用 `ChannelHealthProbe.classify`，不靠 ROM 异常文本），这里优先认它；
/// 存量行（没有标记）照旧回退到下面的文本猜法。4xx / 5xx 直接按 `http_code` 分。
enum DeliveryFailureKind {
  /// 请求没到对面、且原生没给出更细的分类（`http_code = 0`）—— 兜底。
  network,

  /// 连接 / 读 / 整体调用超时（原生标记 `timeout`）。
  timeout,

  /// 域名解析失败（原生标记 `dns`）。
  dns,

  /// 连接被拒，对端没在听（原生标记 `connect_refused`）。
  connectRefused,

  /// TLS 握手 / 证书校验失败（原生标记 `tls`）。
  tls,

  /// 系统网络安全策略拒绝明文 HTTP（原生标记 `cleartext_blocked`）。
  cleartextBlocked,

  /// 对面回 4xx（429 除外）：地址 / 凭据 / 载荷有问题，**用户该改配置**。
  httpClient,

  /// 对面回 5xx：对端服务器自己出错，**等一等会自动重试**。
  httpServer,

  /// 平台限流（429）：自动等一会儿再试，不算配置错。
  rateLimited,

  /// HTTP 通了但平台业务拒绝（errcode 非 0 一族）：重试无用（T202 已拍不排队）。
  business,

  /// 这一条还没发出去就被本机停了（推送暂停／引擎不在）。
  interrupted,

  /// 有 HTTP 码却是 2xx／3xx，又没有任何业务拒绝的痕迹 —— 不猜。
  unknown,
}

/// 一个通道的失败读数。`consecutiveFailures` = 从最近一次成功之后连着失败了几次。
class ChannelFailureSummary {
  const ChannelFailureSummary({
    required this.lastFailedAt,
    required this.httpCode,
    required this.message,
    required this.kind,
    required this.consecutiveFailures,
  });

  final int lastFailedAt;
  final int httpCode;
  final String message;
  final DeliveryFailureKind kind;
  final int consecutiveFailures;

  ChannelFailureSummary _addOlderFailure() => ChannelFailureSummary(
    lastFailedAt: lastFailedAt,
    httpCode: httpCode,
    message: message,
    kind: kind,
    consecutiveFailures: consecutiveFailures + 1,
  );
}

/// 分类判据（顺序即优先级）。
///
/// ⚠ 429 必须排在 4xx 前面：它是"慢一点"，用户该做的事与"地址/权限错了"完全不同。
/// ⚠ 业务拒绝排在 `httpCode > 0` 前面：平台业务拒绝常常带 200，按码归就会读成"服务器出错"。
/// ⚠ 原生分类标记排在文本猜法前面：它是 cause 链上判出来的，比猜异常字符串可靠；
///   但**排在 HTTP 码后面** —— 有码的失败一定是对端回过话，不是本机网络问题。
DeliveryFailureKind deliveryFailureKindOf({
  required int httpCode,
  required String message,
}) {
  if (httpCode == 429) return DeliveryFailureKind.rateLimited;
  if (httpCode >= 500) return DeliveryFailureKind.httpServer;
  if (httpCode >= 400) return DeliveryFailureKind.httpClient;
  final native = _nativeNetworkKind(message);
  if (native != null) return native;
  final lower = message.toLowerCase();
  if (message.contains('业务') ||
      lower.contains('errcode') ||
      lower.contains('business')) {
    return DeliveryFailureKind.business;
  }
  if (lower.contains('inactive') ||
      lower.contains('push paused') ||
      message.contains('暂停')) {
    return DeliveryFailureKind.interrupted;
  }
  if (httpCode > 0) return DeliveryFailureKind.unknown;
  return DeliveryFailureKind.network;
}

/// B13：原生 `NetworkClient` 打在 `NETWORK_FAIL` message 头部的分类标记。
///
/// 形如 `Network error [dns]: <异常原文>[idle]` —— 锚在 `Network error [` 这个前缀上，
/// 异常原文里自己带的方括号（电源态取证位就是）不会被误认。
/// 认不出的 wire 值一律回 `null`（退回文本猜法），不猜。
final _nativeKindPattern = RegExp(r'Network error \[([a-z_]+)\]:');

DeliveryFailureKind? _nativeNetworkKind(String message) {
  final wire = _nativeKindPattern.firstMatch(message)?.group(1);
  return switch (wire) {
    'timeout' => DeliveryFailureKind.timeout,
    'dns' => DeliveryFailureKind.dns,
    'connect_refused' => DeliveryFailureKind.connectRefused,
    'tls' => DeliveryFailureKind.tls,
    'cleartext_blocked' => DeliveryFailureKind.cleartextBlocked,
    _ => null,
  };
}

/// 人话（问号弹层与行内那一格共用同一份词）。
///
/// B13：网络那五类复用探测侧 R9-A-2a 已经加的 `healthFailure*` 词条 —— 那些文案本身是
/// 通用的（「连接超时 / 域名解析失败 / 连接被拒 / 证书校验失败 / 明文 HTTP 被拒」），
/// 没有为同一件事再开第二套说法。
String channelFailureKindText(
  AppLocalizations l10n,
  DeliveryFailureKind kind,
) => switch (kind) {
  DeliveryFailureKind.network => l10n.channelFailureKindNetwork,
  DeliveryFailureKind.timeout => l10n.healthFailureTimeout,
  DeliveryFailureKind.dns => l10n.healthFailureDns,
  DeliveryFailureKind.connectRefused => l10n.healthFailureConnectRefused,
  DeliveryFailureKind.tls => l10n.healthFailureTls,
  DeliveryFailureKind.cleartextBlocked => l10n.healthFailureCleartextBlocked,
  DeliveryFailureKind.httpClient => l10n.channelFailureKindHttpClient,
  DeliveryFailureKind.httpServer => l10n.channelFailureKindHttpServer,
  DeliveryFailureKind.rateLimited => l10n.channelFailureKindRateLimited,
  DeliveryFailureKind.business => l10n.channelFailureKindBusiness,
  DeliveryFailureKind.interrupted => l10n.channelFailureKindInterrupted,
  DeliveryFailureKind.unknown => l10n.channelFailureKindUnknown,
};

/// 通道失败摘要的归属键：同类型多条通道（如两个通用 Webhook）必须按**通道行 id**
/// 各记各的，不能共用族级 `chan:<slug>`；没有 id 的旧日志（迁移前落盘）仍用族键。
///
/// 分隔符 `::` 只在 tag（固定 `chan:<slug>`）与 id 之间用一次，tag 本身不含它；
/// 因此不同 `(deliveryKey, channelId)` 不会拼出同一把钥匙。
String channelFailureKey(String deliveryKey, String channelId) =>
    channelId.isEmpty ? deliveryKey : '$deliveryKey::$channelId';

/// 从送达日志（**按时间倒序**，即调用方的 `ORDER BY timestamp DESC`）汇总每个通道的失败读数。
///
/// 归属：
///  - 新日志带 `channel_id` ⇒ 按 `channelFailureKey(tag, channel_id)` 分账，同族两条
///    通道互不连坐（一条失败不会让健康的兄弟通道也显示「最近一次失败」）；
///  - 存量日志没有 `channel_id` ⇒ 仍按原生 `tag` 分账，由通道状态页在「同类型只剩
///    一条活跃通道」时兼容读取，多条并存时不猜归属。
///
/// 折叠规则：
///  - 「最近一次失败」= 这个通道在窗口内**最新的一条 `failed`**，即便它之后已经又成功了
///    （那正是要留的证据：通道恢复了，但上一次错在何时、错在哪一类仍要读得出来）。
///  - `consecutiveFailures` = 从那条失败往前数**相邻**的 `failed` 条数：遇到 `success`
///    或任何非失败终态（`queued` 等）就停 —— "连续"只数真正挨着的失败。
///  - 窗口内一条失败都没有的通道 **不出现**（调用方据此不画占位）。
///  - ⚠ 同一事件被广播与补拉双写时，`insertDeliveryLog` 已做幂等拦截；这里不再按内容去重
///    （按内容去重会把"同一轮里两条不同的失败"折成一次，那是另一种失真）。
Map<String, ChannelFailureSummary> summarizeChannelFailures(
  Iterable<Map<String, dynamic>> rows,
) {
  final out = <String, ChannelFailureSummary>{};
  final counting = <String>{};
  for (final row in rows) {
    final tag = row['tag']?.toString() ?? '';
    if (tag.isEmpty || tag == deliveryKeyBlocked) continue;
    final channelId = row['channel_id']?.toString() ?? '';
    final key = channelFailureKey(tag, channelId);
    final status = row['status']?.toString() ?? '';
    final existing = out[key];
    if (existing == null) {
      // 还没找到这个通道的最近一次失败：只有真失败才开账，成功/其它一律继续往前找。
      if (status != 'failed') continue;
      final httpCode = (row['http_code'] as num?)?.toInt() ?? 0;
      final message = row['message']?.toString() ?? '';
      out[key] = ChannelFailureSummary(
        lastFailedAt: (row['timestamp'] as num?)?.toInt() ?? 0,
        httpCode: httpCode,
        message: message,
        kind: deliveryFailureKindOf(httpCode: httpCode, message: message),
        consecutiveFailures: 1,
      );
      counting.add(key);
      continue;
    }
    if (!counting.contains(key)) continue;
    if (status == 'failed') {
      out[key] = existing._addOlderFailure();
    } else {
      // 连续链断开：保留已数到的次数，这个通道到此为止。
      counting.remove(key);
    }
  }
  return out;
}
