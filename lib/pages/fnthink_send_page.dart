import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../models/fnthink_peer.dart';
import '../models/fnthink_remote_execution_record.dart';
import '../services/channel_display.dart';
import '../services/fnthink_contract_loader.dart';
import '../services/fnthink_l2_actions.dart';
import '../services/fnthink_receive_coordinator.dart';
import '../services/fnthink_remote_action_categories.dart';
import '../services/fnthink_remote_action_labels.dart';
import '../services/fnthink_remote_out_record.dart';
import '../services/fnthink_remote_reason_words.dart';
import '../services/fnthink_send_failure_reason.dart';
import '../services/fnthink_send_selfcheck.dart';
import '../services/fnthink_tier_catalog.dart';
import '../services/module_guide.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_input_style.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/fnthink_outcome.dart';
import '../widgets/help_note_button.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/module_guide.dart';
import '../widgets/primary_action_button.dart';
import '../services/fnthink_webhook_targets.dart';
import 'fnthink_consent_gate.dart';
import 'fnthink_peer_detail_page.dart';
import 'fnthink_peers_page.dart';
import 'remote_credential_settings_page.dart';
import 'remote_trigger_filter_page.dart';

import 'package:notice_transmit/widgets/app_page_route.dart';

/// 「发一条」那两档收成一张页（T98 片④）。
///
/// ## 为什么是一张页而不是两件事
/// 这一路原来有**两个形状**：名单行与收件详情走一枚弹层（只有标题＋正文），远程执行那一格走
/// 一张 492 行的页（档位／动作／参数／凭据）。可它们是同一条出站路的两个档 —— 载荷不同，
/// 而签名、能力判定、去重、时间容差、回执、健康度**全共用协调者那一发**。分成两件的下场是：
/// 从名单进去的人根本不知道还有指令那一档，从远程页进去的人以为发一条也得填凭据。
///
/// ## 两档走的仍是既有那一发，不新开通路
/// 都不是第二条 HTTP 路：两档都经 [FnthinkReceiveCoordinator.sendNotice]（指令档是把
/// [RemoteCommandEnvelope] 编成 `text` 走）—— 那一发仍然被签名、仍被服务端按能力判、
/// 仍记送达健康度。多开一条通路的下场是"两条路的权限判定不一样"，而权限判定只有契约一份。
///
/// ## 界面不判协议
/// 这一页判的都只是**界面形状**：那一档在不在词表里、契约点名要参数的动作有没有参数、
/// 该档要不要凭据（直接读契约与 [levelNeedsAuth]）。真执行时对面那台还会再判一遍 ——
/// 本页的判只是"别让人填完才发现发不出去"。
class FnthinkSendPage extends StatefulWidget {
  const FnthinkSendPage({
    super.key,
    required this.deps,
    this.preselectedPeer,
    this.prefillTitle = '',
    this.prefillBody = '',
    this.initialTier = FnthinkSendTier.notice,
  });

  final FnthinkSendDeps deps;

  /// 从哪一行进来的那一台（名单行 / 收件详情的发送方）。null = 进来自己挑。
  ///
  /// 它只是**预选**：那一台仍在名单里被高亮、也仍可换 —— 这一页三个入口共用，
  /// 把对端锁死会让"从收件详情进来才发现想发给另一台"只能退出去重走一遍。
  final String? preselectedPeer;

  /// 「回复／重发」预填的那两格（重发＝原文；回复＝只给标题、正文留空 ⇒ 主操作是灰的）。
  final String prefillTitle;
  final String prefillBody;

  /// 远程执行那一格进来时停在指令档；其余入口停在纯文本档。
  final FnthinkSendTier initialTier;

  @override
  State<FnthinkSendPage> createState() => _FnthinkSendPageState();
}

/// 这一页要碰的三样（原来的 `RemoteSendDeps`，现在两档共用）。
class FnthinkSendDeps {
  const FnthinkSendDeps({
    required this.loadPeers,
    required this.send,
    required this.contractOf,
    required this.saveRemoteExecution,
    this.loadWebhooks,
    this.sendToWebhook,
    this.loadPresence,
    this.onSelfCheckFix,
  });

  /// 名单**只**从读咽喉取（页面不自己排、也不自己读库）。
  final Future<List<FnthinkPeer>> Function() loadPeers;

  /// 那一发。两档同形，只是 `text` 里装的东西不同。
  final Future<FnthinkSendResult> Function({
    required String peer,
    required String title,
    required String text,
  })
  send;

  /// 契约（异步读）。只有指令档需要它 —— 但**进来就读**：档位那一排要当场说得出
  /// "指令档为什么进不去"，等人点下去才发现是另一回事。
  final Future<FnthinkContract> Function() contractOf;

  /// 发起端那一发的留痕写口（T143 片1）。**故意做成必填**：
  /// 少传就编译不过，而不是让「发」那一档永远空着、等有人问起才发现（此前正是后者 ——
  /// 这张表的四个生产写入点全是 in 方向，out 一行都没写过）。
  final Future<void> Function(FnthinkRemoteExecutionRecord record)
  saveRemoteExecution;

  /// 「Webhook 通道」那一组的目标读口（T122）。不传 ⇒ 走生产默认（locator 里那几条通道）。
  /// `null` 读的是"读不出来"，与空名单是两句。
  final Future<List<FnthinkWebhookTarget>?> Function()? loadWebhooks;

  /// 往一条「Webhook 通道」发一条（T122）。不传 ⇒ 走生产默认（`sendFnthinkWebhookMessage`）。
  final Future<FnthinkSendResult> Function({
    required FnthinkWebhookTarget target,
    required String title,
    required String body,
  })?
  sendToWebhook;

  /// 发送前自检里「对端在线状态」的读口。不传 ⇒ 生产走 locator 里的协调者；
  /// 测试可注入固定读数。
  final Future<FnthinkPeerPresenceResult> Function()? loadPresence;

  /// 自检项的跳转替身（widget 测试用；生产不传，走真实页面）。
  final Future<void> Function(FnthinkSelfCheckFix fix)? onSelfCheckFix;
}

/// 两档。枚举而不是布尔：加第三档（比如带附件的那一路）时这里要一起想清楚。
enum FnthinkSendTier { notice, command }

class _FnthinkSendPageState extends State<FnthinkSendPage> {
  FnthinkContract? _contract;
  String? _contractError;

  List<FnthinkPeer>? _peers;

  /// 选中那一台的**地址码**（不是整行记录）。
  ///
  /// 为什么不是 `FnthinkPeer`：三个入口里，收件详情那一路只知道地址（那一行的整条记录
  /// 是它自己从名单里查出来的），而发送那一发要的也只是地址 —— 公钥、档位由协调者按地址
  /// 去库里取。页面存整行记录的话，就得替名单那次读负责，读失败时连"发给谁"都一起丢了。
  late String? _peerAddress = widget.preselectedPeer;

  /// 「Webhook 通道」那一组（T122）：`null` = 读不出来（与空名单是两句）。
  List<FnthinkWebhookTarget>? _webhooks;

  /// 选中的 Webhook 目标。**与 `_peerAddress` 互斥**：两类目标共用一个选中位
  /// （选一边就把另一边清掉）—— 留着两边都"选中"的状态，提交时就得靠第二个判据决定打哪发。
  FnthinkWebhookTarget? _webhook;

  late FnthinkSendTier _tier = widget.initialTier;

  late final TextEditingController _title = TextEditingController(
    text: widget.prefillTitle,
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.prefillBody,
  );

  String _level = '';
  String _item = '';
  final TextEditingController _argument = TextEditingController();
  final TextEditingController _key = TextEditingController();
  final TextEditingController _totp = TextEditingController();

