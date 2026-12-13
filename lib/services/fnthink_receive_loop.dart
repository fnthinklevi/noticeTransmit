import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:fnthink_push/fnthink_push.dart';

import '../models/fnthink_inbox_message.dart';
import 'fnthink_receipt_apply.dart';
import 'fnthink_receiver_service.dart';

/// 收货循环（#126 第三片）：把**取货 → 落库 → 回一条 ack → 排下一轮**这个顺序钉死。
///
/// 节奏的出处不在这里 —— 间隔与提频都在契约（`presence.*`）与内核（[FnthinkReceiveKernel]）里，
/// 这里只负责"顺序与后果"。五件事各有一个具体的"写反了会怎样"：
///
/// ① **落库失败的那条绝不 ack。** ack 会让服务端**立刻删正文**（`retention.deleteBodyOn` 含
///    delivered），先报成功再把消息弄丢，就是产品不变量「不静默丢」最坏的一种实现方式。
/// ② **重发的那条也要再 ack。** 本地已经有这行 ⇒ `insert` 回 false，但服务端还在重发它，
///    说明上一次 ack 根本没到达。跳过它等于让一条已经在本机里的消息永远挂在队列上，
///    而它会一直占着那个设备的 pending 额度。
/// ③ **ack 撞到 429 就停本轮。** 剩余的不发、也不记成失败，按服务端给的 `Retry-After` 排下一轮
///    —— 把 429 当成"这条没送达"去重试，等于用一台设备的积压去敲服务端的闸门。
/// ④ **一轮只跑一轮。** 一次往返慢过一个间隔时，不拦住就会有两个循环同时在读同一条队列；
///    表现是重复 ack、以及"未读数一会儿 3 一会儿 1"。
/// ⑤ **显示成功才报 `displayed`，否则报 `delivered`。** 一条没进通知栏的消息被报成"已显示"，
///    服务端就按契约删了正文，而用户两头都没见过它 —— 与 ① 是同一件事的两面（① 管"没落库别说收到了"，
///    ⑤ 管"没显示别说看过了"）。内核一轮只认一条 ack，所以这里是**二选一**，不是先 delivered 再 displayed。
///
/// ⚠ [display] 不接（null）时一律报 `delivered` —— 那是"这台设备还没有显示链路"的显式表达，
/// 不是"显示了但没算数"。接上之后走的也是 ⑤ 那条二选一，不会先 delivered 再 displayed：
/// 内核一轮只认一条 ack（`duplicateSuppressed`）。
class FnthinkReceiveLoop {
  /// [poll] / [ack] 传 [FnthinkReceiverService.pollOnce] 与它的 `ack` 即可（签名逐一对得上）。
  /// 之所以写成两个函数而不是收一个服务对象：循环的那几条判据不该被 HTTP 层的形状牵着走，
  /// 绑在一起之后，换一次 transport 就得把节奏与后果全部重测一遍。
  /// [persist] 回 true = 新增，false = 这条已经在表里，抛异常 = 没落到盘上。
  FnthinkReceiveLoop({
    required this.poll,
    required this.ack,
    required this.persist,
    this.display,
    this.recordAck,
    this.recordDelivery,
    this.onCommand,
    this.onPersistFailed,
    this.beforeRound,
    this.displayedAtOf,
    this.markDisplayed,
    int Function()? nowMs,
    Timer Function(Duration delay, void Function() callback)? schedule,
    this.clampDelay,
    this.pollNow,
    this.cancelPoll,
    this.onStart,
    this.onStop,
    this.onRound,
    this.roundStuckBudget,
  }) : nowMs = nowMs ?? _systemNowMs,
       schedule = schedule ?? _defaultSchedule;

  /// 一次取货（生产实现是 [FnthinkReceiverService.pollOnce] 的 tear-off）。
  final Future<FnthinkReceiveOutcome> Function() poll;

  /// 「立即收取」那一发（T185）。null = 与 [poll] 同一条路。
  ///
  /// 它存在的唯一理由：长轮询的 [poll] 会被服务端 hold 到契约的 `waitSeconds`，
  /// 而用户在页面上点「立即收取」时要的是**立刻**看到结果 —— 15 秒后按钮才转完
  /// 与「按钮坏了」在屏幕上长得一样。
  final Future<FnthinkReceiveOutcome> Function()? pollNow;

  /// 取消正在 hold 的 [poll]（T185）。手动那一轮在 `_inRound` 时先用它把那一发叫停，
  /// 再等它退出来跑真正的手动轮 —— 否则用户点「立即收取」只能看着按钮转到 25 秒后。
  final Future<void> Function()? cancelPoll;

  /// 循环起停的副作用（T185 第二步：SSE 门铃的开/关随循环走）。
  /// null = 这一台没有门铃（后台那一轮 / 测试里的裸循环）。
  final Future<void> Function()? onStart;
  final void Function()? onStop;

  /// 回一条送达结论（同上，`ack` 的边界在内核判：词表、本轮、不重复）。
  final Future<FnthinkAckResult> Function(String messageId, String result) ack;

  /// 落一条收件：true = 新增，false = 表里已经有，抛异常 = 没落到盘上。
  final Future<bool> Function(FnthinkInboxMessage message) persist;

  /// 显示一条收件（通知栏）。null = 这台设备还没有显示链路 ⇒ 一律按 `delivered` 报。
  /// ⚠ 顺序在 persist **之后**：用户点通知时要能落到一条已经在表里的事实，
  ///   先显示后落库会在"显示完就崩"的那次里留下一条点不开的通知。
  final Future<bool> Function(FnthinkInboxMessage message)? display;

