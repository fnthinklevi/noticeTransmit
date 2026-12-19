import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/models/fnthink_inbox_message.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/models/fnthink_pair_request_record.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_receive_coordinator.dart';
import 'package:notice_transmit/services/fnthink_receipt_watchdog.dart';
import 'package:notice_transmit/services/fnthink_receive_loop.dart';
import 'package:notice_transmit/services/fnthink_receiver_service.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:notice_transmit/services/native_channel_invalidator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_setup.dart';

/// 收货链路的接线层（#126 第四片）：能不能开始、为什么不能、现在在跑吗。
///
/// 这一层的价值全在**顺序与零副作用**上：
///  ① 总开关关着 ⇒ 一个请求都不该发，**也不该去向 KeyStore 要一次签名能力**
///     （"功能没开"变成"系统在后台悄悄动钥匙"，是用户最没法接受的那种意外）；
///  ② 五种"起不来"必须分开报（disabled / contract-unavailable / settings-invalid /
///     credential-corrupted / signing-unavailable）—— 它们对应五种不同的用户动作；
///  ③ 已在跑就是幂等：叠第二个循环的表现为同一条 ack 两次、未读数上下跳；
///  ④ 装配出来的那发请求要打到**契约说的那扇门**上（这一条只在真机上验过一次是不够的）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final contractText = File(fnthinkContractFile()).readAsStringSync();
  final contract = FnthinkContract.parse(contractText);
  final endpoints =
      (contract.raw['transport'] as Map<String, Object?>)['endpoints']
          as Map<String, Object?>;
  final defaultHost = endpoints['default']! as String;

  /// 原生安全存储的内存替身（地址码要从这里读）。
  late Map<String, String?> disk;

  final timers = <Timer>[];
  tearDown(() {
    for (final t in timers) {
      t.cancel();
    }
    timers.clear();
    clearNativeChannelStubs();
  });

  void mockSecureStorage() {
    stubNativeChannels(
      onCall: (call) async {
        if (call.method == 'read') {
          return disk[call.arguments['key'] as String];
        }
        if (call.method == 'write') {
          disk[call.arguments['key'] as String] =
              call.arguments['value'] as String?;
          return null;
        }
        if (call.method == 'delete') {
          disk.remove(call.arguments['key'] as String);
          return null;
        }
        return null;
      },
    );
  }

  FnthinkContractLoader goodLoader() =>
      FnthinkContractLoader(readAsset: (_) async => contractText);

  FnthinkIdentitySigner signer(bool ok) => _FakeSigner(ok);

  Future<bool> persist(FnthinkInboxMessage message) async => true;

  FnthinkReceiveCoordinator coordinator({
    required _LoopRecorder recorder,
    FnthinkContractLoader? contracts,
    FnthinkIdentitySigner? signerOverride,
    FnthinkServiceFactory? serviceFactory,
    Future<FnthinkPeerWrite> Function(FnthinkPeer peer)? recordPeer,
    Future<bool> Function(
      String peerAddress, {
      required String level,
      required List<String> items,
      int? revision,
    })?
    updateGrant,
    Future<bool> Function(String peerAddress)? removePeer,
    Future<void> Function({required bool keepAwake, int? afterSeconds})?
    presenceNotice,
    Future<bool> Function(FnthinkInboxMessage message)? recordSent,
    Future<FnthinkRegisterResult> Function(FnthinkLoopSpec spec)?
    registerDevice,
    Future<void> Function(FnthinkPairRequestRecord record)? storePairRequest,
    Future<List<FnthinkPairRequestRecord>> Function()? loadPairRequests,
    Future<int> Function(String requestId)? deletePairRequest,
    Future<int> Function(List<String> requestIds)? deletePairRequests,
    Future<int> Function()? clearPairRequests,
    Future<void> Function({
      required String host,
      required bool reachable,
      required int latencyMs,
    })?
    recordHealth,
    Future<bool> Function({
      required String messageId,
      required String result,
      required int at,
    })?
    recordAck,
    Future<void> Function(String messageId, String receipt)? recordDelivery,
    FnthinkReceiptWatchdog? receiptWatchdog,
  }) => FnthinkReceiveCoordinator(
    contracts: contracts ?? goodLoader(),
    signer: signerOverride ?? signer(true),
    persist: persist,
    recordPeer: recordPeer,
    updateGrant: updateGrant,
    removePeer: removePeer,
    presenceNotice: presenceNotice,
    recordSent: recordSent,
    registerDevice: registerDevice,
    storePairRequest: storePairRequest,
    loadPairRequests: loadPairRequests,
    deletePairRequest: deletePairRequest,
    deletePairRequests: deletePairRequests,
    clearPairRequests: clearPairRequests,
    recordHealth: recordHealth,
    recordAck: recordAck,
    recordDelivery: recordDelivery,
    receiptWatchdog: receiptWatchdog,
    loopFactory: recorder.build,
    serviceFactory: serviceFactory,
  );

  /// 挂口令那一发的假服务器：只记请求、按脚本回话（真接线由服务层那片的两条用例保证）。
  FnthinkServiceFactory armFactory({
    int status = 200,
    String body = '{"armed":true,"expiresAt":1800000300000,"ttlSeconds":300,"serverTime":1800000000000}',
    required List<http.Request> sink,
    List<String>? steps,
  }) =>
      (spec) => FnthinkReceiverService(
        contract: spec.contract,
        baseUri: spec.baseUri,
        signer: spec.signer,
        addressCode: spec.addressCode,
        client: MockClient((req) async {
          sink.add(req);
          steps?.add('request');
          return http.Response(body, status);
        }),
      );

  setUp(() {
    disk = {};
    SharedPreferences.setMockInitialValues({
      'flutter.${'fnthink.consent_version'}': 1,
    });
    mockSecureStorage();
  });

  group('开关与顺序', () {
    test('① 关着 ⇒ disabled：不建循环，也不碰签名能力', () async {
      final probeCalls = <bool>[];
      final rec = _LoopRecorder();
      final result = await coordinator(
        recorder: rec,
        signerOverride: _FakeSigner(true, onProbe: () => probeCalls.add(true)),
      ).startIfEnabled();
      expect(result.started, isFalse);
      expect(result.reason, 'disabled');
      expect(rec.builds, 0);
      expect(probeCalls, isEmpty, reason: '功能没开就不该去动 KeyStore');
    });

    test('② 开着且一切就绪 ⇒ started，地址与地址码都按契约与本机来', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final c = coordinator(recorder: rec);
      final result = await c.startIfEnabled();
      expect(result.started, isTrue);
      expect(result.reason, 'started');
      expect(rec.builds, 1);
      expect(rec.specs.single.baseUri.toString(), 'https://$defaultHost');
      expect(
        rec.specs.single.addressCode.length,
        contract.identityLength('addressCode'),
      );
      expect(c.isRunning, isTrue);
    });

    test('③ 已在跑就是幂等：不会叠出第二个循环', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      final again = await c.startIfEnabled();
      expect(again.reason, 'already-running');
      expect(again.started, isTrue);
      expect(rec.builds, 1);
    });

    test('stop 之后可以再起（这次是一个新循环）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      c.stop();
      expect(c.isRunning, isFalse);
      await c.startIfEnabled();
      expect(rec.builds, 2);
    });
  });

  group('五种"起不来"分开报', () {
    test('契约不可用 ⇒ contract-unavailable，且原话带出来', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final result = await coordinator(
        recorder: rec,
        contracts: FnthinkContractLoader(
          readAsset: (_) async => throw StateError('asset 不在'),
        ),
      ).startIfEnabled();
      expect(result.started, isFalse);
      expect(result.reason, startsWith('contract-unavailable'));
      expect(rec.builds, 0);
    });

    test('服务地址是坏值 ⇒ settings-invalid（备份恢复灌回来的那种）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${FnthinkSettings.keyHost}': 'not a host/',
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final result = await coordinator(recorder: rec).startIfEnabled();
      expect(result.reason, startsWith('settings-invalid'));
      expect(rec.builds, 0);
    });

    test('本机地址码存量坏掉 ⇒ credential-corrupted（不自动换一枚）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      disk['fnthink.address_code'] = 'ILOU 不是合法字母表';
      final rec = _LoopRecorder();
      final result = await coordinator(recorder: rec).startIfEnabled();
      expect(result.reason, startsWith('credential-corrupted'));
      expect(
        disk['fnthink.address_code'],
        'ILOU 不是合法字母表',
        reason: '换一枚会让别人白名单里那一条指向一台不再存在的设备',
      );
      expect(rec.builds, 0);
    });

    test('签名取不到 ⇒ signing-unavailable（身份问题，不是网络问题）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final result = await coordinator(
        recorder: rec,
        signerOverride: signer(false),
      ).startIfEnabled();
      expect(result.reason, 'signing-unavailable');
      expect(rec.builds, 0);
    });
  });

  group('手动收取', () {
    test('关着 ⇒ 没跑成（skipReason=disabled），且不因为"用户点了按钮"就绕过开关', () async {
      final rec = _LoopRecorder();
      final round = await coordinator(recorder: rec).receiveOnce();
      expect(round.report, isNull);
      expect(round.skipReason, 'disabled');
      expect(rec.builds, 0);
    });

    test('开着 ⇒ 交回这一轮的账目；上一轮还在途时交回的是"整轮跳过"', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      // start 已经把第一轮排出去，它此刻还在途（④ 那条判据在这里正好被看到）：
      // 手动那一下不该悄悄什么都不做，也不该叠出第二个循环 —— 它拿回的是 skipped 这份账，
      // 而界面上可以说"正在收，这一轮的结局马上见"。
      final whileBusy = await c.receiveOnce();
      expect(whileBusy.report, isNotNull);
      expect(whileBusy.report!.skipped, isTrue);
      expect(whileBusy.report!.reason, 'round-in-progress');
      expect(rec.builds, 1, reason: '手动那一下不叠第二个循环');

      // 等第一轮真的跑完，再点一下：这一次是货真价实的一轮。
      await pumpEventQueue();
      final idle = await c.receiveOnce();
      expect(idle.report, isNotNull);
      expect(idle.report!.skipped, isFalse);
      expect(rec.polls, greaterThanOrEqualTo(2));
    });

    test('没起过就直接手动收取 ⇒ 顺手按开关装配一次（不静默什么都不做）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final report = await coordinator(recorder: rec).receiveOnce();
      expect(report, isNotNull);
      expect(rec.builds, 1);
    });

    test('落库失败条数落盘：lastPersistFailed 读得到，下一轮成功归零', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()
        ..pollMessages = [
          const FnthinkDelivered(
            messageId: 'm_1',
            type: 'notice',
            item: '',
            title: '机箱温度',
            body: '温度 63 度',
            sender: '8K3FJ6QPTM9WZ4VHNS',
          ),
        ]
        ..persistFails = true;
      final c = coordinator(recorder: rec);

      await c.receiveOnce();
      await pumpEventQueue();
      expect(
        await c.lastPersistFailed(),
        1,
        reason: '落库失败只留在这一轮的 summary 里 ⇒ 用户永远不知道有消息可能已经丢了',
      );

      rec.persistFails = false;
      await c.receiveOnce();
      await pumpEventQueue();
      expect(
        await c.lastPersistFailed(),
        0,
        reason: '下一轮成功必须把警告归零，否则"可能丢失"会一直挂着',
      );
    });
  });

  group('续排闹钟 presenceNotice（T33 第二片 / §4-9 片1b）', () {
    // 这一族只钉**调用形状**：什么时候说"还要醒"、什么时候说"停"、以及它失败时不许拖累主路。
    // 秒数的作者在 `test/services/fnthink_presence_scheduler_test.dart`（那边喂的是改过数值的
    // 契约副本），这里一个字都不重复 —— 重复一份断言等于给同一个数找两个作者。
    test('跑完一轮就续排（失败的那一轮同样要续：一次抖动不该弄丢这台叫醒自己的机会）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final notices = <bool>[];
      final rec = _LoopRecorder();
      final c = coordinator(
        recorder: rec,
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async =>
            notices.add(keepAwake),
      );

      await c.receiveOnce();
      await pumpEventQueue();
      expect(
        notices,
        isNotEmpty,
        reason: '一轮结束却没人续排 ⇒ 这一台从此只靠前台那颗循环；进程被杀就再没人取货',
      );
      expect(notices.every((k) => k), isTrue);

      notices.clear();
      rec.pollStatus = FnthinkPollStatus.transportError;
      await c.receiveOnce();
      await pumpEventQueue();
      expect(
        notices,
        isNotEmpty,
        reason: 'transportError / 429 说明路还活着只是这次没取到；在这里停下等于永久撤闹钟',
      );
      expect(notices.every((k) => k), isTrue);
    });

    test('起不来（开关关着）⇒ 撤掉闹钟，而不是留着一颗会空跑的', () async {
      final notices = <bool>[];
      final rec = _LoopRecorder();

      final result = await coordinator(
        recorder: rec,
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async =>
            notices.add(keepAwake),
      ).startIfEnabled();

      expect(result.reason, 'disabled');
      expect(
        notices,
        [false],
        reason:
            '界面上写着"收货是关着的"而闹钟还在响 —— 被杀之后那一轮会起引擎、什么也不动，'
            '白耗一次唤醒与流量',
      );
    });

    test('stop() 同样撤（关掉接收与开关早退是同一个口径）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final notices = <bool>[];
      final rec = _LoopRecorder();
      final c = coordinator(
        recorder: rec,
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async =>
            notices.add(keepAwake),
      );
      await c.startIfEnabled();
      notices.clear();

      c.stop();
      await pumpEventQueue();

      expect(notices, [false]);
    });

    test('续排那一发失败 ⇒ 不拖累收货，也不静默：日志里必须看得见', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final logs = <String>[];
      final originalPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) logs.add(message);
      };
      addTearDown(() => debugPrint = originalPrint);

      final rec = _LoopRecorder();
      final c = coordinator(
        recorder: rec,
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async =>
            throw StateError('模拟：通道那头没人接'),
      );

      final report = await c.receiveOnce();
      await pumpEventQueue();

      expect(report, isNotNull);
      expect(
        rec.polls,
        greaterThan(0),
        reason:
            '旁路失败不许把主路带下去：这是"拿主路给旁路陪葬"那类缺陷的形状。'
            '这里看的是"那一轮真发出去了"，不看它的账目 —— 账目由循环那片自己钉，'
            '而且 start 之后手动那一下可能撞上在途的那一轮（skipped），那不是本条要答的题',
      );
      expect(
        logs.where((l) => l.contains('续排闹钟没送到')),
        isNotEmpty,
        reason: '不抛是对的，但也不许悄悄吞 —— 排查"闹钟为什么没响"时这一行是唯一的线索',
      );
    });

    test('这台没装配续排链路（hook 为 null）⇒ 收货照常，不崩', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final round = await coordinator(recorder: rec).receiveOnce();
      expect(round.report, isNotNull);
      expect(rec.builds, 1);
    });
  });

  group('装配的端到端形状', () {
    test('T192：生产装配不再传用户档位，内核固定落回契约 default', () {
      // 滑杆下线后 spec 里已经没有「用户选的那一档」；这里钉的是接线：
      // 内核必须拿契约 default，而不是某个写死的数或旧 prefs 里的残留。
      final service = buildFnthinkReceiveService(
        FnthinkLoopSpec(
          contract: contract,
          baseUri: Uri.https(defaultHost, ''),
          addressCode: 'AAAABBBBCCCCDDDDEEEE',
          signer: signer(true),
          persist: (_) async => true,
        ),
      );
      expect(service.kernel.steadyPollSeconds, contract.pollIntervalSeconds);
    });

    test('④ 第一发打到契约说的那扇门上（https + host + apiPaths.poll）', () async {
      final asked = <String>[];
      final loop = buildFnthinkReceiveLoop(
        FnthinkLoopSpec(
          contract: contract,
          baseUri: Uri.https(defaultHost, ''),
          addressCode: 'AAAABBBBCCCCDDDDEEEE',
          signer: signer(true),
          persist: (_) async => true,
          client: _FakeClient(asked),
        ),
      );
      final report = await loop.runOnce();
      expect(report.status, FnthinkPollStatus.ok);
      expect(asked, [
        'https://$defaultHost${contract.apiPath('poll')}',
      ], reason: '路径的唯一出处是契约 transport.apiPaths，这里没有第二份可拼');
    });
  });

  group('挂口令那一发 publishPairingCode（T42 第二片）', () {
    const pairingCode = '7A9QKM3PTVWXRBNSFGH4';

    test('开关关着也挂得出去：配对是接收的前置，不是它的后果', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 没有 receive_enabled ⇒ 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
      );
      final result = await c.publishPairingCode(pairingCode);
      expect(result.ok, isTrue, reason: '用开关挡住挂口令，用户就没有第二条路把两台设备连起来了');
      expect(asked.single.url.path, contract.apiPath('pairArm'));
      // 挂口令不该顺手把收货循环也起来 —— 那是替用户点了"开始接收"。
      expect(c.isRunning, isFalse);
    });

    test('前置不满足时一句都没离机，且各有各的原话', () async {
      final asked = <http.Request>[];

      final noContract = coordinator(
        recorder: _LoopRecorder(),
        contracts: FnthinkContractLoader(readAsset: (_) async => '{ 坏 JSON'),
        serviceFactory: armFactory(sink: asked),
      );
      expect(
        (await noContract.publishPairingCode(pairingCode)).reason,
        startsWith('contract-unavailable'),
      );

      SharedPreferences.setMockInitialValues({
        FnthinkSettings.keyHost: 'a b/c',
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final badHost = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
      );
      expect(
        (await badHost.publishPairingCode(pairingCode)).reason,
        startsWith('settings-invalid'),
      );

      // 把服务地址放回好值：判定顺序本身就是判据（设置先于签名探测），
      // 上一小步留下的坏值会把 signing-unavailable 遮成 settings-invalid。
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final cannotSign = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked),
      );
      expect(
        (await cannotSign.publishPairingCode(pairingCode)).reason,
        'signing-unavailable',
        reason: '身份问题被说成"连接失败"，用户就会去检查一直好好的网络',
      );

      expect(asked, isEmpty, reason: '这几种都不该发出一个字节：前置判定没过时发出去只会换回一句同形的 403');
    });

    test('服务器没回过期时间 ⇒ 结果不 ok（界面据此不许说"已挂出"）', () async {
      SharedPreferences.setMockInitialValues({
        FnthinkSettings.keyReceiveEnabled: true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: '{"serverTime":1800000000000}',
        ),
      );
      expect(
        (await c.publishPairingCode(pairingCode)).ok,
        isFalse,
        reason:
            '"本机记下了"与"服务器收下了"是两件事；把前者说成后者，'
            '对端扫码只会拿到"口令不存在"，而这一台界面上写着已挂出',
      );
    });
  });

  group('T116 配对请求落账：三面共用的那一份账（发起即落、结论即落）', () {
    /// 一张内存版的 `fnthink_pair_requests`：**按 id 覆盖**（与 `ConflictAlgorithm.replace`
    /// 同一条语义）。用 List 累加会让用例在"同一条写了两次"上假绿，而生产里那是一行。
    late Map<String, FnthinkPairRequestRecord> ledger;

    coordinatorWithLedger({
      _LoopRecorder? recorder,
      FnthinkServiceFactory? serviceFactory,
    }) {
      ledger = {};
      return coordinator(
        recorder: recorder ?? _LoopRecorder(),
        serviceFactory: serviceFactory,
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
      );
    }

    const pairBody =
        '{"requestId":"pr_9","status":"pending",'
        '"expiresAt":1800000300000,"serverTime":1800000000000}';

    test('发起那一刻就落一条 out：不等对面、也不等新服务端', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final c = coordinatorWithLedger(
        serviceFactory: armFactory(sink: <http.Request>[], body: pairBody),
      );
      final result = await c.pairWithDevice(
        targetAddressCode: '7YD4RKQPBM8XZ3VHNT',
        pairingCode: 'A' * 20,
        level: 'L1',
      );
      expect(result.ok, isTrue);
      final row = ledger['pr_9'];
      expect(row, isNotNull, reason: '发起成功却没落账 ⇒ 那一格要等服务器版本够新才有东西');
      expect(row!.outgoing, isTrue);
      expect(row.peerAddress, '7YD4RKQPBM8XZ3VHNT');
      expect(row.status, 'pending');
      expect(row.settled, isFalse, reason: '没结论的记录不该出现在「配对历史」那一格里');
      expect(c.outgoingPairRequests.map((r) => r.requestId), ['pr_9']);
      expect(c.pairRequestHistory, isEmpty);
    });

    test('本机点了同意 ⇒ 那一条带着结论落账，并出现在历史里', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      const request = FnthinkPairRequest(
        requestId: 'pr_9',
        requester: '8KMNPQRSTVWX999777',
        requesterPublicKey: 'AAAA',
        level: 'L1',
      );
      final c = coordinatorWithLedger(
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body:
              '{"requestId":"pr_9","status":"approved","grantedLevel":"L1",'
              '"serverTime":1800000000000}',
        ),
      );
      final answer = await c.confirmPairing(request: request, approve: true);
      expect(answer.result.ok, isTrue);
      final row = ledger['pr_9']!;
      expect(row.incoming, isTrue, reason: '这一条的主语是"别人请求配对我"');
      expect(row.peerAddress, '8KMNPQRSTVWX999777');
      expect(row.status, 'approved');
      expect(row.changedAt, greaterThan(0));
      expect(c.pairRequestHistory.map((r) => r.requestId), ['pr_9']);
    });

    test('本机点了拒绝也要落账 —— 拒绝是一个结论，不是"列表里悄悄少一条"', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      const request = FnthinkPairRequest(
        requestId: 'pr_8',
        requester: '8KMNPQRSTVWX999777',
        requesterPublicKey: 'AAAA',
        level: 'L1',
      );
      final c = coordinatorWithLedger(
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body:
              '{"requestId":"pr_8","status":"denied","grantedLevel":"L1",'
              '"serverTime":1800000000000}',
        ),
      );
      await c.confirmPairing(request: request, approve: false);
      expect(ledger['pr_8']!.status, 'denied');
      expect(ledger['pr_8']!.settled, isTrue);
    });

    test('答复没成 ⇒ 那一条一个字节都不落（"被拒了"与"没答上"是两件事）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      const request = FnthinkPairRequest(
        requestId: 'pr_7',
        requester: '8KMNPQRSTVWX999777',
        requesterPublicKey: 'AAAA',
        level: 'L1',
      );
      final c = coordinatorWithLedger(
        serviceFactory: armFactory(
          sink: <http.Request>[],
          status: 403,
          body: '{"receipt":"rejected_unsigned"}',
        ),
      );
      final answer = await c.confirmPairing(request: request, approve: true);
      expect(answer.result.ok, isFalse);
      expect(
        ledger,
        isEmpty,
        reason: '答复没成却写了一条 approved，等于替用户在本机造一个服务端从没受理过的结论',
      );
    });

    test('一轮 poll 带回的终态立刻落盘（服务端剪掉它之前先接住）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()
        ..pollSentPairRequests = [
          const FnthinkSentPairRequest(
            requestId: 'pr_6',
            target: '7YD4RKQPBM8XZ3VHNT',
            status: 'denied',
            state: FnthinkPairRequestState.denied,
            level: 'L1',
            createdAt: 1780000000000,
            expiresAt: 1780000300000,
            statusAt: 1780000060000,
          ),
        ];
      final c = coordinatorWithLedger(recorder: rec);
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(ledger['pr_6']!.settled, isTrue);
      expect(ledger['pr_6']!.changedAt, 1780000060000);
      expect(c.pairRequestHistory.map((r) => r.requestId), [
        'pr_6',
      ], reason: '对面拒绝的这条该在「配对历史」里，而不是继续挂在「已发起」里说"还在等"');
      expect(c.outgoingPairRequests, isEmpty);
    });

    test('入口行那句"你在等对面 N"与那一格读的是同一份（不许两处各数一遍）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()
        ..pollSentPairRequests = [
          const FnthinkSentPairRequest(
            requestId: 'pr_a',
            target: '7YD4RKQPBM8XZ3VHNT',
            status: 'pending',
            state: FnthinkPairRequestState.pending,
            level: 'L1',
            createdAt: 1780000000000,
            expiresAt: 1780000300000,
            statusAt: 0,
          ),
          const FnthinkSentPairRequest(
            requestId: 'pr_b',
            target: '7YD4RKQPBM8XZ3VHNT',
            status: 'approved',
            state: FnthinkPairRequestState.approved,
            level: 'L1',
            createdAt: 1780000100000,
            expiresAt: 1780000400000,
            statusAt: 1780000150000,
          ),
        ];
      final c = coordinatorWithLedger(recorder: rec);
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(c.outgoingPairRequestsWaiting, c.outgoingPairRequests.length);
      expect(
        c.outgoingPairRequestsWaiting,
        1,
        reason:
            '两条里只有一条还没结论；把结论那条也数进去，入口行就会说"你在等 2 条"，'
            '而进去只看见 1 行',
      );
    });

    test('没装配落库链路时不许炸（退回 T110 那两片的内存账）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: <http.Request>[], body: pairBody),
      );
      final result = await c.pairWithDevice(
        targetAddressCode: '7YD4RKQPBM8XZ3VHNT',
        pairingCode: 'A' * 20,
        level: 'L1',
      );
      expect(result.ok, isTrue);
      expect(c.outgoingPairRequests, isEmpty);
      await c.reloadPairLedger();
      expect(c.pairRequestHistory, isEmpty);
    });
  });

  // R354：配对历史管理（长按单删 / 多选批量删 / 全部清空）的协调者写口。
  // 三条口都必须「先删表、再重读 `_pairLedger`」，否则界面上的行不会消失。
  group('配对请求账的删除口（R354）', () {
    FnthinkPairRequestRecord historyRow(
      String id, {
      String status = 'approved',
      int changedAt = 100,
    }) => outgoingPairRequest(
      requestId: id,
      target: 'PEER${id.toUpperCase()}'.padRight(18, '0'),
      updatedAt: 1,
      level: 'L1',
      status: status,
      createdAt: 1,
      changedAt: changedAt,
    );

    Map<String, FnthinkPairRequestRecord> seedLedger() => {
      'pr_1': historyRow('pr_1'),
      'pr_2': historyRow('pr_2', status: 'denied', changedAt: 200),
      'pr_3': historyRow('pr_3'),
    };

    test('按 request_id 删单条：调删除钩子一次，并重读账本把那一行拿掉', () async {
      final ledger = seedLedger();
      final calls = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
        deletePairRequest: (id) async {
          calls.add(id);
          return ledger.remove(id) == null ? 0 : 1;
        },
      );
      final removed = await c.deletePairRequestRecord('pr_1');
      expect(removed, 1);
      expect(calls, ['pr_1']);
      expect(c.pairRequestHistory.map((r) => r.requestId), [
        'pr_2',
        'pr_3',
      ], reason: '只删表不重读 ⇒ 页面上那条还挂着；重读是写口的一部分');
    });

    test('按 id 列表批删：去重后只发一次，删掉选中的并刷新账本', () async {
      final ledger = seedLedger();
      final batches = <List<String>>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
        deletePairRequests: (ids) async {
          batches.add(ids);
          var removed = 0;
          for (final id in ids) {
            if (ledger.remove(id) != null) removed++;
          }
          return removed;
        },
      );
      expect(await c.deletePairRequestRecords(const []), 0);
      expect(batches, isEmpty, reason: '空选不该发一次空批删');
      final removed = await c.deletePairRequestRecords(const [
        'pr_1',
        'pr_2',
        'pr_1',
      ]);
      expect(removed, 2);
      expect(batches, hasLength(1));
      expect(batches.single, hasLength(2));
      expect(batches.single, containsAll(<String>['pr_1', 'pr_2']));
      expect(c.pairRequestHistory.map((r) => r.requestId), ['pr_3']);
    });

    test('全部清空：只清已结论历史并重读账本；待确认行保留，已清掉的历史不被下一轮带回来', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final ledger = seedLedger()
        ..['pr_wait'] = outgoingPairRequest(
          requestId: 'pr_wait',
          target: 'PEERPR_WAIT'.padRight(18, '0'),
          updatedAt: 1,
          level: 'L1',
          status: 'pending',
          createdAt: 1,
        );
      final rec = _LoopRecorder();
      var clears = 0;
      var touchedSingleOrBatch = false;
      final c = coordinator(
        recorder: rec,
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
        deletePairRequest: (_) async {
          touchedSingleOrBatch = true;
          return 0;
        },
        deletePairRequests: (_) async {
          touchedSingleOrBatch = true;
          return 0;
        },
        clearPairRequests: () async {
          clears++;
          final before = ledger.length;
          ledger.removeWhere((_, record) => record.settled);
          return before - ledger.length;
        },
      );
      await c.reloadPairLedger();
      expect(await c.clearPairRequestLedger(), 3);
      expect(clears, 1);
      expect(touchedSingleOrBatch, isFalse);
      expect(c.pairRequestHistory, isEmpty);
      expect(c.outgoingPairRequests.map((r) => r.requestId), ['pr_wait']);
      rec.pollSentPairRequests = [
        const FnthinkSentPairRequest(
          requestId: 'pr_1',
          target: 'PEERPR_1',
          status: 'approved',
          state: FnthinkPairRequestState.approved,
          level: 'L1',
          createdAt: 1,
          expiresAt: 400,
          statusAt: 100,
        ),
        const FnthinkSentPairRequest(
          requestId: 'pr_wait',
          target: 'PEERPR_WAIT',
          status: 'pending',
          state: FnthinkPairRequestState.pending,
          level: 'L1',
          createdAt: 1,
          expiresAt: 400,
          statusAt: 0,
        ),
      ];
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(
        c.pairRequestHistory,
        isEmpty,
        reason: '服务端 sentFor 每条 poll 都回含终态；清空后不压住已删 id ⇒ 下一轮又写回历史',
      );
      expect(c.outgoingPairRequests.map((r) => r.requestId), ['pr_wait']);
    });

    test('删掉的历史不会被下一轮 poll 再灌回来（发出方终态每条 poll 都会重发）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final ledger = seedLedger();
      final rec = _LoopRecorder();
      final c = coordinator(
        recorder: rec,
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
        deletePairRequest: (id) async => ledger.remove(id) == null ? 0 : 1,
      );
      await c.reloadPairLedger();
      expect(await c.deletePairRequestRecord('pr_1'), 1);
      expect(c.pairRequestHistory.map((r) => r.requestId), ['pr_2', 'pr_3']);
      rec.pollSentPairRequests = [
        const FnthinkSentPairRequest(
          requestId: 'pr_1',
          target: 'PEERPR_1',
          status: 'approved',
          state: FnthinkPairRequestState.approved,
          level: 'L1',
          createdAt: 1,
          expiresAt: 400,
          statusAt: 100,
        ),
      ];
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(c.pairRequestHistory.map((r) => r.requestId), ['pr_2', 'pr_3']);
      expect(
        ledger.containsKey('pr_1'),
        isFalse,
        reason: '删掉的历史被下一轮 poll 写回表里，用户会看见那条记录自己复活',
      );
    });

    test('删除记在偏好里：换一个协调者实例重开，删掉的那条也不会被 poll 带回来', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final ledger = seedLedger();
      final first = coordinator(
        recorder: _LoopRecorder(),
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
        deletePairRequests: (ids) async {
          var removed = 0;
          for (final id in ids) {
            if (ledger.remove(id) != null) removed++;
          }
          return removed;
        },
      );
      await first.reloadPairLedger();
      expect(await first.deletePairRequestRecords(const ['pr_1', 'pr_2']), 2);
      expect(first.pairRequestHistory.map((r) => r.requestId), ['pr_3']);
      final rec = _LoopRecorder()
        ..pollSentPairRequests = [
          const FnthinkSentPairRequest(
            requestId: 'pr_1',
            target: 'PEERPR_1',
            status: 'approved',
            state: FnthinkPairRequestState.approved,
            level: 'L1',
            createdAt: 1,
            expiresAt: 400,
            statusAt: 100,
          ),
          const FnthinkSentPairRequest(
            requestId: 'pr_2',
            target: 'PEERPR_2',
            status: 'denied',
            state: FnthinkPairRequestState.denied,
            level: 'L1',
            createdAt: 1,
            expiresAt: 400,
            statusAt: 200,
          ),
          const FnthinkSentPairRequest(
            requestId: 'pr_3',
            target: 'PEERPR_3',
            status: 'approved',
            state: FnthinkPairRequestState.approved,
            level: 'L1',
            createdAt: 1,
            expiresAt: 400,
            statusAt: 100,
          ),
        ];
      final second = coordinator(
        recorder: rec,
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
      );
      await second.startIfEnabled();
      await pumpEventQueue();
      expect(second.pairRequestHistory.map((r) => r.requestId), ['pr_3']);
      expect(ledger.keys.toSet(), <String>{'pr_3'});
    });

    test('删除失败要抛回页面且保留上一份账（不假装删掉了）', () async {
      final ledger = seedLedger();
      final c = coordinator(
        recorder: _LoopRecorder(),
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
        deletePairRequest: (_) async => throw StateError('disk full'),
      );
      await c.reloadPairLedger();
      expect(c.pairRequestHistory, hasLength(3));
      await expectLater(
        c.deletePairRequestRecord('pr_1'),
        throwsA(isA<StateError>()),
      );
      expect(c.pairRequestHistory.map((r) => r.requestId), [
        'pr_1',
        'pr_2',
        'pr_3',
      ]);
    });

    test('没装配删除钩子时三个口都是空操作（不炸，也不动账本）', () async {
      final ledger = seedLedger();
      final c = coordinator(
        recorder: _LoopRecorder(),
        storePairRequest: (record) async => ledger[record.requestId] = record,
        loadPairRequests: () async => ledger.values.toList(),
      );
      await c.reloadPairLedger();
      expect(await c.deletePairRequestRecord('pr_1'), 0);
      expect(await c.deletePairRequestRecords(const ['pr_1', 'pr_2']), 0);
      expect(await c.clearPairRequestLedger(), 0);
      expect(c.pairRequestHistory, hasLength(3));
    });
  });

  group('答复一条配对请求 confirmPairing（T42 第四片）', () {
    const request = FnthinkPairRequest(
      requestId: 'pr_9',
      requester: '8KMNPQRSTVWX999777',
      requesterPublicKey: 'AAAA',
      level: 'L1',
    );

    String ackBody(String decision) =>
        '{"requestId":"pr_9","status":"$decision","grantedLevel":"L1",'
        '"serverTime":1800000000000}';

    test('同意那一发写给对端，且总开关关着也能答复', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 接收开关 = 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: ackBody(contract.pairConfirmApproveDecision),
        ),
      );
      final result = await c.confirmPairing(request: request, approve: true);
      expect(result.ok, isTrue);
      final fields = jsonDecode(asked.single.body)['fields']! as Map;
      expect(
        fields['target'],
        request.requester,
        reason: '授权给谁就写给谁；写成本机等于替别人答复，服务端只会拦下来',
      );
      expect(asked.single.url.path, contract.apiPath('pairConfirm'));
      expect(
        c.isRunning,
        isFalse,
        reason: '答复一条请求不该顺手把收货循环起开 —— 那是替用户点了"开始接收"',
      );
    });

    test('前置不满足时一句都不发', () async {
      final asked = <http.Request>[];
      final cannotSign = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked),
      );
      expect(
        (await cannotSign.confirmPairing(
          request: request,
          approve: false,
        )).reason,
        'signing-unavailable',
      );
      expect(asked, isEmpty);
    });

    test('契约给出第三个答复词 ⇒ 那一发不会带着猜出来的"拒绝"离机', () async {
      final threeWay = FnthinkContractLoader(
        readAsset: (_) async {
          final raw = jsonDecode(contractText) as Map<String, Object?>;
          (raw['clientEvents']! as Map)['pairConfirm'] = {
            ...((raw['clientEvents']! as Map)['pairConfirm']! as Map),
            'decisions': ['approved', 'denied', 'maybe'],
          };
          return jsonEncode(raw);
        },
      );
      final asked = <http.Request>[];
      final ambiguous = coordinator(
        recorder: _LoopRecorder(),
        contracts: threeWay,
        serviceFactory: armFactory(sink: asked),
      );
      // 这里有**两道**闸：契约 validate 先拒绝这份改过的契约（今日就是它挡住的，
      // reason 是 contract-unavailable）；真走到 confirmPairing 也会因"拒绝是哪一个词"
      // 有二义而抛。两道都不许变成"随便挑一个签出去" ⇒ 断言的是**没发出去 + 说得出原因**。
      final result = await ambiguous.confirmPairing(
        request: request,
        approve: false,
      );
      expect(asked, isEmpty);
      expect(result.ok, isFalse);
      expect(result.reason, isNotNull);
    });
  });

  group('配对后改权限 updatePeerGrant（T174）', () {
    const peer = FnthinkPeer(
      peerAddress: '8KMNPQRSTVWX999777',
      publicKey: 'AAAA',
      level: 'L2',
      grantedAt: 1780000000000,
      items: ['alert:ring'],
    );

    FnthinkServiceFactory grantFactory({
      required List<http.Request> sink,
      String body =
          '{"updated":true,"level":"L2","items":["alert:ring"],"revision":2,'
          '"serverTime":1800000000000}',
      int status = 200,
    }) =>
        (spec) => FnthinkReceiverService(
          contract: spec.contract,
          baseUri: spec.baseUri,
          signer: spec.signer,
          addressCode: spec.addressCode,
          client: MockClient((req) async {
            sink.add(req);
            return http.Response(body, status);
          }),
        );

    test('服务端认下之后，本机按**服务端回的那份**写（不是本机发出去的那份）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      List<String>? writtenItems;
      String? writtenLevel;
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: grantFactory(sink: asked),
        updateGrant:
            (address, {required level, required items, int? revision}) async {
              writtenItems = items;
              writtenLevel = level;
              return true;
            },
      );
      final change = await c.updatePeerGrant(
        peer,
        items: const ['alert:ring', 'notification'],
      );
      expect(change.ok, isTrue);
      expect(change.wrote, isTrue);
      final fields = jsonDecode(asked.single.body)['fields']! as Map;
      expect(fields['target'], peer.peerAddress);
      expect(asked.single.url.path, contract.apiPath('pairGrantUpdate'));
      expect(writtenLevel, 'L2');
      expect(writtenItems, [
        'alert:ring',
      ], reason: '服务端哪天收紧/去重时本机要跟着它走，否则屏幕显示一份它并不认的清单');
    });

    test('updated:false ⇒ 本机一个字都不写（关系不在服务端了）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      var wrote = false;
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: grantFactory(
          sink: <http.Request>[],
          body: '{"updated":false,"serverTime":1800000000000}',
        ),
        updateGrant:
            (address, {required level, required items, int? revision}) async {
              wrote = true;
              return true;
            },
      );
      final change = await c.updatePeerGrant(peer, items: const []);
      expect(change.ok, isFalse);
      expect(change.reason, 'pair-grant-update-not-found');
      expect(wrote, isFalse, reason: '服务端没认，本机写下去就是两份互相矛盾的授权');
    });

    test('词表外的项在签名之前就拦下，一个字节都不发', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: grantFactory(sink: asked),
        updateGrant: (
          address, {
          required level,
          required items,
          int? revision,
        }) async => true,
      );
      final change = await c.updatePeerGrant(
        peer,
        items: const ['not-an-item'],
      );
      expect(change.ok, isFalse);
      expect(change.reason, 'unknown-item:not-an-item');
      expect(asked, isEmpty);
    });

    test('服务端认了而本机没写成 ⇒ 说破（skipped=writeFailed），不冒充成功', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: grantFactory(sink: <http.Request>[]),
        updateGrant:
            (address, {required level, required items, int? revision}) async {
              throw StateError('disk full');
            },
      );
      final change = await c.updatePeerGrant(peer, items: const ['alert:ring']);
      expect(change.result.ok, isTrue);
      expect(change.ok, isFalse);
      expect(change.skipped, FnthinkPeerSkip.writeFailed);
    });
  });

  group('待确认列表与本机名单（T42 第五片）', () {
    FnthinkPairRequest req(
      String level, {
      String id = 'pr_9',
      String name = '',
    }) => FnthinkPairRequest(
      requestId: id,
      requester: '8KMNPQRSTVWX999777',
      requesterPublicKey: 'AAAA',
      level: level,
      peerName: name,
    );

    String confirmBody({String? decision, String? grantedLevel}) =>
        '{"requestId":"pr_9",'
        '"status":"${decision ?? contract.pairConfirmApproveDecision}",'
        '"grantedLevel":${grantedLevel == null ? 'null' : '"$grantedLevel"'},'
        '"serverTime":1800000000000}';

    /// 从签出去的那一发里把**载荷**取回来（`fields.body` 是 json 字符串，套两层）。
    Map<String, Object?> sentPayload(http.Request request) => jsonDecode(
      (jsonDecode(request.body)['fields']! as Map)['body']! as String,
    ) as Map<String, Object?>;

    test('名单里那一行记的是服务端回的档位，不是本机刚发出去的那一档', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        // 本机发的是 L2（对方就要 L2），服务端那侧还有一道自己的封顶，回的是 L1。
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: 'L1'),
        ),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(request: req('L2'), approve: true);
      expect(answer.ok, isTrue);
      expect(answer.wrote, FnthinkPeerWrite.created);
      expect(
        rows.single.level,
        'L1',
        reason:
            '两端哪天对封顶的理解漂了，本机这份要跟着服务端走：'
            '名单写 L2 而对面实际被限在 L1，下一片那一格显示的就是本机的一厢情愿',
      );
      expect(rows.single.peerAddress, '8KMNPQRSTVWX999777');
      expect(rows.single.publicKey, 'AAAA');
      expect(rows.single.requestId, 'pr_9');
      expect(rows.single.grantedAt, greaterThan(0));
    });

    test('同意那一发把对面自报的名字一起写进本机名单那一行（T128 片3）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body: confirmBody(grantedLevel: 'L1'),
        ),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(
        request: req('L2', name: '客厅那台'),
        approve: true,
      );
      expect(answer.ok, isTrue);
      expect(
        rows.single.peerName,
        '客厅那台',
        reason:
            '本机这一份是镜像：名字不写下来，屏幕上那一行就永远只剩地址码，'
            '而它明明是这一发带过来的读数',
      );
      expect(rows.single.alias, '', reason: 'alias 只有改名那一发能写 —— 远端读数不占那一格');
    });

    test('对方要 L3 ⇒ 发出去的是封顶那一档，不是 L3', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: contract.pairConfirmLevelCeiling),
        ),
      );
      final answer = await c.confirmPairing(request: req('L3'), approve: true);
      expect(
        sentPayload(asked.single)['level'],
        contract.pairConfirmLevelCeiling,
        reason:
            'L3 要在这台设备上本地确认（锁屏/生物认证），远程这一发给不出去；'
            '原样发过去只会换回一句与"口令错"同形的 403',
      );
      expect(answer.ok, isTrue);
    });

    test('对方报的档位不在词表里 ⇒ 同意一个字节都不发，原因带着那个词', () async {
      final asked = <http.Request>[];
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(request: req('L9'), approve: true);
      expect(asked, isEmpty, reason: '给一个没人请求过的档位，是替对方做决定');
      expect(rows, isEmpty);
      expect(answer.reason, 'unknown-level:L9');
    });

    test('⚠ 勾里混进一格不合法的串 ⇒ 本机不签这一发，理由就是那一格的（T134 片4）', () async {
      // 服务端对词表外的名字与"要参数却给了裸名字"都回 400（状态码从契约 `unknownItemStatus` 读），
      // 而 400 在界面上与"口令错"同形 —— 用户刚点完"同意"，看到的却是那一句，
      // 谁都不会想到问题在自己勾的那一格。所以发出去之前本机先看一眼，
      // 用的判据与那张表**同一枚**（`grantItemProblem`）。
      final asked = <http.Request>[];
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(
        request: req('L2'),
        approve: true,
        items: const ['app:launch'],
      );
      expect(answer.ok, isFalse);
      expect(
        answer.reason,
        contract.grantItemBareNameRejectedFor('app:launch'),
        reason: '理由要说得出是**哪一格**不行，不然与"口令错"是同一句话',
      );
      expect(asked, isEmpty, reason: '签出去换一句 400 不是"试一次"，是把口令再推出去一次');
      expect(rows, isEmpty);
    });

    test('同一条畸形请求仍然可以拒绝（划掉它不需要档位）', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(
            decision: contract.pairConfirmDecisions.firstWhere(
              (d) => d != contract.pairConfirmApproveDecision,
            ),
          ),
        ),
      );
      final answer = await c.confirmPairing(request: req('L9'), approve: false);
      expect(asked, hasLength(1));
      expect(
        sentPayload(asked.single)['level'],
        contract.pairConfirmLevelCeiling,
        reason:
            '拒绝不写任何授权，服务端只要求这一键是个合法档位；'
            '因为档位读不懂就连划掉都做不到，那条请求会一直挂在待确认栏里',
      );
      expect(answer.ok, isTrue);
    });

    test('服务端没认下来 ⇒ 本机名单一行都不写', () async {
      final asked = <http.Request>[];
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          status: 403,
          body: '{"receipt":"${contract.unsignedReceipt}"}',
        ),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(request: req('L1'), approve: true);
      expect(answer.ok, isFalse);
      expect(rows, isEmpty, reason: '服务端那边没结成，本机先记一条"已授权"就是自己给自己造白名单');
    });

    test('同意且服务端认了、但没回档位 ⇒ 不写名单，并把这一态单独说清', () async {
      final asked = <http.Request>[];
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: null),
        ),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(request: req('L1'), approve: true);
      expect(answer.ok, isTrue, reason: '配对**成了**，是本机不知道该记哪一档 —— 两件事不许混');
      expect(answer.skipped, FnthinkPeerSkip.grantedLevelUnusable);
      expect(rows, isEmpty);
    });

    test('这台设备没装配名单落库 ⇒ 结论是 storeUnavailable', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: 'L1'),
        ),
      );
      final answer = await c.confirmPairing(request: req('L1'), approve: true);
      expect(
        answer.skipped,
        FnthinkPeerSkip.storeUnavailable,
        reason: '装配点漏接时全场仍绿，只有这一格会说谎：界面必须能显示"服务器认了而本机名单是空的"',
      );
    });

    test('换钥那一次：`keySwapped` 原样交回，不改口成"已同意"', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: 'L1'),
        ),
        recordPeer: (_) async => FnthinkPeerWrite.keySwapped,
      );
      final answer = await c.confirmPairing(request: req('L1'), approve: true);
      expect(
        answer.wrote,
        FnthinkPeerWrite.keySwapped,
        reason: '同一个地址码带着另一把公钥来，本机一行都没改 —— 报成"已同意"就是替用户点了"同意换钥"',
      );
    });

    test('写名单时抛了 ⇒ 结论是 writeFailed，而不是让这一发答复炸在页面上', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: 'L1'),
        ),
        recordPeer: (_) async => throw StateError('表被锁'),
      );
      final answer = await c.confirmPairing(request: req('L1'), approve: true);
      expect(answer.ok, isTrue);
      expect(answer.skipped, FnthinkPeerSkip.writeFailed);
    });

    test('拒绝 ⇒ 不发之外也不写名单', () async {
      final asked = <http.Request>[];
      final rows = <FnthinkPeer>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(
            decision: contract.pairConfirmDecisions.firstWhere(
              (d) => d != contract.pairConfirmApproveDecision,
            ),
            grantedLevel: null,
          ),
        ),
        recordPeer: (peer) async {
          rows.add(peer);
          return FnthinkPeerWrite.created;
        },
      );
      final answer = await c.confirmPairing(request: req('L1'), approve: false);
      expect(answer.ok, isTrue);
      expect(rows, isEmpty, reason: '拒绝不产生任何授权');
      expect(
        sentPayload(asked.single)['decision'],
        isNot(contract.pairConfirmApproveDecision),
      );
    });

    test('循环已在跑时，手动那一轮带回来的请求也会上账（页面点的就是这条路）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder();
      final c = coordinator(recorder: rec);
      // 先把循环起起来：`receiveOnce` 在**没起过**时会顺手 start，那条路走 `_tick`，
      // `onRound` 自己就响了 —— 拿它来证"手动那一轮也记账"是证不出来的
      // （反证 P5 把 `receiveOnce` 里那句记账摘掉后全场仍绿，就是这么被抓出来的）。
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(c.pendingPairRequests, isEmpty);

      rec.pollPairRequests = [req('L1')];
      await c.receiveOnce();
      expect(
        c.pendingPairRequests,
        hasLength(1),
        reason:
            '已在跑的循环里 `receiveOnce` 调的是 `runOnce`，不经过 `_tick` ⇒ `onRound` '
            '不会响。这条路不单独记账，用户按了"立即收取"，那一栏还是旧的',
      );
    });

    test('后台那一轮看到的请求会被接住（不点"立即收取"也看得见）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()..pollPairRequests = [req('L1')];
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(
        c.pendingPairRequests,
        hasLength(1),
        reason:
            '开关开着时收货本来就是自动的：只有"立即收取"那一下才更新，'
            '界面就会在两次手动之间空着一条真在等的请求',
      );
    });

    test('失败的那一轮不清空待确认列表', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()..pollPairRequests = [req('L1')];
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      await pumpEventQueue();
      rec.pollStatus = FnthinkPollStatus.transportError;
      rec.pollPairRequests = const [];
      await c.receiveOnce();
      expect(
        c.pendingPairRequests,
        hasLength(1),
        reason: '一次网络抖动之后把请求藏起来，用户分不出它是被撤了、过期了、还是这台根本没看见',
      );
    });

    // ── T110 第二面：本机发起过的那些（含终态）也要有人接住，且入口行那个计数只有一个出处 ──
    FnthinkSentPairRequest sent(
      String status,
      FnthinkPairRequestState state, {
      String id = 'pr_5',
    }) => FnthinkSentPairRequest(
      requestId: id,
      target: '7YD4RKQPBM8XZ3VHNT',
      status: status,
      state: state,
      level: 'L1',
      createdAt: 1780000000000,
      expiresAt: 1780000060000,
      statusAt: 0,
    );

    test('后台那一轮看到的「我发起过的请求」被接住，listenable 跟着响', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()
        ..pollSentPairRequests = [
          sent('approved', FnthinkPairRequestState.approved),
        ];
      final c = coordinator(recorder: rec);
      var sounded = 0;
      c.sentPairRequestsListenable.addListener(() => sounded++);
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(c.sentPairRequests, hasLength(1));
      expect(
        sounded,
        greaterThan(0),
        reason:
            '页面挂的是这一份 listenable；不响的话那一格就停在进来时那一份上，'
            '而"什么时候该看"的口径就又长回界面里了',
      );
    });

    test('失败的那一轮也不清空「已发出的请求」那一份', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()
        ..pollSentPairRequests = [
          sent('approved', FnthinkPairRequestState.approved),
        ];
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      await pumpEventQueue();
      rec.pollStatus = FnthinkPollStatus.transportError;
      rec.pollSentPairRequests = const [];
      await c.receiveOnce();
      expect(
        c.sentPairRequests,
        hasLength(1),
        reason: '一次抖动之后把"对方已经同意"抹掉，屏幕上那张表就说这件事没发生过',
      );
    });

    test('两个数是两件事：等本机答复的 N 与还在等对面的 M，各算各的', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()
        ..pollPairRequests = [req('L1')]
        ..pollSentPairRequests = [
          sent('pending', FnthinkPairRequestState.pending, id: 'pr_a'),
          sent('approved', FnthinkPairRequestState.approved, id: 'pr_b'),
          sent('denied', FnthinkPairRequestState.denied, id: 'pr_c'),
        ];
      final c = coordinator(recorder: rec);
      await c.startIfEnabled();
      await pumpEventQueue();
      expect(c.pendingPairRequestCount, 1);
      expect(
        c.outgoingPairRequestsWaiting,
        1,
        reason:
            '三条里只有一条还在等对面；把终态也数进去，入口行会永远挂着'
            '"还在等 3 条"这句已经过去的账',
      );
    });

    // ── T130 片3：对面点了同意 ⇒ 本机把那一台升格成名单里的一行（"互见"的那一半）──
    group('approved 那一发升格成名单行', () {
      Future<List<FnthinkPeer>> round(
        List<FnthinkSentPairRequest> sent, {
        bool withStore = true,
      }) async {
        SharedPreferences.setMockInitialValues({
          'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
          'flutter.${'fnthink.consent_version'}': 1,
        });
        final written = <FnthinkPeer>[];
        final rec = _LoopRecorder()..pollSentPairRequests = sent;
        final c = coordinator(
          recorder: rec,
          recordPeer: withStore
              ? (peer) async {
                  written.add(peer);
                  return FnthinkPeerWrite.created;
                }
              : null,
        );
        await c.startIfEnabled();
        await pumpEventQueue();
        return written;
      }

      FnthinkSentPairRequest decided({
        required String status,
        required FnthinkPairRequestState state,
        String id = 'pr_p',
        int statusAt = 1780000030000,
        String name = '',
      }) => FnthinkSentPairRequest(
        requestId: id,
        target: '7YD4RKQPBM8XZ3VHNT',
        status: status,
        state: state,
        level: 'L2',
        createdAt: 1780000000000,
        expiresAt: 1780000060000,
        statusAt: statusAt,
        peerName: name,
      );

      test('写进去的那一行：地址码／档位／时刻都来自这一条，清单是空的，公钥是空读数', () async {
        final written = await round([
          decided(status: 'approved', state: FnthinkPairRequestState.approved),
        ]);
        expect(written, hasLength(1));
        final peer = written.single;
        expect(peer.peerAddress, '7YD4RKQPBM8XZ3VHNT');
        expect(peer.level, 'L2');
        expect(
          peer.items,
          isEmpty,
          reason:
              '服务端双写过去的那一段清单恒空（对面从没在本机屏上勾过）⇒ 本机镜像也必须空：'
              '抄一份进来就是这台替对面点头',
        );
        expect(peer.publicKey, '', reason: '那一面的投影不回公钥：这一发带的是"没有读数"，不是"另一把钥匙"');
        expect(peer.grantedAt, 1780000030000, reason: '时刻取 `at`（状态最后一次变的那一刻）');
        expect(peer.requestId, 'pr_p');
        expect(peer.forwards, isFalse, reason: '升格不等于设为转发目标 —— 那是另一枚勾选');
      });

      test('升格那一发带着对面自报的名字 ⇒ 名单那一行把它记下来（T128 片3）', () async {
        final written = await round([
          decided(
            status: 'approved',
            state: FnthinkPairRequestState.approved,
            name: '它自己说的名字',
          ),
        ]);
        expect(
          written.single.peerName,
          '它自己说的名字',
          reason:
              '这一面是本机唯一能拿到对面名字的来处：那台从没在本机屏上被点过同意，'
              '而屏幕上"这一行是谁"总得有个出处',
        );
        expect(written.single.alias, '', reason: '本机起的名字另有一列，远端读数不许替它做决定');
      });

      test('还在等／被拒／过期：一行都不升', () async {
        for (final row in [
          decided(status: 'pending', state: FnthinkPairRequestState.pending),
          decided(status: 'denied', state: FnthinkPairRequestState.denied),
          decided(status: 'expired', state: FnthinkPairRequestState.expired),
          decided(status: 'granted', state: FnthinkPairRequestState.unknown),
        ]) {
          expect(
            await round([row]),
            isEmpty,
            reason: '${row.status} 那一档不该出现在名单里（名单每一行都说"这台能投进我"）',
          );
        }
      });

      test('这台没接落库链路 ⇒ 一声不响地少一行，而不是把收货那一轮打断', () async {
        final written = await round([
          decided(status: 'approved', state: FnthinkPairRequestState.approved),
        ], withStore: false);
        expect(written, isEmpty);
      });
    });

    test('答复成功 ⇒ 那一条立刻从待确认列表里摘掉', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()..pollPairRequests = [req('L1')];
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: rec,
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: 'L1'),
        ),
        recordPeer: (_) async => FnthinkPeerWrite.created,
      );
      await c.receiveOnce();
      expect(c.pendingPairRequests, hasLength(1));
      await c.confirmPairing(request: req('L1'), approve: true);
      expect(
        c.pendingPairRequests,
        isEmpty,
        reason:
            '服务端 consumesRequest：一行只答一次。留着它等于请用户再点一下，'
            '而第二下只会换回一句同形的 403',
      );
    });

    test('在途那一轮的旧回信，不会把已答复的那条画回来（幽灵行）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()..pollPairRequests = [req('L1')];
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: rec,
        serviceFactory: armFactory(
          sink: asked,
          body: confirmBody(grantedLevel: 'L1'),
        ),
        recordPeer: (_) async => FnthinkPeerWrite.created,
      );
      await c.receiveOnce();
      await c.confirmPairing(request: req('L1'), approve: true);
      expect(c.pendingPairRequests, isEmpty);
      // 一次 poll 的往返可以晚于用户那一下点击：这一轮出发时那条还没被答过，
      // 落地时它已经结掉了 —— 旧回信不许把它画回来。
      await c.receiveOnce();
      expect(
        c.pendingPairRequests,
        isEmpty,
        reason: '那是一条点不开的幽灵行：再点一次换来的是一句与"口令错"同形的 403',
      );
    });

    test('答复没成 ⇒ 那一条还留着（可以再试，或等它过期）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final rec = _LoopRecorder()..pollPairRequests = [req('L1')];
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: rec,
        serviceFactory: armFactory(
          sink: asked,
          status: 403,
          body: '{"receipt":"${contract.unsignedReceipt}"}',
        ),
      );
      await c.receiveOnce();
      await c.confirmPairing(request: req('L1'), approve: true);
      expect(c.pendingPairRequests, hasLength(1));
    });
  });

  group('撤销那一发 revokePeer（T31 B 片第二片）', () {
    FnthinkPeer peerRow() => const FnthinkPeer(
      peerAddress: '8KMNPQRSTVWX999777',
      publicKey: 'AAAA',
      level: 'L1',
      grantedAt: 1700000000000,
    );

    String revokeBody({required bool revoked}) =>
        '{"revoked":$revoked,"serverTime":1800000000000}';

    /// 从签出去的那一发里把**载荷**取回来（`fields.body` 是 json 字符串，套两层）。
    Map<String, Object?> revokePayload(http.Request request) => jsonDecode(
      (jsonDecode(request.body)['fields']! as Map)['body']! as String,
    ) as Map<String, Object?>;

    test('撤的是契约声明的那条路径，而载荷里那个地址就是签名针对的那台', () async {
      final asked = <http.Request>[];
      final deleted = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: revokeBody(revoked: true),
        ),
        removePeer: (addr) async {
          deleted.add(addr);
          return true;
        },
      );
      final result = await c.revokePeer(peerRow());
      expect(result.ok, isTrue);
      expect(asked.single.url.path, contract.apiPath('pairRevoke'));
      expect(
        revokePayload(asked.single).keys.toList(),
        contract.pairRevokeFields,
      );
      expect(revokePayload(asked.single).values.single, '8KMNPQRSTVWX999777');
      expect(deleted, ['8KMNPQRSTVWX999777']);
      expect(result.rowRemoved, isTrue);
    });

    test('那一行不许先于服务端消失：删行只发生在请求回来之后', () async {
      // 顺序是这一发的**判据**，不是实现细节：先删行的话，服务端那一发一旦失败，
      // 本机就再也不显示这一行而授权还留着 —— 对面照样推得进来，而屏幕上没有一行解释来源。
      final steps = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body: revokeBody(revoked: true),
          steps: steps,
        ),
        removePeer: (_) async {
          steps.add('remove');
          return true;
        },
      );
      await c.revokePeer(peerRow());
      expect(steps, ['request', 'remove']);
    });

    test('服务端没撤成 ⇒ 本机那一行一个字都不动', () async {
      final asked = <http.Request>[];
      final deleted = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          status: 403,
          body: '{"receipt":"${contract.unsignedReceipt}"}',
        ),
        removePeer: (addr) async {
          deleted.add(addr);
          return true;
        },
      );
      final result = await c.revokePeer(peerRow());
      expect(result.ok, isFalse);
      expect(deleted, isEmpty, reason: '撤失败却删了行＝"授权还在而来源消失"那一种静默');
      expect(result.rowRemoved, isNull);
      expect(result.skipped, isNull);
    });

    test('revoked:false 也算成 ⇒ 本机那一行照样删（幂等那半）', () async {
      final deleted = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body: revokeBody(revoked: false),
        ),
        removePeer: (addr) async {
          deleted.add(addr);
          return true;
        },
      );
      final result = await c.revokePeer(peerRow());
      expect(
        result.ok,
        isTrue,
        reason:
            '目标状态是「它不在我的名单里」，那边本来没有就是已达成；'
            '把它当失败，用户看到的是一句"撤销没成"而对面其实推不进来',
      );
      expect(result.result.revoked, isFalse);
      expect(deleted, hasLength(1));
    });

    test('服务器撤了而本机删行抛 ⇒ 结论说得出"那一行还留着"', () async {
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body: revokeBody(revoked: true),
        ),
        removePeer: (_) async => throw StateError('表被锁'),
      );
      final result = await c.revokePeer(peerRow());
      expect(result.ok, isTrue, reason: '撤销这件事本身成了，失败的是本机那一行');
      expect(result.skipped, FnthinkPeerRemoveSkip.removeFailed);
    });

    test('这台没装配删行 ⇒ storeUnavailable，而不是悄悄留着那一行', () async {
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body: revokeBody(revoked: true),
        ),
      );
      final result = await c.revokePeer(peerRow());
      expect(result.ok, isTrue);
      expect(result.skipped, FnthinkPeerRemoveSkip.storeUnavailable);
      expect(result.rowRemoved, isNull);
    });

    test('总开关关着也能撤：撤销不是"收货"的一部分', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: asked,
          body: revokeBody(revoked: true),
        ),
        removePeer: (_) async => true,
      );
      final result = await c.revokePeer(peerRow());
      expect(
        asked,
        hasLength(1),
        reason:
            '「关掉收货」是这一台不去取，「别再推给我」是另一件事 —— '
            '后者被前者拦住，等于要用户先打开他刚说不想要的东西才能撤回许可',
      );
      expect(result.ok, isTrue);
    });

    test('签不出来 ⇒ 那一发不发、那一行不动（与答复那一路同一道闸）', () async {
      final asked = <http.Request>[];
      final deleted = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(
          sink: asked,
          body: revokeBody(revoked: true),
        ),
        removePeer: (addr) async {
          deleted.add(addr);
          return true;
        },
      );
      final result = await c.revokePeer(peerRow());
      expect(asked, isEmpty);
      expect(deleted, isEmpty);
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('建一条接入端点 createEndpoint（T42 第七片）', () {
    String endpointBody({
      String? endpointId = 'ep_7',
      String? secret = 'ABCDEFGHIJKLMNOP2345678901',
      bool postOnly = true,
    }) =>
        '{"endpointId":${endpointId == null ? 'null' : '"$endpointId"'},'
        '"secret":${secret == null ? 'null' : '"$secret"'},'
        '"postOnly":$postOnly,"serverTime":1800000000000}';

    test('走的是契约声明的那条路径，而口令只在返回值里（prefs 一个键都没多）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: endpointBody()),
      );
      final result = await c.createEndpoint(name: '自家 NAS');
      expect(asked.single.url.path, contract.apiPath('endpointCreate'));
      expect(result.ok, isTrue);
      expect(result.secret, 'ABCDEFGHIJKLMNOP2345678901');
      // 长期凭证不进 prefs：这一条断的是"这件事根本没发生"，不是"值对"——
      // 写进 prefs 的那一份会跟着备份走，而服务端只存了摘要，谁都不知道丢了什么。
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((k) => k.toLowerCase().contains('secret')),
        isEmpty,
        reason: '口令只出现一次是这件事的全部设计；本机留一份副本就等于把它变成一份明文备份',
      );
    });

    test('总开关关着也能建：入口这件事与"现在去不去取货"无关', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: endpointBody()),
      );
      final result = await c.createEndpoint(name: 'x');
      expect(asked, hasLength(1));
      expect(result.ok, isTrue);
    });

    test('服务端认了而读不出口令 ⇒ 不算建成（界面无从显示"已创建"）', () async {
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          body: endpointBody(secret: null),
        ),
      );
      final result = await c.createEndpoint(name: 'x');
      expect(result.ok, isFalse);
      expect(result.reason, 'endpoint-create-unparsable-ack');
    });

    test('429（到上限）⇒ 失败原话带回来，且没冒成成功', () async {
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(
          sink: <http.Request>[],
          status: 429,
          body: '{}',
        ),
      );
      final result = await c.createEndpoint(name: 'x');
      expect(result.ok, isFalse);
      expect(result.status, FnthinkPollStatus.rateLimited);
    });

    test('签不出来 ⇒ 那一发不发（与其余几发同一道闸）', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked, body: endpointBody()),
      );
      final result = await c.createEndpoint(name: 'x');
      expect(asked, isEmpty);
      expect(result.ok, isFalse);
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('读自己名下那几把入口 listEndpoints（#157 第二片）', () {
    const listBody =
        '{"endpoints":[{"id":"ep_7","name":"nas","status":"active",'
        '"createdAt":1700000000000}],"serverTime":1800000000000}';

    test('走的是契约声明的那条路径，而读回来的那份不在 prefs 里', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: listBody),
      );
      final result = await c.listEndpoints();
      expect(asked.single.url.path, contract.apiPath('endpointList'));
      expect(result.ok, isTrue);
      expect(result.endpoints!.single.id, 'ep_7');
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((k) => '${prefs.get(k)}'.contains('ep_7')),
        isEmpty,
        reason: '端点表的真值在服务端：本机存一份就是一本会漂的账 —— 那边吊销了，这本还写着"在用"',
      );
    });

    test('总开关关着也读得到：我有哪些入口与"这台现在去不去取货"是两件事', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: listBody),
      );
      final result = await c.listEndpoints();
      expect(asked, hasLength(1));
      expect(
        result.ok,
        isTrue,
        reason:
            '把它绑到总开关上的下场：用户关接收省电，页面随之说"还没有端点"，'
            '而他挂在 NAS 上那把还在收信',
      );
    });

    test('签不出来 ⇒ 那一发不发，reason 是那句原话而不是空列表', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked, body: listBody),
      );
      final result = await c.listEndpoints();
      expect(asked, isEmpty);
      expect(result.ok, isFalse);
      expect(
        result.endpoints,
        isNull,
        reason: '冒成空列表就是当着用户的面说"你没有端点"，而这次连一发都没出去',
      );
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('关掉一条入口 revokeEndpoint（#157 第四片）', () {
    const revokeBody =
        '{"endpointId":"ep_7","revoked":true,"serverTime":1800000000000}';

    test('走的是契约声明的那条路径，而载荷里是那把 id', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: revokeBody),
      );
      final result = await c.revokeEndpoint(endpointId: 'ep_7');
      expect(asked.single.url.path, contract.apiPath('endpointRevoke'));
      expect(result.ok, isTrue);
      expect(result.revoked, isTrue);
      expect(result.endpointId, 'ep_7');
    });

    test('总开关关着也关得掉：关一把入口与"这台现在去不去取货"无关', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: revokeBody),
      );
      final result = await c.revokeEndpoint(endpointId: 'ep_7');
      expect(asked, hasLength(1));
      expect(
        result.ok,
        isTrue,
        reason: '关着接收的时候恰恰最可能需要关掉一把还在收信的入口 —— 绑到开关上就是那时候不给关',
      );
    });

    test('签不出来 ⇒ 那一发不发，reason 是那句原话（不说"已关闭"）', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked, body: revokeBody),
      );
      final result = await c.revokeEndpoint(endpointId: 'ep_7');
      expect(asked, isEmpty);
      expect(result.ok, isFalse);
      expect(
        result.revoked,
        isNull,
        reason: '一句"已关闭"说错，用户就不再去管理面关，而 NAS 还在往那把入口推',
      );
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('换一条端点的口令 rotateEndpoint（#157 第六片）', () {
    const rotateBody =
        '{"endpointId":"ep_7","rotated":true,"secret":"ZZZ7RABQKPZ3STVWX234",'
        '"rotatingUntil":1800003600000,"serverTime":1800000000000}';

    test('走的是契约声明的那条路径，而新口令与截止日期都在返回值里', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: rotateBody),
      );
      final result = await c.rotateEndpoint(endpointId: 'ep_7');
      expect(asked.single.url.path, contract.apiPath('endpointRotate'));
      expect(result.exchanged, isTrue);
      expect(result.secret, 'ZZZ7RABQKPZ3STVWX234');
      expect(result.rotatingUntil, 1800003600000);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where(
          (k) => '${prefs.get(k)}'.contains('ZZZ7RABQKPZ3STVWX234'),
        ),
        isEmpty,
        reason:
            '新口令只在这一次出现：写进 prefs 的那一份会跟着备份走，'
            '而服务端只有摘要 —— 谁都不知道丢了什么',
      );
    });

    test('总开关关着也换得动：口令泄露了而接收正关着，恰恰是要换的那一回', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 默认关
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, body: rotateBody),
      );
      final result = await c.rotateEndpoint(endpointId: 'ep_7');
      expect(asked, hasLength(1));
      expect(result.exchanged, isTrue);
    });

    test('签不出来 ⇒ 那一发不发，reason 是那句原话（不说"已换过"）', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked, body: rotateBody),
      );
      final result = await c.rotateEndpoint(endpointId: 'ep_7');
      expect(asked, isEmpty);
      expect(result.ok, isFalse);
      expect(
        result.secret,
        isNull,
        reason: '一句"已换过"而手上没有新口令，是这一发最坏的假象：旧的那把已经在倒计时了',
      );
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('发一条给名单里那台 sendNotice（§4-10 片2）', () {
    const sentBody =
        '{"receipt":"queued","messageId":"m_31","action":"new","evicted":[]}';

    test('开关关着也发得出去：发这一条与"这台现在去不去取货"是两件事', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 没有 receive_enabled ⇒ 默认关
      final asked = <http.Request>[];
      final rec = _LoopRecorder();
      final c = coordinator(
        recorder: rec,
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      final result = await c.sendNotice(
        peer: '7YD4RKQPBM8XZ3VHNT',
        title: '到家了',
        text: '门已开',
      );
      expect(
        result.status,
        FnthinkSendStatus.accepted,
        reason:
            '用接收总开关挡住发送 ⇒ 用户为了省电关掉收货，随之连"发一条"都发不出去，'
            '而屏幕上只有一句"发送失败"',
      );
      expect(asked.single.url.path, contract.apiPath('message'));
      expect(c.isRunning, isFalse, reason: '发一条不该顺手把收货循环也起来（那是替用户点了"开始接收"）');
      expect(rec.specs, isEmpty);
    });

    test('原生通道失效阻断期间一句都不离机', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.$kChannelMirrorInvalidationPendingKey': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );

      final result = await c.sendNotice(
        peer: '7YD4RKQPBM8XZ3VHNT',
        title: 't',
        text: 'b',
      );

      expect(result.status, FnthinkSendStatus.preconditionFailed);
      expect(result.reason, 'channel-mirror-invalidation-pending');
      expect(asked, isEmpty);
    });

    test('前置不满足时一句都没离机，而说的是"本机还没就绪"而不是"网络不好"', () async {
      final asked = <http.Request>[];

      final noContract = coordinator(
        recorder: _LoopRecorder(),
        contracts: FnthinkContractLoader(readAsset: (_) async => '{ 坏 JSON'),
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      final r1 = await noContract.sendNotice(
        peer: '7YD4RKQPBM8XZ3VHNT',
        title: 't',
        text: 'b',
      );
      expect(r1.status, FnthinkSendStatus.preconditionFailed);
      expect(r1.reason, startsWith('contract-unavailable'));

      SharedPreferences.setMockInitialValues({
        FnthinkSettings.keyHost: 'a b/c',
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final badHost = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      final r2 = await badHost.sendNotice(
        peer: '7YD4RKQPBM8XZ3VHNT',
        title: 't',
        text: 'b',
      );
      expect(r2.status, FnthinkSendStatus.preconditionFailed);
      expect(r2.reason, startsWith('settings-invalid'));

      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final cannotSign = coordinator(
        recorder: _LoopRecorder(),
        signerOverride: signer(false),
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      final r3 = await cannotSign.sendNotice(
        peer: '7YD4RKQPBM8XZ3VHNT',
        title: 't',
        text: 'b',
      );
      expect(r3.status, FnthinkSendStatus.preconditionFailed);
      expect(r3.reason, 'signing-unavailable');
      expect(asked, isEmpty);
    });

    test('服务端受理之后，这一条要记进本机历史（方向 out、对端是收件人）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${FnthinkSettings.keyHost}': defaultHost,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final recorded = <FnthinkInboxMessage>[];
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordSent: (message) async {
          recorded.add(message);
          return true;
        },
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );

      final result = await c.sendNotice(
        peer: '8KMNPQRSTVWX999777',
        title: '闸门标题',
        text: '闸门正文',
      );

      expect(result.status, FnthinkSendStatus.accepted);
      expect(recorded, hasLength(1));
      final row = recorded.single;
      expect(row.messageId, 'm_31', reason: '历史那一行的主键就是服务端回执里那个 id');
      expect(row.direction, kFnthinkDirectionOut);
      expect(
        row.sender,
        '8KMNPQRSTVWX999777',
        reason: '方向 out 时这一列是**收件人**（历史页那一档要回答"发给谁"）',
      );
      expect(row.title, '闸门标题');
      expect(row.body, '闸门正文');
      expect(row.type, 'notice', reason: 'type 取自契约词表，与发送那一发同一个词');
    });

    test('被拒的那一发不记：服务端根本没收到，界面上不许写「我发过」', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${FnthinkSettings.keyHost}': defaultHost,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final recorded = <FnthinkInboxMessage>[];
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordSent: (message) async {
          recorded.add(message);
          return true;
        },
        serviceFactory: armFactory(
          sink: asked,
          status: 429,
          body: '{"error":"rate_limited","retryAfterSeconds":30}',
        ),
      );

      final result = await c.sendNotice(
        peer: '8KMNPQRSTVWX999777',
        title: '闸门标题',
        text: '闸门正文',
      );

      expect(result.status, isNot(FnthinkSendStatus.accepted));
      expect(
        recorded,
        isEmpty,
        reason: '被 429 拒了还记一行 ⇒ 历史页写着"我发过"，而服务端从没收到过这一条',
      );
    });

    test('受理的那一发把"服务器有应答"记进健康度（可达=true，host=发送那台）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyHost}': defaultHost,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final healths = <List<Object>>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordHealth:
            ({required host, required reachable, required latencyMs}) async {
              healths.add([host, reachable, latencyMs >= 0]);
            },
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      await c.sendNotice(peer: '8KMNPQRSTVWX999777', title: 't', text: 'b');
      expect(healths, [
        [defaultHost, true, true],
      ], reason: 'accepted ⇒ 服务器答过话（可达），健康度记在发送所用的那台 host 上');
    });

    test('被拒（429）也算"有应答"⇒ 可达=true：拒话来自服务器，不是网络断了', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyHost}': defaultHost,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      final reachables = <bool>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordHealth:
            ({required host, required reachable, required latencyMs}) async {
              reachables.add(reachable);
            },
        serviceFactory: armFactory(
          sink: asked,
          status: 429,
          body: '{"error":"rate_limited","retryAfterSeconds":30}',
        ),
      );
      final r = await c.sendNotice(
        peer: '8KMNPQRSTVWX999777',
        title: 't',
        text: 'b',
      );
      expect(r.status, FnthinkSendStatus.rateLimited);
      expect(reachables, [
        true,
      ], reason: '把 429 记成不可达，会把"限流"错报成"服务器挂了"（两种修法完全不同）');
    });

    test('本机就没发出去的那几种（前置不满足）不进健康度：不是服务器的事', () async {
      // 没有 consent ⇒ 前置条件挡在离机之前；这一发没有"服务器通不通"这回事。
      SharedPreferences.setMockInitialValues({});
      final asked = <http.Request>[];
      var calls = 0;
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordHealth:
            ({required host, required reachable, required latencyMs}) async {
              calls++;
            },
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      final r = await c.sendNotice(
        peer: '8KMNPQRSTVWX999777',
        title: 't',
        text: 'b',
      );
      expect(r.status, FnthinkSendStatus.preconditionFailed);
      expect(asked, isEmpty);
      expect(calls, 0, reason: '签都没签出去就记一条"服务器不可达"，是把"这台还没同意"冒充成"服务器坏了"');
    });

    test('坏内容那一发（spec 过了但 badInput，一个字节没上网）不进健康度', () async {
      // 这条补的是 H1 假绿：preconditionFailed 在 _resolveSpec 里就短路了，根本走不到
      // _recordSendHealth，于是"reachable==null ⇒ 不记"那半条判据当时没有任何用例能观察到。
      // badInput 是**过了 spec、由发送内核在离机前**判出来的那一档 —— 它才真的过那道 null 分支。
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyHost}': defaultHost,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final asked = <http.Request>[];
      var calls = 0;
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordHealth:
            ({required host, required reachable, required latencyMs}) async {
              calls++;
            },
        serviceFactory: armFactory(sink: asked, status: 202, body: sentBody),
      );
      final sep = String.fromCharCode(0); // 签名 canonicalOrder 的分隔符，正文里不许出现
      final r = await c.sendNotice(
        peer: '8KMNPQRSTVWX999777',
        title: '坏$sep标题',
        text: 'b',
      );
      expect(r.status, FnthinkSendStatus.badInput);
      expect(asked, isEmpty, reason: '坏内容在离机前就被内核拦下');
      expect(calls, 0, reason: '这一发一个字节都没上网，够不上"服务器可达/不可达"的任何结论');
    });
  });

  group('发件回执看守与只取回执（T194）', () {
    const sentBody =
        '{"receipt":"delivered","state":"delivered","messageId":"m_31"}';
    test('接收关着也能取回执：发到 /receipts，落进与收货循环同一处', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      }); // 没有 receive_enabled ⇒ 默认关
      final asked = <http.Request>[];
      final acked = <String>[];
      final delivered = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        recordAck: ({required messageId, required result, required at}) async {
          acked.add('$messageId|$result|$at');
          return true;
        },
        recordDelivery: (messageId, receipt) async {
          delivered.add('$messageId|$receipt');
        },
        serviceFactory: armFactory(
          sink: asked,
          body:
              '{"receipts":[{"messageId":"m_1","receipt":"delivered",'
              '"at":1800000000123}],"serverTime":1800000000000}',
        ),
      );

      final result = await c.syncReceipts();

      expect(result.status, 'ok');
      expect(result.applied, 1);
      expect(asked.single.url.path, contract.apiPath('receipts'));
      expect(acked.single, 'm_1|delivered|1800000000123');
      expect(delivered.single, 'm_1|delivered');
      expect(c.isRunning, isFalse, reason: '只取回执不该顺手把收货循环起来');
    });

    test('未同意中转 ⇒ 一个字节都不发（回执也要经服务器）', () async {
      SharedPreferences.setMockInitialValues({});
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
      );
      final result = await c.syncReceipts();
      expect(result.status, 'skipped');
      expect(result.reason, 'not-consented');
      expect(asked, isEmpty);
    });

    test('sendNotice 受理之后踢一脚看守（合并窗口后只跑一次）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      var syncs = 0;
      final watchdog = FnthinkReceiptWatchdog(
        hasWaiting: () async => true,
        sync: () async {
          syncs++;
          return 0;
        },
        debounce: const Duration(milliseconds: 10),
      );
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: [], status: 202, body: sentBody),
        receiptWatchdog: watchdog,
      );
      await c.sendNotice(peer: '8KMNPQRSTVWX999777', title: 't', text: 'b');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(syncs, 1);
      watchdog.dispose();
    });
  });

  test('fnthinkSendStatusServerReachability：只有真拿到服务器响应才算健康度信号', () {
    // 判据一条：这一发有没有拿到来自服务器的真实 HTTP 响应。三个方向都要钉住，
    // 少一个的症状各不同 —— 把被拒算成不可达 = 把限流谎报成宕机；把没离机算成信号 = 把
    // "这台还没同意"谎报成宕机；把 transportError 算成可达 = 宕机被记成正常。
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.accepted),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.rejectedUnsigned),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.rejectedCapability),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.replayed),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.needsCalibration),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.rateLimited),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.unparseable),
      isTrue,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.transportError),
      isFalse,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.signingUnavailable),
      isNull,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.preconditionFailed),
      isNull,
    );
    expect(
      fnthinkSendStatusServerReachability(FnthinkSendStatus.badInput),
      isNull,
    );
  });

  group('自登记（#177：其余每一发的共同前置）', () {
    /// 打开的开关 + 一份"登记成功"的答复。
    void enable() => SharedPreferences.setMockInitialValues({
      'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
      'flutter.${'fnthink.consent_version'}': 1,
    });

    FnthinkRegisterResult okRegister() => const FnthinkRegisterResult(
      status: FnthinkPollStatus.ok,
      addressCode: '8K3FJ6QPTM9WZ4VHNS',
      name: '测试机',
      signedWhileUncalibrated: false,
    );

    test('就绪之后先自登记再起循环：登记的那一发与循环拿到的是同一个 spec', () async {
      enable();
      final rec = _LoopRecorder();
      final registered = <FnthinkLoopSpec>[];
      final c = coordinator(
        recorder: rec,
        registerDevice: (spec) async {
          registered.add(spec);
          return okRegister();
        },
      );

      final result = await c.startIfEnabled();

      expect(result.started, isTrue);
      expect(registered, hasLength(1));
      expect(
        registered.single.addressCode,
        rec.specs.single.addressCode,
        reason:
            '登记的那台与循环要跑的那台必须是同一个地址码 —— 两处各取一次'
            '（一个走设置、一个走凭证）会在换码之后劈成两台设备',
      );
      expect(registered.single.baseUri, rec.specs.single.baseUri);
    });

    test('被拒（rejectedUnsigned）⇒ 不起循环，原因原话交出去（用户报的那条的正面）', () async {
      enable();
      final rec = _LoopRecorder();
      final c = coordinator(
        recorder: rec,
        registerDevice: (_) async => const FnthinkRegisterResult(
          status: FnthinkPollStatus.rejectedUnsigned,
          reason: 'rejected-unsigned',
          signedWhileUncalibrated: false,
        ),
      );

      final result = await c.startIfEnabled();

      expect(result.started, isFalse);
      expect(result.reason, 'register-failed: rejected-unsigned');
      expect(rec.builds, 0, reason: '登记没成还起循环 ⇒ 每 20 秒白换回一句同形的 403，而界面上看着一切正常');
    });

    test('T139 ①：注册被限流 ⇒ 闹钟按 Retry-After 排下一次醒，不许撤', () async {
      enable();
      final presence = <({bool keepAwake, int? afterSeconds})>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          presence.add((keepAwake: keepAwake, afterSeconds: afterSeconds));
        },
        registerDevice: (_) async => const FnthinkRegisterResult(
          status: FnthinkPollStatus.rateLimited,
          reason: 'rate-limited:2208',
          retryAfterSeconds: 2208,
          signedWhileUncalibrated: false,
        ),
      );

      final result = await c.startIfEnabled();

      expect(result.started, isFalse);
      expect(result.reason, 'register-failed: rate-limited:2208');
      expect(presence, hasLength(1));
      expect(
        presence.single.keepAwake,
        isTrue,
        reason: '限流一次就把闹钟撤了 = 这台再也不自己醒（真机上"很久不自动恢复"的现场）',
      );
      expect(
        presence.single.afterSeconds,
        2208,
        reason: '退避必须是服务端给的那一格（Retry-After 原话），不许自己拍一个常量',
      );
    });

    test('T139 ①：被拒（服务端不认这台）⇒ 闹钟照撤 —— 那才是"再敲也是这句话"的档', () async {
      enable();
      final presence = <({bool keepAwake, int? afterSeconds})>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          presence.add((keepAwake: keepAwake, afterSeconds: afterSeconds));
        },
        registerDevice: (_) async => const FnthinkRegisterResult(
          status: FnthinkPollStatus.rejectedUnsigned,
          reason: 'rejected-unsigned',
          signedWhileUncalibrated: false,
        ),
      );

      await c.startIfEnabled();

      expect(presence, hasLength(1));
      expect(
        presence.single.keepAwake,
        isFalse,
        reason: '"不认这台"与"限流"是两档后果：前者再敲也是那句话，撤闹钟才与开关一致',
      );
    });

    test('T139 ①：等待时长只有一位认的人（页面不许另抄正则）', () {
      expect(
        fnthinkRegisterRateLimitedWait('register-failed: rate-limited:2208'),
        (minutes: 36, seconds: 48),
      );
      expect(
        fnthinkRegisterRateLimitedWait('register-failed: rate-limited:45'),
        (minutes: 0, seconds: 45),
      );
      expect(
        fnthinkRegisterRateLimitedWait('signing-unavailable'),
        isNull,
        reason: '认不出就回 null：界面照旧显示原话，不许硬编一句"限流"盖在别的失败上',
      );
    });

    test('没有登记上就不放行任何入口：挂口令那一发也一样早退（一个字节不离机）', () async {
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
        registerDevice: (_) async => const FnthinkRegisterResult(
          status: FnthinkPollStatus.rejectedUnsigned,
          reason: 'rejected-unsigned',
          signedWhileUncalibrated: false,
        ),
      );

      final result = await c.publishPairingCode('ABCDEFGH');

      expect(result.status, FnthinkPollStatus.failed);
      expect(result.reason, 'register-failed: rejected-unsigned');
      expect(asked, isEmpty, reason: '这一发本身也不该离机：服务端只会回同一句话');
    });

    test('同一个（服务器 + 地址码）只登记一次：后面的每一发不再重发', () async {
      enable();
      final rec = _LoopRecorder();
      final asked = <http.Request>[];
      var calls = 0;
      final c = coordinator(
        recorder: rec,
        serviceFactory: armFactory(sink: asked),
        registerDevice: (_) async {
          calls++;
          return okRegister();
        },
      );

      await c.startIfEnabled();
      await c.publishPairingCode('ABCDEFGH');

      expect(calls, 1, reason: '每个组合只登记一次：那是幂等的"我在这里"，不是每发都要交一遍');
      expect(asked, hasLength(1), reason: '挂口令那一发照发（登记过之后没有被挡住）');
    });

    test('网络抖动（transportError）不记也不拦：这一轮放过，下一次还会再试', () async {
      enable();
      final asked = <http.Request>[];
      var calls = 0;
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
        registerDevice: (_) async {
          calls++;
          return const FnthinkRegisterResult(
            status: FnthinkPollStatus.transportError,
            reason: 'transport:SocketException',
            signedWhileUncalibrated: true,
          );
        },
      );

      final started = await c.startIfEnabled();
      expect(
        started.started,
        isTrue,
        reason:
            '抖动拦住循环 ⇒ 开始循环失败会顺手把闹钟撤了，拿一次网络抖动的代价'
            '换"这台再也不自己醒"，比它要修的问题更坏',
      );
      await c.publishPairingCode('ABCDEFGH');
      expect(calls, 2, reason: '没成功就不记 latch：下一次还得再试一遍');
    });

    test('换了服务地址 ⇒ 重新登记一遍（新服务器那边还没有本机这一行）', () async {
      enable();
      final asked = <http.Request>[];
      final registered = <String>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
        registerDevice: (spec) async {
          registered.add(spec.baseUri.host);
          return okRegister();
        },
      );

      await c.publishPairingCode('ABCDEFGH');
      expect(registered, hasLength(1));

      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${FnthinkSettings.keyHost}': 'other.example.com',
        'flutter.${'fnthink.consent_version'}': 1,
      });
      await c.publishPairingCode('ABCDEFGH');

      expect(
        registered,
        hasLength(2),
        reason: '换了服务器就是换了那本设备表：不重登记的话这一台在新服务器上永远是"没签上"',
      );
      expect(registered.last, 'other.example.com');
    });

    test('冷启动读到落盘标记 ⇒ 不再重发 register（T180：日额度不是被开机烧掉的）', () async {
      enable();
      var first = 0;
      final c1 = coordinator(
        recorder: _LoopRecorder(),
        registerDevice: (_) async {
          first++;
          return okRegister();
        },
      );
      await c1.startIfEnabled();
      expect(first, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(kFnthinkRegisterMarkerKey),
        isNotNull,
        reason: '登记成功之后必须落盘：只记在进程里的话，下一次冷启动又重登一遍',
      );

      var second = 0;
      final c2 = coordinator(
        recorder: _LoopRecorder(),
        registerDevice: (_) async {
          second++;
          return okRegister();
        },
      );
      await c2.startIfEnabled();
      expect(second, 0, reason: '同一服务器 + 同一地址码 + 同一把钥匙 = 已登记，冷启动不再敲那扇门');
    });

    test('被拒（403）⇒ 落盘标记作废，下一次会重登（服务端可能重建过身份）', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
        kFnthinkRegisterMarkerKey: 'stale-marker',
      });
      var calls = 0;
      final c = coordinator(
        recorder: _LoopRecorder(),
        registerDevice: (_) async {
          calls++;
          return const FnthinkRegisterResult(
            status: FnthinkPollStatus.rejectedUnsigned,
            reason: 'rejected-unsigned',
            signedWhileUncalibrated: false,
          );
        },
      );
      await c.startIfEnabled();
      expect(calls, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(kFnthinkRegisterMarkerKey),
        isNull,
        reason: '403 之后还留着"已登记"标记 ⇒ 这台永远停在本地以为登记过了',
      );
    });

    test('日档 ⇒ 原因带 rate-limited-day，不再给分钟倒计时（T180）', () async {
      enable();
      final c = coordinator(
        recorder: _LoopRecorder(),
        registerDevice: (_) async => const FnthinkRegisterResult(
          status: FnthinkPollStatus.rateLimited,
          reason: 'rate-limited:73447',
          retryAfterSeconds: 73447,
          quotaWindow: 'day',
          signedWhileUncalibrated: false,
        ),
      );
      final result = await c.startIfEnabled();
      expect(result.started, isFalse);
      expect(result.reason, 'register-failed: rate-limited-day:73447');
      expect(
        fnthinkRegisterRateLimitedWait(result.reason),
        isNull,
        reason: '日档不许被认成分钟档 —— 否则页面又把 12 小时抄成倒计时',
      );
    });
  });

  group('同意门（T56：没同意 ⇒ 一个字节都不许离机）', () {
    // 这一组刻意**不**种同意键：它要观察的就是"没同意"那一份世界。
    void enableReceive() => SharedPreferences.setMockInitialValues({
      'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
    });

    test('没同意 ⇒ 不起循环，一个字节都不发', () async {
      enableReceive();
      final asked = <http.Request>[];
      final rec = _LoopRecorder();
      final probes = <bool>[];
      final c = coordinator(
        recorder: rec,
        serviceFactory: armFactory(sink: asked),
        signerOverride: _FakeSigner(true, onProbe: () => probes.add(true)),
      );

      final result = await c.startIfEnabled();

      expect(result.started, isFalse);
      expect(result.reason, 'not-consented');
      expect(rec.builds, 0, reason: '循环起来了就一定会去 poll，而 poll 就是离机');
      expect(asked, isEmpty, reason: '一个请求都不许发出去');
      expect(probes, isEmpty, reason: '没同意就不该去动 KeyStore：那是"这个功能没开"却去碰系统钥匙');
    });

    test('没同意 ⇒ 挂口令那一发也一样早退（配对同样经服务器）', () async {
      // ⚠ 必须显式清空：前一条「同意过 ⇒ 门放行」往 mock 里写过同意键，而这一组
      // 的其他用例默认沿用上一次留下的 prefs —— 不清就是"同意门没生效"的假绿。
      SharedPreferences.setMockInitialValues({});
      final asked = <http.Request>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        serviceFactory: armFactory(sink: asked),
      );

      final result = await c.publishPairingCode('ABCDEFGH');

      expect(result.status, FnthinkPollStatus.failed);
      expect(result.reason, 'not-consented');
      expect(asked, isEmpty);
    });

    test('本地那几件坏值仍然先说自己的话（同意门排在它们后面）', () async {
      // 顺序也是判据：用户先听到"服务地址填错了"，而不是被"你还没同意中转"盖住。
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${FnthinkSettings.keyHost}': 'not a host/',
      });
      final rec = _LoopRecorder();
      final result = await coordinator(recorder: rec).startIfEnabled();

      expect(result.reason, startsWith('settings-invalid'));
      expect(rec.builds, 0);
    });

    test('同意过 ⇒ 门放行（写进去的是契约当前那一档）', () async {
      enableReceive();
      final settings = FnthinkSettings(contract: contract);
      expect(await settings.hasRelayConsent(), isFalse, reason: '默认是从没同意过');

      await settings.grantRelayConsent();

      expect(await settings.hasRelayConsent(), isTrue);
      expect(
        await settings.grantedConsentVersion(),
        settings.requiredConsentVersion,
      );
      final rec = _LoopRecorder();
      final started = await coordinator(recorder: rec).startIfEnabled();
      expect(started.started, isTrue, reason: '同意之后这一格就该能用');
    });

    test('契约要求的那一档被调高 ⇒ 旧的同意不算数（文案变了要重新问）', () async {
      enableReceive();
      final bumped0 = contract;
      final settings = FnthinkSettings(contract: contract);
      await settings.grantRelayConsent();
      expect(await settings.hasRelayConsent(), isTrue);

      final bumped = FnthinkSettings(
        contract: FnthinkContract({
          ...contract.raw,
          'privacy': {
            ...(bumped0.raw['privacy']! as Map<String, Object?>),
            'relayConsentVersion': settings.requiredConsentVersion + 1,
          },
        }),
      );
      expect(
        await bumped.hasRelayConsent(),
        isFalse,
        reason: '边界变了而仍然算"已同意" ⇒ 用户同意的是上一版的文案',
      );
    });
  });

  group('授权变更后重排闹钟（T140）', () {
    Future<void> enableReceiveAndConsent() async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
      });
      await FnthinkSettings(contract: contract).grantRelayConsent();
    }

    test('开关开着且同意过 ⇒ 交一次 keepAwake=true（循环在跑也不省这一发）', () async {
      await enableReceiveAndConsent();
      final calls = <({bool keepAwake, int? afterSeconds})>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          calls.add((keepAwake: keepAwake, afterSeconds: afterSeconds));
        },
      );

      await c.rearmPresenceAfterAuthorizationChange();

      expect(calls, [(keepAwake: true, afterSeconds: null)]);
      expect(
        calls,
        hasLength(1),
        reason:
            '`startIfEnabled` 对已在跑的循环是 already-running，不会重排；'
            '授权变更要的就是这一发额外的排程',
      );
    });

    test('开关关着 ⇒ 不排（关掉 = 不醒，不因一次回前台破例）', () async {
      final calls = <bool>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          calls.add(keepAwake);
        },
      );

      await c.rearmPresenceAfterAuthorizationChange();

      expect(calls, isEmpty);
    });

    test('没同意中转 ⇒ 不排', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
      });
      final calls = <bool>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          calls.add(keepAwake);
        },
      );

      await c.rearmPresenceAfterAuthorizationChange();

      expect(calls, isEmpty);
    });

    test('钩子抛异常 ⇒ 不向上抛（回前台那一格不能被一次排程失败带崩）', () async {
      await enableReceiveAndConsent();
      final c = coordinator(
        recorder: _LoopRecorder(),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          throw StateError('平台层忙');
        },
      );

      await expectLater(c.rearmPresenceAfterAuthorizationChange(), completes);
    });

    test('契约读不到 ⇒ 不排也不抛（间隔只有一个作者，不猜一个数）', () async {
      await enableReceiveAndConsent();
      final calls = <bool>[];
      final c = coordinator(
        recorder: _LoopRecorder(),
        contracts: FnthinkContractLoader(readAsset: (_) async => 'not json'),
        presenceNotice: ({required bool keepAwake, int? afterSeconds}) async {
          calls.add(keepAwake);
        },
      );

      await expectLater(c.rearmPresenceAfterAuthorizationChange(), completes);
      expect(calls, isEmpty);
    });
  });
}

