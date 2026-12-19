import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/fnthink_inbox_message.dart';
import '../models/fnthink_peer.dart';
import '../models/fnthink_pair_request_record.dart';
import '../models/fnthink_remote_execution_record.dart';
import 'fnthink_contract_loader.dart';
import 'fnthink_credential_store.dart';
import 'fnthink_diag.dart';
import 'fnthink_grant_items.dart';
import 'fnthink_presence_scheduler.dart';
import 'fnthink_receipt_apply.dart';
import 'fnthink_receipt_watchdog.dart';
import 'fnthink_receive_loop.dart';
import 'fnthink_receiver_service.dart';
import 'fnthink_service_bridge.dart';
import 'fnthink_settings.dart';
import 'fnthink_stream_service.dart';
import 'native_channel_invalidator.dart';

/// 一次启动请求的结论。**reason 总是有值**：started 之外每一种都要能被界面原样说给用户 ——
/// "为什么没在收货"是这类后台功能最常被问的一句，而答案是"不知道"就等于没做。
typedef FnthinkStartResult = ({bool started, String reason});

/// 最近一次**成功**收取的时刻（T176 自检）。键名不带 `flutter.`：这是 Dart 自己写的。
const String kFnthinkLastRoundAtKey = 'fnthink_last_round_at';

/// 最近一轮**落库失败**的条数（P0：不能只留在 summary 里）。
///
/// 落库失败意味着这条消息没有进收件表、也没有 ack；服务端会按 180 秒重投几次，
/// 但磁盘满/密钥坏这类原因不会自己好。界面必须把"有几条可能要丢"说出来，
/// 而不是等用户在服务端看到 expired。键名不带 `flutter.`：Dart 自己写。
const String kFnthinkPersistFailedKey = 'fnthink_last_persist_failed';

/// 用户在本机删掉的配对请求 id（R356）。键名不带 `flutter.`：Dart 自己写。
///
/// 为什么必须记住：服务端 `sentPairRequests` 每次 poll 都会把含终态的发出请求再发一遍
/// （TTL 300s 内不剪），`_storeRound` 每轮照单落库 —— 不压住刚删掉的 id，
/// 「长按删除 / 批量删 / 全部清空」下一轮就会被写回来，用户会看见记录自己复活。
const String kFnthinkDismissedPairRequestsKey =
    'fnthink_dismissed_pair_request_ids';

/// T196：把一轮的结论压成诊断读数里那一格（`ok` / `failed:transport` / `rateLimited` …）。
/// 只给状态与原因，不带标题、正文或服务地址。
String fnthinkPollDiagStatus(FnthinkLoopReport report) {
  final reason = report.reason?.trim() ?? '';
  return reason.isEmpty ? report.status.name : '${report.status.name}:$reason';
}

/// T218：SSE 静默时那一发短轮询，什么算"路径可达"。
///
/// 判据不是"这一轮有没有取到货"，而是"服务端/网络这一层还答不答话"：
/// 只要拿到契约层响应（含 429／401／409 这类业务结论）就说明中间层没断，
/// 门铃静默更可能是被吞了；只有 transport 失败才按离线处理。
/// `signing-unavailable` 是本地钥匙问题，不许拿它把门铃判死。
bool fnthinkStreamProbeSucceeded(FnthinkLoopReport report) {
  if (report.skipped) return true; // 有在途轮次，没探成不等于离线
  switch (report.status) {
    case FnthinkPollStatus.ok:
    case FnthinkPollStatus.rateLimited:
    case FnthinkPollStatus.rejectedUnsigned:
    case FnthinkPollStatus.replayed:
    case FnthinkPollStatus.needsCalibration:
    // 网关 5xx 说明中间层还在答（只是源站/边缘超时），不是链路断开；
    // 把它判成离线会让门铃被一次边缘抖动误杀。
    case FnthinkPollStatus.gatewayTimeout:
      return true;
    case FnthinkPollStatus.transportError:
      return false;
    case FnthinkPollStatus.failed:
      return (report.reason ?? '') == 'signing-unavailable';
  }
}

/// 「这台已经在这台服务器上登记过」的持久标记（T180）。
///
/// 值 = `baseUri|地址码|公钥指纹`：换服务器、换地址码、换钥匙都会得到不同的值 ⇒ 自然重登；
/// 冷启动与后台 isolate 读到同一个值 ⇒ **不再发那一发 register**。
/// 旧实现只在进程内记（`_registeredFor`），于是每次开机都重登一次，日额度被同一台设备烧穿。
const String kFnthinkRegisterMarkerKey = 'fnthink_register_marker_v1';

/// T185 第二步：**主 isolate** 的循环才开 SSE 门铃。
///
/// 后台那一轮（WorkManager 起的另一颗引擎）只活一轮：流刚连上就会被收走，而每轮
/// 换票 + 建连都是白耗流量。它在 [fnthinkBackgroundRound] 里把这一格置 false。
bool fnthinkAllowStream = true;

/// 公钥指纹（FNV-1a 64 位）。只用于"这把钥匙变没变"的本地比较，不是安全摘要。
String fnthinkPublicKeyFingerprint(String publicKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in utf8.encode(publicKey)) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
}

/// 服务器认了这条授权，但**本机名单那一行没写成**的三种原因。各对应一种用户动作，
/// 所以不用一个 `bool` 折叠（"没写成"与"写成了但没落盘"在用户那里是完全不同的两句）。
enum FnthinkPeerSkip {
  /// 服务端回了 200 却没有可用的档位（缺 `grantedLevel`，或那个词不在契约的档位表里）。
  /// 本机不知道该记哪一档 ⇒ 宁可不记。
  grantedLevelUnusable,

  /// 这台设备没装配落库链路（`recordPeer` 为 null）。表现是"服务器那边配好了，
  /// 本机名单里没有"，而这一格将来是取消配对的入口。
  storeUnavailable,

  /// 写的时候抛了（表被锁、磁盘满）。服务端那边**已经**结了，所以这不是"配对失败"。
  writeFailed,
}

/// 答复一条配对请求的**完整**结论：服务器那一头 + 本机名单这一行。
///
/// 分成两个字段是因为它们会各自失败：服务端收下并记到 L2、本机写名单时抛了 ⇒
/// 用户要看到的是"配好了，但这一台的名单没更新"，而不是一个笼统的"失败"（后者会让人
/// 再点一次同意，而第二次同意换回的是一句与"口令错"同形的 403）。
class FnthinkPairAnswer {
  const FnthinkPairAnswer({required this.result, this.wrote, this.skipped});

  final FnthinkPairConfirmResult result;

  /// 本机名单那一行的写法（`created` / `refreshed` / `keySwapped`）。null = 这一步没做。
  final FnthinkPeerWrite? wrote;

  /// 没做的原因（与 [wrote] 互斥）。
  final FnthinkPeerSkip? skipped;

  bool get ok => result.ok;
  String? get reason => result.reason;
}

/// 改一份授权的完整结论：服务端那一头 + 本机名单这一行（T174）。
class FnthinkPeerGrantChange {
  const FnthinkPeerGrantChange({
    required this.result,
    this.wrote,
    this.skipped,
  });

  final FnthinkPairGrantUpdateResult result;

  /// 本机那一行改成了没有。null = 没走到写库那一步（服务端没认）。
  final bool? wrote;

  /// 服务端认了但本机没写成的原因（与 [wrote] 互斥）。
  final FnthinkPeerSkip? skipped;

  bool get ok => result.ok && wrote == true;
  String? get reason => result.reason;
}

/// 服务端**认了**这次撤销，但**本机名单那一行没删掉**的两种原因。
/// 与 [FnthinkPeerSkip] 同一族：这两件事各自会失败，折叠成一个 bool 就说不清"现在到底什么样"。
enum FnthinkPeerRemoveSkip {
  /// 这台设备没装配删行链路（`removePeer` 为 null）。表现是"对面已经推不进来了，
  /// 而这一台的名单里还留着它"——界面必须能说出来，否则用户会以为撤销没成而再点一次。
  storeUnavailable,

  /// 删的时候抛了（表被锁、磁盘满）。服务端那边**已经**撤了，所以这不是"撤销失败"。
  removeFailed,
}

/// 撤销那一发的**完整**结论：服务器那一头 + 本机名单那一行。
///
/// ⚠ 两件事的先后是判据，不是实现细节：**先撤服务端，再删本机行**。反过来（先删行）的话，
/// 服务端那一发一旦失败，本机就再也不显示这一行，而授权还留着 —— 对面照样能推进来，
/// 而屏幕上没有任何一行解释它从哪来。那正是"推送静默丢失"那一类，本仓把它列为产品不变量。
class FnthinkPeerRevoke {
  const FnthinkPeerRevoke({
    required this.result,
    this.rowRemoved,
    this.skipped,
  });

  final FnthinkPairRevokeResult result;

  /// 本机那一行**被删掉了**没有。`true` = 删掉了；`false` = 名单里本来就没有这一行
  /// （不是失败：那边撤了、这里也没东西可留）；null = 没走到这一步。
  final bool? rowRemoved;

  /// 没删的原因（与 [rowRemoved] 互斥）。
  final FnthinkPeerRemoveSkip? skipped;

  bool get ok => result.ok;
  String? get reason => result.reason;
}

/// 装配一次收货循环需要的东西（也是生产构造函数的入参形状）。
class FnthinkLoopSpec {
  const FnthinkLoopSpec({
    required this.contract,
    required this.baseUri,
    required this.addressCode,
    required this.signer,
    required this.persist,
    this.display,
    this.recordAck,
    this.recordDelivery,
    this.onCommand,
    this.onPersistFailed,
    this.beforeRound,
    this.displayedAtOf,
    this.markDisplayed,
    this.onRound,
    this.client,
  });

  final FnthinkContract contract;
  final Uri baseUri;
  final String addressCode;
  final FnthinkIdentitySigner signer;
  final Future<bool> Function(FnthinkInboxMessage message) persist;

  /// 把这条收件显示进通知栏；null = 这台设备还没有显示链路（循环会一律按 delivered 报）。
  final Future<bool> Function(FnthinkInboxMessage message)? display;

  /// 服务端收下 ack 之后，把结论记进收件表（`ack_result` / `acked_at`）。
  final Future<bool> Function({
    required String messageId,
    required String result,
    required int at,
  })?
  recordAck;

  /// 端到端回执（T154）：见 [FnthinkReceiveLoop.recordDelivery]。
  final Future<void> Function(String messageId, String receipt)? recordDelivery;

  /// 这一条收件是不是一条**远程指令**（片3c）。null = 这台没有远程执行那条链路。
  ///
  /// ⚠ 它排在**落库之后、显示之前**：早于落库 ⇒ 远程指令不进收件表（"对方发来过什么"
  /// 就查不到）；晚于显示 ⇒ 指令以普通通知的形状弹出来。判定与执行都在那一格自己手里。
  final Future<bool> Function(FnthinkInboxMessage message)? onCommand;

  /// P1-1：落库失败时把这一条扣进本地待重试队列。null = 这台没接队列。
  ///
  /// 与 ① 那条不变量不冲突：扣下不等于 ack，这一条仍然不显示、不 ack。
  /// 队列只是让本机在服务端重投窗口（3 次 / 180 秒）之外还有一次自己的机会。
  final Future<void> Function(FnthinkInboxMessage message)? onPersistFailed;

  /// P1-1：每轮开跑之前把队列里的几条再试一遍。null = 这台没接队列。
  final Future<void> Function()? beforeRound;

  /// 这一条**呈现过没有**（B70）：见 [FnthinkReceiveLoop.displayedAtOf]。
  final Future<int> Function(String messageId)? displayedAtOf;

  /// 记下「已经向用户呈现过」（B70）：见 [FnthinkReceiveLoop.markDisplayed]。
  final Future<bool> Function({required String messageId, required int at})?
  markDisplayed;

  /// 每轮结束后的账（**只**用来把这一轮 poll 到的配对请求交给协调者，见 [FnthinkReceiveLoop.onRound]）。
  /// 由协调者在 `_resolveSpec` 里填 `_noteRound`，所以这里带着它出去、`buildFnthinkReceiveLoop` 再把它接上。
  final void Function(FnthinkLoopReport report)? onRound;

  final http.Client? client;
}

typedef FnthinkLoopFactory = FnthinkReceiveLoop Function(FnthinkLoopSpec spec);

/// 服务构造的唯一出处。循环与"挂口令那一发"都要一个 `FnthinkReceiverService`，
/// 两处各 new 一份的话，装配期那三道判定（apiPaths / httpsOnly / 签名）就分成了两份口径 ——
/// 表现是循环起不来而挂口令却能发出去（或反过来）。
FnthinkReceiverService buildFnthinkReceiveService(FnthinkLoopSpec spec) {
  return FnthinkReceiverService(
    contract: spec.contract,
    baseUri: spec.baseUri,
    signer: spec.signer,
    addressCode: spec.addressCode,
    client: spec.client,
  );
}

typedef FnthinkServiceFactory = FnthinkReceiverService Function(
  FnthinkLoopSpec spec,
);

/// 在途那一轮「多久**没有任何进展**」就算卡死 —— 看门狗预算（2026-12-11）。
///
/// ⚠ 预算必须**长于单步最长合法耗时**：长轮询被服务端 hold 到契约的
/// `presence.longPoll.clientTimeoutSeconds` 是正常的（那一发没有进展可打点，
/// 打点了就说明它回来了），所以从契约派生，不在这里写死一个数。
/// 契约缺这一段（短轮询）或这一段不完整（`longPollSpec` 会抛）时退回服务自己的
/// [FnthinkReceiverService.timeout]；再留 60 秒给落库 / 显示 / ack 一整批的耗时。
///
/// ⚠ 装配期不许因为"看门狗取不到预算"而抛：收货本身不依赖它，抛了就是整条链起不来。
Duration fnthinkRoundStuckBudget(
  FnthinkContract contract, {
  required Duration fallback,
}) {
  int? clientTimeout;
  try {
    clientTimeout = contract.longPollSpec?.clientTimeoutSeconds;
  } catch (e) {
    clientTimeout = null;
  }
  return Duration(seconds: (clientTimeout ?? fallback.inSeconds) + 60);
}