  /// `channel:toggle` 那一条的另两段（T124 A 片：参数由界面生成，不让人手敲冒号串）。
  ///
  /// 族与目标值**只可能是选出来的**（族表在 `kFnthinkRemoteChannelFamilies`，
  /// 目标值是 `on`／`off` 两枚 chip）；只有对面那台的通道号还得自己填 ——
  /// 本机看不见那台的清单，那一格旁边就写着这件事。
  String? _channelFamily;
  bool? _channelWant;

  /// 回传那一条要几条（T124 片B 的 `notifications:report`）。
  ///
  /// 与通道号同一类：**界面只收一个数**，闭区间由契约给（`l2.reports` 的
  /// minItems／maxItems，唯一判据是 `reportCountInRange`）—— 页面不自己抄上下界。
  final TextEditingController _reportCount = TextEditingController();

  /// 关键词那一类（T124 片B 的 `sms:search`）：用户手上只有一枚词，长度区间由契约给。
  final TextEditingController _keyword = TextEditingController();

  /// L3 那两个 `toggle` 项要设成的那一档（null = 没选）。
  ///
  /// ⚠ 发送侧**必填**：契约说 `itemMayCarryTarget` 是"可选"，那是为了老对端不必升级；
  /// 不带目标值的 item 落到对面就是"读当前再翻"，而投递是 at-least-once ⇒ 重投一次回到原状。
  /// 新界面不该产出一种自己知道不幂等的形状。
  bool? _l3Want;

  /// 挡住的那句（**发之前**）：画在页面最上面。
  String? _block;

