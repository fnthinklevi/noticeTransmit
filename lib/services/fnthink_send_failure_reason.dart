import 'package:fnthink_push/fnthink_push.dart';

import '../models/fnthink_peer.dart';

/// 发送失败原因细分（todo 1.6）。
///
/// 服务端只回一枚笼统的 `rejected_capability`（具体是 `not-paired`、`level:L2` 还是
/// `capability:item:...` 只留在服务端留痕，不回传客户端）。客户端不能假装知道服务端的精确原因，
/// 但可以依据**本机手上真有的数据**把能分清的情况分开：
///  - 本机没有这台设备的配对记录 ⇒ `send-unpaired`；
///  - 本次档位高于本机记录的对端档位 ⇒ `send-level-insufficient:<level>`；
///  - 动作不在本机契约词表里 ⇒ `send-unknown-item:<item>`；
///  - 其余仍有对端逐项未授权/对端已撤销等可能 ⇒ `send-item-not-granted:<item>`，说话时点明
///    「本机记录显示」并让用户去对端核对，而不是把三种可能混成一句。
///
/// 通知档走 Webhook 通道时 403 不是配对问题，而是端点口令/权限被拒 ⇒ `endpoint-rejected`。
const String kFnthinkSendRejectedOtherReason = 'send-rejected-other';
const String kFnthinkSendUnpairedReason = 'send-unpaired';
const String kFnthinkSendLevelInsufficientPrefix = 'send-level-insufficient';
const String kFnthinkSendItemNotGrantedPrefix = 'send-item-not-granted';
const String kFnthinkSendUnknownItemPrefix = 'send-unknown-item';
const String kFnthinkSendEndpointRejectedReason = 'endpoint-rejected';

String fnthinkSendFailureReason({
  required FnthinkSendResult result,
  required FnthinkContract? contract,
  List<FnthinkPeer>? peers,
  String? peerAddress,
  String? level,
  String? item,
  bool endpointTarget = false,
}) {
  if (result.status != FnthinkSendStatus.rejectedCapability) {
    return result.reason ?? result.status.name;
  }
  if (endpointTarget) return kFnthinkSendEndpointRejectedReason;
  if (peers == null) return kFnthinkSendRejectedOtherReason;
  FnthinkPeer? peer;
  final address = peerAddress ?? '';
  for (final row in peers) {
    if (row.peerAddress == address) {
      peer = row;
      break;
    }
  }
  if (address.isEmpty || peer == null) return kFnthinkSendUnpairedReason;

  if (contract != null && level != null && level.isNotEmpty) {
    final order = contract.capabilityLevels;
    final peerRank = order.indexOf(peer.level);
    final wantRank = order.indexOf(level);
    if (peerRank >= 0 && wantRank >= 0 && wantRank > peerRank) {
      return '$kFnthinkSendLevelInsufficientPrefix:$level';
    }
  }

  if (item != null && item.isNotEmpty) {
    if (contract != null) {
      final known =
          contract.l2Actions.contains(item) ||
          contract.l3Settings.containsKey(item);
      if (!known) return '$kFnthinkSendUnknownItemPrefix:$item';
    }
    return '$kFnthinkSendItemNotGrantedPrefix:$item';
  }
  return kFnthinkSendRejectedOtherReason;
}