/// 生产装配：收货服务（HTTP + 签名 + nonce）→ 收货循环（顺序与后果）。
///
/// 单独拎出来是为了**让测试打得到**："拼出来的地址到底是哪扇门"这件事要是藏在
/// coordinator 的一行 `return FnthinkReceiveLoop(...)` 里，就只有真机能回答它了。
FnthinkReceiveLoop buildFnthinkReceiveLoop(FnthinkLoopSpec spec) {
  final service = buildFnthinkReceiveService(spec);
  late final FnthinkReceiveLoop loop;
  // T185 第二步：门铃随循环起停。段缺 / 后台那一轮 / 旧契约 ⇒ 不建，退回长轮询。
  final streamSpec = spec.contract.streamSpec;
  final stream = (!fnthinkAllowStream || streamSpec == null)
      ? null
      : FnthinkStreamService(
          contract: spec.contract,
          baseUri: spec.baseUri,
          requestTicket: service.requestStreamTicket,
          // 门铃一响就跑一轮（不 hold）并**接管定时器**：门铃健康时常态轮询被压到
          // safetyPollSeconds（60s），叫醒轮若不重排，丢一次唤醒就要等满 1 分钟。
          // 与手动「立即收取」同一条串行入口：在途的长轮询会先被叫停。
          onWake: () => loop.wakeNow(),
          // T216：重连退避的尾巴按前后台分档 —— 判据与 `fnthinkStreamHealthy` 同一层，
          // 由这里交出去；页面与流服务都不许自己读前后台标记。
          maxBackoff: fnthinkStreamRetryCap(
            backgroundIsolate: fnthinkBackgroundIsolate,
          ),
          onLinkStateChanged: (state) {
            final healthy = state == FnthinkStreamLinkState.healthy;
            service.streamHealthy = healthy;
            // degraded：门铃不可信，但轮询路径还活着 ⇒ 短轮询（不 hold）。
            service.shortPollMode = state == FnthinkStreamLinkState.degraded;
            fnthinkStreamHealthy = healthy;
            // 后台 isolate 从 prefs 读同一份：它不能因为"不知道门铃开着"去持锁。
            unawaited(() async {
              try {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool(kFnthinkStreamHealthyKey, healthy);
              } catch (e) {
                debugPrint('[fnthink] 门铃状态没落盘（后台那一轮会按 60 秒兜底）：$e');
              }
            }());
            if (state == FnthinkStreamLinkState.degraded && loop.isRunning) {
              // 判死后的探针那一轮（probeOnStale）不带定时器；必须在这里把门铃健康时
              // 那颗 300s 排期换掉，否则 shortPollMode 要等旧定时器到点才生效 ——
              // 症状正是"SSE 判死之后仍等满 300 秒"（2026-11-27 延迟复盘）。
              loop.reschedule(const Duration(seconds: 20));
            }
            if (state == FnthinkStreamLinkState.offline && loop.isRunning) {
              // 真离线：立刻补一轮（不 hold）把断线期间的消息取回来。
              // ⚠ 必须 wakeNow（带定时器接管），不能 runOnce —— 后者跑完不碰定时器，
              //   补到的只是"开跑那一刻"，下一条仍要等旧的 300s。
              // ⚠ 只在循环还开着时补：`stop()` 也会触发 offline，
              //   那一刻再跑一轮就等于"用户刚关掉接收，又去问了一次货"。
              loop.wakeNow();
            }
          },
          probeOnStale: () async {
            // T219：**在途的长轮询本身就是"poll 这条路可达"的证明** —— 别 abort 它去探。
            // 那一发可能正带着一条消息回来；abort 之后服务端已 `writableFinished` 不退回，
            // 那条要等满 180 秒（2026-11-28 那条 184 秒的另一半来源）。记一笔叫醒即可。
            if (loop.inRound) {
              loop.wakeNow();
              return true;
            }
            final report = await loop.runOnce(manual: true);
            return fnthinkStreamProbeSucceeded(report);
          },
        );
  loop = FnthinkReceiveLoop(
    poll: service.pollOnce,
    // T185：手动「立即收取」走不 hold 的那一发；定时器那一轮才允许服务端等到 `waitSeconds`。
    // 若手动撞上在途的那一轮，先用 cancelPoll 叫停 hold，再跑真正的手动轮。
    pollNow: () => service.pollOnce(hold: false),
    cancelPoll: () async => service.cancelHeldPoll(),
    onStart: stream == null ? null : () async => stream.start(),
    onStop: stream?.stop,
    ack: (messageId, result) =>
        service.ack(messageId: messageId, result: result),
    persist: spec.persist,
    display: spec.display,
    recordAck: spec.recordAck,
    recordDelivery: spec.recordDelivery,
    // T181 B：常驻轮询档把 kernel 给的 20 秒压到契约的 5 秒；关掉时原样返回。
    clampDelay: fnthinkLiveClampDelay,
    // ⚠ 这一格漏接时的症状不是崩溃：远程指令照常进收件表、照常按通知弹出来，而没有任何
    //   东西动手，且远程执行历史一行都不写（判定与留痕都在这一格后面）。守卫按
    //   `FnthinkLoopSpec` 里声明的钩子逐格数转发，见 fnthink_receive_wiring_test。
    onCommand: spec.onCommand,
    // P1-1：落库失败扣进本地待重试队列 + 开跑前把队列再试一遍。两格都可能是 null
    // （这台没接队列），此时行为与过去完全一致：只剩服务端重投那一条路。
    onPersistFailed: spec.onPersistFailed,
    beforeRound: spec.beforeRound,
    // B70：「弹过没有」的读与写，与持久化同源（都在 `fnthink_messages.displayed_at`）。
    displayedAtOf: spec.displayedAtOf,
    markDisplayed: spec.markDisplayed,
    onRound: spec.onRound,
    // 2026-12-11：某一轮在 poll / 落库 / ack 上永久挂住之后，`_inRound` 让每一拍都跳过，
    // 而定时器只在**一轮跑完之后**才排下一颗 —— 循环自己永远醒不过来。看门狗在途盯着
    // 「多久没有进展」，超预算就作废那一轮并立刻重起；服务引擎那一侧读 [roundStuckForMs]
    // 请原生重建（原生只看心跳，判不出"活着但卡死"）。
    roundStuckBudget: fnthinkRoundStuckBudget(
      spec.contract,
      fallback: service.timeout,
    ),
  );
  return loop;
}

/// 把「契约 + 设置 + 本机凭证 + 收件表 + 收货循环」接成一个能启停的东西（#126 第四片）。
///
/// 这一层**不判断任何协议语义**，只回答三件事：能不能开始、为什么不能、现在在跑吗。
/// 节奏在契约与内核里，顺序在循环里，内容怎么落进收件表由 `persist` 决定 ——
/// 这里一旦出现第四个"如果状态是 403 就…"，那份判据就有两处了。
///
/// ⚠ 六种"起不来"各有各的成因，必须分开说（它们对应六种不同的用户动作）：
///  - `disabled`：总开关关着（默认就是关的，见 [FnthinkSettings]）。关掉 = 既不发送也不接收。
///  - `not-consented`：这台从没一次性同意过"通知内容经服务器中转"（T56 的同意门）。它排在
///    `disabled` 之后：开关开着才会撞上，而撞上时用户要听的是"你还没同意中转"而不是一句 403。
///  - `contract-unavailable`：随包契约读不到 / 不合法 / 这一包解释不了 ⇒ **整体停手**，不重试成静默降级。
///  - `settings-invalid`：服务地址这一项不可用（手填错，或备份恢复灌回来一个坏值）。
///  - `credential-corrupted`：本机地址码存量过不了契约校验 ⇒ 抛给人看，**不自动换一枚**。
///  - `signing-unavailable`：原生取不到签名（没建钥 / Keystore 被拒）。这是**身份**问题不是网络问题 ——
///    混在一起的表现是"提示用户检查网络"，而网络一直是好的。
///
/// 顺序也是判据之一：契约先于设置（设置项的默认值要从契约读），设置先于签名探测
/// （关着的时候不该去向 KeyStore 要一次签名能力 —— 那是把"这个功能没开"变成"系统在后台悄悄动钥匙"）。

/// 服务器有没有答上这一发（通道健康度用），null = 这一发不是健康度信号。
///
/// 判据只有一条：**这一发有没有拿到一个来自服务器的真实 HTTP 响应**。`accepted` 与
/// 各类被拒（`rejectedUnsigned`/`rejectedCapability`/`replayed`/`needsCalibration`/
/// `rateLimited`/`unparseable`）都拿到过响应 ⇒ `true`（服务器在、答了，哪怕答的是拒绝）；
/// `transportError` ⇒ `false`（没答上）。而 `signingUnavailable`/`preconditionFailed`/
/// `badInput` 是本机就没发出去 ⇒ `null`，不能拿它冒充"服务器挂了"。
bool? fnthinkSendStatusServerReachability(FnthinkSendStatus status) {
  return switch (status) {
    FnthinkSendStatus.transportError => false,
    FnthinkSendStatus.signingUnavailable ||
    FnthinkSendStatus.preconditionFailed ||
    FnthinkSendStatus.badInput => null,
    FnthinkSendStatus.accepted ||
    FnthinkSendStatus.rejectedUnsigned ||
    FnthinkSendStatus.rejectedCapability ||
    FnthinkSendStatus.replayed ||
    FnthinkSendStatus.needsCalibration ||
    FnthinkSendStatus.rateLimited ||
    FnthinkSendStatus.unparseable => true,
  };
}

class FnthinkReceiveCoordinator {
  FnthinkReceiveCoordinator({
    required this.contracts,
    required this.signer,
    required this.persist,
    this.display,
    this.recordAck,
    this.recordDelivery,
    this.onCommand,
    this.onPersistFailed,
    this.beforeRound,
    this.displayedAtOf,
    this.markDisplayed,
    this.recordPeer,
    this.updateGrant,
    this.removePeer,
    this.storePairRequest,
    this.loadPairRequests,
    this.deletePairRequest,
    this.deletePairRequests,
    this.clearPairRequests,
    this.presenceNotice,
    this.recordSent,
    this.loadRemoteExecutions,
    this.forgetRemoteExecution,
    this.registerDevice,
    this.recordHealth,
    this.receiptWatchdog,
    FnthinkSettings Function(FnthinkContract contract)? buildSettings,
    FnthinkCredentialStore Function(FnthinkContract contract)? buildCredentials,
    FnthinkLoopFactory? loopFactory,
    FnthinkServiceFactory? serviceFactory,
  }) : _buildSettings =
           buildSettings ?? ((contract) => FnthinkSettings(contract: contract)),
       _buildCredentials =
           buildCredentials ??
           ((contract) => FnthinkCredentialStore(contract: contract)),
       _loopFactory = loopFactory ?? buildFnthinkReceiveLoop,
       _serviceFactory = serviceFactory ?? buildFnthinkReceiveService;

  final FnthinkContractLoader contracts;
  final FnthinkIdentitySigner signer;
  final Future<bool> Function(FnthinkInboxMessage) persist;

  /// 收件显示（通知栏）。与 persist 一样是"能不能报 displayed"的唯一依据，见 [FnthinkReceiveLoop] 的 ⑤。
  final Future<bool> Function(FnthinkInboxMessage)? display;

  /// 服务端收下 ack 后写进收件表的那一列（与 [display] 同理：不接就是没人写，别显示）。
  final Future<bool> Function({
    required String messageId,
    required String result,
    required int at,
  })?
  recordAck;

  /// 端到端回执（T154）：服务端按 `messageId` 交回「对端取走了/过期了」，
  /// 这一格把本地通知记录那一格改成 `delivered`/`failed`。
  final Future<void> Function(String messageId, String receipt)? recordDelivery;

  /// 这一条收件是不是一条**远程指令**（片3c）。null = 这台没有远程执行那条链路。
  ///
  /// ⚠ 漏接时的表现不是「指令不执行」，而是**它会作为一条普通通知弹出来** ——
  ///   那是「远程指令被当成通知显示掉」的形状，比不执行更难查。
  final Future<bool> Function(FnthinkInboxMessage message)? onCommand;

  /// P1-1：落库失败时把这一条扣进本地待重试队列（`FnthinkPersistRetryQueue.enqueue`）。
  /// null = 这台没接队列 ⇒ 只剩服务端重投那一条路（3 次 / 180 秒）。
  ///
  /// ⚠ 与"落库失败绝不 ack"不冲突：扣下不等于 ack。它只是让本机在服务端放弃之后
  /// 还有一次自己的机会 —— 磁盘满、SQLCipher 密钥损坏不会在 3 分钟内自愈。
  final Future<void> Function(FnthinkInboxMessage message)? onPersistFailed;

  /// P1-1：每轮开跑之前把队列里的几条再试一遍（`FnthinkPersistRetryQueue.drain`）。
  /// null = 这台没接队列。抛异常会被循环吞掉，绝不许挡住取货。
  final Future<void> Function()? beforeRound;

  /// 这一条**呈现过没有**（B70）：只在服务端重发（`insert` 回 false）时问。
  /// null = 这台不记账 ⇒ 循环按「已呈现」处理（宁可少弹一次，也不重复响）。
  final Future<int> Function(String messageId)? displayedAtOf;

  /// 记下「已经向用户呈现过」（B70）：通知栏弹出成功、或作为远程指令被处理。
  /// null = 这台不记账 ⇒ 重发时会被当成没呈现过而再弹一次（只影响去重，不丢消息）。
  final Future<bool> Function({required String messageId, required int at})?
  markDisplayed;

  /// 服务端**认了**一条授权之后，把这一条写进本机配对名单（`fnthink_peers`）。
  /// null = 这台设备没装配落库链路 ⇒ 名单不写，而结论里会带着 [FnthinkPeerSkip.storeUnavailable]
  /// 说破这件事（"服务器配好了、本机名单是空的"必须能被区分出来，否则下一片那个取消配对的
  /// 入口会让人以为对面已经推不进来了）。
  ///
  /// ⚠ 这一行是 `fnthink_peers` 在**生产代码里的第一个写入者**（表与 `upsertFnthinkPeer` 早就有了，
  /// 但没有作者时它只是一张空表）。装配点漏接的表现为"点了同意、名单里没有"，
  /// 而全场测试仍然绿 —— 所以守卫在 `test/architecture/fnthink_receive_wiring_test.dart`。
  final Future<FnthinkPeerWrite> Function(FnthinkPeer peer)? recordPeer;

