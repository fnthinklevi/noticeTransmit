import 'package:fnthink_push/fnthink_push.dart';

import '../l10n/app_localizations.dart';
import '../models/fnthink_peer.dart';
import 'fnthink_peer_presence_display.dart';
import 'fnthink_remote_settings.dart';
import 'fnthink_settings.dart';

/// 发送前自检（todo 1.6）。
///
/// 只管**本机读得到的前置**：接收开关、同意门、远程执行总开关、本机通知触发与应用白名单、
/// 配对关系与档位、本次凭据是否已填、对端在线状态。目标机所需的系统权限/功能开关协议不提供
/// 远端读数 ⇒ 明确标成「读不到」并让用户到对端确认，不假装查过。
///
/// 这些项是**提示性的**：不拦发送（真正的硬门仍在 `_commandBlocked` 与同意门），因为本机的
/// 配对/档位镜像可能落后于服务端，而对端离线时消息也会在服务端排队。每项都写清问题和去哪修，
/// 能跳的带按钮。
enum FnthinkSelfCheckStatus { ok, warn, blocked, unknown }

enum FnthinkSelfCheckTargetKind {
  receiveSettings,
  remoteSettings,
  localTriggerFilter,
  peers,
  peerDetail,
}

class FnthinkSelfCheckFix {
  const FnthinkSelfCheckFix({
    required this.kind,
    required this.actionLabel,
    this.peer,
    this.filterMode = 'allow',
    this.filterPackages = const <String>[],
  });

  final FnthinkSelfCheckTargetKind kind;
  final String actionLabel;
  final FnthinkPeer? peer;
  final String filterMode;
  final List<String> filterPackages;
}

class FnthinkSendSelfCheckItem {
  const FnthinkSendSelfCheckItem({
    required this.id,
    required this.title,
    required this.status,
    required this.detail,
    this.fix,
  });

  final String id;
  final String title;
  final FnthinkSelfCheckStatus status;
  final String detail;
  final FnthinkSelfCheckFix? fix;
}

