import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/services/fnthink_remote_reason_words.dart';
import 'package:notice_transmit/services/fnthink_remote_settings.dart';
import 'package:notice_transmit/services/fnthink_send_failure_reason.dart';
import 'package:notice_transmit/services/fnthink_send_selfcheck.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final contract = FnthinkContract.readFile();
  final zh = lookupAppLocalizations(const Locale('zh'));
  const address = '8K3FJ6QPTM9WZ4VHNS';
  const peer = FnthinkPeer(
    peerAddress: address,
    publicKey: 'pk-AAAA',
    level: 'L2',
    grantedAt: 1700000000000,
  );
  const lowPeer = FnthinkPeer(
    peerAddress: address,
    publicKey: 'pk-AAAA',
    level: 'L1',
    grantedAt: 1700000000000,
  );
  const rejected = FnthinkSendResult(
    status: FnthinkSendStatus.rejectedCapability,
  );

  group('1.6 发送失败原因细分', () {
    test('非 rejectedCapability ⇒ 原样透传 result.reason / status.name', () {
      expect(
        fnthinkSendFailureReason(
          result: const FnthinkSendResult(
            status: FnthinkSendStatus.transportError,
            reason: 'transport:SocketException',
          ),
          contract: contract,
          peers: const [peer],
          peerAddress: address,
        ),
        'transport:SocketException',
      );
      expect(
        fnthinkSendFailureReason(
          result: const FnthinkSendResult(
            status: FnthinkSendStatus.transportError,
          ),
          contract: contract,
          peers: const [peer],
          peerAddress: address,
        ),
        'transportError',
      );
    });

    test('Webhook 通道 403 ⇒ endpoint-rejected，不误报成未配对', () {
      expect(
        fnthinkSendFailureReason(
          result: rejected,
          contract: contract,
          peers: const [peer],
          peerAddress: address,
          endpointTarget: true,
        ),
        kFnthinkSendEndpointRejectedReason,
      );
    });

    test('名单读失败 / 本机名单没有这台 ⇒ other / send-unpaired', () {
      expect(
        fnthinkSendFailureReason(
          result: rejected,
          contract: contract,
          peers: null,
          peerAddress: address,
        ),
        kFnthinkSendRejectedOtherReason,
      );
      expect(
        fnthinkSendFailureReason(
          result: rejected,
          contract: contract,
          peers: const [],
          peerAddress: address,
        ),
        kFnthinkSendUnpairedReason,
      );
    });

    test('档位高于本机记录 ⇒ send-level-insufficient:<level>', () {
      expect(
        fnthinkSendFailureReason(
          result: rejected,
          contract: contract,
          peers: const [lowPeer],
          peerAddress: address,
          level: 'L2',
          item: 'listener:start',
        ),
        'send-level-insufficient:L2',
      );
    });

    test(
      '动作不在词表 ⇒ send-unknown-item:<item>；词表内 ⇒ send-item-not-granted:<item>',
      () {
        expect(
          fnthinkSendFailureReason(
            result: rejected,
            contract: contract,
            peers: const [peer],
            peerAddress: address,
            level: 'L2',
            item: 'made:up',
          ),
          'send-unknown-item:made:up',
        );
        expect(
          fnthinkSendFailureReason(
            result: rejected,
            contract: contract,
            peers: const [peer],
            peerAddress: address,
            level: 'L2',
            item: 'listener:start',
          ),
          'send-item-not-granted:listener:start',
        );
      },
    );

    test('细分后的码都能在词表里读出环节与下一步', () {
      for (final code in [
        kFnthinkSendEndpointRejectedReason,
        kFnthinkSendRejectedOtherReason,
        kFnthinkSendUnpairedReason,
        'send-level-insufficient:L2',
        'send-unknown-item:made:up',
        'send-item-not-granted:listener:start',
      ]) {
        final body = remoteReasonHelpBody(zh, code);
        expect(body, contains(code), reason: '$code 原始码要折叠进说明');
        expect(body, isNot(contains('还没写过说明')), reason: '$code 应当认识');
      }
    });
  });

  group('1.6 发送前自检（本机可见前置）', () {
    test('本机开关全开 + 对端离线 + 白名单有货 ⇒ 所有项状态与文案正确', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        FnthinkSettings.keyReceiveEnabled: true,
        FnthinkSettings.keyConsentVersion: 1,
        FnthinkRemoteSettings.keyEnabled: true,
        FnthinkRemoteSettings.keyLocalTriggerEnabled: true,
        FnthinkRemoteSettings.keyLocalTriggerMode: 'allow',
        FnthinkRemoteSettings.keyLocalTriggerPackages: '["com.a","com.b"]',
      });
      final items = await runFnthinkSendSelfCheck(
        l10n: zh,
        contract: contract,
        selectedPeer: peer,
        peerAddress: address,
        level: 'L1',
        item: 'listener:start',
        itemKnown: true,
        levelRequiresAuth: false,
        hasCredential: false,
        presenceOf: () async => FnthinkPeerPresenceResult(
          status: FnthinkPollStatus.ok,
          signedWhileUncalibrated: false,
          peers: [
            FnthinkPeerPresence(
              addressCode: address,
              presence: contract.presenceOfflineState,
              ageSeconds: 30,
            ),
          ],
        ),
      );
      final byId = {for (final item in items) item.id: item};
      expect(byId['receive']!.status, FnthinkSelfCheckStatus.ok);
      expect(byId['consent']!.status, FnthinkSelfCheckStatus.ok);
      expect(byId['remote-switch']!.status, FnthinkSelfCheckStatus.ok);
      expect(byId['local-trigger']!.status, FnthinkSelfCheckStatus.ok);
      expect(
        byId['local-trigger']!.detail,
        zh.remoteSelfCheckLocalTriggerOn(2),
      );
      expect(byId['pairing']!.status, FnthinkSelfCheckStatus.ok);
      expect(byId['credential']!.status, FnthinkSelfCheckStatus.ok);
      expect(
        byId['credential']!.detail,
        zh.remoteSelfCheckCredentialOptionalEmpty,
      );
      expect(byId['presence']!.status, FnthinkSelfCheckStatus.warn);
      expect(
        byId['presence']!.detail,
        contains(zh.remoteSelfCheckStillSendable),
      );
      expect(byId['target-permission']!.status, FnthinkSelfCheckStatus.unknown);
      expect(
        byId['target-permission']!.detail,
        zh.remoteSelfCheckTargetPermUnknown,
      );
    });

    test('开关默认关 + 没选设备 + L3 缺凭据 ⇒ 各自标出问题与去处', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final items = await runFnthinkSendSelfCheck(
        l10n: zh,
        contract: contract,
        selectedPeer: null,
        peerAddress: null,
        level: 'L3',
        item: '',
        itemKnown: true,
        levelRequiresAuth: true,
        hasCredential: false,
      );
      final byId = {for (final item in items) item.id: item};
      expect(byId['receive']!.status, FnthinkSelfCheckStatus.warn);
      expect(
        byId['receive']!.fix!.kind,
        FnthinkSelfCheckTargetKind.receiveSettings,
      );
      expect(byId['consent']!.status, FnthinkSelfCheckStatus.blocked);
      expect(
        byId['consent']!.fix!.kind,
        FnthinkSelfCheckTargetKind.receiveSettings,
      );
      expect(byId['remote-switch']!.status, FnthinkSelfCheckStatus.warn);
      expect(
        byId['remote-switch']!.fix!.kind,
        FnthinkSelfCheckTargetKind.remoteSettings,
      );
      expect(byId['local-trigger']!.status, FnthinkSelfCheckStatus.warn);
      expect(byId['pairing']!.status, FnthinkSelfCheckStatus.blocked);
      expect(byId['pairing']!.fix!.kind, FnthinkSelfCheckTargetKind.peers);
      expect(byId['credential']!.status, FnthinkSelfCheckStatus.blocked);
      expect(
        byId['credential']!.detail,
        zh.remoteSelfCheckCredentialNeededMissing,
      );
      expect(byId.containsKey('presence'), isFalse);
    });

    test('本机档位低于本次 + 动作不在词表 ⇒ 档位提醒 + 动作阻断，且可跳对端详情', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        FnthinkSettings.keyReceiveEnabled: true,
        FnthinkSettings.keyConsentVersion: 1,
        FnthinkRemoteSettings.keyEnabled: true,
        FnthinkRemoteSettings.keyLocalTriggerEnabled: true,
        FnthinkRemoteSettings.keyLocalTriggerMode: 'allow',
        FnthinkRemoteSettings.keyLocalTriggerPackages: '["com.a"]',
      });
      final items = await runFnthinkSendSelfCheck(
        l10n: zh,
        contract: contract,
        selectedPeer: lowPeer,
        peerAddress: address,
        level: 'L2',
        item: 'made:up',
        itemKnown: false,
        levelRequiresAuth: true,
        hasCredential: true,
        presenceOf: () async => FnthinkPeerPresenceResult(
          status: FnthinkPollStatus.ok,
          signedWhileUncalibrated: false,
          peers: [
            FnthinkPeerPresence(
              addressCode: address,
              presence: contract.presenceOnlineState,
              ageSeconds: 5,
            ),
          ],
        ),
      );
      final byId = {for (final item in items) item.id: item};
      expect(byId['pairing']!.status, FnthinkSelfCheckStatus.warn);
      expect(
        byId['pairing']!.detail,
        zh.remoteSelfCheckLevelTooHigh('L1', 'L2'),
      );
      expect(byId['pairing']!.fix!.kind, FnthinkSelfCheckTargetKind.peerDetail);
      expect(byId['pairing']!.fix!.peer!.peerAddress, address);
      expect(byId['item']!.status, FnthinkSelfCheckStatus.blocked);
      expect(byId['item']!.detail, zh.remoteSelfCheckItemUnknown('made:up'));
      expect(byId['credential']!.status, FnthinkSelfCheckStatus.ok);
      expect(byId['credential']!.detail, zh.remoteSelfCheckCredentialNeededOk);
      expect(byId['presence']!.status, FnthinkSelfCheckStatus.ok);
    });

    test('对端没共享状态 ⇒ 提醒但标注仍可发送；读取不到 ⇒ 明确说没读到', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        FnthinkSettings.keyReceiveEnabled: true,
        FnthinkSettings.keyConsentVersion: 1,
        FnthinkRemoteSettings.keyEnabled: true,
        FnthinkRemoteSettings.keyLocalTriggerEnabled: true,
        FnthinkRemoteSettings.keyLocalTriggerMode: 'block',
        FnthinkRemoteSettings.keyLocalTriggerPackages: '[]',
      });
      final notShared = await runFnthinkSendSelfCheck(
        l10n: zh,
        contract: contract,
        selectedPeer: peer,
        peerAddress: address,
        level: 'L1',
        item: 'listener:start',
        itemKnown: true,
        levelRequiresAuth: false,
        hasCredential: false,
        presenceOf: () async => const FnthinkPeerPresenceResult(
          status: FnthinkPollStatus.ok,
          signedWhileUncalibrated: false,
          peers: [],
        ),
      );
      final ns = {for (final item in notShared) item.id: item};
      expect(ns['presence']!.status, FnthinkSelfCheckStatus.warn);
      expect(ns['presence']!.detail, contains(zh.remoteSelfCheckStillSendable));

      final unread = await runFnthinkSendSelfCheck(
        l10n: zh,
        contract: contract,
        selectedPeer: peer,
        peerAddress: address,
        level: 'L1',
        item: 'listener:start',
        itemKnown: true,
        levelRequiresAuth: false,
        hasCredential: false,
        presenceOf: null,
      );
      final ur = {for (final item in unread) item.id: item};
      expect(ur['presence']!.status, FnthinkSelfCheckStatus.unknown);
      expect(ur['presence']!.detail, zh.remoteSelfCheckPresenceUnread);
    });
  });
}