  /// 服务端**认下**一次改权限之后，把本机名单那一行的档位/清单改成服务端回的那份（T174）。
  /// 返回"有没有这一行"。null = 这台没装配改授权链路 ⇒ 结论里带
  /// [FnthinkPeerSkip.storeUnavailable]，而不是让屏幕继续显示旧清单。
  ///
  /// ⚠ 顺序与 [revokePeer] 同一条：**先服务端、后本机**。反过来的话，服务端那一发失败时
  /// 屏幕显示新清单而服务端还认旧的 —— 对面发来的每一条都会被静默拒绝，两端各说一段。
  final Future<bool> Function(
    String peerAddress, {
    required String level,
    required List<String> items,
    int? revision,
  })?
  updateGrant;

  /// 服务端**撤了**一条授权之后，把本机名单里那一行删掉（`fnthink_peers`）。
  /// 返回"这一行本来在不在"。null = 这台设备没装配删行链路 ⇒ 结论里带
  /// [FnthinkPeerRemoveSkip.storeUnavailable]，而不是悄悄留着那一行。
  ///
  /// ⚠ 装配点漏接时的表现与 [recordPeer] 同族：撤销在服务端生效了，本机名单却还留着那一行，
  /// 而用户看到的是"点了没反应"——所以守卫在 `test/architecture/fnthink_receive_wiring_test.dart`，
  /// 反证在 `outputs/_revokepeer.report.txt`。
  final Future<bool> Function(String peerAddress)? removePeer;

  /// 把**一条配对请求**写到本机那一份账上（`fnthink_pair_requests`，T116）。
  ///
  /// 三个作者共用这一发，各自补的都是"这一台刚刚亲眼看见的事"：
  ///  - 发起成功那一刻（写 `out` 那档一条 pending ⇒ 用户立刻能看到自己发出去的那条，
  ///    **不等对面、也不等新服务端**）；
  ///  - 每一轮 poll（两面的账都过一遍 ⇒ 终态在**服务端剪掉它之前**先落在本机）；
  ///  - 本机答复成功那一刻（写 `in` 那档的结论 ⇒ "我拒绝过"这件事不能只活 5 分钟）。
  ///
  /// null = 这台没装配落库链路 ⇒ 三面退回 T110 那两片的形状（只有内存账，重启即空）。
  /// ⚠ 漏接时全场测试仍绿、界面上"历史"那一格永远是空的且不报错 —— 与 [recordPeer] 同一族，
  /// 所以装配点由 `test/architecture/fnthink_receive_wiring_test.dart` 钉着。
  final Future<void> Function(FnthinkPairRequestRecord record)?
  storePairRequest;

  /// 读那一份账（同一张表的唯一读口）。null = 没装配 ⇒ 三面只显示内存里的那些。
  final Future<List<FnthinkPairRequestRecord>> Function()? loadPairRequests;

  /// 按 `request_id` 删一条配对请求记录（历史管理，R354）。
  /// 缺省 null = 没装配删除链路 ⇒ 对应操作是空操作，界面不会假装删掉了。
  final Future<int> Function(String requestId)? deletePairRequest;

  /// 按 id 列表批量删配对请求记录（多选删除，R354）。
  final Future<int> Function(List<String> requestIds)? deletePairRequests;

  /// 清空本机配对请求账（全部清空，R354）。
  final Future<int> Function()? clearPairRequests;

  /// 每一轮之后 / 停下来的那一下，告诉原生"这台还要不要自己醒"（T33 第二片 / §4-9）。
  ///
  /// 为什么挂在协调者上而不是页面或循环上：**"这台需不需要继续醒着"的判断依据全在这里**
  /// （开关、契约、签名能力），而间隔在契约里、发送通道的形状在平台层 ——
  /// 让页面去排闹钟，等于每个入口都得记得续排一次；让循环去排，循环又不知道开关是不是被关了。
  /// 这里只说"要不要醒"，**一秒都不在这儿算**。
  ///
  /// null = 这台没装配续排链路。后果不是崩溃而是**链条悄悄断**：收货照常、界面照常，
  /// 只有"被杀掉之后"那一天没人再去问一次货 —— 所以装配点由守卫看着，不靠运行时报错。
  final Future<void> Function({required bool keepAwake, int? afterSeconds})?
  presenceNotice;

  /// 发送被服务端受理之后，把这一条记进本机历史（T43：「我发过的」那一档）。
  /// null = 这台没装配记历史的链路 ⇒ 发出去的东西在本机不留痕（发送本身照常）。
  ///
  /// 只在 `accepted` 时记：被拒的那几种（429/403/签不出来）**没有可记的事实** ——
  /// 记进去等于在界面上写「我发过」，而服务端那边根本没收到过这一条。
  final Future<bool> Function(FnthinkInboxMessage message)? recordSent;

  /// 远程执行历史的读咽喉（片3b-2）。**方向档传 null = 两个档一起看**。
  ///
  /// ⚠ 为什么读口挂在协调者而不是让页面自己开表：那一格页面要连 DB 就能读，
  /// 而 `fnthink_receive_wiring_test` 里那条守卫断的正是「页面不自己取货、不自己开表」。
  /// 挂这里还有一个好处：日后收货那一轮要在落一条 `in` 记录时，顺手把状态机往前推 ——
  /// 那两件事共用同一条写链，各写一次就会有两个"这一条执行到哪了"的口径。
  ///
  /// null = 这台没装配读历史的链路 ⇒ 历史页显示"读不出来"（不是"一个都没有"）。
  ///
  /// ⚽ 读口**不回 null**：null 是"这台没接链路"，而"读失败"是**抛** ——
  /// 三种"没有记录"（还没读 / 读失败 / 真的一个都没有）必须由历史页自己分桶说，
  /// 读口把前两种合成一种返回就是替它做了那个判断。
  final Future<List<FnthinkRemoteExecutionRecord>> Function(String? direction)?
  loadRemoteExecutions;

  /// 从远程执行历史里删掉一条（撤回）。回 false = 本来就没有这一行。
  final Future<bool> Function(String execId)? forgetRemoteExecution;

  /// 设备自登记（#177）：把"本机这一行"写到服务端设备表里。
  ///
  /// 为什么必须有这一发：其余每一发（poll / ack / message / pair* / endpoint*）服务端都按
  /// **设备表里那把钥匙**验签，而表里那一行只能由 `/register` 建 —— 少了它，真机上所有请求
  /// 一律换回同形的 403 `rejected_unsigned`，用户看到的却是「建立端点：端点没建成（rejected-unsigned）」
  /// 这种像"口令/签名错了"的结论（#177 的真机现形）。
  ///
  /// 为什么是钩子、而不是在服务层"每次请求前懒登记"：登记**每个（服务器地址 + 地址码）
  /// 只该做一次**，而那份"已经登记过哪个组合"的状态放在协调者这一层才看得见（换地址、
  /// 换码、重装进程各自对应一次真需要重来的场景）。钩子挂在 [_resolveSpec] 里 ——
  /// 每个入口（开始循环、挂口令、答复、撤销、端点四种、发一条）都先过那里。
  ///
  /// ⚠ 漏接时的表现与 [presenceNotice] 同族：**全场 Dart 测试仍然绿**，而真机上每一发都被 403。
  /// 守卫钉在 `test/architecture/fnthink_receive_wiring_test.dart`。
  final Future<FnthinkRegisterResult> Function(FnthinkLoopSpec spec)?
  registerDevice;

  /// T60（approach B）：把「这一发有没有真的和服务器通上话」记进通道健康度
  /// （family=`fnthink`，id=服务器 host）。幻念发送走的是它自己的 Dart 链路、不进原生
  /// 通道框架，但健康度这套 Dart 数据结构（`ChannelHealthStore`）是共享的 —— 这就是
  /// "发送侧通道化"在不改原生 RetryQueue 的前提下能复用到的那一块。
  ///
  /// ⚠ 只有**服务器给过真实 HTTP 响应**的那些档才算一个健康度信号：`accepted`/各类被拒
  /// （403/429…）都证明"服务器在、答了"（可达），`transportError` 证明"没答上"（不可达）；
  /// 而 `signingUnavailable`/`preconditionFailed`/`badInput` **一个字节都没离机**，把它们
  /// 记成 unreachable 会把"这台没同意/没配好"错报成"服务器挂了"（两种修法完全不同）。
  /// 这三种 ⇒ [fnthinkSendStatusServerReachability] 返回 null ⇒ 这一发根本不进健康度。
  final Future<void> Function({
    required String host,
    required bool reachable,
    required int latencyMs,
  })?
  recordHealth;

  /// 发件回执看守（T194）。null = 这台没装（测试里的裸协调者）⇒ 只在收货循环跑到时
  /// 才有人取回执，与 T194 之前的形状一致。
  ///
  /// ⚠ 它由装配点建、拿到的闭包里再回头调本类的 [syncReceipts]/[receiveOnce]：
  /// 直接在这里 new 会把「本机还有没有在等的发件」这条判据（要读通知表）搬进协调者，
  /// 而协调者到今天为止不碰 DB（全是 hook）。
  final FnthinkReceiptWatchdog? receiptWatchdog;

  /// 已经登记过的那个组合（`baseUri|addressCode`）。null = 这一次进程里还没成功过。
  String? _registeredFor;

  final FnthinkSettings Function(FnthinkContract) _buildSettings;
  final FnthinkCredentialStore Function(FnthinkContract) _buildCredentials;
  final FnthinkLoopFactory _loopFactory;
  final FnthinkServiceFactory _serviceFactory;

  FnthinkReceiveLoop? _loop;

  /// 最近一轮 poll 看到的、**还在等本机答复**的配对请求。
  ///
  /// 只在真跑成的那一轮更新（[FnthinkLoopReport.pairRequests]）：失败的取货不产生判断，
  /// 把它当成"清空"会在一次网络抖动之后藏掉一条真在等的请求，而用户分不出它是被撤了、
  /// 过期了、还是这一台根本没看见。
  ///
  /// 为什么是 `ValueNotifier` 而不是一个普通字段：用户挂出口令之后是**盯着屏幕等对面来配**的，
  /// 后台每 20s 一轮的账要能自己上界面。留成字段的话页面就得自己定个定时器去翻它 ——
  /// 那份"什么时候该看"的口径就长到界面里去了（而它一漏，表现是列表看着看着不再更新）。
  final ValueNotifier<List<FnthinkPairRequest>> _pairRequests =
      ValueNotifier<List<FnthinkPairRequest>>(const []);

  /// 待确认列表的数据源（页面 `ListenableBuilder` 挂它，不自己 poll、也不自己数）。
  Listenable get pairRequestsListenable => _pairRequests;

  /// 页面上那张待确认列表的数据源（不在这里判断过期：过期由服务端裁，下一轮 poll 就不带回来了）。
  List<FnthinkPairRequest> get pendingPairRequests => _pairRequests.value;

  /// 最近一轮 poll 看到的、**本机发起过**的配对请求（含终态，T110 第二面）。
  ///
  /// 与上面那一份共用同样的三条纪律（只在 `ok` 轮更新、`ValueNotifier` 让后台那笔账自己上界面、
  /// 不在这里判过期），差别只有一个主语：那一条是"别人等我答"，这一条是"我在等别人答"。
  ///
  /// ⚠ 这一份**不落盘**：服务端把终态记录留到该请求的 TTL 到期为止（引用的是口令那一个 TTL，
  ///   契约 `pairRequest.ttlSecondsFrom`），之后剪掉。所以重启后这张表是空的，那**不等于**
  ///   "没发起过" —— 界面在空列表时不画这一格、也不说"没有被拒过"，它什么都不说。
  final ValueNotifier<List<FnthinkSentPairRequest>> _sentPairRequests =
      ValueNotifier<List<FnthinkSentPairRequest>>(const []);

  /// 「我发起过的配对请求」那张表的数据源（页面挂它，不自己 poll、也不自己数）。
  Listenable get sentPairRequestsListenable => _sentPairRequests;

  List<FnthinkSentPairRequest> get sentPairRequests => _sentPairRequests.value;

  /// 本机发起、对面**还没给结论**的那几条（入口行那句"还在等 N 条"的出处，T110 ④）。
  ///
  /// ⚠ T116 起它数的是**与「我发起过的配对请求」那一格同一个来源**（`outgoingPairRequests`）：
  /// 那句话与那张卡若是两处各数一遍，"入口行说 2、进去 3 行"就是必然，而它没人会报错。
  int get outgoingPairRequestsWaiting => outgoingPairRequests.length;

  /// 等本机答复的那几条的条数（T110 ④：新请求不许静默等着）。空列表时页面**不画那一格**，
  /// 所以这个数与那张卡片是同一个来源、同一个时刻 —— 不是两处各数一遍。
  int get pendingPairRequestCount => _pairRequests.value.length;

  /// 本机那一份配对请求账（`fnthink_pair_requests`）的缓存（T116）。
  ///
  /// 为什么读口挂在这里而不是让页面自己开表：与 [loadRemoteExecutions] 同一条理由 ——
  /// 「页面不自己取货、不自己开表」（`fnthink_receive_wiring_test` 里钉的就是它）。
  /// 为什么还要缓存一遍而不是每次现查：这三张卡与入口行那句计数读的是**同一份**，
  /// 各查一次就会出现"入口行说 2、进去 3 行"，而那需要三处同时改错才会一致。
  final ValueNotifier<List<FnthinkPairRequestRecord>> _pairLedger =
      ValueNotifier<List<FnthinkPairRequestRecord>>(const []);

  /// 那三张卡的数据源（页面挂它，不自己读库、也不自己 poll）。
  Listenable get pairLedgerListenable => _pairLedger;

  /// 用户删掉的配对请求 id（R356）：`_storeRound` 见到它们就跳过，
  /// 免得服务端每轮重发的终态记录把刚删掉的历史写回来。
  final Set<String> _dismissedPairRequestIds = <String>{};

  /// 已删 id 的一次性装载（只读一次偏好，之后走内存集合）。
  Future<void>? _dismissedLoader;

  /// 「我发起过的配对请求」那一格：`out` 档里**还没结论**的那些。
  ///
  /// 两个来源合成一份（按 id 去重，账本优先）：落库那一路是唯一作者，而内存那份是
  /// 装配缺件／写库失败时的兜底 —— 少了兜底，"这台没接落库链路"会表现成"你没发起过任何请求"。
  List<FnthinkPairRequestRecord> get outgoingPairRequests =>
      _outgoingUnsettled();

