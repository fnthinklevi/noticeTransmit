import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/pages/fnthink_consent_gate.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/models/fnthink_inbox_message.dart';
import 'package:notice_transmit/models/fnthink_pair_request_record.dart';
import 'package:notice_transmit/models/fnthink_channel.dart';
import 'package:notice_transmit/pages/fnthink_endpoint_page.dart';
import 'package:notice_transmit/pages/fnthink_peers_page.dart';
import 'package:notice_transmit/pages/fnthink_receive_page.dart';
import 'package:notice_transmit/pages/fnthink_remote_page.dart';
import 'package:notice_transmit/pages/fnthink_send_page.dart';
import 'package:notice_transmit/pages/fnthink_settings_page.dart';
import 'package:notice_transmit/widgets/card_action_sheet.dart';
import 'package:notice_transmit/widgets/channel_health_badge.dart';
import 'package:notice_transmit/widgets/fnthink_card.dart';
import 'package:notice_transmit/widgets/primary_action_button.dart';
import 'package:notice_transmit/services/channel_display.dart';
import 'package:notice_transmit/services/fnthink_channel_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_credential_store.dart';
import 'package:notice_transmit/theme/app_colors.dart';
import 'package:notice_transmit/services/fnthink_identity_service.dart';
import 'package:notice_transmit/services/fnthink_grant_items.dart';
import 'package:notice_transmit/services/fnthink_pair_link.dart';
import 'package:notice_transmit/services/fnthink_persist_retry_queue.dart';
import 'package:notice_transmit/services/fnthink_presence_scheduler.dart';
import 'package:notice_transmit/services/fnthink_receive_coordinator.dart';
import 'package:notice_transmit/services/fnthink_service_bridge.dart';
import 'package:notice_transmit/services/fnthink_receive_loop.dart';
import 'package:notice_transmit/services/fnthink_receiver_service.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:notice_transmit/services/channel_health_store.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/scroll_into_view.dart';
import '../test_setup.dart';