  /// 服务端**收下**这条 ack 之后，把本机报过的结论记进收件表（`ack_result`/`acked_at`）。
  /// null = 这台设备不记账 ⇒ 那一列一直空着，而空的含义是"没报过"，不是"报失败"。
  ///
  /// ⚠ 只在 `status == ok` 之后调：429 与验签失败都**没报成**，记下来就是本机对自己撒谎
  /// （表现是收件详情写着"我报过 displayed"而服务端那边根本没收到，于是这条永远在重发）。
  ///
  /// 反证登记（`e4251b5`，四条全 named+restored；报告在本地 `outputs/`，按约定不入库）：
  /// 去掉这道门槛 ⇒ 红在「撞 429 不记」与「验签失败不记」这两条正是该红的；
  /// `at` 写死 0 ⇒ 红在「记的是报出去那一刻的时钟」；catch 改 rethrow ⇒ 红在「抛异常不断链」；
  /// DI 漏接那一行 ⇒ 红在装配守卫（"装配点漏接"那一类，全场测试仍然绿、只有守卫会红）。
  final Future<bool> Function({
    required String messageId,
    required String result,
    required int at,
  })?
  recordAck;

  /// 服务端把「我发出去那条」的终态回执带回来时，更新本地通知记录那一格
  /// （T154 端到端：`messageId → 记录 id → 已送达`）。
  ///
  /// 与 [recordAck] 分开：那一格写的是 `fnthink_messages` 的收发账，这一格写的是
  /// `notifications.delivery_info` 里幻念那一格 —— 两个主语、两张表，不能靠一个钩子
  /// 猜对方要什么。null = 这台没接端到端回执链（那一格留在 `queued` 仍是真话）。
  final Future<void> Function(String messageId, String receipt)? recordDelivery;

  /// **这一条收件里是不是一条远程指令**（远程执行 片3c）。回 true = 是。
  ///
  /// ⚠ 为什么它排在**落库之后、显示之前**，而不是更早：
  ///  - 早于落库的话，一条远程指令就**不会进收件表** —— 而"对方发来过什么"必须查得到
  ///    （用户会问"它到底对我做了什么"，而答案是"收件表里没有这一条"）；
  ///  - 晚于显示的话，指令会以一条普通通知的形状弹出来 —— 那正是
  ///    「远程指令被当成通知显示掉」这个形状。
  ///
  /// ⚠ **它只回答"是不是"**，不执行任何东西：判定权在那一格自己手里（凭据、延时、
  /// 执行、回执全在那边），循环这一层不碰协议 —— 那样第二条读者就长出来了。
  /// null = 这台设备没有远程执行那条链路 ⇒ 一律当普通通知（**不静默丢弃**）。
  final Future<bool> Function(FnthinkInboxMessage message)? onCommand;

  /// **落库失败时先把这一条扣下来**（P1-1 的本地待重试队列入口）。null = 没有队列
  /// ⇒ 这条只剩服务端重投那一条路（3 次 / `ackDeadlineSeconds=180`）。
  ///
  /// ⚠ 它与 ① 那条不变量不冲突：**扣下不等于 ack**。这一条仍然不显示、不 ack，
  /// 服务端也仍会重投；队列只是让本机在"服务端放弃了"之后还有一次自己的机会
  /// （磁盘满、SQLCipher 密钥损坏这类故障不会在 3 分钟内自愈）。
  ///
  /// 入队抛异常只记日志：调用点已经在处理一次失败，第二层失败不该把这一轮打断。
  final Future<void> Function(FnthinkInboxMessage message)? onPersistFailed;

  /// 每轮**开跑之前**问一次（P1-1：把上一轮扣下的那几条再试一遍）。null = 没有队列。
  ///
  /// ⚠ 它排在 `poll()` **之前**：先把自己手上能补的补完，再问服务端要新的 ——
  /// 反过来的话这一轮取回来的新消息会与队列里的旧消息抢同一份"本轮结果"。
  /// 它抛异常也只是被吞掉（下一轮再来），绝不允许挡住取货。
  final Future<void> Function()? beforeRound;

  /// 这一条**呈现过没有**（B70）：返回毫秒时刻，0 = 从没呈现过。null = 这台设备不记这件事。
  ///
  /// 只在 `persist` 回 false（表里已有）时才问它 —— "表里有"不等于"弹过"：
  /// P1-1 重试队列补库的那条、以及落库之后、显示之前被杀的进程，都会留下
  /// "表里有、从没弹过"的行。问不到（hook 为 null 或读失败）按**已呈现**处理：
  /// 宁可少弹一次，也不能把一条真弹过的再响一遍（那正是 B55 要治的形状）。
  final Future<int> Function(String messageId)? displayedAtOf;

  /// 记下「已经向用户呈现过」（B70）：通知栏弹出成功、或作为远程指令被处理。
  /// null = 这台设备不记账 ⇒ 重发时会被当成没呈现过而再弹一次（只影响去重，不丢消息）。
  final Future<bool> Function({required String messageId, required int at})?
  markDisplayed;

  final int Function() nowMs;
  final Timer Function(Duration delay, void Function() callback) schedule;

  /// T181 B：常驻轮询档的间隔上限（null = 不改）。**只压常态节奏、不压服务端的退避**：
  /// kernel 说 20 秒时压到常驻档；而 429 的 `Retry-After`（poll 或 ack）原样放行 ——
  /// 把闸门给的时间压回高频，等于拿一台设备的积压去撞服务端的限流。判据在注入方，
  /// 本类不读 prefs、不认"现在是不是后台"。
  final Duration Function(Duration delay)? clampDelay;

  /// 每轮结束后的一句账（页面/日志读它；**不含任何标题与正文**）。
  ///
  /// 它也是"有人请求配对你"那一栏的唯一进水口：后台那几轮不经过任何调用方，
  /// 不接这一行，待确认列表就只在"手动收取"那一下才更新。
  final void Function(FnthinkLoopReport report)? onRound;

