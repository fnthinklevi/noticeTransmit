import 'dart:convert';

import 'package:fnthink_push/fnthink_push.dart';

/// 可选账号体系·第三期：纯函数与数据模型（签名原文、规范化 JSON、请求/确认模型）。
///
/// 这些"签什么"的拼法必须与服务端 `server/lib/routes/account.js` 逐字节一致；
/// 单独放一处是为了让它们能脱离网络/安全存储被单测直接钉住。

typedef FnthinkSameAccountRequestExecutor =
    Future<Map<String, Object?>?> Function(FnthinkSameAccountRequest request);

String fnthinkAccountTrustSignedText({
  required String addressCode,
  required bool trusted,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-trust-v1',
  addressCode,
  trusted ? '1' : '0',
  nonce,
  '$ts',
].join('\n');

String fnthinkAccountConfirmPollSignedText({
  required String addressCode,
  required String nonce,
  required int ts,
}) => ['fnthink-account-confirm-poll-v1', addressCode, nonce, '$ts'].join('\n');

String fnthinkAccountConfirmDecideSignedText({
  required String addressCode,
  required String confirmationId,
  required bool approve,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-confirm-decide-v1',
  addressCode,
  confirmationId,
  approve ? 'approve' : 'reject',
  nonce,
  '$ts',
].join('\n');

String fnthinkAccountRequestsPollSignedText({
  required String addressCode,
  required String nonce,
  required int ts,
}) =>
    ['fnthink-account-requests-poll-v1', addressCode, nonce, '$ts'].join('\n');

String fnthinkAccountRequestResultSignedText({
  required String addressCode,
  required String requestId,
  required String status,
  required String resultHash,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-request-result-v1',
  addressCode,
  requestId,
  status,
  resultHash,
  nonce,
  '$ts',
].join('\n');

String fnthinkAccountArchiveSignedText({
  required String addressCode,
  required String archiveId,
  required String payloadHash,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-archive-v1',
  addressCode,
  archiveId,
  payloadHash,
  nonce,
  '$ts',
].join('\n');

/// 去掉控制字符并换行归一，再按 Unicode 码点截断（对齐服务端 `clipPlainText`）。
String fnthinkClipAccountText(Object? raw, int maxChars) {
  final text = raw is String ? raw : '';
  final normalized = text
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]'), '');
  final runes = normalized.runes.toList(growable: false);
  if (runes.length <= maxChars) return normalized;
  return String.fromCharCodes(runes.take(maxChars));
}

/// 归档载荷的规范化 JSON：固定五键、固定键序（appName, body, packageName, postedAt, title）。
String fnthinkCanonicalizeArchivePayload({
  required String title,
  required String body,
  required String appName,
  required String packageName,
  required int postedAt,
}) {
  final safePostedAt = postedAt < 0 ? 0 : postedAt;
  return jsonEncode(<String, Object?>{
    'appName': fnthinkClipAccountText(appName, 80),
    'body': fnthinkClipAccountText(body, 2000),
    'packageName': fnthinkClipAccountText(packageName, 128),
    'postedAt': safePostedAt,
    'title': fnthinkClipAccountText(title, 200),
  });
}

/// 快捷请求结果规范化：键排序，只允许 null / bool / 有限数字 / 字符串（≤500 码点），
/// 总字节 ≤ 4096。非法值直接跳过该键，保证客户端不会因为一条日志字段发不出结果。
String fnthinkCanonicalizeRequestResult(Map<String, Object?> raw) {
  final keys = raw.keys.where(_resultKeyPattern.hasMatch).toList()..sort();
  final out = <String, Object?>{};
  for (final key in keys) {
    if (out.length >= 32) break;
    final value = raw[key];
    if (value == null || value is bool) {
      out[key] = value;
    } else if (value is num) {
      if (!value.isFinite) continue;
      out[key] = value;
    } else if (value is String) {
      out[key] = fnthinkClipAccountText(value, 500);
    } else {
      continue;
    }
    if (utf8.encode(jsonEncode(out)).length > 4096) {
      out.remove(key);
    }
  }
  return jsonEncode(out);
}

final RegExp _resultKeyPattern = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,31}$');

class FnthinkSameAccountRequest {
  const FnthinkSameAccountRequest({
    required this.id,
    required this.kind,
    required this.targetAddressCode,
    required this.payload,
    required this.createdAtMs,
    required this.expiresAtMs,
  });

  final String id;

  /// `message` / `l1`。
  final String kind;
  final String targetAddressCode;
  final Map<String, Object?> payload;
  final int createdAtMs;
  final int expiresAtMs;

  String? get text =>
      payload['text'] is String ? payload['text'] as String : null;
  String? get item =>
      payload['item'] is String ? payload['item'] as String : null;

  factory FnthinkSameAccountRequest.fromJson(Map<String, Object?> json) {
    final rawPayload = json['payload'];
    return FnthinkSameAccountRequest(
      id: '${json['id'] ?? ''}',
      kind: '${json['kind'] ?? ''}',
      targetAddressCode: '${json['targetAddressCode'] ?? ''}',
      payload: rawPayload is Map
          ? rawPayload.cast<String, Object?>()
          : const <String, Object?>{},
      createdAtMs: (json['createdAt'] as num?)?.toInt() ?? 0,
      expiresAtMs: (json['expiresAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class FnthinkTrustedConfirmation {
  const FnthinkTrustedConfirmation({
    required this.id,
    required this.action,
    required this.summary,
    required this.createdAtMs,
    required this.expiresAtMs,
  });

  final String id;
  final String action;
  final String summary;
  final int createdAtMs;
  final int expiresAtMs;

  factory FnthinkTrustedConfirmation.fromJson(Map<String, Object?> json) =>
      FnthinkTrustedConfirmation(
        id: '${json['id'] ?? ''}',
        action: '${json['action'] ?? ''}',
        summary: '${json['summary'] ?? ''}',
        createdAtMs: (json['createdAt'] as num?)?.toInt() ?? 0,
        expiresAtMs: (json['expiresAt'] as num?)?.toInt() ?? 0,
      );
}

/// 归档队列里的一项（本地持久化后重启仍可补传）。
class FnthinkArchiveQueueItem {
  const FnthinkArchiveQueueItem({
    required this.siteId,
    required this.addressCode,
    required this.archiveId,
    required this.payloadJson,
  });

  final String siteId;
  final String addressCode;
  final String archiveId;
  final String payloadJson;

  Map<String, Object?> toJson() => {
    'site': siteId,
    'addressCode': addressCode,
    'archiveId': archiveId,
    'payloadJson': payloadJson,
  };

  static FnthinkArchiveQueueItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, Object?>();
    final site = map['site'];
    final addressCode = map['addressCode'];
    final archiveId = map['archiveId'];
    final payloadJson = map['payloadJson'];
    if (site is! String ||
        addressCode is! String ||
        archiveId is! String ||
        payloadJson is! String ||
        site.isEmpty ||
        addressCode.isEmpty ||
        archiveId.isEmpty) {
      return null;
    }
    return FnthinkArchiveQueueItem(
      siteId: site,
      addressCode: addressCode,
      archiveId: archiveId,
      payloadJson: payloadJson,
    );
  }
}

/// 同账号快捷请求（[FnthinkSameAccountRequest]）执行时可直接用到的远程指令构造。
String fnthinkSameAccountL1Wire(String item, String execId) =>
    RemoteCommandEnvelope.encode(level: 'L1', item: item, exec: execId);