/// 幻念推送页（T44 的②③ + T42 的入口那半）—— 整条收货链路唯一的用户入口。
///
/// 这里钉的全是"界面说的话是不是真话"，每条都有一个"写歪了用户会怎么被骗"：
///  ① 只是**看一眼**这一页，不该生成任何凭证、不该动 KeyStore、不该把循环起来；
///  ② 起不来的时候不许把开关回弹 —— prefs 里已经是"开"的那一份，回弹说的是"你没点上"这句假话；
///     真相要两格分开：开关=用户要的，状态行=实际的，中间贴服务端/本机给的原话；
///  ③ "上一轮还在途"、"开关没开"、"这一轮取到 0 条"是三件不同的事，不许都显示成第三句；
///  ④ 换地址码必须**重启**循环：循环握的是启动那一刻定型的码，继续跑等于拿旧码签新的请求；
///  ⑤ 那笔账上界面时不许带标题与正文。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final contract = FnthinkContract.readFile();
  late Map<String, String?> disk;

  setUp(() {
    disk = {};
    // 心跳是 10 秒周期 Timer：widget 测试的假时钟不会自己收尾，收尾检查会判
    // "A Timer is still pending"。这一页不测心跳，关掉它，循环本身照起。
    debugFnthinkUiHeartbeatEnabled = false;
    SharedPreferences.setMockInitialValues({
      'flutter.${'fnthink.consent_version'}': 1,
    });
    // T118：那道同意门在 widget 测试里必须走同步读出来的契约（真 IO 在假时钟下不会完成）。
    debugFnthinkConsentSettingsOverride = FnthinkSettings(
      contract: FnthinkContract.readFile(),
    );
  });
  tearDown(() => debugFnthinkConsentSettingsOverride = null);
  tearDown(() => debugFnthinkUiHeartbeatEnabled = true);
  tearDown(clearNativeChannelStubs);

  /// `flutter_secure_storage` 与 `getFnthinkIdentity` 共用一枚桩：`disk` 就是那台机的加密盘。
  ///
  /// [presenceStatus] 喂的是「下一次自己醒」那一行读的那份原生状态（§4-9 片1d）：不传就是
  /// `null` ⇒ Dart 那侧映射成 `{0,0}` ⇒ 界面说「没在醒着」。要观察"开关一关那一行跟着变"，
  /// 传一个闭包进去，在测试里改它闭住的变量 —— 那一行的值必须**每次都从原生读**，
  /// 页面自己记一份的实现会在这条用例上露出来。
  void stubChannels({
    bool identityOk = true,
    Map<dynamic, dynamic>? Function()? presenceStatus,
    List<String>? calls,
    bool resetOk = true,
  }) {
    stubNativeChannels(
      onCall: (call) async {
        switch (call.method) {
          case 'resetFnthinkIdentity':
            calls?.add(call.method);
            if (!resetOk) {
              throw PlatformException(
                code: 'identity_reset_failed',
                message: 'KeyStore 删除失败',
              );
            }
            return true;
          case 'read':
            return disk[call.arguments['key'] as String];
          case 'write':
            disk[call.arguments['key'] as String] =
                call.arguments['value'] as String?;
            return null;
          case 'delete':
            disk.remove(call.arguments['key'] as String);
            return null;
          case 'getFnthinkIdentity':
            if (!identityOk) return null;
            return <String, Object?>{
              'publicKey': 'AAAApublicKeyBytesForTests',
              'plan': 'androidKeyStoreEd25519',
              'keystoreBacked': true,
            };
          case 'fnthinkPresenceStatus':
            return presenceStatus?.call();
          default:
            return null;
        }
      },
    );
  }

  final validAddress = FnthinkAddressCode.generate(contract).value;
  final validPairing = FnthinkPairingCode.generate(contract).value;

  /// 一套装配：可控的签名能力 + 只记账不碰网络的循环 + 数得到"循环被建了几次"，
  /// 外加**配对那一发的假服务器**（`armBody` / `armStatus` / `confirmBody`）—— 页面现在会真发
  /// 那一发，不打个假服务器进去，测试就是在依赖"flutter test 把真实 HTTP 挡掉了"这件事。
  _Harness harness({
    bool canSign = true,
    List<String> messages = const [],
    int pending = 0,
    List<FnthinkPairRequest> pairRequests = const [],
    List<FnthinkSentPairRequest> sentPairRequests = const [],
    Future<void> Function()? gate,
    bool contractOk = true,
    String? contractText,
    int armStatus = 200,
    String armBody =
        '{"armed":true,"expiresAt":1800000300000,"ttlSeconds":300,'
        '"serverTime":1800000000000}',
    int confirmStatus = 200,
    String confirmBody =
        '{"requestId":"pr_9","status":"approved","grantedLevel":"L1",'
        '"serverTime":1800000000000}',
    // #176 片3：B 侧那一发（`/pair`）。默认 200 + 一条 pending 请求 = "已提交，等对方同意"。
    int pairStatus = 200,
    String pairBody =
        '{"requestId":"pr_peer_1","status":"pending",'
        '"expiresAt":1800000300000,"serverTime":1800000000000}',
    int revokeStatus = 200,
    String revokeBody = '{"revoked":true,"serverTime":1800000000000}',
    int endpointStatus = 200,
    String endpointBody =
        '{"endpointId":"ep_7","secret":"ABCDEFGHIJKLMNOP2345678901",'
        '"postOnly":true,"serverTime":1800000000000}',
    int endpointListStatus = 200,
    // 默认"读到了，确实一把都没有"—— 这是最常见也最容易与"没读到"混为一谈的那一支。
    String endpointListBody = '{"endpoints":[],"serverTime":1800000000000}',
    int endpointRevokeStatus = 200,
    String endpointRevokeBody =
        '{"endpointId":"ep_new","revoked":true,"serverTime":1800000000000}',
    int endpointRotateStatus = 200,
    // 默认那把新口令是 Z 开头：断言"界面上出现的就是这一把"时不会与创建那一次的口令混。
    String endpointRotateBody =
        '{"endpointId":"ep_live","rotated":true,"secret":"ZZZ7RABQKPZ3STVWX234",'
        '"rotatingUntil":1800003600000,"serverTime":1800000000000}',
    int sendStatus = 202,
    String sendBody = '{"receipt":"queued","messageId":"m_send_1","action":"new","evicted":[]}',
    Future<FnthinkPeerWrite> Function(FnthinkPeer peer)? recordPeer,
    Future<bool> Function(String peerAddress)? removePeer,
    List<FnthinkPeer> peers = const [],
    // T116：预先落在「配对历史」那一格里的那几条（已结论的记录）。
    List<FnthinkPairRequestRecord> pairRows = const [],
    bool peersFail = false,
    ChannelHealth? Function(String host)? healthOf,
    // T157：可达性另读一族（`/health` 探针），与协议面分开。
    ChannelHealth? Function(String host)? reachabilityOf,
    // T95 片5：打开「切换服务」那一格时的**探测**与**记账**两个口。
    // 用例里让它们指向同一个真 ChannelHealthStore —— 这样"探完写的"与"选项读的"
    // 必须是同一份，漏接任何一边都当场看得见（页面自己判 reachable 会退成第二份口径）。
    Future<Map<String, Duration>> Function(
      List<String> hosts, {
      void Function(String host, Map<String, Object?> body)? onHealthBody,
    })?
    probeHosts,
    Future<void> Function({
      required String host,
      required bool reachable,
      required int latencyMs,
    })?
    recordHealth,
    // #176 片4：那条被点开的链接**判过之后的结论**。null = 这一页不是从链接进来的（常态）。
    FnthinkPairLinkOutcome? pairLink,
    // T98 片③：通道那一包的替身。勾上那一枚是会**连带建一条通道**的，
    // 那一步只能经接口被钉住（留真服务就是在依赖 sqflite，而这里刻意不开盘）。
    FnthinkChannelStore? channels,
    // P1-1：落库失败待重试队列。不传 ⇒ 页面那两行不画（"没接队列"与"队列是空的"分开）。
    FnthinkPersistRetryQueue? persistQueue,
  }) {
    final loader = FnthinkContractLoader(
      readAsset: (_) async {
        if (!contractOk) return '{ 这不是合法 JSON';
        // 少数用例要的是"契约里那个数改了，界面跟着改"——这时传一份改过的进来，
        // 而不是拿同一份契约去断言实现（那样写出来的断言永远绿：两边读的是同一个数）。
        if (contractText != null) return contractText;
        return File('server/protocol/fnthink-v1.json').readAsStringSync();
      },
    );
    final armAsked = <http.Request>[];
    final confirmAsked = <http.Request>[];
    final pairAsked = <http.Request>[];
    final revokeAsked = <http.Request>[];
    final endpointAsked = <http.Request>[];
    final endpointListAsked = <http.Request>[];
    final endpointRevokeAsked = <http.Request>[];
    final endpointRotateAsked = <http.Request>[];
    final sendAsked = <http.Request>[];
    final removed = <String>[];
    final peerRows = <FnthinkPeer>[];
    final peersShown = <FnthinkPeer>[...peers];
    // T116：配对请求那一份账的替身。⚠ **按 id 覆盖**，与生产的 `ConflictAlgorithm.replace`
    // 同一条语义 —— 用 List 累加会让"同一条写两次"在测试里长出两行、界面画两遍。
    // 传 `pairRows` 预置历史（"这台以前就落过账"），不传则由这一轮 poll / 发起 / 答复自己写进去。
    final pairLedger = <String, FnthinkPairRequestRecord>{
      for (final seed in pairRows) seed.requestId: seed,
    };
    var peerReads = 0;
    var builds = 0;
    final coordinator = FnthinkReceiveCoordinator(
      contracts: loader,
      signer: _StubSigner(canSign),
      persist: (_) async => true,
      // T116：那一份账的两个口。接上之后「已发起」「配对历史」两张卡读的都是**落账的结果**；
      // 漏接时它们退化成"只在内存里出现过"，而界面上看不出区别。
      storePairRequest: (record) async => pairLedger[record.requestId] = record,
      loadPairRequests: () async => pairLedger.values.toList(),
      // R354：配对历史删除三口的替身（长按单删 / 多选批删 / 全部清空）。
      deletePairRequest: (id) async => pairLedger.remove(id) == null ? 0 : 1,
      deletePairRequests: (ids) async {
        var removed = 0;
        for (final id in ids.toSet()) {
          if (pairLedger.remove(id) != null) removed++;
        }
        return removed;
      },
      clearPairRequests: () async {
        final removed = pairLedger.length;
        pairLedger.clear();
        return removed;
      },
      // 名单落库的替身：页面测试里不碰 sqflite，但要数得到"到底写没写、写的是哪一档"。
      // 写进去的那一行同时进 `peersShown`（= 下一次读名单就能读到它），这样"同意之后
      // 名单要重读一次"这条能被观察到，而不是只能靠数读取次数。
      recordPeer:
          recordPeer ??
          (peer) async {
            peerRows.add(peer);
            peersShown.add(peer);
            return FnthinkPeerWrite.created;
          },
      // 删行的替身：同样把 `peersShown` 改掉，于是"撤成之后那一行自己消失"是**读回来**的，
      // 不是页面自己把那一行从列表里剪掉的（那种实现当场看不出来，只会让守卫无处可钉）。
      removePeer:
          removePeer ??
          (addr) async {
            removed.add(addr);
            final before = peersShown.length;
            peersShown.removeWhere((p) => p.peerAddress == addr);
            return peersShown.length < before;
          },
      serviceFactory: (spec) => FnthinkReceiverService(
        contract: spec.contract,
        baseUri: spec.baseUri,
        signer: spec.signer,
        addressCode: spec.addressCode,
        client: MockClient((req) async {
          if (req.url.path == contract.apiPath('pairConfirm')) {
            confirmAsked.add(req);
            return http.Response(confirmBody, confirmStatus);
          }
          if (req.url.path == contract.apiPath('pair')) {
            pairAsked.add(req);
            return http.Response(
              pairBody,
              pairStatus,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          if (req.url.path == contract.apiPath('pairRevoke')) {
            revokeAsked.add(req);
            return http.Response(revokeBody, revokeStatus);
          }
          if (req.url.path == contract.apiPath('endpointCreate')) {
            endpointAsked.add(req);
            return http.Response(endpointBody, endpointStatus);
          }
          if (req.url.path == contract.apiPath('endpointList')) {
            endpointListAsked.add(req);
            // 带 content-type：那份载荷里可能有中文端点名（用户自己起的），而
            // `http.Response(body, code)` 在没有 content-type 时按 latin-1 编码，中文会在
            // 假服务器里就抛 ArgumentError —— 那是测试替身的形状问题，不是被测代码的问题。
            return http.Response(
              endpointListBody,
              endpointListStatus,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          if (req.url.path == contract.apiPath('endpointRevoke')) {
            endpointRevokeAsked.add(req);
            return http.Response(endpointRevokeBody, endpointRevokeStatus);
          }
          if (req.url.path == contract.apiPath('endpointRotate')) {
            endpointRotateAsked.add(req);
            return http.Response(
              endpointRotateBody,
              endpointRotateStatus,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          if (req.url.path == contract.apiPath('message')) {
            sendAsked.add(req);
            return http.Response(
              sendBody,
              sendStatus,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          armAsked.add(req);
          return http.Response(armBody, armStatus);
        }),
      ),
      loopFactory: (spec) {
        builds++;
        return FnthinkReceiveLoop(
          poll: () async {
            if (gate != null) await gate();
            return FnthinkReceiveOutcome(
              status: FnthinkPollStatus.ok,
              messages: [
                for (final id in messages)
                  FnthinkDelivered(
                    messageId: id,
                    type: 'notice',
                    item: '',
                    title: '机箱温度',
                    body: '温度 63 度（$id）',
                    sender: 'endpoint:ep_7',
                  ),
              ],
              pending: pending,
              pairRequests: pairRequests,
              sentPairRequests: sentPairRequests,
              nextDelay: const Duration(seconds: 20),
            );
          },
          ack: (id, result) async => const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          ),
          persist: (_) async => true,
          // 协调者塞进 spec 的那一行必须在这里接上：不接，测试里的"后台那一轮"就永远不会
          // 把账交给协调者（生产那一条链路由 `buildFnthinkReceiveLoop` 的守卫钉，
          // 而替身这边漏接时，红的是"这一格自己出现"那条 —— 它确实该红）。
          onRound: spec.onRound,
          schedule: (delay, callback) => Timer(Duration.zero, () {}),
        );
      },
    );
    // 名单的读替身：**两个页面共用同一个入口**（幻念推送页还把它交给远程指令发送那一格用）。
    // `peerReads` 数得到被读了几次 —— "点完同意之后那一格还是旧的"就是这么抓的。
    Future<List<FnthinkPeer>> loadPeersStub() async {
      peerReads++;
      if (peersFail) throw StateError('库打不开');
      return List<FnthinkPeer>.unmodifiable(peersShown);
    }

    return _Harness(
      // T94 片2：接收设置与远程执行那两张卡搬去了，它们要的 presence /
      //   healthOf / loadPeers 都从同一份替身走 —— 拆得功不应该在每一个入口重复一份。
      receivePage: FnthinkReceivePage(
        deps: FnthinkReceiveDeps(
          contracts: loader,
          coordinator: coordinator,
          presence: FnthinkPresenceScheduler(contracts: loader),
          loadPeers: loadPeersStub,
          healthOf: healthOf,
          persistQueue: persistQueue,
        ),
      ),
      // T97 片C：远程执行那一格搬成了独立一页。依赖是同一份替身；
      // gate 传「还不知道」（null）—— 那一页自己不看 gate（灰不灰在 hub 那一行上），
      // 这里传它只是为了让状态是确定的。
      remotePage: FnthinkRemotePage(
        deps: FnthinkRemoteDeps(
          contracts: loader,
          coordinator: coordinator,
          loadPeers: loadPeersStub,
          gate: () async => null,
        ),
      ),
      page: FnthinkSettingsPage(
        deps: FnthinkSettingsDeps(
          contracts: loader,
          coordinator: coordinator,
          identity: FnthinkIdentityService(),
          // 页面拿到的就是生产那一份（`status()` 读 `fnthinkPresenceStatus`），
          // 而通道那头由各条用例自己决定回什么。
          // T60：对着服务器的健康度读替身。默认 null ⇒ 那一行"从没发过"。
          healthOf: healthOf,
          // T157：可达性那一族（`/health` 探针）。
          reachabilityOf: reachabilityOf,
          // T95 片5：探测 + 记账（不传 = 这一格没接探测链路，页面此时什么都不做）。
          probeHosts: probeHosts,
          recordHealth: recordHealth,
        ),
        // T97 片A：这一页不再有「绑定」「接收」两行入口（那两页在通知引擎下面各有一行），
        // 所以它们不再从这里的 deps 表里过；名单读口只剩接收页与绑定页自己用。
        // T107：也不再需要 `endpointDeps` —— 端点那一行入口搬去了通知引擎，这一页里
        // 不再 push 那张页（原来的注释写着"留空 ⇒ 点那一下走 fromLocator() 当场抛"，
        // 现在这里没有那一下可点了）。
      ),
      // T94：绑定那几格搬到了这张独立页（推送引擎那侧）。同一个协调者、同一份名单读口
      // —— 而"两处都能进"这条要求两个入口必须指向**同一份状态**，所以它们共用替身而不是各造一份。
      peersPage: FnthinkPeersPage(
        deps: FnthinkPeersDeps(
          contracts: loader,
          coordinator: coordinator,
          loadPeers: loadPeersStub,
          // T98 片③ 的页面级证据要数得到"代建了几条通道"，所以这一包也走替身
          //  （不传时页面用真的 `FnthinkChannelService`，其余用例一字节没动）。
          channels: channels,
        ),
        pairLink: pairLink,
      ),
      // T97 片B：端点那一整格搬成了独立页。同一个协调者、同一份假服务器 ——
      // 两页各造一份替身时，建端点那一下到底发出去了就没有人能对账。
      endpointPage: FnthinkEndpointPage(
        deps: FnthinkEndpointDeps(contracts: loader, coordinator: coordinator),
      ),
      coordinator: coordinator,
      builds: () => builds,
      armAsked: () => armAsked,
      confirmAsked: () => confirmAsked,
      pairAsked: () => pairAsked,
      peerRows: () => peerRows,
      peersShown: () => peersShown,
      peerReads: () => peerReads,
      revokeAsked: () => revokeAsked,
      endpointAsked: () => endpointAsked,
      endpointListAsked: () => endpointListAsked,
      endpointRevokeAsked: () => endpointRevokeAsked,
      endpointRotateAsked: () => endpointRotateAsked,
      sendAsked: () => sendAsked,
      removed: () => removed,
    );
  }

  /// 推绑定页（T94）。两张页拉的 l10n 各自解一次：拉的句子那一个类型
  /// 只在自己那张页上存在，另一张页的取法只能读到自己的那个元素。
  Future<AppLocalizations> pumpPeers(WidgetTester tester, _Harness h) async {
    await tester.pumpWidget(
      AppRoot(locale: const Locale('zh'), dark: false, home: h.peersPage),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(FnthinkPeersPage)));
  }

  /// 推接收页（T94 片2）。两张页拉的 l10n 各自解一次。
  Future<AppLocalizations> pumpReceive(WidgetTester tester, _Harness h) async {
    await tester.pumpWidget(
      AppRoot(locale: const Locale('zh'), dark: false, home: h.receivePage),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(FnthinkReceivePage)));
  }

  /// 推远程控制页（T97 片C：那一格从接收页搬出来独立成页）。
  Future<AppLocalizations> pumpRemote(WidgetTester tester, _Harness h) async {
    await tester.pumpWidget(
      AppRoot(locale: const Locale('zh'), dark: false, home: h.remotePage),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(FnthinkRemotePage)));
  }

  /// 推端点页（T97 片B：那一整格搬成了独立一页）。l10n 仍按各自那张页解一次。
  Future<AppLocalizations> pumpEndpoint(WidgetTester tester, _Harness h) async {
    await tester.pumpWidget(
      AppRoot(locale: const Locale('zh'), dark: false, home: h.endpointPage),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(
      tester.element(find.byType(FnthinkEndpointPage)),
    );
  }

  Future<AppLocalizations> pump(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      AppRoot(locale: const Locale('zh'), dark: false, home: page),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(
      tester.element(find.byType(FnthinkSettingsPage)),
    );
  }

  group('看一眼不该发生的事', () {
    testWidgets('还没生成地址码 ⇒ 明说"还没生成"，并且盘上一个键都没写', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pump(tester, h.page);
      expect(
        find.text(l10n.fnthinkAddressCodeNone),
        findsOneWidget,
        reason: '空白会被读成"坏了"，而事实是还没到过需要它的那一刻',
      );
      expect(disk, isEmpty, reason: '只是看了一眼，不该落一枚凭证');
      expect(h.coordinator.isRunning, isFalse, reason: '看页面不等于把循环起来起来');
    });

    testWidgets('契约读不到 ⇒ 只剩那一条原因，开关那一格根本不存在', (tester) async {
      stubChannels();
      final h = harness(contractOk: false);
      await pump(tester, h.page);
      expect(
        find.byKey(const ValueKey('fnthink-contract-error')),
        findsOneWidget,
      );
      expect(
        find.byType(CupertinoSwitch),
        findsNothing,
        reason: '契约不在还让人翻开关，等于把一个值写进没人能解释的地方',
      );
    });

    testWidgets('存量地址码坏掉 ⇒ 原话贴出来，且绝不被自动换掉', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = 'TOO_SHORT!';
      final h = harness();
      await pump(tester, h.page);
      expect(
        find.byKey(const ValueKey('fnthink-credential-error')),
        findsOneWidget,
        reason: '自动换一枚的表现不是报错，而是别人白名单里那条指向一台不再存在的设备',
      );
      expect(
        disk[FnthinkCredentialStore.addressCodeKey],
        'TOO_SHORT!',
        reason: '自愈式换码正是这条判据最坏的实现方式',
      );
    });

    testWidgets('身份取不到 ⇒ 说成身份问题，不伪装成网络或未配置', (tester) async {
      stubChannels(identityOk: false);
      final h = harness();
      final l10n = await pump(tester, h.page);
      expect(find.text(l10n.fnthinkKeystoreUnknown), findsOneWidget);
    });
  });

  group('开关那一格与状态那一格', () {
    testWidgets('默认关 ⇒ 开关关着、"立即收取"是灰的', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      expect(
        tester
            .widget<CupertinoSwitch>(
              find.byKey(const ValueKey('fnthink-receive-switch')),
            )
            .value,
        isFalse,
      );
      expect(find.text(l10n.fnthinkStatusIdle), findsOneWidget);
      expect(
        // 断在**公共件**上（T100 片2 之后这枚主操作是 `PrimaryActionButton`）：
        // 它能点与否就是外层这一个 `onPressed` 直通到按钮，读里层等于把壳的形状钉死。
        tester
            .widget<PrimaryActionButton>(
              find.byKey(const ValueKey('fnthink-receive-now')),
            )
            .onPressed,
        isNull,
        reason: '关着时点它只会拿回 null，把按钮点亮是请用户来验证一条死路',
      );
    });

    testWidgets('翻开 ⇒ 写进 prefs、循环起来、状态行改口', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-switch')));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      // 注意读的是**不带前缀**的那个键：SharedPreferences 自己会加 `flutter.`，
      // 手抄前缀就变成找 `flutter.flutter.…`，那条断言会永远拿到 null（我第一版就是这么红的）。
      expect(prefs.getBool(FnthinkSettings.keyReceiveEnabled), isTrue);
      expect(h.builds(), 1);
      expect(h.coordinator.isRunning, isTrue);
      expect(find.text(l10n.fnthinkStatusRunning), findsOneWidget);
      expect(find.byKey(const ValueKey('fnthink-start-note')), findsNothing);
    });

    testWidgets('T137 验收③：渠道那句「只报自己那侧 + 一键跳」在位（T149 片2 后只留一行短说）', (
      tester,
    ) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-channel-disclosure')),
        findsOneWidget,
        reason: '厂商的悬浮/锁屏/声音开关读不回来，我们建渠道那侧的承诺必须自己说',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-channel-disclosure')),
            )
            .data,
        l10n.fnthinkChannelDisclosureShort,
        reason: '那一格画的是短说 —— key 还在而文字被换掉，就是把披露偷换了',
      );
      expect(
        find.text(l10n.fnthinkChannelDisclosure),
        findsNothing,
        reason: '维护者 2026-10-12 第 4 条：页面里不许再摊成段说明（长句归问号弹层）',
      );
      final open = find.byKey(const ValueKey('fnthink-open-channel-settings'));
      expect(open, findsOneWidget, reason: '跳系统渠道设置的那一枚按钮要在场');
      expect(find.text(l10n.fnthinkOpenChannelSettings), findsOneWidget);
    });

    testWidgets('点那枚问号 ⇒ 弹层起得来（定位串没漂）', (tester) async {
      stubChannels();
      final h = harness();
      await pumpReceive(tester, h);

      final help = find.byKey(
        const ValueKey('fnthink-channel-disclosure-help'),
      );
      await revealTo(tester, help);
      await tester.tap(help);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-channel-disclosure-help')),
        findsOneWidget,
        reason: '问号按 key 点得中：helpKey 被改形就是这一条先红，而不是"点了没反应"',
      );
    });

    testWidgets('弹层里那三档与厂商层读得到（正文不许被删）', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);

      final help = find.byKey(
        const ValueKey('fnthink-channel-disclosure-help'),
      );
      await revealTo(tester, help);
      await tester.tap(help);
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.fnthinkChannelDisclosure),
        findsOneWidget,
        reason:
            '整段搬丢了就等于"本机按最高档建渠道"这句承诺消失 —— 而页面上看着一切正常。'
            '这一族的两面都要钉：不许摊在页面上，也不许干脆删掉（T137 验收③的那一半）',
      );
    });

    testWidgets('起不来 ⇒ 开关**留在开**、原话贴在下面（不回弹、不谎称在跑）', (tester) async {
      stubChannels();
      final h = harness(canSign: false);
      final l10n = await pumpReceive(tester, h);
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-switch')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CupertinoSwitch>(
              find.byKey(const ValueKey('fnthink-receive-switch')),
            )
            .value,
        isTrue,
        reason: 'prefs 已经是开的那一份；回弹说的是"你没点上"，而真实情况是"点上了但起不来"',
      );
      expect(find.text(l10n.fnthinkStatusIdle), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('fnthink-start-note')))
            .data,
        contains('signing-unavailable'),
        reason: '五种起不来各有各的用户动作，归并成"出错了"就没了可诊断性',
      );
      expect(h.builds(), 0, reason: '签名能力没探测过就不该建循环');
    });

    testWidgets('关掉 ⇒ 循环停、状态行改回来', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-switch')));
      await tester.pumpAndSettle();
      expect(h.coordinator.isRunning, isFalse);
      expect(find.text(l10n.fnthinkStatusIdle), findsOneWidget);
    });
  });

  group('同意门那一格（T56）', () {
    testWidgets('还没同意 ⇒ 那句话与那一下都在；同意之后换成"已同意"那一句', (tester) async {
      stubChannels();
      // ⚠ 刻意**不**种同意键：这一条要观察的就是"从没同意过"那一份世界。
      SharedPreferences.setMockInitialValues({});
      final h = harness();
      final l10n = await pumpReceive(tester, h);

      expect(
        find.byKey(const ValueKey('fnthink-consent-pending')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-consent-agree')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkConsentPending), findsOneWidget);

      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-consent-agree')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-consent-agree')));
      await tester.pumpAndSettle();
      // 确认弹层必须真的开出来：这是"一次性显式同意"里"显式"两个字唯一的落点。
      expect(find.text(l10n.fnthinkConsentMsg), findsOneWidget);
      await tester.tap(find.text(l10n.fnthinkConsentAgree).last);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-consent-granted')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-consent-pending')),
        findsNothing,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getInt(FnthinkSettings.keyConsentVersion),
        isNotNull,
        reason: '确认之后必须真的落盘：否则下次进页面又要问一遍，而用户已经答过了',
      );
    });

    testWidgets('取消 ⇒ 一个字节都不写（不落半份同意）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({});
      final h = harness();
      final l10n = await pumpReceive(tester, h);

      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-consent-agree')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-consent-agree')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-consent-pending')),
        findsOneWidget,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(FnthinkSettings.keyConsentVersion), isNull);
    });
  });

  group('协议面那一行（T60 approach B；T157 改名）', () {
    testWidgets('协议请求成功 ⇒ 那一行说"协议面就绪"（不是猜的，是从协议面健康度读的）', (tester) async {
      stubChannels();
      final h = harness(
        healthOf: (_) =>
            const ChannelHealth(reachable: true, latencyMs: 42, probedAt: 1),
      );
      final l10n = await pumpReceive(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-server-health')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkHealthReachable), findsOneWidget);
    });

    testWidgets('协议请求失败 ⇒ 那一行说"协议面不可用"', (tester) async {
      stubChannels();
      final h = harness(
        healthOf: (_) =>
            const ChannelHealth(reachable: false, latencyMs: 0, probedAt: 1),
      );
      final l10n = await pumpReceive(tester, h);
      expect(find.text(l10n.fnthinkHealthUnreachable), findsOneWidget);
    });

    testWidgets('没有协议读数 ⇒ 那一行如实说"协议面未知"，不冒充正常', (tester) async {
      stubChannels();
      final h = harness(); // healthOf 默认 null
      final l10n = await pumpReceive(tester, h);
      expect(find.text(l10n.fnthinkHealthNever), findsOneWidget);
    });

    testWidgets('还没同意中转 ⇒ 那一行根本不画（"还没同意"不该被读成"服务器坏了"）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({}); // 刻意不种同意
      final h = harness(
        healthOf: (_) =>
            const ChannelHealth(reachable: false, latencyMs: 0, probedAt: 1),
      );
      await pumpReceive(tester, h);
      expect(find.byKey(const ValueKey('fnthink-server-health')), findsNothing);
    });
  });

  group('立即收取那一发', () {
    testWidgets('有货 ⇒ 上界面的是那笔账，而账里没有标题与正文', (tester) async {
      stubChannels();
      final h = harness(messages: const ['m_1'], pending: 2);
      await pumpReceive(tester, h);
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-switch')));
      await tester.pumpAndSettle();
      await revealTo(tester, find.byKey(const ValueKey('fnthink-receive-now')));
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-now')));
      await tester.pumpAndSettle();
      final text = tester
          .widget<Text>(find.byKey(const ValueKey('fnthink-last-round')))
          .data!;
      expect(text, contains('取 1'));
      expect(text, contains('待取 2'));
      expect(text, isNot(contains('机箱温度')));
      expect(text, isNot(contains('温度 63 度')));
    });

    testWidgets('上一轮还在途 ⇒ 说"还在途"，不许说成"取 0 条"', (tester) async {
      stubChannels();
      final gate = Completer<void>();
      final h = harness(gate: () => gate.future, messages: const ['m_1']);
      final l10n = await pumpReceive(tester, h);
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-switch')));
      await tester.pumpAndSettle();
      // 起循环的那一轮此刻卡在 poll 上，这一发拿回的是"整轮跳过"那份账。
      await revealTo(tester, find.byKey(const ValueKey('fnthink-receive-now')));
      await tester.tap(find.byKey(const ValueKey('fnthink-receive-now')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkReceiveSkipped), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-last-round')),
        findsNothing,
        reason: '把"跳过"显示成"取 0 条"，用户读到的是"服务器那边没有货"',
      );
      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  group('T94→T97 片A：这一页只管这台设备自己', () {
    testWidgets('「绑定」「接收」那两行入口不在这张页上（每件事只有一个入口）', (tester) async {
      stubChannels();
      final h = harness(
        peers: const [
          FnthinkPeer(
            peerAddress: '8KMNPQRSTVWX999777',
            publicKey: 'AAAA',
            level: 'L1',
            grantedAt: 1780000111000,
            requestId: 'pr_9',
          ),
        ],
      );
      final l10n = await pump(tester, h.page);

      // 这两行原来就在这张页上，点进去的是「绑定页」与「接收页」—— 而那两页在
      // 「通知引擎 → 幻念推送」下面**各有一行**（`engine-fnthink-peers` / `engine-fnthink-receive`）。
      // 同一个决定两个入口，改了一处就会忘了另一处；而这两行卡片不携带任何只有它才有的信息。
      for (final gone in const [
        'fnthink-peers-entry',
        'fnthink-receive-entry',
      ]) {
        expect(
          find.byKey(ValueKey(gone)),
          findsNothing,
          reason: '$gone 又长回这张页上了 ⇒ 第二棵树回来了',
        );
      }
      // 标题也跟着主语换：这张页不再是什么都往这里放的混合页。
      expect(find.text(l10n.fnthinkSettingsTitle), findsOneWidget);
    });

    testWidgets('这一页上不再有名单与待确认请求那两张卡', (tester) async {
      stubChannels();
      final h = harness(
        peers: const [
          FnthinkPeer(
            peerAddress: '8KMNPQRSTVWX999777',
            publicKey: 'AAAA',
            level: 'L1',
            grantedAt: 1780000111000,
            requestId: 'pr_9',
          ),
        ],
      );
      await pump(tester, h.page);

      expect(
        find.byKey(const ValueKey('fnthink-pair-peer')),
        findsNothing,
        reason:
            '绑定那两张卡搬走之后，它们不得在这里还留一份——'
            '留着只会让管理员以为它们还在这台设备上受保护',
      );
      expect(find.byKey(const ValueKey('fnthink-peers-empty')), findsNothing);
    });
  });

  testWidgets('「接入端点」那一行**不再**留在这页（T107：入口都收在通知引擎那一块）', (tester) async {
    stubChannels();
    final h = harness();
    await pump(tester, h.page);

    // 旧的一条用例是「这一行在、点得动、进到端点页」——它搬走了，所以这里断的是**反面**：
    // 同一张页有两个入口的话，改了一处就会忘另一处（T107 立的就是这一条）。
    expect(
      find.byKey(const ValueKey('fnthink-endpoint-entry')),
      findsNothing,
      reason:
          '这一页里还留着通往端点页的那一行 ⇒ 通知引擎那一行与这一行会各指一处，'
          '而端点页本身只需要一个入口',
    );
    // 搬走的是那一行，不是整页：这台设备自己的两格必须还在。
    expect(
      find.byKey(const ValueKey('fnthink-address-code')),
      findsOneWidget,
      reason: '删一行删过头了：身份那一格也不见了，用户就没有看地址码的地方了',
    );
    expect(
      h.endpointAsked(),
      isEmpty,
      reason: '只是打开这一页 ⇒ 一发都不该出去（这一条从它还在混合页时就这样判）',
    );
  });

  group('三件套面板', () {
    testWidgets('挂出口令 ⇒ 口令显示出来，并顺手把地址码补上（口令没有落点的码等于没口令）', (tester) async {
      stubChannels();
      final h = harness();
      await pump(tester, h.page);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      expect(disk.containsKey(FnthinkCredentialStore.addressCodeKey), isTrue);
      expect(disk.containsKey(FnthinkCredentialStore.pairingCodeKey), isTrue);
      expect(
        find.text(disk[FnthinkCredentialStore.pairingCodeKey]!),
        findsOneWidget,
      );
    });

    testWidgets('口令挂了多久：时间戳缺失 ⇒ 显示"未知"，不许显示 0 秒', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.pairingCodeKey] = validPairing;
      final h = harness();
      final l10n = await pump(tester, h.page);
      final text = tester
          .widget<Text>(find.byKey(const ValueKey('fnthink-pairing-age')))
          .data!;
      expect(text, l10n.fnthinkPairingHeld(l10n.unknown));
      expect(text, isNot(contains('0')));
    });

    // ── 挂口令那一发：界面必须分得清"本机记下了"与"服务器收下了" ──
    // 这三条各对一个"写歪了用户怎么被骗"：把两件事说成一件，对端扫码只会拿到"口令不存在"，
    // 而这一台上写着"已挂出 5 分钟"；反过来把"不知道"演成"没挂上"会清空一串仍然有效的码。

    testWidgets('服务器回了过期时间 ⇒ 明说"服务器已收到"，口令与倒计时同时在场', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pump(tester, h.page);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-pairing-acked')),
        findsOneWidget,
        reason: l10n.fnthinkPairingAcked,
      );
      expect(find.byKey(const ValueKey('fnthink-pairing-age')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-pairing-local-only')),
        findsNothing,
      );
      // T126 片2：同一句结论要**当场也弹一次**（维护者 2026-10-10 第 1 条）。
      // `findsNWidgets(2)` 钉的是"弹层与小字逐字相同"—— 各写一句就是两个结论。
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(find.text(l10n.fnthinkOutcomeDone), findsOneWidget);
      expect(find.text(l10n.fnthinkPairingAcked), findsNWidgets(2));
      expect(h.armAsked(), hasLength(1));
      expect(
        h.armAsked().single.url.path,
        contract.apiPath('pairArm'),
        reason: '那一发要打到契约声明的门上，而不是页面自己拼的某条路径',
      );
    });

    testWidgets('服务器没确认 ⇒ 说"只有这台记下了"，且**不清空那串仍然有效的码**', (tester) async {
      stubChannels();
      final h = harness(armBody: '{"serverTime":1800000000000}');
      final l10n = await pump(tester, h.page);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      // T126 片2：没上到服务器 ⇒ 弹的是"这一步没做成"（正文那句由单一作者给，含原因原话，
      // 测试不钉它的字面 —— 钉字面就等于把内核的 reason 抄进用例）。
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(find.text(l10n.fnthinkOutcomeFailed), findsOneWidget);
      expect(find.text(l10n.fnthinkOutcomeDone), findsNothing);
      final code = disk[FnthinkCredentialStore.pairingCodeKey]!;
      expect(
        find.text(code),
        findsOneWidget,
        reason: '它在本机确实还有效（倒计时也在走）；抹掉它是替服务器撒第二次谎',
      );
      expect(find.byKey(const ValueKey('fnthink-pairing-acked')), findsNothing);
      final note = tester
          .widget<Text>(
            find.byKey(const ValueKey('fnthink-pairing-local-only')),
          )
          .data!;
      expect(
        note,
        isNot(contains('signing-unavailable')),
        reason: '这一条的原因是"服务器没给过期时间"，别套上身份问题的原话',
      );
      expect(note, isNotEmpty);
    });

    testWidgets('签不出来 ⇒ 一个字节都不发，但把原话贴在界面上', (tester) async {
      stubChannels();
      final h = harness(canSign: false);
      await pump(tester, h.page);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      expect(h.armAsked(), isEmpty);
      final note = tester
          .widget<Text>(
            find.byKey(const ValueKey('fnthink-pairing-local-only')),
          )
          .data!;
      expect(
        note,
        contains('signing-unavailable'),
        reason: '身份问题被折叠成"出错了"，用户就会去检查一直好好的网络',
      );
    });

    testWidgets('进页面读到本机存着一枚 ⇒ 说"没问过服务器"，且不替用户重发那一发', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.pairingCodeKey] = validPairing;
      final h = harness();
      await pump(tester, h.page);
      expect(
        find.byKey(const ValueKey('fnthink-pairing-unknown')),
        findsOneWidget,
        reason: '这一台没发过那一发；显示成"已收到"或"没收到"都是在编',
      );
      expect(
        h.armAsked(),
        isEmpty,
        reason: '加载时顺手重发 = 页面自己造了一次用户没要求的网络请求（还会把口令消耗掉）',
      );
    });

    testWidgets('重置地址码：取消 ⇒ 码一个字都不动', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness();
      final l10n = await pump(tester, h.page);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-reset-code')));
      await tester.tap(find.byKey(const ValueKey('fnthink-reset-code')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();
      expect(disk[FnthinkCredentialStore.addressCodeKey], validAddress);
      expect(h.builds(), 0);
    });

    testWidgets('重置地址码：确认 ⇒ 换新码，并且正在跑的循环被重启（旧码不许继续签）', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness();
      final l10n = await pump(tester, h.page);
      // T94 片2：开关那一格已经在「接收与远程执行」那张独立页上，
      //   这里要的只是「循环正在跑」这个前提 ⇒ 把开关写进 prefs 再直接启协调者。
      await FnthinkSettings(contract: contract).setReceiveEnabled(true);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(h.builds(), 1);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-reset-code')));
      await tester.tap(find.byKey(const ValueKey('fnthink-reset-code')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      final fresh = disk[FnthinkCredentialStore.addressCodeKey];
      expect(fresh, isNot(validAddress));
      expect(find.text(fresh!), findsOneWidget);
      expect(h.builds(), 2, reason: '循环手里握的是启动那一刻定型的地址码，不重启就是拿旧码签新的请求');
    });

    testWidgets('重置身份：取消 ⇒ 密钥、地址码、口令一个字都不动', (tester) async {
      final calls = <String>[];
      stubChannels(calls: calls);
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      disk[FnthinkCredentialStore.pairingCodeKey] = validPairing;
      final h = harness();
      final l10n = await pump(tester, h.page);
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-reset-identity')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-reset-identity')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(disk[FnthinkCredentialStore.addressCodeKey], validAddress);
      expect(disk[FnthinkCredentialStore.pairingCodeKey], validPairing);
    });

    testWidgets('重置身份：确认 ⇒ 原生删钥后换新码、撤口令并重启循环', (tester) async {
      final calls = <String>[];
      stubChannels(calls: calls);
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      disk[FnthinkCredentialStore.pairingCodeKey] = validPairing;
      final h = harness();
      final l10n = await pump(tester, h.page);
      await FnthinkSettings(contract: contract).setReceiveEnabled(true);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(h.builds(), 1);
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-reset-identity')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-reset-identity')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(calls, ['resetFnthinkIdentity']);
      expect(
        disk[FnthinkCredentialStore.addressCodeKey],
        isNot(validAddress),
        reason: '身份换了地址码必须跟着换，否则新公钥会被服务端按旧码拒掉',
      );
      expect(disk[FnthinkCredentialStore.pairingCodeKey], isNull);
      expect(h.builds(), 2, reason: '循环手里握着旧地址码与旧身份，必须重启');
    });

    testWidgets('重置身份：原生删钥失败 ⇒ 不换地址码、不撤口令、不重启，并如实报错', (tester) async {
      final calls = <String>[];
      stubChannels(calls: calls, resetOk: false);
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      disk[FnthinkCredentialStore.pairingCodeKey] = validPairing;
      final h = harness();
      final l10n = await pump(tester, h.page);
      await FnthinkSettings(contract: contract).setReceiveEnabled(true);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(h.builds(), 1);
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-reset-identity')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-reset-identity')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(calls, ['resetFnthinkIdentity']);
      expect(disk[FnthinkCredentialStore.addressCodeKey], validAddress);
      expect(disk[FnthinkCredentialStore.pairingCodeKey], validPairing);
      expect(h.builds(), 1);
      expect(find.text(l10n.fnthinkResetIdentityFailed), findsOneWidget);
    });

    testWidgets('挂出后配对页读到同一枚（两页各自现读，不缓存）', (tester) async {
      stubChannels();
      final h = harness();
      await pump(tester, h.page);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      final code = disk[FnthinkCredentialStore.pairingCodeKey]!;
      expect(find.text(code), findsOneWidget, reason: '设置页先得看到刚挂出的那一枚');

      // 换到配对页：同一枚必须还在。两页是独立路由，卡里不缓存来源 ——
      // 谁把口令存进页面字段，这条就会红（切页后读到的是另一份旧快照）。
      await pumpPeers(tester, h);
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pairing-code-value')),
      );
      expect(
        find.text(code),
        findsOneWidget,
        reason: '配对页看不到刚挂出的口令 ⇒ 现场还得跳回设置页读',
      );
    });
  });

  group('服务地址', () {
    testWidgets('多写了 scheme ⇒ 贴出校验原话，值一个字都不改', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pump(tester, h.page);
      final before = contract.str(const ['transport', 'endpoints', 'default']);
      // 这一格在 ListView 的折叠线以下：不先滚进视口，tap 打在一个够不着的坐标上。
      // ⚠ 必须用 `revealTo`（滚到它被 build 出来）而不是 `ensureVisible`：名单那一格加进来之后
      //    服务地址卡已经落在 cacheExtent 之外，`ensureVisible` 拿到的是空 finder。
      final edit = find.widgetWithText(FnthinkInlineAction, l10n.edit);
      await revealTo(tester, edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-host-input')),
        'https://Push.Example.COM',
      );
      // T90 片8：地址那枚弹层换成了共享输入弹层 ⇒ 保存那颗按 key 点（不再认 TextButton，两类外壳都命中同一位）。
      await tester.tap(find.byKey(const ValueKey('ios-input-confirm')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('fnthink-host-error')))
            .data,
        contains('scheme'),
      );
      expect(find.text(before!), findsOneWidget, reason: '校验没过就不该改值');
    });

    group('双地域选择（T76）', () {
      // 这一格此前**零用例**：`declaredHosts` 在服务层被钉住了（两台、来自契约、互不相同），
      // 但「页面上那枚按钮点下去到底换没换」没人验 —— 而那正是用户唯一能碰到的一步。
      testWidgets('点开是契约声明的那两台；选完之后当前那台跟着换', (tester) async {
        stubChannels();
        final h = harness();
        final l10n = await pump(tester, h.page);
        final intl = contract.str(const [
          'transport',
          'endpoints',
          'international',
        ])!;
        final mland = contract.str(const [
          'transport',
          'endpoints',
          'mainland',
        ])!;

        // 默认那台（契约 default）。
        //
        // ⚠ 先 `revealTo` 再断言：服务地址卡在折叠线以下，host 又是**异步**读出来的
        // —— 不滚进视口就断言，拿到的是「还没 build」而不是"值不对"（本条第一版就栽在这里：
        // 报出来是"找不到 push.fnthink.top"，看起来像契约读错，其实是那一格根本没被 build）。
        final sw = find.byKey(const ValueKey('fnthink-host-switch'));
        await revealTo(tester, sw);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('fnthink-host-value')))
              .data,
          intl,
          reason: '默认那台必须逐字等于契约的 endpoints.default（代码里不许有兜底域名）',
        );

        await tester.tap(sw);
        await tester.pumpAndSettle();

        // ⚠ **两台都必须还在候选里**：探测不通该显示"不可用"，而不是把那一档从候选拿走
        //   —— 拿走之后用户就没有回去的路（§6 的口径）。
        expect(find.text(intl), findsWidgets, reason: '国际那台不见了');
        expect(find.text(mland), findsWidgets, reason: '大陆那台不见了');
        // T95 片5 之后选项描述是「地区 · 这一台能不能用」一句合成的，所以按包含断言。
        expect(
          find.textContaining(l10n.fnthinkHostRegionMainland),
          findsWidgets,
        );
        expect(
          find.textContaining(l10n.fnthinkHostRegionInternational),
          findsWidgets,
        );

        await tester.tap(find.text(mland));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('fnthink-host-value')))
              .data,
          mland,
          reason:
              '选完大陆那台，界面上"当前连的是哪台"必须跟着换 ——'
              '不换的话用户以为切了，实际请求还发往旧那台',
        );
        // 换完这一格仍然要能手动填（自部署要填契约里没有的第三个地址）
        expect(
          find.byKey(const ValueKey('fnthink-host-switch')),
          findsOneWidget,
        );
      });

      testWidgets('换到当前这一台：弹层关掉，值不变（不是"什么都没发生"）', (tester) async {
        stubChannels();
        final h = harness();
        final l10n = await pump(tester, h.page);
        final intl = contract.str(const [
          'transport',
          'endpoints',
          'international',
        ])!;
        final sw = find.byKey(const ValueKey('fnthink-host-switch'));
        await revealTo(tester, sw);
        await tester.pumpAndSettle();
        await tester.tap(sw);
        await tester.pumpAndSettle();
        // ⚠ 点**地区标签**而不是域名：弹层开着时当前那台的域名在「当前值」与「选项」
        //   两处都出现，`find.text(host)` 匹配 2 个 ⇒ tap 落不下去（本条第一版就栽在这）。
        await tester.tap(
          find.textContaining(l10n.fnthinkHostRegionInternational),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('fnthink-host-value')))
              .data,
          intl,
        );
        // 弹层已关（选项不该还在）
        expect(
          find.textContaining(l10n.fnthinkHostRegionInternational),
          findsNothing,
        );
      });

      // ===== T95 片5：这一格的健康度 =====
      testWidgets('打开「切换服务」⇒ 两台各探一次、结论进单点、选项上说得出来', (tester) async {
        stubChannels();
        // 探测与读写共用**同一个真 store**：探完写的、与选项读的必须是同一份，
        // 页面自己判 reachable 就会长成第二份口径（T01 那次"设置页说正常、首页说未知"）。
        final store = ChannelHealthStore();
        final probed = <String>[];
        final h = harness(
          healthOf: (host) => store.of(kFnthinkServerFamily, host),
          reachabilityOf: (host) => store.of(kFnthinkReachabilityFamily, host),
          probeHosts: (hosts, {onHealthBody}) async {
            probed.addAll(hosts);
            // ⚠ T155：正文按**契约声明的那个键**给（`onHealthBody` 收到的是
            //   `/health` 的整份 JSON）—— 这里用真契约取键名，不写一个字面量。
            for (final h in hosts) {
              onHealthBody?.call(h, {contract.versionEchoHealthKey: 'match'});
            }
            // 只有第一台答（第二台探不通）。
            return {hosts.first: const Duration(milliseconds: 40)};
          },
          recordHealth:
              ({required host, required reachable, required latencyMs}) =>
                  store.record(
                    kFnthinkReachabilityFamily,
                    host,
                    reachable: reachable,
                    latencyMs: latencyMs,
                  ),
        );
        final l10n = await pump(tester, h.page);
        final sw = find.byKey(const ValueKey('fnthink-host-switch'));
        await revealTo(tester, sw);
        await tester.pumpAndSettle();
        await tester.tap(sw);
        await tester.pumpAndSettle();

        expect(probed, hasLength(2), reason: '两台各探一次：只探当前那台就换台 = 拿旧数据替用户拍板');
        // 结论进了单点：一台通、一台不通（这是这条链的牙齿 —— 界面上那两句是它的影子）。
        final intlHost = contract.str(const [
          'transport',
          'endpoints',
          'international',
        ])!;
        final mlandHost = contract.str(const [
          'transport',
          'endpoints',
          'mainland',
        ])!;
        // T157：探针写的是**可达性**族；协议面族在这一条里仍然是空的。
        expect(
          store.of(kFnthinkReachabilityFamily, intlHost)!.reachable,
          isTrue,
        );
        expect(
          store.of(kFnthinkReachabilityFamily, mlandHost)!.reachable,
          isFalse,
        );
        expect(store.of(kFnthinkServerFamily, intlHost), isNull);
        // 通的那台在**选项上**报时延，不通那台说"连不上" —— 两句都得在屏上，
        // 而**不通那台也还在候选里**（§6 口径：标不可用，不拿掉）。
        // 选项上那句仍是"连通 · 40 ms"；卡片那一格改用可达性自己的说法。
        // 两者读同一份可达性记录，但不共用措辞，也不许把协议面那一格一起点亮。
        expect(
          find.textContaining(l10n.healthReachable(40)),
          findsOneWidget,
          reason: '选项与卡片都还在说同一句 = 两格没有分开',
        );
        expect(find.textContaining(l10n.healthUnreachable), findsOneWidget);
        expect(find.text(l10n.fnthinkReachabilityLabel), findsOneWidget);
        expect(find.text(l10n.fnthinkProtocolLabel), findsOneWidget);
        final reach = tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-host-reachability')),
            )
            .data!;
        expect(reach, contains('40'));
        expect(reach, contains('可达'));
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('fnthink-host-protocol')))
              .data,
          l10n.fnthinkProtocolUnverified,
          reason: '/health 报了契约版本但没有任何协议请求成功过 ⇒ 只能说未验证',
        );
        expect(
          find.textContaining(l10n.fnthinkHostRegionMainland),
          findsWidgets,
        );
        expect(
          find.textContaining(l10n.fnthinkHostRegionInternational),
          findsWidgets,
        );
      });

      testWidgets('没接探测链路时不编结论：两台都只说"状态未知"，不是"连通"', (tester) async {
        stubChannels();
        final h = harness(); // probeHosts / recordHealth 都不给
        final l10n = await pump(tester, h.page);
        final sw = find.byKey(const ValueKey('fnthink-host-switch'));
        await revealTo(tester, sw);
        await tester.pumpAndSettle();
        await tester.tap(sw);
        await tester.pumpAndSettle();

        expect(find.textContaining(l10n.statusUnknown), findsNWidgets(2));
        expect(find.textContaining(l10n.healthUnreachable), findsNothing);
      });

      testWidgets('服务器那一格拆成两行：可达性读 /health，协议面读协议请求', (tester) async {
        stubChannels();
        final now = DateTime.now().millisecondsSinceEpoch;
        final h = harness(
          healthOf: (_) =>
              ChannelHealth(reachable: true, latencyMs: 66, probedAt: now),
          reachabilityOf: (_) =>
              ChannelHealth(reachable: true, latencyMs: 40, probedAt: now),
        );
        await pump(tester, h.page);
        await revealTo(
          tester,
          find.byKey(const ValueKey('fnthink-host-switch')),
        );
        await tester.pumpAndSettle();

        final reach = tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-host-reachability')),
            )
            .data!;
        expect(reach, contains('40'));
        expect(reach, contains('可达'));
        final proto = tester
            .widget<Text>(find.byKey(const ValueKey('fnthink-host-protocol')))
            .data!;
        expect(proto, contains('就绪'));
        expect(proto, contains('幻念请求成功'));
        expect(proto, isNot(contains('40')));
        expect(proto, isNot(contains('在线')));
      });
    });

    group('T157：服务可达与协议面两格', () {
      Future<String> readout(WidgetTester tester, String key) async {
        await revealTo(
          tester,
          find.byKey(const ValueKey('fnthink-host-switch')),
        );
        await tester.pumpAndSettle();
        return tester.widget<Text>(find.byKey(ValueKey(key))).data!;
      }

      testWidgets('只有 /health 可达 ⇒ 服务可达、协议面只说未知', (tester) async {
        stubChannels();
        final h = harness(
          reachabilityOf: (_) => ChannelHealth(
            reachable: true,
            latencyMs: 40,
            probedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        final l10n = await pump(tester, h.page);
        final reach = await readout(tester, 'fnthink-host-reachability');
        final proto = await readout(tester, 'fnthink-host-protocol');
        expect(reach, contains('40'));
        expect(reach, contains('可达'));
        expect(proto, l10n.fnthinkProtocolNever);
        expect(proto, isNot(contains('就绪')));
        expect(proto, isNot(contains('在线')));
      });

      testWidgets('协议面成功 ⇒ 就绪；可达性没读数 ⇒ 还没探测过', (tester) async {
        stubChannels();
        final h = harness(
          healthOf: (_) => ChannelHealth(
            reachable: true,
            latencyMs: 66,
            probedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        final l10n = await pump(tester, h.page);
        final reach = await readout(tester, 'fnthink-host-reachability');
        final proto = await readout(tester, 'fnthink-host-protocol');
        expect(reach, l10n.fnthinkReachabilityNever);
        expect(proto, contains('就绪'));
        expect(proto, contains('幻念请求成功'));
      });

      testWidgets('协议面过期 ⇒ 说上次成功于 X 前、当前未知，不说就绪', (tester) async {
        stubChannels();
        final h = harness(
          healthOf: (_) => ChannelHealth(
            reachable: true,
            latencyMs: 66,
            probedAt: DateTime.now().millisecondsSinceEpoch - 40 * 60 * 1000,
          ),
        );
        await pump(tester, h.page);
        final proto = await readout(tester, 'fnthink-host-protocol');
        expect(proto, contains('当前未知'));
        expect(proto, contains('40 分钟前'));
        expect(proto, isNot(contains('就绪')));
      });
    });

    group('T168：手动测延迟那一枚', () {
      /// 探测与记账两个替身指向**同一份 map** —— "写进去的那一份"与"读数读的那一份"
      /// 必须同源。分成两份容器时，漏接任何一边都只表现为"界面上停在上一轮的数"，
      /// 而那正是这套用例最难发现的一种假绿。
      ({
        List<List<String>> probed,
        Map<String, ChannelHealth> store,
        Future<Map<String, Duration>> Function(
          List<String> hosts, {
          void Function(String host, Map<String, Object?> body)? onHealthBody,
        })
        probe,
        Future<void> Function({
          required String host,
          required bool reachable,
          required int latencyMs,
        })
        record,
      })
      fakeProbeHosts(
        Map<String, Duration> Function(List<String> hosts, int round) answer,
      ) {
        final probed = <List<String>>[];
        final store = <String, ChannelHealth>{};
        return (
          probed: probed,
          store: store,
          probe: (hosts, {onHealthBody}) async {
            final round = probed.length + 1;
            probed.add(hosts);
            return answer(hosts, round);
          },
          record:
              ({required host, required reachable, required latencyMs}) async {
                store[host] = ChannelHealth(
                  reachable: reachable,
                  latencyMs: latencyMs,
                  probedAt: DateTime.now().millisecondsSinceEpoch,
                );
              },
        );
      }

      Future<String> hostOnScreen(WidgetTester tester) async => tester
          .widget<Text>(find.byKey(const ValueKey('fnthink-host-value')))
          .data!;

      testWidgets('点一下：只探屏幕上这一台，并把读数换成这一轮', (tester) async {
        stubChannels();
        final probe = fakeProbeHosts(
          (hosts, round) => {
            for (final h in hosts) h: const Duration(milliseconds: 42),
          },
        );
        final h = harness(
          probeHosts: probe.probe,
          recordHealth: probe.record,
          reachabilityOf: (host) => probe.store[host],
        );
        await pump(tester, h.page);
        final btn = find.byKey(const ValueKey('fnthink-host-probe'));
        await revealTo(tester, btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        final shown = await hostOnScreen(tester);
        expect(probe.probed, [
          [shown],
        ], reason: '测延迟只该打屏幕上这一台；把候选两台都打一遍是「切换服务」那一格的口径');
        expect(probe.store[shown]?.reachable, isTrue);
        expect(probe.store[shown]?.latencyMs, 42);
        final reach = tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-host-reachability')),
            )
            .data!;
        expect(reach, contains('42'));
        expect(reach, contains('可达'));
      });

      testWidgets('只测不改：不落地址、不重启收件循环', (tester) async {
        stubChannels();
        final probe = fakeProbeHosts(
          (hosts, round) => {
            for (final h in hosts) h: const Duration(milliseconds: 42),
          },
        );
        final h = harness(
          probeHosts: probe.probe,
          recordHealth: probe.record,
          reachabilityOf: (host) => probe.store[host],
        );
        await pump(tester, h.page);
        final buildsBefore = h.builds();
        final btn = find.byKey(const ValueKey('fnthink-host-probe'));
        await revealTo(tester, btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        // ⚠ 这一枚**只测不改**：地址是用户设的那一份，收件循环是"地址变了"才需要重启。
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString(FnthinkSettings.keyHost),
          isNull,
          reason: '点一次测延迟就把地址落盘 ⇒ 读数是副作用，用户以为自己在看数、其实换了服务器',
        );
        expect(
          h.builds(),
          buildsBefore,
          reason: '测延迟重启了收件循环 —— 那一发属于改地址，不属于"再看一眼"',
        );
        expect(h.coordinator.isRunning, isFalse);
      });

      testWidgets('在飞那一档：文案换「正在测延迟…」、这枚禁用、转圈在场，收尾全收回', (tester) async {
        stubChannels();
        final done = Completer<Map<String, Duration>>();
        final asked = <String>[];
        final h = harness(
          probeHosts: (hosts, {onHealthBody}) async {
            asked.addAll(hosts);
            return done.future;
          },
          recordHealth: ({
            required host,
            required reachable,
            required latencyMs,
          }) async {},
        );
        final l10n = await pump(tester, h.page);
        final btn = find.byKey(const ValueKey('fnthink-host-probe'));
        await revealTo(tester, btn);
        await tester.tap(btn);
        // 只推进一帧：探测还挂着，此时断的是"在飞"那三件事。
        await tester.pump();
        expect(find.text(l10n.fnthinkHostProbing), findsOneWidget);
        expect(
          tester.widget<FnthinkInlineAction>(btn).onPressed,
          isNull,
          reason: '在飞时再点就是发第二发探测；禁掉比"这次点击被忽略了"诚实',
        );
        expect(find.byType(CupertinoActivityIndicator), findsOneWidget);

        done.complete({asked.single: const Duration(milliseconds: 7)});
        await tester.pumpAndSettle();
        expect(
          find.text(l10n.fnthinkHostProbeNow),
          findsOneWidget,
          reason: '探完不把文案换回来，屏幕上就常驻一句正在做的谎',
        );
        expect(find.byType(CupertinoActivityIndicator), findsNothing);
      });

      testWidgets('探不到 ⇒ 翻成不可达，不许停在上一轮那 42 毫秒', (tester) async {
        stubChannels();
        // 第一轮答、第二轮不答：只断"界面没有 42"是不够的，那会让"从没探过"
        // 与"这一轮探失败了"长成一个样 —— 两者本来就是两件事（与 `null 不是 false` 同族）。
        final probe = fakeProbeHosts(
          (hosts, round) => switch (round) {
            1 => {for (final h in hosts) h: const Duration(milliseconds: 42)},
            _ => {},
          },
        );
        final h = harness(
          probeHosts: probe.probe,
          recordHealth: probe.record,
          reachabilityOf: (host) => probe.store[host],
        );
        await pump(tester, h.page);
        final btn = find.byKey(const ValueKey('fnthink-host-probe'));
        await revealTo(tester, btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();
        final first = tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-host-reachability')),
            )
            .data!;
        expect(first, contains('42'));

        await tester.tap(btn);
        await tester.pumpAndSettle();
        final shown = await hostOnScreen(tester);
        expect(probe.store[shown]?.reachable, isFalse);
        final second = tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-host-reachability')),
            )
            .data!;
        expect(second, contains('不可达'));
        expect(
          second,
          isNot(contains('42')),
          reason: '留着上一轮的毫秒数 = 用一次的旧读数替这一台说话',
        );
      });

      testWidgets('没接探测链路时那一枚什么都不写（不许退化成"没探到就当可达"）', (tester) async {
        stubChannels();
        // ⚠ 记账口与读口**照旧接上**，只把探测口留空：否则这条用例恒真 ——
        //   它要防的正是"探不到就顺手写一发可达"，那个分支必须有地方留下痕迹才看得见。
        final probe = fakeProbeHosts((hosts, round) => {});
        final h = harness(
          recordHealth: probe.record,
          reachabilityOf: (host) => probe.store[host],
        );
        final l10n = await pump(tester, h.page);
        final btn = find.byKey(const ValueKey('fnthink-host-probe'));
        await revealTo(tester, btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();
        expect(
          probe.store,
          isEmpty,
          reason: '探测链路没接也把结论写进健康度 ⇒ 那一发"可达"是凭空报出来的',
        );
        final reach = tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-host-reachability')),
            )
            .data!;
        expect(reach, l10n.fnthinkReachabilityNever);
        expect(
          h.coordinator.isRunning,
          isFalse,
          reason: '探测链路没接也把循环起来 ⇒ 一次只读动作长出了写的副作用',
        );
      });
    });

    testWidgets('合法值按归一后的那一份显示（大小写不是两台服务）', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pump(tester, h.page);
      // 这一格在 ListView 的折叠线以下：不先滚进视口，tap 打在一个够不着的坐标上。
      // 同上一条：这一格已经在 cacheExtent 之外。
      final edit = find.widgetWithText(FnthinkInlineAction, l10n.edit);
      await revealTo(tester, edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-host-input')),
        'PUSH.Example:8443',
      );
      // T90 片8：地址那枚弹层换成了共享输入弹层 ⇒ 保存那颗按 key 点（不再认 TextButton，两类外壳都命中同一位）。
      await tester.tap(find.byKey(const ValueKey('ios-input-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('push.example:8443'), findsOneWidget);
      expect(find.byKey(const ValueKey('fnthink-host-error')), findsNothing);
      final resetDefault = find.byKey(const ValueKey('fnthink-host-default'));
      await revealTo(tester, resetDefault);
      await tester.pumpAndSettle();
      await tester.tap(resetDefault);
      await tester.pumpAndSettle();
      expect(
        find.text(contract.str(const ['transport', 'endpoints', 'default'])!),
        findsOneWidget,
      );
    });

    testWidgets('换地址与恢复默认都重启循环：屏幕上写的那个地址，就是正在取货的那个', (tester) async {
      // 理由与"重置地址码必须重启"是同一条：循环手里握的是**启动那一刻定型的 spec**
      // （baseUri 就在里面）。不重启的表现是"地址明明改了，货还是从旧地址取"，
      // 而用户下一个动作是把地址改回来 —— 那一改同样"没反应"，两下叠起来就是"这页坏了"。
      stubChannels();
      final h = harness();
      final l10n = await pump(tester, h.page);
      // T94 片2：开关那一格已经在「接收与远程执行」那张独立页上，
      //   这里要的只是「循环正在跑」这个前提 ⇒ 把开关写进 prefs 再直接启协调者。
      await FnthinkSettings(contract: contract).setReceiveEnabled(true);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(h.builds(), 1, reason: '先把循环弄成"正在跑"，下面才有"该不该重启"可问');

      final edit = find.widgetWithText(FnthinkInlineAction, l10n.edit);
      await revealTo(tester, edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-host-input')),
        'push.example:8443',
      );
      // T90 片8：地址那枚弹层换成了共享输入弹层 ⇒ 保存那颗按 key 点（不再认 TextButton，两类外壳都命中同一位）。
      await tester.tap(find.byKey(const ValueKey('ios-input-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('push.example:8443'), findsOneWidget);
      expect(h.builds(), 2, reason: '改了地址而循环没重启 ⇒ 界面与在跑的那一份各说一段');

      final resetDefault = find.byKey(const ValueKey('fnthink-host-default'));
      await revealTo(tester, resetDefault);
      await tester.pumpAndSettle();
      await tester.tap(resetDefault);
      await tester.pumpAndSettle();
      expect(h.builds(), 3, reason: '恢复默认也是换地址，同一记重启');
    });

    testWidgets('校验没过（值没改）⇒ 不该白重启一次循环', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pump(tester, h.page);
      // T94 片2：开关那一格已经在「接收与远程执行」那张独立页上，
      //   这里要的只是「循环正在跑」这个前提 ⇒ 把开关写进 prefs 再直接启协调者。
      await FnthinkSettings(contract: contract).setReceiveEnabled(true);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(h.builds(), 1);

      final edit = find.widgetWithText(FnthinkInlineAction, l10n.edit);
      await revealTo(tester, edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-host-input')),
        'https://push.example.com',
      );
      // T90 片8：地址那枚弹层换成了共享输入弹层 ⇒ 保存那颗按 key 点（不再认 TextButton，两类外壳都命中同一位）。
      await tester.tap(find.byKey(const ValueKey('ios-input-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fnthink-host-error')), findsOneWidget);
      expect(h.builds(), 1, reason: '值都没落库就重启，等于把"改了没反应"做成"每改一次断一次线"');
    });
  });

  group('待确认的配对请求（T42 第五片）', () {
    FnthinkPairRequest request(String level, {String name = ''}) =>
        FnthinkPairRequest(
          requestId: 'pr_9',
          requester: '8KMNPQRSTVWX999777',
          requesterPublicKey: 'AAAA',
          level: level,
          peerName: name,
        );

    /// 把"后台那一轮带回一条请求"这件事装好，再把页面盖上去。
    ///
    /// ⚠ 顺序是**先盖页面、后起循环**，然后靠 `tester.pump()` 推进那一轮：
    /// `testWidgets` 跑在 fake-async 时区里，`pumpEventQueue()` 那种"等真实事件队列"的写法
    /// 在这里不会自己走（`Future.delayed` 只有 pump 才推进），整个用例会挂死在
    /// `pumpAndSettle` 上 —— 第一版就在这里停了十分钟。
    /// 这个顺序恰好钉的是本片真正要的东西：页面开着的时候，后台那一轮带回来的请求**自己上界面**。
    Future<({AppLocalizations l10n, _Harness h})> openWith(
      WidgetTester tester, {
      required List<FnthinkPairRequest> requests,
      List<FnthinkSentPairRequest> sentRequests = const [],
      int confirmStatus = 200,
      String? confirmBody,
      Future<FnthinkPeerWrite> Function(FnthinkPeer peer)? recordPeer,
      FnthinkChannelStore? channels,
    }) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRequests: requests,
        sentPairRequests: sentRequests,
        confirmStatus: confirmStatus,
        confirmBody:
            confirmBody ??
            '{"requestId":"pr_9","status":"approved","grantedLevel":"L1",'
                '"serverTime":1800000000000}',
        recordPeer: recordPeer,
        channels: channels,
      );
      final l10n = await pumpPeers(tester, h);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      // 同意门那一格（T56）加进来之后，待确认列表落到懒建范围之外了 ⇒ 必须**滚到它被
      // build 出来**再断言，否则「这一格自己出现」看起来像没出现（这正是 5.15 闸门那次
      // 「首页底部卡片没被构建」的同一族）。
      // ⚠ 只在真的该有那一行时滚：`revealTo` 找不到目标会一直滚，而「没有人请求」那条
      // 断言的正是"这一格不存在"—— 对着不存在的目标滚，测试会挂在超时上。
      if (requests.isNotEmpty) {
        await revealTo(
          tester,
          find.byKey(const ValueKey('fnthink-pair-request-pr_9')),
        );
      }
      return (l10n: l10n, h: h);
    }

    // ⚠ 这一组里凡是走 `openWith` 的用例，第一行都必须是 `stubChannels()`：
    //   漏了它 `pumpAndSettle()` 不收敛（整条挂到超时，报的是 "did not complete"，
    //   看起来像"页面坏了"，其实这一格没装通道store）。
    testWidgets('待确认那一行带出对面自报的名字，地址码仍然在前（T128 片3）', (tester) async {
      stubChannels();
      await openWith(tester, requests: [request('L1', name: '客厅那台')]);
      expect(
        find.textContaining('8KMNPQRSTVWX999777 (客厅那台)'),
        findsOneWidget,
        reason: '顺序不能反：能被核对的是那 18 位，名字只是少查一次',
      );
    });

    testWidgets('对面没报名字 ⇒ 那一行只剩地址码，不写「未命名」', (tester) async {
      stubChannels();
      await openWith(tester, requests: [request('L1')]);
      expect(find.textContaining('8KMNPQRSTVWX999777 请求与本机配对'), findsOneWidget);
      expect(
        find.textContaining('(未命名)'),
        findsNothing,
        reason: '替它编一个名字就是本机在替对面说它自己没说过的话',
      );
    });

    // ⚠ 这里试过加一条页面级用例（后台那一轮带回 approved ⇒ 名单咽喉收到那一行），
    //   结果 `tester.pumpAndSettle()` 在那条用例上不收敛、整条挂住（两轮各停 4-5 分钟，
    //   根因未定位）。升格这件事的证据现在在两处：`test/services/fnthink_receive_coordinator_test.dart`
    //   的「approved 那一发升格成名单行」三条，与 `test/database/fnthink_peers_test.dart` 的
    //   空读数四条。页面屏幕上那一行的观感归真机复验（roadmap T130 片3 登记）。

    testWidgets('本机有过结论 ⇒「配对历史」那一格自己出现：谁 · 哪一档 · 什么结论（T116）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRows: [
          outgoingPairRequest(
            requestId: 'pr_hist',
            target: '7YD4RKQPBM8XZ3VHNT',
            level: 'L1',
            status: 'approved',
            createdAt: 1700000000000,
            changedAt: 1700000060000,
            updatedAt: 1700000060000,
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-history-pr_hist')),
      );
      expect(find.text(l10n.fnthinkPairHistoryTitle), findsOneWidget);
      expect(find.textContaining('7YD4RKQPBM8XZ3VHNT'), findsWidgets);
      expect(
        find.textContaining(l10n.fnthinkPairStateApproved),
        findsOneWidget,
        reason: '历史那一行要说的是结论（服务端那个词翻成人话），不是"还在等"',
      );
      expect(
        find.textContaining(l10n.fnthinkPairHistoryOutgoing),
        findsOneWidget,
      );
      // 有结论的那条**不该再出现在「我发起过的配对请求」里**（那是"还在等"那一格）：
      // 两格都画它，用户读到的是"既在等、又已经同意"。
      expect(find.text(l10n.fnthinkPairRequestsSent), findsNothing);
    });

    testWidgets('还没落过账 ⇒ 历史那一格不出现，也**不说**"没有历史"（空有三种来路）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPairHistoryTitle), findsNothing);
      expect(find.text(l10n.fnthinkPairRequestsSent), findsNothing);
    });

    // ── R354：配对历史管理（§1.4）────────────────────────────────────────
    FnthinkPairRequestRecord historySeed(
      String id, {
      String status = 'approved',
      int changedAt = 1700000060000,
    }) => outgoingPairRequest(
      requestId: id,
      target: '7YD4RKQPBM8XZ3V${id.padLeft(3, '0').substring(0, 3)}',
      level: 'L1',
      status: status,
      createdAt: 1700000000000,
      changedAt: changedAt,
      updatedAt: changedAt,
    );

    Future<void> tapDialogText(WidgetTester tester, String text) async {
      final dialog = find.byType(CupertinoAlertDialog);
      expect(dialog, findsOneWidget);
      await tester.tap(find.descendant(of: dialog, matching: find.text(text)));
      await tester.pumpAndSettle();
    }

    testWidgets('历史区挪到设备页最底部：在身份卡之后（R354）', (tester) async {
      // 拉高视口，让名单卡 / 身份卡 / 历史卡同时在树上，才能比上下位置。
      await tester.binding.setSurfaceSize(const Size(800, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRows: [
          historySeed('a01'),
          historySeed('a02', status: 'denied', changedAt: 1700000050000),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-history-a01')),
      );
      expect(find.text(l10n.fnthinkIdentitySection), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(l10n.fnthinkIdentitySection)).dy,
        lessThan(tester.getTopLeft(find.text(l10n.fnthinkPairHistoryTitle)).dy),
        reason: '历史区应挪到名单与身份卡之后（设备页最底部）',
      );
    });

    testWidgets('历史区限高（≤320dp / 屏高 40%）并内嵌滚动，不把整页撑长（R354）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRows: [
          for (var i = 0; i < 12; i++)
            historySeed(
              'h${i.toString().padLeft(2, '0')}',
              changedAt: 1700000060000 - i * 1000,
            ),
        ],
      );
      await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-history-clear-all')),
      );
      final scrollBox = find.byKey(
        const ValueKey('fnthink-pair-history-scroll'),
      );
      expect(scrollBox, findsOneWidget);
      final height = tester.getSize(scrollBox).height;
      expect(height, lessThanOrEqualTo(320));
      expect(
        height,
        lessThan(12 * 44),
        reason: '12 行历史必须被限高裁住，而不是按 528dp 撑长整页',
      );
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('fnthink-pair-history-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(
        scrollable.position.maxScrollExtent,
        greaterThan(0),
        reason: '超出限高的历史要在卡片内部滚动，而不是把整页拉长',
      );
    });

    testWidgets('长按历史行：取消不删；确认后只删那一条，既有 key 仍按 requestId（R354）', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRows: [
          historySeed('d01'),
          historySeed('d02', status: 'denied', changedAt: 1700000050000),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      final item = find.byKey(const ValueKey('fnthink-pair-history-item-d01'));
      await revealTo(tester, item);
      // 长按 → 二次确认
      await tester.longPress(item);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPairHistoryDeleteOneTitle), findsOneWidget);
      await tapDialogText(tester, l10n.cancel);
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-d01')),
        findsOneWidget,
        reason: '取消后这一行还在',
      );
      // 再长按 → 确认删除
      await tester.longPress(item);
      await tester.pumpAndSettle();
      await tapDialogText(tester, l10n.confirmDelete);
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-d01')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-d02')),
        findsOneWidget,
        reason: '单删只删被长按的那一条',
      );
    });

    testWidgets('多选模式：勾选 / 全选与取消全选 / 按结论选择 / 删除所选（R354）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRows: [
          historySeed('m01'),
          historySeed('m02'),
          historySeed('m03', status: 'denied', changedAt: 1700000050000),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-history-manage')),
      );
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-manage')),
      );
      await tester.pumpAndSettle();
      final count = find.byKey(
        const ValueKey('fnthink-pair-history-selected-count'),
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-check-m01')),
        findsOneWidget,
      );
      expect(tester.widget<Text>(count).data, l10n.selectedCount(0));

      // 行勾选框
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-check-m01')),
      );
      await tester.pump();
      expect(tester.widget<Text>(count).data, l10n.selectedCount(1));
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-check-m01')),
      );
      await tester.pump();
      expect(tester.widget<Text>(count).data, l10n.selectedCount(0));

      // 一键全选 / 取消全选
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-select-all')),
      );
      await tester.pump();
      expect(tester.widget<Text>(count).data, l10n.selectedCount(3));
      expect(find.text(l10n.fnthinkPairHistoryDeselectAll), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-select-all')),
      );
      await tester.pump();
      expect(tester.widget<Text>(count).data, l10n.selectedCount(0));
      expect(find.text(l10n.fnthinkPairHistorySelectAll), findsOneWidget);

      // 按结论选择（approved 两条）
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-select-by-outcome')),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(CardActionSheet);
      expect(sheet, findsOneWidget);
      await tester.tap(
        find.descendant(
          of: sheet,
          matching: find.text(l10n.fnthinkPairStateApproved),
        ),
      );
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(tester.widget<Text>(count).data, l10n.selectedCount(2));

      // 删除所选 → 二次确认
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-history-delete-selected')),
      );
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-delete-selected')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.fnthinkPairHistoryDeleteSelectedTitle),
        findsOneWidget,
      );
      await tapDialogText(tester, l10n.confirmDelete);
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-m01')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-m02')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-m03')),
        findsOneWidget,
        reason: '按结论只选 approved，denied 那条不该被一起删',
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-manage')),
        findsOneWidget,
        reason: '批量删除后退出多选模式',
      );
    });

    testWidgets('取消多选不动任何行（R354）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(pairRows: [historySeed('c01')]);
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-history-manage')),
      );
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-manage')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-select-all')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-history-select-cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-check-c01')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-c01')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-manage')),
        findsOneWidget,
      );
      expect(l10n.fnthinkPairHistoryManage, isNotEmpty);
    });

    testWidgets('全部清空：取消保留；确认后历史整格消失（R354）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRows: [
          historySeed('k01'),
          historySeed('k02', status: 'expired', changedAt: 1700000040000),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tester.pumpAndSettle();
      final clearAll = find.byKey(
        const ValueKey('fnthink-pair-history-clear-all'),
      );
      await revealTo(tester, clearAll);
      await tester.tap(clearAll);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPairHistoryClearAllTitle), findsOneWidget);
      expect(find.text(l10n.fnthinkPairHistoryClearAllMsg(2)), findsOneWidget);
      await tapDialogText(tester, l10n.cancel);
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-k01')),
        findsOneWidget,
      );
      await tester.tap(clearAll);
      await tester.pumpAndSettle();
      await tapDialogText(tester, l10n.confirmDelete);
      expect(find.text(l10n.fnthinkPairHistoryTitle), findsNothing);
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-k01')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-history-k02')),
        findsNothing,
      );
    });

    testWidgets('有人请求配对 ⇒ 这一格自己出现，两下都在', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L1')]);
      expect(
        find.byKey(const ValueKey('fnthink-pair-request-pr_9')),
        findsOneWidget,
        reason: '后台每轮带回来的东西要能自己上界面：用户挂出口令之后是盯着屏幕等的',
      );
      expect(
        find.text(
          ctx.l10n.fnthinkPairRequestLine(
            '8KMNPQRSTVWX999777',
            'L1',
            // 替身那条请求没带创建时刻 ⇒ 这一句说 '—'，不拿"此刻"凑一条看起来刚刚请求过的。
            '—',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-approve-pr_9')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-deny-pr_9')),
        findsOneWidget,
      );
    });

    testWidgets('没有人请求 ⇒ 这一格根本不存在', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: const []);
      expect(
        find.text(ctx.l10n.fnthinkPairRequests),
        findsNothing,
        reason: '一张永远空的表等于让界面猜',
      );
      expect(find.byKey(const ValueKey('fnthink-pair-answer')), findsNothing);
    });

    // ── T110 第二面：本机发起过的那些（等对面答复）也要在页上有一格 ──
    FnthinkSentPairRequest sentRow({
      String id = 'pr_5',
      String target = '7YD4RKQPBM8XZ3VHNT',
      String status = 'approved',
      FnthinkPairRequestState state = FnthinkPairRequestState.approved,
      int statusAt = 0,
    }) => FnthinkSentPairRequest(
      requestId: id,
      target: target,
      status: status,
      state: state,
      level: 'L1',
      createdAt: DateTime.now().millisecondsSinceEpoch - 7 * 60 * 1000,
      expiresAt: DateTime.now().millisecondsSinceEpoch + 60 * 1000,
      statusAt: statusAt,
    );

    testWidgets('我发起过 ⇒ 「已发出的请求」这一格自己出现，行上是那台、那一档、那一句状态', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: const [],
        sentRequests: [sentRow()],
      );
      expect(
        find.text(ctx.l10n.fnthinkPairRequestsSent),
        findsOneWidget,
        reason: '发起之后两边都没有落点，正是这一条任务要修的缺口',
      );
      expect(
        find.text(
          ctx.l10n.fnthinkPairSentLine(
            '7YD4RKQPBM8XZ3VHNT',
            'L1',
            ctx.l10n.fnthinkPairStateApproved,
            // 没带"状态变更那一刻"⇒ 退到发起那一刻，说的是"7 分钟前"，不是"刚刚"。
            '7 分钟前',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('这一格里一个按钮都没有：同意只能由对面那台点', (tester) async {
      stubChannels();
      await openWith(tester, requests: const [], sentRequests: [sentRow()]);
      expect(
        find.byKey(const ValueKey('fnthink-pair-approve-pr_5')),
        findsNothing,
        reason: '在这台"替对面点头"正是契约 pairing.autoApprove=false 禁的那一下',
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-deny-pr_5')),
        findsNothing,
      );
    });

    testWidgets('对面还没答 ⇒ 说的是"还在等对方答复"，不是"失败了"', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: const [],
        sentRequests: [
          sentRow(
            id: 'pr_6',
            status: 'pending',
            state: FnthinkPairRequestState.pending,
          ),
        ],
      );
      expect(
        find.textContaining(ctx.l10n.fnthinkPairStatePending),
        findsOneWidget,
      );
      expect(
        find.textContaining(ctx.l10n.fnthinkPairStateApproved),
        findsNothing,
      );
    });

    testWidgets('词表外的状态词 ⇒ 把原话摊出来，不翻译成"被拒"也不翻译成"失败"', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: const [],
        sentRequests: [
          sentRow(
            id: 'pr_7',
            status: 'granted',
            state: FnthinkPairRequestState.unknown,
          ),
        ],
      );
      expect(
        find.textContaining(ctx.l10n.fnthinkPairStateUnknown('granted')),
        findsOneWidget,
        reason: '契约换了词表而这份实现没跟上时，说"不认识"才能让人去查，猜一个结论会让人去重扫一次码',
      );
    });

    testWidgets('没发起过 ⇒ 这一格不存在，也不说一句"没有被拒绝过"', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: const [],
        sentRequests: const [],
      );
      expect(find.text(ctx.l10n.fnthinkPairRequestsSent), findsNothing);
      expect(
        find.textContaining(ctx.l10n.fnthinkPairStateDenied),
        findsNothing,
      );
    });

    testWidgets('同意之前要二次确认，弹层上写的是本机实际会给到的那一档', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L3')]);
      final approve = find.byKey(const ValueKey('fnthink-pair-approve-pr_9'));
      await centerInView(tester, approve);
      await tester.pumpAndSettle();
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(
        find.text(ctx.l10n.fnthinkPairAskMsg('8KMNPQRSTVWX999777', 'L2')),
        findsOneWidget,
        reason: '让用户在他以为的档位上按下同意，而实际授出去的是另一档，那一下点得就没有意义',
      );
      expect(ctx.h.confirmAsked(), isEmpty, reason: '弹层还没点确认，那一发不该已经出去');
    });

    testWidgets('界面上那一句说的是服务端回的档位，不是用户点的那一档', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: [request('L2')],
        // 服务端那侧还有一道自己的封顶：本机发 L2，它记的是 L1。
        confirmBody:
            '{"requestId":"pr_9","status":"approved","grantedLevel":"L1",'
            '"serverTime":1800000000000}',
      );
      await _tapPair(tester, ctx.l10n, approve: true);
      expect(
        find.text(ctx.l10n.fnthinkPairApproved('8KMNPQRSTVWX999777', 'L1')),
        findsOneWidget,
      );
      expect(
        find.text(ctx.l10n.fnthinkPairApproved('8KMNPQRSTVWX999777', 'L2')),
        findsNothing,
        reason: '名单与界面要跟着服务端那一份走，否则显示 L2 而对面被限在 L1',
      );
      expect(ctx.h.peerRows().single.level, 'L1');
    });

    testWidgets('答复过的那一条不再出现（服务端一条只答一次）', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L1')]);
      await _tapPair(tester, ctx.l10n, approve: true);
      expect(
        find.byKey(const ValueKey('fnthink-pair-request-pr_9')),
        findsNothing,
        reason: '留着那一行等于请用户再点一下，而第二下只会换回一句同形的 403',
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-answer')),
        findsOneWidget,
        reason: '行消失了但结论要留得住：回头看不出自己同意还是被拒，等于没记账',
      );
    });

    testWidgets('服务端认了却没回档位 ⇒ 说"本机名单没写"，不说"已同意"', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        confirmBody:
            '{"requestId":"pr_9","status":"approved","grantedLevel":null,'
            '"serverTime":1800000000000}',
      );
      await _tapPair(tester, ctx.l10n, approve: true);
      expect(find.text(ctx.l10n.fnthinkPairNoGrantedLevel), findsOneWidget);
      expect(
        find.text(ctx.l10n.fnthinkPairApproved('8KMNPQRSTVWX999777', 'L1')),
        findsNothing,
        reason: '不知道记到哪一档就不能写成"已同意"—— 那一格后面是给"取消配对"用的',
      );
      expect(ctx.h.peerRows(), isEmpty);
    });

    testWidgets('同一个地址码换了公钥 ⇒ 明说"一行都没改"', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        recordPeer: (_) async => FnthinkPeerWrite.keySwapped,
      );
      await _tapPair(tester, ctx.l10n, approve: true);
      expect(
        find.text(ctx.l10n.fnthinkPairKeySwapped('8KMNPQRSTVWX999777')),
        findsOneWidget,
        reason: '报成"已同意"就是这台设备替用户点了"同意换钥"',
      );
    });

    // ── T98 片②：批准那一屏顺手把**本机这两段**办掉 ─────────────────────────
    // 三段链（对方授权 / 本机那一勾 / 一条目标=它的通道）原本要用户在三个地方各点一次，
    // 而"点完同意却发现还是发不出去"就是这次的缺陷形状。这里钉的是：勾了才代办、
    // 代办的恰好是本机那两段（**不是**对面那台的同意），以及名单没写成时一段都不办。
    Future<void> tickOutbound(WidgetTester tester) async {
      final sw = find.byKey(const ValueKey('fnthink-pair-approve-outbound'));
      await revealTo(tester, sw);
      await centerInView(tester, sw);
      await tester.pumpAndSettle();
      await tester.tap(sw);
      await tester.pumpAndSettle();
    }

    testWidgets('勾上再同意 ⇒ 出站两段当场办掉，并且说清还缺对面那一次', (tester) async {
      stubChannels();
      final store = _FakeChannelStore();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        channels: store,
      );
      await tickOutbound(tester);
      await _tapPair(tester, ctx.l10n, approve: true);

      expect(store.forwardWrites, [
        (peer: '8KMNPQRSTVWX999777', value: true),
      ], reason: '办的是**这一台**：写别台就是把刚同意的那个人换成另一个');
      expect(store.created, hasLength(1));
      expect(store.created.single.target, '8KMNPQRSTVWX999777');
      expect(
        find.byKey(const ValueKey('fnthink-pair-one-way')),
        findsOneWidget,
        reason: '代办了两段却不说明白"对面那台还没同意"，用户读到的就是"点一次两边都通了"',
      );
      // T149 片7：页面上那一行是短说；整段（写下两段授权／各住在被投那台／还欠逐条项）在问号里。
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('fnthink-pair-one-way')))
            .data,
        ctx.l10n.fnthinkPairApprovedOneWayShort,
        reason: '挂在这一格底下的必须是短说，不然这一族又搬回页面上了',
      );
      expect(
        find.text(ctx.l10n.fnthinkPairApprovedOneWay),
        findsNothing,
        reason: '整段不许同时挂在页面上',
      );
      final oneWayHelp = find.byKey(
        const ValueKey('fnthink-pair-one-way-help'),
      );
      await revealTo(tester, oneWayHelp);
      await tester.tap(oneWayHelp);
      await tester.pumpAndSettle();
      expect(
        find.text(ctx.l10n.fnthinkPairApprovedOneWay),
        findsOneWidget,
        reason:
            '「L2/L3 要对面那台自己在它的同意屏上勾」是这一屏唯一说清"还没全通"的出处 —— '
            '搬进问号时把它搬丢，界面上看着一切正常，而用户下一次就当着一次落空的面去发指令',
      );
    });

    testWidgets('没勾 ⇒ 一段都不代办，那句"还缺一半"也不出现', (tester) async {
      stubChannels();
      final store = _FakeChannelStore();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        channels: store,
      );
      await _tapPair(tester, ctx.l10n, approve: true);

      expect(store.forwardWrites, isEmpty);
      expect(store.created, isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-pair-one-way')),
        findsNothing,
        reason: '没代办还说"这边已经能往它发了" ⇒ 这一句是假的',
      );
    });

    testWidgets('拒绝 ⇒ 出站两段一段都不办', (tester) async {
      stubChannels();
      final store = _FakeChannelStore();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        channels: store,
      );
      // 先勾上再点拒绝：那一枚勾的是"同意时顺手办"，拒绝不该替用户开任何权限。
      await tickOutbound(tester);
      await _tapPair(tester, ctx.l10n, approve: false);

      expect(store.forwardWrites, isEmpty, reason: '划掉一条请求却同时把它设为往外发的目标，比不划更坏');
      expect(store.created, isEmpty);
    });

    testWidgets('同意了而名单里没写进那一行（换过钥）⇒ 两段都不代办', (tester) async {
      stubChannels();
      final store = _FakeChannelStore();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        recordPeer: (_) async => FnthinkPeerWrite.keySwapped,
        channels: store,
      );
      await tickOutbound(tester);
      await _tapPair(tester, ctx.l10n, approve: true);

      expect(
        store.forwardWrites,
        isEmpty,
        reason: '名单里没有那一行还去写它的勾选，写的是"这条授权本来没成立"的东西',
      );
      expect(store.created, isEmpty);
      expect(find.byKey(const ValueKey('fnthink-pair-one-way')), findsNothing);
    });

    testWidgets('档位读不懂的那一条 ⇒ 同意是灰的，拒绝还能点', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L9')]);
      expect(
        // 断在**公共件**上（T100 判据② 第二刀：这两枚行内动作换成了 `FnthinkInlineAction`）：
        // "这一枚此刻可不可用"就是它的 `onPressed` 直通到按钮，读里层等于把壳的形状钉死。
        tester
            .widget<FnthinkInlineAction>(
              find.byKey(const ValueKey('fnthink-pair-approve-pr_9')),
            )
            .onPressed,
        isNull,
        reason:
            '给一个没人请求过的档位，是替对方做决定；协调者那一发也不会发出去，'
            '把按钮点亮就是请用户来验证一条死路',
      );
      expect(
        tester
            .widget<FnthinkInlineAction>(
              find.byKey(const ValueKey('fnthink-pair-deny-pr_9')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-unknown-level-pr_9')),
        findsOneWidget,
      );
      expect(ctx.h.confirmAsked(), isEmpty);
    });

    // ── T174：配对这一屏只回答「同不同意」，逐项授权搬去设备详情 ──────────
    testWidgets('L2 也不再铺开逐项：这一屏只有那一行 + 两枚答复', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L2')]);
      expect(
        find.byKey(const ValueKey('fnthink-pair-request-pr_9')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-approve-pr_9')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-deny-pr_9')),
        findsOneWidget,
      );
      for (final row in pairItemRows(contract)) {
        expect(
          find.byKey(ValueKey('fnthink-pair-item-pr_9-${row.base}')),
          findsNothing,
          reason: '逐项勾选搬去设备详情之后还留在这里 ⇒ 又回到"配对时一屏勾十几项"',
        );
      }
      expect(
        find.byKey(const ValueKey('fnthink-pair-items-title-pr_9')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-items-group-pr_9-listening')),
        findsNothing,
      );
      expect(ctx.h.confirmAsked(), isEmpty, reason: '画出来不等于替用户答复');
    });

    testWidgets('同意 L2 ⇒ items 是空数组（默认最小授权），本机名单也记空清单', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L2')]);
      await _tapPair(tester, ctx.l10n, approve: true);
      final body = sentPayload(ctx.h.confirmAsked().single);
      expect(
        body.keys,
        contains('items'),
        reason:
            '契约允许老设备缺席读成 []；新设备显式带上，'
            '"我没勾"与"这台还不认识这一枚键"才不会长成同一个请求',
      );
      expect(
        body['items'],
        isEmpty,
        reason: 'T174：配对只给档位；逐项授权随后在「设备详情 → 权限」里点',
      );
      expect(
        ctx.h.peerRows().single.items,
        isEmpty,
        reason: '本机名单与服务端收下的是同一份空清单；否则本机自己会多认一项',
      );
    });

    testWidgets('两条请求各答各的：答复只带那一条的 requestId', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: [
          request('L2'),
          const FnthinkPairRequest(
            requestId: 'pr_8',
            requester: '8KMNPQRSTVWX999777',
            requesterPublicKey: 'AAAA',
            level: 'L2',
          ),
        ],
      );
      final approve = find.byKey(const ValueKey('fnthink-pair-approve-pr_8'));
      await revealTo(tester, approve);
      await centerInView(tester, approve);
      await tester.tap(approve);
      await tester.pumpAndSettle();
      await tester.tap(find.text(ctx.l10n.confirm));
      await tester.pumpAndSettle();
      await dismissOutcome(tester);
      final asked = ctx.h.confirmAsked();
      expect(asked, hasLength(1));
      expect(
        sentPayload(asked.single)['requestId'],
        'pr_8',
        reason: '答复是按条签出去的：串到另一条上等于替那一条点了头',
      );
      expect(sentPayload(asked.single)['items'], isEmpty);
    });

    testWidgets('看不懂的请求还能划掉：拒绝那一发照发，档位是封顶那一档', (tester) async {
      stubChannels();
      final ctx = await openWith(tester, requests: [request('L9')]);
      await _tapPair(tester, ctx.l10n, approve: false);
      final body = sentPayload(ctx.h.confirmAsked().single);
      expect(
        body['decision'],
        isNot(contract.pairConfirmApproveDecision),
        reason:
            '拒绝不写任何授权，服务端只要求这一键是个合法档位；'
            '连划掉都做不到，那条畸形请求就会一直挂在待确认栏里',
      );
      expect(body['level'], contract.pairConfirmLevelCeiling);
      expect(ctx.h.peerRows(), isEmpty);
    });

    testWidgets('服务端拒了 ⇒ 名单没写、那一行还留着、原话贴出来', (tester) async {
      stubChannels();
      final ctx = await openWith(
        tester,
        requests: [request('L1')],
        confirmStatus: 403,
        confirmBody: '{"receipt":"${contract.unsignedReceipt}"}',
      );
      await _tapPair(tester, ctx.l10n, approve: true);
      expect(ctx.h.peerRows(), isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-pair-request-pr_9')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-answer')),
        findsOneWidget,
        reason: '"没答应"这句要能被看见，而不是让那一行默默还在',
      );
    });
  });

  group('本机配对名单（T42「配对名单」那一格）', () {
    FnthinkPeer row(
      String address, {
      String level = 'L1',
      int at = 1780000111000,
    }) => FnthinkPeer(
      peerAddress: address,
      publicKey: 'AAAA',
      level: level,
      grantedAt: at,
      requestId: 'pr_9',
    );

    testWidgets('名单里有两台 ⇒ 两行都画出来，档位与时刻跟着名单走，边界那句只剩短说（整段在问号里）', (tester) async {
      stubChannels();
      final h = harness(
        peers: [
          row('AAAAAAAAAAAAAAAAAAAA', level: 'L2', at: 1780000111000),
          row('BBBBBBBBBBBBBBBBBBBB'),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      final first = find.byKey(
        const ValueKey('fnthink-peer-AAAAAAAAAAAAAAAAAAAA'),
      );
      await revealTo(tester, first);
      expect(first, findsOneWidget);
      // T152 片B：那一行不再是**整句** ——「是谁」在主文案那一格（key 逐字没动），
      // 档位与授权时刻在副文案那一格（派生 key `-sub`）。三条事实一条都没少，
      // 只是各回到自己的格 ⇒ 断言也跟着按格打，不再对整句 contains。
      expect(
        tester.widget<Text>(first).data!,
        contains('AAAAAAAAAAAAAAAAAAAA'),
      );
      final grant = tester
          .widget<Text>(
            find.byKey(const ValueKey('fnthink-peer-AAAAAAAAAAAAAAAAAAAA-sub')),
          )
          .data!;
      expect(
        grant,
        contains('L2'),
        reason: '档位显示的是名单里那一列（= 服务端当初回的那一档），不是页面上另算的一份',
      );
      expect(
        grant,
        matches(RegExp(r'\d{4}-\d{2}-\d{2} \d{2}:\d{2}')),
        reason:
            '时刻按本机时区格式化。用例里**不许**写死一个绝对时刻字符串 —— '
            '那种断言换台机器就红，而红的不是任何一条判据',
      );
      expect(
        find.byKey(const ValueKey('fnthink-peer-BBBBBBBBBBBBBBBBBBBB')),
        findsOneWidget,
      );
      final boundary = find.byKey(const ValueKey('fnthink-peers-boundary'));
      await revealTo(tester, boundary);
      expect(
        tester.widget<Text>(boundary).data,
        l10n.fnthinkPeersBoundaryShort,
        reason:
            '与名单同屏的那一行是**短说**：这一格讲的是"本机同意过谁"，'
            '整段摊在旁边会把名单本身挤下去（维护者 2026-10-06 的两条口径之一）',
      );
      expect(
        find.text(l10n.fnthinkPeersBoundary),
        findsNothing,
        reason: '整段不许同时挂在页面上 —— 那 T149 这一片就没搬走任何东西',
      );
      await tester.tap(
        find.byKey(const ValueKey('fnthink-peers-boundary-help')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.fnthinkPeersBoundary),
        findsOneWidget,
        reason:
            '"撤销撤的是服务器那份授权、已收到的通知不删"必须还在，只是换了位置：'
            '少了它，那一行下面的按钮就会被读成"把这条记录删掉"，而屏幕上再没有别的出处',
      );
      expect(h.peerReads(), greaterThanOrEqualTo(1));
    });

    // T130 ①（欠的那格，2026-10-17 补）：反向升格那一发"屏幕上长什么样"至今没有页面级断言。
    // 上一轮想在同一个用例里驱动后台那一轮再重挂页面 ⇒ `pumpAndSettle` 不收敛（两轮各停 4-5 分钟），
    // 于是把"升格"与"这一行的画法"分开钉：升格由协调者那 3 条 + 名单真库那 3 条钉（它们不碰画面），
    // 这一条只钉**这样一行一旦在名单里，界面就画得出来、字段各在自己的格子** ——
    // 不靠"本机点过同意"这个前提。喂进去的是反向那一发的形状：本机没对应的请求、
    // 对面那把公钥在本机没有出处、也没起过名字。
    testWidgets('对面替我确认的那一台（本机从没点过同意）也画在名单里，字段各在自己的格子', (tester) async {
      stubChannels();
      final h = harness(
        peers: const [
          FnthinkPeer(
            peerAddress: 'CCCCCCCCCCCCCCCCCCCC',
            publicKey: '',
            level: 'L1',
            grantedAt: 1780000222000,
            requestId: '',
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      final title = find.byKey(
        const ValueKey('fnthink-peer-CCCCCCCCCCCCCCCCCCCC'),
      );
      await revealTo(tester, title);
      expect(title, findsOneWidget, reason: '反向那一发行被藏起来 ⇒ 屏幕上没有任何出处说"这台能发"');
      expect(tester.widget<Text>(title).data, 'CCCCCCCCCCCCCCCCCCCC');
      expect(
        tester
            .widget<Text>(
              find.byKey(
                const ValueKey('fnthink-peer-CCCCCCCCCCCCCCCCCCCC-sub'),
              ),
            )
            .data,
        allOf(
          contains('L1'),
          matches(RegExp(r'\d{4}-\d{2}-\d{2} \d{2}:\d{2}')),
          isNot(contains('未命名')),
        ),
        reason: '没起过名字 ⇒ 那一格只剩地址码；替它编一个名字＝本机在替对面说它没说过的话',
      );
      // 两个入口都不许因为"本机没确认过"而少给：发一条（行内）与那颗「⋯」（改名／撤销）。
      final send = find.byKey(
        const ValueKey('fnthink-peer-send-CCCCCCCCCCCCCCCCCCCC'),
      );
      await revealTo(tester, send);
      expect(send, findsOneWidget);
      final more = find.byKey(
        const ValueKey('fnthink-peer-more-CCCCCCCCCCCCCCCCCCCC'),
      );
      await revealTo(tester, more);
      expect(more, findsOneWidget);
      expect(
        find.text(l10n.fnthinkPeersEmpty),
        findsNothing,
        reason: '名单里有一行却报"还没配对过任何设备"＝两件事同时说，用户会以为那一行是别处的',
      );
    });

    testWidgets('名单真的是空的 ⇒ 说"还没有配对过任何设备"', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpPeers(tester, h);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-peers-empty')));
      expect(
        find.text(l10n.fnthinkPeersEmpty),
        findsOneWidget,
        reason: '写入者已经有了（第五片），此时"没有"是一句真话 —— 前提是没有读失败',
      );
      expect(find.byKey(const ValueKey('fnthink-peers-error')), findsNothing);
    });

    testWidgets('名单读不出来 ⇒ 贴原话，不许显示成"还没有配对过任何设备"', (tester) async {
      stubChannels();
      final h = harness(peersFail: true);
      final l10n = await pumpPeers(tester, h);
      await revealTo(tester, find.byKey(const ValueKey('fnthink-peers-error')));
      expect(
        find.byKey(const ValueKey('fnthink-peers-error')),
        findsOneWidget,
        reason:
            '把"读不出来"显示成"一个都没有"，是这一格能做出的最坏的一件事：'
            '用户会以为自己没配过任何设备，然后重新挂口令',
      );
      expect(find.text(l10n.fnthinkPeersEmpty), findsNothing);
      expect(find.textContaining('库打不开'), findsOneWidget);
    });

    testWidgets('同意之后名单重读一次：新那一条不点别处就出现在格子里', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        pairRequests: const [
          FnthinkPairRequest(
            requestId: 'pr_9',
            requester: '8KMNPQRSTVWX999777',
            requesterPublicKey: 'AAAA',
            level: 'L1',
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await h.coordinator.startIfEnabled();
      await tester.pump();
      await tester.pumpAndSettle();
      final before = h.peerReads();
      await _tapPair(tester, l10n, approve: true);
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-peer-8KMNPQRSTVWX999777')),
      );
      expect(
        h.peerReads(),
        greaterThan(before),
        reason: '名单是"同意"那一发的后果。不重读，用户点完同意，下面那格还是旧的',
      );
      expect(
        find.byKey(const ValueKey('fnthink-peer-8KMNPQRSTVWX999777')),
        findsOneWidget,
      );
    });

    testWidgets('grantedAt 是 0 ⇒ 那一行写"—"，不写成 1970 年', (tester) async {
      stubChannels();
      final h = harness(peers: [row('CCCCCCCCCCCCCCCCCCCC', at: 0)]);
      await pumpPeers(tester, h);
      final target = find.byKey(
        const ValueKey('fnthink-peer-CCCCCCCCCCCCCCCCCCCC-sub'),
      );
      await revealTo(tester, target);
      final line = tester.widget<Text>(target).data!;
      expect(
        line,
        isNot(contains('1970')),
        reason: '1970-01-01 把"这一行没有时间"伪装成"很久以前同意过"—— 那是两个不同的结论',
      );
      expect(line, contains('—'));
    });
  });

  group('设备详情：按设备改权限（T174）', () {
    testWidgets('点名单那一行 ⇒ 打开设备详情，权限表与「保存权限」都在', (tester) async {
      stubChannels();
      const address = 'HHHHHHHHHHHHHHHHHHHH';
      final h = harness(
        peers: [
          const FnthinkPeer(
            peerAddress: address,
            publicKey: 'AAAA',
            level: 'L2',
            grantedAt: 1780000111000,
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      final row = find.byKey(const ValueKey('fnthink-peer-$address-row'));
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-peer-$address')),
      );
      await centerInView(tester, row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPeerDetailTitle), findsOneWidget);
      expect(find.text(l10n.fnthinkPeerPermissions), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-peer-grant-save')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-grant-item-alert:ring')),
        findsOneWidget,
        reason: '权限表从契约那两张表现取；这一页打不开就等于"配对后改不了"',
      );
    });
  });

  group('名单上那一下「撤销」（T31 B 片第二片）', () {
    FnthinkPeer peerRow(
      String address, {
      String level = 'L1',
      int at = 1780000111000,
    }) => FnthinkPeer(
      peerAddress: address,
      publicKey: 'AAAA',
      level: level,
      grantedAt: at,
      requestId: 'pr_9',
    );

    /// 走完「行尾那枚「⋯」→ 弹层里的撤销 → 二次确认」。
    ///
    /// T152 片B：那枚撤销从行里搬进了共用的 `CardActionSheet`，所以这一发现在是**两步**。
    /// ⚠ 两步都要 `revealTo`（滚到被 build 出来）**再** `ensureVisible`（把它滚进视口）：
    ///   `ListView` 懒建，`revealTo` 在"已经 build 但在屏幕外"时直接返回，此时 `tap` 会
    ///   打到一个 hit-test 打不中的坐标（点了等于没点，弹层永远不出现）。
    /// ⚠ 中间那条 `findsOneWidget` 不是多余的：弹层没开就往下点，打到的会是背后那一页的
    ///   某个同词控件，用例照样"撤销成功"，而真正该验的那一步从来没发生。
    Future<void> tapRevoke(
      WidgetTester tester,
      AppLocalizations l10n,
      String address,
    ) async {
      final more = find.byKey(ValueKey('fnthink-peer-more-$address'));
      await revealTo(tester, more);
      await centerInView(tester, more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      final item = find.text(l10n.fnthinkPeerRevoke);
      expect(item, findsOneWidget, reason: '那枚「⋯」没开出弹层 ⇒ 这一族里"撤销"这一发今天做不成了');
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    testWidgets('阶段3 的收纳：一行只留「发一条」，撤销与改名进行尾那枚「⋯」（T152 片B）', (tester) async {
      stubChannels();
      final h = harness(peers: [peerRow('AAAAAAAAAAAAAAAAAAAA')]);
      final l10n = await pumpPeers(tester, h);
      final more = find.byKey(
        const ValueKey('fnthink-peer-more-AAAAAAAAAAAAAAAAAAAA'),
      );
      await revealTo(tester, more);
      // 弹层没开之前，那两个词在屏上**一次都不该出现**：它们是从行里搬走的，不是新加的。
      // 这一条钉的就是维护者点名的"纯文字感"第二来源 —— 一行三枚同色文字按钮并排时，
      // "不可逆的那一枚"与"只是改个名字"在屏上没有分别。
      expect(find.text(l10n.fnthinkPeerRevoke), findsNothing);
      expect(find.text(l10n.fnthinkPeerRename), findsNothing);
      // 主操作**留在行内**（方案原话）：搬进二级弹层等于少一个入口。
      expect(find.text(l10n.fnthinkPeerSend), findsOneWidget);

      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPeerRevoke), findsOneWidget);
      expect(find.text(l10n.fnthinkPeerRename), findsOneWidget);
      // 弹层标题给的是这一行的称呼：用户得看得见自己正在对**哪一台**做这一发
      // （名单里有两台以上时，"撤销"两个字不带对象就是猜）。
      expect(
        find.textContaining('AAAAAAAAAAAAAAAAAAAA'),
        findsWidgets,
        reason: '弹层里说不出这是哪一台 ⇒ 那一发做在了猜的那台上',
      );
    });

    testWidgets('点了不等于撤了：那一发要先过二次确认', (tester) async {
      stubChannels();
      final h = harness(peers: [peerRow('AAAAAAAAAAAAAAAAAAAA')]);
      final l10n = await pumpPeers(tester, h);
      await tapRevoke(tester, l10n, 'AAAAAAAAAAAAAAAAAAAA');
      expect(
        find.text(l10n.fnthinkRevokeAskTitle),
        findsOneWidget,
        reason:
            'T06：删除一律二次确认。撤销删的是"别人还能不能推给我"这件事，'
            '点错一下的代价是对方要重新扫码，而界面上一句都看不见',
      );
      expect(h.revokeAsked(), isEmpty);
      expect(h.removed(), isEmpty, reason: '弹层还在时本机一行都不该动');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.revokeAsked(), hasLength(1));
    });

    testWidgets('撤成 ⇒ 那一行从格子里消失，而结论说的是服务端的事实', (tester) async {
      stubChannels();
      final h = harness(peers: [peerRow('BBBBBBBBBBBBBBBBBBBB')]);
      final l10n = await pumpPeers(tester, h);
      final before = h.peerReads();
      await tapRevoke(tester, l10n, 'BBBBBBBBBBBBBBBBBBBB');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.removed(), [
        'BBBBBBBBBBBBBBBBBBBB',
      ], reason: '删行由协调者在服务端认了之后调，页面不自己动表');
      expect(h.peerReads(), greaterThan(before), reason: '名单是这一发的后果，不重读就是旧的');
      expect(
        find.byKey(const ValueKey('fnthink-peer-BBBBBBBBBBBBBBBBBBBB')),
        findsNothing,
      );
      final note = find.byKey(const ValueKey('fnthink-peer-revoke-note'));
      await revealTo(tester, note);
      expect(tester.widget<Text>(note).data, isNot(contains('撤销没成')));
    });

    testWidgets('那边本来没有这一条（revoked:false）⇒ 那一行也消失，而且不当成失败', (tester) async {
      stubChannels();
      final h = harness(
        peers: [peerRow('CCCCCCCCCCCCCCCCCCCC')],
        revokeBody: '{"revoked":false,"serverTime":1800000000000}',
      );
      final l10n = await pumpPeers(tester, h);
      await tapRevoke(tester, l10n, 'CCCCCCCCCCCCCCCCCCCC');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.removed(), hasLength(1), reason: '撤销是幂等的：目标状态已达成就是成功');
      final note = find.byKey(const ValueKey('fnthink-peer-revoke-note'));
      await revealTo(tester, note);
      expect(tester.widget<Text>(note).data, contains('幂等'));
      expect(find.text(l10n.fnthinkPeersEmpty), findsOneWidget);
    });

    testWidgets('服务端拒了 ⇒ 那一行必须还留着，而那句说的不是"已撤销"', (tester) async {
      stubChannels();
      final h = harness(
        peers: [peerRow('DDDDDDDDDDDDDDDDDD')],
        revokeStatus: 403,
        revokeBody: '{"receipt":"rejected_capability"}',
      );
      final l10n = await pumpPeers(tester, h);
      await tapRevoke(tester, l10n, 'DDDDDDDDDDDDDDDDDD');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.revokeAsked(), hasLength(1));
      expect(
        h.removed(),
        isEmpty,
        reason:
            '撤失败却删了行＝"授权还在而来源从屏幕上消失"：对面照样推得进来，'
            '而这一台再也看不见它是谁 —— 那是最难发现的一种静默',
      );
      expect(
        find.byKey(const ValueKey('fnthink-peer-DDDDDDDDDDDDDDDDDD')),
        findsOneWidget,
      );
      final note = find.byKey(const ValueKey('fnthink-peer-revoke-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        l10n.fnthinkRevokeFailed('rejected-unsigned'),
      );
    });

    testWidgets('服务器撤了而本机删行抛 ⇒ 说得出"那一行还留着"，不说成撤销失败', (tester) async {
      stubChannels();
      final h = harness(
        peers: [peerRow('EEEEEEEEEEEEEEEEEEEE')],
        removePeer: (_) async => throw StateError('表被锁'),
      );
      final l10n = await pumpPeers(tester, h);
      await tapRevoke(tester, l10n, 'EEEEEEEEEEEEEEEEEEEE');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-peer-revoke-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        l10n.fnthinkRevokeRowRemains,
        reason: '报成"撤销没成"会请用户再点一次，而那一次换来的是一句幂等的成功',
      );
      expect(
        find.byKey(const ValueKey('fnthink-peer-EEEEEEEEEEEEEEEEEEEE')),
        findsOneWidget,
      );
    });

    testWidgets('签不出来 ⇒ 那一发不发、那一行留着（与答复那一路同一道闸）', (tester) async {
      stubChannels();
      final h = harness(
        canSign: false,
        peers: [peerRow('FFFFFFFFFFFFFFFFFFFF')],
      );
      final l10n = await pumpPeers(tester, h);
      await tapRevoke(tester, l10n, 'FFFFFFFFFFFFFFFFFFFF');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.revokeAsked(), isEmpty);
      expect(h.removed(), isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-peer-FFFFFFFFFFFFFFFFFFFF')),
        findsOneWidget,
      );
    });
  });

  group('接入端点那一格（T42 第七片）', () {
    testWidgets('点一下 ⇒ 出现 id、那把口令，和"只出现这一次"那句', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      final l10n = await pumpEndpoint(tester, h);
      final button = find.byKey(const ValueKey('fnthink-endpoint-create'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(h.endpointAsked(), hasLength(1));
      for (final key in [
        'fnthink-endpoint-id',
        'fnthink-endpoint-secret',
        'fnthink-endpoint-once',
      ]) {
        final target = find.byKey(ValueKey(key));
        await revealTo(tester, target);
        expect(target, findsOneWidget, reason: '$key 缺席：口令只显示这一次，少一行就等于没给');
      }
      expect(
        find.text(l10n.fnthinkEndpointSecret('ABCDEFGHIJKLMNOP2345678901')),
        findsOneWidget,
        reason: '那一行必须是**这一把**口令本身，不是"已生成"这种代词 —— 用户要抄的就是这串字符',
      );
    });

    testWidgets('口令不落盘：prefs 里没有它，键名里也没有它', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      await pumpEndpoint(tester, h);
      final button = find.byKey(const ValueKey('fnthink-endpoint-create'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      const secret = 'ABCDEFGHIJKLMNOP2345678901';
      expect(
        prefs.getKeys().where((k) => '${prefs.get(k)}'.contains(secret)),
        isEmpty,
        reason: '服务端只存摘要，本机若存明文那一份，泄露的就是这台设备而不是那把口令的摘要',
      );
      expect(
        prefs.getKeys().where((k) => k.toLowerCase().contains('secret')),
        isEmpty,
        reason: '连"存了一个口令"这件事都不该出现在本机设置里',
      );
    });

    testWidgets('上限那句里的数来自契约（把契约那一位改掉，界面跟着改）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final raw = jsonDecode(
        File('server/protocol/fnthink-v1.json').readAsStringSync(),
      ) as Map<String, Object?>;
      final shrunk = {
        ...raw,
        'endpoint': {
          ...(raw['endpoint']! as Map<String, Object?>),
          'perDeviceMax': 3,
        },
      };
      final h = harness(contractText: jsonEncode(shrunk));
      final l10n = await pumpEndpoint(tester, h);
      final cap = find.byKey(const ValueKey('fnthink-endpoint-cap'));
      await revealTo(tester, cap);
      expect(
        tester.widget<Text>(cap).data,
        l10n.fnthinkEndpointCap(3),
        reason:
            '断言不能拿同一份契约去比实现（那样"写死 10"与"读契约"当场分不出来）；'
            '这里改的是契约那一位，界面要是跟着它走才算读过',
      );
    });

    testWidgets('没建成 ⇒ 贴原话，且不出现口令行', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointStatus: 429, endpointBody: '{}');
      await pumpEndpoint(tester, h);
      final button = find.byKey(const ValueKey('fnthink-endpoint-create'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-endpoint-error'));
      await revealTo(tester, note);
      expect(note, findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-secret')),
        findsNothing,
      );
    });

    testWidgets('服务端认了但读不出口令 ⇒ 走"没建成"那一句，不显示一把抄不到的入口', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointBody: '{"endpointId":"ep_7","serverTime":1}');
      await pumpEndpoint(tester, h);
      final button = find.byKey(const ValueKey('fnthink-endpoint-create'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-endpoint-error'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        contains('endpoint-create-unparsable-ack'),
        reason: '"建好了但抄不到"是最坏的一种显示：表里多了一行，而用户以为自己有',
      );
      expect(find.byKey(const ValueKey('fnthink-endpoint-id')), findsNothing);
    });
  });

  group('接入端点那一格的"读"（#157 第二片）', () {
    Future<void> tapRead(WidgetTester tester) async {
      final button = find.byKey(const ValueKey('fnthink-endpoint-read'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('只是翻开页面 ⇒ 那一发没发出去，而界面说的是"还没读过"', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      final l10n = await pumpEndpoint(tester, h);
      expect(
        h.endpointListAsked(),
        isEmpty,
        reason: '进页面那一刻服务地址与身份还没就位，发出去读回的失败会被当成第一句话',
      );
      final note = find.byKey(const ValueKey('fnthink-endpoint-list-pending'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        l10n.fnthinkEndpointListPendingShort,
        reason:
            '"没有"与"还没看"必须是两句话 —— 空格子会被读成前者；'
            '所以留在页面上的那一行**必须还是状态原话**（搬进问号的是后半那句解释）',
      );
      expect(
        find.text(l10n.fnthinkEndpointListPending),
        findsNothing,
        reason: '整段摊回页面 ⇒ 这一格又长成小字论文（T149 第 4 条）',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-none')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('fnthink-endpoint-list-pending-help')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.fnthinkEndpointListPending),
        findsOneWidget,
        reason: '问号里没有整句 ⇒「不列任何东西、也不说你没有」这条承诺就消失了',
      );
    });

    testWidgets('端点页顶上那句「为什么有这一页」只剩短说，整段在问号里（T149 片5）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      final l10n = await pumpEndpoint(tester, h);
      final why = find.byKey(const ValueKey('fnthink-endpoint-why'));
      await revealTo(tester, why);

      expect(tester.widget<Text>(why).data, l10n.fnthinkEndpointWhyShort);
      expect(
        find.text(l10n.fnthinkEndpointWhy),
        findsNothing,
        reason: '那 52 字（服务端只存摘要＋这把口令只显示一次）摊在卡顶上就是小字论文',
      );

      await tester.tap(find.byKey(const ValueKey('fnthink-endpoint-why-help')));
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.fnthinkEndpointWhy),
        findsOneWidget,
        reason: '"只在这次显示，关掉就再也看不到"这句被搬丢 ⇒ 用户下次真以为回来看得到',
      );
    });

    testWidgets('读失败那格：问号里带得上「没读到≠没有」那半句（reason 不许丢）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(canSign: false);
      final l10n = await pumpEndpoint(tester, h);
      await tapRead(tester);
      final failed = find.byKey(const ValueKey('fnthink-endpoint-list-failed'));
      await revealTo(tester, failed);
      final short = tester.widget<Text>(failed).data!;
      // 短说那一行自己就得带上 reason（用户点了那一下就要听到为什么没成）；
      // 从画出来的那一行把它读回来，不抄字面量 —— 抄了改了文案就假红。
      final reason = short.substring(
        short.indexOf('（') + 1,
        short.lastIndexOf('）'),
      );
      expect(reason, contains('signing-unavailable'));

      await tester.tap(
        find.byKey(const ValueKey('fnthink-endpoint-list-failed-help')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.fnthinkEndpointListFailed(reason)),
        findsOneWidget,
        reason: '问号里那句是"不列任何东西、也不说你没有"——丢掉就等于本页改口',
      );
    });

    testWidgets('点那一下 ⇒ 一行一条，已吊销那条也带出来并说它不收信了', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        // 这里不带 `owner` 字段：owner 那一刀（别人名下一行也不进结果）钉在包内用例
        // （receive_kernel_test 的「别人名下一行漏出来」），这一组测的是"读回来的怎么画"。
        endpointListBody:
            '{"endpoints":['
            '{"id":"ep_new","name":"自家 NAS","status":"active","postOnly":true,'
            '"createdAt":1700000000000},'
            '{"id":"ep_old","name":"","status":"revoked","createdAt":1600000000000}'
            '],"serverTime":1800000000000}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await tapRead(tester);
      expect(h.endpointListAsked(), hasLength(1));

      final named = find.byKey(const ValueKey('fnthink-endpoint-row-ep_new'));
      await revealTo(tester, named);
      // T152 片C：那一行不再是一个 `Text` 里的整句 ——「这一把是谁」在主文案格、
      // 使用读数在副文案格（`-sub`）、「收不收信」在状态徽标格（`-row` 子树里那枚
      // `FnthinkStatusMark`）。**三件事一条都没少**，断言只是跟着各回各的格。
      expect(
        tester.widget<Text>(named).data,
        l10n.fnthinkEndpointRowNamed('自家 NAS', 'ep_new'),
        reason:
            '那一行要的是**这一把**的 id 与名字，不是"你有几把"这种代词；'
            'id 不能丢，因为用户要拿它去核 NAS 那边填的是不是同一把',
      );
      final namedMark = tester.widget<FnthinkStatusMark>(
        find.byKey(const ValueKey('fnthink-endpoint-row-ep_new-mark')),
      );
      expect(
        namedMark.label,
        l10n.fnthinkEndpointUsable,
        reason: '能用那一档说的是"还能收信"，徽标不许把它写成别的词',
      );
      expect(
        namedMark.color,
        AppColors.green,
        reason:
            '能用＝绿、已经不收信＝红：这一档沿用结论那四色的口径。'
            '换成任何一种"看起来像链接"的蓝，那一行就同时是"能用"和"说不清"',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('fnthink-endpoint-row-ep_new-sub')),
            )
            .data,
        l10n.fnthinkEndpointLastUsedUnknown,
        reason: '这一发的载荷里压根没有 `lastUsedAt` 这一栏 ⇒ 只能说"没说"，不能说"从没收过"（T127 ②）',
      );
      final revoked = find.byKey(const ValueKey('fnthink-endpoint-row-ep_old'));
      await revealTo(tester, revoked);
      expect(
        tester.widget<Text>(revoked).data,
        l10n.fnthinkEndpointRowUnnamed('ep_old'),
        reason: '没起名要说"未命名"；已吊销的那行不能消失，否则"我明明建过"变成"界面说没有"',
      );
      final oldMark = tester.widget<FnthinkStatusMark>(
        find.byKey(const ValueKey('fnthink-endpoint-row-ep_old-mark')),
      );
      expect(
        oldMark.label,
        l10n.fnthinkEndpointNotUsable('revoked'),
        reason: '已吊销那一档要把服务端那个状态词带出来（revoked 与 paused 是两回事）',
      );
      expect(
        oldMark.color,
        AppColors.red,
        reason: '不再收信那一档必须是红的那一档：与"能用"同色就等于界面没说它已经死了',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-none')),
        findsNothing,
      );
    });

    // ── T127 ①②：额度读数与死键可见（都是"界面上从没说过"那一族）──
    testWidgets('读到两把 ⇒ 额度那句说"已经有 2 把（上限 10）"', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody:
            '{"endpoints":['
            '{"id":"ep_a","name":"A","status":"active","lastUsedAt":1700000000000},'
            '{"id":"ep_b","name":"B","status":"active","lastUsedAt":null}'
            '],"serverTime":1800000000000}',
      );
      final l10n = await pumpEndpoint(tester, h);
      final before = find.byKey(const ValueKey('fnthink-endpoint-cap'));
      await revealTo(tester, before);
      // 没读过之前只能说上限（那句是静态的，来自契约那一格，不写死）。
      expect(tester.widget<Text>(before).data, l10n.fnthinkEndpointCap(10));
      await tapRead(tester);
      final after = find.byKey(const ValueKey('fnthink-endpoint-cap'));
      await revealTo(tester, after);
      expect(
        tester.widget<Text>(after).data,
        l10n.fnthinkEndpointCountOf(2, 10),
        reason: '他读成"只有一个"就是因为界面上从没说过能有一堆，也没说过现在有几个',
      );
    });

    testWidgets('读失败 ⇒ 额度那句退回"上限"，绝不显示"已经有 0 把"', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListStatus: 403, endpointListBody: '{}');
      final l10n = await pumpEndpoint(tester, h);
      await tapRead(tester);
      final cap = find.byKey(const ValueKey('fnthink-endpoint-cap'));
      await revealTo(tester, cap);
      expect(tester.widget<Text>(cap).data, l10n.fnthinkEndpointCap(10));
      expect(
        tester.widget<Text>(cap).data,
        isNot(l10n.fnthinkEndpointCountOf(0, 10)),
        reason: '把一次失败读成"你现在 0 把"，用户会当着失败的面重建一把，而旧的那把还在收 NAS 的告警',
      );
    });

    testWidgets('三种"上一次什么时候"各说各话：有时刻／明写没有／压根没带这一栏', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final recent = DateTime.now().millisecondsSinceEpoch - 5 * 60 * 1000;
      final h = harness(
        endpointListBody:
            '{"endpoints":['
            '{"id":"ep_used","name":"used","status":"active","lastUsedAt":$recent},'
            '{"id":"ep_never","name":"never","status":"active","lastUsedAt":null},'
            '{"id":"ep_silent","name":"silent","status":"active"}'
            '],"serverTime":1800000000000}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await tapRead(tester);
      String rowOf(String id) {
        // T152 片C：那一把"上一次什么时候收过信"现在在副文案那一格（`-sub`），
        // 主文案那一格是这一把的名字与 id。三档口径一条没变，只是各自回到自己的格。
        final f = find.byKey(ValueKey('fnthink-endpoint-row-$id-sub'));
        return tester.widget<Text>(f).data!;
      }

      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-endpoint-row-ep_used')),
      );
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-endpoint-row-ep_never')),
      );
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-endpoint-row-ep_silent')),
      );
      // 有时刻那一格**不重算分档**（那把尺它自己的用例钉着）：这里钉的是"三档各挑哪句话"，
      // 所以期望值走同一个作者拼出来 —— 与本条要防的假绿不是同一件事（Y1 那类是"用被量的常量算期望"）。
      expect(
        rowOf('ep_used'),
        endsWith(l10n.fnthinkEndpointLastUsed(fnthinkAgoLabel(l10n, recent)!)),
      );
      expect(rowOf('ep_never'), endsWith(l10n.fnthinkEndpointNeverUsed));
      expect(
        rowOf('ep_silent'),
        endsWith(l10n.fnthinkEndpointLastUsedUnknown),
        reason: '"这一栏没说" ≠ "从没收过"：后者会让人换掉一把还在收信的入口',
      );
      expect(
        rowOf('ep_never') == rowOf('ep_silent'),
        isFalse,
        reason: '两句话合并成一格，本条就白写了（也是这条判据唯一会被看见的方式）',
      );
    });

    testWidgets('读到确实一把都没有 ⇒ 说"没有"，而不是"没读到"', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      await pumpEndpoint(tester, h);
      await tapRead(tester);
      final none = find.byKey(const ValueKey('fnthink-endpoint-list-none'));
      await revealTo(tester, none);
      expect(none, findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-failed')),
        findsNothing,
      );
    });

    testWidgets('读失败 ⇒ 说"这一次没读到"并贴原话，绝不冒出"你没有端点"那句', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListStatus: 403, endpointListBody: '{}');
      await pumpEndpoint(tester, h);
      await tapRead(tester);
      final failed = find.byKey(const ValueKey('fnthink-endpoint-list-failed'));
      await revealTo(tester, failed);
      expect(failed, findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-none')),
        findsNothing,
        reason: '把失败画成"没有"，用户就会当着一次失败的面去配 NAS，或把还在收信的入口当成不存在',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-pending')),
        findsNothing,
      );
    });

    testWidgets('已经读过再建一把 ⇒ 立刻重读，界面上不留在"2 把"', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      await pumpEndpoint(tester, h);
      await tapRead(tester);
      expect(h.endpointListAsked(), hasLength(1));
      final button = find.byKey(const ValueKey('fnthink-endpoint-create'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        h.endpointListAsked(),
        hasLength(2),
        reason: '刚建完还写着"没有"，与写着"有 3 把"而实际 2 把是同一句假话，只是方向反了',
      );
    });

    testWidgets('还没读过就建一把 ⇒ 不凭空开始读（第一句还是口令那一行）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness();
      await pumpEndpoint(tester, h);
      final button = find.byKey(const ValueKey('fnthink-endpoint-create'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        h.endpointListAsked(),
        isEmpty,
        reason: '用户没要求过这一次读；替他在界面上凭空生成一份列表，是把"还没看过"换成了"我造的"',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-pending')),
        findsOneWidget,
      );
    });

    testWidgets('签不出来 ⇒ 那一发不发，说的是"这一次没读到"再加那一句原话', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(canSign: false);
      await pumpEndpoint(tester, h);
      await tapRead(tester);
      expect(h.endpointListAsked(), isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-list-none')),
        findsNothing,
        reason: '签不出来与"名下没有"是两件事：冒成后者，用户会去新建一把而旧的那把还在收信',
      );
      final failed = find.byKey(const ValueKey('fnthink-endpoint-list-failed'));
      await revealTo(tester, failed);
      expect(
        tester.widget<Text>(failed).data,
        contains('signing-unavailable'),
        reason: '用户点了那一下，就要听到**这一次**为什么没成，而不是继续一句"还没读过"',
      );
    });
  });

  group('关掉一把入口（#157 第四片）', () {
    // 一把还在收信 + 一把已经停了：后者**不该**再有"关掉"那一下（点了只会拿到一句幂等成功，
    // 而界面上摆一个没有后果的按钮，就是教用户以为按钮都是这么回事）。
    const twoRows =
        '{"endpoints":['
        '{"id":"ep_live","name":"nas","status":"active","postOnly":true},'
        '{"id":"ep_dead","name":"","status":"revoked"}'
        '],"serverTime":1800000000000}';

    Future<void> readList(WidgetTester tester) async {
      final button = find.byKey(const ValueKey('fnthink-endpoint-read'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> tapClose(WidgetTester tester, String id) async {
      final button = find.byKey(ValueKey('fnthink-endpoint-revoke-$id'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('列表里那一下先过二次确认；确认之前一发都不出去', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: twoRows);
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapClose(tester, 'ep_live');
      expect(
        h.endpointRevokeAsked(),
        isEmpty,
        reason: '关掉一把入口改的是"别人还能不能往这台设备推"，手滑的代价在另一台机器上',
      );
      expect(
        find.text(l10n.fnthinkEndpointRevokeAskMsg('ep_live')),
        findsOneWidget,
        reason: '弹层上写的必须是**这一把**的 id：一句"确定吗"关不掉任何问责',
      );
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.endpointRevokeAsked(), hasLength(1));
      final note = find.byKey(const ValueKey('fnthink-endpoint-revoke-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        l10n.fnthinkEndpointRevoked('ep_live'),
      );
    });

    testWidgets('弹层上点取消 ⇒ 那一发不发，也不留下任何结论行', (tester) async {
      // 这一条与上一条是**一对**：上一条只走"确定"那一支，摘掉 `if (!ok || !mounted) return;`
      // 在它身上完全看不出来（askConfirm 本身是 await 的，取消没被取消也不影响时序）。
      // 反证 SA6 第一次就是在这里 NO FAILURE 的 —— 补了这一条，那一道闸才真的可观察。
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: twoRows);
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapClose(tester, 'ep_live');
      expect(
        find.text(l10n.fnthinkEndpointRevokeAskMsg('ep_live')),
        findsOneWidget,
      );
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();
      expect(h.endpointRevokeAsked(), isEmpty, reason: '取消就是取消：一个字节都不该离机');
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-revoke-note')),
        findsNothing,
        reason: '没做过的事不在界面上留结论',
      );
    });

    testWidgets('关掉之后重读一次列表（屏幕跟上服务端，而不是自己把那行画灰）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: twoRows);
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      expect(h.endpointListAsked(), hasLength(1));
      await tapClose(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(
        h.endpointListAsked(),
        hasLength(2),
        reason:
            '那一行还在列表里（服务端不删行）；界面若自己把它涂成灰，'
            '下一次读之前那份灰就是唯一的真值',
      );
    });

    testWidgets('已经停了的那一把不再给"关掉"那一下', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: twoRows);
      await pumpEndpoint(tester, h);
      await readList(tester);
      final live = find.byKey(
        const ValueKey('fnthink-endpoint-revoke-ep_live'),
      );
      await revealTo(tester, live);
      expect(live, findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-revoke-ep_dead')),
        findsNothing,
        reason: '那一行没有可关的东西了；给它一个按下去只拿到幂等成功的按钮，是摆一个假动作',
      );
    });

    testWidgets('服务端拒了 ⇒ 说的是"这把没关掉"，而那一行还挂着', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody: twoRows,
        endpointRevokeStatus: 403,
        endpointRevokeBody: '{}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapClose(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-endpoint-revoke-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        isNot(l10n.fnthinkEndpointRevoked('ep_live')),
        reason: '"已关闭"说错一次的代价是：用户不再去管那把，而 NAS 还在往它推',
      );
      expect(
        tester.widget<Text>(note).data,
        isNot(contains('ep_live')),
        reason: '那一句说的是"这次没关掉"，不去复述 id：复述会诱导出"按 id 找行"的假断言',
      );
      final row = find.byKey(const ValueKey('fnthink-endpoint-row-ep_live'));
      await revealTo(tester, row);
      expect(row, findsOneWidget, reason: '没关掉 ⇒ 服务端那一份还是原来的样子，列表按它显示（不自己删行）');
    });

    testWidgets('那边本来就不收了（revoked:false）⇒ 走成功那一路，不说失败', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody: twoRows,
        endpointRevokeBody: '{"endpointId":"ep_live","revoked":false,"serverTime":1800000000000}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapClose(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-endpoint-revoke-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        l10n.fnthinkEndpointRevokeAlreadyGone('ep_live'),
        reason:
            '撤销的目标状态是"它不再收信"，本来就不收信就是已达成 —— '
            '报成失败会让人再点一次，而第二次换来的还是一句 200',
      );
    });

    testWidgets('签不出来 ⇒ 那一发不发，而**按不到那一下**（读不成功就没有列表行）', (tester) async {
      // 这一条今天只能断到"读不成功 ⇒ 页面没有任何可点的行"：那一发的守卫
      // （签不出来 ⇒ 不发 + 原话）在协调者用例里钉（`revokeEndpoint（#157 第四片）` 那一组）。
      // 与其在这里造一个页面根本不会出现的按钮，不如把"为什么这里断不了"写下来。
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(canSign: false, endpointListBody: twoRows);
      await pumpEndpoint(tester, h);
      await readList(tester);
      expect(
        h.endpointListAsked(),
        isEmpty,
        reason: '签不出来 ⇒ 一个字节都不离机（读那一发也不例外）：那一刻连"有几把"都无从知道',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-revoke-ep_live')),
        findsNothing,
        reason: '读都没读到，就不该有"关掉某一行的具体哪一把"那一下 —— 那一刻连 id 都没有',
      );
      expect(h.endpointRevokeAsked(), isEmpty);
    });
  });

  group('换一把入口的口令（#157 第六片）', () {
    const oneLive =
        '{"endpoints":[{"id":"ep_live","name":"nas","status":"active"}],'
        '"serverTime":1800000000000}';
    const oneDead =
        '{"endpoints":[{"id":"ep_dead","name":"nas","status":"revoked"}],'
        '"serverTime":1800000000000}';

    Future<void> readList(WidgetTester tester) async {
      final button = find.byKey(const ValueKey('fnthink-endpoint-read'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> tapRotate(WidgetTester tester, String id) async {
      final button = find.byKey(ValueKey('fnthink-endpoint-rotate-$id'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('换成功 ⇒ 新口令那一行就是这一把，宽限期那一行跟着服务端回的时刻', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody: oneLive,
        // rotatingUntil 给 0：这一支要断的是"时刻是服务端给的、不是本机算的"，
        // 而 `_formatTime(0)` 的那一个 '—' 是"这一刻不可用"的既有表示 —— 不用碰时钟就能断。
        endpointRotateBody:
            '{"endpointId":"ep_live","rotated":true,'
            '"secret":"ZZZ7RABQKPZ3STVWX234","rotatingUntil":0}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapRotate(tester, 'ep_live');
      expect(find.text(l10n.fnthinkEndpointRotateAskMsg), findsOneWidget);
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(h.endpointRotateAsked(), hasLength(1));
      final secret = find.byKey(
        const ValueKey('fnthink-endpoint-rotated-secret'),
      );
      await revealTo(tester, secret);
      // `SelectableText.text` 在这个 Flutter 版本上没有 getter ⇒ 断"界面上有这一串字符"（与创建那一次同一写法）。
      expect(
        find.text(l10n.fnthinkEndpointSecret('ZZZ7RABQKPZ3STVWX234')),
        findsOneWidget,
        reason: '那一行必须是**这一把**新口令：换过一次而抄不到，等于旧那把在倒计时而没人有新口令',
      );
      final grace = find.byKey(const ValueKey('fnthink-endpoint-rotate-grace'));
      await revealTo(tester, grace);
      expect(tester.widget<Text>(grace).data, isNotNull);
    });

    testWidgets('服务端没回 rotatingUntil ⇒ 那一行根本不出现（不编一个截止时间）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody: oneLive,
        endpointRotateBody:
            '{"endpointId":"ep_live","rotated":true,'
            '"secret":"ZZZ7RABQKPZ3STVWX234"}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapRotate(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-rotate-grace')),
        findsNothing,
        reason: '说一句"还能用到 X"而 X 是猜的，比不说更糟：用户会按那个钟去改 NAS',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-rotated-secret')),
        findsOneWidget,
      );
    });

    testWidgets('换完重读一次列表：旧那把的截止日期以服务端那一份为准', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: oneLive);
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      expect(h.endpointListAsked(), hasLength(1));
      await tapRotate(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      expect(
        h.endpointListAsked(),
        hasLength(2),
        reason: '本机不留一份"我换过了"的账：那份表在服务端，重读才是此刻的真话',
      );
    });

    testWidgets('弹层上点取消 ⇒ 那一发不发（旧口令不该开始倒计时）', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: oneLive);
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapRotate(tester, 'ep_live');
      expect(find.text(l10n.fnthinkEndpointRotateAskMsg), findsOneWidget);
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();
      expect(
        h.endpointRotateAsked(),
        isEmpty,
        reason: '换一把会让正在用的那把开始倒计时 —— 没确认之前一个字节都不出去',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-rotate-note')),
        findsNothing,
      );
    });

    testWidgets('那把本来就不收了（rotated:false）⇒ 说"没给它换"，不出现口令行', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody: oneLive,
        endpointRotateBody: '{"endpointId":"ep_live","rotated":false,"serverTime":1800000000000}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapRotate(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-endpoint-rotate-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        l10n.fnthinkEndpointRotateNotRotated('ep_live'),
        reason: '这不是失败：报成失败会让人再点一次，而每次都是给一个不工作的端点换口令',
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-rotated-secret')),
        findsNothing,
      );
    });

    testWidgets('服务端说换了却没口令 ⇒ 走"没换成"，reason 单独那一句要看得见', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(
        endpointListBody: oneLive,
        endpointRotateBody: '{"endpointId":"ep_live","rotated":true}',
      );
      final l10n = await pumpEndpoint(tester, h);
      await readList(tester);
      await tapRotate(tester, 'ep_live');
      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('fnthink-endpoint-rotate-note'));
      await revealTo(tester, note);
      expect(
        tester.widget<Text>(note).data,
        contains('endpoint-rotate-missing-new-secret'),
        reason: '这一档表里真换掉了：说成"没换成"会让人以为旧的还能用，而那正是 NAS 401 的那一刻',
      );
    });

    testWidgets('已经停了的那一把，"关掉"与"换一把"两下都不给', (tester) async {
      stubChannels();
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      final h = harness(endpointListBody: oneDead);
      await pumpEndpoint(tester, h);
      await readList(tester);
      final row = find.byKey(const ValueKey('fnthink-endpoint-row-ep_dead'));
      await revealTo(tester, row);
      expect(row, findsOneWidget, reason: '那一行要看得见（它记录了停过），但不给可点的假动作');
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-revoke-ep_dead')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-endpoint-rotate-ep_dead')),
        findsNothing,
      );
    });
  });

  group('发一条给名单里那台（§4-10 片2b）', () {
    const peerAddress = 'AAAAAAAAAAAAAAAAAAAA';

    Future<void> tapSend(WidgetTester tester) async {
      final button = find.byKey(
        const ValueKey('fnthink-peer-send-$peerAddress'),
      );
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> fill(
      WidgetTester tester, {
      String title = '',
      String body = '',
    }) async {
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-send-title')),
        title,
      );
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-send-body')),
        body,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('没配对过任何一台 ⇒ 这一格根本没有发送入口', (tester) async {
      stubChannels();
      final h = harness();
      await pumpPeers(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-peer-send-$peerAddress')),
        findsNothing,
        reason: '收件人只能来自本机名单；给一个没有候选的入口，点下去只会换回一句 403',
      );
      expect(h.sendAsked(), isEmpty);
    });

    testWidgets('填上正文点发送 ⇒ 打到契约那扇门，而标题在已签的正文里', (tester) async {
      stubChannels();
      final h = harness(
        peers: [
          const FnthinkPeer(
            peerAddress: peerAddress,
            publicKey: 'AAAApublicKeyBytesForTests',
            level: 'L1',
            grantedAt: 1800000000000,
            requestId: 'pr_9',
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tapSend(tester);
      await fill(tester, title: '到家了', body: '门已开');
      await centerInView(
        tester,
        find.byKey(const ValueKey('fnthink-send-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
      await tester.pumpAndSettle();

      final request = h.sendAsked().single;
      expect(request.url.path, contract.apiPath('message'));
      final envelope = jsonDecode(request.body) as Map<String, Object?>;
      expect(envelope.keys.toSet(), {
        'sender',
        'signature',
        'fields',
        // T155：契约版本关联键（顶层、不在签名里）随每一发出去 ——
        // 三键一个字没动，而这一条量的仍是「没有多余字段」。
        contract.versionEchoField,
      });
      final fields = envelope['fields']! as Map<String, Object?>;
      expect(fields['target'], peerAddress);
      expect('${fields['body']}', contains('到家了'));
      expect(
        find.text(l10n.fnthinkSendSent('m_send_1')),
        findsNWidgets(2),
        reason:
            '"已交给服务端排队"与"已送达"是两句话 —— 后者只有那台的回执说得。'
            '两处是 T126 片3 的那一发弹层与小字，读的是同一个作者（不是两句）',
      );
      expect(
        find.byKey(const ValueKey('fnthink-send-note')),
        findsOneWidget,
        reason: '小字那一面还得在：弹层关掉之后，这一页要仍然说得出"此刻什么状态"',
      );
    });

    testWidgets('正文空着 ⇒ 「发送」是灰的，一个字节都不发', (tester) async {
      stubChannels();
      final h = harness(
        peers: [
          const FnthinkPeer(
            peerAddress: peerAddress,
            publicKey: 'AAAApublicKeyBytesForTests',
            level: 'L1',
            grantedAt: 1800000000000,
            requestId: 'pr_9',
          ),
        ],
      );
      await pumpPeers(tester, h);
      await tapSend(tester);
      await fill(tester, title: '只有标题没有正文');
      final submit = find.byKey(const ValueKey('fnthink-send-submit'));
      expect(
        // T98 片④：那一枚弹层换成了共用那张页，主操作是公共件 `PrimaryActionButton`。
        //  断的还是同一件事（没填全不许能提交）。
        tester.widget<PrimaryActionButton>(submit).onPressed,
        isNull,
        reason: '空正文发出去那边只会收到一句空话，而回执照样算"送达"',
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(h.sendAsked(), isEmpty);
    });

    testWidgets('不点发送就退出这一页 ⇒ 那一发不发', (tester) async {
      stubChannels();
      final h = harness(
        peers: [
          const FnthinkPeer(
            peerAddress: peerAddress,
            publicKey: 'AAAApublicKeyBytesForTests',
            level: 'L1',
            grantedAt: 1800000000000,
            requestId: 'pr_9',
          ),
        ],
      );
      await pumpPeers(tester, h);
      await tapSend(tester);
      await fill(tester, body: '本来要发的正文');
      // 换成一张页之后没有「取消」那一枚了 —— 退出这一页就是取消。
      Navigator.of(tester.element(find.byType(FnthinkSendPage))).pop();
      await tester.pumpAndSettle();
      expect(h.sendAsked(), isEmpty, reason: '取消就是取消：这一发不该有个"顺便试一下"');
      expect(find.byKey(const ValueKey('fnthink-send-note')), findsNothing);
    });

    testWidgets('403 说成"对方没给这一档权限或还没配对"，不折叠成一句"发送失败"', (tester) async {
      stubChannels();
      final h = harness(
        sendStatus: 403,
        sendBody: '{"receipt":"rejected_capability"}',
        peers: [
          const FnthinkPeer(
            peerAddress: peerAddress,
            publicKey: 'AAAApublicKeyBytesForTests',
            level: 'L1',
            grantedAt: 1800000000000,
            requestId: 'pr_9',
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tapSend(tester);
      await fill(tester, body: '发一条试试');
      await centerInView(
        tester,
        find.byKey(const ValueKey('fnthink-send-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
      await tester.pumpAndSettle();
      // T126 片3：同一句现在**弹一次**，所以屏幕上有两处 —— 断言按面分开：
      // 小字仍在（那一页的状态），弹层正文在它后面追加了下一步。
      expect(find.text(l10n.remoteReasonSendRejectedOther), findsOneWidget);
      expect(
        find.textContaining(l10n.remoteReasonSendRejectedOther),
        findsNWidgets(2),
      );
      expect(find.byKey(const ValueKey('fnthink-send-note')), findsOneWidget);
    });

    testWidgets('被挤掉过几条 ⇒ 那句话当场出现在发送端（不静默丢）', (tester) async {
      stubChannels();
      final h = harness(
        sendBody:
            '{"receipt":"queued","messageId":"m_send_2","action":"new",'
            '"evicted":["m_old_1","m_old_2"]}',
        peers: [
          const FnthinkPeer(
            peerAddress: peerAddress,
            publicKey: 'AAAApublicKeyBytesForTests',
            level: 'L1',
            grantedAt: 1800000000000,
            requestId: 'pr_9',
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tapSend(tester);
      await fill(tester, body: '排队里挤掉了两条');
      await centerInView(
        tester,
        find.byKey(const ValueKey('fnthink-send-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(l10n.fnthinkSendEvicted(2)),
        findsNWidgets(2),
        reason:
            '服务端那边每条已写了 dropped 回执，但要等下一次 poll 才看得见；'
            '点发送的人当场就该知道自己上一条被挤掉了 —— 弹层与小字读同一句（T126 片3）',
      );
    });

    testWidgets('本机签不出来 ⇒ 说的是"还没就绪"，而一个字节都不离机', (tester) async {
      stubChannels();
      final h = harness(
        canSign: false,
        peers: [
          const FnthinkPeer(
            peerAddress: peerAddress,
            publicKey: 'AAAApublicKeyBytesForTests',
            level: 'L1',
            grantedAt: 1800000000000,
            requestId: 'pr_9',
          ),
        ],
      );
      final l10n = await pumpPeers(tester, h);
      await tapSend(tester);
      await fill(tester, body: '签不出来也要试');
      await centerInView(
        tester,
        find.byKey(const ValueKey('fnthink-send-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
      await tester.pumpAndSettle();
      expect(h.sendAsked(), isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-send-note')),
        findsOneWidget,
        reason: '把"身份问题"说成"网络失败"，用户就会去检查一直好好的网络',
      );
      expect(find.text(l10n.fnthinkSendTransportError), findsNothing);
    });
  });

  group('勾上「这台可以当幻念通道的目标」会连带建一条通道（T98 片③）', () {
    // 这一组钉的是"那一次勾选到底改了哪几张表"—— 之前只有服务层与源码守卫的证据，
    // 页面这一发（勾上⇒恰好建一条、已有⇒不建、取消⇒不删）今天第一次有人能对账。
    const peerAddress = 'AAAAAAAAAAAAAAAAAAAA';
    const forwardPeer = FnthinkPeer(
      peerAddress: peerAddress,
      publicKey: 'AAAApublicKeyBytesForTests',
      level: 'L1',
      grantedAt: 1800000000000,
      requestId: 'pr_9',
    );

    Future<void> toggle(WidgetTester tester, bool value) async {
      final sw = find.byKey(
        const ValueKey('fnthink-peer-forward-$peerAddress'),
      );
      await revealTo(tester, sw);
      await centerInView(tester, sw);
      await tester.pumpAndSettle();
      await tester.tap(sw);
      await tester.pumpAndSettle();
    }

    testWidgets('勾上 ⇒ 恰好代建一条，目标就是这一台，界面上说的是"已建好"', (tester) async {
      stubChannels();
      final store = _FakeChannelStore();
      final l10n = await pumpPeers(
        tester,
        harness(peers: const [forwardPeer], channels: store),
      );
      await toggle(tester, true);

      expect(store.forwardWrites, [(peer: peerAddress, value: true)]);
      expect(
        store.created,
        hasLength(1),
        reason: '建两条＝通道列表里多出一行长得一样的行，用户不知道哪一条是这次建的',
      );
      expect(store.created.single.target, peerAddress);
      expect(
        store.created.single.targetKind,
        FnthinkChannelTarget.device,
        reason: '目标种类写错成 webhook 时，那一条会在发送前才失败，而界面上看着是配好的',
      );
      expect(store.deleted, isEmpty);
      expect(
        find.text(l10n.fnthinkPeerForwardChannelMade),
        findsOneWidget,
        reason: '三段链里这一段刚补上，界面上必须看得见它',
      );
    });

    testWidgets('已经有一条目标=这台的 ⇒ 不再代建，说的是"本来就有"', (tester) async {
      stubChannels();
      final store = _FakeChannelStore(
        existing: const [
          FnthinkChannel(
            id: 'fc_old',
            name: '我自己起的名',
            target: peerAddress,
            targetKind: FnthinkChannelTarget.device,
            createdAt: 1,
            updatedAt: 1,
          ),
        ],
      );
      final l10n = await pumpPeers(
        tester,
        harness(peers: const [forwardPeer], channels: store),
      );
      await toggle(tester, true);

      expect(
        store.created,
        isEmpty,
        reason: '已有还再建一条 ⇒ 用户改过的名字与主备角色被第二行长成一样的盖住',
      );
      expect(find.text(l10n.fnthinkPeerForwardChannelKept), findsOneWidget);
      expect(
        find.text(l10n.fnthinkPeerForwardChannelMade),
        findsNothing,
        reason: '说"已建好"而什么都没建 ⇒ 这一句下次就没人信了',
      );
    });

    testWidgets('取消勾选 ⇒ 那一勾断掉，已建好的通道不连带删', (tester) async {
      stubChannels();
      final store = _FakeChannelStore();
      await pumpPeers(
        tester,
        harness(
          peers: [
            const FnthinkPeer(
              peerAddress: peerAddress,
              publicKey: 'AAAApublicKeyBytesForTests',
              level: 'L1',
              grantedAt: 1800000000000,
              forwards: true,
            ),
          ],
          channels: store,
        ),
      );
      await toggle(tester, false);

      expect(store.forwardWrites, [(peer: peerAddress, value: false)]);
      expect(store.deleted, isEmpty, reason: '偷偷删掉用户建过的配置，比留一条"目标没勾选"的通道坏得多');
      expect(store.created, isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-peer-forward-channel')),
        findsNothing,
        reason: '取消那一支不代建，也就不该冒出"建好了／本来就有"那两句',
      );
    });

    testWidgets('通道那张表读不出来 ⇒ 说一句原话，不假装已经建好', (tester) async {
      stubChannels();
      final store = _FakeChannelStore()..listFails = true;
      final l10n = await pumpPeers(
        tester,
        harness(peers: const [forwardPeer], channels: store),
      );
      await toggle(tester, true);

      expect(
        find.byKey(const ValueKey('fnthink-peer-forward-error')),
        findsOneWidget,
        reason: '勾上了、通道没建成、界面一个字不说 ⇒ 三段链看着是齐的',
      );
      expect(
        find.text(l10n.fnthinkPeerForwardChannelMade),
        findsNothing,
        reason: '没建成就说"已建好"，这一句以后没人信',
      );
    });
  });

  group('配对另一台设备（#176 片3，B 侧那一发）', () {
    // 对端地址码：本机那一枚在下面按用例分别钉进桩里（`disk`），所以这里只需"与本机不同"。
    final peerAddress = FnthinkAddressCode.generate(contract).value;

    Future<void> openSheet(WidgetTester tester) async {
      final button = find.byKey(const ValueKey('fnthink-pair-peer'));
      await revealTo(tester, button);
      await centerInView(tester, button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> fillPair(
      WidgetTester tester, {
      String target = '',
      String code = '',
    }) async {
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        target,
      );
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-pair-peer-code')),
        code,
      );
      await tester.pumpAndSettle();
    }

    Future<void> submitPair(WidgetTester tester) async {
      final submit = find.byKey(const ValueKey('fnthink-pair-peer-submit'));
      await centerInView(tester, submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      // T126：发起那一发现在会弹一次当场结论。关掉它，下面那些"格子里那行小字"的断言
      // 才仍然只有一枚（弹层那一份由 `fnthink_outcome_test.dart` 钉）。
      await dismissOutcome(tester);
    }

    /// 结论那一行现在的文字（没画出来就是 null）。
    String? pairNote(WidgetTester tester) {
      final finder = find.byKey(const ValueKey('fnthink-pair-peer-note'));
      return finder.evaluate().isEmpty
          ? null
          : tester.widget<Text>(finder).data;
    }

    testWidgets('那一格是个入口，不是三格常驻输入框（口令不该有个"一直在那儿"的形态）', (tester) async {
      stubChannels();
      final h = harness();
      await pumpPeers(tester, h);
      // 名单在 ListView 里、默认在视口外：没滚到那一格时它根本没被 build，
      // 那时"找不到"是测试自己的红，不是页面的（各条用例都先滚再断言）。
      await revealTo(tester, find.byKey(const ValueKey('fnthink-pair-peer')));
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer')),
        findsOneWidget,
        reason: '名单这一格讲的正是"我和谁有关系"，发起新关系的那一下挂在这里',
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsNothing,
        reason:
            '输入框常驻 ⇒ 总要有人决定"那串口令什么时候清掉"，而最容易写的两种实现'
            '（存进 state 方便回填、存进 prefs 方便重来）都把一次性变成了长期可见',
      );
      expect(h.pairAsked(), isEmpty, reason: '看一眼不等于发一发');
    });

    testWidgets('取消 ⇒ 一个字节都不发（那一枚一次性口令还留着）', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: peerAddress, code: validPairing);
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();
      expect(h.pairAsked(), isEmpty);
      expect(pairNote(tester), isNull);
    });

    testWidgets('少填一样 ⇒ 「发过去」是灰的，点下去没有请求', (tester) async {
      stubChannels();
      final h = harness();
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: peerAddress);
      final submit = find.byKey(const ValueKey('fnthink-pair-peer-submit'));
      expect(
        // T90 片19：表单弹层换成了共享外壳 `IosFormDialog`；液态玻璃后动作由
        // `GlassDialogAction` 画成 `GestureDetector`，禁用即 `onTap == null`。
        tester.widget<GestureDetector>(submit).onTap,
        isNull,
        reason: '半填的提交换回的只会是"口令错"，而那枚口令本来能配成 —— 一次性的东西经不起试错',
      );
      expect(
        find.text(l10n.fnthinkPairPeerIncomplete),
        findsOneWidget,
        reason: '灰掉要同时说清为什么灰着，否则用户以为按钮坏了',
      );
      await submitPair(tester);
      expect(h.pairAsked(), isEmpty);
    });

    testWidgets('填好提交 ⇒ 打到契约那扇门，target 是对端，而结论说的是"等对方同意"', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness();
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: peerAddress, code: validPairing);
      await submitPair(tester);
      final request = h.pairAsked().single;
      expect(
        request.url.path,
        contract.apiPath('pair'),
        reason: '那一发要打在契约声明的门上，而不是页面自己拼的某条路径',
      );
      final envelope = jsonDecode(request.body) as Map<String, Object?>;
      expect(envelope.keys.toSet(), {
        'sender',
        'signature',
        'fields',
        // T155：同上那条注（契约版本关联键，顶层）。
        contract.versionEchoField,
      });
      final fields = envelope['fields']! as Map<String, Object?>;
      expect(fields['target'], peerAddress, reason: '这一发签的是"关于别人"，target 不是本机');
      expect(envelope['sender'], validAddress);
      final payload = jsonDecode('${fields['body']}') as Map<String, Object?>;
      expect(payload.keys.toSet(), contract.pairFields.toSet());
      expect(payload['level'], 'L1', reason: '默认落在最低那一档：更高的要用户自己往上点');
      expect(
        find.text(l10n.fnthinkPairPeerSubmitted('pr_peer_1', 'pending')),
        findsOneWidget,
        reason: '服务端 autoApprove=false：这一发只让对面多一条待确认，说"配对成功"就是替没发生的事作保',
      );
      expect(
        find.text(l10n.fnthinkPairPeerPendingNoteShort),
        findsOneWidget,
        reason: '页面上留的是短说：这一行说的是"本机这边此刻还没有什么"',
      );
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-pending-help')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.fnthinkPairPeerPendingNote),
        findsOneWidget,
        reason:
            '「那一行要等下一轮收取才出现」这一句必须在问号里读得到：少了它，用户点完发送就会立刻发一条试试，'
            '而那一条当场必失败',
      );
    });

    testWidgets('档位只列契约够得着的那几档：默认有 L1/L2、没有 L3', (tester) async {
      stubChannels();
      final h = harness();
      await pumpPeers(tester, h);
      await openSheet(tester);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-level-L1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-level-L2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-level-L3')),
        findsNothing,
        reason: '请求超档在服务端是整条拒（level-too-high）而不是压到封顶：摆出来就是让人点一句必被拒的话',
      );
    });

    testWidgets('把契约的封顶降到最低一档 ⇒ 界面上只剩那一枚（数从契约读，不是抄来的）', (tester) async {
      stubChannels();
      final raw = jsonDecode(
        File('server/protocol/fnthink-v1.json').readAsStringSync(),
      ) as Map<String, Object?>;
      (raw['pairing']! as Map)['maxRequestableLevelFromPairing'] = 'L1';
      final h = harness(contractText: jsonEncode(raw));
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-level-L1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-level-L2')),
        findsNothing,
        reason: '与契约同数不能证明读过：这一条靠"喂一份改过的契约进去"才分得开',
      );
      expect(find.text(l10n.fnthinkPairPeerLevelNote('L1')), findsOneWidget);
    });

    testWidgets('提交之后口令没有副本：盘上没有、屏幕上也没有', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness();
      await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: peerAddress, code: validPairing);
      await submitPair(tester);
      expect(
        h.pairAsked(),
        hasLength(1),
        reason: '它确实上过线 —— 不然下面两条断言是在断"什么都没发生"',
      );
      for (final value in disk.values.whereType<String>()) {
        expect(
          value.contains(validPairing),
          isFalse,
          reason: '口令进了加密盘就有了第二份副本，而这一枚按契约是一次性的（singleUse）',
        );
      }
      expect(
        find.text(validPairing),
        findsNothing,
        reason: '弹层关掉就是它消失的时候；界面上留着 = 页面替它记了一份',
      );
    });

    testWidgets('200 而没给 requestId ⇒ 不说"已提交"', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness(pairBody: '{"serverTime":1800000000000}');
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: peerAddress, code: validPairing);
      await submitPair(tester);
      expect(
        find.text(l10n.fnthinkPairPeerSubmitted('pr_peer_1', 'pending')),
        findsNothing,
        reason: '没拿到那条请求号，服务器那边就没有任何东西在等 A 确认；"已提交"此刻是假话',
      );
      expect(pairNote(tester), isNot(isNull), reason: '失败也要有一句原话，不能点了没反应');
    });

    testWidgets('403 同形那一支 ⇒ 说的是签名没被认，不是"已提交"也不是网络', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness(pairStatus: 403, pairBody: '{}');
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: peerAddress, code: validPairing);
      await submitPair(tester);
      expect(find.text(l10n.fnthinkPairPeerUnsigned), findsOneWidget);
      expect(find.text(l10n.fnthinkPairPeerTransportError), findsNothing);
      expect(
        find.text(l10n.fnthinkPairPeerSubmitted('pr_peer_1', 'pending')),
        findsNothing,
      );
    });

    testWidgets('把本机自己的地址码粘进对端那一格 ⇒ 一个字节都不发，且不崩', (tester) async {
      stubChannels();
      disk[FnthinkCredentialStore.addressCodeKey] = validAddress;
      final h = harness();
      final l10n = await pumpPeers(tester, h);
      await openSheet(tester);
      await fillPair(tester, target: validAddress, code: validPairing);
      await submitPair(tester);
      expect(
        h.pairAsked(),
        isEmpty,
        reason: '自配在服务端那句拒信与"口令错"同形，所以内核在离机之前就拦；界面必须看得见这一步',
      );
      final text = pairNote(tester);
      expect(text, isNotNull, reason: '拦下来了却不说话，用户只会以为按钮坏了');
      expect(
        text,
        isNot(l10n.fnthinkPairPeerSubmitted('pr_peer_1', 'pending')),
        reason: '这一发没出去，说"已提交"就是把本机错误报成服务器在等确认',
      );
    });
  });

  group('点开的那条配对链接（#176 片4）', () {
    final otherDevice = FnthinkAddressCode.generate(contract).value;
    final armedCode = FnthinkPairingCode.generate(contract).value;

    FnthinkPairLinkOutcome outcome({
      String level = 'L1',
      bool accepted = true,
    }) {
      final request = FnthinkPairingRequest(
        addressCode: otherDevice,
        pairingCode: armedCode,
        level: level,
        contractVersion: contract.contractVersion,
      );
      // accepted=false 走的是"点了但判不过"那一支：没有 request，只有一个内部原因。
      return accepted
          ? FnthinkPairLinkOutcome(request: request)
          : const FnthinkPairLinkOutcome(reason: 'unknown:signature');
    }

    String? fieldText(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    testWidgets('链接判过 ⇒ 页面自己打开预填的弹层，但一个字节都不发', (tester) async {
      stubChannels();
      final h = harness(pairLink: outcome());
      final l10n = await pumpPeers(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsOneWidget,
        reason: '用户点了一条链接，"页面自己开好了输入层"才是这次点击被接住的形状',
      );
      expect(fieldText(tester, 'fnthink-pair-peer-target'), otherDevice);
      expect(fieldText(tester, 'fnthink-pair-peer-code'), armedCode);
      expect(
        find.text(l10n.fnthinkPairPeerPrefilled),
        findsOneWidget,
        reason: '两格凭什么自己满了必须说：不说，用户以为是自己打的，也不检查那台对不对',
      );
      expect(
        h.pairAsked(),
        isEmpty,
        reason: '预填不是代发：那一发要人点一次（配对是"别人同意我"，没有一栏可以省掉那次点击）',
      );
    });

    testWidgets('链接里那一档够得着 ⇒ 选中的就是那一档，不回到最低', (tester) async {
      stubChannels();
      final h = harness(pairLink: outcome(level: 'L2'));
      await pumpPeers(tester, h);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('fnthink-pair-peer-level-L2')),
            )
            .selected,
        isTrue,
        reason: '对方让你请求 L2 却默认选在 L1，等于替用户少要了一档',
      );
      expect(h.pairAsked(), isEmpty);
    });

    testWidgets('链接里那一档够不着（L3）⇒ 落到够得着的最高那一档，不摆一发必被拒的请求', (tester) async {
      stubChannels();
      final h = harness(pairLink: outcome(level: 'L3'));
      await pumpPeers(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-level-L3')),
        findsNothing,
        reason: '请求超档在服务端是整条拒（level-too-high），摆出来就是让人点一句必被拒的话',
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('fnthink-pair-peer-level-L2')),
            )
            .selected,
        isTrue,
        reason: '压到最低会把"对方要 L3"显示成"这台只肯收 L1"——那是两个不同的意图',
      );
    });

    testWidgets('链接判不过 ⇒ 不开弹层，但那一句要说', (tester) async {
      stubChannels();
      final h = harness(pairLink: outcome(accepted: false));
      final l10n = await pumpPeers(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsNothing,
        reason: '判不过就没有可预填的：开一个空弹层是把"这条链接不对"藏成"你自己填吧"',
      );
      // 名单那一格默认在视口外（ListView 懒建）：不滚到它，"找不到那句话"是测试自己的红。
      await revealTo(
        tester,
        find.byKey(const ValueKey('fnthink-pair-link-rejected')),
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-link-rejected')),
        findsOneWidget,
        reason: '"点了链接什么都没发生"正是这片要修的缺陷形状',
      );
      final note = tester
          .widget<Text>(
            find.byKey(const ValueKey('fnthink-pair-link-rejected')),
          )
          .data!;
      expect(note, l10n.fnthinkPairLinkRejectedShort);
      expect(
        note.contains('unknown'),
        isFalse,
        reason: '原因不进界面：分辨哪种写法能被接受，对着一份抄来的链接就是枚举器',
      );
      // T149 片7：整段（两种来路塌成同一句 + 回那台重新挂一枚口令）挪进问号，**塌成一句**这条不变。
      expect(
        find.text(l10n.fnthinkPairLinkRejected),
        findsNothing,
        reason: '整段不许同时挂在页面上',
      );
      final rejectedHelp = find.byKey(
        const ValueKey('fnthink-pair-link-rejected-help'),
      );
      await revealTo(tester, rejectedHelp);
      await tester.tap(rejectedHelp);
      await tester.pumpAndSettle();
      final dialogText = tester
          .widget<Text>(find.text(l10n.fnthinkPairLinkRejected))
          .data!;
      expect(
        dialogText,
        l10n.fnthinkPairLinkRejected,
        reason:
            '问号里那一句必须与 ARB 那一条逐字相同：搬进弹层时顺手把"或协议版本对不上"拆开成'
            '两种说法，就是在这条纪律上重新开了枚举器的口',
      );
      expect(
        dialogText.contains('unknown'),
        isFalse,
        reason: '同一条纪律现在要管弹层里那一句，不再只管页面上那一行',
      );
      expect(h.pairAsked(), isEmpty);
    });

    testWidgets('没有链接（null）⇒ 那一句绝不出现，弹层也不自己开', (tester) async {
      stubChannels();
      final h = harness();
      await pumpPeers(tester, h);
      expect(
        find.byKey(const ValueKey('fnthink-pair-link-rejected')),
        findsNothing,
        reason: '"没人点过链接"与"点了但用不上"是两句话，合成一句就有一局是假话',
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsNothing,
      );
    });
  });

  group('落库失败要看得见（P0）', () {
    testWidgets('上一轮有消息没落进收件表 ⇒ 顶部常驻警告并说清条数', (tester) async {
      // 这是 Dart 自己写的键（Android 上由插件加 flutter. 前缀）：模拟上一轮 persist 抛了 2 次。
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
        'flutter.fnthink_last_persist_failed': 2,
      });
      // 页面进页会先读原生 presence；缺桩会让 `_readPresence` 卡在那一发，
      // 后面的落库失败读数根本走不到（这不是被测行为）。
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-persist-failed')),
        findsOneWidget,
        reason: '落库失败等于这条消息没有进收件表、也没有 ack；只写日志用户永远不知道',
      );
      expect(
        find.text(l10n.fnthinkPersistFailedWarning(2)),
        findsOneWidget,
        reason: '必须说清有几条、可能已丢失，而不是一句笼统的"同步异常"',
      );
    });
  });

  group('P1-1 落库失败的本地待重试队列要看得见', () {
    // 队列里的一行（字段只要够 `FnthinkInboxMessage` 落地，正文是占位）。
    FnthinkInboxMessage queuedRow(String id) => FnthinkInboxMessage(
      messageId: id,
      sender: 'peer-a',
      type: 'notice',
      item: 'app.x',
      title: '标题',
      body: '正文',
      appName: 'X',
      receivedAt: 1700000000000,
    );

    testWidgets('队列里还压着几条 ⇒ 说清条数与"每轮会再试一次"，而不是说"可能已丢失"', (tester) async {
      SharedPreferences.setMockInitialValues({
        'flutter.${'fnthink.consent_version'}': 1,
      });
      stubChannels();
      // 用真队列：读数从 prefs 里读，条数由队列自己算 —— 不另造一份假读口。
      final queue = FnthinkPersistRetryQueue(
        persist: (_) async => true,
        nowMs: () => 1700000000000,
      );
      await queue.enqueue(queuedRow('m_queued_1'));
      await queue.enqueue(queuedRow('m_queued_2'));
      final h = harness(persistQueue: queue);
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-persist-queued')),
        findsOneWidget,
        reason: '扣在本地队列里的那几条要说出来，否则用户以为已经没了',
      );
      expect(find.text(l10n.fnthinkPersistQueuedWarning(2)), findsOneWidget);
      // 这一行与 P0 那行是两件事：P0 说的是"这一轮失败了几条"。
      expect(
        find.byKey(const ValueKey('fnthink-persist-failed')),
        findsNothing,
      );
    });

    testWidgets('已放弃的条数 ⇒ 明确计数 + 一个清掉计数的入口', (tester) async {
      final queue = FnthinkPersistRetryQueue(
        persist: (_) async => throw StateError('永远失败'),
        nowMs: () => 1700000000000,
      );
      // 攒出 3 条放弃：填满队列上限挤掉 3 条最旧的
      for (var i = 0; i < FnthinkPersistRetryQueue.maxRows + 3; i++) {
        await queue.enqueue(queuedRow('m_$i'));
      }
      stubChannels();
      final h = harness(persistQueue: queue);
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-persist-abandoned')),
        findsOneWidget,
        reason: '审计 P1-1 的验收：放弃时 UI 有明确计数，而不是只有一行日志',
      );
      expect(find.text(l10n.fnthinkPersistAbandonedWarning(3)), findsOneWidget);
      final clear = find.byKey(
        const ValueKey('fnthink-persist-abandoned-clear'),
      );
      await revealTo(tester, clear);
      expect(clear, findsOneWidget);

      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-persist-abandoned')),
        findsNothing,
        reason: '点完要当场消失（清完不重读的话用户会以为按钮没生效）',
      );
      expect(await queue.abandonedCount(), 0);
    });

    testWidgets('这一页没接队列 ⇒ 那两行都不画（不拿 0 冒充"空队列"）', (tester) async {
      stubChannels();
      final h = harness();
      await pumpReceive(tester, h);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-persist-queued')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-persist-abandoned')),
        findsNothing,
      );
    });
  });

  group('接收卡那一行「下一次自己醒」（§4-9 片1d）', () {
    Future<void> tapSwitch(WidgetTester tester) async {
      final sw = find.byKey(const ValueKey('fnthink-receive-switch'));
      await revealTo(tester, sw);
      await tester.tap(sw);
      await tester.pumpAndSettle();
    }

    testWidgets('原生从没排过 ⇒ 说"没在醒着"，而不是一个 0 点的时间', (tester) async {
      // 默认桩回 null ⇒ Dart 那侧映射成 {0,0}。这一条钉的是"读到了、确实没排"那一支：
      // 它必须与"读不出来"分得开（后者的用例在下一条）。
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('fnthink-presence-next'));
      await revealTo(tester, row);
      expect(row, findsOneWidget);
      expect(find.text(l10n.fnthinkPresenceAsleep), findsOneWidget);
      expect(find.textContaining('00:00:00'), findsNothing);
      // 「立即恢复」只在链断那一档出现（T140 层3）：本来就不该醒着时按它不改变任何事实。
      expect(
        find.byKey(const ValueKey('fnthink-presence-recover')),
        findsNothing,
      );
    });

    testWidgets('排上了 ⇒ 显示的是原生读回来的那个时间点与那一档秒数', (tester) async {
      // 27 这个数只出现在桩里（原生交下来的那一档）。页面若自己去读契约的默认值（20），
      // 这条就会红 —— 与 scheduler 那条"间隔只有一个作者"是同一条纪律在界面上的延伸。
      final fireAt = DateTime(2026, 9, 30, 21, 34, 56).millisecondsSinceEpoch;
      stubChannels(
        presenceStatus: () => {'nextRoundAt': fireAt, 'cadenceSeconds': 27},
      );
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('fnthink-presence-next'));
      await revealTo(tester, row);
      expect(
        find.text(l10n.fnthinkPresenceNext('21:34:56', 27)),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkPresenceAsleep), findsNothing);
      expect(
        find.byKey(const ValueKey('fnthink-presence-recover')),
        findsNothing,
        reason: '排上了还摆一枚「立即恢复」＝请用户去修一个没坏的东西',
      );
    });

    testWidgets('T211：门铃健康 ⇒ 走「实时唤醒已连接」档，不走「每 300 秒」', (tester) async {
      final fireAt = DateTime(2026, 9, 30, 21, 34, 56).millisecondsSinceEpoch;
      fnthinkStreamHealthy = true;
      addTearDown(() => fnthinkStreamHealthy = false);
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyConsentVersion}': 1,
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
      });
      stubChannels(
        presenceStatus: () => {'nextRoundAt': fireAt, 'cadenceSeconds': 300},
      );
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('fnthink-presence-stream'));
      await revealTo(tester, row);
      expect(row, findsOneWidget);
      expect(find.byKey(const ValueKey('fnthink-presence-next')), findsNothing);
      expect(
        find.text(l10n.fnthinkPresenceStreamHealthy(300)),
        findsOneWidget,
        reason: '门铃在岗时这一行说的是"实时唤醒＋兜底"，不是"下一次自己醒"',
      );
      expect(find.textContaining('下一次自己醒'), findsNothing);
    });

    testWidgets('T211：门铃不健康 ⇒ 维持「下一次自己醒」档', (tester) async {
      final fireAt = DateTime(2026, 9, 30, 21, 34, 56).millisecondsSinceEpoch;
      fnthinkStreamHealthy = false;
      addTearDown(() => fnthinkStreamHealthy = false);
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyConsentVersion}': 1,
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
      });
      stubChannels(
        presenceStatus: () => {'nextRoundAt': fireAt, 'cadenceSeconds': 27},
      );
      final h = harness();
      await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-presence-stream')),
        findsNothing,
      );
      final row = find.byKey(const ValueKey('fnthink-presence-next'));
      await revealTo(tester, row);
      expect(row, findsOneWidget);
    });

    testWidgets('T196 自检：四格读数来自原生 diag；缺格不冒充有记录', (tester) async {
      final at = DateTime(2026, 10, 25, 9, 30, 0).millisecondsSinceEpoch;
      stubChannels(
        presenceStatus: () => {
          'nextRoundAt': at + 20000,
          'cadenceSeconds': 20,
          'everArmedAt': at,
          'diag': {
            'lastAlarmFiredAt': at,
            'lastWorkerStartedAt': at - 1000,
            'lastWorkerFinishedAt': at,
            'lastWorkerResult': 'success',
            'lastPollAt': at - 2000,
            'lastPollStatus': 'ok',
            'lastStreamByteAt': at - 20000,
            'deviceIdle': true,
            'batteryOptimizationIgnored': false,
            'powerSaveMode': false,
            'exactAlarmAllowed': true,
          },
        },
      );
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final expected = <(String, String)>[
        ('fnthink-diag-alarm', l10n.fnthinkDiagAlarmAt('09:30:00')),
        (
          'fnthink-diag-worker',
          l10n.fnthinkDiagWorkerAt('success', '09:30:00'),
        ),
        ('fnthink-diag-poll', l10n.fnthinkDiagPollAt('09:29:58', 'ok')),
        ('fnthink-diag-stream', l10n.fnthinkDiagStreamAt('09:29:40')),
        (
          'fnthink-diag-system',
          l10n.fnthinkDiagSystem(
            l10n.fnthinkDiagYes,
            l10n.fnthinkDiagNo,
            l10n.fnthinkDiagNo,
            l10n.fnthinkDiagYes,
          ),
        ),
      ];
      for (final (key, text) in expected) {
        final row = find.byKey(ValueKey(key));
        await revealTo(tester, row);
        expect(find.text(text), findsOneWidget, reason: key);
      }
    });

    testWidgets('T196 自检：旧原生没有 diag 格 ⇒ 这一块不画', (tester) async {
      stubChannels(
        presenceStatus: () => {'nextRoundAt': 1, 'cadenceSeconds': 20},
      );
      final h = harness();
      await pumpReceive(tester, h);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fnthink-diag-alarm')), findsNothing);
      expect(find.byKey(const ValueKey('fnthink-diag-system')), findsNothing);
    });

    testWidgets('退避中 ⇒ 不把退避当常态间隔；单起一行，且「立即收取」禁用（T180）', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      stubChannels(
        presenceStatus: () => {
          'nextRoundAt': now + 10 * 60 * 1000,
          'cadenceSeconds': 20,
          'backoffSeconds': 600,
          'everArmedAt': now,
        },
      );
      final h = harness();
      await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('fnthink-presence-next'));
      await revealTo(tester, row);
      expect(
        find.textContaining('间隔未知'),
        findsOneWidget,
        reason: '退避那一颗不是常设节奏：这一行不许写"每 600 秒"',
      );
      final backoff = find.byKey(const ValueKey('fnthink-presence-backoff'));
      await revealTo(tester, backoff);
      expect(backoff, findsOneWidget);
      expect(
        tester.widget<Text>(backoff).data,
        contains('一次性退避'),
        reason: '退避与常设间隔要分两行说，否则用户以为这台常态每 10 分钟才收一次',
      );
      expect(find.textContaining('每 600 秒'), findsNothing);
      final button = find.byKey(const ValueKey('fnthink-receive-now'));
      await revealTo(tester, button);
      expect(
        tester.widget<PrimaryActionButton>(button).onPressed,
        isNull,
        reason: '退避期间点它只会再吃一次 429，屏上已有那行说清为什么',
      );
    });

    testWidgets('开关开关各一下，那一行每次都跟着变（不是读一次就停在那儿）', (tester) async {
      // ⚠ 这条用例第一版是**假绿**：只翻一次开关时，"翻开那一支"自己的重读就足以让断言通过，
      //    于是"关掉那一支忘了重读"这个缺陷测不出来（反证 P1 抓出来的）。
      //    现在两下都走：翻开之后桩报"排上了"、关掉之后桩报"没排"，两次断言各钉一支。
      var armed = false;
      final fireAt = DateTime(2026, 9, 30, 21, 34, 56).millisecondsSinceEpoch;
      stubChannels(
        presenceStatus: () => armed
            ? {'nextRoundAt': fireAt, 'cadenceSeconds': 20}
            : null, // 没排（或已撤）：nextRoundAt = 0、cadence 也清掉
      );
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPresenceAsleep), findsOneWidget);

      armed = true;
      await tapSwitch(tester);
      expect(
        find.text(l10n.fnthinkPresenceNext('21:34:56', 20)),
        findsOneWidget,
      );

      armed = false;
      await tapSwitch(tester);
      expect(find.text(l10n.fnthinkPresenceAsleep), findsOneWidget);
    });

    testWidgets('读口抛 ⇒ 这一行根本不画（不拿"没在醒着"冒充"读不出来"）', (tester) async {
      stubChannels(presenceStatus: () => throw StateError('通道那头没人接'));
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-presence-next')),
        findsNothing,
        reason: '读不出来时画一句"没在醒着"是假话：用户会去翻开关，而真相是这一版问不到原生',
      );
      expect(find.text(l10n.fnthinkPresenceAsleep), findsNothing);
    });

    /// 把「这台开着接收、也同意过中转」那份世界种进 prefs（T140 层2/层3 三档都要它）。
    ///
    /// ⚠ 必须**同时**种这两枚：只种开关时 `hasRelayConsent()` 读回 false，页面会落进
    ///   「本来就不该醒着」那一档，于是"断链"这一档在这一张页上永远测不到。
    /// ⚠ 种了开关**不等于**循环起来了 —— 页面 initState 不调 `startIfEnabled`，
    ///   所以「只是看了一眼不该把链接上」这件事在下面每条里都由 `builds()` 当场钉住。
    void seedAwakePrefs() {
      SharedPreferences.setMockInitialValues({
        'flutter.${FnthinkSettings.keyConsentVersion}': 1,
        'flutter.${FnthinkSettings.keyReceiveEnabled}': true,
      });
    }

    testWidgets('开着接收、也同意过，而闹钟没排上 ⇒ 说"复起链已断"，并给出「立即恢复」', (tester) async {
      // `everArmedAt > 0` 而 `nextRoundAt == 0` 是这一档唯一的形状：这台**曾经**排上过（于是
      // 不是"刚开起来、第一轮还没跑完"）。而原生 cancel 会把 cadence 一起清掉 ⇒ 能分开
      // 「被撤过」与「从没排过」的读数只剩这一枚，所以桩里 cadence 给 0 才是真实形状。
      seedAwakePrefs();
      stubChannels(
        presenceStatus: () => {
          'nextRoundAt': 0,
          'cadenceSeconds': 0,
          'everArmedAt': DateTime(2026, 10, 11, 9, 0).millisecondsSinceEpoch,
        },
      );
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('fnthink-presence-next'));
      await revealTo(tester, row);
      expect(find.text(l10n.fnthinkPresenceDead), findsOneWidget);
      expect(find.text(l10n.fnthinkPresenceAsleep), findsNothing);
      expect(
        find.byKey(const ValueKey('fnthink-presence-recover')),
        findsOneWidget,
      );
      expect(h.builds(), 0, reason: '只是看了一眼：链断了不该在进场时就被悄悄接上');
    });

    testWidgets('从没排上过那一档说"还没排第一轮"，不给按钮（按了不改变任何事实）', (tester) async {
      seedAwakePrefs();
      // 三枚读数全 0 = 开关刚翻开、第一轮还没跑完（闹钟是每一轮结束时续排的）。
      stubChannels();
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('fnthink-presence-next'));
      await revealTo(tester, row);
      expect(find.text(l10n.fnthinkPresencePendingFirstRound), findsOneWidget);
      expect(
        find.text(l10n.fnthinkPresenceDead),
        findsNothing,
        reason: '把"还没来得及"报成"断了"，用户会去按一枚不做事的按钮，而真相是再等一轮',
      );
      expect(
        find.byKey(const ValueKey('fnthink-presence-recover')),
        findsNothing,
      );
    });

    testWidgets('按「立即恢复」走的就是开关那同一条咽喉：循环起来、那一行跟着改口、按钮消失', (tester) async {
      // 这一条钉的是"复"这一片的**做法**：不新起第二条起链的路（那等于让"什么时候该醒"
      // 有两套说法），而是把开关那一发复用。观察点是循环被建了几次 —— 页面自己改文案
      // 也能让断言里的句子变对，但 `builds()` 不会跟着变。
      var armed = false;
      seedAwakePrefs();
      final fireAt = DateTime(2026, 9, 30, 21, 34, 56).millisecondsSinceEpoch;
      stubChannels(
        presenceStatus: () => armed
            ? {'nextRoundAt': fireAt, 'cadenceSeconds': 20, 'everArmedAt': 1}
            : {'nextRoundAt': 0, 'cadenceSeconds': 0, 'everArmedAt': 1},
      );
      final h = harness();
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPresenceDead), findsOneWidget);

      armed = true;
      final button = find.byKey(const ValueKey('fnthink-presence-recover'));
      await revealTo(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(h.builds(), 1, reason: '按下去必须真的把这条链走一遍，不是只把界面文案改口');
      expect(h.coordinator.isRunning, isTrue);
      expect(
        find.text(l10n.fnthinkPresenceNext('21:34:56', 20)),
        findsOneWidget,
        reason: '恢复之后那一行要说的是原生读回来的下一次，而不是"已恢复"这种无凭证的话',
      );
      expect(
        find.byKey(const ValueKey('fnthink-presence-recover')),
        findsNothing,
      );
    });

    testWidgets('按了恢复而起不来 ⇒ 说理由（与开关那一发同一个作者），那一行仍留在"断了"', (tester) async {
      seedAwakePrefs();
      stubChannels(
        presenceStatus: () => {
          'nextRoundAt': 0,
          'cadenceSeconds': 0,
          'everArmedAt': DateTime(2026, 10, 11, 9, 0).millisecondsSinceEpoch,
        },
      );
      final h = harness(canSign: false);
      final l10n = await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      final button = find.byKey(const ValueKey('fnthink-presence-recover'));
      await revealTo(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('fnthink-start-note')))
            .data,
        contains('signing-unavailable'),
        reason: '同一个咽喉就该给同一份原话；为「恢复」另编一套理由，等于承认这里有第二条链',
      );
      expect(
        find.text(l10n.fnthinkPresenceDead),
        findsOneWidget,
        reason: '没恢复成就不改口 —— 这一行读的是原生那份排程，不是按下按钮这件事',
      );
      expect(h.coordinator.isRunning, isFalse);
    });
  });

  group('收取节奏（T192：滑杆已下线）', () {
    testWidgets('页面不再画「收取间隔」那一格，节奏由长轮询 / 门铃自动决定', (tester) async {
      stubChannels();
      final h = harness();
      await pumpReceive(tester, h);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-poll-slider')),
        findsNothing,
        reason: 'T192 起滑杆下线：节奏由长轮询 / SSE 门铃自动决定，不再让用户调',
      );
      expect(find.text('收取间隔'), findsNothing);
      expect(find.text('改用协议默认'), findsNothing);
    });
  });

  testWidgets('远程控制页那句「为什么」也收进了问号（T97 片C 之后在它自己的页上）', (tester) async {
    stubChannels();
    final h = harness();
    final l10n = await pumpRemote(tester, h);
    await tester.pumpAndSettle();
    await revealTo(
      tester,
      find.byKey(const ValueKey('fnthink-remote-exec-why')),
    );

    expect(find.text(l10n.remoteExecShort), findsWidgets);
    expect(
      find.text(l10n.remoteExecWhy),
      findsNothing,
      reason: '整段还画在接收页那一格里 ⇒ 与凭据页改法不一致，这一格仍是小字论文',
    );
    await tester.tap(
      find.byKey(const ValueKey('fnthink-remote-exec-why-help')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(l10n.remoteExecWhy),
      findsOneWidget,
      reason: '问号点开看不见那句原话 ⇒ 长文是被删掉了，不是被搬进弹窗',
    );
  });
}