  /// 在途那一轮「多久**没有任何进展**」就算卡死。null = 这台没接看门狗（行为与过去完全一致）。
  ///
  /// 2026-12-11「通知栏常驻且更新、却收不到幻念通知；打开软件瞬间收到全部积压」的形状：
  /// 某一轮在 `await poll()`（或落库/显示/ack 的某一步）上**永久挂住** —— `dart:io` 对进行中的
  /// 响应流没有读超时，移动网络切换 / NAT 悬空时读 body 可以永远不返回。挂住之后：
  ///  ① `_inRound` 让之后每一拍都 `skipped: round-in-progress`，**永不再取货**；
  ///  ② 定时器只在**一轮跑完之后**才排下一颗，所以挂住的那一刻起**没有下一拍** ——
  ///     靠 `_tick` 自己永远醒不过来；
  ///  ③ 原生只看心跳（`alive` 每 60 秒无条件报），判健康、不重建；`FnthinkPresenceWorker`
  ///     又因 `isAlive()` 为真而整路跳过 ⇒ 兜底那一路也空转。
  /// 于是常驻通知照常更新（那是另一条原生服务），而收货链死了，直到用户打开 App ——
  /// UI 是另一颗 isolate，新建循环立刻 poll，才一次性取回积压。
  ///
  /// 预算必须**长于单步最长合法耗时**（长轮询被服务端 hold 到契约的 `clientTimeoutSeconds`
  /// 是正常的），所以由装配方从契约派生，这里不写死一个数。
  final Duration? roundStuckBudget;

  Timer? _timer;
  Timer? _stuckTimer;
  bool _wantRunning = false;
  bool _inRound = false;

  /// 轮次代际：看门狗作废一轮时递增。被作废的那一轮收尾时**不许再改**任何状态
  /// （否则它会把新起的那一轮的 `_inRound`/`_roundDone` 抹掉）。
  int _roundSeq = 0;

  /// 在途那一轮最近一次**有进展**的时刻（`nowMs()`）。null = 没有在途轮。
  int? _lastProgressAtMs;

  /// 门铃落在**在途那一轮**上时留的一笔（T219）。
  ///
  /// 病根：服务端的 `wakeDevice` 是双路唤醒 —— 先 resolve 正在 hold 的长轮询，再给 SSE 写 `event: wake`
  /// （旧实现两路都发）。SSE 的字节先到客户端，`onWake` → [wakeNow] → `runOnce(manual: true)` 见 `_inRound`
  /// 就 `cancelPoll()` 把那一发**正在回货的**长轮询 abort 掉。而服务端那边这条连接已经
  /// `writableFinished`（`requeueOnAbortedResponse` 不退回），那条消息只能等满
  /// `delivery.ackDeadlineSeconds`（180 秒）才被扫回队列 —— 2026-11-28 那条 184 秒正是这个形状。
  ///
  /// 所以门铃在途时不再叫停，只记一笔；那一轮收尾后立刻补一轮（见 [runOnce] 的 finally）。
  bool _wakePending = false;

  /// 排期代际：每次 `_tick` 递增。旧一轮（尤其被门铃叫停的那一轮）收尾时
  /// 发现代际已变，就不许再排一个定时器 —— 否则会冒出两个 `_tick` 抢同一个循环。
  int _tickToken = 0;

  /// 在途那一轮什么时候退出来（T185）。手动那一轮用它等被叫停的 hold 收尾。
  Completer<void>? _roundDone;

  bool get isRunning => _wantRunning;

  /// 现在有没有一轮真的在途（T219）。门铃与降级探针据此决定「叫醒」还是「叫停」：
  /// 在途时一律只记 [_wakePending]，绝不去 abort 那一发正在回货的长轮询。
  bool get inRound => _inRound;

  /// 在途那一轮已经多久**没有任何进展**（毫秒）。没有在途轮 = 0。
  ///
  /// 「进展」的定义见 [_noteProgress]：poll 返回、每条落库 / 显示 / ack / 记账之后各打一次点。
  /// 服务引擎那一侧用它判断"这一轮是不是卡死了"（见 [roundStuck]）。
  int get stuckForMs {
    if (!_inRound || _lastProgressAtMs == null) return 0;
    final idle = nowMs() - _lastProgressAtMs!;
    return idle < 0 ? 0 : idle;
  }

  /// 在途那一轮是否已经卡死（超过 [roundStuckBudget] 仍无进展）。
  /// 没接看门狗（预算为 null）或没有在途轮时恒为 false。
  bool get roundStuck {
    final budget = roundStuckBudget;
    if (budget == null || !_inRound) return false;
    return stuckForMs >= budget.inMilliseconds;
  }

  /// 开始循环：立刻跑一轮，之后每轮按内核给的间隔排下一轮。重复调用不会叠出第二个循环。
  void start() {
    if (_wantRunning) return;
    _wantRunning = true;
    // T185：SSE 门铃随循环起停；它不阻塞第一轮（连不上就自己退避重试）。
    final hook = onStart;
    if (hook != null) unawaited(hook());
    _tick();
  }

  /// 停止：不再排下一轮，**已在途的那一轮跑完为止**（强行中断等于把 ack 停在半路）。
  void stop() {
    _wantRunning = false;
    _wakePending = false;
    _timer?.cancel();
    _timer = null;
    // 看门狗是"在途那一轮"的陪跑件：循环都停了，它再把那一轮作废并重起一轮就违背了
    // 「停 = 不再排下一轮」。在途那一轮照旧跑完（`finally` 里仍会清状态）。
    _stuckTimer?.cancel();
    _stuckTimer = null;
    onStop?.call();
  }

