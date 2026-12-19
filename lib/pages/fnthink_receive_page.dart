import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../services/channel_display.dart';
import '../services/channel_health_store.dart';
import '../models/fnthink_peer.dart';
import '../services/fnthink_bypass_wake_settings.dart';
import '../services/fnthink_contract_loader.dart';
import '../services/fnthink_inbox_channel_check.dart';
import '../services/fnthink_presence_scheduler.dart';
import '../services/fnthink_peer_service.dart';
import '../services/fnthink_persist_retry_queue.dart';
import '../services/fnthink_receive_coordinator.dart';
import '../services/fnthink_relay_consent.dart';
import '../services/fnthink_settings.dart';
import '../services/fnthink_start_failure_display.dart';
import '../services/installed_apps_service.dart';
import '../services/module_guide.dart';
import '../services/fnthink_network_status.dart';
import '../services/permission_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_info_note_box.dart';
import '../widgets/app_pick_body.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/help_note_button.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/module_guide.dart';
import '../widgets/primary_action_button.dart';

/// 这一页要碰的四样依赖。
///
/// 与 `FnthinkSettingsDeps` 分开而不是复用它：那一包还带身份与端点（那是「这台设备是谁」，
/// 留在幻念推送页），而这一页只管「别人对本机做什么」—— 收不收、间隔多少、谁来指挥。
class FnthinkReceiveDeps {
  FnthinkReceiveDeps({
    required this.contracts,
    required this.coordinator,
    required this.presence,
    required this.loadPeers,
    this.healthOf,
    this.permission,
    this.inboxCheck,
    this.persistQueue,
  });

  factory FnthinkReceiveDeps.fromLocator() => FnthinkReceiveDeps(
    contracts: GetIt.instance<FnthinkContractLoader>(),
    coordinator: GetIt.instance<FnthinkReceiveCoordinator>(),
    // 「下一次自己醒」那一行只**读**这一个源（§4-9 片1d）：页面既不自己算间隔、也不自己排闹钟。
    presence: GetIt.instance<FnthinkPresenceScheduler>(),
    // T176：后台自检要读「精确闹钟 / 忽略电池优化」两项授权。测试构造时不传 ⇒ 那两行不画。
    permission: GetIt.instance<PermissionService>(),
    // T173：收件通知渠道自检（读状态 / 重建 / 测试通知）。
    inboxCheck: FnthinkInboxChannelCheck(),
    // P1-1：落库失败的本地重试队列（队列里还有几条 / 已放弃几条）。这两行读它一处。
    persistQueue: GetIt.instance<FnthinkPersistRetryQueue>(),
    // 远程指令的「发一条」要挑收件人，而名单只能从协调者那一个读咽喉取。
    // 它不是「接收设置需要名单」，而是「这一格要推的那个页需要」——
    // 另开一条读库的路就会有两个排序口径。
    loadPeers: GetIt.instance<FnthinkPeerService>().list,
    healthOf: (host) =>
        GetIt.instance<ChannelHealthStore>().of(kFnthinkServerFamily, host),
  );

  final FnthinkContractLoader contracts;
  final FnthinkReceiveCoordinator coordinator;
  final FnthinkPresenceScheduler presence;

  /// 名单读口（仅供远程发送那一格挑收件人）。
  final Future<List<FnthinkPeer>> Function() loadPeers;

  /// 读某台服务器的健康度（null = 这台没装配健康度链路 ⇒ 那一行"从没发过"）。
  final ChannelHealth? Function(String host)? healthOf;

  /// 权限读数（T176）。null = 测试没注入 ⇒ 自检那两行不画。
  final PermissionService? permission;

  /// 收件渠道自检（T173）。null = 测试没注入 ⇒ 那一张卡不画。
  final FnthinkInboxChannelCheck? inboxCheck;

  /// P1-1：落库失败的本地待重试队列。null = 测试没注入 ⇒ 那两行不画
  /// （"没有队列"与"队列是空的"是两件事，不能都显示成 0）。
  final FnthinkPersistRetryQueue? persistQueue;
}

/// 接收设置（T44 的② + T56 同意门 + T88 间隔 + §4-9 保活那一行）与远程执行（T94 片2）。
///
/// 它从幻念推送页里独立出来，是因为维护者把幻念推送分成了两块：**推送引擎**那侧收
/// 渠道设置·设备绑定·发起推送·接收设置·远程执行，**更多页**那处只留这台设备的渠道信息
/// （服务地址·本机身份·端点·隐私边界）。而"收不收、间隔多少、谁来指挥我"与
/// "我是谁、走哪台服务器"是**两个决定** —— 混在一页里，用户改完一件事分不清自己刚动的是哪一个，
/// 而这两个的代价完全不同（关掉接收 = 收不到东西，换地址码 = 对面全部要重新配对）。
class FnthinkReceivePage extends StatefulWidget {
  const FnthinkReceivePage({super.key, this.deps});

  final FnthinkReceiveDeps? deps;

  @override
  State<FnthinkReceivePage> createState() => _FnthinkReceivePageState();
}