  /// 「配对历史」那一格：两个主语合起来、**已有结论**的那些。
  ///
  /// 判据是 `changedAt > 0`（见 [FnthinkPairRequestRecord.settled]），不在这里再比一遍状态词。
  List<FnthinkPairRequestRecord> get pairRequestHistory =>
      List.unmodifiable(_pairLedger.value.where((r) => r.settled));

  List<FnthinkPairRequestRecord> _outgoingUnsettled() {
    final byId = <String, FnthinkPairRequestRecord>{};
    for (final row in _pairLedger.value) {
      if (row.outgoing && !row.settled) byId[row.requestId] = row;
    }
    for (final sent in _sentPairRequests.value) {
      if (sent.state != FnthinkPairRequestState.pending) continue;
      byId.putIfAbsent(sent.requestId, () => pairRecordFromSent(sent));
    }
    final rows = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(rows);
  }

  /// 把那一份账重读进来。**读失败留上一份，不清空**：一次读不动不等于"没发生过"，
  /// 把缓存抹掉会让三张卡同时消失，而屏幕上一个字节都没变的那台设备其实什么都没丢。
  Future<void> reloadPairLedger() async {
    final load = loadPairRequests;
    if (load == null) return;
    try {
      _pairLedger.value = await load();
    } catch (e) {
      debugPrint('[fnthink] 配对账重读失败，保留上一份：$e');
    }
  }