  /// 门铃叫醒（T185）：取消原定时器，立刻跑一轮**不 hold** 的取货，并按这一轮的结论重排。
  ///
  /// ⚠ 必须接管定时器。门铃健康时常态轮询被压到契约的 `stream.safetyPollSeconds`（60s）；
  ///   旧写法直接 `runOnce(manual: true)`，跑完不碰定时器 ⇒ 下一次轮询仍停在 5 分钟后。
  ///   于是第二条消息的唤醒只要丢一次（重连窗口、边缘吞事件、多进程部署），它就要等满
  ///   5 分钟 —— 2026-11-21 实测「相隔 6 秒的两条端点消息，第一条即时、第二条晚了 6 分 37 秒」
  ///   正是这个形状。叫醒这一轮哪怕只排回常态节奏（20s），也能把丢唤醒的代价从 5 分钟压到 20 秒。
  void wakeNow() {
    if (!_wantRunning) return;
    if (_inRound) {
      // T219：**不许叫停**在途那一轮。服务端双路唤醒里，长轮询那一路正带着同一条消息回来；
      // abort 它 = 服务端已 `writableFinished` 不退回 = 那条消息等满 180 秒。
      // 记一笔，让那一轮收尾后立刻补一轮（见 [_tick] 的 `.then` 里那一格）。
      // 顺手把可能还挂着的那颗定时器撤掉（`reschedule` 可能在轮中途种过一颗）：
      // 这一笔兑现时会立刻补轮，再让旧定时器到点起一轮就是两个循环抢同一队列。
      _wakePending = true;
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer?.cancel();
    _timer = null;
    _tick(manual: true);
  }

  /// 门铃状态切换（degraded / offline）时**只换定时器**，不额外跑一轮。
  ///
  /// 病根（2026-11-27 延迟复盘）：状态切换那一侧走的是 `runOnce(manual: true)`
  /// （探针 / 补轮），而 [runOnce] 明确是"不带定时器的入口"。于是门铃健康时那颗
  /// `safetyPollSeconds`（60s）定时器原封不动 —— `shortPollMode` 虽然已设成 true，
  /// 也要等旧定时器到点才真正开始 20 秒短轮询。症状与"丢唤醒"无法区分：都是 300 秒。
  ///
  /// 探针那一轮由 `probeOnStale` 负责、offline 的补轮由 [wakeNow] 负责；
  /// 这里只回答"下一次什么时候来"。递增代际是为了让**在途那一轮**收尾时不再排期，
  /// 否则它会再种一颗定时器，和这里排的抢同一个循环。
  void reschedule(Duration delay) {
    if (!_wantRunning) return;
    _tickToken++;
    _timer?.cancel();
    _timer = null;
    _timer = schedule(delay, _tick);
  }

  void _tick({bool manual = false}) {
    if (!_wantRunning) return;
    final token = ++_tickToken;
    unawaited(
      runOnce(manual: manual)
          .then((report) {
            if (!_wantRunning || token != _tickToken) return;
            var serverBackoff = false;
            var next = Duration.zero;
            if (report.skipped) {
              // 上一轮还在途：不是失败，沿用报告给的保守间隔。
              next = report.nextDelay;
            } else if (report.reason == 'transport:RequestAbortedException') {
              // 手动「立即收取」叫停了这一发长轮询：立刻重跑真正的手动轮。
              _failureStreak = 0;
              next = Duration.zero;
            } else if (_isNetworkFailure(report.status)) {
              _failureStreak += 1;
              // 2026-12-12 延迟修复变更③：读 body 超时（**响应头到了、body 没来**）⇒ 立刻补一发。
              //
              // 这一档与"服务端连响应头都没回"（send 超时）是两件事：响应头都到手了，说明
              // 服务端那一发已经把货交出去并在等 ack（变更①的 5s 回收窗在服务端侧兜底），
              // 而这批字节没落地 —— 此时立刻补一发是对的，等 5/15/30/60 秒只是在拖。
              //
              // ⚠ **每段连续失败只补一次**：第二次同因失败 `_failureStreak` 已经是 2，
              // 回退到退避表。断网 / 服务端 502 不会被变成热循环 —— 那正是 5/15/30/60
              // 存在的理由。`serverBackoff`（429 / ackSkipped）那一档同样不动。
              if (_failureStreak == 1 &&
                  report.reason == _bodyReadTimeoutReason) {
                next = Duration.zero;
              } else {
                next = failureBackoff(_failureStreak);
              }
            } else {
              _failureStreak = 0;
              // 服务端给的退避（poll 429 或 ack 全被 429 挡住）原样放行，
              // 常驻档只压常态节奏。
              serverBackoff =
                  report.status == FnthinkPollStatus.rateLimited ||
                  report.ackSkipped > 0;
              next = serverBackoff
                  ? report.nextDelay
                  : (clampDelay?.call(report.nextDelay) ?? report.nextDelay);
            }
            // 门铃叫醒那一轮（manual=true 只来自 [wakeNow]）空手而归时，不许再回
            // `safetyPollSeconds`（60s）—— 1.6.8 的注释写着"丢一次唤醒最多 20 秒补取"，
            // 但那条路径没有做到：连发第二条撞上"abort 在途 poll → 消息 delivering →
            // 叫醒轮空手"时，仍会等满 5 分钟。服务端明确限流的退避不压。
            if (manual &&
                report.status == FnthinkPollStatus.ok &&
                !report.skipped &&
                !serverBackoff &&
                next > _wakeFollowUpCap) {
              next = _wakeFollowUpCap;
            }
            // T219：这一轮在途时来过门铃（见 [wakeNow]）⇒ 收尾立刻补一轮，不再等常态间隔。
            // 只在这一轮**正常结束**时压缩排期；失败/限流仍按各自的退避走（那条路本来就会
            // 在几秒内重试，再压到零等于对着一个坏连接狂敲）。排期者仍然只有这一个
            // `_timer = schedule(...)`（代际没变，不存在第二个 `_tick`）。
            if (_wakePending) {
              _wakePending = false;
              if (report.status == FnthinkPollStatus.ok &&
                  !report.skipped &&
                  !serverBackoff) {
                next = Duration.zero;
              }
            }
            _timer = schedule(next, _tick);
            onRound?.call(report);
          })
          .catchError((Object e) {
            // 循环里任何没被分类的异常都不许把链条掐断：断了的表现是"再也不来了"，
            // 而设备侧没有任何地方会显示"收货在三天前就停了"。按一个保守的间隔爬起来。
            debugPrint('[fnthink] 收货循环异常（按下一轮继续）: $e');
            if (!_wantRunning || token != _tickToken) return;
            _timer = schedule(_fallbackDelay, _tick);
          }),
    );
  }

  /// 叫醒轮空手而归时下一轮的上限（见 [_tick]）。不是常态节奏的第二作者：
  /// 常态间隔仍由内核/契约给，这里只封"叫醒之后又排回 5 分钟"这一种形状。
  static const Duration _wakeFollowUpCap = Duration(seconds: 20);

  static Duration get _fallbackDelay => const Duration(seconds: 60);

  static bool _isNetworkFailure(FnthinkPollStatus status) =>
      status == FnthinkPollStatus.transportError ||
      status == FnthinkPollStatus.gatewayTimeout ||
      status == FnthinkPollStatus.failed;

  /// T215 片2：连续网络/网关失败的退避表。5 秒只是第一档，别让长轮询把
  /// 一次边缘故障放大成每 5 秒一次的撞墙。
  static const List<int> failureBackoffSeconds = [5, 15, 30, 60];

  /// 内核给「读 body 超时」那一档的 reason（`transport:${e.runtimeType}`）。
  ///
  /// 与 `transport:RequestAbortedException`（手动「立即收取」叫停）一样是**按 reason 分支**，
  /// 不按 status 分 —— 两者的 status 都是 `transportError`，只有 reason 能把它们分开。
  ///
  /// ⚠ 用类型字面量插值而不是手写字符串：手写的话，哪天把 `FnthinkBodyReadTimeout` 改了名，
  /// 这里**不会编译不过**，只会在运行时永远匹配不上 —— 而那种回归的表现是"补一发悄悄失效、
  /// 延迟回到一分钟"，与网络抖动在界面上分不开。
  static final String _bodyReadTimeoutReason =
      'transport:$FnthinkBodyReadTimeout';

  static Duration failureBackoff(int consecutiveFailures) {
    var index = consecutiveFailures - 1;
    if (index < 0) index = 0;
    if (index >= failureBackoffSeconds.length) {
      index = failureBackoffSeconds.length - 1;
    }
    return Duration(seconds: failureBackoffSeconds[index]);
  }

  /// 连续失败计数：只在 transport / gateway / 其它 failed 上累加；
  /// 手动取消（`RequestAbortedException`）与任何服务端结论都不算失败。
  int _failureStreak = 0;

  /// 一轮。公开出来是给调用方（页面手动"立即收取"、测试）一个不带定时器的入口。
  ///
  /// [manual]（T185）：true = 用户点的「立即收取」那一发，走 [pollNow]（不 hold）。
  /// 定时器那一轮与手动那一轮共用同一套顺序与后果，差别只在"这次要不要等"。
  Future<FnthinkLoopReport> runOnce({bool manual = false}) async {
    // 看门狗（入口这一格）：在途那一轮已经卡死时，**不等**看门狗定时器到点，先把它作废。
    // 手动「立即收取」/ 门铃叫醒撞上卡死的那一轮走的就是这一格 —— 否则用户点一下只会拿到
    // 一句 `round-in-progress`，而那一轮永远不会结束。
    if (roundStuck) {
      _forceResetStuckRound('入口检查');
    }
    if (_inRound) {
      // 定时器那一轮撞上在途 ⇒ **整轮跳过**，不做任何 IO，也不动 ack 计数。
      if (!manual) {
        return FnthinkLoopReport(
          status: FnthinkPollStatus.failed,
          reason: 'round-in-progress',
          nextDelay: _fallbackDelay,
          skipped: true,
        );
      }
      // 手动那一轮（T185）：先叫停在途的长轮询，等那一轮退出来再跑真的那一轮。
      // 不叫停的话，用户点一下要等整个 hold（25 秒）结束 —— 屏幕上就是按钮坏了。
      //
      // ⚠ 没有 cancelPoll 的装配（裸循环 / 老装配）沿用**整轮跳过**：那份账至少是真话
      //   （"正在收，这一轮的结局马上见"），而不是等一个没人能叫停的 hold。
      final cancel = cancelPoll;
      if (cancel == null) {
        return FnthinkLoopReport(
          status: FnthinkPollStatus.failed,
          reason: 'round-in-progress',
          nextDelay: _fallbackDelay,
          skipped: true,
        );
      }
      await cancel();
      await _roundDone?.future;
      if (_inRound) {
        // 叫停之后又被另一轮抢到了（两次手动同时来）：这一发仍按跳过处理。
        return FnthinkLoopReport(
          status: FnthinkPollStatus.failed,
          reason: 'round-in-progress',
          nextDelay: _fallbackDelay,
          skipped: true,
        );
      }
    }
    _inRound = true;
    final seq = ++_roundSeq;
    final done = Completer<void>();
    _roundDone = done;
    _lastProgressAtMs = nowMs();
    _armStuckWatchdog();
    try {
      return await _runRound(manual: manual, seq: seq);
    } finally {
      // 被看门狗作废过的那一轮（`seq != _roundSeq`）**不许再改状态**：新的一轮已经在跑，
      // 抹掉它的 `_inRound`/`_roundDone` 等于放第二个循环进来抢同一条队列。
      if (seq == _roundSeq) {
        _inRound = false;
        _lastProgressAtMs = null;
        if (identical(_roundDone, done)) _roundDone = null;
        _stuckTimer?.cancel();
        _stuckTimer = null;
      }
      // 放掉等这一轮的人（手动那一轮在 `await _roundDone?.future`）。被作废的旧轮也走这一格：
      // 它那一发可能永远不回来，等它的人不该跟着一起挂死。
      if (!done.isCompleted) done.complete();
    }
  }

  /// 给在途那一轮挂上「无进展」看门狗。预算为 null = 不接看门狗（一个 Timer 都不建，
  /// 现有测试注入的 `schedule` 因此不受影响）。
  void _armStuckWatchdog([Duration? delay]) {
    final budget = roundStuckBudget;
    if (budget == null) return;
    _stuckTimer?.cancel();
    _stuckTimer = schedule(delay ?? budget, _onStuckTimer);
  }

  void _onStuckTimer() {
    if (!_inRound) return;
    final budget = roundStuckBudget;
    if (budget == null) return;
    final idle = stuckForMs;
    if (idle < budget.inMilliseconds) {
      // 这一轮期间有过进展：按**剩下的**时间再挂一枚，而不是直接复位。
      // 长轮询被服务端 hold 满一个 `waitSeconds` 是正常的，进展一打点就该重新计时。
      _armStuckWatchdog(Duration(milliseconds: budget.inMilliseconds - idle));
      return;
    }
    _forceResetStuckRound('看门狗');
  }

  /// 把卡死的那一轮**就地作废**，然后（循环还开着的话）立刻重起一轮。
  ///
  /// ⚠ 为什么必须由看门狗来：定时器只在**一轮跑完之后**才排下一颗，卡住的那一刻起就没有
  /// 下一拍了 —— 光在入口做检查永远等不到调用。
  ///
  /// ⚠ 状态变更同步做完再放人：叫停那一格**不 await**（生产里它是同步的
  /// `service.cancelHeldPoll()`），否则被放出来的等待者会抢跑，而它抢跑的那一发又会被
  /// 这次迟到的取消掐掉。
  void _forceResetStuckRound(String why) {
    final idle = stuckForMs;
    _roundSeq++;
    // 旧 `_tick` 的 `.then` 收尾时发现代际变了就不再排定时器（否则会冒出两个 `_tick`）。
    _tickToken++;
    final done = _roundDone;
    _inRound = false;
    _roundDone = null;
    _lastProgressAtMs = null;
    _stuckTimer?.cancel();
    _stuckTimer = null;
    final cancel = cancelPoll;
    if (cancel != null) {
      try {
        unawaited(
          cancel().catchError((Object e) {
            debugPrint('[fnthink] 叫停卡死的那一轮失败（仍作废并重起）：$e');
          }),
        );
      } catch (e) {
        debugPrint('[fnthink] 叫停卡死的那一轮抛了同步异常（仍作废并重起）：$e');
      }
    }
    if (done != null && !done.isCompleted) done.complete();
    debugPrint('[fnthink] 在途那一轮已 $idle ms 无进展（$why）⇒ 强制作废并重起一轮');
    if (_wantRunning) _tick();
  }

  /// 在途那一轮打一个「有进展」的点。被作废的旧轮（代际已变）**不许**给新轮续命。
  void _noteProgress(int seq) {
    if (seq != _roundSeq) return;
    _lastProgressAtMs = nowMs();
  }

  Future<FnthinkLoopReport> _runRound({
    required bool manual,
    required int seq,
  }) async {
    // P1-1：开跑之前先把上一轮没落进库的那几条再试一遍。它不改这一轮的任何判据 ——
    // 补成功的条下一次被服务端重投时会走 `known` 分支（照常再 ack 一次）。
    final replay = beforeRound;
    if (replay != null) {
      try {
        await replay();
      } catch (e) {
        debugPrint('[fnthink] 落库重试那一轮失败（不挡取货）：$e');
      }
    }
    _noteProgress(seq);
    final outcome = await (manual ? (pollNow ?? poll) : poll)();
    _noteProgress(seq);
    if (outcome.status != FnthinkPollStatus.ok) {
      // 一次失败的取货不产生任何"这条没了"的判断（五种失败的下一步在内核里分过类）。
      return FnthinkLoopReport(
        status: outcome.status,
        reason: outcome.reason,
        nextDelay: outcome.nextDelay,
      );
    }

    final at = nowMs();
    // 一条消息 → 这一轮该报的结论。LinkedHashMap 的迭代顺序就是取货顺序（翻页与计数都对得上）。
    final toAck = <String, String>{};
    var inserted = 0, duplicate = 0, persistedFailed = 0, shown = 0;
    for (final message in outcome.messages) {
      // 落库与显示用的是同一份行：两处各映射一次，就会在两处各抄一次字段清单（而 sender
      // 那个缺口正是这么漏掉的）。
      final row = _toRow(message, at);
      final fresh = await _persistRow(row);
      _noteProgress(seq);
      if (fresh == _Persisted.fresh) {
        inserted++;
      } else if (fresh == _Persisted.known) {
        // 已经在表里 = 服务端还在重发 = 我上一次 ack 没送到。必须再报一次。
        duplicate++;
        // B55 / B70：**先问一句"弹过没有"，再决定要不要再弹**。
        //
        // B55 原本是一律不再弹 —— 理由是「同一条通知会被响第二遍」（渠道是
        // `IMPORTANCE_HIGH` + 显式声音 / 震动，且原生没有 `setOnlyAlertOnce`，全仓零出现）。
        // 但 `insert` 回 false 只说明**表里有**，不说明**弹过**。两条路会留下
        // "表里有、从没弹过"：① P1-1 重试队列 `drain()` 只写表、不显示；
        // ② 进程在落库与显示之间被杀。一律不再弹会把这两种消息永远压进收件列表，
        // 通知栏一次都不响。
        //
        // 所以判据改成 `displayedAt`：> 0（呈现过，含"作为远程指令被处理"）⇒ 只再 ack；
        // == 0（没呈现过）⇒ 落到下面补一次呈现（远程指令仍先判，不会当通知弹）。
        // 问不到（hook 为 null / 读失败）按已呈现处理：宁可少弹一次，也不能重复响。
        //
        // 报 `delivered` 而不是 `displayed`（已呈现的那条）：这一轮没有把新东西放到
        // 用户眼前，不能替服务端宣布「用户刚看过了」。契约 `retention.deleteBodyOn`
        // 含 `delivered`，正文照常释放。
        //
        // 代价（已知且接受）：显示曾失败过一次、且 ack 成功的那条不会再重试弹窗 ——
        // 它仍在收件表里（正文落的是本地库），用户进 App 看得见；而权限没恢复时重试也是白试。
        final presentedAt = await _displayedAt(row.messageId);
        if (presentedAt != 0) {
          toAck[row.messageId] = 'delivered';
          _noteProgress(seq);
          continue;
        }
      } else {
        persistedFailed++;
        // P1-1：先把这一条扣进本地重试队列，再走 ① 那条"不显示也不 ack"。
        // 队列接不上（null）时行为与过去一致 —— 只剩服务端重投那一条路。
        final queue = onPersistFailed;
        if (queue != null) {
          try {
            await queue(row);
          } catch (e) {
            debugPrint('[fnthink] 落库待重试队列入队失败：${row.messageId} $e');
          }
        }
        _noteProgress(seq);
        continue; // ① 没落到盘上的这条**不显示也不 ack**：ack 会让服务端删正文
      }
      // ⑥ 远程指令（片3c）：**落库之后、显示之前**问一次。
      //    命中 ⇒ 不按通知显示 —— 那正是「指令被当成通知弹出来」的形状；
      //    而它仍然进收件表（"对方发来过什么"必须查得到）。
      //    没命中 / 这一格没接 ⇒ 照常当一条通知（**不静默丢弃**）。
      if (await _isRemoteCommand(row)) {
        _noteProgress(seq);
        // B70：指令不弹通知，但它**已经被处理** —— 同样算"呈现过"，
        // 否则服务端重投时会被当成"没弹过"而落到下面，把一条指令当通知弹出来。
        await _markDisplayed(row.messageId);
        toAck[row.messageId] = 'delivered';
        continue;
      }
      // ⑤ 显示成功才报 displayed。报错了那条结论就是替服务端宣布"用户看过了"，
      //    而它下一秒就会把正文删掉 —— 用户两头都没见到。
      final displayed = await _displayRow(row);
      _noteProgress(seq);
      if (displayed) {
        shown++;
        // B70：先落"呈现过"这一笔，再攒 ack。ack 丢了（服务端重投）时，
        // 下一次 known 分支靠它认出"这条真弹过"，不会再响第二遍。
        await _markDisplayed(row.messageId);
      }
      toAck[row.messageId] = displayed ? 'displayed' : 'delivered';
    }

    var acked = 0, ackFailed = 0, ackSkipped = 0;
    var nextDelay = outcome.nextDelay;
    final ids = toAck.keys.toList();
    for (var i = 0; i < ids.length; i++) {
      final result = await ack(ids[i], toAck[ids[i]]!);
      _noteProgress(seq);
      if (result.status == FnthinkPollStatus.ok) {
        acked++;
        await _recordAck(ids[i], toAck[ids[i]]!);
        _noteProgress(seq);
        continue;
      }
      if (result.status == FnthinkPollStatus.rateLimited) {
        // 闸门就是闸门：剩下的这轮不发，按服务端给的等待时间重来。
        nextDelay = result.nextDelay;
        ackSkipped = ids.length - i - 1;
        break;
      }
      ackFailed++;
    }

    // T105 片③：这一轮带回来的**回执**（「我发的那条对面已经收下了」）。
    // 在这之前每个版本都把它解析出来就扔了 —— 发送侧那一栏永远只有
    // 「我发出去了」，而对端到底收没收到、什么时候收到，界面上无处可查。
    //
    // T194：落账收进 `applyFnthinkReceipts`（唯一作者）—— 「发件回执看守」在收货循环
    // 没跑时也会取回执，两条路必须落成同一种事实（否则同一条回执按入口分裂成两种结果）。
    // ⚠ 空列表不进这一发：它不做事，而一次 `await` 会多让出一个微任务 ——
    //   那条"手动收取撞上在途那一轮"的判据过去依赖这个时序（用例见协调者 `手动收取` 组）。
    if (outcome.receipts.isNotEmpty) {
      await applyFnthinkReceipts(
        receipts: outcome.receipts,
        recordAck: recordAck,
        recordDelivery: recordDelivery,
      );
      _noteProgress(seq);
    }

    return FnthinkLoopReport(
      status: FnthinkPollStatus.ok,
      taken: outcome.messages.length,
      inserted: inserted,
      duplicate: duplicate,
      persistedFailed: persistedFailed,
      displayed: shown,
      acked: acked,
      ackFailed: ackFailed,
      ackSkipped: ackSkipped,
      pending: outcome.pending,
      // 配对请求也要过这一层：循环是"服务端有什么要本机答复"的唯一读者。留在这里没人接，
      // 页面就只能自己去 poll 一次（那是第二个读法，也是第一条会让未读数与列表打架的路）。
      pairRequests: outcome.pairRequests,
      // 同一轮的**另一面**（T110）：我发起过的那些现在算什么状态。也跟着这一层过 ——
      // 循环是"服务端有什么要本机知道"的唯一读者，页面不许为它另开一次 poll。
      sentPairRequests: outcome.sentPairRequests,
      nextDelay: nextDelay,
      signedWhileUncalibrated: outcome.signedWhileUncalibrated,
    );
  }

  /// 显示这条收件。没接链路 = 没显示；抛异常 = 没显示（两种都退回 delivered）。
  /// 这一条是不是一条远程指令。**异常一律当"不是"** —— 抛出来的话这一轮就断了，
  /// 而"这一格坏了"不该让整批通知都取不到货（那是把一条链的故障扩大成全链的故障）。
  Future<bool> _isRemoteCommand(FnthinkInboxMessage message) async {
    final hook = onCommand;
    if (hook == null) return false;
    try {
      return await hook(message);
    } catch (e) {
      debugPrint('[fnthink] 远程指令判定异常（按普通通知处理）: ${message.messageId} $e');
      return false;
    }
  }

  Future<bool> _displayRow(FnthinkInboxMessage message) async {
    final show = display;
    if (show == null) return false;
    try {
      return await show(message);
    } catch (e) {
      debugPrint(
        '[fnthink] 收件显示异常（按未显示处理，ack 退回 delivered）: ${message.messageId} $e',
      );
      return false;
    }
  }

  /// 把这一条报过的结论记进收件表。没接链路就不记；抛异常只记日志 —— 账已经报出去了，
  /// 本机这份记忆丢了不值得让整轮停（下一轮那条还会重发，届时再记一次）。
  Future<void> _recordAck(String messageId, String result) async {
    final write = recordAck;
    if (write == null) return;
    try {
      final hit = await write(
        messageId: messageId,
        result: result,
        at: nowMs(),
      );
      if (!hit) {
        debugPrint('[fnthink] ack 记账没命中那一行（可能已被保留策略裁掉）: $messageId');
      }
    } catch (e) {
      debugPrint('[fnthink] ack 记账失败（不影响本轮）: $messageId $e');
    }
  }

  /// 这一条呈现过没有（B70）：null = 问不到（没接 hook / 读失败）。
  /// 调用方把 null 当"已呈现"处理 —— 宁可少弹一次，也不能把真弹过的再响一遍。
  Future<int?> _displayedAt(String messageId) async {
    final read = displayedAtOf;
    if (read == null) return null;
    try {
      return await read(messageId);
    } catch (e) {
      debugPrint('[fnthink] 读「呈现过没有」失败（按已呈现处理）: $messageId $e');
      return null;
    }
  }

  /// 落"已呈现"这一笔。没接链路 / 抛异常只记日志：它只影响去重，不许挡住 ack。
  Future<void> _markDisplayed(String messageId) async {
    final mark = markDisplayed;
    if (mark == null) return;
    try {
      final hit = await mark(messageId: messageId, at: nowMs());
      if (!hit) {
        debugPrint('[fnthink] 呈现记账没命中那一行（可能已被保留策略裁掉）: $messageId');
      }
    } catch (e) {
      debugPrint('[fnthink] 呈现记账失败（不影响本轮）: $messageId $e');
    }
  }

  /// poll 带回来的那条 → 收件表那一行。**这份映射只有一处**。
  static FnthinkInboxMessage _toRow(FnthinkDelivered message, int at) =>
      FnthinkInboxMessage(
        messageId: message.messageId,
        sender: message.sender,
        type: message.type,
        item: message.item,
        title: message.title,
        body: message.body,
        appName: message.appName,
        // T189：源通知的 sbnKey（已签信封里带过来的）。空串＝不能回复源通知。
        sbnKey: message.sbnKey,
        receivedAt: at,
        // 服务端给了才有；不给就是 0（界面上不出现那一句）。
        sentAt: message.sentAt,
      );

  Future<_Persisted> _persistRow(FnthinkInboxMessage row) async {
    try {
      final fresh = await persist(row);
      return fresh ? _Persisted.fresh : _Persisted.known;
    } catch (e) {
      debugPrint('[fnthink] 收件落库失败（这条不 ack）: ${row.messageId} $e');
      return _Persisted.failed;
    }
  }

  static Timer _defaultSchedule(Duration delay, void Function() callback) =>
      Timer(delay, callback);

  static int _systemNowMs() => DateTime.now().toUtc().millisecondsSinceEpoch;
}

enum _Persisted { fresh, known, failed }

/// 一轮的账。每个数都对应一条独立的判据，所以不合并成"成功/失败"两档。
class FnthinkLoopReport {
  const FnthinkLoopReport({
    required this.status,
    this.taken = 0,
    this.inserted = 0,
    this.duplicate = 0,
    this.persistedFailed = 0,
    this.displayed = 0,
    this.acked = 0,
    this.ackFailed = 0,
    this.ackSkipped = 0,
    this.pending = 0,
    this.pairRequests = const [],
    this.sentPairRequests = const [],
    this.nextDelay = Duration.zero,
    this.reason,
    this.signedWhileUncalibrated = false,
    this.skipped = false,
  });