class _FnthinkReceivePageState extends State<FnthinkReceivePage>
    with WidgetsBindingObserver {
  late final FnthinkReceiveDeps _deps;
  late final FnthinkReceiveCoordinator _coordinator;

  FnthinkSettings? _settings;

  /// 契约不可用的原话。非空时整页只显示这一条 —— 开关与间隔的默认值都要从契约读，
  /// 拿不到契约还让人翻开关，等于把一个值写进没人能解释的地方。
  String? _contractError;

  /// 总开关（prefs）与同意门（prefs）是**两个真值**，互不派生：前者是"要不要收"，
  /// 后者是"允不允许经服务器中转"。合成一个字段就会在某处漏掉重读，而漏掉的那一处
  /// 表现是"界面说已同意、协调者说不认"。
  bool _enabled = false;
  bool _consented = false;

  /// T197 片2：锁屏持续接收（默认开，维护者 2026-10-25 拍板）。
  bool _screenKeepalive = true;

  /// 幻念旁路唤醒（通知门铃）三把新键，默认全关 / 全空。
  final _bypassWake = const FnthinkBypassWakeSettings();
  bool _bypassWakeEnabled = false;
  String _bypassWakePackage = '';
  String _bypassWakeAppName = '';

  /// 关键词输入框与焦点：失焦 / 回车时写回 `fnthink.bypass_wake.keyword`。
  final TextEditingController _bypassWakeKeywordController =
      TextEditingController();
  late final FocusNode _bypassWakeKeywordFocus;

  /// 撤销那一发的结论（T119）。null = 这一页还没撤销过 —— 撤销之后"已同意"那行字会消失，
  /// 用户需要一句"那刚才发生了什么、什么没被删"，否则他分不清"我撤销成功了"与"页面坏了"。
  String? _consentResult;

  bool _running = false;
  String? _startNote;
  String? _lastRound;
  String? _roundNote;

  /// T60（approach B）：这一台对着当前服务器最近一次发送通没通过。
  ChannelHealth? _serverHealth;

  /// 「下一次自己醒」那一行读回来的那一份（null = 还没读到，或读口抛了）。
  ///
  /// ⚠ null 与 `armed == false` 是**两件事**：前者是"不知道"，后者是"确实没排"。
  FnthinkPresenceStatus? _presence;

  /// T176 自检：上一次**成功**收取的时刻（0 = 从没成功过）。
  int _lastRoundAt = 0;

  /// P0：最近一轮落库失败的条数（>0 时页面顶部显示"可能已丢失"的警告）。
  ///
  /// P1-1 之后它的含义变窄了：这一轮失败的那几条**已经扣进本地重试队列**
  /// （`_persistQueued`），所以不再是"可能已丢失"，而是"排队等着、等会儿再试"。
  int _persistFailed = 0;

  /// P1-1：本地待重试队列里还压着几条（null = 这一页没接队列）。
  int? _persistQueued;

  /// P1-1：队列里**已放弃**的累计条数（超龄 24 小时 / 超 20 次都算放弃）。
  /// 这是一个只增不减的账，只有 `clearAbandoned()` 会清 —— 用它来分辨
  /// "还在重试"与"已经放弃了但没有一条日志能看见"。
  int? _persistAbandoned;

  /// T176 自检：两项后台授权（null = 还没读到 / 测试没注入权限服务）。
  bool? _exactAlarmGranted;
  bool? _batteryOptimizationIgnored;

  /// T173：收件渠道读数与自检动作的结果。
  FnthinkInboxChannelState? _inboxChannelState;
  String? _inboxCheckNote;
  bool _checkingInbox = false;

  /// T180：读到这一份排程时的"此刻"（毫秒）。退避剩余时间按它算：
  /// 每次 `_readPresence` 刷新，不在 `build` 里另读一次墙钟（同一屏的几行来自同一时刻）。
  int _backoffNow = 0;

  bool _busy = false;

  /// T198 ③：一键自检拼出来的那段文本（null = 这一页还没跑过自检）。
  /// 与上面那些「一行一份读数」的字段分开：它是一次性拼出来的快照，
  /// 不随 `_readPresence` 刷新 —— 刷新它等于让用户以为那是实时值。
  String? _selfCheckText;

  /// 这一段文本**这一次**是不是真的写进剪贴板了（按钮重跑要能翻回 false）。
  bool _selfCheckCopied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deps = widget.deps ?? FnthinkReceiveDeps.fromLocator();
    _coordinator = _deps.coordinator;
    _bypassWakeKeywordFocus = FocusNode()
      ..addListener(_onBypassWakeKeywordFocusChange);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bypassWakeKeywordFocus
      ..removeListener(_onBypassWakeKeywordFocusChange)
      ..dispose();
    _bypassWakeKeywordController.dispose();
    super.dispose();
  }

  void _onBypassWakeKeywordFocusChange() {
    if (!_bypassWakeKeywordFocus.hasFocus) {
      unawaited(_saveBypassWakeKeyword());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统权限页回来 / 从后台回来：读数都可能在后台变了。只重读，不主动跑一轮
    // （回前台补收那一发在根页面，整个 App 共用一次）。
    if (state == AppLifecycleState.resumed) unawaited(_readPresence());
  }

  Future<void> _load() async {
    final FnthinkContract contract;
    try {
      contract = await _deps.contracts.load();
    } on FnthinkContractUnavailable catch (e) {
      if (mounted) setState(() => _contractError = e.reason);
      return;
    }
    final settings = FnthinkSettings(contract: contract);
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _running = _coordinator.isRunning;
    });
    await Future.wait<void>([_readEnabled(), _readPresence()]);
  }

  /// 「下一次自己醒」那一行（§4-9 片1d）—— 读的是**原生那份排程**，不是本机自己算的。
  ///
  /// T176：同一发把自检要的另外三份读数一起取回来（上次收取 / 两条 WorkManager 链 /
  /// 精确闹钟与电池优化授权）。它们回答的是同一个问题："锁屏之后还有没有人去收货"，
  /// 分成几次读会让屏幕上的四行来自四个时刻。
  Future<void> _readPresence() async {
    FnthinkPresenceStatus? status;
    int lastRoundAt = 0;
    int persistFailed = 0;
    bool? exactAlarm;
    bool? batteryIgnored;
    try {
      status = await _deps.presence.status();
    } catch (_) {
      // 读口抛 ⇒ 这一行**不画**（"还没读到"与"确实没排"是两句不同的话，见字段注释）。
      status = null;
    }
    try {
      lastRoundAt = await _coordinator.lastRoundAt();
    } catch (_) {}
    try {
      persistFailed = await _coordinator.lastPersistFailed();
    } catch (_) {}
    final permission = _deps.permission;
    if (permission != null) {
      try {
        await permission.checkAllPermissions();
        exactAlarm = await permission.canScheduleExactAlarms();
        batteryIgnored = permission.batteryOptimizationIgnored;
      } catch (e) {
        debugPrint('[fnthink] 读后台授权失败：$e');
      }
    }
    final inboxState = _deps.inboxCheck == null
        ? null
        : await _deps.inboxCheck!.state();
    // P1-1：队列里还压着几条、累计放弃了几条。读不出来就保持 null（不画那两行），
    // 不拿 0 冒充"队列是空的"。
    int? queued;
    int? abandoned;
    final queue = _deps.persistQueue;
    if (queue != null) {
      try {
        queued = await queue.pendingCount();
        abandoned = await queue.abandonedCount();
      } catch (e) {
        debugPrint('[fnthink] 读落库重试队列读数失败：$e');
      }
    }
    if (!mounted) return;
    setState(() {
      _presence = status;
      _lastRoundAt = lastRoundAt;
      _persistFailed = persistFailed;
      _persistQueued = queued;
      _persistAbandoned = abandoned;
      _exactAlarmGranted = exactAlarm;
      _batteryOptimizationIgnored = batteryIgnored;
      _inboxChannelState = inboxState;
      _backoffNow = DateTime.now().millisecondsSinceEpoch;
    });
  }

  bool get _backoffActive {
    final status = _presence;
    if (status == null || status.backoffSeconds <= 0) return false;
    final now = _backoffNow > 0
        ? _backoffNow
        : DateTime.now().millisecondsSinceEpoch;
    return status.nextRoundAt > now;
  }

  String _backoffText(AppLocalizations l10n) {
    final status = _presence!;
    final now = _backoffNow > 0
        ? _backoffNow
        : DateTime.now().millisecondsSinceEpoch;
    final total = ((status.nextRoundAt - now) / 1000).ceil().clamp(0, 1 << 30);
    return l10n.fnthinkPresenceBackoff(total ~/ 60, total % 60);
  }

  Future<void> _refreshInboxCheck() async {
    final check = _deps.inboxCheck;
    if (check == null || _checkingInbox) return;
    setState(() {
      _checkingInbox = true;
      _inboxCheckNote = null;
    });
    final state = await check.state();
    if (!mounted) return;
    setState(() {
      _checkingInbox = false;
      _inboxChannelState = state;
    });
  }

  Future<void> _rebuildInboxChannel() async {
    final check = _deps.inboxCheck;
    if (check == null || _checkingInbox) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _checkingInbox = true);
    final id = await check.rebuild();
    final state = await check.state();
    if (!mounted) return;
    setState(() {
      _checkingInbox = false;
      _inboxChannelState = state;
      _inboxCheckNote = id == null
          ? l10n.fnthinkInboxSelfCheckTestFailed
          : l10n.fnthinkInboxSelfCheckRebuilt(id);
    });
  }

  /// P1-1：把"已放弃"那一笔账清掉。**只清计数，不动队列** —— 队列里还在重试的那几条
  /// 由 `drain()` 自己判超龄/超次数，这一发不许替它做决定。
  ///
  /// 清完之后立刻重读一次，否则界面上的数字要靠下一次 `_readPresence` 才更新
  /// （用户点完看不到变化，会以为按钮没生效）。
  Future<void> _clearPersistAbandoned() async {
    final queue = _deps.persistQueue;
    if (queue == null) return;
    setState(() => _busy = true);
    try {
      await queue.clearAbandoned();
    } catch (e) {
      debugPrint('[fnthink] 清已放弃计数失败：$e');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _readPresence();
  }

  Future<void> _testInboxNotification() async {
    final check = _deps.inboxCheck;
    if (check == null) return;
    final l10n = AppLocalizations.of(context);
    final ok = await check.showTest();
    if (!mounted) return;
    setState(() {
      _inboxCheckNote = ok
          ? l10n.fnthinkInboxSelfCheckTestSent
          : l10n.fnthinkInboxSelfCheckTestFailed;
    });
  }

  String _inboxIssueText(
    AppLocalizations l10n,
    FnthinkInboxChannelIssue issue,
  ) => switch (issue) {
    FnthinkInboxChannelIssue.notificationsDisabled =>
      l10n.fnthinkInboxIssueNotificationsOff,
    FnthinkInboxChannelIssue.channelMissing =>
      l10n.fnthinkInboxIssueChannelMissing,
    FnthinkInboxChannelIssue.notHighImportance => l10n.fnthinkInboxIssueNotHigh,
    FnthinkInboxChannelIssue.noSound => l10n.fnthinkInboxIssueNoSound,
    FnthinkInboxChannelIssue.noVibration => l10n.fnthinkInboxIssueNoVibration,
    FnthinkInboxChannelIssue.lockscreenNotPublic =>
      l10n.fnthinkInboxIssueLockscreen,
  };

  Future<void> _requestExactAlarm() async {
    await _deps.permission?.requestExactAlarmPermission();
    await _readPresence();
  }

  Future<void> _requestIgnoreBatteryOptimization() async {
    await _deps.permission?.requestBatteryOptimization();
    await _readPresence();
  }

  /// 「下一次自己醒」那句话的时刻部分。本机不自己算时钟（那是一份第二的计时账），
  /// 只把原生交上来的那个毫秒数格式化一下。
  String _presenceClock(int millis) {
    final at = DateTime.fromMillisecondsSinceEpoch(millis);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }

  /// T196：后台一轮的读数。优先用结束时刻；还在跑时用开始时刻并把结果读成 `running`。
  /// 两个时刻都是 0 才是真的"还没有记录"。
  String _diagWorkerText(AppLocalizations l10n, FnthinkDiagSnapshot diag) {
    final at = diag.lastWorkerFinishedAt > 0
        ? diag.lastWorkerFinishedAt
        : diag.lastWorkerStartedAt;
    if (at <= 0) return l10n.fnthinkDiagWorkerNever;
    final result = diag.lastWorkerResult.isEmpty
        ? 'running'
        : diag.lastWorkerResult;
    return l10n.fnthinkDiagWorkerAt(result, _presenceClock(at));
  }

  /// 阶段 2：门铃最近一次叫醒结果的状态行（接收页与自检文本共用同一句话）。
  ///
  /// 优先按当前配置说“未配置”，避免用户把“没配门铃”误读成“门铃没收到”；
  /// 已配置但原生读不到 diag（旧原生 / 状态读失败）时如实说读不到，不伪造“还没有记录”。
  String _bypassWakeStatusText(AppLocalizations l10n) {
    if (!_bypassWakeEnabled || _bypassWakePackage.isEmpty) {
      return l10n.fnthinkBypassWakeStatusUnconfigured;
    }
    final diag = _presence?.diag;
    if (diag == null) return l10n.fnthinkBypassWakeStatusUnavailable;
    if (diag.lastDoorbellAt <= 0) return l10n.fnthinkBypassWakeStatusNever;
    return l10n.fnthinkBypassWakeStatusAt(
      _presenceClock(diag.lastDoorbellAt),
      _bypassWakeResultText(l10n, diag.lastDoorbellResult),
    );
  }

  String _bypassWakeResultText(AppLocalizations l10n, String code) {
    switch (code) {
      case 'enqueued':
        return l10n.fnthinkBypassWakeResultEnqueued;
      case 'throttled':
        return l10n.fnthinkBypassWakeResultThrottled;
      case 'receive_off':
        return l10n.fnthinkBypassWakeResultReceiveOff;
      case 'enqueue_failed':
        return l10n.fnthinkBypassWakeResultFailed;
      default:
        return code.isEmpty ? '—' : code;
    }
  }

  String _diagBool(AppLocalizations l10n, bool value) =>
      value ? l10n.fnthinkDiagYes : l10n.fnthinkDiagNo;

  /// 那一行落在哪一档（T140 层2 察）。判据的**唯一作者**是 `judgePresenceLiveness`：
  /// 页面只把手上那三份事实交进去，不在这儿自己比 `nextRoundAt == 0` —— 那一比就会长出
  /// 第二份"什么叫死了"，而它和原生的 cancel 语义迟早漂开（cancel 把 cadence 也清了）。
  FnthinkPresenceLiveness _presenceLiveness() => judgePresenceLiveness(
    enabled: _enabled,
    consented: _consented,
    status: _presence!,
  );

  /// 没有 cadence 就没有「下一次」：只把 clock 那零点几秒写成「下一次」，
  /// 用户会以为这下一下随时都会发生。
  /// T211：门铃健康时，这一行说的是"门铃在岗 + 兜底间隔"，不是"下一次自己醒"。
  /// 只读唯一的健康位（`fnthinkStreamHealthy`）；不拿 `lastStreamByteAt` 自己推断。
  bool get _showStreamHealthy =>
      fnthinkStreamHealthy &&
      _enabled &&
      _consented &&
      _presence != null &&
      !_presence!.liveMode &&
      _presence!.cadenceSeconds > 0 &&
      _presenceLiveness() == FnthinkPresenceLiveness.armed;

  String _presenceText(AppLocalizations l10n) {
    final status = _presence!;
    // T181 B：常驻轮询档不是"下一次自己醒"，它就是"现在一直在收"。
    // 锁没拿上时如实说——"已开启"与"真的能醒"是两件事。
    if (status.liveMode && _enabled && _consented) {
      // T215：常驻档实际是长轮询（空闲时 hold 25 秒），不再是"每 N 秒"；
      // 那一句只在真是 N 秒时才带间隔，这里改用长轮询说法。
      return status.wakeLock
          ? l10n.fnthinkPresenceLive
          : l10n.fnthinkPresenceLiveNoLock;
    }
    if (_showStreamHealthy) {
      return l10n.fnthinkPresenceStreamHealthy(status.cadenceSeconds);
    }
    switch (_presenceLiveness()) {
      case FnthinkPresenceLiveness.dead:
        // 真坏的那一档：这台曾经醒过、现在没排上，而开关与同意都还在。
        return l10n.fnthinkPresenceDead;
      case FnthinkPresenceLiveness.pendingFirstRound:
        // 不是故障：刚把接收开起来，第一轮还没跑完（闹钟是每一轮结束时续排的）。
        return l10n.fnthinkPresencePendingFirstRound;
      case FnthinkPresenceLiveness.configIncomplete:
        return l10n.fnthinkPresenceAsleep;
      case FnthinkPresenceLiveness.armed:
        final clock = _presenceClock(status.nextRoundAt);
        // T180：退避那一颗**不是常设节奏** —— 这一行不写"每 N 秒"，退避另起一行说。
        if (_backoffActive) return l10n.fnthinkPresenceNextNoCadence(clock);
        return status.cadenceSeconds > 0
            ? l10n.fnthinkPresenceNext(clock, status.cadenceSeconds)
            : l10n.fnthinkPresenceNextNoCadence(clock);
    }
  }

  /// 「立即恢复」（T140 层3 复）：只走 `startIfEnabled` 那条**现成的**咽喉 ——
  /// 与开关同一条路。在这儿新写一条"起链"的路，就等于让"什么时候该醒"有两套说法，
  /// 而那正是这一片要消掉的东西（旧形状里限流一发就撤闹钟，撤的人与排的人不是同一个）。
  Future<void> _recoverPresence() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    final result = await _coordinator.startIfEnabled();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _running = _coordinator.isRunning;
      // 起成了就把话留在上一档（那一行本身会变成"下一次 HH:mm:ss"，比一句"已恢复"更实）；
      // 起不成才要说理由 —— 那些理由与开关那一发用的是同一个作者。
      _startNote = result.started
          ? null
          : _describeStartFailure(result.reason, l10n);
    });
    await _readPresence();
  }

  Future<void> _readEnabled() async {
    final settings = _settings;
    if (settings == null) return;
    final values = await Future.wait<bool>([
      settings.receiveEnabled,
      settings.hasRelayConsent(),
      settings.screenKeepalive,
    ]);
    final bypassEnabled = await _bypassWake.enabled;
    final bypassPackage = await _bypassWake.package;
    final bypassKeyword = await _bypassWake.keyword;
    if (!mounted) return;
    if (_bypassWakeKeywordController.text != bypassKeyword) {
      _bypassWakeKeywordController.text = bypassKeyword;
    }
    setState(() {
      _enabled = values[0];
      _consented = values[1];
      _screenKeepalive = values[2];
      _bypassWakeEnabled = bypassEnabled;
      _bypassWakePackage = bypassPackage;
    });
    unawaited(_resolveBypassWakeAppName(bypassPackage));
    await _readServerHealth();
  }

  /// 门铃应用显示名：只读已缓存清单，查不到就退回包名；不主动扫应用。
  Future<void> _resolveBypassWakeAppName(String packageName) async {
    if (packageName.isEmpty) return;
    try {
      if (!GetIt.instance.isRegistered<InstalledAppsService>()) return;
      final apps = await GetIt.instance<InstalledAppsService>().loadCached();
      String? name;
      for (final app in apps) {
        if (app['packageName']?.toString() == packageName) {
          name = app['appName']?.toString();
          break;
        }
      }
      if (!mounted || name == null || name.isEmpty) return;
      setState(() => _bypassWakeAppName = name!);
    } catch (_) {
      // 读不到列表不是错误：界面退回显示包名。
    }
  }

  /// 翻门铃开关：只写 `fnthink.bypass_wake.enabled`，不碰接收总开关、不调原生
  /// （原生每次通知到来现读 prefs）。
  Future<void> _toggleBypassWake(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _bypassWake.setEnabled(value);
      if (!mounted) return;
      setState(() => _bypassWakeEnabled = value);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickBypassWakeApp() async {
    final l10n = AppLocalizations.of(context);
    final selected = await IosDialogActions.showExplainer<Map<String, dynamic>>(
      context,
      title: l10n.fnthinkBypassWakePickApp,
      gotItText: l10n.cancel,
      bodyHeight: 420,
      body: const AppPickBody(),
    );
    if (selected == null || !mounted) return;
    final packageName = selected['packageName'] as String? ?? '';
    if (packageName.isEmpty) return;
    await _bypassWake.setPackage(packageName);
    if (!mounted) return;
    setState(() {
      _bypassWakePackage = packageName;
      _bypassWakeAppName = selected['appName'] as String? ?? packageName;
    });
  }

  Future<void> _saveBypassWakeKeyword() async {
    await _bypassWake.setKeyword(_bypassWakeKeywordController.text.trim());
  }

  /// 服务器健康度那一行（T60 approach B）。只在**同意之后**才有意义 ——
  /// 没同意时任何一发都在本机就被挡下，画出来只会把"还没同意"读成"服务器坏了"。
  Future<void> _readServerHealth() async {
    final healthOf = _deps.healthOf;
    final settings = _settings;
    if (healthOf == null || settings == null) return;
    String host;
    try {
      host = await settings.host;
    } on FnthinkSettingsInvalid {
      // 地址坏掉时不是"服务器连不上"，是"根本没有服务器可比" ⇒ 这一格不画。
      return;
    }
    final health = healthOf(host);
    if (!mounted) return;
    setState(() => _serverHealth = health);
  }

  /// 起不来那句（T139 ① / T180）。换人话的判据只有一位作者
  /// （`fnthinkStartFailureText`），这一页不另抄正则。
  String _describeStartFailure(String reason, AppLocalizations l10n) =>
      fnthinkStartFailureText(l10n, reason);

  /// T215：协议面跟**最近一次结论**，不跟"最后一次成功"。
  /// poll 的诊断读数比健康度那条记录新时，以 poll 为准；否则才读健康度。
  bool? _protocolReachability() {
    final diag = _presence?.diag;
    final health = _serverHealth;
    final pollAt = diag?.lastPollAt ?? 0;
    final pollReach = diag == null
        ? null
        : fnthinkPollStatusReachable(diag.lastPollStatus);
    if (pollAt > 0 &&
        pollReach != null &&
        (health == null || pollAt >= health.probedAt)) {
      return pollReach;
    }
    return health?.reachable;
  }

  String _serverHealthText(AppLocalizations l10n) {
    final reachable = _protocolReachability();
    if (reachable == null) return l10n.fnthinkHealthNever;
    return reachable
        ? l10n.fnthinkHealthReachable
        : l10n.fnthinkHealthUnreachable;
  }

  /// 同意门（T56）。**同意本身也过二次确认**：这一下点下去的后果是
  /// **通知内容此后可以经服务器中转**，比"换一枚地址码"更需要先看一眼。
  /// 一次性同意「通知内容经服务器中转」（T56）。三情形说明放在确认弹层里，确认键才写下同意。
  ///
  /// ⚠ **同意是一次显式动作**，所以它走 `askConfirm` 而不是「点一下开关就算」：
  /// 这一格的后果是「通知内容会离开这台设备、经服务器中转」，那是本产品里最重的一件事，
  /// 静默发生就是把用户没做过的决定代他做了。取消 ⇒ 一个字节都不写，也不改任一开关。
  Future<void> _grantConsent() async {
    if (_busy) return;
    final settings = _settings;
    if (settings == null) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.fnthinkConsentTitle,
      message: l10n.fnthinkConsentMsg,
      confirmText: l10n.fnthinkConsentAgree,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    // T76 ⓫ 首启选路：**在同意之后**选一次（T76 §6 ③ 的次序），不在这之前 ——
    // 选路要发一次 HTTPS 请求，而「用户还没同意把内容交给服务器中转」那一刻连字节都不该出机。
    // 选完落盘 ⇒ 之后无论探测怎么变都不再自动改（§6 ⑤）。
    // ⚠ 探不到就落契约 default（`ensureFirstRunHost` 内部已兜），这一格不许因为探测失败
    //   而把「同意」这一步卡住 —— 用户已经点了同意，卡住他的后果比选错服务器更糟。
    await settings.ensureFirstRunHost();
    await settings.grantRelayConsent();
    if (!mounted) return;
    setState(() {
      _consented = true;
      _busy = false;
    });
    // 同意之前收货循环起不来（协调者 early-return not-consented）；用户刚同意 ⇒ 若开关已开，
    // 立刻试一次起来，让「同意」这件事当场有可见后果（否则要等下一轮后台闹钟）。
    if (_enabled) unawaited(_toggleReceive(true));
  }

  /// 撤销那一发（T119）：确认后清那一枚键，然后**重读状态** —— 于是这一页自己回到
  /// 「还没同意」那一屏（`fnthink-consent-pending`），不留一个"写着已同意而其实已撤销"的中间态。
  /// 取消 ⇒ 这里什么都不写（连这行结论都不写：没发生过的事不该出现在屏幕上）。
  Future<void> _revokeConsent() async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context);
    final revoked = await confirmAndRevokeRelayConsent(
      context: context,
      settings: _settings,
    );
    if (!mounted) return;
    if (!revoked) {
      setState(() => _busy = false);
      return;
    }
    setState(() {
      _consented = false;
      _consentResult = l10n.fnthinkConsentRevokeDone;
      _busy = false;
    });
    await _readEnabled();
  }

  /// 翻总开关。⚠ **起不来时不回弹**：prefs 里已经是"开"的那一份，回弹说的是"你没点上"这句假话，
  /// 而真相要两格分开：开关=用户要的，状态行=实际的。
  /// 开关。⚠ 这里有一个必须写下来的取舍：**开关那一格显示的是「用户要的状态」（prefs 真值），
  /// 运行那一格显示的是「实际状态」**，两者不一致时把原话贴在下面，而不是把开关回弹。
  /// 回弹会让他以为没点上而再点一次（结果一样），而「已开但起不来」才是可诊断的那句话。
  Future<void> _toggleReceive(bool value) async {
    final settings = _settings;
    if (settings == null || _busy) return;
    final l10n = AppLocalizations.of(context);
    // 开关那一格跟着**写进 prefs 的那一份**走：先落库再改口，界面与 prefs 不会各说一段。
    setState(() {
      _busy = true;
      _enabled = value;
    });
    await settings.setReceiveEnabled(value);
    // T197 片2：总开关也是锁屏持锁的判据之一；屏幕可能一直灭着，
    // 不主动对账就要等下一次 5 分钟续期才放/收锁。
    await _deps.presence.refreshScreenLock();
    // 收件与通知监听共用同一条常驻通知：开关一翻就让原生重算前台身份
    // （关掉且监听也关着时才撤；开着但没有前台身份会被 ROM 冻结）。
    await _deps.presence.refreshForeground();
    if (value) {
      final result = await _coordinator.startIfEnabled();
      if (!mounted) return;
      setState(() {
        _running = _coordinator.isRunning;
        // 「没同意中转」是本片新增的那一档，机器理由 `not-consented` 用户读不懂 ⇒ 换成人话。
        // T139 ①：注册被限流那一档同理 —— 那一句必须说出"还要等多久、会自动重试"，
        // 只显示机器码或"没在跑"，用户读到的还是"坏了"。
        _startNote = result.started
            ? null
            : (result.reason == 'not-consented'
                  ? l10n.fnthinkConsentNotGranted
                  : _describeStartFailure(result.reason, l10n));
        _busy = false;
      });
      // 开关翻开 ⇒ 协调者刚排过闹钟（或刚因为起不来撤过）：那一行必须跟着重读，
      // 否则它会一直显示翻开之前的样子。不 await：这是显示刷新，开关那一发该做的已经做完了。
      unawaited(_readPresence());
      return;
    }
    _coordinator.stop();
    if (!mounted) return;
    setState(() {
      _running = false;
      _startNote = null;
      _busy = false;
    });
    unawaited(_readPresence());
  }

  /// T197 片2：「锁屏持续接收（更耗电）」。写 prefs 后立刻叫原生对一次锁，
  /// 否则用户翻完开关看到的仍是上一次的状态，直到 5 分钟续期才变。
  Future<void> _toggleScreenKeepalive(bool value) async {
    final settings = _settings;
    if (settings == null || _busy) return;
    setState(() {
      _busy = true;
      _screenKeepalive = value;
    });
    await settings.setScreenKeepalive(value);
    await _deps.presence.refreshScreenLock();
    if (!mounted) return;
    setState(() => _busy = false);
    await _readPresence();
  }

  /// 立即收取（手动跑一轮）。
  ///
  /// "还在途""开关没开""这一轮取到 0 条"是三件不同的事，三句都要分开说 ——
  /// 合并之后用户只剩一句"好像没反应"。
  Future<void> _receiveNow() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    final round = await _coordinator.receiveOnce();
    if (!mounted) return;
    setState(() {
      _running = _coordinator.isRunning;
      if (round.report == null) {
        // T139 ③：没跑成的原因各有各的话 —— "接收没开"只许说给真的没开的那一档，
        // 限流/没同意/签不出名盖在那句话下面，用户照着修的层级就是错的。
        _roundNote = round.skipReason == 'disabled'
            ? l10n.fnthinkReceiveDisabled
            : round.skipReason == 'not-consented'
            ? l10n.fnthinkConsentNotGranted
            : _describeStartFailure(round.skipReason ?? '', l10n);
        _lastRound = null;
      } else if (round.report!.skipped) {
        _roundNote = l10n.fnthinkReceiveSkipped;
      } else {
        _roundNote = null;
        // summary 只有计数（没有标题、正文与消息 id），所以可以直接上界面。
        _lastRound = round.report!.summary;
        _persistFailed = round.report!.persistedFailed;
        _startNote = null;
      }
      _busy = false;
    });
    await _readPresence();
  }

  /// T198 ③：一键自检 —— 跑一轮收取，再把这一屏已有的读数拼成一段**可复制**的文本。
  ///
  /// 三个边界，都是这一页反复守过的那几条：
  ///  - **不新造读数**：这段字里的每一行都来自屏幕上已经显示的那几处（同一份 `diag`、
  ///    同一个 `_lastRoundAt`、同一处授权读数）。自检不是第二个真值源，它只是把它们抄一遍。
  ///  - **不含正文/地址码/签名**：拼进来的是时刻、计数、状态词与布尔；那些字段一个都不进
  ///    —— 这段字要能被贴到任何地方（反馈、工单、群里）。
  ///  - **退避中不硬跑**：那一发必然吃一次 429，只会把"限流"写进自检结论里，盖住真话。
  ///    这一档如实写"退避中，这一轮没跑"。
  Future<void> _runSelfCheck() async {
    final l10n = AppLocalizations.of(context);
    if (_busy) return;
    setState(() => _selfCheckCopied = false);
    final backoff = _backoffActive;
    if (!backoff) {
      await _receiveNow();
      if (!mounted) return;
    }
    final text = _composeSelfCheck(l10n, skippedByBackoff: backoff);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    // 结论落在**这一页**上，不弹 snackbar：轻提示那一族是只许变薄的台账
    // （`ui_style_guards_test`），而"复制到了"这件事本来就该贴着那段字说。
    setState(() {
      _selfCheckText = text;
      _selfCheckCopied = true;
    });
  }

  /// 自检那一段字。逐行都复用屏幕上的那句 l10n（同一句话不许在两处各写一遍）。
  ///
  /// `presence.diag` 缺失（旧原生没有这一格）时那几行**整段不写**：写"暂无记录"会把
  /// "这个版本根本读不到"说成"读到了但没有"。
  String _composeSelfCheck(
    AppLocalizations l10n, {
    required bool skippedByBackoff,
  }) {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}-${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
    final lines = <String>[
      l10n.fnthinkSelfCheckAt(stamp),
      if (skippedByBackoff)
        _backoffText(l10n)
      else
        (_lastRound ?? _roundNote ?? l10n.fnthinkReceiveSkipped),
      _lastRoundAt > 0
          ? l10n.fnthinkLastRoundAt(_presenceClock(_lastRoundAt))
          : l10n.fnthinkLastRoundNever,
      if (_presence?.diag case final FnthinkDiagSnapshot diag) ...[
        diag.lastAlarmFiredAt > 0
            ? l10n.fnthinkDiagAlarmAt(_presenceClock(diag.lastAlarmFiredAt))
            : l10n.fnthinkDiagAlarmNever,
        _diagWorkerText(l10n, diag),
        diag.lastPollAt > 0
            ? l10n.fnthinkDiagPollAt(
                _presenceClock(diag.lastPollAt),
                diag.lastPollStatus.isEmpty
                    ? '—'
                    : fnthinkPollStatusText(l10n, diag.lastPollStatus),
              )
            : l10n.fnthinkDiagPollNever,
        l10n.fnthinkDiagSystem(
          _diagBool(l10n, diag.deviceIdle),
          _diagBool(l10n, diag.batteryOptimizationIgnored),
          _diagBool(l10n, diag.powerSaveMode),
          _diagBool(l10n, diag.exactAlarmAllowed),
        ),
      ],
      _bypassWakeStatusText(l10n),
      if (_presence case final FnthinkPresenceStatus status)
        l10n.fnthinkWorkChain(
          status.presenceWork.isEmpty ? '—' : status.presenceWork,
          status.fanoutWork.isEmpty ? '—' : status.fanoutWork,
          status.fanoutQueue,
        ),
      _serverHealthText(l10n),
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = _contractError;
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: Text(l10n.fnthinkReceive),
        actions: const [
          ModuleGuideAction(topic: ModuleGuideTopic.receiveSettings),
        ],
      ),
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 24),
        children: [
          const ModuleGuideBanner(topic: ModuleGuideTopic.receiveSettings),
          if (error != null)
            FnthinkNote(keyName: 'fnthink-contract-error', text: error)
          else ...[
            // P0：落库失败的消息既没有进收件表、也没有被 ack；服务端重投几次后会过期。
            // 这行警告必须独立于 summary 常驻显示，不能只出现在手动收取那一次的读数里。
            if (_persistFailed > 0)
              FnthinkNote(
                keyName: 'fnthink-persist-failed',
                text: l10n.fnthinkPersistFailedWarning(_persistFailed),
              ),
            // P1-1：那几条现在已经**扣在本机重试队列里**，每轮收取开跑之前再试一遍。
            // 这一行与上面那行是两件事：上面说"这一轮失败了几条"，这一行说"手上还压着几条"
            // （上一轮扣下的、还没补成功的，含跨进程重启之后仍在的）。
            if (_persistQueued case final int queued when queued > 0)
              FnthinkNote(
                keyName: 'fnthink-persist-queued',
                text: l10n.fnthinkPersistQueuedWarning(queued),
              ),
            // P1-1：放弃的那一批要能被看见、也要能被清掉 —— 只留一行日志等于没发生
            // （审计 P1-1 的验收就是这一条：放弃时 UI 有明确计数）。
            if (_persistAbandoned case final int abandoned
                when abandoned > 0) ...[
              FnthinkNote(
                keyName: 'fnthink-persist-abandoned',
                text: l10n.fnthinkPersistAbandonedWarning(abandoned),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FnthinkInlineAction(
                    key: const ValueKey('fnthink-persist-abandoned-clear'),
                    label: l10n.fnthinkPersistAbandonedClear,
                    tone: FnthinkActionTone.neutral,
                    onPressed: _busy ? null : _clearPersistAbandoned,
                  ),
                ],
              ),
            ],
            // 远程执行那一格 T97 片C 搬去「远程控制」独立页了 —— 那件事（别人能不能指挥这台）
            // 与这一页（这台收不收别人的东西）代价不同，混一页会让"我关了接收"被读成
            // "远程执行也关了"。入口在通知引擎 hub 那一行（带前置三选一）。
            _buildReceiveCard(l10n),
            if (_deps.inboxCheck != null) _buildInboxCheckCard(l10n),
          ],
        ],
      ),
    );
  }

  /// T173：收件通知自检。只读原生渠道状态；三个动作都不改收件设置。
  Widget _buildInboxCheckCard(AppLocalizations l10n) {
    final state = _inboxChannelState;
    final issues = state == null
        ? const <FnthinkInboxChannelIssue>[]
        : fnthinkInboxChannelIssues(state);
    return FnthinkCard(
      title: l10n.fnthinkInboxSelfCheckTitle,
      children: [
        if (state != null)
          FnthinkNote(
            keyName: 'fnthink-inbox-selfcheck-state',
            text: issues.isEmpty
                ? l10n.fnthinkInboxSelfCheckOk
                : issues.map((i) => _inboxIssueText(l10n, i)).join('、'),
          ),
        if (_inboxCheckNote case final String note)
          FnthinkNote(keyName: 'fnthink-inbox-selfcheck-note', text: note),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FnthinkInlineAction(
              key: const ValueKey('fnthink-inbox-selfcheck-refresh'),
              label: l10n.fnthinkInboxSelfCheckRefresh,
              tone: FnthinkActionTone.neutral,
              onPressed: _checkingInbox ? null : _refreshInboxCheck,
            ),
            FnthinkInlineAction(
              key: const ValueKey('fnthink-inbox-selfcheck-settings'),
              label: l10n.fnthinkInboxSelfCheckSettings,
              tone: FnthinkActionTone.neutral,
              onPressed: () => _deps.inboxCheck?.openSystemSettings(),
            ),
            FnthinkInlineAction(
              key: const ValueKey('fnthink-inbox-selfcheck-rebuild'),
              label: l10n.fnthinkInboxSelfCheckRebuild,
              tone: FnthinkActionTone.neutral,
              onPressed: _checkingInbox ? null : _rebuildInboxChannel,
            ),
            FnthinkInlineAction(
              key: const ValueKey('fnthink-inbox-selfcheck-test'),
              label: l10n.fnthinkInboxSelfCheckTest,
              tone: FnthinkActionTone.neutral,
              onPressed: _testInboxNotification,
            ),
          ],
        ),
      ],
    );
  }

  /// 幻念旁路唤醒（通知门铃）块：开关 / 门铃应用 / 关键词 / 接收关提示 / 隐私说明。
  ///
  /// 三把新键与接收总开关、转发应用名单互不派生：关转发不影响门铃；关接收时
  /// 只给灰字提示、不禁用门铃开关，是否真的叫醒由原生 enqueueRound 的接收闸判。
  Widget _buildBypassWakeBlock(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FnthinkRowLabel(
          keyName: 'fnthink-bypass-wake-title',
          label: l10n.fnthinkBypassWakeTitle,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInfoNoteBox(
                text: l10n.fnthinkBypassWakeDesc,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(width: 10),
            CupertinoSwitch(
              key: const ValueKey('fnthink-bypass-wake-switch'),
              value: _bypassWakeEnabled,
              onChanged: _busy ? null : _toggleBypassWake,
            ),
          ],
        ),
        if (!_enabled)
          FnthinkNote(
            keyName: 'fnthink-bypass-wake-receive-off',
            text: l10n.fnthinkBypassWakeReceiveOff,
          ),
        FnthinkNote(
          keyName: 'fnthink-bypass-wake-status',
          text: _bypassWakeStatusText(l10n),
        ),
        FnthinkRowLabel(
          keyName: 'fnthink-bypass-wake-app-title',
          label: l10n.fnthinkBypassWakeAppTitle,
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.inputBg(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.separator(context)),
          ),
          child: Row(
            children: [
              const Icon(Icons.android, color: AppColors.blue, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _bypassWakePackage.isEmpty
                          ? l10n.fnthinkBypassWakeAppUnset
                          : (_bypassWakeAppName.isNotEmpty
                                ? _bypassWakeAppName
                                : _bypassWakePackage),
                      style: TextStyle(
                        fontSize: 14,
                        color: _bypassWakePackage.isEmpty
                            ? AppColors.secondaryLabel(context)
                            : AppColors.primaryLabel(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (_bypassWakePackage.isNotEmpty)
                      Text(
                        _bypassWakePackage,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryLabel(context),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SecondaryActionButton(
          keyName: 'fnthink-bypass-wake-pick-app',
          label: l10n.fnthinkBypassWakePickApp,
          onPressed: _busy ? null : _pickBypassWakeApp,
        ),
        FnthinkRowLabel(
          keyName: 'fnthink-bypass-wake-keyword-title',
          label: l10n.fnthinkBypassWakeKeywordTitle,
        ),
        FnthinkNote(
          keyName: 'fnthink-bypass-wake-keyword-desc',
          text: l10n.fnthinkBypassWakeKeywordDesc,
        ),
        TextField(
          key: const ValueKey('fnthink-bypass-wake-keyword'),
          controller: _bypassWakeKeywordController,
          focusNode: _bypassWakeKeywordFocus,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_saveBypassWakeKeyword()),
          onTapOutside: (_) => _bypassWakeKeywordFocus.unfocus(),
          style: TextStyle(
            fontSize: 14,
            color: AppColors.primaryLabel(context),
          ),
          decoration: InputDecoration(
            hintText: l10n.fnthinkBypassWakeKeywordTitle,
            hintStyle: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryLabel(context),
            ),
            filled: true,
            fillColor: AppColors.inputBg(context),
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: AppColors.separator(context)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.blue),
            ),
          ),
        ),
        FnthinkNote(
          keyName: 'fnthink-bypass-wake-privacy',
          text: l10n.fnthinkBypassWakePrivacy,
        ),
      ],
    );
  }

  Widget _buildReceiveCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.fnthinkReceive,
      children: [
        Row(
          children: [
            Expanded(
              child: AppInfoNoteBox(
                text: l10n.fnthinkReceiveDesc,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(width: 10),
            // onChanged 传 null 就是灰态：契约拿不到时这一格不许被翻开。
            CupertinoSwitch(
              key: const ValueKey('fnthink-receive-switch'),
              value: _enabled,
              onChanged: _contractError == null && !_busy
                  ? _toggleReceive
                  : null,
            ),
          ],
        ),
        FnthinkStatusRow(
          keyName: 'fnthink-receive-status',
          dot: _running,
          text: _running ? l10n.fnthinkStatusRunning : l10n.fnthinkStatusIdle,
        ),
        // T197 片2：锁屏后 CPU 保持唤醒，门铃静默假死时看门狗才有机会跑。
        // 默认开（维护者 2026-10-25 拍板），关掉退回「只在屏幕亮着时靠系统调度」。
        FnthinkRowLabel(
          keyName: 'fnthink-screen-keepalive-title',
          label: l10n.fnthinkScreenKeepalive,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInfoNoteBox(
                text: l10n.fnthinkScreenKeepaliveDesc,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(width: 10),
            CupertinoSwitch(
              key: const ValueKey('fnthink-screen-keepalive-switch'),
              value: _screenKeepalive,
              onChanged: _busy ? null : _toggleScreenKeepalive,
            ),
          ],
        ),
        _buildBypassWakeBlock(l10n),
        // T137 验收③：只报**我们自己那侧** + 一键跳系统。
        // 厂商（MIUI 等）的悬浮/锁屏/声音开关不在任何 APK 可读的 API 里（六厂商官方
        // 口径一致），所以这里没有"读回来告诉你哪一档被关了"的那一半 —— 写得出"我们
        // 建的渠道是什么样"，厂商那几枚只能请用户去系统里亲眼核对，跳转直达那一页。
        // T149 片2：那三档 + 厂商层的**整段**摆在这儿读不动（127 字），挪进问号弹层，
        // 页面只留一句"由系统那一侧决定"——正文一字没删（维护者 2026-10-12 第 4 条）。
        HelpNoteRow(
          noteKey: 'fnthink-channel-disclosure',
          helpKey: 'fnthink-channel-disclosure-help',
          text: l10n.fnthinkChannelDisclosureShort,
          helpTitle: l10n.fnthinkReceive,
          helpBody: l10n.fnthinkChannelDisclosure,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: SecondaryActionButton(
            keyName: 'fnthink-open-channel-settings',
            label: l10n.fnthinkOpenChannelSettings,
            onPressed: () =>
                GetIt.instance<PermissionService>().openInboxChannelSettings(),
          ),
        ),
        // 同意门（T56）：**开着开关也不等于同意中转**。这一行在没同意时始终在场，
        // 并把三情形说明摆在按钮后面 —— 用户要能一眼看出"关掉接收"与"不让人中转内容"
        // 是两件不同的事，而后者没有任何一处会自动替他做。
        if (!_consented) ...[
          FnthinkNote(
            keyName: 'fnthink-consent-pending',
            text: l10n.fnthinkConsentPending,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: CupertinoButton.filled(
              key: const ValueKey('fnthink-consent-agree'),
              onPressed: _busy ? null : _grantConsent,
              child: Text(l10n.fnthinkConsentTitle),
            ),
          ),
        ] else ...[
          FnthinkNote(
            keyName: 'fnthink-consent-granted',
            text: l10n.fnthinkConsentGranted,
          ),
          // 撤销那一发（T119）：**同意是一次显式动作，撤销也是** —— 所以它是一枚要点第二下的按钮，
          // 不是把上面那行字改成可点。两处入口（这一页与「幻念推送设置」那一页）调的是
          // **同一个实现** `confirmAndRevokeRelayConsent`，清的是同一枚键 —— 两边各写一遍
          // 迟早一处清了键、另一处还显示"已同意"。
          Align(
            alignment: Alignment.centerLeft,
            child: SecondaryActionButton(
              keyName: 'fnthink-consent-revoke',
              label: l10n.fnthinkConsentRevoke,
              onPressed: _busy ? null : _revokeConsent,
            ),
          ),
          if (_consentResult case final String note)
            FnthinkNote(keyName: 'fnthink-consent-result', text: note),
        ],
        // T60（approach B）：这一台对着当前服务器最近一次发送通没通过。
        // 只在同意之后画 —— 没同意时任何一发都在本机就被挡下（没有"服务器通不通"这回事），
        // 画出来只会把"还没同意"错读成"服务器坏了"。
        if (_consented)
          // T152 片D：这是**状态读数**（最近一发对着当前服务器通没通）⇒ 走带点亮那一枚的
          // `FnthinkStatusRow`。⚠ 那一枚点只说"此刻通／此刻不通"，三档原话（没测过／不通／通）
          // 仍由 `_serverHealthText` 一个人给 —— 点不亮**不等于**"坏了"，那句区分在文字里，
          // 所以这里不许把点当成第二个结论源（T140 那一格量的就是"两枚读数当一枚用"）。
          FnthinkStatusRow(
            keyName: 'fnthink-server-health',
            dot: _serverHealth?.reachable == true,
            text: _serverHealthText(l10n),
          ),
        // 「被杀之后还有没有人去问一次货」（T33 第二片 / §4-9）：这一行读的是**原生那份排程**。
        // 收货循环活着 ≠ 闹钟排着（进程被杀之后正是"循环没了而闹钟还在"），所以两行必须分开说。
        // 还没有读到（读口抛过、或这一页刚起来）时**不画这一行** —— 画一句"没在醒着"是假话。
        if (_presence != null)
          FnthinkNote(
            keyName: _showStreamHealthy
                ? 'fnthink-presence-stream'
                : 'fnthink-presence-next',
            text: _presenceText(l10n),
          ),
        // T180：一次性退避单独一行，与上面的常设节奏分开说；倒计时由一秒一跳的计时器刷新。
        if (_backoffActive)
          FnthinkNote(
            keyName: 'fnthink-presence-backoff',
            text: _backoffText(l10n),
          ),
        // T176 自检：上次成功收取 / 两条 WorkManager 链 / 待发条数。
        // 这三行与上面那一行是同一个问题的四份读数；只给"下一次"会让人以为链一定在跑。
        if (_presence != null)
          FnthinkNote(
            keyName: 'fnthink-last-round-at',
            text: _lastRoundAt > 0
                ? l10n.fnthinkLastRoundAt(_presenceClock(_lastRoundAt))
                : l10n.fnthinkLastRoundNever,
          ),
        if (_presence != null &&
            (_presence!.presenceWork.isNotEmpty ||
                _presence!.fanoutWork.isNotEmpty))
          FnthinkNote(
            keyName: 'fnthink-work-chain',
            text: l10n.fnthinkWorkChain(
              _presence!.presenceWork.isEmpty ? '—' : _presence!.presenceWork,
              _presence!.fanoutWork.isEmpty ? '—' : _presence!.fanoutWork,
              _presence!.fanoutQueue,
            ),
          ),
        // T196：最后一层到底走到哪一步。旧原生没有 `diag` 这一格 ⇒ 整块不画；
        // 有这一格但某一格是 0/空 ⇒ 说"还没有记录"，不把它读成"刚刚发生过"。
        if (_presence?.diag case final FnthinkDiagSnapshot diag) ...[
          FnthinkNote(
            keyName: 'fnthink-diag-alarm',
            text: diag.lastAlarmFiredAt > 0
                ? l10n.fnthinkDiagAlarmAt(_presenceClock(diag.lastAlarmFiredAt))
                : l10n.fnthinkDiagAlarmNever,
          ),
          FnthinkNote(
            keyName: 'fnthink-diag-worker',
            text: _diagWorkerText(l10n, diag),
          ),
          FnthinkNote(
            keyName: 'fnthink-diag-poll',
            text: diag.lastPollAt > 0
                ? l10n.fnthinkDiagPollAt(
                    _presenceClock(diag.lastPollAt),
                    diag.lastPollStatus.isEmpty
                        ? '—'
                        : fnthinkPollStatusText(l10n, diag.lastPollStatus),
                  )
                : l10n.fnthinkDiagPollNever,
          ),
          FnthinkNote(
            keyName: 'fnthink-diag-stream',
            text: diag.lastStreamByteAt > 0
                ? l10n.fnthinkDiagStreamAt(
                    _presenceClock(diag.lastStreamByteAt),
                  )
                : l10n.fnthinkDiagStreamNever,
          ),
          FnthinkNote(
            keyName: 'fnthink-diag-system',
            text: l10n.fnthinkDiagSystem(
              _diagBool(l10n, diag.deviceIdle),
              _diagBool(l10n, diag.batteryOptimizationIgnored),
              _diagBool(l10n, diag.powerSaveMode),
              _diagBool(l10n, diag.exactAlarmAllowed),
            ),
          ),
          if (diag.screenKeepalive != null && diag.screenLockHeld != null)
            FnthinkNote(
              keyName: 'fnthink-diag-screen-lock',
              text: l10n.fnthinkDiagScreenLock(
                _diagBool(l10n, diag.screenKeepalive!),
                _diagBool(l10n, diag.screenLockHeld!),
              ),
            ),
        ],
        // 缺授权时给路径，不替用户调：这两项都要跳系统页，回来由生命周期重读。
        if (_exactAlarmGranted == false) ...[
          FnthinkNote(
            keyName: 'fnthink-exact-alarm-missing',
            text: l10n.fnthinkExactAlarmMissing,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FnthinkInlineAction(
              key: const ValueKey('fnthink-grant-exact-alarm'),
              label: l10n.fnthinkGrantNow,
              tone: FnthinkActionTone.neutral,
              onPressed: _busy ? null : _requestExactAlarm,
            ),
          ),
        ],
        if (_batteryOptimizationIgnored == false) ...[
          FnthinkNote(
            keyName: 'fnthink-battery-opt-missing',
            text: l10n.fnthinkBatteryOptMissing,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FnthinkInlineAction(
              key: const ValueKey('fnthink-grant-battery-opt'),
              label: l10n.fnthinkGrantNow,
              tone: FnthinkActionTone.neutral,
              onPressed: _busy ? null : _requestIgnoreBatteryOptimization,
            ),
          ),
        ],
        // 只有链死那一档给按钮：其余三档按了也不会有任何变化，而界面不许摆一枚不做事的按钮。
        if (_presence != null &&
            _presenceLiveness() == FnthinkPresenceLiveness.dead)
          Align(
            alignment: Alignment.centerLeft,
            child: FnthinkInlineAction(
              key: const ValueKey('fnthink-presence-recover'),
              label: l10n.fnthinkPresenceRecover,
              tone: FnthinkActionTone.neutral,
              onPressed: _busy ? null : _recoverPresence,
            ),
          ),
        if (_startNote != null)
          FnthinkNote(keyName: 'fnthink-start-note', text: _startNote!),
        if (_roundNote != null)
          FnthinkNote(keyName: 'fnthink-round-note', text: _roundNote!),
        if (_lastRound != null)
          FnthinkNote(keyName: 'fnthink-last-round', text: _lastRound!),
        // 这一页的主操作（§1 判据④）：旧写法是一枚左对齐、无填充的 `CupertinoButton`，
        // 与上面那些「行」混在一起分不出主次。
        PrimaryActionButton(
          key: const ValueKey('fnthink-receive-now'),
          label: l10n.fnthinkReceiveNow,
          // T180：退避期间点它只会再吃一次 429（那一发 register 仍是同一个身份但分钟档照记）。
          // 禁用而不是藏掉，旁边的退避行已经说清为什么。
          onPressed: _enabled && !_busy && !_backoffActive ? _receiveNow : null,
        ),
        // T198 ③：一键自检。放在主操作**下面**：它是"出问题了要一份能贴出去的读数"，
        // 不是每天要走的那条路（主操作仍是「立即收取」）。
        FnthinkNote(
          keyName: 'fnthink-selfcheck-desc',
          text: l10n.fnthinkSelfCheckDesc,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FnthinkInlineAction(
            key: const ValueKey('fnthink-selfcheck-run'),
            label: l10n.fnthinkSelfCheck,
            tone: FnthinkActionTone.neutral,
            onPressed: _busy ? null : _runSelfCheck,
          ),
        ),
        // 拼出来的那段字同时也在屏幕上：不让"复制成功"成为唯一的证据
        // （剪贴板读不到时，用户至少还能看见它写了什么）。
        if (_selfCheckCopied)
          FnthinkNote(
            keyName: 'fnthink-selfcheck-copied',
            text: l10n.fnthinkSelfCheckCopied,
          ),
        if (_selfCheckText case final String text)
          SelectableText(
            text,
            key: const ValueKey('fnthink-selfcheck-text'),
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: AppColors.secondaryLabel(context),
            ),
          ),
      ],
    );
  }
}