/// 把折叠线以下的格子滚进视口（`ListView` 只 build 视口与 cacheExtent 内的行，
/// 不滚就先 `findsNothing` —— 报出来像"那一格没画"，实际只是还没滚到）。
///
/// ⚠ 两种"在下面"要分开处理：① 根本没 build 出来 ⇒ 只能 `scrollUntilVisible` 一格一格滚到；
/// ② 已经被 cacheExtent build 出来、但落在视口外 ⇒ `scrollUntilVisible` 认为"已经找到了"
/// 而不再滚，`tap()` 就会打在视口外（表现为一句 hitTest 警告 + 点了个空）。
/// 页面往下有多格之后，下面那些格子整批从 ① 变成了 ②。
Future<void> revealTo(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  } else {
    await centerInView(tester, target);
  }
  await tester.pumpAndSettle();
}

/// 走完"点那一下 → （同意时）弹层确认"（列表里的按钮在折叠线以下，先滚进视口）。
/// 拒绝没有二次确认：它是安全的那一个方向，而每一次多点一下都是用户在替自己判断值不值。
Future<void> _tapPair(
  WidgetTester tester,
  AppLocalizations l10n, {
  required bool approve,
}) async {
  final button = find.byKey(
    ValueKey(approve ? 'fnthink-pair-approve-pr_9' : 'fnthink-pair-deny-pr_9'),
  );
  // ⚠ 先 `revealTo`（滚到它被 build 出来）**再** `ensureVisible`（滚进视口）——
  // 同意门那一格（T56）加进来之后这一行离首屏更远，`ensureVisible` 对还没 build 的
  // finder 拿到的是空的（文件里 1140 那条注释记的就是这件事）。
  await revealTo(tester, button);
  await centerInView(tester, button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  if (!approve) {
    // T126：拒绝那一发也会弹结论。测试把它关掉，后面那些 `find.text(结论)` 才仍然
    // 只指着格子里那枚小字（弹层里那一份由 `fnthink_outcome_test.dart` 钉）。
    await dismissOutcome(tester);
    return;
  }
  await tester.tap(find.text(l10n.confirm));
  await tester.pumpAndSettle();
  await dismissOutcome(tester);
}

/// 关掉 T126 那枚"当场结论"弹层（它不在的时候什么都不做）。
/// 按**弹层里那枚动作**点，不按文案点 —— 这样它不依赖 l10n，也不与确认框的「确认」撞词。
Future<void> dismissOutcome(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final action = find.descendant(
    of: find.byType(CupertinoAlertDialog),
    matching: find.byType(CupertinoDialogAction),
  );
  if (action.evaluate().isNotEmpty) {
    await tester.tap(action.first);
    await tester.pumpAndSettle();
  }
}

/// 签出去那一发的**载荷**（`fields.body` 是 json 字符串，套两层）。
/// 断言要落在载荷上：只看整串 body 的话，`contains('L2')` 会被签名、地址码里碰巧的
/// 那两个字符满足，用例就变成一条永远绿的东西。
Map<String, Object?> sentPayload(http.Request request) =>
    jsonDecode((jsonDecode(request.body)['fields']! as Map)['body']! as String)
        as Map<String, Object?>;

class _StubSigner implements FnthinkIdentitySigner {
  _StubSigner(this.canSign);

  final bool canSign;

  @override
  Future<String> call(List<int> canonicalBytes) async => 'AAAAc2ln';

  @override
  Future<bool> probe() async => canSign;

  @override
  Future<String?> publicKey() async => 'cHVibGljLWtleQ==';
}

class _Harness {
  _Harness({
    required this.page,
    required this.peersPage,
    required this.receivePage,
    required this.remotePage,
    required this.coordinator,
    required this.builds,
    required this.armAsked,
    required this.confirmAsked,
    required this.pairAsked,
    required this.peerRows,
    required this.peersShown,
    required this.peerReads,
    required this.revokeAsked,
    required this.endpointPage,
    required this.endpointAsked,
    required this.endpointListAsked,
    required this.endpointRevokeAsked,
    required this.endpointRotateAsked,
    required this.sendAsked,
    required this.removed,
  });

  final FnthinkSettingsPage page;

  /// 接入端点那一张独立页（T97 片B：从这张混合页里搬出去的那一整格）。
  final FnthinkEndpointPage endpointPage;

  /// 设备绑定那一张独立页（T94：从幻念推送页里拆出来的那两张卡）。
  final FnthinkPeersPage peersPage;

  /// 接收设置那张独立页（T94 片2；T97 片C 之后它只收接收）。
  final FnthinkReceivePage receivePage;

  /// 「远程控制」独立页（T97 片C：从接收页里搬出来的那一格）。
  final FnthinkRemotePage remotePage;
  final FnthinkReceiveCoordinator coordinator;
  final int Function() builds;

  /// 挂口令那一发真实发出去的请求（假服务器记下来的）。
  final List<http.Request> Function() armAsked;

  /// 答复配对请求那一发。
  final List<http.Request> Function() confirmAsked;

  /// B 侧「配对另一台设备」那一发（`/pair`，#176 片3）。
  final List<http.Request> Function() pairAsked;

  /// 写进本机名单的那几行（替身记下来的，所以能问出"记的是哪一档"）。
  final List<FnthinkPeer> Function() peerRows;

  /// 名单读咽喉那一份"表里现在有什么"（替身里的数据）。
  final List<FnthinkPeer> Function() peersShown;

  /// 名单被读了几次（页面只在进页面与答复之后各读一次，别处不许自己数）。
  final int Function() peerReads;

  /// 撤销那一发真实发出去的请求（假服务器记下来的）。
  final List<http.Request> Function() revokeAsked;

  /// 建端点那一发（同一套假服务器，按契约声明的路径分流）。
  final List<http.Request> Function() endpointAsked;

  /// 读端点列表那一发（同一套假服务器）。数得到被发了几次，是为了能断言
  /// 「翻开页面不该自己发这一发」—— 那一刻服务地址与身份还没就位，发出去只会把
  /// "还没法读"画成屏幕上的第一句话。
  final List<http.Request> Function() endpointListAsked;

  /// 关掉一把入口那一发（同一套假服务器）。数得到它被发了几次，是为了能断言
  /// "点了列表里那一下之前，一发都不该出去"（二次确认那一刀必须先过）。
  final List<http.Request> Function() endpointRevokeAsked;

  /// 换口令那一发（同一套假服务器）。数得到它被发了几次，是为了断"确认之前不发"与
  /// "换完只发这一发"—— 那一发会立刻让旧口令开始倒计时，多点一下就是再倒一次。
  final List<http.Request> Function() endpointRotateAsked;

  /// 「发一条」那一发真实发出去的请求（§4-10 片2b）。
  final List<http.Request> Function() sendAsked;

  /// 本机删行被调用时点到的地址码（替身记下来的）。
  final List<String> Function() removed;
}

/// 通道那一包的替身（T98 片③）：只记账，不碰库。
///
/// ⚠ `created` 记的是**整包参数**而不是只记 target —— 「代建那一条的名字就是那台地址码」
///   与「targetKind 必须是设备」都是这一发的语义，只记 target 的话写歪了没人知道。
///
/// 为什么写在文件末尾而不是 group 里：Dart 不许在函数体里声明 `class`。
class _FakeChannelStore implements FnthinkChannelStore {
  _FakeChannelStore({this.existing = const []});

  final List<FnthinkChannel> existing;
  final forwardWrites = <({String peer, bool value})>[];
  final created =
      <
        ({
          String id,
          String name,
          String target,
          FnthinkChannelTarget targetKind,
        })
      >[];
  final deleted = <String>[];
  bool listFails = false;

  @override
  Future<List<FnthinkChannel>> list() async {
    if (listFails) throw StateError('表读不出来');
    return List.of(existing);
  }

  @override
  Future<void> setForward(String peerAddress, bool forwards) async {
    forwardWrites.add((peer: peerAddress, value: forwards));
  }

  @override
  Future<FnthinkChannel> create({
    required String id,
    required String name,
    required String target,
    required FnthinkChannelTarget targetKind,
    String role = 'primary',
  }) async {
    created.add((id: id, name: name, target: target, targetKind: targetKind));
    return FnthinkChannel(
      id: id,
      name: name,
      target: target,
      targetKind: targetKind,
      createdAt: 1,
      updatedAt: 1,
    );
  }

  @override
  Future<FnthinkChannel> save(FnthinkChannel channel) async => channel;

  @override
  Future<void> delete(String id) async => deleted.add(id);

  @override
  Future<List<FnthinkPeer>> listForwardTargets() async => const <FnthinkPeer>[];
}