class _FakeSigner implements FnthinkIdentitySigner {
  _FakeSigner(this.ok, {this.onProbe});

  final bool ok;
  final void Function()? onProbe;

  @override
  Future<String> call(List<int> canonicalBytes) async =>
      base64Encode(Uint8List(64));

  @override
  Future<bool> probe() async {
    if (onProbe != null) onProbe!();
    return ok;
  }

  @override
  Future<String?> publicKey() async => 'cHVibGljLWtleQ==';
}

/// 只记 URL、回一个空队列的假 HTTP。
class _FakeClient extends http.BaseClient {
  _FakeClient(this.asked);

  final List<String> asked;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    asked.add(request.url.toString());
    final body = utf8.encode(
      jsonEncode({
        'messages': <Object?>[],
        'receipts': <Object?>[],
        'pending': 0,
        'serverTime': 1700000000000,
        'pairRequests': <Object?>[],
      }),
    );
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

/// 记次数与入参的循环工厂：返回一个真循环，但传输是假的（排期也不真等）。
class _LoopRecorder {
  final List<FnthinkLoopSpec> specs = [];
  int polls = 0;

  /// 假的那一轮"取回"什么。第五片用它把后台轮次里的配对请求喂进来 ——
  /// 这一片要钉的正是"那一轮看到的请求，有没有人接住"。
  FnthinkPollStatus pollStatus = FnthinkPollStatus.ok;
  List<FnthinkPairRequest> pollPairRequests = const [];