  /// 首次用到已删集时从偏好装一次；读失败只留日志，不挡本轮落账。
  Future<void> _ensureDismissedPairRequestsLoaded() {
    return _dismissedLoader ??= () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        _dismissedPairRequestIds.addAll(
          prefs.getStringList(kFnthinkDismissedPairRequestsKey) ?? const [],
        );
      } catch (e) {
        debugPrint('[fnthink] 读已删配对请求 id 失败（本次先只按内存记）：$e');
      }
    }();
  }

  /// 把用户删掉的 id 记进集合并落盘：`_storeRound` 靠它跳过下一轮重发回来的终态记录。
  Future<void> _dismissPairRequests(Iterable<String> requestIds) async {
    await _ensureDismissedPairRequestsLoaded();
    var added = false;
    for (final id in requestIds) {
      if (id.isNotEmpty && _dismissedPairRequestIds.add(id)) added = true;
    }
    if (!added) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        kFnthinkDismissedPairRequestsKey,
        _dismissedPairRequestIds.toList()..sort(),
      );
    } catch (e) {
      debugPrint('[fnthink] 已删配对请求 id 没落盘（重启前仍会被压住）：$e');
    }
  }

  /// 删一条配对请求记录并刷新账本缓存（R354：设备页历史长按删除）。
  ///
  /// 写后重读走 [reloadPairLedger] 唯一读口，不在页面里自己剪列表；
  /// 删除失败（抛异常）会把异常交回调用方，由页面说"没删成"，同时保留上一份账。
  /// 删掉的 id 记进已删集（R356）：服务端 `sentPairRequests` 下一轮还会重发含终态的列表，
  /// 不压住就会被 `_storeRound` 当场写回来。
  Future<int> deletePairRequestRecord(String requestId) async {
    final delete = deletePairRequest;
    if (delete == null) return 0;
    final removed = await delete(requestId);
    if (removed > 0) await _dismissPairRequests(<String>[requestId]);
    await reloadPairLedger();
    return removed;
  }

  /// 批量删配对请求记录并刷新账本缓存（R354：多选删除）。
  /// 空列表不发空 `IN ()`、不触发重读；删掉的 id 同样记进已删集（R356）。
  Future<int> deletePairRequestRecords(Iterable<String> requestIds) async {
    final delete = deletePairRequests;
    if (delete == null) return 0;
    final ids = requestIds.toSet().toList(growable: false);
    if (ids.isEmpty) return 0;
    final removed = await delete(ids);
    if (removed > 0) await _dismissPairRequests(ids);
    await reloadPairLedger();
    return removed;
  }

  /// 清空本机配对历史并刷新缓存（R354：全部清空；R356 只清已结论行）。
  ///
  /// 只动 `fnthink_pair_requests` 里已落结论的行（`changed_at > 0`），不碰仍待确认的记录
  /// 与已配对名单 `fnthink_peers`。清掉的历史 id 记进已删集，否则下一轮 poll 重发
  /// 含终态的发出请求时，`_storeRound` 会把它们重新写回表里。
  Future<int> clearPairRequestLedger() async {
    final clear = clearPairRequests;
    if (clear == null) return 0;
    await reloadPairLedger();
    final settledIds = _pairLedger.value
        .where((r) => r.settled)
        .map((r) => r.requestId)
        .toList(growable: false);
    final removed = await clear();
    if (removed > 0) await _dismissPairRequests(settledIds);
    await reloadPairLedger();
    return removed;
  }

  /// 写一条再看一眼整份账。**唯一的一个写口**（发起／每一轮／本机答复三处都走这里）：
  /// 三处各写各的 `storePairRequest` 迟早有一处忘了顺手刷新，表现是"点了同意，
  /// 那一行还挂在待处理里"。
  Future<void> _notePairRequest(FnthinkPairRequestRecord record) async {
    final store = storePairRequest;
    if (store == null) return;
    try {
      await store(record);
    } catch (e) {
      debugPrint('[fnthink] 配对账没落下去：$e');
      return;
    }
    await reloadPairLedger();
  }

  /// 一轮的账 → 落库。两个主语各一条路径，共用 [pairRecordFromSent]／[pairRecordFromIncoming]
  /// 那两个转换（列名与主语只在那两处定一次）。
  ///
  /// 用户删掉的 id（R356）跳过落库：服务端 `sentPairRequests` 每条 poll 都回含终态的发出请求，
  /// 不跳过就会把刚删掉的历史写回来。`_promoteApprovedPeer` 仍照走（名单升格不是历史）。
  Future<void> _storeRound(FnthinkLoopReport report) async {
    await _ensureDismissedPairRequestsLoaded();
    for (final sent in report.sentPairRequests) {
      if (!_dismissedPairRequestIds.contains(sent.requestId)) {
        unawaited(_notePairRequest(pairRecordFromSent(sent)));
      }
      unawaited(_promoteApprovedPeer(sent));
    }
    for (final incoming in report.pairRequests) {
      if (_answeredRequestIds.contains(incoming.requestId)) continue;
      if (_dismissedPairRequestIds.contains(incoming.requestId)) continue;
      unawaited(_notePairRequest(pairRecordFromIncoming(incoming)));
    }
  }

  /// 对面已经同意的那一条请求 ⇒ 把那一台升格成本机名单里的一行（T130 片3「互见」的那一半）。
  ///
  /// 为什么不需要新协议字段：这一行要的四个读数本机手上都有 —— 地址码就是发起时自己填的那个
  /// `target`，档位是自己请求的那一档，时刻是 `sentPairRequests` 的 `at`，出处是那条请求的 id。
  /// 没有出处的只有**对面的公钥**：那一面的投影只回状态与时刻（`requesterPublicKey` 住在对面
  /// 那一侧），所以这一发带的是**空读数**，而名单的咽喉认得它（[FnthinkPeerWrite.alreadyPresent]）：
  /// 已有那一行时**授权那几格一个字都不动**，也不会把"发现换钥"那道闸判成换钥。
  /// ⚠ 片3 起这一发同时带着对面的自报名（`peerName`）：那一格不是授权，咽喉允许它被非空读数刷新，
  ///   而"本机自己勾过的档位与逐条清单不许被覆盖"那条承诺一字未改。
  ///
  /// ⚠ 这一行是**对面被允许往本机投**那一段的本机镜像，不是"本机点过同意"：服务端双写过去时
  /// 清单恒空（契约 `reverseGrantItems=empty`），所以本机的 apply 段本来就只能放 L1。
  /// 档位那一格写的是本机**发起时请求的那一档** —— 答复里的 `grantedLevel` 只回给点头那一台，
  /// 这一面拿不到，因此它可能比服务端实际写的更宽或更窄：它只用于显示与"这一行能不能撤"，
  /// 真正判"这一投准不准"的是服务端收单那一步（契约 `enforcedAt` = server-intake）。
  ///
  /// ⚠ 屏幕上看见这一行要等**下一次重读名单**（进页、答复之后、撤销之后都会重读）：升格挂在
  ///   后台那一轮上，而名单是页面进页时读的那一份。这里不另加一条 listenable —— 那一行晚出现
  ///   几秒不等于没出现，而多加一条"谁都会通知"的口径就要多一处"什么时候不许通知"。
  Future<void> _promoteApprovedPeer(FnthinkSentPairRequest sent) async {
    if (sent.state != FnthinkPairRequestState.approved) return;
    final write = recordPeer;
    if (write == null) return; // 这台没接落库链路：与"本机点同意"那一发同一个口径，不另说一句
    try {
      await write(
        FnthinkPeer(
          peerAddress: sent.target,
          publicKey: '',
          level: sent.level,
          grantedAt: sent.statusAt,
          requestId: sent.requestId,
          // 对面自报的名字（T128 片3）：这一面的投影里那一格取的就是 `target` 的读数。
          // 空串是合法的（它没登记过名字），咽喉会因此一个字都不写 —— 不是抹掉已有的。
          peerName: sent.peerName,
        ),
      );
    } catch (e) {
      // 升格没成不影响"我发起的那条已同意"那一行（那是另一张账），也不影响收件：
      // 本机名单少一行只是看不见，服务端那一行才是判据。说破一次，不重试。
      debugPrint('[fnthink] 配对名单没升格这一台：$e');
    }
  }

  /// 这一台**已经答复过、且服务端已经结掉**的请求 id。
  ///
  /// 为什么需要它：一次 poll 可能在用户点下同意**之前**就出发了，它的回信里那条还在 ——
  /// 落地的时刻晚于答复，`_noteRound` 就会把已经答复的那一条重新画回去（幽灵行）。
  /// 用户对着一条看不见的旧账再点一次，换来的是一句与"口令错"同形的 403。
  /// 这份名单只挡"本机答过的这一条"，不改服务端那份真相：下一轮如果没有它，本来就不该有它。
  ///
  /// 这一条被砸过什么（反证 P15）：`_noteRound` 里那层过滤摘掉 ⇒ 红在
  /// 「在途那一轮的旧回信，不会把已答复的那条画回来」；只红那一条，其余照绿 ——
  /// 因为这个形状只在"点击与一次 poll 的往返撞车"时才出现，用例是把那一轮重放出来的。
  final Set<String> _answeredRequestIds = <String>{};

  List<FnthinkPairRequest> _withoutAnswered(
    Iterable<FnthinkPairRequest> incoming,
  ) => List.unmodifiable(
    incoming.where((r) => !_answeredRequestIds.contains(r.requestId)),
  );

  /// 一轮的账 → 本机状态。**唯一的一处实现**：后台循环走 `onRound`，页面上"立即收取"那一下
  /// 走 [receiveOnce]（它调的是 `runOnce`，不经过 `_tick`，所以不会自己响）。两条路共用这一个
  /// 函数，是因为"待确认列表什么时候变"这件事只能有一个口径。
  Future<void> _markLastRound() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        kFnthinkLastRoundAtKey,
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (e) {
      debugPrint('[fnthink] 记录上次收取时刻失败：$e');
    }
  }

  /// 最近一次成功收取的时刻（毫秒）。0 = 从没成功过（新装/一直失败）。
  ///
  /// 读失败也回 0：这一格是自检读数，不是判据 —— 把它抛出去会让整页的
  /// 「下一次自己醒」跟着不画。
  Future<int> lastRoundAt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(kFnthinkLastRoundAtKey) ?? 0;
    } catch (e) {
      debugPrint('[fnthink] 读上次收取时刻失败：$e');
      return 0;
    }
  }

  Future<void> _markPersistFailed(int count) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(kFnthinkPersistFailedKey, count);
    } catch (e) {
      debugPrint('[fnthink] 记录落库失败条数失败：$e');
    }
  }

  /// 最近一轮落库失败的条数。0 = 没有失败（或从没收到过）。
  /// 读失败也回 0：这是"要不要显示警告"的读数，不能反过来让整页起不来。
  Future<int> lastPersistFailed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(kFnthinkPersistFailedKey) ?? 0;
    } catch (e) {
      debugPrint('[fnthink] 读落库失败条数失败：$e');
      return 0;
    }
  }

  void _noteRound(FnthinkLoopReport report) {
    // T196：每一发 poll 的尝试（成功或失败）都留一枚时刻与结论。只写状态与原因，
    // 不写标题/正文；写盘失败只留日志，不许反过来影响收货。
    unawaited(
      markFnthinkPoll(
        atMs: DateTime.now().millisecondsSinceEpoch,
        status: fnthinkPollDiagStatus(report),
      ),
    );
    if (report.status == FnthinkPollStatus.rejectedUnsigned) {
      // 运行中的循环收到 403：服务端已经不认这台（重建过身份 / 设备表被清）。
      // 立刻把"已登记"标记作废 —— 下一次 start 会重登一次，而不是靠用户猜。
      _registeredFor = null;
      unawaited(
        SharedPreferences.getInstance().then(
          (prefs) => prefs.remove(kFnthinkRegisterMarkerKey),
        ),
      );
    }
    if (report.status == FnthinkPollStatus.ok) {
      _pairRequests.value = _withoutAnswered(report.pairRequests);
      // 另一面（T110）同一条纪律：失败的那一轮不产生判断，所以不清空这一份 —— 一次抖动之后
      // 把"我发起的那条被拒了"从屏幕上抹掉，用户读到的是"这条没发生过"。
      _sentPairRequests.value = report.sentPairRequests;
      // 同一轮的账顺手落库（T116）：终态**只在这一刻**才既看得见又留得住 ——
      // 服务端下一次建新请求时就把过了 TTL 的终态记录剪了。
      unawaited(_storeRound(report));
      // T176：最近一次成功收取的时刻。失败不覆盖它 —— 自检要回答的是
      // "上一次真的拿到货是什么时候"，不是"上一次尝试是什么时候"。
      unawaited(_markLastRound());
      // P0：这一轮有几条没落进收件表。与"成功收取时刻"同一条链路落盘，
      // 页面读它来决定要不要显示"可能丢失"的警告。
      unawaited(_markPersistFailed(report.persistedFailed));
    }
    // 失败的那一轮同样要续排：transportError / 429 说明"这一路还活着，只是这次没取到"，
    // 停在这儿等于"一次网络抖动就把这台永久叫醒的机会弄没了"。
    _presence(keepAwake: true);
  }

  /// 把"要不要醒"交给平台层。**不等、也不抛**：这是每轮的副作用，
  /// 让它失败把收货循环拖住，是拿主路给旁路陪葬。失败留一行日志，而已排上的那次仍会响。
  ///
  /// [afterSeconds] 只在"注册被限流"那一档非空（T139 ①）：那是一次**一次性**退避
  /// （睡到服务端说能再来的那一刻），不是第二份节奏 —— 到点那一轮之后，节奏照旧回到契约。
  void _presence({required bool keepAwake, int? afterSeconds}) {
    final hook = presenceNotice;
    if (hook == null) return;
    unawaited(
      hook(keepAwake: keepAwake, afterSeconds: afterSeconds).catchError((
        Object e,
      ) {
        debugPrint('[fnthink] 续排闹钟没送到（keepAwake=$keepAwake）：$e');
      }),
    );
  }

  /// 从系统授权页回来时重排一次闹钟（T140 (b) ④ 的尾巴）。
  ///
  /// 精确闹钟的授权是系统那一侧的事实，而**已经排出去的那颗闹钟仍按旧精度走**：
  /// 用户刚把授权打开/收回，真正生效要等下一轮重排。`startIfEnabled()` 对已在跑的
  /// 循环返回 `already-running`，它不会重排 —— 所以在回前台这一格补一次。
  ///
  /// 只在「开关开着 + 同意过中转」时排：这两条不齐时排一颗会唤醒一个不会发请求的引擎。
  /// 契约读不到时什么都不做（间隔只有一个作者，猜一个数就是第二份节奏）。
  Future<void> rearmPresenceAfterAuthorizationChange() async {
    final hook = presenceNotice;
    if (hook == null) return;
    try {
      final contract = await contracts.load();
      final settings = _buildSettings(contract);
      if (!await settings.receiveEnabled) return;
      if (!await settings.hasRelayConsent()) return;
      await hook(keepAwake: true);
    } catch (e) {
      // 重排失败不改变屏幕上的结论：那颗旧闹钟仍在，下一轮照旧会重排。
      debugPrint('[fnthink] 授权变更后重排闹钟没做成：$e');
    }
  }

  bool get isRunning => _loop?.isRunning ?? false;

  /// 在途那一轮已经多久**没有任何进展**（毫秒）。0 = 没有在途轮。
  ///
  /// 服务引擎的 60 秒同步读它：超过看门狗预算（[roundStuckBudget]）就请原生重建引擎 ——
  /// 原生只看心跳（`alive` 每 60 秒无条件报），判不出"引擎活着、收货链卡死"这种形状。
  int get roundStuckForMs => _loop?.stuckForMs ?? 0;

  /// 看门狗预算。null = 这台没接看门狗（裸循环 / 老装配）。
  Duration? get roundStuckBudget => _loop?.roundStuckBudget;

  /// 按当前设置决定要不要开始。已经在跑就是幂等 ——
  /// 两个循环读同一条队列的表现是同一条 ack 两次、未读数上下跳。
  Future<FnthinkStartResult> startIfEnabled() async {
    if (isRunning) {
      // 心跳跟着"循环在跑"走，不跟着 isolate 走：循环若曾停过又在这里续上，
      // 心跳也必须重新开始，否则服务引擎会一直以为 UI 还在收货。
      if (!fnthinkBackgroundIsolate) startFnthinkUiHeartbeat();
      return (started: true, reason: 'already-running');
    }

    final resolved = await _resolveSpec(requireEnabled: true);
    if (resolved.reason != null) {
      if ((resolved.retryAfterSeconds ?? 0) > 0) {
        // T139 ①：注册被限流 ⇒ **复起链不许死**。退避到服务端给的那一刻
        //（`Retry-After` 原话，不自己拍常量），到点那一轮重新尝试登记。
        // 旧写法走到 `_presence(keepAwake: false)` 把闹钟撤了 —— 限流一次，
        // 这台就再也不自己醒，表现正是"很久不自动恢复、只能手动重开"。
        _presence(keepAwake: true, afterSeconds: resolved.retryAfterSeconds);
      } else {
        // 起不来就顺手撤掉闹钟：留着它，被杀之后那一轮会起引擎、签不出名、什么也不动 ——
        // 白耗一次唤醒与流量，而界面上写着"收货是关着的"。撤掉才是与开关一致的状态。
        _presence(keepAwake: false);
      }
      return (started: false, reason: resolved.reason!);
    }

    final loop = _loopFactory(resolved.spec!);
    _loop = loop;
    loop.start();
    // T181 B：循环一开就把常驻轮询档打开，不要等第一轮跑完（否则第一颗
    // 20 秒的 Timer 还是按旧节奏排的）。
    _presence(keepAwake: true);
    // UI 心跳 = "UI 这台引擎的收货循环在跑"。服务引擎里（背景 isolate）不写。
    if (!fnthinkBackgroundIsolate) startFnthinkUiHeartbeat();
    debugPrint('[fnthink] 收货循环已启动 → ${resolved.spec!.baseUri}');
    return (started: true, reason: 'started');
  }

  /// 「能不能发这一发」的那串前置判定，**只有一份**：`startIfEnabled` 与
  /// [publishPairingCode] 用的是同一批事实（契约 → 服务地址 → 本机地址码 → 签名能力）。
  ///
  /// 顺序本身是判据：契约先于设置（设置项的默认值要从契约读），设置先于签名探测
  /// （关着的时候不该去向 KeyStore 要一次签名能力 —— 那是把"这个功能没开"变成
  /// "系统在后台悄悄动钥匙"）。
  ///
  /// `requireEnabled` 是这两条路唯一的差别：**挂口令不要求总开关开着**。配对是接收的前置，
  /// 不是它的后果；用开关挡住挂口令，用户就没有第二条路把两台设备连起来了。
  /// [retryAfterSeconds] 只在"注册被限流"这一档非空（T139 ①）：它是服务端
  /// `Retry-After` 的原话，退避重试按它排，调用方不许自己拍一个常量。
  Future<({FnthinkLoopSpec? spec, String? reason, int? retryAfterSeconds})>
  _resolveSpec({required bool requireEnabled}) async {
    final FnthinkContract contract;
    try {
      contract = await contracts.load();
    } on FnthinkContractUnavailable catch (e) {
      return (
        spec: null,
        reason: 'contract-unavailable: ${e.reason}',
        retryAfterSeconds: null,
      );
    }

    final settings = _buildSettings(contract);
    if (requireEnabled && !await settings.receiveEnabled) {
      return (spec: null, reason: 'disabled', retryAfterSeconds: null);
    }

    final Uri baseUri;
    final String addressCode;
    try {
      baseUri = await settings.baseUrl;
      // spec 是**启动那一刻的快照**：`baseUri` 与 `addressCode` 都在这里定一次型，之后循环就带着它跑。
      // 所以半途改这两样都必须重启才生效（页面上那两处改动的调用点都按这条写了重启）：
      // 换码不重启 ⇒ 刚签出去的那一发 target 与本轮要 ack 的那条不是同一台设备；
      // 换地址不重启 ⇒ 屏幕上写着新地址，而货还在从旧地址取（两边都"看起来没反应"）。
      // 这里刻意不做"监听设置变化自动重启"：那会把"谁改了它"这件事从页面上抹掉。
      addressCode = (await _buildCredentials(
        contract,
      ).ensureAddressCode()).value;
    } on FnthinkSettingsInvalid catch (e) {
      return (
        spec: null,
        reason: 'settings-invalid: ${e.reason}',
        retryAfterSeconds: null,
      );
    } on FnthinkCredentialCorrupted catch (e) {
      return (
        spec: null,
        reason: 'credential-corrupted: ${e.reason}',
        retryAfterSeconds: null,
      );
    }

    // 同意门（T56）：**没有一次性显式同意 ⇒ 一个字节都不许离机**。它排在本地那几件之后、
    // 签名探测与自登记之前 —— 前面全是本机事实（服务地址对不对、地址码能不能算出来），
    // 用户该先听到那些可自己修的结论；**第一个真正会离开这台设备的东西是后面那两步**
    // （注册要发 /register、之后每轮 poll），所以门就按在这前面。
    // ⚠ 配对/端点那条路 `requireEnabled: false`，但**同样要过这道门** —— 它们全都经服务器，
    // 「接收关着」只是不收货，不代表同意把内容交给服务器中转。
    if (!await settings.hasRelayConsent()) {
      return (spec: null, reason: 'not-consented', retryAfterSeconds: null);
    }

    if (!await signer.probe()) {
      return (
        spec: null,
        reason: 'signing-unavailable',
        retryAfterSeconds: null,
      );
    }

    final spec = FnthinkLoopSpec(
      contract: contract,
      baseUri: baseUri,
      addressCode: addressCode,
      signer: signer,
      persist: persist,
      display: display,
      recordAck: recordAck,
      recordDelivery: recordDelivery,
      // 片3c：远程指令判定那一格（null = 这台没装远程执行 ⇒ 照常当通知）。
      onCommand: onCommand,
      // P1-1：落库失败扣队列 / 开跑前重试队列（两格同源，都来自 DI 里那个队列实例）。
      onPersistFailed: onPersistFailed,
      beforeRound: beforeRound,
      // B70：「弹过没有」的读与写。漏接时循环按「已呈现」处理 —— 不重复响，但
      // 重试队列补回来的那条也不会补弹（装配守卫钉这两格）。
      displayedAtOf: displayedAtOf,
      markDisplayed: markDisplayed,
      // 后台那几轮也要有人记账：只有页面"立即收取"那一条接了 `_noteRound`，
      // 待确认列表就会变成"点了按钮才有人来"，而开关开着时它本来就是自动在收的。
      onRound: _noteRound,
    );

    // 自登记排在**最后一步、且在交出 spec 之前**：它是本机与服务端之间那条关系的开端，
    // 而这一发之后的每一发都要求它已经成立（#177）。失败要说出原因，不能放行 ——
    // 放行的表现是"下一发又换回一句同形的 403"，那正是这次要修的东西。
    final registerReason = await _ensureRegistered(spec);
    if (registerReason != null) {
      return (
        spec: null,
        reason: registerReason.reason,
        retryAfterSeconds: registerReason.retryAfterSeconds,
      );
    }

    return (spec: spec, reason: null, retryAfterSeconds: null);
  }

  /// 本机在服务端那一行（自登记）。返回 null = 可以继续；否则是要交给界面的一句话原因
  /// 加（仅限流那一档）服务端给的重试等待秒数。
  ///
  /// 三档处置（这一档的判据来自"哪一种是暂时的"）：
  ///  - **成功** ⇒ 记下这个（服务器地址 + 地址码）组合，本进程不再重复登记；
  ///  - **被拒**（`rejectedUnsigned`，以及限流 429）⇒ **拦住**并原话回报。前者是"服务端
  ///    不认这台"（地址码换过钥匙、或根本还没登记上），继续发只是白换一句同形的 403；
  ///    后者是"等一会再来"，此刻继续发是把额度烧掉。
  ///  - **其余**（传输失败、时间没校准、nonce 撞了、5xx）⇒ **不记、也不拦**：这些下一次
  ///    会变好，而拦住它们会连带把"被杀之后的复起"链条停掉（开始循环失败会撤闹钟）——
  ///    拿一次网络抖动的代价去换"这台再也不自己醒"，比它要修的问题更坏。
  ///
  /// ⚠ T139 ①：429 与 `rejectedUnsigned` 虽然同在"拦住"那一档，**后果必须分开**——
  /// 限流是"服务端说了什么时候能再来"（Retry-After 原话带出去，复起链照排），
  /// 不认这台是"再敲也是那句话"（闹钟该撤）。把两者并成一句 `register-failed: …`
  /// 就会出现真机上那个现场：限流一次 ⇒ 闹钟被撤 ⇒ 这台再也不自己醒。
  Future<({String reason, int? retryAfterSeconds})?> _ensureRegistered(
    FnthinkLoopSpec spec,
  ) async {
    final hook = registerDevice;
    // 没装配（钩子留空）：本进程不做这一步。生产装配由守卫看着 —— 这一行不能自己
    // 变成"静默跳过"，所以守卫钉的是 DI 里那一行在不在。
    if (hook == null) return null;
    // T180：标记里带上公钥指纹 —— 换钥匙必须重登（服务端按表里那把验签），
    // 而换服务器/换地址码本来就会换 key。读不到公钥时指纹退化成空串，
    // 仍能把"换了地址码/服务器"分开；真实身份由签名那一发证明。
    final publicKey = await spec.signer.publicKey();
    final key =
        '${spec.baseUri}|${spec.addressCode}|'
        '${fnthinkPublicKeyFingerprint(publicKey ?? '')}';
    if (_registeredFor == key) return null;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(kFnthinkRegisterMarkerKey) == key) {
      // 冷启动 / 后台 isolate：上一进程已经登记过，这一发不发。
      _registeredFor = key;
      return null;
    }

    final FnthinkRegisterResult result;
    try {
      result = await hook(spec);
    } catch (e) {
      // 钩子自己抛（真实现里是构造期 / 传输层的异常）：这与"服务端拒了"是两种事实，
      // 但都不该被咽掉 —— 咽掉的结果是 `_resolveSpec` 交出 spec，而后面每一发都 403。
      return (
        reason: 'register-failed: ${e.runtimeType}',
        retryAfterSeconds: null,
      );
    }
    if (result.ok) {
      _registeredFor = key;
      // 落盘标记：下一次冷启动/后台 isolate 不再重登。写失败不是功能失败 ——
      // 最坏是下一次又登一遍（与旧行为一致），不为此拦住收货。
      try {
        await prefs.setString(kFnthinkRegisterMarkerKey, key);
      } catch (e) {
        debugPrint('[fnthink] 登记标记写入失败（下次会重登一次）: $e');
      }
      return null;
    }
    const blocking = {
      FnthinkPollStatus.rejectedUnsigned,
      FnthinkPollStatus.rateLimited,
    };
    if (!blocking.contains(result.status)) return null;
    if (result.status == FnthinkPollStatus.rejectedUnsigned) {
      // 服务端不认这台 ⇒ 标记不可信（它可能重建过身份、或设备表被清）。清掉，
      // 下一次 start 会重新登记；不清的话这一台会永远停在"本地以为登记过了"。
      _registeredFor = null;
      try {
        await prefs.remove(kFnthinkRegisterMarkerKey);
      } catch (_) {}
    }
    // 日档与分钟档说不同的话：日档不该把十几小时抄成倒计时（T180）。
    final baseReason = result.reason ?? result.status.name;
    final reason = result.quotaWindow == 'day'
        ? 'rate-limited-day:${result.retryAfterSeconds ?? 0}'
        : baseReason;
    return (
      reason: 'register-failed: $reason',
      retryAfterSeconds: result.retryAfterSeconds,
    );
  }

  /// 把页面已经在本机挂好的那枚口令**发到服务器**（T42「添加设备」的网络那一半）。
  ///
  /// 为什么这一步值得单独存在：本机 prefs 里写过 ≠ 服务器认得它。对端扫屏幕上那串去
  /// `/pair`，服务器只会回"口令不存在"，而这一台界面上还挂着「已挂出 5 分钟」——
  /// 那是界面替一件没发生的事作保。返回值带 `expiresAt` 才算"服务器收下了"。
  ///
  /// ⚠ 一次性用完就 `dispose`：这一发是用户点了才发的，不像循环那样需要一个长期客户端。
  ///
  /// 这一条被砸过什么（报告在本地 outputs/_publish_falsify.report.txt，按约定不入库）：
  ///  - `requireEnabled` 改成 true ⇒ 红在「开关关着也挂得出去」；
  ///  - 挂口令时顺手 `_loopFactory(...)..start()` ⇒ 红在同一条的 `isRunning` 那半；
  ///  - 前置失败不早退（`if (resolved.reason != null)` 摘掉）⇒ 红在「一句都没离机，且各有各的原话」；
  ///  - 在这里直接 `FnthinkReceiverService(...)` 构造第二份 ⇒ 红在装配守卫「构造只有一个出处」；
  ///  - 服务层那道"签不出来就不发"的闸摘掉 ⇒ 红在「一个字节都不离机」（见 `FnthinkReceiverService.pairArm`）。
  Future<FnthinkPairArmResult> publishPairingCode(String pairingCode) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkPairArmResult(
        status: FnthinkPollStatus.failed,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.pairArm(pairingCode: pairingCode);
    } finally {
      service.dispose();
    }
  }

  /// 非浸入探针（T106 片②）：问服务端「本机到 [peer] 这条路还立不立得住」。
  ///
  /// 与 [publishPairingCode] 同一条口径：`requireEnabled: false` —— 这一发**不是收货**，
  /// 它问的是"这台往那台投的链还在不在"，与收取总开关无关；用开关挡住它，用户就会看到
  /// 一条正在转发的通道徽标恒为「从未探测」。用完即 `dispose`（同那一条：用户/系统触发的一发，
  /// 不像循环那样需要长期客户端）。
  ///
  /// ⚠ 前置失败（没契约 / 地址非法 / 没同意中转 / 没自登记）一律以 `ready == null` 返回，
  /// **不折算成"路断了"**：那几种是"本机这一发没出去"，与"对面那条链不在"是两件事，
  /// 而健康度那一格只该记后者（前者的红来自"探测调用本身没成"，归调用方的重试口径管）。
  Future<FnthinkProbeResult> probePeer({required String peer}) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkProbeResult(
        status: FnthinkPollStatus.failed,
        reason: resolved.reason,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.probe(peer: peer);
    } finally {
      service.dispose();
    }
  }

  /// 拿对端的地址码 + 那枚一次性口令去配对（#176 的 B 侧，页面上「配对另一台设备」那一格）。
  ///
  /// 与 [publishPairingCode] 同一条口径：`requireEnabled: false` —— **接收开关关着的时候
  /// 恰恰最想把配对做掉**（先把关系建好再翻开开关），把它挡在开关后面等于让用户先去设置里
  /// 绕一圈。前置失败（没契约 / 地址非法 / 没同意中转 / 签不出来 / 没自登记）一律不早退成
  /// "服务器拒了"：那五句各有各的原话，而网络一直是好的。
  ///
  /// ⚠ 成功也不代表"配上了"：服务端 `pairing.autoApprove=false`，这一发只让**对面那台**多出一条
  /// 待确认。界面上要说的是结论那句"已提交，等对方确认"，不是"配对成功"。
  ///
  /// ⚠ 内核在**离机之前**拦下的那一类（target 空 / 填了自己的地址码 / 载荷名单与契约不合）走的是
  ///   `ArgumentError`，不是网络失败。这里把它收成一个 `failed` 结果并原样带上内核那句话：
  ///   让它穿透到页面，症状是"点了配对以后屏幕上什么都没有"（而用户其实只是把本机地址码粘错了格子），
  ///   而折叠成"服务器拒了"更糟 —— 那一发一个字节都没出去，服务器根本不知道有这回事。
  ///   判据仍然只在 `pairFields` 一处：这里不重判，只接住它抛的那一句。
  Future<FnthinkPairResult> pairWithDevice({
    required String targetAddressCode,
    required String pairingCode,
    required String level,
  }) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkPairResult(
        status: FnthinkPollStatus.failed,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      final result = await service.pair(
        targetAddressCode: targetAddressCode,
        pairingCode: pairingCode,
        level: level,
      );
      // **发出去的那一刻就落账**（T116 第一条）。不等下一轮 poll、不等服务端那条
      // `sentPairRequests` 读口上线：那一条要求重新部署 `server/` + 契约，而"我发没发过
      // 这一发"是本机亲眼的事，本机不该因为服务器是旧版就把它忘掉。
      // ⚠ 没有 id 就不落：主键是服务端那个 id，拿地址码+时刻凑一个会让下一轮 poll 带回来的
      //   同一条长出第二行（两条都在屏上，用户读成"我发了两次"）。
      final id = result.requestId;
      if (result.ok && id != null && id.isNotEmpty) {
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        await _notePairRequest(
          outgoingPairRequest(
            requestId: id,
            target: targetAddressCode,
            level: level,
            status: result.requestStatus ?? '',
            // 发起这一发服务端没给 createdAt，本机先按"我看见的那一刻"记；
            // 下一轮 poll 带回服务端那份就被覆盖（同一件事的更准出处，不是第二个口径）。
            createdAt: now,
            expiresAt: result.expiresAtMs ?? 0,
            updatedAt: now,
          ),
        );
      }
      return result;
    } on ArgumentError catch (e) {
      return FnthinkPairResult(
        status: FnthinkPollStatus.failed,
        reason: 'refused-before-send: ${e.message}',
        signedWhileUncalibrated: false,
      );
    } finally {
      service.dispose();
    }
  }

  /// 答复一条配对请求（页面上"同意 / 拒绝"那两下），并把结果落到本机名单。
  ///
  /// 三个决定都在这里做，**都不交给页面**，理由是同一条：让 UI 传字符串等于把协议词表抄进界面。
  ///  - **答复词**从契约取（`pairConfirm.decisions` / `approveDecision`）。名单里若冒出第三个词，
  ///    这里直接抛，而不是猜哪个算"拒绝"。
  ///  - **档位**也从契约取：`grantableLevel(对方要的那一档)` —— 高于封顶（今日 L2）就压到封顶，
  ///    因为 L3 要锁屏/生物认证，而这一发来自远程、服务端看不见屏幕前的人。发一个必被拒的档位
  ///    只换回一句与"口令错"同形的 403；压完由界面把两个值都说出来（显示的是服务端回的
  ///    `grantedLevel`，不是用户点的那一档）。对方报的档位不在词表里 ⇒ 同意**不发**（那等于给一个
  ///    没人请求过的档位）；拒绝照发封顶那一档 —— 拒绝不写任何授权，服务端只是要求这个键存在，
  ///    而一条消不掉的畸形请求会一直挂在待确认栏里。
  ///  - **本机名单那一行**只在"同意 + 服务端认了 + 服务端说了记到哪一档"之后才写。
  ///
  /// 与挂口令同样：**不要求总开关开着**（配对是接收的前置，不是它的后果）。
  ///
  /// 这一片被砸过什么（报告在本地 `outputs/_pairui_falsify.report.txt`，按约定不入库；
  /// P1–P14 全 named + restored）：
  ///  - 封顶不压（`grantableLevel` 原样把 L3 发出去）⇒ 红在「对方要 L3 ⇒ 发出去的是封顶那一档」；
  ///  - 词表外的档位被当成可用 ⇒ 红在「对方报的档位不在词表里」（包内那条红在「词表里没有的档位」）；
  ///  - 名单记成"本机发出去的那一档"⇒ 红在「名单里那一行记的是服务端回的档位」；
  ///  - 失败轮也清空列表 ⇒ 红在「失败的那一轮不清空待确认列表」；
  ///  - `receiveOnce` 里那句记账摘掉 ⇒ 红在「循环已在跑时，手动那一轮带回来的请求也会上账」。
  ///    ⚠ 这条**第一版是假绿**：用例没起循环就点手动收取，走的其实是 `start` 那条会响
  ///    `onRound` 的路，摘掉那句照样全绿 —— 是反证抓出来的，不是读代码读出来的；
  ///  - `onRound: _noteRound` 摘掉 ⇒ 红在「后台那一轮看到的请求会被接住」；
  ///  - `if (!result.ok)` 摘掉 ⇒ 红在「答复没成 ⇒ 那一条还留着」。⚠ 它**证不到"不写名单"**那一半：
  ///    未成的那一发本来就没有可用档位，下面的 `grantedLevel` 检查会先拦 —— 两道闸各管一道，
  ///    所以两条用例各自点名，别把它们合成一条"失败时什么都不做"；
  ///  - DI 漏接 `recordPeer` ⇒ 只有装配守卫「三条副作用都在」红，其余 30 多条全绿
  ///    （"漏接时没人喊"那一族，与 `display`/`recordAck` 同形）。
  Future<FnthinkPairAnswer> confirmPairing({
    required FnthinkPairRequest request,
    required bool approve,
    // 逐条勾选（T134 片3）：由同意屏那张表递进来。缺省空清单是**合法答复**（只给档位），
    // 不是"忘了传" —— 所以这里不拿 `null` 当"没勾"，也不许在下游补默认值。
    List<String> items = const <String>[],
  }) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkPairAnswer(
        result: FnthinkPairConfirmResult(
          status: FnthinkPollStatus.failed,
          reason: resolved.reason,
          signedWhileUncalibrated: false,
        ),
      );
    }
    final spec = resolved.spec!;
    final contract = spec.contract;
    final approved = contract.pairConfirmApproveDecision;
    final others = contract.pairConfirmDecisions
        .where((d) => d != approved)
        .toList();
    if (others.length != 1) {
      // 契约哪天给出第三个答复词时，"拒绝"就不再是一个能猜的东西。宁可炸在这里。
      throw StateError(
        '契约 decisions 里除 "$approved" 之外有 ${others.length} 个词（$others）：'
        '哪个算"拒绝"必须由契约明说',
      );
    }
    final ceiling = contract.pairConfirmLevelCeiling;
    final wanted = contract.grantableLevel(request.level);
    if (approve && wanted == null) {
      return FnthinkPairAnswer(
        result: FnthinkPairConfirmResult(
          status: FnthinkPollStatus.failed,
          reason: 'unknown-level:${request.level}',
          signedWhileUncalibrated: false,
        ),
      );
    }
    // 发出去之前本机先看一眼勾上的那一串（T134 片4）。三种"这一串进不了授权表"的来路
    // —— 词表外的名字、要参数却给了裸名字、参数不成形 —— 都换得到服务端一句 400，
    // 而界面上的表现是"点了同意，什么都没发生"（那一句与"口令错"同形，没人看得出是清单的问题）。
    // 判据与那张表用的是**同一枚**（`grantItemProblem`）：两处各判一次，早晚会一处放行一处拦。
    if (approve) {
      for (final item in items) {
        final problem = grantItemProblem(contract, item);
        if (problem != null) {
          return FnthinkPairAnswer(
            result: FnthinkPairConfirmResult(
              status: FnthinkPollStatus.failed,
              reason: problem,
              signedWhileUncalibrated: false,
            ),
          );
        }
      }
    }
    final service = _serviceFactory(spec);
    // 不在这里把它咽成空再由内核判："我在说不"的那一发里同时递出一份授权"这件事，
    // 页面传错了就该炸在签名之前，而不是悄悄发出去换一句 400。
    final grantedItems = approve ? items : const <String>[];
    final FnthinkPairConfirmResult result;
    try {
      result = await service.pairConfirm(
        requestId: request.requestId,
        decision: approve ? approved : others.single,
        level: wanted ?? ceiling,
        // 逐条勾选（T134 片3 的表 + 片4 的参数级粒度）：这一份来自同意屏那张表里**勾上的整串**
        // （`pairItemRows` 派生行、`grantItemWire` 拼串、`grantItemProblem` 判能不能勾）。
        // ⚠ 空清单**不等于这一档什么都能做**：服务端按
        // `capabilities.itemRequiredFromLevel` 判，从 L2 起逐条项要真实出现在清单里才放行。
        // 老客户端没有这张表 ⇒ 契约 `optionalFields` 让它缺席读成 []，那是降级不是放行。
        items: grantedItems,
        // 全协议唯一一发 target 不是自己：授权给谁，就写给谁。
        counterpart: request.requester,
      );
    } finally {
      service.dispose();
    }
    if (!result.ok) {
      // 没结成 ⇒ 本机一份都不动，列表里那条还留着（可以再答一次，或等它过期）。
      return FnthinkPairAnswer(result: result);
    }
    // 服务端 `consumesRequest`：一条请求只会被答复一次。它已经结掉，这一台就把它从待确认
    // 列表里摘掉 —— 留着那一行等于邀请用户点第二下，而第二下换回的是同形的那句 403。
    _answeredRequestIds.add(request.requestId);
    _pairRequests.value = _withoutAnswered(_pairRequests.value);
    // 本机答复完就把**结论**落进那一份账（T116：「B 同意则该请求转到配对历史并显示已同意，
    // B 拒绝则…显示已拒绝」）。状态词用服务端回的那个（`requestStatus`），不在这里拿
    // 答复词凑：`pairConfirm.decisions` 与 `pairRequest.statuses` 今天字面相同，
    // 那是巧合而不是约定，两张表哪天改一张，这里就会写进一个谁都不认的词。
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _notePairRequest(
      incomingPairRequest(
        requestId: request.requestId,
        requester: request.requester,
        level: request.level,
        status: result.requestStatus ?? '',
        createdAt: request.createdAt ?? 0,
        changedAt: now,
        expiresAt: request.expiresAt ?? 0,
        updatedAt: now,
      ),
    );
    if (!approve) return FnthinkPairAnswer(result: result);

    // 写进名单的那一档**必须是服务端回的那一档**，不是本机发出去的那一档：两端哪天对封顶的
    // 理解漂了，本机这份要跟着服务端走，否则名单显示 L2 而对面实际被限在 L1。
    final granted = result.grantedLevel;
    if (granted == null || !contract.capabilityLevels.contains(granted)) {
      return FnthinkPairAnswer(
        result: result,
        skipped: FnthinkPeerSkip.grantedLevelUnusable,
      );
    }
    final write = recordPeer;
    if (write == null) {
      return FnthinkPairAnswer(
        result: result,
        skipped: FnthinkPeerSkip.storeUnavailable,
      );
    }
    try {
      final wrote = await write(
        FnthinkPeer(
          peerAddress: request.requester,
          publicKey: request.requesterPublicKey,
          level: granted,
          // 本机看到的时刻（服务端另有一份 grantedAt，不回给设备）。名单按它排序，
          // 而"什么时候在这台设备上同意的"本来就以这一台为准。
          grantedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          requestId: request.requestId,
          // 对面自报的名字（T128 片3）：本机这一份是"它说什么"的镜像，与 `alias`（本机起的）
          // 各一列。空串走咽喉那一条"空读数不覆盖"，所以旧服务端不会把已有名字抹掉。
          peerName: request.peerName,
          // T134 片3：本机这一行记的必须是**服务端收下那一份清单**。
          // ⚠ 不镜像的后果不是"名单少一格"：设备侧 apply 段那条逐条判据读的就是本机这份
          //   （`FnthinkPeerService.grantFor(...)` → L3 执行前那一判），服务端认了、本机自己
          //   不认，表现是"对方发过来的命令在本机被静默驳回"，而两侧日志各自都说自己没错。
          items: grantedItems,
        ),
      );
      return FnthinkPairAnswer(result: result, wrote: wrote);
    } catch (e) {
      // 服务端那边已经结了，这不是"配对失败"：报成失败会让人再点一次同意，而那一下会被拒。
      debugPrint('[fnthink] 配对名单落库失败（服务端已认，本机没记）: ${request.requester} $e');
      return FnthinkPairAnswer(
        result: result,
        skipped: FnthinkPeerSkip.writeFailed,
      );
    }
  }

  /// 改一份已配对授权（T174）：先让服务端认，再把本机那一行改成**服务端回的那份**。
  ///
  /// 档位不在这里放开：页面只改逐项清单，档位原样带上（`peer.level`）。契约
  /// `pairGrantUpdate.levelCeilingFrom` 与 pairConfirm 是同一个引用，L3 仍进不来。
  ///
  /// ⚠ 清单先在本机用 `grantItemProblem` 过一遍（与同意屏同一枚判据）：词表外、要参数却
  /// 裸名字、参数不成形都会换回 400，而界面上那一下看起来会像"按了没反应"。
  Future<FnthinkPeerGrantChange> updatePeerGrant(
    FnthinkPeer peer, {
    required List<String> items,
  }) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkPeerGrantChange(
        result: FnthinkPairGrantUpdateResult(
          status: FnthinkPollStatus.failed,
          reason: resolved.reason,
          signedWhileUncalibrated: false,
        ),
      );
    }
    final spec = resolved.spec!;
    final contract = spec.contract;
    for (final item in items) {
      final problem = grantItemProblem(contract, item);
      if (problem != null) {
        return FnthinkPeerGrantChange(
          result: FnthinkPairGrantUpdateResult(
            status: FnthinkPollStatus.failed,
            reason: problem,
            signedWhileUncalibrated: false,
          ),
        );
      }
    }
    final service = _serviceFactory(spec);
    final FnthinkPairGrantUpdateResult result;
    try {
      result = await service.pairGrantUpdate(
        peer: peer.peerAddress,
        level: peer.level,
        items: items,
      );
    } finally {
      service.dispose();
    }
    if (!result.ok) {
      // 服务端没认 ⇒ 本机一个字都不改。屏幕上那份清单就是此刻服务端仍在执行的那份。
      return FnthinkPeerGrantChange(result: result);
    }
    final write = updateGrant;
    if (write == null) {
      // 服务端已认、本机没装配写库：必须说破，否则用户以为改成了而本机判定仍按旧清单。
      return FnthinkPeerGrantChange(
        result: result,
        skipped: FnthinkPeerSkip.storeUnavailable,
      );
    }
    try {
      final wrote = await write(
        peer.peerAddress,
        level: result.level!,
        items: result.items!,
        revision: result.revision,
      );
      return FnthinkPeerGrantChange(
        result: result,
        wrote: wrote,
        skipped: wrote ? null : FnthinkPeerSkip.writeFailed,
      );
    } catch (_) {
      return FnthinkPeerGrantChange(
        result: result,
        skipped: FnthinkPeerSkip.writeFailed,
      );
    }
  }

  /// 把一个发送方从自己的名单里划掉（T31 B 片那一发）。
  ///
  /// 与 [confirmPairing] 同一条前置口径：**不要求总开关开着**。"关掉收货"是这一台不去取，
  /// 而"别再推给我"是另一件事，它在关着的时候也必须能生效 —— 否则用户只能在打开收货的情况下
  /// 才能撤回自己的许可。
  ///
  /// ⚠ 顺序：先撤服务端，服务端认了之后才删本机那一行。反过来做的话，服务端那一发一旦失败，
  /// 本机就再也不显示这一行而授权还在 —— 对面照样推得进来，而屏幕上没有一行解释来源，
  /// 那是"推送静默丢失"里最难发现的一种。
  ///
  /// 这一发被砸过什么（报告在本地 `outputs/_revokepeer.report.txt`，按约定不入库）：
  ///  - **U2** 摘掉 `if (!result.ok)`（撤失败也删行）⇒ 红在「服务端没撤成 ⇒ 本机那一行一个字都不动」；
  ///  - **U3** 把 `ok` 改成要求 `revoked == true`（幂等那半被读成失败）⇒ 红在「revoked:false 也算成」；
  ///  - **U5** 把 `storeUnavailable` 换成 `removeFailed`（两种后果一句话）⇒ 红在「这台没装配删行 ⇒
  ///    storeUnavailable」；
  ///  - **U7** DI 漏接 `removePeer` ⇒ 红在装配守卫「四条副作用都在」与「读与删各只有一个咽喉」；
  ///  - **U6** 服务层那道"签不出来就不发"摘掉 ⇒ **全场仍绿**：协调者的 `_resolveSpec` 先拦住了。
  ///    它是纵深防御，按规矩登记成纵深防御，不登记成"已验证"（同一句话也写在服务层那边）；
  ///  - ⚠ **顺序**（先撤服务端再删行）今日只有行为用例（`steps` 记 `'request'→'remove'`），
  ///    没有单独的植入：把它反过来不是一行能改坏的形状，而 U2 已经从另一侧钉住了同一个事故
  ///    ——「授权还在而来源从屏幕上消失」。
  Future<FnthinkPeerRevoke> revokePeer(FnthinkPeer peer) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkPeerRevoke(
        result: FnthinkPairRevokeResult(
          status: FnthinkPollStatus.failed,
          reason: resolved.reason,
          signedWhileUncalibrated: false,
        ),
      );
    }
    final service = _serviceFactory(resolved.spec!);
    final FnthinkPairRevokeResult result;
    try {
      result = await service.pairRevoke(peer: peer.peerAddress);
    } finally {
      service.dispose();
    }
    if (!result.ok) {
      // 服务端那一头没撤成 ⇒ 本机一份都不动：留着那一行才是此刻的真话（它还在名单里）。
      return FnthinkPeerRevoke(result: result);
    }
    final remove = removePeer;
    if (remove == null) {
      return FnthinkPeerRevoke(
        result: result,
        skipped: FnthinkPeerRemoveSkip.storeUnavailable,
      );
    }
    try {
      // `revoked:false` 走到这里同样是"已达成"：那边本来没有这一条，而本机这一行该删。
      final gone = await remove(peer.peerAddress);
      return FnthinkPeerRevoke(result: result, rowRemoved: gone);
    } catch (e) {
      // 服务端已经撤了，这不是"撤销失败"：报成失败会让人再点一次，而那一下换回的是幂等的 200
      // —— 用户看到的是点了两下都"没成"，而名单里那一行一直留着。
      debugPrint('[fnthink] 配对名单删行失败（服务端已撤，本机还留着）: ${peer.peerAddress} $e');
      return FnthinkPeerRevoke(
        result: result,
        skipped: FnthinkPeerRemoveSkip.removeFailed,
      );
    }
  }

  /// 给自己建一条接入端点（T42 第七片那一发）。
  ///
  /// 与 [publishPairingCode] / [revokePeer] 同一条前置口径：**不要求总开关开着** —— 端点是一条
  /// 入口，"建入口"这件事与"这一台现在去不去取货"无关。
  ///
  /// ⚠ 返回的那一段里带着**只出现一次的明文口令**：这里不落盘、不进日志、不缓存，
  /// 也不把它塞进任何 `ValueNotifier`（那等于把长期凭证留在进程里一份没人负责清掉的东西）。
  /// 页面对它的处理只有一个合法去处：当场显示一次，让用户抄走。
  Future<FnthinkEndpointCreateResult> createEndpoint({
    required String name,
    String? kind,
  }) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkEndpointCreateResult(
        status: FnthinkPollStatus.failed,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.endpointCreate(name: name, kind: kind);
    } finally {
      service.dispose();
    }
  }

  /// 读自己名下那几把接入端点（#157 第二片）。
  ///
  /// 与 [createEndpoint] 同一条前置口径（不要求总开关开着）：**"我有哪些入口"与"这台现在
  /// 去不去取货"是两件事**。把它绑到总开关上的那天下场是：用户关掉接收来省电，页面随之说
  /// "还没有端点"，而他挂在 NAS 上那把还在收信 —— 界面把一件没发生的事说成了另一件。
  ///
  /// 这里**不缓存**结果，也没有 `ValueNotifier` 记账：那份表在服务端，本机存一份就是一本
  /// 会漂的账（服务端吊销之后本机还写着"在用"）。每次翻开这一格重新读一次。
  ///
  /// 反证 **Z10**（`outputs/_eplist2.report.txt`）：`requireEnabled: false` 改成 `true` ⇒
  /// 三条一起红，其中点名的是「总开关关着也读得到」。这条判据与 `createEndpoint` 那一条
  /// 同族，所以值得单独钉一次：入口是**在别人那一边**还在收信的东西，与本机的开关无关。
  Future<FnthinkEndpointListResult> listEndpoints() async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkEndpointListResult(
        status: FnthinkPollStatus.failed,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.endpointList();
    } finally {
      service.dispose();
    }
  }

  /// 读对端的「上次收取」（T156 片2）。
  ///
  /// 与 [listEndpoints] 同一条前置口径（`requireEnabled: false`）：这条读数说的是
  /// **对端**在不在来取，与本机现在去不去取货无关。结果不缓存 —— 年龄是"此刻"的读数，
  /// 存一份就会在屏幕上说一句过期的话。
  Future<FnthinkPeerPresenceResult> peerPresence() async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkPeerPresenceResult(
        status: FnthinkPollStatus.failed,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.peerPresence();
    } finally {
      service.dispose();
    }
  }

  /// 关掉自己名下一条接入端点（#157 第四片）。
  ///
  /// 与 [listEndpoints] 同一条前置口径（不要求总开关开着）：**关一把入口与这台现在去不去取货无关** ——
  /// 关着接收的时候恰恰最可能需要关掉一把还在收信的入口。
  ///
  /// 这一发**只发请求，不动本机任何东西**：端点表没有本机副本（见 [listEndpoints] 那段），
  /// 所以没有"先撤服务端再删本机行"那一步（那是配对名单的形状）。页面在拿到结果之后
  /// 重新读一次列表即可 —— 让屏幕跟上服务端，而不是自己把那一行画成灰色。
  ///
  /// 反证 **SA5**（`outputs/_eprv2.report.txt`）：`requireEnabled: false` 改成 `true` ⇒
  /// 红在「总开关关着也关得掉」。它与读那一条的 Z10 同族但后果不同档：
  /// 读错了只是看不见，关错了是**关着接收的时候，想关掉一把还在收信的入口却关不掉**。
  Future<FnthinkEndpointRevokeResult> revokeEndpoint({
    required String endpointId,
  }) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkEndpointRevokeResult(
        status: FnthinkPollStatus.failed,
        endpointId: endpointId,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.endpointRevoke(endpointId: endpointId);
    } finally {
      service.dispose();
    }
  }

  /// 换那把入口的口令（#157 第六片）。前置口径与 [revokeEndpoint] 同一条
  /// （不要求总开关开着：口令泄露了而接收正关着，恰恰是要换的那一回）。
  ///
  /// ⚠ 返回值里的新口令**只在这里过一下**：不落盘、不进 `ValueNotifier`、不写日志。
  /// 也不缓存"换过了"这件事 —— 换没换、旧那把还能用到什么时候，都以服务端那一份为准，
  /// 页面在拿到结果之后重新读一次列表。
  ///
  /// 反证 **RC5**（`outputs/_erot2.report.txt`）：`requireEnabled: false` 改成 `true` ⇒
  /// 红在「总开关关着也换得动」这一条（连带另两条一起红，因为它们都靠这一发发得出去）。
  /// 与 Z10/SA5 同一族，但这里后果更具体：**口令泄露了而接收正关着**，那正是最需要换的一回。
  Future<FnthinkEndpointRotateResult> rotateEndpoint({
    required String endpointId,
  }) async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkEndpointRotateResult(
        status: FnthinkPollStatus.failed,
        endpointId: endpointId,
        reason: resolved.reason,
        signedWhileUncalibrated: false,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      return await service.endpointRotate(endpointId: endpointId);
    } finally {
      service.dispose();
    }
  }

  /// 发一条通知给名单里那台设备（`/message`，§4-10 片2）。
  ///
  /// 前置口径与 `listEndpoints` / `revokeEndpoint` 同一条（`requireEnabled: false`）：
  /// **发这一条与"这台现在去不去取货"是两件事**。把它绑到总开关上的表现很具体 —— 用户为了省电
  /// 关掉接收，随之手表上那条"到家了"也发不出去，而屏幕上只会说"发送失败"。
  ///
  /// 这里**不查本机名单**（名单在 `fnthink_peers`，由页面负责只让人选里面那一台）。协调者若再判一次，
  /// 就有了两个地方决定"能不能发给这个人"，而它们判的还不是同一份数据（服务端判的是被投那台的
  /// `grantsBy`）。本机这一份只是给人挑的候选，不是授权。
  Future<FnthinkSendResult> sendNotice({
    required String peer,
    required String title,
    required String text,
    String appName = '',
    String sbnKey = '',
    bool viaBackup = false,
  }) async {
    if (await isChannelMirrorInvalidationPending()) {
      return const FnthinkSendResult(
        status: FnthinkSendStatus.preconditionFailed,
        reason: 'channel-mirror-invalidation-pending',
      );
    }
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return FnthinkSendResult(
        status: FnthinkSendStatus.preconditionFailed,
        reason: resolved.reason,
      );
    }
    final service = _serviceFactory(resolved.spec!);
    FnthinkSendResult result;
    int retryUsed = 0;
    final watch = Stopwatch()..start();
    try {
      result = await service.sendNotice(
        peer: peer,
        title: title,
        text: text,
        appName: appName,
        sbnKey: sbnKey,
      );
    } catch (e) {
      // P0 兜底：service.dispose 要在 finally 里，但如果 service 构造本身也可能抛（虽然
      // buildFnthinkReceiveService 今天不会），这一层必须也收 —— 否则还是会炸到页面。
      debugPrint(
        '[fnthink] coordinator.sendNotice 未预期异常: ${e.runtimeType}: $e',
      );
      result = FnthinkSendResult(
        status: FnthinkSendStatus.transportError,
        reason: 'coordinator-guard:${e.runtimeType}',
      );
    } finally {
      service.dispose();
    }

    // P1：网络可恢复失败（transportError / serverRejected）自动重试一次 ——
    // 锁屏恢复后第一发最容易踩 Wi-Fi 还没连好、DNS 刚醒来的时机，500ms 延迟正好等它。
    // 只重试一次：再失败就原样交给页面，不要把用户从"发送失败"拖进一个 3 秒才能停的漩涡。
    // 为什么 retryUsed 单独记：rejected / transportError 之外的失败（preconditionFailed /
    // badInput / credentialCorrupted…）重试没有意义 —— 那是配置/签名问题，第二次结果一样。
    if (_isRetryableSendFailure(result.status)) {
      retryUsed = 1;
      debugPrint(
        '[fnthink] sendNotice 第 1 次失败(${result.status.name})，500ms 后自动重试',
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final retryService = _serviceFactory(resolved.spec!);
      try {
        result = await retryService.sendNotice(
          peer: peer,
          title: title,
          text: text,
          appName: appName,
          sbnKey: sbnKey,
        );
      } catch (e) {
        debugPrint(
          '[fnthink] coordinator.sendNotice 重试未预期异常: ${e.runtimeType}: $e',
        );
        result = FnthinkSendResult(
          status: FnthinkSendStatus.transportError,
          reason: 'coordinator-retry-guard:${e.runtimeType}',
        );
      } finally {
        retryService.dispose();
      }
    }

    watch.stop();
    await _recordSentOut(
      contract: resolved.spec!.contract,
      peer: peer,
      title: title,
      text: text,
      result: result,
      viaBackup: viaBackup,
    );
    await _recordSendHealth(
      spec: resolved.spec!,
      result: result,
      latencyMs: watch.elapsedMilliseconds,
      retryCount: retryUsed,
    );
    // T194：发送受理之后踢一脚「发件回执看守」。它只在短窗口里合并成一次、且本机确实
    // 还有在等的发件时才发 `/receipts` —— 发送端锁屏 / 接收关着时，这是唯一会把
    // 「对面已收下」写回历史的人。
    if (result.status == FnthinkSendStatus.accepted) {
      receiptWatchdog?.kick();
    }
    return result;
  }

  /// P1：哪些失败值得自动重试。只有传输层失败（网络抖动 / Wi-Fi 刚醒来 / DNS 还没好）
  /// 可能在 500ms 后自愈；其余（签名被拒 / 能力不够 / 时钟不准 / 限流…）都是服务端
  /// 明确的拒绝，重试第二次结果完全一样 —— 不要浪费用户时间。
  bool _isRetryableSendFailure(FnthinkSendStatus status) =>
      status == FnthinkSendStatus.transportError;

  /// 只取回执（T194）：即便接收开关关着、收货循环没跑，也把「我发出去那条到了没有」
  /// 取回来，落进与收货循环**同一处**（[applyFnthinkReceipts]）。
  ///
  /// 前置口径与 [sendNotice] 同一条（`requireEnabled: false`）：回执是发送这件事的尾巴，
  /// 不是接收。**不取货、不 hold** —— 旧服务端上没有这扇门（404），降级结果是
  /// 「这次没拿到回执」，而不是「把货取走了却没人落库」。
  ///
  /// 返回 `status`：`ok` / `failed` / `skipped`（本机就不该发：未同意 / 没地址 / 没签名）。
  Future<({String status, String? reason, int applied})> syncReceipts() async {
    final resolved = await _resolveSpec(requireEnabled: false);
    if (resolved.reason != null) {
      return (status: 'skipped', reason: resolved.reason, applied: 0);
    }
    final service = _serviceFactory(resolved.spec!);
    try {
      final result = await service.pollReceipts();
      if (result.status != FnthinkPollStatus.ok) {
        return (status: 'failed', reason: result.reason, applied: 0);
      }
      final applied = await applyFnthinkReceipts(
        receipts: result.receipts,
        recordAck: recordAck,
        recordDelivery: recordDelivery,
      );
      return (status: 'ok', reason: null, applied: applied);
    } catch (e) {
      return (status: 'failed', reason: 'threw:$e', applied: 0);
    } finally {
      service.dispose();
    }
  }

  /// 回前台 / 冷启动：等发件看守跑完（清扫必须排在它后面，见 `main_page` 那条链）。
  Future<void> runReceiptWatchdogNow() async {
    await receiptWatchdog?.runNow();
  }

  /// 把这一发的服务器可达性记进通道健康度（T60 approach B）。
  ///
  /// 只在 [fnthinkSendStatusServerReachability] 给出非 null 时记 —— 本机就没发出去的那几种
  /// （签不出来/前置条件不满足/内容不合法）不是服务器健康度，冒充成 unreachable 会把
  /// "这台还没同意"错报成"服务器挂了"。hook 为 null（这台没装配健康度）⇒ 什么都不做。
  Future<void> _recordSendHealth({
    required FnthinkLoopSpec spec,
    required FnthinkSendResult result,
    required int latencyMs,
    int retryCount = 0,
  }) async {
    final hook = recordHealth;
    if (hook == null) return;
    final reachable = fnthinkSendStatusServerReachability(result.status);
    if (reachable == null) return;
    await hook(
      host: spec.baseUri.host,
      reachable: reachable,
      latencyMs: latencyMs,
    );
    // P1：重试发生时记一条 debug —— 不进 hook typedef（那是跨模块契约，不值得为一枚计数器拆了）。
    if (retryCount > 0) {
      debugPrint(
        '[fnthink] sendNotice 重试$retryCount次后 ${result.status.name}，${result.reason}',
      );
    }
  }

  /// 把「我发出去的这一条」落进本机历史。**失败不改发送的结论**（那边已经成功了），
  /// 但必须留一行日志：历史那一格从此少一条，而用户正是从那一格往回查的。
  Future<void> _recordSentOut({
    required FnthinkContract contract,
    required String peer,
    required String title,
    required String text,
    required FnthinkSendResult result,
    bool viaBackup = false,
  }) async {
    final hook = recordSent;
    if (hook == null) return;
    if (result.status != FnthinkSendStatus.accepted) return;
    final messageId = result.messageId ?? '';
    if (messageId.isEmpty) {
      debugPrint('[fnthink] 发送已受理但回执里没有 messageId：这一条不进本机历史');
      return;
    }
    // type 与发送那一发取自同一处词表（这里只差"取不到就不记"，发送那边是抛）：
    // 历史行上的 type 只用来显示，而发送已经被受理了，不该因为词表读不到就把这一行丢掉。
    final type = contract.messageTypeLevels.keys.firstWhere(
      (t) => t == 'notice',
      orElse: () => '',
    );
    try {
      await hook(
        FnthinkInboxMessage(
          messageId: messageId,
          // 对端：direction=out 时这一列是**收件人**（见模型的注释）。
          sender: peer,
          type: type,
          item: '',
          title: title,
          body: text,
          receivedAt: DateTime.now().millisecondsSinceEpoch,
          direction: kFnthinkDirectionOut,
          // T94 片4d：手动发的那些一律 false（用户点的，没有主备路由）；
          // 只有转发那一轮会传 true。界面上与另外三族同一枚「备用」标记。
          viaBackup: viaBackup,
        ),
      );
    } catch (e) {
      debugPrint('[fnthink] 发出的一条没能记进本机历史（发送本身已成功）：$e');
    }
  }

  /// 只停自己这颗 isolate 的循环，**不动闹钟**。
  ///
  /// 服务引擎在 UI 心跳回来时用它交班：闹钟归 UI 那颗 isolate 排，
  /// 这里再撤一次会把 UI 刚排上的那颗顶掉（两边共用一个原生 PendingIntent）。
  void stopLoopOnly() {
    _loop?.stop();
    _loop = null;
    // 循环停了，UI 心跳必须跟着停：服务引擎看到旧心跳会一直让位，
    // 而实际上已经没人收货了。服务引擎那颗 isolate 不写心跳，这里不会误停。
    if (!fnthinkBackgroundIsolate) stopFnthinkUiHeartbeat();
  }

  /// 停下来。已在途的那一轮跑完为止（强行掐断等于把 ack 停在半路）。
  void stop() {
    stopLoopOnly();
    // 关掉接收 ⇒ 闹钟一起撤（与 `startIfEnabled` 那条早退同一口径：醒着的意义就是去取货）。
    _presence(keepAwake: false);
  }

  /// 页面上"立即收取"那一下。`skipReason == null` 才是真的跑了一轮（[FnthinkManualRound.report] 在）。
  /// ⚠ 它同样尊重总开关：关掉就是既不发送也不接收，手动那一下也不能把它叫醒。
  ///
  /// ⚠ T139 ③：没做成的原因**必须原样交出去**，不许让界面把"接收没开"盖在所有
  /// 失败上 —— 旧形状返回裸 null，页面上"开关明明开着、点一下却说接收没开"的现场，
  /// 就是 `register-failed: …`（或没同意、签不出名）被那句话吞掉的样子。
  Future<FnthinkManualRound> receiveOnce() async {
    var loop = _loop;
    if (loop == null) {
      final result = await startIfEnabled();
      loop = _loop;
      if (loop == null) {
        debugPrint('[fnthink] 手动收取被跳过：${result.reason}');
        return FnthinkManualRound(skipReason: result.reason);
      }
    }
    // T185：manual=true ⇒ 走 `pollNow`（不让服务端 hold），点一下立刻出结果。
    final report = await loop.runOnce(manual: true);
    // 手动那一轮不经过 `_tick`，所以 `onRound` 不会响 —— 这里补上同一个口径。
    // 少这一行时的表现很具体：开关开着、后台一直在收，而"有人请求配对"那一栏要等下一次
    // 定时器才更新，用户点了"立即收取"却看见空栏。
    _noteRound(report);
    return FnthinkManualRound(report: report);
  }
}