/// 跑一次本机可见前置自检。**调用方保证这是指令档且契约已读到**。
Future<List<FnthinkSendSelfCheckItem>> runFnthinkSendSelfCheck({
  required AppLocalizations l10n,
  required FnthinkContract contract,
  required FnthinkPeer? selectedPeer,
  required String? peerAddress,
  required String level,
  required String item,
  required bool itemKnown,
  required bool levelRequiresAuth,
  required bool hasCredential,
  Future<FnthinkPeerPresenceResult> Function()? presenceOf,
}) async {
  final items = <FnthinkSendSelfCheckItem>[];
  final settings = FnthinkSettings(contract: contract);
  final remote = FnthinkRemoteSettings(contract: contract);

  bool receiveEnabled = false;
  bool consented = false;
  bool remoteEnabled = false;
  bool localTriggerEnabled = false;
  FnthinkLocalTriggerFilter filter = const FnthinkLocalTriggerFilter(
    mode: 'allow',
    packages: <String>{},
  );
  try {
    final values = await Future.wait<Object>([
      settings.receiveEnabled,
      settings.hasRelayConsent(),
      remote.enabled,
      remote.localTriggerEnabled,
      remote.localTriggerFilter(),
    ]);
    receiveEnabled = values[0] as bool;
    consented = values[1] as bool;
    remoteEnabled = values[2] as bool;
    localTriggerEnabled = values[3] as bool;
    filter = values[4] as FnthinkLocalTriggerFilter;
  } catch (_) {
    // 本机设置读不出来：当作「这次没读到」，不编造已开启。
  }

  items.add(
    FnthinkSendSelfCheckItem(
      id: 'receive',
      title: l10n.remoteSelfCheckReceiveTitle,
      status: receiveEnabled
          ? FnthinkSelfCheckStatus.ok
          : FnthinkSelfCheckStatus.warn,
      detail: receiveEnabled
          ? l10n.remoteSelfCheckReceiveOn
          : l10n.remoteSelfCheckReceiveOff,
      fix: receiveEnabled
          ? null
          : FnthinkSelfCheckFix(
              kind: FnthinkSelfCheckTargetKind.receiveSettings,
              actionLabel: l10n.remoteSelfCheckFixReceive,
            ),
    ),
  );

  items.add(
    FnthinkSendSelfCheckItem(
      id: 'consent',
      title: l10n.remoteSelfCheckConsentTitle,
      status: consented
          ? FnthinkSelfCheckStatus.ok
          : FnthinkSelfCheckStatus.blocked,
      detail: consented
          ? l10n.remoteSelfCheckConsentOn
          : l10n.remoteSelfCheckConsentOff,
      fix: consented
          ? null
          : FnthinkSelfCheckFix(
              kind: FnthinkSelfCheckTargetKind.receiveSettings,
              actionLabel: l10n.remoteSelfCheckFixConsent,
            ),
    ),
  );

  items.add(
    FnthinkSendSelfCheckItem(
      id: 'remote-switch',
      title: l10n.remoteSelfCheckRemoteSwitchTitle,
      status: remoteEnabled
          ? FnthinkSelfCheckStatus.ok
          : FnthinkSelfCheckStatus.warn,
      detail: remoteEnabled
          ? l10n.remoteSelfCheckRemoteSwitchOn
          : l10n.remoteSelfCheckRemoteSwitchOff,
      fix: remoteEnabled
          ? null
          : FnthinkSelfCheckFix(
              kind: FnthinkSelfCheckTargetKind.remoteSettings,
              actionLabel: l10n.remoteSelfCheckFixRemote,
            ),
    ),
  );

  final whitelistEmpty = filter.mode == 'allow' && filter.packages.isEmpty;
  if (!localTriggerEnabled) {
    items.add(
      FnthinkSendSelfCheckItem(
        id: 'local-trigger',
        title: l10n.remoteSelfCheckLocalTriggerTitle,
        status: FnthinkSelfCheckStatus.warn,
        detail: l10n.remoteSelfCheckLocalTriggerOff,
        fix: FnthinkSelfCheckFix(
          kind: FnthinkSelfCheckTargetKind.remoteSettings,
          actionLabel: l10n.remoteSelfCheckFixLocalTrigger,
        ),
      ),
    );
  } else if (whitelistEmpty) {
    items.add(
      FnthinkSendSelfCheckItem(
        id: 'local-trigger',
        title: l10n.remoteSelfCheckLocalTriggerTitle,
        status: FnthinkSelfCheckStatus.warn,
        detail: l10n.remoteSelfCheckLocalTriggerEmpty,
        fix: FnthinkSelfCheckFix(
          kind: FnthinkSelfCheckTargetKind.localTriggerFilter,
          actionLabel: l10n.remoteSelfCheckFixWhitelist,
          filterMode: filter.mode,
          filterPackages: filter.packages.toList(),
        ),
      ),
    );
  } else {
    items.add(
      FnthinkSendSelfCheckItem(
        id: 'local-trigger',
        title: l10n.remoteSelfCheckLocalTriggerTitle,
        status: FnthinkSelfCheckStatus.ok,
        detail: l10n.remoteSelfCheckLocalTriggerOn(filter.packages.length),
      ),
    );
  }

  // ── 配对关系与档位 ───────────────────────────────────────────────
  FnthinkPeer? peer = selectedPeer;
  if (peer == null && peerAddress != null && peerAddress.isNotEmpty) {
    // 调用方没传整行时不在本函数里再读库：页面已从 loadPeers 拿到 _peers，
    // 由页面把选中那一行传进来；这里 null 即「本机名单里没有这一台」。
  }
  if (peerAddress == null || peerAddress.isEmpty) {
    items.add(
      FnthinkSendSelfCheckItem(
        id: 'pairing',
        title: l10n.remoteSelfCheckPairingTitle,
        status: FnthinkSelfCheckStatus.blocked,
        detail: l10n.remoteSelfCheckNoPeer,
        fix: FnthinkSelfCheckFix(
          kind: FnthinkSelfCheckTargetKind.peers,
          actionLabel: l10n.remoteSelfCheckFixPeers,
        ),
      ),
    );
  } else if (peer == null) {
    items.add(
      FnthinkSendSelfCheckItem(
        id: 'pairing',
        title: l10n.remoteSelfCheckPairingTitle,
        status: FnthinkSelfCheckStatus.blocked,
        detail: l10n.remoteSelfCheckPeerMissing,
        fix: FnthinkSelfCheckFix(
          kind: FnthinkSelfCheckTargetKind.peers,
          actionLabel: l10n.remoteSelfCheckFixPeers,
        ),
      ),
    );
  } else {
    final order = contract.capabilityLevels;
    final peerRank = order.indexOf(peer.level);
    final wantRank = order.indexOf(level);
    final levelUnknown = wantRank < 0;
    final tooHigh = !levelUnknown && peerRank >= 0 && wantRank > peerRank;
    final String detail;
    final FnthinkSelfCheckStatus status;
    if (levelUnknown) {
      detail = l10n.remoteSelfCheckLevelUnknown;
      status = FnthinkSelfCheckStatus.blocked;
    } else if (tooHigh) {
      detail = l10n.remoteSelfCheckLevelTooHigh(peer.level, level);
      status = FnthinkSelfCheckStatus.warn;
    } else {
      detail = l10n.remoteSelfCheckPairingOk(peer.whoLabel, level);
      status = FnthinkSelfCheckStatus.ok;
    }
    final fix = status == FnthinkSelfCheckStatus.ok
        ? null
        : (peerRank >= 0
              ? FnthinkSelfCheckFix(
                  kind: FnthinkSelfCheckTargetKind.peerDetail,
                  actionLabel: l10n.remoteSelfCheckFixPeerDetail,
                  peer: peer,
                )
              : FnthinkSelfCheckFix(
                  kind: FnthinkSelfCheckTargetKind.peers,
                  actionLabel: l10n.remoteSelfCheckFixPeers,
                ));
    items.add(
      FnthinkSendSelfCheckItem(
        id: 'pairing',
        title: l10n.remoteSelfCheckPairingTitle,
        status: status,
        detail: detail,
        fix: fix,
      ),
    );
    if (!itemKnown && item.isNotEmpty) {
      items.add(
        FnthinkSendSelfCheckItem(
          id: 'item',
          title: l10n.remoteSelfCheckItemTitle,
          status: FnthinkSelfCheckStatus.blocked,
          detail: l10n.remoteSelfCheckItemUnknown(item),
        ),
      );
    }
  }

  // ── 凭据要求 ─────────────────────────────────────────────────────
  final String credentialDetail;
  final FnthinkSelfCheckStatus credentialStatus;
  FnthinkSelfCheckFix? credentialFix;
  if (levelRequiresAuth && !hasCredential) {
    credentialDetail = l10n.remoteSelfCheckCredentialNeededMissing;
    credentialStatus = FnthinkSelfCheckStatus.blocked;
    credentialFix = null; // 就在本页填写，不需要跳转
  } else if (levelRequiresAuth && hasCredential) {
    credentialDetail = l10n.remoteSelfCheckCredentialNeededOk;
    credentialStatus = FnthinkSelfCheckStatus.ok;
  } else if (hasCredential) {
    credentialDetail = l10n.remoteSelfCheckCredentialOptionalOk;
    credentialStatus = FnthinkSelfCheckStatus.ok;
  } else {
    credentialDetail = l10n.remoteSelfCheckCredentialOptionalEmpty;
    credentialStatus = FnthinkSelfCheckStatus.ok;
  }
  items.add(
    FnthinkSendSelfCheckItem(
      id: 'credential',
      title: l10n.remoteSelfCheckCredentialTitle,
      status: credentialStatus,
      detail: credentialDetail,
      fix: credentialFix,
    ),
  );

  // ── 对端在线离线 ─────────────────────────────────────────────────
  if (peerAddress != null && peerAddress.isNotEmpty) {
    FnthinkPeerPresenceResult? presence;
    try {
      presence = await presenceOf?.call();
    } catch (_) {
      presence = null;
    }
    if (presence == null) {
      items.add(
        FnthinkSendSelfCheckItem(
          id: 'presence',
          title: l10n.remoteSelfCheckPresenceTitle,
          status: FnthinkSelfCheckStatus.unknown,
          detail: l10n.remoteSelfCheckPresenceUnread,
        ),
      );
    } else {
      final view = fnthinkPeerPresenceView(
        contract: contract,
        result: presence,
        loading: false,
        peerAddress: peerAddress,
      );
      final line = fnthinkPeerPresenceLine(l10n, view);
      switch (view.kind) {
        case FnthinkPeerPresenceKind.online:
          items.add(
            FnthinkSendSelfCheckItem(
              id: 'presence',
              title: l10n.remoteSelfCheckPresenceTitle,
              status: FnthinkSelfCheckStatus.ok,
              detail: line ?? l10n.remoteSelfCheckPresenceOnline,
            ),
          );
        case FnthinkPeerPresenceKind.offline:
          items.add(
            FnthinkSendSelfCheckItem(
              id: 'presence',
              title: l10n.remoteSelfCheckPresenceTitle,
              status: FnthinkSelfCheckStatus.warn,
              detail:
                  '${line ?? l10n.remoteSelfCheckPresenceOffline}\n${l10n.remoteSelfCheckStillSendable}',
            ),
          );
        case FnthinkPeerPresenceKind.notShared:
        case FnthinkPeerPresenceKind.unknown:
          items.add(
            FnthinkSendSelfCheckItem(
              id: 'presence',
              title: l10n.remoteSelfCheckPresenceTitle,
              status: FnthinkSelfCheckStatus.warn,
              detail:
                  '${line ?? l10n.remoteSelfCheckPresenceUnknown}\n${l10n.remoteSelfCheckStillSendable}',
            ),
          );
        case FnthinkPeerPresenceKind.unavailable:
          items.add(
            FnthinkSendSelfCheckItem(
              id: 'presence',
              title: l10n.remoteSelfCheckPresenceTitle,
              status: FnthinkSelfCheckStatus.unknown,
              detail: l10n.remoteSelfCheckPresenceUnread,
            ),
          );
        case FnthinkPeerPresenceKind.loading:
          items.add(
            FnthinkSendSelfCheckItem(
              id: 'presence',
              title: l10n.remoteSelfCheckPresenceTitle,
              status: FnthinkSelfCheckStatus.unknown,
              detail: l10n.remoteSelfCheckPresenceUnread,
            ),
          );
      }
    }
  }

  // ── 目标机所需权限（协议不提供远端读数）──────────────────────────
  items.add(
    FnthinkSendSelfCheckItem(
      id: 'target-permission',
      title: l10n.remoteSelfCheckTargetPermTitle,
      status: FnthinkSelfCheckStatus.unknown,
      detail: l10n.remoteSelfCheckTargetPermUnknown,
    ),
  );

  return items;
}