  /// 这一轮"取回"的消息（P0 落库失败用例用）。
  List<FnthinkDelivered> pollMessages = const [];

  /// true ⇒ persist 抛异常（模拟磁盘满 / SQLCipher 密钥坏）。
  bool persistFails = false;

  /// T110 第二面：本机**发起过**的那些（含终态）。这一份也要有人接住。
  List<FnthinkSentPairRequest> pollSentPairRequests = const [];

  FnthinkReceiveLoop build(FnthinkLoopSpec spec) {
    specs.add(spec);
    return FnthinkReceiveLoop(
      poll: () async {
        polls++;
        return FnthinkReceiveOutcome(
          status: pollStatus,
          messages: pollMessages,
          pairRequests: pollPairRequests,
          sentPairRequests: pollSentPairRequests,
          nextDelay: const Duration(seconds: 20),
          reason: pollStatus == FnthinkPollStatus.ok ? null : 'simulated',
        );
      },
      ack: (id, result) async => const FnthinkAckResult(
        status: FnthinkPollStatus.ok,
        nextDelay: Duration.zero,
      ),
      persist: (_) async {
        if (persistFails) throw StateError('磁盘满');
        return true;
      },
      // 协调者塞进 spec 的那一行必须接上：不接，"后台那几轮的账"这件事在测试里就永远不发生，
      // 那条用例只会红在别处（或者谁也不红）。
      onRound: spec.onRound,
      schedule: (delay, callback) {
        final t = Timer(delay, callback);
        _timers.add(t);
        return t;
      },
    );
  }

  int get builds => specs.length;
}

final _timers = <Timer>[];