/// [FnthinkReceiveCoordinator.receiveOnce] 的一次手动收取：跑成了带 [report]，
/// 没跑成带 [skipReason]（与 `startIfEnabled` 同一套机器理由 —— `disabled` 之外
/// 的那些**不是**"接收没开"，界面要分开说）。
class FnthinkManualRound {
  const FnthinkManualRound({this.report, this.skipReason});

  final FnthinkLoopReport? report;
  final String? skipReason;
}

/// 发起面那一行 → 本机那一条账（T116）。
///
/// 主语写死成 `out`、对端写的是 `target`（这一面问的是"我发给了谁"）。
/// `changedAt` 直接取 `statusAt`：服务端那个 `at` 就是"状态最后一次变更的时刻"，
/// pending 的那一条它是 0 ⇒ 本机读成"还没结论"，这正是它该待在这一格而不是历史格的原因。
FnthinkPairRequestRecord pairRecordFromSent(FnthinkSentPairRequest sent) =>
    outgoingPairRequest(
      requestId: sent.requestId,
      target: sent.target,
      level: sent.level,
      status: sent.status,
      createdAt: sent.createdAt,
      changedAt: sent.statusAt,
      expiresAt: sent.expiresAt,
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );

/// 接收面那一条请求 → 本机那一条账（T116）。
///
/// 主语 `in`、对端是 `requester`。这里**只记"它来了"**（`changedAt` 留 0）：
/// 结论由 [FnthinkReceiveCoordinator.confirmPairing] 那一发写，两处各写一次就会出现
/// "同一条请求在两台设备上说的是两个时刻"。
FnthinkPairRequestRecord pairRecordFromIncoming(FnthinkPairRequest request) =>
    incomingPairRequest(
      requestId: request.requestId,
      requester: request.requester,
      level: request.level,
      createdAt: request.createdAt ?? 0,
      expiresAt: request.expiresAt ?? 0,
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );

/// 从一句机器理由里认出"注册被限流，服务端让等多少秒"（T139 ①）。
///
/// 理由串的形状由内核定（`register-failed: rate-limited:<秒>`，见
/// `receive_kernel.dart` 的 `interpret`）；这里只**认**不造 —— 认不出（别的失败
/// 原因、或形状漂了）回 null，界面就照旧显示原话。界面拿它换成人话时**必须**
/// 以这一位为准：在页面里另抄一个正则就是第二本账。
({int minutes, int seconds})? fnthinkRegisterRateLimitedWait(String reason) {
  final m = RegExp(r'rate-limited:(\d+)').firstMatch(reason);
  if (m == null) return null;
  final total = int.tryParse(m.group(1)!) ?? 0;
  if (total <= 0) return null;
  return (minutes: total ~/ 60, seconds: total % 60);
}