  final FnthinkPollStatus status;

  /// 这一轮从服务端拿到几条
  final int taken;

  /// 其中几条是**新**落进收件表的
  final int inserted;

  /// 表里已经有、但服务端还在重发（于是又 ack 了一次）的条数
  final int duplicate;

  /// 没落到盘上的条数 —— 这些条**没有 ack**（①），服务端会再送一次
  final int persistedFailed;

  /// 真的显示进通知栏的条数（决定那几条 ack 报的是 displayed 还是 delivered）
  final int displayed;

  final int acked;
  final int ackFailed;

  /// 因为 429 本轮没发出去的条数（③：不是失败，所以不记进 ackFailed）
  final int ackSkipped;

  /// 服务端报的"还排着几条"（内核用它判提频）
  final int pending;

  /// 这一轮 poll 带回来、**等本机答复**的配对请求（T42 的待确认列表就来自这里）。
  ///
  /// ⚠ 只有 `status == ok` 时"空列表"才等于"现在没有人请求配对"。失败的取货**不产生判断**：
  /// 把失败轮也算成"清空"，界面就会在一次网络抖动之后把一条真在等的请求藏起来，
  /// 而用户看不出它是被撤了、过期了、还是根本没看见。
  final List<FnthinkPairRequest> pairRequests;

  /// 这一轮 poll 带回来、**本机发起过**的配对请求（含终态，T110 第二面）。
  ///
  /// 判据与上面那一条相同：只有 `status == ok` 时"空"才有含义。这一份的"空"另有两种读法
  /// （今天没发起过 / 发起过但服务端已按 TTL 剪掉），所以界面上空列表**不画这一格**、
  /// 也不说"没有被拒过"——它什么也没说。
  final List<FnthinkSentPairRequest> sentPairRequests;

  final Duration nextDelay;
  final String? reason;

  /// 这一轮签出去时本机时钟还没校正过（T29：那种 ts 不可信，值得单独看得见）
  final bool signedWhileUncalibrated;

  /// 整轮被跳过（④：上一轮还在途）
  final bool skipped;

  String get summary =>
      '取 $taken · 新 $inserted · 重发 $duplicate · 落库失败 $persistedFailed · '
      '显示 $displayed · '
      'ack $acked/${ackFailed}_skip$ackSkipped · 待取 $pending'
      '${pairRequests.isEmpty ? '' : ' · 待配对 ${pairRequests.length}'} · '
      '下轮 ${nextDelay.inSeconds}s${reason == null ? '' : ' · $reason'}';
}