  /// 那一发的结论（发之后）：画在提交那一格底下。两者分开是因为下一步动作不同 ——
  /// "去把参数填上"与"去对面那台看看为什么没接"不是同一件事。
  String? _note;
  bool _sent = false;
  bool _busy = false;
  bool _checkingSelfCheck = false;
  List<FnthinkSendSelfCheckItem>? _selfChecks;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _argument.dispose();
    _key.dispose();
    _totp.dispose();
    _reportCount.dispose();
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await _loadPeers();
    await _loadWebhooks();
    final contract = await _loadContract();
    if (!mounted) return;
    setState(() {
      if (contract != null) {
        // 指令档默认停在 L2 应用动作（保留既有入口行为）；需要只读基础状态时
        // 切到同列的 L1 档。
        final commandLevels = fnthinkCommandLevels(contract);
        if (commandLevels.contains('L2')) {
          _level = 'L2';
        } else if (commandLevels.isNotEmpty) {
          _level = commandLevels.first;
        } else if (contract.capabilityLevels.isNotEmpty) {
          _level = contract.capabilityLevels.first;
        }
      }
      // 指令档没有契约就进不去 ⇒ 停在纯文本档，而不是画一张填不动的表单。
      if (_tier == FnthinkSendTier.command && contract == null) {
        _tier = FnthinkSendTier.notice;
      }
    });
  }

  Future<void> _loadPeers() async {
    try {
      final rows = await widget.deps.loadPeers();
      if (mounted) setState(() => _peers = rows);
    } catch (_) {
      // 读失败与"真的没有"是两句（`_peers == null` 才是读失败），不许糊成空名单。
      if (mounted) setState(() => _peers = null);
    }
  }

  Future<void> _loadWebhooks() async {
    final loader = widget.deps.loadWebhooks ?? loadFnthinkWebhookTargets;
    try {
      final rows = await loader();
      if (mounted) setState(() => _webhooks = rows);
    } catch (_) {
      if (mounted) setState(() => _webhooks = null);
    }
  }

  Future<FnthinkContract?> _loadContract() async {
    try {
      final contract = await widget.deps.contractOf();
      if (mounted) setState(() => _contract = contract);
      return contract;
    } on FnthinkContractUnavailable catch (e) {
      if (mounted) setState(() => _contractError = e.reason);
      return null;
    } catch (e) {
      if (mounted) setState(() => _contractError = '$e');
      return null;
    }
  }

  /// 这一档**能发**的动作（词表从契约来，页面不写死任何一个动作名）。
  ///
  /// 三档边界互斥：L1 只列只读基础状态查询，L2 只列应用动作（已剔除与 L3
  /// `monitoring` 重叠的旧监听启停动作），L3 只列系统设置。
  List<String> _actionsFor(FnthinkContract contract, String level) =>
      fnthinkActionsForLevel(contract, level);

  bool _needsArgument(FnthinkContract contract, String level) {
    if (level != 'L2') return false;
    return contract.l2ActionsRequiringArgument.contains(_item);
  }

  /// 这一项要的是「要几条」那种参数（T124 片B；判据直接读契约那张表）。
  bool _needsReportArgument(FnthinkContract contract) =>
      _item.isNotEmpty && contract.l2ReportKind(_item) == 'count';

  /// 这一项要的是「搜什么词」那种参数（T124 片B 的 `sms:search`）。
  bool _needsKeywordArgument(FnthinkContract contract) =>
      _item.isNotEmpty && contract.l2ReportKind(_item) == 'keyword';

  /// 这一项是 L3 里那两个 `toggle` 吗（要选"设成哪一档"）。
  ///
  /// 判据来自契约的 `mode`（`grant` 那四项只能"请用户去系统里开"，没有目标值这一说）。
  bool _needsL3Target(FnthinkContract contract) =>
      _level == 'L3' && (contract.l3Settings[_item]?.isToggle ?? false);

  bool _needsCredential(FnthinkContract contract) =>
      levelNeedsAuth(contract, _level);

  /// 交给对面的那两格：**界面选的东西在这里拼成协议形状**（唯一作者是
  /// [buildChannelArgument] 与 [buildL3Item]，本页不自己拼字符串）。
  ///
  /// ⚠⚠ **参数写在 item 的 `/` 后面**（契约 `l2.itemFormat = <family>:<verb>/<参数>`）——
  /// 这不是格式选择：对面那一格判形状与派发**都只读 item 的这一段**
  /// （`fnthink_remote_command_handler_test.dart` 那条用例把两处的区别钉死：
  /// 参数只写在信封的 `argument` 字段里 ⇒ 每一条都被拒成 `missing-argument`，
  /// 而现场看到的是"命令认得、就是没反应"，两个字段长得都像"参数"）。
  String get _wireItem {
    final contract = _contract!;
    if (_needsL3Target(contract)) {
      return buildL3Item(contract, key: _item, want: _l3Want);
    }
    // 分隔符从契约读（`itemGrammar.argumentSeparator`）：同意屏勾出来的整串、对面拆的那把刀
    // 与这里拼的必须是同一枚，写死一处斜杠就是第四份。
    return contract.grantItemWire(base: _item, argument: _wireArgument);
  }

  /// 信封里那个 `argument` 字段：与 item 斜杠段**同源**（同一份拼出来的串）。
  ///
  /// 它不参与对面的动作解析（见 [_wireItem]），但对面的留痕与两段回执读的是它 ——
  /// 不传的话，对面历史那一行会缺"动的到底哪一条"。
  String get _wireArgument {
    final contract = _contract!;
    if (!_needsArgument(contract, _level)) return '';
    // 「要几条」那一条：用户手上只有一枚数，拼出来的就是那个数（十进制文本）。
    // ⚠ 只在 `reportArgumentProblem` 通过时才走到这里（`_commandBlocked` 先拦），
    //   拼出去的是 `int` 的规范写法（`07` 这种前导零在解析那一侧也认，但送到线
    //   上的应当是同一个数）。
    if (_needsReportArgument(contract)) {
      return '${int.tryParse(_reportCount.text.trim()) ?? 0}';
    }
    // 「搜什么词」那一条：用户手上只有一枚词（前后空白去掉；判据与收件那一格同源）。
    if (_needsKeywordArgument(contract)) {
      return _keyword.text.trim();
    }
    return buildChannelArgument(
      contract,
      family: _channelFamily ?? kFnthinkRemoteChannelFamilies.first,
      id: _argument.text.trim(),
      enabled: _channelWant ?? false,
    );
  }

  /// 发出之前那一发的本地校验。**回 null = 可以发**；回一句 = 为什么不发。
  String? _commandBlocked(FnthinkContract contract) {
    final l10n = AppLocalizations.of(context);
    if (_peerAddress == null) return l10n.fnthinkSendNeedsPeer;
    if (!contract.capabilityLevels.contains(_level) ||
        !fnthinkLevelIsCommand(_level)) {
      return l10n.remoteSendLevelUnknown(_level);
    }
    if (_item.isEmpty) return l10n.remoteSendAction;
    if (_needsArgument(contract, _level)) {
      final kind = contract.l2ReportKind(_item);
      if (kind == 'count') {
        // 回传那一条：判据的唯一作者是 `reportArgumentProblem`（与收件那一格同源），
        // 上下界也从契约现取 —— 页面不自己抄一份。
        final min = contract.l2ReportMinItems(_item) ?? 1;
        final max = contract.l2ReportMaxItems(_item) ?? min;
        if (reportArgumentProblem(contract, _item, _reportCount.text) != null) {
          return l10n.remoteSendNeedsReportCount(min, max);
        }
      } else if (kind == 'keyword') {
        final min = contract.l2ReportMinChars(_item) ?? 1;
        final max = contract.l2ReportMaxChars(_item) ?? min;
        if (reportArgumentProblem(contract, _item, _keyword.text) != null) {
          // 同一形态（keyword）现在由四个动作共用：文案按动作分 ——「搜什么词」
          // 「打开哪一条」「搜通话记录里的什么词」「搜通讯录里的什么名字或号码」是四件事。
          return switch (_item) {
            'app:launch' => l10n.remoteSendNeedsShortcutName(min, max),
            'calls:search' => l10n.remoteSendNeedsCallsKeyword(min, max),
            'contacts:search' => l10n.remoteSendNeedsContactsKeyword(min, max),
            _ => l10n.remoteSendNeedsSmsKeyword(min, max),
          };
        }
      } else {
        if (_channelFamily == null) return l10n.remoteSendNeedsFamily;
        // 号空着沿用那一句旧话（"这一项要一个参数（目标通道标识）"）：它说的就是这件事。
        if (_argument.text.trim().isEmpty) return l10n.remoteSendNeedsArgument;
        if (_channelWant == null) return l10n.remoteSendNeedsWant;
      }
    }
    if (_needsL3Target(contract) && _l3Want == null) {
      return l10n.remoteSendNeedsWant;
    }
    if (_needsCredential(contract) &&
        _key.text.trim().isEmpty &&
        _totp.text.trim().isEmpty) {
      return l10n.remoteSendNeedsCredential;
    }
    return null;
  }

  /// 纯文本那一档。
  ///
  /// 为什么**这里**还拦一次空正文（主操作本来就是灰的）：空正文发出去，那边只会收到一句空话，
  /// 而回执照样是"送达"—— 那正是"不静默丢、也不无谓留"那条不变量不想看到的形状。
  /// 这条判据从弹层那一版就在这儿，换了一张页而已：两处判同一件事，早晚有一处改了另一处没改。
  Future<void> _sendNotice() async {
    final peer = _peerAddress;
    if ((peer == null && _webhook == null) || _busy) return;
    if (_body.text.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    // T118 同意门：这一发走的就是那台中转机 ⇒ 先过门（门在一切写入之前）。
    if (!await requireFnthinkRelayConsent(
      context,
      action: l10n.fnthinkSendTierNotice,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _block = null;
      _note = null;
      _sent = false;
    });
    // 两类目标各走各的那一发（T122）：设备＝签名面；Webhook 通道＝长期口令那条面。
    final hook = _webhook;
    final result = hook == null
        ? await widget.deps.send(
            peer: peer!,
            title: _title.text,
            text: _body.text,
          )
        : await (widget.deps.sendToWebhook ?? _defaultSendToWebhook)(
            target: hook,
            title: _title.text,
            body: _body.text,
          );
    if (!mounted) return;
    final sent = result.status == FnthinkSendStatus.accepted;
    final code = sent
        ? ''
        : fnthinkSendFailureReason(
            result: result,
            contract: _contract,
            peers: _peers,
            peerAddress: peer,
            endpointTarget: hook != null,
          );
    final note = fnthinkSendResultText(l10n, result, capabilityReason: code);
    setState(() {
      _busy = false;
      _sent = sent;
      _note = note;
    });
    // T126 片3：结论同时**当场弹一次**。小字留着（它是"这一页现在什么状态"），
    // 但"发出去没有"是一个需要立刻知道答案的问题 —— 12px 灰字常驻，
    // 用户视线回到输入框时并不会去扫它（这正是 T126 那一条报的现象）。
    // ⚠ 正文只有这一个作者：弹层与小字读同一句，两处不许各拼一遍。
    //
    // P3：transportError（传输层失败）时多一枚「重试」按钮 —— P1 已经自动重试了一次，
    // 但那是在用户还不知道的情况下发生的；两次都失败后弹层里给用户一个明确的选择。
    // 只给 transportError：服务端明确拒绝（rejectedUnsigned / rateLimited…）重试没用。
    final retryable = result.status == FnthinkSendStatus.transportError;
    await showFnthinkOutcome(
      context,
      ok: _sent,
      detail: note,
      reason: code,
      retryLabel: retryable ? l10n.retry : null,
      onRetry: retryable ? () => unawaited(_sendNotice()) : null,
    );
  }

  /// 远程指令那一档：载荷编成 [RemoteCommandEnvelope] 之后走**同一发**。
  Future<void> _sendCommand() async {
    final contract = _contract;
    if (contract == null || _busy) return;
    // ⚠ **先算"为什么发不出去"，再判有没有对端**：早退放在判据之前的话，
    //   "没选中对端"这一档就一个字都不说 —— 而用户刚按了那个按钮。
    final blocked = _commandBlocked(contract);
    if (blocked != null) {
      setState(() => _block = blocked);
      return;
    }
    final peer = _peerAddress;
    if (peer == null) return;
    final l10n = AppLocalizations.of(context);
    // T118 同意门：指令档与通知档走**同一条出站**（同一台中转机），所以同一道门。
    // 这一档还带着凭据，先说过门再说"凭据会被带走"那一次确认 —— 顺序反过来会让用户在
    // 「发出去」那一刻才发现真正挡着他的是另一件事。
    if (!await requireFnthinkRelayConsent(
      context,
      action: l10n.fnthinkSendTierCommand,
    )) {
      return;
    }
    if (!mounted) return;
    // 这一发会**带走刚填的凭据**，所以先过二次确认 —— 与 T06「删除一律二次确认」
    // 同一条纪律的另一面：不可撤的动作都要问一次。
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.remoteSendSubmit,
      message: l10n.remoteSendCancelNote,
      confirmText: l10n.remoteSendSubmit,
    );
    if (!ok || !mounted) return;
    // T143 片1+2：**先定这一行的主键，再拼载荷** —— 那枚主键同时是指令里的关联键
    // （`kFnthinkRemoteCorrelationKey`），对面把它原样抄进两段回执，本机才认得回哪一行。
    // ⚠ 次序是硬要求：先 encode 后造行的话，载荷里没有键，回执回来只能停在 pending。
    final openedAt = DateTime.now();
    final execId = newRemoteExecutionId(
      'out|$peer|$_level|$_wireItem|$_wireArgument|'
      '${openedAt.millisecondsSinceEpoch}',
    );
    final wire = RemoteCommandEnvelope.encode(
      level: _level,
      item: _wireItem,
      argument: _wireArgument,
      key: _key.text.trim(),
      totpCode: _totp.text.trim(),
      exec: execId,
    );
    setState(() {
      _busy = true;
      _block = null;
      _note = null;
      _sent = false;
    });
    // 按下这一发先在**本机**留一行 out（此前这张表只有 in 方向的写入点，
    // 于是「发」那一档点进去恒空，而界面上那句"已交出去"是当场说给用户听的）。
    // ⚠ 写在这一次 send **之前**：这一行要回答的第一件事是"我什么时候按的"，而那一发可能在
    //   路上停几秒 —— 期间进程被杀，留下的是一条"按下过、结果不明"的账，而不是什么都没有。
    final outRow = remoteOutRow(
      execId: execId,
      peer: peer,
      level: _level,
      item: _wireItem,
      argument: _wireArgument,
      at: openedAt,
    );
    await widget.deps.saveRemoteExecution(outRow);
    final result = await widget.deps.send(
      peer: peer,
      // ⚠ 标题留空：指令没有标题/正文这个划分，而空标题在标题信封那边是"不套信封"
      //   （见 FnthinkTitleEnvelope 的注释）—— 套一个空标题会给收件端留一个
      //   「有信封而标题为空」的形状，而那与「这条本来没有标题」不可区分。
      title: '',
      text: wire,
    );
    final sent = result.status == FnthinkSendStatus.accepted;
    // 那枚**原始码**只有一个作者：落库、当场那句结论、问号里的说明三处读同一份。
    // 1.6：rejectedCapability 在这里按本机看得到的数据细分成未配对 / 档位不够 /
    // 逐项未授权 / 动作不在词表，存进历史与弹层的都是细分后的码。
    final code = sent
        ? ''
        : fnthinkSendFailureReason(
            result: result,
            contract: contract,
            peers: _peers,
            peerAddress: peer,
            level: _level,
            item: _item,
          );
    // 没交出去 ⇒ 同一行改写成 `failed` + 那枚机器词（`execId` 不变，不留两行）。
    // 交出去 ⇒ 原样停在 `pending`：对面执没执行是两段回执的事，
    // 而回执什么时候回来、回不回都改不了这一格已经定下来的事实（我按下了）。
    // ⚠ 这次写在 `if (!mounted)` **之前**：用户划走这一页不该让账少一行。
    await widget.deps.saveRemoteExecution(
      remoteOutRowAfterSend(outRow, accepted: sent, reason: code),
    );
    if (!mounted) return;
    final note = sent
        ? l10n.remoteSendStartedNote
        : l10n.remoteSendFailed(remoteReasonText(code, l10n));
    setState(() {
      _busy = false;
      _sent = sent;
      _note = note;
      if (_sent) {
        // 发成之后**立刻清掉凭据输入框**：这一页不该留着别人的密钥等人回头再看。
        // （想再发一条就重新填 —— 这是有意的代价，不是顺手加的。）
        _key.clear();
        _totp.clear();
      }
    });
    // T126 片3：指令那一档同样当场弹一次，正文与小字同一个作者（`note`）。
    // 这一档比消息那一档更需要它：`remoteSendStartedNote` 说的是"已交出去"，
    // 而对面到底肯不肯做是后面两段回执的事 —— 弹层里不许提前说成"做完了"。
    //
    // P3：和消息档同一个 transportError 重试逻辑。
    final retryable = result.status == FnthinkSendStatus.transportError;
    await showFnthinkOutcome(
      context,
      ok: sent,
      detail: note,
      reason: code,
      retryLabel: retryable ? l10n.retry : null,
      onRetry: retryable ? () => unawaited(_sendCommand()) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: Text(l10n.fnthinkPeerSend),
        actions: const [
          ModuleGuideAction(topic: ModuleGuideTopic.remoteControl),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 24),
        children: [
          _tierCard(l10n),
          const SizedBox(height: 12),
          // ⚠ 挡住的那句在**最上面**（不是提交那一格底下）：ListView 是懒布局，提交键常常在
          //   视口之外 —— 用户按了它、什么也没发生，而"为什么"在屏幕外。那是这一页最不能
          //   出现的形状（"点了没反应"）。
          if (_block != null)
            FnthinkNote(keyName: 'fnthink-send-blocked', text: _block!),
          // ⚠ 通知档的结论搬到最上面（T122 顺手）：与「挡住的那句」同一条理由 —— 发送页现在有
          //    两张卡（目标二选一 + 载荷），提交键常常在视口之外，按完看不到结果等于"点了没反应"。
          //    ⚠ 只搬通知档：指令档自己那张卡底部本来就有结论位（`remote-send-note`），
          //    两处都画同一句话 = 同一件事有两个作者（用例当场撞到两个候选）。
          if (_note != null && _tier == FnthinkSendTier.notice)
            // T152 片D：这一句是**状态读数**（服务端收下了没有），不是说明文字 ⇒ 走
            // `FnthinkStatusRow`：亮的那一枚点跟着 `_sent` 这一个真值走，与当场弹的那一句
            // `showFnthinkOutcome(ok: _sent, …)` 同源。词仍是原话，一个字没改。
            FnthinkStatusRow(
              keyName: 'fnthink-send-note',
              dot: _sent,
              text: _note!,
            ),
          _targetCard(l10n),
          const SizedBox(height: 12),
          if (_tier == FnthinkSendTier.notice)
            _noticeCard(context, l10n)
          else if (_contract != null) ...[
            _selfCheckCard(l10n),
            const SizedBox(height: 12),
            // T204 ②：档位与动作原来各占一张卡，可它们回答的是同一件事（"这档要做什么"）。
            // 收进同一张卡的两个组（组标题走 `FnthinkRowLabel`），不再让两枚卡套着同一层主语。
            _actionCard(l10n),
            const SizedBox(height: 12),
            _commandSubmitCard(l10n),
          ],
        ],
      ),
    );
  }

  /// 档位那一排：两档是**同一条出发送的两副载荷**，所以并排给，而不是藏在两个入口里。
  Widget _tierCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.fnthinkSendTierLabel,
      children: [
        Row(
          children: [
            Expanded(
              child: FnthinkChoiceChip(
                keyName: 'fnthink-send-tier-notice',
                label: l10n.fnthinkSendTierNotice,
                selected: _tier == FnthinkSendTier.notice,
                onTap: () => _pickTier(FnthinkSendTier.notice),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              // 契约读不到时这一档灰掉并说原因（不是藏起来：藏起来用户以为这一页没这功能）。
              child: FnthinkChoiceChip(
                keyName: 'fnthink-send-tier-command',
                label: l10n.fnthinkSendTierCommand,
                selected: _tier == FnthinkSendTier.command,
                onTap: _contract == null
                    ? null
                    : () => _pickTier(FnthinkSendTier.command),
              ),
            ),
          ],
        ),
        FnthinkNote(
          keyName: 'fnthink-send-tier-note',
          text: l10n.fnthinkSendTierNote,
        ),
        // T122：两档的**区别**也写在页面上（维护者点名要的那一条）—— 通知＝让对面看到一段内容、
        // 不需要任何授权，也不执行动作；指令＝让对面做一件事、要配对关系与档位授权，最高那档还有延时确认。
        HelpNoteRow(
          noteKey: 'fnthink-send-vs-command',
          helpKey: 'fnthink-send-vs-command-help',
          text: l10n.fnthinkSendNoticeVsCommandShort,
          helpTitle: l10n.fnthinkSendTierLabel,
          // T149 片8：这两档的区别（一副只是内容、一副要授权与档位、最高那档还有延时确认）
          // 是用户挑错就要白按一次的那件事 —— 整段进问号，页面上留一行能对上的短说。
          helpBody: l10n.fnthinkSendNoticeVsCommand,
        ),
        if (_contractError != null)
          FnthinkNote(
            keyName: 'remote-send-contract-error',
            text: l10n.fnthinkContractUnavailable(_contractError!),
          ),
      ],
    );
  }

  void _pickTier(FnthinkSendTier tier) {
    if (_tier == tier) return;
    setState(() {
      _tier = tier;
      _block = null;
      _note = null;
      _sent = false;
      _selfChecks = null;
      // 切到指令档时把 Webhook 目标摘掉：那一档只发给设备，留着它等于让一个选不中的
      // 目标继续挂在状态里（提交时还得靠第二个判据决定打哪发）。
      if (tier == FnthinkSendTier.command) _webhook = null;
    });
  }

  /// 「发给谁」那张卡：两类目标**共用同一枚选择器**（T122/T123）。
  ///
  /// 两类是：**已配对的设备**（走签名那一发，对面按能力表判）与 **Webhook 通道**
  /// （走长期口令那条面，天生只是 L1 通知）。并排给而不是分两张页：它们是同一条
  /// "我要发一句话"后面的两种去处 —— 分两处的话，从设备那一档进来的人不知道还能发到通道。
  ///
  /// ⚠ 指令档**只列设备**（一句原因写在原地）：Webhook 那条没有配对关系、也没有档位授权，
  /// 让人选一个根本发不出去的目标是这一族最不该有的形状。
  Widget _targetCard(AppLocalizations l10n) {
    final rows = _peers;
    final hooks = _webhooks;
    final devicesOnly = _tier == FnthinkSendTier.command;
    return FnthinkCard(
      title: l10n.fnthinkSendTargetTitle,
      children: [
        FnthinkRowLabel(
          keyName: 'fnthink-send-target-devices',
          label: l10n.fnthinkSendTargetDevices,
        ),
        if (rows == null)
          HelpNoteRow(
            noteKey: 'remote-send-peers-unknown',
            helpKey: 'remote-send-peers-unknown-help',
            text: l10n.remotePeersReadFailedShort,
            helpTitle: l10n.fnthinkSendTargetTitle,
            // 「读不出来」与「还没配对过」必须是两句：短说留在原地，整段（含"先去设备绑定
            // 那一页看一眼"那条去处）进问号。
            helpBody: l10n.remotePeersReadFailed,
          )
        else if (rows.isEmpty) ...[
          // ⚠ 「还没有配对过任何设备」与「读不出来」是两句：名单空着不是"你可以随便填个地址"。
          //    并且**必须给出去处**（T123）：空态只说"没有"而不给可点的一枚，用户只能自己猜。
          FnthinkNote(
            keyName: 'remote-send-peers-empty',
            text: l10n.fnthinkSendTargetNoPeer,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FnthinkInlineAction(
              key: const ValueKey('fnthink-send-go-pair'),
              label: l10n.fnthinkSendTargetGoPair,
              onPressed: _busy ? null : _openPeersPage,
            ),
          ),
        ] else
          // T204 ①：这一串原来是一排 chip（一行一枚地址码），与配对页／端点页那两枚
          // 「图标块 · 是谁 · 读数 · 选中」的行不是同一种形状。换成 T152 立的公共行件：
          // key 仍落在主文案那枚 `Text` 上（`remote-send-peer-<地址码>` 逐字搬），
          // 排序（`_peers` 原序）与数据源（那一次读库）一个字没动。
          // ⚠ 选中位仍是 `_peerAddress`／`_webhook` 互斥的那一枚，行件不另存状态。
          for (final peer in rows)
            FnthinkPeerRow(
              keyName: 'remote-send-peer-${peer.peerAddress}',
              onTap: _busy
                  ? null
                  : () => setState(() {
                      _peerAddress = peer.peerAddress;
                      _webhook = null;
                    }),
              icon: Icons.phone_android,
              iconColor: AppColors.blue,
              // 地址码仍是主文案的第一段（别名在括号里）：能被对着对面那台核对的，
              // 不能被一个本机编的名字替掉。
              title: peer.whoLabel,
              statusMark: peer.level.isEmpty
                  ? null
                  : FnthinkStatusMark(
                      key: ValueKey(
                        'remote-send-peer-${peer.peerAddress}-level',
                      ),
                      role: FnthinkMarkRole.tier,
                      label: peer.level,
                      color: AppColors.blue,
                    ),
              // 选中那一枚用行尾的对勾，不用 chevron：这一行点下去是"选它"，不是"进详情"。
              trailing: peer.peerAddress == _peerAddress
                  ? Icon(
                      Icons.check_circle,
                      key: ValueKey(
                        'remote-send-peer-${peer.peerAddress}-selected',
                      ),
                      size: 18,
                      color: AppColors.green,
                    )
                  : null,
            ),
        if (devicesOnly)
          HelpNoteRow(
            noteKey: 'fnthink-send-target-webhook-only-notice',
            helpKey: 'fnthink-send-target-webhook-only-notice-help',
            text: l10n.fnthinkSendTargetWebhookOnlyForNoticeShort,
            helpTitle: l10n.fnthinkSendTargetTitle,
            // 这一组**不出现**已经是半个"坏消息"：少一句原因，屏幕上就是一组凭空少了的按钮。
            helpBody: l10n.fnthinkSendTargetWebhookOnlyForNotice,
          )
        else ...[
          const SizedBox(height: 10),
          FnthinkRowLabel(
            keyName: 'fnthink-send-target-webhooks',
            label: l10n.fnthinkSendTargetWebhooks,
          ),
          if (hooks == null)
            HelpNoteRow(
              noteKey: 'fnthink-send-target-webhooks-unknown',
              helpKey: 'fnthink-send-target-webhooks-unknown-help',
              text: l10n.remotePeersReadFailedShort,
              helpTitle: l10n.fnthinkSendTargetWebhooks,
              // ⚠ 这一句今天与设备名单那一组共用同一个 key（「先去设备绑定那一页」的主语
              //   在这里其实是通道）—— 搬位置这一片不顺手改措辞，登记的欠账在 roadmap 的 T149 行。
              helpBody: l10n.remotePeersReadFailed,
            )
          else if (hooks.isEmpty)
            HelpNoteRow(
              noteKey: 'fnthink-send-target-webhooks-empty',
              helpKey: 'fnthink-send-target-webhooks-empty-help',
              text: l10n.fnthinkSendTargetWebhookEmptyShort,
              helpTitle: l10n.fnthinkSendTargetWebhooks,
              // 「去那一页建一条」这条去处必须还在：空态只说"没有"而不给出路 = 让用户自己猜。
              helpBody: l10n.fnthinkSendTargetWebhookEmpty,
            )
          else
            // T204 ①：Webhook 那一组也换同一枚行件（图标块 · 是谁 · 选中对勾）。
            // key 逐字搬：`fnthink-send-target-webhook-<通道 id>` 仍落在主文案那枚 `Text`。
            // ⚠ 副文案留空是刻意的：这一页不该把那条接入地址（含口令那一段）摊在目标列表上。
            for (final hook in hooks)
              FnthinkPeerRow(
                keyName: 'fnthink-send-target-webhook-${hook.channelId}',
                onTap: _busy
                    ? null
                    : () => setState(() {
                        _webhook = hook;
                        _peerAddress = null;
                      }),
                icon: Icons.link,
                iconColor: AppColors.blue,
                title: hook.name,
                trailing: hook.channelId == _webhook?.channelId
                    ? Icon(
                        Icons.check_circle,
                        key: ValueKey(
                          'fnthink-send-target-webhook-${hook.channelId}-selected',
                        ),
                        size: 18,
                        color: AppColors.green,
                      )
                    : null,
              ),
        ],
      ],
    );
  }

  Widget _noticeCard(BuildContext context, AppLocalizations l10n) {
    final empty = _body.text.trim().isEmpty;
    return FnthinkCard(
      title: l10n.fnthinkSendSheetTitle(_peerAddress ?? '—'),
      children: [
        CupertinoTextField(
          key: const ValueKey('fnthink-send-title'),
          controller: _title,
          placeholder: l10n.fnthinkSendTitleHint,
          decoration: appCupertinoInputDecoration(context),
          textCapitalization: TextCapitalization.sentences,
        ),
        const SizedBox(height: 10),
        CupertinoTextField(
          key: const ValueKey('fnthink-send-body'),
          controller: _body,
          placeholder: l10n.fnthinkSendBodyHint,
          decoration: appCupertinoInputDecoration(context),
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        // 这两句讲的是"这一路与端点那一路哪里不一样"，用户是在填内容时才需要知道它 ——
        // 发完之后再告诉他，他已经点过发送了。成段的那句（标题走正文信封）按 T100 的规矩
        // 收进右上角问号，界面上只留这一行短说。
        HelpNoteRow(
          noteKey: 'fnthink-send-boundary',
          helpKey: 'fnthink-send-envelope-help',
          text: l10n.fnthinkSendBoundary,
          helpTitle: l10n.fnthinkSendEnvelopeHelpTitle,
          helpBody: l10n.fnthinkSendEnvelopeNote,
        ),
        const SizedBox(height: 10),
        PrimaryActionButton(
          key: const ValueKey('fnthink-send-submit'),
          // 空正文时主操作**不藏、不换名、只置灰**，并把"为什么"写在键上（这一族的规矩）。
          label: empty ? l10n.fnthinkSendEmptyBody : l10n.fnthinkSendSubmit,
          subtitle: _peerAddress == null && _webhook == null
              ? l10n.fnthinkSendNeedsPeer
              : null,
          onPressed:
              _busy || empty || (_peerAddress == null && _webhook == null)
              ? null
              : _sendNotice,
        ),
      ],
    );
  }

  Future<void> _runSelfCheck() async {
    final contract = _contract;
    if (contract == null || _busy || _checkingSelfCheck) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _checkingSelfCheck = true);
    FnthinkPeer? selected;
    for (final row in _peers ?? const <FnthinkPeer>[]) {
      if (row.peerAddress == _peerAddress) {
        selected = row;
        break;
      }
    }
    final knownItems = _actionsFor(contract, _level);
    final itemKnown = _item.isEmpty || knownItems.contains(_item);
    final loader = widget.deps.loadPresence;
    final presenceOf =
        loader ??
        (GetIt.instance.isRegistered<FnthinkReceiveCoordinator>()
            ? GetIt.instance<FnthinkReceiveCoordinator>().peerPresence
            : null);
    List<FnthinkSendSelfCheckItem> items;
    try {
      items = await runFnthinkSendSelfCheck(
        l10n: l10n,
        contract: contract,
        selectedPeer: selected,
        peerAddress: _peerAddress,
        level: _level,
        item: _item,
        itemKnown: itemKnown,
        levelRequiresAuth: _needsCredential(contract),
        hasCredential:
            _key.text.trim().isNotEmpty || _totp.text.trim().isNotEmpty,
        presenceOf: presenceOf,
      );
    } catch (_) {
      final unread = l10n.remoteSelfCheckPresenceUnread;
      items = [
        FnthinkSendSelfCheckItem(
          id: 'selfcheck-error',
          title: l10n.remoteSelfCheckTitle,
          status: FnthinkSelfCheckStatus.unknown,
          detail: unread,
        ),
      ];
    }
    if (!mounted) return;
    setState(() {
      _checkingSelfCheck = false;
      _selfChecks = items;
    });
  }

  Widget _selfCheckCard(AppLocalizations l10n) {
    final checks = _selfChecks;
    return FnthinkCard(
      title: l10n.remoteSelfCheckTitle,
      children: [
        FnthinkNote(
          keyName: 'remote-selfcheck-short',
          text: l10n.remoteSelfCheckShort,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FnthinkInlineAction(
            key: const ValueKey('remote-selfcheck-run'),
            label: _checkingSelfCheck
                ? l10n.remoteSelfCheckRunning
                : (checks == null
                      ? l10n.remoteSelfCheckRun
                      : l10n.remoteSelfCheckRerun),
            onPressed: _busy || _checkingSelfCheck
                ? null
                : () => unawaited(_runSelfCheck()),
          ),
        ),
        if (checks != null)
          for (final item in checks)
            Padding(
              key: ValueKey('remote-selfcheck-item-${item.id}'),
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _selfCheckIcon(item.status),
                        size: 16,
                        color: _selfCheckColor(item.status),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.detail,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (item.fix != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FnthinkInlineAction(
                        key: ValueKey('remote-selfcheck-fix-${item.id}'),
                        label: item.fix!.actionLabel,
                        onPressed: _busy
                            ? null
                            : () => unawaited(_openSelfCheckFix(item.fix!)),
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  IconData _selfCheckIcon(FnthinkSelfCheckStatus status) => switch (status) {
    FnthinkSelfCheckStatus.ok => Icons.check_circle,
    FnthinkSelfCheckStatus.warn => Icons.warning_amber_rounded,
    FnthinkSelfCheckStatus.blocked => Icons.cancel,
    FnthinkSelfCheckStatus.unknown => Icons.help_outline,
  };

  Color _selfCheckColor(FnthinkSelfCheckStatus status) => switch (status) {
    FnthinkSelfCheckStatus.ok => AppColors.green,
    FnthinkSelfCheckStatus.warn => AppColors.orange,
    FnthinkSelfCheckStatus.blocked => AppColors.red,
    FnthinkSelfCheckStatus.unknown => AppColors.blue,
  };

  Future<void> _openSelfCheckFix(FnthinkSelfCheckFix fix) async {
    final override = widget.deps.onSelfCheckFix;
    if (override != null) {
      await override(fix);
    } else {
      switch (fix.kind) {
        case FnthinkSelfCheckTargetKind.receiveSettings:
          await openFnthinkConsentPage(context);
        case FnthinkSelfCheckTargetKind.remoteSettings:
          await Navigator.of(context).push(
            AppPageRoute<void>(
              builder: (_) => const RemoteCredentialSettingsPage(),
            ),
          );
        case FnthinkSelfCheckTargetKind.localTriggerFilter:
          await Navigator.of(context).push(
            AppPageRoute<void>(
              builder: (_) => RemoteTriggerFilterPage(
                initialMode: fix.filterMode,
                enabledPackages: fix.filterPackages,
              ),
            ),
          );
        case FnthinkSelfCheckTargetKind.peers:
          await _openPeersPage();
        case FnthinkSelfCheckTargetKind.peerDetail:
          final contract = _contract;
          final peer = fix.peer;
          if (contract != null &&
              peer != null &&
              GetIt.instance.isRegistered<FnthinkReceiveCoordinator>()) {
            await Navigator.of(context).push(
              AppPageRoute<void>(
                builder: (_) => FnthinkPeerDetailPage(
                  contract: contract,
                  peer: peer,
                  coordinator: GetIt.instance<FnthinkReceiveCoordinator>(),
                ),
              ),
            );
            await _loadPeers();
          } else {
            await _openPeersPage();
          }
      }
    }
    if (mounted) await _runSelfCheck();
  }

  /// 空名单那条出路（T123）：推到「设备配对」那一页。
  /// ⚠ 用无参构造（它自己从 locator 取依赖）：发送页没有那一包依赖，也不该替它装配。
  Future<void> _openPeersPage() async {
    await Navigator.of(context)
        .push(AppPageRoute<void>(builder: (_) => const FnthinkPeersPage()));
    // 回来重读一次名单：用户很可能就是去那边配对完回来的。
    await _loadPeers();
  }

  /// 生产默认的「发到 Webhook 通道」那一发（测试用 deps 覆盖）。
  static Future<FnthinkSendResult> _defaultSendToWebhook({
    required FnthinkWebhookTarget target,
    required String title,
    required String body,
  }) => sendFnthinkWebhookMessage(target: target, title: title, body: body);

  /// 档位那一组（T204 ②：收进「这一档要做什么」同一张卡，不再单开一张卡）。
  ///
  /// 指令档按契约列三个互斥档位：L1 只读基础状态查询、L2 应用动作、L3 系统设置。
  /// 换档时把那一档用不上的动作摘掉：留着上一个档的动作名，用户会发出一条对方那边
  /// 压根没有的项。
  List<Widget> _levelRows(AppLocalizations l10n) {
    final contract = _contract!;
    return [
      FnthinkRowLabel(
        keyName: 'remote-send-level-label',
        label: l10n.remoteSendLevel,
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final level in fnthinkCommandLevels(contract))
            FnthinkChoiceChip(
              keyName: 'remote-send-level-$level',
              label: level,
              selected: _level == level,
              onTap: _busy
                  ? null
                  : () => setState(() {
                      _level = level;
                      _item = '';
                      _l3Want = null;
                      _channelWant = null;
                    }),
            ),
        ],
      ),
      FnthinkNote(
        keyName: 'remote-send-level-desc',
        text: switch (_level) {
          'L2' => l10n.remoteSendLevelL2,
          'L3' => l10n.remoteSendLevelL3,
          _ => l10n.remoteSendLevelL1,
        },
      ),
    ];
  }

  Widget _actionCard(AppLocalizations l10n) {
    final contract = _contract!;
    final actions = _actionsFor(contract, _level);
    final needsArgument = _item.isNotEmpty && _needsArgument(contract, _level);
    final needsL3Target = _item.isNotEmpty && _needsL3Target(contract);
    return FnthinkCard(
      // 这张卡的主语是「这一档要做什么」：档位与动作是同一条出站指令的两段，
      // 拆成两张卡会让"选哪档"与"选哪项"看起来像两件事。
      title: l10n.fnthinkSendTierCommand,
      children: [
        ..._levelRows(l10n),
        const SizedBox(height: 12),
        FnthinkRowLabel(
          keyName: 'remote-send-action-label',
          label: l10n.remoteSendAction,
        ),
        if (actions.isEmpty)
          FnthinkNote(keyName: 'remote-send-actions-empty', text: l10n.unknown)
        else
          // T146（裁定 5「当前过于杂乱」）：契约派生的动作清单按主题分栏。
          // ⚠ 分栏只改"画在哪一栏底下"：chip 的 key 里仍是契约那个动作名，
          //   按 key 点 chip 的六处用例与闸门的路线一个字都不动。
          //   组标题走 `FnthinkRowLabel`（同意屏那一格的分组标题同一枚件）—— 早前这里用
          //   `FnthinkNote`（12px 正文小字）当标题，两张清单页就会被读出两种层级。
          for (final group in fnthinkRemoteActionGroups(actions)) ...[
            FnthinkRowLabel(
              keyName:
                  'remote-send-action-group-${group.slug.isEmpty ? 'uncategorized' : group.slug}',
              label: fnthinkRemoteCategoryTitle(l10n, group.slug),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final action in group.actions)
                  FnthinkChoiceChip(
                    // key 里仍是契约那个动作名（闸门的路线认它），画出来的换成人话。
                    keyName: 'remote-send-action-$action',
                    label: fnthinkRemoteActionLabel(l10n, action),
                    selected: _item == action,
                    // 换一项时把上一项选的目标档摘掉：留着会拼出一条"用户没选过"的指令。
                    onTap: _busy
                        ? null
                        : () => setState(() {
                            _item = action;
                            _l3Want = null;
                            _channelWant = null;
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        if (needsArgument)
          ...(_needsReportArgument(contract)
              ? _reportArgumentRows(context, l10n)
              : _needsKeywordArgument(contract)
              ? _keywordArgumentRows(context, l10n)
              : _channelArgumentRows(context, l10n)),
        if (needsL3Target) ...[
          const SizedBox(height: 10),
          _wantRow(
            l10n,
            value: _l3Want,
            onKey: 'remote-send-l3-want-on',
            offKey: 'remote-send-l3-want-off',
            onChanged: (v) => setState(() => _l3Want = v),
          ),
        ],
        const SizedBox(height: 8),
        // 凭据那两格**按契约说要不要**显示，不按档位写死（原来是"L1 不给、L2/L3 都给"）：
        // 契约若哪天说 L2 不必带凭据，画两格空输入框就是在暗示"这里要填点什么"。
        if (_needsCredential(contract)) ...[
          FnthinkRowLabel(
            keyName: 'remote-send-key-label',
            label: l10n.remoteSendKeyRequired,
          ),
          CupertinoTextField(
            key: const ValueKey('remote-send-key'),
            controller: _key,
            obscureText: true,
            autocorrect: false,
            decoration: appCupertinoInputDecoration(context),
          ),
          const SizedBox(height: 8),
          FnthinkRowLabel(
            keyName: 'remote-send-totp-label',
            label: l10n.remoteSendTotpRequired,
          ),
          CupertinoTextField(
            key: const ValueKey('remote-send-totp'),
            controller: _totp,
            keyboardType: TextInputType.number,
            autocorrect: false,
            decoration: appCupertinoInputDecoration(context),
          ),
        ],
      ],
    );
  }

  /// 「回传最近 N 条通知」那一项的参数：**一枚数字**，上下界由契约给。
  ///
  /// 为什么不给默认值先填上：一个预填的数会被当成"就这样发"（用户看不出这是他自己
  /// 选的还是页面替他选的），而这一发的语义是"把对面那台的通知原文要过来"——
  /// 要几条应当是一次明确的表态。空着时主操作被挡并说清区间。
  List<Widget> _reportArgumentRows(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final contract = _contract!;
    final min = contract.l2ReportMinItems(_item) ?? 1;
    final max = contract.l2ReportMaxItems(_item) ?? min;
    return [
      const SizedBox(height: 10),
      FnthinkRowLabel(
        keyName: 'remote-send-report-count-label',
        label: l10n.remoteSendReportCountLabel,
      ),
      CupertinoTextField(
        key: const ValueKey('remote-send-report-count'),
        controller: _reportCount,
        placeholder: '$min–$max',
        keyboardType: TextInputType.number,
        autocorrect: false,
        decoration: appCupertinoInputDecoration(context),
        onChanged: (_) => setState(() {}),
      ),
      HelpNoteRow(
        noteKey: 'remote-send-report-count-why',
        helpKey: 'remote-send-report-count-why-help',
        text: l10n.remoteSendReportCountWhyShort,
        helpTitle: l10n.remoteSendReportCountLabel,
        // 「对面拿到的是一条消息，不是一台设备的读取权」是这一发最容易被误读的一句：
        // 整段进问号，页面上留"只回传这段文字"那一半。
        helpBody: l10n.remoteSendReportCountWhy,
      ),
    ];
  }

  /// 「搜什么词」那一项的参数：**一枚词**，长度区间由契约给（T124 片B 的 `sms:search`）。
  ///
  /// ⚠ 提示里写着"对面那台的短信监听关着时这一发不会执行" —— 那件事**本机判不了**
  /// （开关在对面），所以它只能是一句说明，不是一道闸；真拦在对面那一格（执行器）。
  List<Widget> _keywordArgumentRows(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final contract = _contract!;
    final min = contract.l2ReportMinChars(_item) ?? 1;
    final max = contract.l2ReportMaxChars(_item) ?? min;
    // ⚠ 同一个形态（keyword）由四个动作共用：文案按动作分 —— "搜什么词"／
    //   "打开对面登记过的哪一条"／"搜通话记录里的什么词或号码"／
    //   "搜通讯录里的什么名字或号码"。合成一句会把四件事说成一件。
    final label = switch (_item) {
      'app:launch' => l10n.remoteSendShortcutNameLabel,
      'calls:search' => l10n.remoteSendCallsKeywordLabel,
      'contacts:search' => l10n.remoteSendContactsKeywordLabel,
      _ => l10n.remoteSendSmsKeywordLabel,
    };
    final why = switch (_item) {
      'app:launch' => l10n.remoteSendShortcutNameWhy,
      'calls:search' => l10n.remoteSendCallsKeywordWhy,
      'contacts:search' => l10n.remoteSendContactsKeywordWhy,
      _ => l10n.remoteSendSmsKeywordWhy,
    };
    return [
      const SizedBox(height: 10),
      FnthinkRowLabel(keyName: 'remote-send-keyword-label', label: label),
      CupertinoTextField(
        key: const ValueKey('remote-send-keyword'),
        controller: _keyword,
        placeholder: '$min–$max',
        autocorrect: false,
        decoration: appCupertinoInputDecoration(context),
        onChanged: (_) => setState(() {}),
      ),
      FnthinkNote(keyName: 'remote-send-keyword-why', text: why),
    ];
  }

  /// `channel:toggle` 那三段的选法：族（选）＋ 对面那台的通道号（填）＋ 目标档（选）。
  List<Widget> _channelArgumentRows(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return [
      const SizedBox(height: 10),
      FnthinkRowLabel(
        keyName: 'remote-send-family-label',
        label: l10n.remoteSendFamilyLabel,
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final family in kFnthinkRemoteChannelFamilies)
            FnthinkChoiceChip(
              keyName: 'remote-send-family-$family',
              label: channelFamilyName(family),
              selected: (_channelFamily ?? _defaultFamily) == family,
              onTap: _busy
                  ? null
                  : () => setState(() => _channelFamily = family),
            ),
        ],
      ),
      const SizedBox(height: 10),
      FnthinkRowLabel(
        keyName: 'remote-send-arg-label',
        label: l10n.remoteSendArgument,
      ),
      CupertinoTextField(
        key: const ValueKey('remote-send-argument'),
        controller: _argument,
        placeholder: l10n.remoteSendArgument,
        autocorrect: false,
        decoration: appCupertinoInputDecoration(context),
      ),
      HelpNoteRow(
        noteKey: 'remote-send-channel-id-why',
        helpKey: 'remote-send-channel-id-why-help',
        text: l10n.remoteSendChannelIdWhyShort,
        helpTitle: l10n.remoteSendArgument,
        // 「本机看不到对面那台配了哪些通道（要能列得动协议）」是这一格为什么非手填不可的理由，
        // 也是用户填错时唯一能回头核的一句 ⇒ 整段进问号，正文一字没删。
        helpBody: l10n.remoteSendChannelIdWhy,
      ),
      const SizedBox(height: 10),
      _wantRow(
        l10n,
        value: _channelWant,
        onKey: 'remote-send-want-on',
        offKey: 'remote-send-want-off',
        onChanged: (v) => setState(() => _channelWant = v),
      ),
    ];
  }

  /// 「设成开着／设成关掉」那一排。两枚而不是一枚"翻"：重投会翻两次（见 [buildL3Item]）。
  Widget _wantRow(
    AppLocalizations l10n, {
    required bool? value,
    required String onKey,
    required String offKey,
    required ValueChanged<bool> onChanged,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FnthinkChoiceChip(
          keyName: onKey,
          label: l10n.remoteSendWantOn,
          selected: value == true,
          onTap: _busy ? null : () => onChanged(true),
        ),
        FnthinkChoiceChip(
          keyName: offKey,
          label: l10n.remoteSendWantOff,
          selected: value == false,
          onTap: _busy ? null : () => onChanged(false),
        ),
      ],
    );
  }

  String get _defaultFamily => kFnthinkRemoteChannelFamilies.first;

  Widget _commandSubmitCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.remoteSendSubmit,
      children: [
        FnthinkNote(
          keyName: 'remote-send-cancel-note',
          text: l10n.remoteSendCancelNote,
        ),
        PrimaryActionButton(
          key: const ValueKey('remote-send-submit'),
          label: l10n.remoteSendSubmit,
          subtitle: _peerAddress == null ? l10n.fnthinkSendNeedsPeer : null,
          onPressed: _busy ? null : _sendCommand,
        ),
        // ⚠ 已发出/被拒那句留在这底下（"我刚做成了什么"离那个按钮近）；
        //   而"为什么发不出去"（还没填齐）在页面最上面 —— 两者位置不同是刻意的。
        if (_note != null)
          // 与通知档那一枚同一个形状、同一个真值（`_sent`）：两档各画一次结论，
          // 但"亮=服务端收下了"这一枚点在两档里是同一个意思。
          FnthinkStatusRow(
            keyName: 'remote-send-note',
            dot: _sent,
            text: _note!,
          ),
      ],
    );
  }
}

/// 这一档要不要凭据（**唯一出处**：契约 `auth.l2Requires` / `l3Requires`）。
bool levelNeedsAuth(FnthinkContract contract, String level) {
  if (level == 'L3') return contract.remoteExecutionL3RequiresAuth;
  if (level == 'L2') return contract.remoteExecutionL2RequiresAuth;
  return false;
}

/// 发送结论那一句的原话。**全仓唯一一处**：每一档状态说的都是"用户下一步做什么"，
/// 折叠成一句"发送失败"就是让他去点第二下。
///
/// [capabilityReason] 是发送页细分后的拒绝码（未配对 / 档位不够 / 逐项未授权 /
/// 端点拒绝）：rejectedCapability 时优先读它，避免把三种可能混成一句。
String fnthinkSendResultText(
  AppLocalizations l10n,
  FnthinkSendResult result, {
  String capabilityReason = '',
}) {
  final base = switch (result.status) {
    FnthinkSendStatus.accepted => l10n.fnthinkSendSent(result.messageId ?? ''),
    FnthinkSendStatus.rejectedUnsigned => l10n.fnthinkSendRejectedUnsigned,
    FnthinkSendStatus.rejectedCapability =>
      capabilityReason.isEmpty
          ? l10n.fnthinkSendRejectedCapability
          : remoteReasonText(capabilityReason, l10n),
    FnthinkSendStatus.replayed => l10n.fnthinkSendReplayed,
    FnthinkSendStatus.needsCalibration => l10n.fnthinkSendNeedsCalibration,
    FnthinkSendStatus.rateLimited => l10n.fnthinkSendRateLimited(
      result.retryAfterSeconds ?? 0,
    ),
    FnthinkSendStatus.transportError => l10n.fnthinkSendTransportError,
    FnthinkSendStatus.signingUnavailable => l10n.fnthinkSendSigningUnavailable,
    FnthinkSendStatus.preconditionFailed => l10n.fnthinkSendPrecondition(
      (result.reason ?? '').isEmpty
          ? ''
          : remoteReasonText(result.reason!, l10n),
    ),
    FnthinkSendStatus.badInput => l10n.fnthinkSendBadInput,
    FnthinkSendStatus.unparseable => l10n.fnthinkSendUnparseable,
  };
  // 挤位那句话只在真挤掉过东西时才出现。发送端是唯一能看见这件事的地方 ——
  // 服务端那边各条已写了 dropped 回执，但那要等下一次 poll 才看得见。
  if (result.status == FnthinkSendStatus.accepted &&
      result.evicted.isNotEmpty) {
    return '$base ${l10n.fnthinkSendEvicted(result.evicted.length)}';
  }
  return base;
}
