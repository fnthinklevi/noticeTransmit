import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../models/fnthink_pair_request_record.dart';
import '../models/fnthink_peer.dart';
import '../models/fnthink_channel.dart';
import '../services/fnthink_channel_service.dart';
import '../services/fnthink_contract_loader.dart';
import '../services/fnthink_credential_store.dart';
import '../services/fnthink_identity_service.dart';
import '../services/fnthink_pair_link.dart';
import '../services/fnthink_pairing_ack.dart';
import '../services/fnthink_pairing_issue.dart';
import '../services/fnthink_pairing_lifecycle.dart';
import '../services/fnthink_pairing_qr.dart';
import '../services/fnthink_peer_presence_display.dart';
import '../services/fnthink_peer_service.dart';
import '../services/fnthink_receive_coordinator.dart';
import '../services/fnthink_remote_out_record.dart';
import '../services/fnthink_sender_display.dart';
import '../services/module_guide.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/card_action_sheet.dart';
import '../widgets/channel_health_badge.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/fnthink_identity_card.dart';
import '../widgets/fnthink_outcome.dart';
import '../widgets/help_note_button.dart';
import '../widgets/module_guide.dart';
import '../widgets/primary_action_button.dart';
import '../widgets/fnthink_pair_dialog.dart';
import 'fnthink_consent_gate.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/ios_input_dialog.dart';
import 'fnthink_peer_detail_page.dart';
import 'fnthink_qr_scan_page.dart';
import 'fnthink_send_page.dart';

import 'package:notice_transmit/widgets/app_page_route.dart';

/// 这一页要碰的三样依赖。
///
/// 与 `FnthinkSettingsDeps` 分开而不是复用它：那一包还带 presence 与健康度读口，
/// 而设备绑定这一页一个都用不到（留着就是"这一页其实能读那些、只是没读"，
/// 而那种多余的能力正是将来被人顺手用上的那一半）。
class FnthinkPeersDeps {
  FnthinkPeersDeps({
    required this.contracts,
    required this.coordinator,
    required this.loadPeers,
    this.loadPresence,
    FnthinkIdentityService? identity,
    FnthinkChannelStore? channels,
  }) : _injectedChannels = channels,
       identity = identity ?? FnthinkIdentityService();

  factory FnthinkPeersDeps.fromLocator() {
    final coordinator = GetIt.instance<FnthinkReceiveCoordinator>();
    return FnthinkPeersDeps(
      contracts: GetIt.instance<FnthinkContractLoader>(),
      coordinator: coordinator,
      // 名单只从读咽喉取。退回 `DatabaseHelper().loadFnthinkPeers` 的话，页面就会自己长出一份
      // 排序/时间口径，而 `history_page` 那批守卫已经证明过这种分叉是怎么开始的。
      loadPeers: GetIt.instance<FnthinkPeerService>().list,
      // T156 片2：对端年龄只在生产装配里接；测试 harness 不关心这一格时留 null，
      // 页面就不会凭空发一发签名请求（那会让旧用例开始依赖网络替身）。
      loadPresence: coordinator.peerPresence,
    );
  }

  final FnthinkContractLoader contracts;
  final FnthinkReceiveCoordinator coordinator;
  final Future<List<FnthinkPeer>> Function() loadPeers;

  /// 身份卡那一行的公钥读数（T214）。与设置页同一件服务；测试不接时也能返回 null
  /// ⇒ 卡片照实说「未知」，不替它编一把。
  final FnthinkIdentityService identity;

  /// 读一次对端在场状态（T156 片2）。null = 这一页没接这条读口。
  final Future<FnthinkPeerPresenceResult> Function()? loadPresence;
  FnthinkChannelStore? _injectedChannels;

  /// 勾选写嗅喂（T94）＋ 代建通道（T98 片③）。类型是**接口**：这一页今天要读通道、
  /// 按目标找一条、没有就建一条 —— 三件事都得能在测试里被替身钉住。
  ///
  /// ⚠ 缺省是 DI 里那**一个** `FnthinkChannelService`（T104 片②），不 new 第二份 ——
  ///   这一页代建的那条通道要立刻出现在首页那张「当前推送通道」清单里，而清单读的是它的缓存。
  /// ⚠ 但**第一次用到时才解析**：构造这一包的地方比用得到这一格的地方多（设置页的 harness
  ///   每次都构造它），在构造函数里摸 GetIt 会让"这一格从没被碰过"那条路也崩在注册表上。
  FnthinkChannelStore get channels =>
      _injectedChannels ??= GetIt.instance<FnthinkChannelService>();
}

/// 设备绑定（T94 片1）—— 「我和谁有关系」这一页。
///
/// 它从幻念推送页里独立出来，是因为维护者把幻念推送分成两块：**推送引擎**那侧收
/// 渠道设置·设备绑定·发起推送·接收设置·远程执行，**更多页**那处只留这台设备的渠道信息。
/// 绑定是"两台设备之间"的关系，不是"这台设备自己"的属性，所以它归推送引擎那侧 ——
/// 而"两处都能进"这一条要求它必须是一张**独立页**：否则第二处入口只能指向第一处的某一格，
/// 那不是两个入口，是一个入口被指了两次。
class FnthinkPeersPage extends StatefulWidget {
  const FnthinkPeersPage({super.key, this.deps, this.pairLink});

  /// 刚被点开的那条配对链接（#176 片4）。null = 这一页不是从链接进来的。
  ///
  /// ⚠ 它带着那枚一次性口令，所以**只活在这一次导航的参数里**：页面不把它写进 prefs、
  /// 不写进名单表、不拼进日志，处理过一次就再不放回（`_pairLinkHandled`）。
  /// 为什么不在这里自己判格式：判据（载荷名单、`v`、口令形状、档位词表）在包层那份契约
  /// 读口里，页面再判一遍就是第二个作者。
  final FnthinkPairLinkOutcome? pairLink;

  final FnthinkPeersDeps? deps;

  @override
  State<FnthinkPeersPage> createState() => _FnthinkPeersPageState();
}

class _FnthinkPeersPageState extends State<FnthinkPeersPage> {
  late final FnthinkPeersDeps _deps;
  late final FnthinkReceiveCoordinator _coordinator;

  FnthinkContract? _contract;

  /// 契约不可用的原话。非空时整页只显示这一条 —— 弹层里的档位名单要从契约读，
  /// 拿不到契约还让人去配对，等于把一次签出去的请求写进一个说不清含义的地方。
  String? _contractError;

  /// 身份卡要用的凭证存储（T214：卡自己现读，这一页只装配）。
  FnthinkCredentialStore? _credentials;

  /// 配对弹层里「新建口令」成功后递增：换掉身份卡的 key 让它重新现读，避免弹层后面
  /// 那张卡还停在旧口令/旧二维码上（新口令已经挂出，卡不刷新就是在说假话）。
  int _identityRevision = 0;

  List<FnthinkPeer>? _peers;

  /// 名单读失败的原话。与 `null`（还没读）分开：那一句是"读不到"，不能画成"一个都没有"。
  String? _peersError;

  /// 最近一次对端在场读数（T156 片2）。null = 还没读过 / 这一页没接读口。
  FnthinkPeerPresenceResult? _presence;

  /// 这一次读取还没回来。整张名单共用这一档，不给每一行编一个"读取中"。
  bool _presenceLoading = false;

  /// 读取出错的原话（与 `_presence.reason` 分开：一个是抛出来、一个是内核回的）。
  String? _presenceError;

  /// 最近一次答复配对请求的结论（null = 这一页还没答过）。
  ({FnthinkPairRequest request, bool approve, FnthinkPairAnswer answer})?
  _pairAnswer;

  /// 最近一次撤销的结论（null = 这一页还没撤过）。
  ({FnthinkPeer peer, FnthinkPeerRevoke revoke})? _peerRevoke;

  /// 最近一次「配对另一台设备」的结论（null = 这一页还没提交过）。
  FnthinkPairResult? _pairSubmit;

  bool _busy = false;

  /// R354：配对历史的多选态与选中集（只存 request_id，不存整条记录 ——
  /// 账本刷新后行可能换了，按 id 对当前 `pairRequestHistory` 过滤最稳）。
  bool _historySelectMode = false;
  final Set<String> _historySelected = <String>{};

  /// R354：配对历史删除进行中（防连点与并发删同一条）。
  bool _historyWorking = false;

  /// 勾选写不上时的原话（null = 没发生过错）。
  String? _forwardError;

  /// 勾上之后代建通道那一句（T98 片③）：建了还是本来就有 —— 两句不同，不是「成功/失败」。
  String? _forwardChannelNote;

  /// 批准那一屏上那一枚「同意时也把它设为往外发的目标」（T98 片②）。
  ///
  /// ⚠ 它只管**本机这两段**（那一列勾上 ＋ 一条目标=它的通道）。T130 片2 之后服务端一次确认
  ///   会写下**两段授权**，所以"能不能推"这一半不再欠对面一次点击；仍欠的是**逐条项** ——
  ///   对面那一侧的 L2 动作与 L3 设置要它自己在它的同意屏上勾（契约 `reverseGrantItems=empty`），
  ///   这一屏替它点不了，所以结论里必须单独说一句。
  bool _alsoOutbound = false;

  /// 上一次的批准**真的把这两段办掉了**（结论行据此决定要不要说那句"还缺那一半"）。
  /// 每次答复开头清零：留着它，下一次没勾的批准也会跟着说"已经能往它发了"这句假话。
  bool _outboundDone = false;

  /// 那条被点开的链接**这一页已经处理过了**。口令是 singleUse 的：
  /// 重放一次不是"再试一次"，而是"把同一枚口令往被人再看一眼的方向推"，所以一次进入只处理一次。
  bool _pairLinkHandled = false;

  /// 链接判不过（前缀对但载荷不成形 / 契约读不到）。⚠ 这与"没有链接"是两件事：
  /// 后者什么都不该说，前者必须说一句 —— 用户确实点了一条链接，"点了没反应"就是这次任务要修的缺陷形状。
  /// 这里只留一个布尔：那句文案是**同一句**（不分辨哪一种不对），原因留在 outcome 里不进界面。
  bool _pairLinkRejected = false;

  /// T172：收件里发送人怎么显示（备注优先 / 设备名 / 两者）。
  FnthinkSenderDisplayMode _senderMode = FnthinkSenderDisplayMode.aliasFirst;

  @override
  void initState() {
    super.initState();
    _deps = widget.deps ?? FnthinkPeersDeps.fromLocator();
    _coordinator = _deps.coordinator;
    // 链接里带来的那份预填必须**等 `_load` 之后**再处理：弹层的档位来自 `_contract`，
    // 而 `_contract` 是 `_load` 里异步读到的。早一步开弹层，档位那一排就无处可取（当场抛），
    // 表现是"点开了链接，页面闪一下就没了"。
    unawaited(_load().then((_) => _consumePairLink()));
  }

  Future<void> _load() async {
    final FnthinkContract contract;
    try {
      contract = await _deps.contracts.load();
    } on FnthinkContractUnavailable catch (e) {
      if (mounted) setState(() => _contractError = e.reason);
      return;
    }
    if (!mounted) return;
    setState(() {
      _contract = contract;
      _credentials = FnthinkCredentialStore(contract: contract);
    });
    // 进这一页先看一眼本机那一份配对账（T116）。为什么不等下一轮 poll：这一页正是用户
    // "去看看有没有回音"的那一屏，慢一轮的表现是"他打开的是空的，而结论其实早就落了"。
    await _coordinator.reloadPairLedger();
    final senderSettings = await FnthinkSenderDisplaySettings.load();
    if (mounted) setState(() => _senderMode = senderSettings.mode);
    await _loadPeers();
  }

  /// 身份卡的一次现读（T214）：读法只有 `loadFnthinkIdentitySnapshot` 一处。
  Future<FnthinkIdentitySnapshot> _loadIdentity() {
    final credentials = _credentials;
    if (credentials == null) {
      throw StateError('identity card read before the contract is loaded');
    }
    return loadFnthinkIdentitySnapshot(
      credentials: credentials,
      identity: _deps.identity.identity,
    );
  }

  /// 配对页也能挂一枚口令：这一页正是"现在就需要口令"的现场。
  /// 撤销与重置地址码是管理动作，留在设置页。
  Future<FnthinkArmedPairingCode?> _armPairingForCard() async {
    final credentials = _credentials;
    if (credentials == null) return null;
    final armed = await credentials.armPairingCode();
    await credentials.ensureAddressCode();
    await FnthinkPairingLifecycleStore.clear();
    return armed;
  }

  /// 与设置页同一个发布口（协调者）：配对页这一份不许另判一次"服务器收没收到"。
  Future<({bool ok, String? reason})> _publishPairingForCard(
    String pairingCode,
  ) async {
    final result = await _coordinator.publishPairingCode(pairingCode);
    return (
      ok: result.ok,
      reason: result.ok ? null : (result.reason ?? 'no-answer'),
    );
  }

  /// 配对弹层扫码格里「展示自己二维码 / 新建口令」那一枚的读口：
  /// 现读本机身份 + 口令账 → 只有还可用（active / unknown）才给封套后的码；否则 null。
  /// 码的拼装走 `fnthinkPairingQrText` 唯一作者（身份卡同一份）。
  Future<String?> _loadSelfPairingQrForDialog() async {
    final contract = _contract;
    if (contract == null || _credentials == null) return null;
    final snapshot = await _loadIdentity();
    final pairing = snapshot.pairing;
    final lifecycle = pairing == null
        ? null
        : fnthinkPairingLifecycleOf(
            consumed: snapshot.pairingConsumed,
            looksExpired: pairing.looksExpired(
              DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
            acked: null,
          );
    return fnthinkPairingQrText(
      contract: contract,
      addressCode: snapshot.addressCode,
      pairing: pairing,
      lifecycle: lifecycle,
    );
  }

  /// 配对弹层里的「新建口令」：与身份卡那枚同一个流程/同一句结论（`fnthinkIssuePairingCode`
  /// + `fnthinkPairingAckText`），不是第二个实现。返回 true = 已挂出并发布成功，
  /// 弹层会把按钮换成「展示自己二维码」。
  Future<bool> _issuePairingForDialog(BuildContext dialogContext) async {
    final outcome = await fnthinkIssuePairingCode(
      onArm: _armPairingForCard,
      onPublish: _publishPairingForCard,
    );
    if (outcome.armed != null && mounted) {
      setState(() => _identityRevision++);
    }
    if (!dialogContext.mounted) return false;
    if (outcome.credentialError != null) {
      await showFnthinkOutcome(
        dialogContext,
        ok: false,
        detail: outcome.credentialError!,
      );
      return false;
    }
    final armed = outcome.armed;
    if (armed == null) return false;
    final acked = outcome.acked ?? false;
    await showFnthinkOutcome(
      dialogContext,
      ok: acked,
      detail: fnthinkPairingAckText(
        AppLocalizations.of(dialogContext),
        acked: acked,
        note: outcome.note,
      ),
    );
    return acked;
  }

  Future<void> _setSenderMode(FnthinkSenderDisplayMode mode) async {
    await FnthinkSenderDisplaySettings(mode).setMode(mode);
    if (mounted) setState(() => _senderMode = mode);
  }

  /// 勾上 / 取消勾选「这一台可以当幻念通道的目标」（T94）。
  ///
  /// 取消不连带删通道：那一下要断掉的只是「新通道不能选它」，已建好的那一条留着
  /// 并让它在发送时报出「目标未勾选」—— 比偷偷把用户的配置删掉好。
  Future<void> _setForward(FnthinkPeer peer, bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _deps.channels.setForward(peer.peerAddress, value);
      // T98 片③：勾上就**代建**一条目标=这台的通道（已有就不动）。三段链 —— 对方授权／
      // 本机的这一勾／一条目标=它的通道 —— 缺一段就不发，而缺的是哪一段界面上看不出来。
      // ⚠ 只在**勾上**那一支做：取消勾选不连带删通道（服务层那条判据写着为什么）。
      if (value) await _ensureChannelFor(peer);
      await _loadPeers();
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (e) {
      // 写不上就在界面上说一句原话。**不 debugPrint**：这一页的守卫明写「不许打印」
      // （一次性口令不许有第二份去处，而本站日志脱敏 T89 还没配）。
      // 开关是从库里读的，不抬回就等于说屏幕上那个开关是假的。
      if (mounted) {
        setState(() {
          _busy = false;
          _forwardError = '$e';
        });
      }
    }
  }

  /// 保证「目标=这台」的通道存在（T98 片③）。**已有就不动**：用户可能自己改过它的名字
  /// 或主备角色，代建的第二条只会在通道列表里多出一行长得一样的行。
  Future<void> _ensureChannelFor(FnthinkPeer peer) async {
    final channels = await _deps.channels.list();
    final exists = channels.any(
      (c) =>
          c.targetKind == FnthinkChannelTarget.device &&
          c.target == peer.peerAddress,
    );
    if (!exists) {
      await _deps.channels.create(
        id: '${DateTime.now().millisecondsSinceEpoch}-ff',
        name: peer.peerAddress,
        target: peer.peerAddress,
        targetKind: FnthinkChannelTarget.device,
      );
    }
    if (mounted) {
      setState(() => _forwardChannelNote = exists ? 'kept' : 'made');
    }
  }

  Future<void> _loadPeers() async {
    List<FnthinkPeer>? rows;
    String? error;
    try {
      rows = await _deps.loadPeers();
    } catch (e) {
      error = '$e';
      rows = null;
    }
    if (!mounted) return;
    setState(() {
      _peers = rows;
      _peersError = error;
    });
    if (rows == null || rows.isEmpty || _deps.loadPresence == null) {
      setState(() {
        _presence = null;
        _presenceError = null;
        _presenceLoading = false;
      });
      return;
    }
    unawaited(_loadPresence());
  }

  /// 读一次对端在场状态（T156 片2）。
  ///
  /// 它不阻塞名单：名单先画出来，这一格随后补上/报错。失败时**整张名单**只共享一句
  /// 「这次没拿到」—— 不给每一台各画一个"离线"，也不把没读到说成"对方没共享"。
  Future<void> _loadPresence() async {
    if (_presenceLoading) return;
    final load = _deps.loadPresence;
    if (load == null) return;
    setState(() {
      _presenceLoading = true;
      _presenceError = null;
    });
    FnthinkPeerPresenceResult? result;
    String? error;
    try {
      result = await load();
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() {
      _presence = result;
      _presenceError = error;
      _presenceLoading = false;
    });
  }

  /// 一台对端的状态句。加载/失败是整张名单的状态，只在卡片级说一句；
  /// 这一行返回空列表（而不是编一个"离线"）。
  List<Widget> _presenceNote(AppLocalizations l10n, FnthinkPeer peer) {
    final contract = _contract;
    if (contract == null || _presenceLoading) return const <Widget>[];
    final view = fnthinkPeerPresenceView(
      contract: contract,
      result: _presence,
      loading: false,
      peerAddress: peer.peerAddress,
    );
    final line = fnthinkPeerPresenceLine(l10n, view);
    if (line == null) return const <Widget>[];
    final deliveryNote = fnthinkPeerPresenceDeliveryNote(l10n, view.kind);
    return [
      FnthinkNote(
        keyName: 'fnthink-peer-presence-${peer.peerAddress}',
        text: line,
      ),
      // T176：离线 ≠ 发不出去。服务端照收并排队，等它上线再投 —— 这一句与上面
      // 「离线 · 上次收取…」是两件事，合成一句会让用户以为现在发不了。
      if (deliveryNote != null)
        FnthinkNote(
          keyName: 'fnthink-peer-presence-queued-${peer.peerAddress}',
          text: deliveryNote,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = _contractError;
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: Text(l10n.fnthinkPeersTitle),
        actions: const [ModuleGuideAction(topic: ModuleGuideTopic.fnthinkPair)],
      ),
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 24),
        children: [
          const ModuleGuideBanner(topic: ModuleGuideTopic.fnthinkPair),
          if (error != null)
            FnthinkNote(keyName: 'fnthink-peers-contract-error', text: error)
          else ...[
            _buildPairRequests(l10n),
            _buildSentRequests(l10n),
            _buildPeersCard(l10n),
            // T214：本机身份那一格（与设置页同一件共享卡）。放在名单之后：
            // 配对现场先看"对面是谁"，要告诉对面本机是什么时再往下就是这两样。
            if (_credentials != null) ...[
              const SizedBox(height: 12),
              FnthinkIdentityCard(
                key: ValueKey('fnthink-identity-card-$_identityRevision'),
                load: _loadIdentity,
                onArm: _armPairingForCard,
                onPublish: _publishPairingForCard,
                note: l10n.fnthinkPairingPeersHint,
                contract: _contract,
              ),
            ],
            // R354：配对历史挪到设备页最底部（名单与身份卡之后），限高内滚。
            _buildPairHistory(l10n),
          ],
        ],
      ),
    );
  }

  /// 待确认的配对请求那一格。
  ///
  /// 列表**跟着协调者那份账走**（`pairRequestsListenable`）：用户挂出口令之后是盯着屏幕等对面来配的，
  /// 后台每轮带回来的东西要自己上界面。页面不重新 poll（那会长出第二个"这一轮有没有货"的读法），
  /// 也不自己定定时器去翻（那种"什么时候该看"的口径一漏，表现就是列表看着看着不再更新）。
  /// 空列表**不画这一格** —— 一张永远空的表等于让界面猜；但答过一条之后要留着：那一条已经
  /// 是发生过的事，抹掉它等于让界面说"没发生过"。
  Widget _buildPairRequests(AppLocalizations l10n) {
    return ListenableBuilder(
      listenable: _coordinator.pairRequestsListenable,
      builder: (context, _) {
        final requests = _coordinator.pendingPairRequests;
        final answer = _pairAnswer;
        if (requests.isEmpty && answer == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FnthinkCard(
            title: l10n.fnthinkPairRequests,
            children: [
              for (final request in requests)
                ..._pairRequestRows(l10n, request),
              if (answer != null)
                FnthinkNote(
                  keyName: 'fnthink-pair-answer',
                  text: _pairAnswerText(l10n, answer),
                ),
              // 代办了本机这两段 ⇒ 必须跟着说清**还欠哪一段**（T130 片2 之后欠的不再是"对面那次
              // 点击"，而是对面那一侧的逐条勾选：反向授权服务端已经写了，但它恒空清单）。
              // 不说，用户读到的就是"点一次两边什么都通了"这句假话。
              if (answer != null &&
                  answer.approve &&
                  answer.answer.ok &&
                  _outboundDone)
                HelpNoteRow(
                  noteKey: 'fnthink-pair-one-way',
                  helpKey: 'fnthink-pair-one-way-help',
                  text: l10n.fnthinkPairApprovedOneWayShort,
                  helpTitle: l10n.fnthinkPairRequests,
                  // T149 片7：那三句（写下两段授权、各住在被投那台、还欠逐条项）整段进问号，
                  // **正文一字没删** —— 「对面那台自己要勾」这句是这一屏唯一说清"还没全通"的出处。
                  helpBody: l10n.fnthinkPairApprovedOneWay,
                ),
            ],
          ),
        );
      },
    );
  }

  /// 「我发起过的配对请求」那一格（T110 第二面）。
  ///
  /// 这一格答的是维护者那句「我怎么看对方进度？」：上面那一格是"别人等我答"，这里是"我等别人答"。
  /// ⚠ T116 起它读的是**本机那一份账**（`pairLedgerListenable`），不再只读 poll 带回来的内存账：
  ///   那一条要求服务端有 `sentPairRequests` 这条读口（T110 格1 那一片），部署在它之前的服务器
  ///   永远不回这一项 ⇒ 用户发完刷新、屏幕上那一格根本不存在，读起来成了"我没发出去"。
  ///   发起那一刻本机就落了账，所以这一格**不问服务器是新是旧**。
  /// 与待答复那格的三条纪律同源：列表走协调者那份账、页面不自己 poll、空列表**不画这一格**。
  ///
  /// ⚠ 空列表不画，也**不许**画成"没有被拒绝过"：空有三种来路（没发起过／这一台还没读动那份账／
  ///   装了本片之前压根没落过账），而那三种都不是"没有发生过"——一句都不说，比说一句假的诚实。
  /// ⚠ 这一行**没有任何可点的按钮**：本机对这一条能做的事一件都没有（同意只能由对面那台点，
  ///   契约 `pairing.relationshipStoredOn` 把关系记在被投那台的记录上）。摆一枚"重试"会让用户
  ///   以为重扫一次码能替对面点头。
  Widget _buildSentRequests(AppLocalizations l10n) {
    return ListenableBuilder(
      listenable: _coordinator.pairLedgerListenable,
      builder: (context, _) {
        final rows = _coordinator.outgoingPairRequests;
        if (rows.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FnthinkCard(
            title: l10n.fnthinkPairRequestsSent,
            children: [
              for (final row in rows)
                FnthinkNote(
                  keyName: 'fnthink-pair-sent-${row.requestId}',
                  text: l10n.fnthinkPairSentLine(
                    row.peerAddress,
                    row.level.isEmpty ? '—' : row.level,
                    _pairStateWord(l10n, row.status),
                    // 「多久之前」问的是**这一档状态是什么时候成的**：还在等的说它等了多久，
                    // 已答复/已过期的说结论是几时落的。取不到结论时刻（pending 那一条服务端
                    // 还没写过状态变更）才退到发起那一刻 —— 退的是同一件事的更早出处，不是猜。
                    fnthinkAgoLabel(
                          l10n,
                          row.changedAt > 0 ? row.changedAt : row.createdAt,
                        ) ??
                        '—',
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: FnthinkInlineAction(
                  key: const ValueKey('fnthink-pair-refresh'),
                  label: l10n.fnthinkPairRefresh,
                  // T129 片2：这一格讲的是"我在等谁答"，而它原来只能等下一轮 poll 才更新
                  // （提频那一半在片1 已接）。挂在**这一格**而不是页面顶部：问的就是这几行。
                  onPressed: _busy ? null : _refreshPairing,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 手动问一次服务器"对面答了没有"（T129 片2）。
  ///
  /// ⚠ 走协调者那**一个** `receiveOnce()`：页面不自己发 poll、也不自己判"这一轮算不算成功"。
  /// 三件事分开说（与收件页那三句同源）：收取没开（`null`）、这一轮被跳过、跑完了而对面
  /// 还没答 —— 把后两件说成一件，用户就会再点一次，而对第二遍服务端只回一句同形的话。
  Future<void> _refreshPairing() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    final round = await _coordinator.receiveOnce();
    if (!mounted) return;
    // 问完重读一次本机那两份账（发起面与历史共用一份），否则弹层说"跑完了"而格子还是旧的。
    await _loadPeers();
    if (!mounted) return;
    setState(() => _busy = false);
    final report = round.report;
    final ran = report != null && !report.skipped;
    await showFnthinkOutcome(
      context,
      ok: ran,
      // T139 ③：没跑成的原因原话出去 —— "接收没开"只许说给真的没开的那一档，
      // 限流/没同意盖在那句话下面，用户照着修的层级就是错的。
      detail: report == null
          ? (round.skipReason == 'disabled'
                ? l10n.fnthinkReceiveDisabled
                : (round.skipReason ?? l10n.fnthinkReceiveDisabled))
          : report.skipped
          ? l10n.fnthinkReceiveSkipped
          : l10n.fnthinkPairRefreshQuiet,
    );
  }

  /// 「配对历史」那一格（T116：维护者 2026-10-09 要的三面之三）。
  ///
  /// 一行是「{谁发起的} · {对端} · {档位} · {结论} · {结论几时落的}」。**两个主语合在一张表里**，
  /// 不拆两张：这一格答的是"这台设备上配对这件事发生过什么"，按主语拆开会把「我拒绝过的那条」
  /// 与「我等到的那个结论」排成两段互不相干的历史，而用户要的是翻一遍就知道结果。
  /// ⚠ 空列表**不画**，也不说"没有历史"（理由与上面那格同一条；R354 确认维持现状）。
  ///
  /// R354（todo §1.4）：整格挪到设备页最底部（`_buildPeersCard` 与身份卡之后）；历史列表
  /// 限高 `min(320dp, 屏高 40%)` 并内嵌滚动，历史再多也不把整页撑长；卡片底部是管理区
  /// ——「多选」进多选模式（全选 / 按结论选择 / 删除所选），行外长按单条删除；「全部清空」
  /// 走 `clearPairRequestLedger`（清本机 `fnthink_pair_requests`，不碰已配对名单）。
  /// 每条删除都过 [IosDialogActions.askConfirm] 二次确认；既有 key
  /// `fnthink-pair-history-<requestId>` 与 [FnthinkHistoryRow] 的判定语义逐字保留。
  Widget _buildPairHistory(AppLocalizations l10n) {
    return ListenableBuilder(
      listenable: _coordinator.pairLedgerListenable,
      builder: (context, _) {
        final rows = _coordinator.pairRequestHistory;
        if (rows.isEmpty) return const SizedBox.shrink();
        final maxHeight = math.min(
          320.0,
          MediaQuery.sizeOf(context).height * 0.4,
        );
        final selectedIds = <String>{
          for (final row in rows)
            if (_historySelected.contains(row.requestId)) row.requestId,
        };
        final allSelected =
            rows.isNotEmpty && selectedIds.length == rows.length;
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: FnthinkCard(
            title: l10n.fnthinkPairHistoryTitle,
            children: [
              ConstrainedBox(
                key: const ValueKey('fnthink-pair-history-scroll'),
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: ListView.builder(
                  key: const ValueKey('fnthink-pair-history-list'),
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  primary: false,
                  itemCount: rows.length,
                  itemBuilder: (context, index) =>
                      _buildPairHistoryRow(l10n, rows[index]),
                ),
              ),
              const SizedBox(height: 8),
              if (_historySelectMode)
                _buildPairHistorySelectionBar(
                  l10n,
                  rows,
                  selectedIds,
                  allSelected,
                )
              else
                _buildPairHistoryFooter(l10n),
            ],
          ),
        );
      },
    );
  }

  /// 一条配对历史：视觉与派生 key 仍由 [FnthinkHistoryRow] 给出；长按/多选手势挂在
  /// 整行外层（公共件可选回调），不在行内格子长点击件。多选态左侧加勾选框。
  Widget _buildPairHistoryRow(
    AppLocalizations l10n,
    FnthinkPairRequestRecord row,
  ) {
    final historyRow = FnthinkHistoryRow(
      key: ValueKey('fnthink-pair-history-item-${row.requestId}'),
      // T152 片B：那一句「谁 · 要的是哪一档 · 什么结论 · 多久之前」拆成一行的几格 ——
      // 这五件事本来就有五种身份（主语／属性／结论／时刻），排成一行小灰字时那些身份
      // 全被抹平。⚠ key 逐字搬：`fnthink-pair-history-<requestId>` 是判据认的那一枚。
      keyName: 'fnthink-pair-history-${row.requestId}',
      direction: row.outgoing
          ? FnthinkHistoryDirection.outgoing
          : FnthinkHistoryDirection.incoming,
      // 那句话**留着**：箭头与色是加出来的第二道判据，不是替掉词。
      directionLabel: row.outgoing
          ? l10n.fnthinkPairHistoryOutgoing
          : l10n.fnthinkPairHistoryIncoming,
      peerLabel: row.peerAddress,
      // 「要的是 L2」而不是光一枚 `L2`：历史那一行说的是**当时请求的那一档**，
      // 不是这台现在的授权（那在名单行里，两处主语不同）。
      levelChip: row.level.isEmpty
          ? null
          : l10n.fnthinkPairHistoryWants(row.level),
      outcomeLabel: _pairStateWord(l10n, row.status),
      outcomeTone: _pairStateTone(row.status),
      // 没有时刻就不画那一格（画一个 '—' 会把"这一条没带时间"说成"很久以前"）。
      timeLabel: fnthinkAgoLabel(l10n, row.changedAt),
      onTap: _historySelectMode && !_historyWorking
          ? () => _toggleHistorySelection(row.requestId)
          : null,
      onLongPress: !_historySelectMode && !_historyWorking
          ? () => _confirmDeleteHistoryRow(row.requestId)
          : null,
    );
    if (!_historySelectMode) return historyRow;
    return Row(
      children: [
        SizedBox(
          width: 36,
          height: 44,
          child: Checkbox(
            key: ValueKey('fnthink-pair-history-check-${row.requestId}'),
            value: _historySelected.contains(row.requestId),
            activeColor: AppColors.blue,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            onChanged: _historyWorking
                ? null
                : (_) => _toggleHistorySelection(row.requestId),
          ),
        ),
        Expanded(child: historyRow),
      ],
    );
  }

  /// 历史卡片底部（非多选态）：「多选」与「全部清空」。
  Widget _buildPairHistoryFooter(AppLocalizations l10n) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FnthinkInlineAction(
          key: const ValueKey('fnthink-pair-history-manage'),
          label: l10n.fnthinkPairHistoryManage,
          onPressed: _historyWorking
              ? null
              : () => setState(() {
                  _historySelectMode = true;
                  _historySelected.clear();
                }),
        ),
        FnthinkInlineAction(
          key: const ValueKey('fnthink-pair-history-clear-all'),
          label: l10n.fnthinkPairHistoryClearAll,
          tone: FnthinkActionTone.destructive,
          onPressed: _historyWorking ? null : _confirmClearHistory,
        ),
      ],
    );
  }

  /// 历史卡片底部（多选态）：取消 / 全选 / 按结论选择 / 已选计数 / 删除所选。
  Widget _buildPairHistorySelectionBar(
    AppLocalizations l10n,
    List<FnthinkPairRequestRecord> rows,
    Set<String> selectedIds,
    bool allSelected,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FnthinkInlineAction(
          key: const ValueKey('fnthink-pair-history-select-cancel'),
          label: l10n.cancel,
          tone: FnthinkActionTone.neutral,
          onPressed: _historyWorking ? null : _exitHistorySelectMode,
        ),
        FnthinkInlineAction(
          key: const ValueKey('fnthink-pair-history-select-all'),
          label: allSelected
              ? l10n.fnthinkPairHistoryDeselectAll
              : l10n.fnthinkPairHistorySelectAll,
          onPressed: _historyWorking
              ? null
              : () => _toggleSelectAllHistory(rows),
        ),
        FnthinkInlineAction(
          key: const ValueKey('fnthink-pair-history-select-by-outcome'),
          label: l10n.fnthinkPairHistorySelectByOutcome,
          onPressed: _historyWorking
              ? null
              : () => _selectHistoryByOutcome(rows),
        ),
        Text(
          l10n.selectedCount(selectedIds.length),
          key: const ValueKey('fnthink-pair-history-selected-count'),
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        FnthinkFilledAction(
          key: const ValueKey('fnthink-pair-history-delete-selected'),
          compact: true,
          icon: Icons.delete_outline,
          label: l10n.fnthinkPairHistoryDeleteSelected,
          onPressed: selectedIds.isEmpty || _historyWorking
              ? null
              : () => _confirmDeleteSelectedHistory(selectedIds),
        ),
      ],
    );
  }

  void _toggleHistorySelection(String requestId) {
    if (_historyWorking) return;
    setState(() {
      if (!_historySelected.remove(requestId)) {
        _historySelected.add(requestId);
      }
    });
  }

  void _exitHistorySelectMode() {
    if (_historyWorking) return;
    setState(() {
      _historySelectMode = false;
      _historySelected.clear();
    });
  }

  void _toggleSelectAllHistory(List<FnthinkPairRequestRecord> rows) {
    if (_historyWorking) return;
    final ids = rows.map((r) => r.requestId).toSet();
    final allSelected = ids.isNotEmpty && ids.every(_historySelected.contains);
    setState(() {
      if (allSelected) {
        _historySelected.removeAll(ids);
      } else {
        _historySelected
          ..clear()
          ..addAll(ids);
      }
    });
  }

  /// 按结论选择：弹出当前历史里实际出现过的结论词（走共用 CardActionSheet），
  /// 选中某一结论对应的全部行；只改选中集，不删任何记录。
  Future<void> _selectHistoryByOutcome(
    List<FnthinkPairRequestRecord> rows,
  ) async {
    if (_historyWorking || rows.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final groups = <String, List<String>>{};
    for (final row in rows) {
      groups.putIfAbsent(row.status, () => <String>[]).add(row.requestId);
    }
    await CardActionSheet.show(
      context,
      title: l10n.fnthinkPairHistorySelectByOutcome,
      actions: [
        for (final status in groups.keys)
          CardAction(
            icon: Icons.filter_list,
            label: _pairStateWord(l10n, status),
            onTap: () {
              if (!mounted) return;
              setState(() {
                _historySelected
                  ..clear()
                  ..addAll(groups[status]!);
              });
            },
          ),
      ],
    );
  }

  /// 长按单条删除（二次确认；咽喉在本方法里，新增入口也必须走到这里）。
  Future<void> _confirmDeleteHistoryRow(String requestId) async {
    if (_historyWorking) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.fnthinkPairHistoryDeleteOneTitle,
      message: l10n.fnthinkPairHistoryDeleteOneMsg,
      confirmText: l10n.confirmDelete,
      cancelText: l10n.cancel,
      destructive: true,
      barrierDismissible: true,
    );
    if (!ok || !mounted) return;
    setState(() => _historyWorking = true);
    try {
      await _coordinator.deletePairRequestRecord(requestId);
    } catch (_) {
      await _reportHistoryDeleteFailed(l10n);
      return;
    }
    if (!mounted) return;
    setState(() {
      _historyWorking = false;
      _historySelected.remove(requestId);
    });
  }

  /// 多选批量删除（二次确认）。
  Future<void> _confirmDeleteSelectedHistory(Set<String> requestIds) async {
    if (_historyWorking || requestIds.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final ids = requestIds.toList(growable: false);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.fnthinkPairHistoryDeleteSelectedTitle,
      message: l10n.fnthinkPairHistoryDeleteSelectedMsg(ids.length),
      confirmText: l10n.confirmDelete,
      cancelText: l10n.cancel,
      destructive: true,
      barrierDismissible: true,
    );
    if (!ok || !mounted) return;
    setState(() => _historyWorking = true);
    try {
      await _coordinator.deletePairRequestRecords(ids);
    } catch (_) {
      await _reportHistoryDeleteFailed(l10n);
      return;
    }
    if (!mounted) return;
    setState(() {
      _historyWorking = false;
      _historySelected.clear();
      _historySelectMode = false;
    });
  }

  /// 「全部清空」本机配对历史（二次确认）。
  /// 只清 `fnthink_pair_requests` 全部记录，不撤销 `fnthink_peers` 里的已配对设备。
  Future<void> _confirmClearHistory() async {
    if (_historyWorking) return;
    final l10n = AppLocalizations.of(context);
    final count = _coordinator.pairRequestHistory.length;
    if (count == 0) return;
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.fnthinkPairHistoryClearAllTitle,
      message: l10n.fnthinkPairHistoryClearAllMsg(count),
      confirmText: l10n.confirmDelete,
      cancelText: l10n.cancel,
      destructive: true,
      barrierDismissible: true,
    );
    if (!ok || !mounted) return;
    setState(() => _historyWorking = true);
    try {
      await _coordinator.clearPairRequestLedger();
    } catch (_) {
      await _reportHistoryDeleteFailed(l10n);
      return;
    }
    if (!mounted) return;
    setState(() {
      _historyWorking = false;
      _historySelected.clear();
      _historySelectMode = false;
    });
  }

  Future<void> _reportHistoryDeleteFailed(AppLocalizations l10n) async {
    if (!mounted) return;
    setState(() => _historyWorking = false);
    await showFnthinkOutcome(
      context,
      ok: false,
      detail: l10n.fnthinkPairHistoryDeleteFailed,
    );
  }

  /// 那一档状态说哪句话。**词与档的对应不在这里**（在内核那份状态映射里，词表来自契约），
  /// 这里只做措辞 —— 所以契约把 `approved` 改名的那一天，这一句会跟着换，而不是继续说"已同意"。
  String _pairStateWord(AppLocalizations l10n, String status) {
    switch (fnthinkPairRequestStateOf(_contract!, status)) {
      case FnthinkPairRequestState.pending:
        return l10n.fnthinkPairStatePending;
      case FnthinkPairRequestState.approved:
        return l10n.fnthinkPairStateApproved;
      case FnthinkPairRequestState.denied:
        return l10n.fnthinkPairStateDenied;
      case FnthinkPairRequestState.expired:
        return l10n.fnthinkPairStateExpired;
      case FnthinkPairRequestState.unknown:
        // 词表外的值：把原话摊出来。画成"失败"会让人去重扫一次码，而那一发会消耗新口令。
        return l10n.fnthinkPairStateUnknown(status);
    }
  }

  /// 那一档结论上什么色。**只有档，没有词** —— 词是上面那一支给的（对着契约词表）。
  ///
  /// ⚠ `unknown` 走的是"不上色"那一档：本机说不出结论的时候，任何一种颜色都是界面在替本机
  ///   下一个它没有根据的结论（画成灰也不行 —— 灰在这一族里说的是"这一条不再有意义"）。
  FnthinkOutcomeTone _pairStateTone(String status) {
    return switch (fnthinkPairRequestStateOf(_contract!, status)) {
      FnthinkPairRequestState.approved => FnthinkOutcomeTone.approved,
      FnthinkPairRequestState.denied => FnthinkOutcomeTone.denied,
      FnthinkPairRequestState.expired => FnthinkOutcomeTone.expired,
      FnthinkPairRequestState.pending => FnthinkOutcomeTone.pending,
      FnthinkPairRequestState.unknown => FnthinkOutcomeTone.unknown,
    };
  }

  List<Widget> _pairRequestRows(
    AppLocalizations l10n,
    FnthinkPairRequest request,
  ) {
    // 这一档是不是本机够得着的：`grantableLevel` 回 null 就是词表里没有那个词。
    // 词表里没有 ⇒ **同意不许点**（协调者那一发也不会发出去，但把按钮灰掉比让用户点下去
    // 再读一句 `unknown-level:xxx` 诚实），拒绝仍然可以 —— 划掉一条看不懂的请求不需要档位。
    final grantable = _contract?.grantableLevel(request.level);
    final capped = grantable != null && grantable != request.level;
    return [
      FnthinkNote(
        keyName: 'fnthink-pair-request-${request.requestId}',
        text: l10n.fnthinkPairRequestLine(
          // 地址码在前、对面自报的名字在括号里（与名单行同一个格式作者 `fnthinkPeerLabel`）：
          // 用户点同意时要核的是那 18 位，名字只是让人少查一次。它没报过名字 ⇒ 只剩地址码。
          request.label,
          request.level,
          // 「多久之前」只有这一份口径（与通道健康度那句共用同一把尺，见 `fnthinkAgoBucket`）；
          // 服务端没带创建时刻就写 '—'，不拿"此刻"凑一条看起来刚刚请求过的。
          fnthinkAgoLabel(l10n, request.createdAt) ?? '—',
        ),
      ),
      if (capped)
        FnthinkNote(
          keyName: 'fnthink-pair-will-grant-${request.requestId}',
          text: l10n.fnthinkPairWillGrant(grantable),
        ),
      if (grantable == null)
        FnthinkNote(
          keyName: 'fnthink-pair-unknown-level-${request.requestId}',
          text: l10n.fnthinkPairUnknownLevel(request.level),
        ),
      // T174：配对这一屏只回答「同不同意」，不再逐项勾选 —— 默认最小授权（清单为空）。
      // 要放开哪些项，去「已配对设备 → 设备详情 → 权限」改；那里有分组、影响说明与
      // 「允许 / 不允许」两档，比在同意屏上把 18 项一次铺开好读得多。
      Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FnthinkInlineAction(
              key: ValueKey('fnthink-pair-approve-${request.requestId}'),
              label: l10n.fnthinkPairApprove,
              onPressed: grantable == null || _busy
                  ? null
                  : () => _answer(request, true),
            ),
            FnthinkInlineAction(
              key: ValueKey('fnthink-pair-deny-${request.requestId}'),
              label: l10n.fnthinkPairDeny,
              tone: FnthinkActionTone.destructive,
              onPressed: _busy ? null : () => _answer(request, false),
            ),
          ],
        ),
      ),
      // T98 片②：把"批准完之后还要再去下面把那一列勾上、再去通道页建一条"这三下并成一下。
      // 名字说的是它真正做的事 —— 不是"一次配对即双向"（那一条今天做不到：关系存在被投那台）。
      Align(
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.fnthinkPairApproveOutbound,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ),
            CupertinoSwitch(
              key: const ValueKey('fnthink-pair-approve-outbound'),
              value: _alsoOutbound,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _alsoOutbound = v),
            ),
          ],
        ),
      ),
      FnthinkNote(
        keyName: 'fnthink-pair-approve-outbound-desc',
        text: l10n.fnthinkPairApproveOutboundDesc,
      ),
    ];
  }

  /// 名单那一格：每一行是一台对端，能发一条、能撤销。
  Widget _buildPeersCard(AppLocalizations l10n) {
    final rows = _peers;
    final revokeEntry = _peerRevoke;
    return FnthinkCard(
      title: l10n.fnthinkPeersTitle,
      children: [
        // T172：收件里发送人怎么显示。三档至少保留一项 —— 三档都会回落到地址码。
        FnthinkRowLabel(
          label: l10n.fnthinkSenderDisplayLabel,
          keyName: 'fnthink-sender-display',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final mode in FnthinkSenderDisplayMode.values)
              FnthinkChoiceChip(
                keyName: 'fnthink-sender-display-${mode.name}',
                label: switch (mode) {
                  FnthinkSenderDisplayMode.aliasFirst =>
                    l10n.fnthinkSenderDisplayAliasFirst,
                  FnthinkSenderDisplayMode.deviceName =>
                    l10n.fnthinkSenderDisplayDeviceName,
                  FnthinkSenderDisplayMode.both =>
                    l10n.fnthinkSenderDisplayBoth,
                },
                selected: _senderMode == mode,
                onTap: _busy ? null : () => _setSenderMode(mode),
              ),
          ],
        ),
        if (rows == null)
          FnthinkNote(
            keyName: 'fnthink-peers-error',
            text: l10n.fnthinkPeersError(_peersError ?? ''),
          )
        else if (rows.isEmpty)
          FnthinkNote(
            keyName: 'fnthink-peers-empty',
            text: l10n.fnthinkPeersEmpty,
          )
        else ...[
          if (_presenceLoading)
            FnthinkNote(
              keyName: 'fnthink-peer-presence-loading',
              text: fnthinkPeerPresenceLoadingLine(l10n),
            ),
          if (!_presenceLoading &&
              (_presenceError != null || (_presence != null && !_presence!.ok)))
            FnthinkNote(
              keyName: 'fnthink-peer-presence-failed',
              text: fnthinkPeerPresenceFailedLine(
                l10n,
                _presenceError ?? _presence?.reason ?? 'no-presence',
              ),
            ),
          for (final peer in rows) ...[
            // T174：这一行现在有详情页（身份 + 权限），整行可点。「发一条」仍是主操作，
            // 留在行内当文字动作。⚠ key 逐字搬：`fnthink-peer-<地址码>` 落在主文案那枚
            // `Text` 上（六处 `tester.widget<Text>(find.byKey(...)).data` 认的就是宿主）。
            FnthinkPeerRow(
              onTap: _busy ? null : () => _openPeerDetail(peer),
              keyName: 'fnthink-peer-${peer.peerAddress}',
              icon: Icons.phone_android,
              iconColor: AppColors.blue,
              // T128 片1：这一行"是谁"那一段的唯一作者（地址码仍在前，别名在括号里 ——
              // 能被核对的那个东西不能被一个本机编的名字替掉）。
              title: peer.whoLabel,
              // 「它 → 你 · 授到 L2 · 时刻」：方向那句话留着（T98 片① 判的就是这一族有两个方向，
              // 而"是谁"那一格已经由上面那行主文案报了，不必在第二遍里复读）。
              subtitle: l10n.fnthinkPeerLine(
                peer.level,
                fnthinkFormatTime(peer.grantedAt),
              ),
              trailing: _peerMoreButton(l10n, peer),
            ),
            ..._presenceNote(l10n, peer),
            Align(
              alignment: Alignment.centerLeft,
              child: FnthinkInlineAction(
                key: ValueKey('fnthink-peer-send-${peer.peerAddress}'),
                label: l10n.fnthinkPeerSend,
                // 「发一条」挂在**这一行**上而不是页面顶部一个通用按钮：收件人只能是本机
                // 同意过的那几台（名单就是候选全集），让人先在行里选中那台再填内容，
                // 比在弹层里再挑一次少一处可能填错的地址（填错了服务端只会回一句同形的 403）。
                onPressed: _busy ? null : () => _sendTo(peer),
              ),
            ),
            // T94：「这台能不能当幻念通道的目标」是**另一件事**（方向相反：配对是对方能往
            // 这台推，勾选是这台可以往它那边发），所以它挂在**这一行**而不是通道那一格里 ——
            // 放通道那里的话，用户得先知道目标是谁才能回头去名单里开这个权限。
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.fnthinkPeerForwardToggle,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ),
                CupertinoSwitch(
                  key: ValueKey('fnthink-peer-forward-${peer.peerAddress}'),
                  value: peer.forwards,
                  onChanged: _busy ? null : (v) => _setForward(peer, v),
                ),
              ],
            ),
            if (_forwardError != null)
              FnthinkNote(
                keyName: 'fnthink-peer-forward-error',
                text: _forwardError!,
              ),
            if (_forwardChannelNote != null)
              FnthinkNote(
                keyName: 'fnthink-peer-forward-channel',
                text: _forwardChannelNote == 'made'
                    ? l10n.fnthinkPeerForwardChannelMade
                    : l10n.fnthinkPeerForwardChannelKept,
              ),
            FnthinkNote(
              keyName: 'fnthink-peer-forward-hint',
              text: l10n.fnthinkPeerForwardHint,
            ),
          ],
        ],
        if (revokeEntry != null)
          FnthinkNote(
            keyName: 'fnthink-peer-revoke-note',
            text: _peerRevokeText(l10n, revokeEntry),
          ),
        // 点开的那条链接判不过 ⇒ 必须说一句（用户确实点了一下，"没反应"就是这次要修的缺陷形状）。
        // 只给一句、不分辨原因：分辨"哪种不对"对着抄来的链接就是枚举器。
        if (_pairLinkRejected)
          HelpNoteRow(
            noteKey: 'fnthink-pair-link-rejected',
            helpKey: 'fnthink-pair-link-rejected-help',
            text: l10n.fnthinkPairLinkRejectedShort,
            helpTitle: l10n.fnthinkPairPeerTitle,
            // 两种来路（不是幻念链接／协议版本对不上）在这一句里塌成同一说法 —— 搬进问号也不许
            // 趁机分辨原因：界面上能分辨哪种写法能被接受，对着一份抄来的链接就是枚举器。
            helpBody: l10n.fnthinkPairLinkRejected,
          ),
        // 「配对另一台设备」挂在名单这一格里，而不是身份那一格（本机是自己）或页面顶部
        // 一个通用按钮：这一格讲的正是"我和谁有关系"，而这一发要做的就是把一行新的关系挂进去。
        PrimaryActionButton(
          key: const ValueKey('fnthink-pair-peer'),
          label: l10n.fnthinkPairPeer,
          onPressed: _busy ? null : _pairWithPeer,
        ),
        // 提交之后本机这一格不会立刻多出什么：同意由对面那台点，那一行要等下一轮收取才回来。
        // 少了这句，"发过去了"会被读成"已经配上了"，而用户接下来做的动作（发一条试试）当场必失败。
        HelpNoteRow(
          noteKey: 'fnthink-pair-peer-pending',
          helpKey: 'fnthink-pair-peer-pending-help',
          text: l10n.fnthinkPairPeerPendingNoteShort,
          helpTitle: l10n.fnthinkPairPeer,
          helpBody: l10n.fnthinkPairPeerPendingNote,
        ),
        if (_pairSubmit != null)
          FnthinkNote(
            keyName: 'fnthink-pair-peer-note',
            text: fnthinkPairSubmitText(l10n, _pairSubmit!),
          ),
        const SizedBox(height: 8),
        HelpNoteRow(
          noteKey: 'fnthink-peers-boundary',
          helpKey: 'fnthink-peers-boundary-help',
          text: l10n.fnthinkPeersBoundaryShort,
          helpTitle: l10n.fnthinkPeersTitle,
          // T149 片6：74 字那一段（撤销先走服务器、已收通知不删、对面的许可由它自己撤）整段进问号，
          // **正文一字没删** —— 「撤销不会删掉已收到的通知」这句是要紧的承诺。
          helpBody: l10n.fnthinkPeersBoundary,
        ),
      ],
    );
  }

  /// 行尾那枚「⋯」：把**危险与低频**那两发（撤销、改名）从行里收进弹层。
  ///
  /// 为什么收纳（维护者 2026-10-15 方案 阶段3 第 2 条）：三枚同字号、同排在一行下面的文字按钮
  /// 并排时，"不可逆的那一枚"与"只是改个名字"在屏上没有分别 —— 而撤销那一发断掉的是配对关系。
  /// 进了弹层，红色那一档才说得上"这一发做完就回不去"（`CardAction.danger`）。
  ///
  /// ⚠ 主操作「发一条」**不进来**：它是这一行存在的理由，藏进二级弹层等于少一个入口
  ///   （那条纪律在 `feedback-no-redundant-entry-points` 那一族里记着）。
  Widget _peerMoreButton(AppLocalizations l10n, FnthinkPeer peer) {
    return IconButton(
      key: ValueKey('fnthink-peer-more-${peer.peerAddress}'),
      icon: const Icon(Icons.more_horiz, size: 18),
      color: AppColors.secondaryLabel(context),
      // 忙的时候点不动 —— 与搬走那两枚文字按钮同一个语义（置灰，不是藏起来）。
      onPressed: _busy ? null : () => _showPeerActions(l10n, peer),
    );
  }

  /// 打开一台设备的详情页（T174）。契约没到手时不进 —— 权限表整张要从契约现取，
  /// 没有它进去只会看到一张空表或一条装载错误，而用户会读成"这台没有任何权限"。
  Future<void> _openPeerDetail(FnthinkPeer peer) async {
    final contract = _contract;
    if (contract == null) return;
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => FnthinkPeerDetailPage(
          contract: contract,
          peer: peer,
          coordinator: _coordinator,
          // 详情页保存成功后让上一层重读名单：那一行的 `items` 已经变了，
          // 不重读的话退回来看到的还是旧清单（而服务端已经按新的执行）。
          onSaved: _loadPeers,
        ),
      ),
    );
    if (mounted) await _loadPeers();
  }

  Future<void> _showPeerActions(AppLocalizations l10n, FnthinkPeer peer) async {
    // ⚠ 动作由 `CardActionSheet` 在**弹层完全下场之后**才执行（那条时序不变量钉在组件里）：
    //   撤销那一发紧接着要弹二次确认，两层模态交叉退场会在真机上留下一片吞手势的屏障。
    //   标题给的是这一行的称呼（`whoLabel`）：弹层里得看得见"这是谁的菜单"。
    await CardActionSheet.show(
      context,
      title: peer.whoLabel,
      actions: [
        CardAction(
          icon: Icons.verified_user_outlined,
          label: l10n.fnthinkPeerPermissions,
          // 与整行点击同一个去处（T174）。留着它是因为行尾有「⋯」时组件不画 chevron，
          // 整行可点这件事在屏上没有第二个提示。
          onTap: () => _openPeerDetail(peer),
        ),
        CardAction(
          icon: Icons.edit,
          label: l10n.fnthinkPeerRename,
          // T128 片1：别名挂在**这一行**，且刻意不是破坏性色调 —— 它不碰授权、
          // 不碰服务端，改的只是这一行在屏幕上叫什么。地址码不能被它替掉（见 whoLabel）。
          onTap: () => _renamePeer(peer),
        ),
        CardAction(
          icon: Icons.link_off,
          label: l10n.fnthinkPeerRevoke,
          danger: true,
          // 撤销那一发要能连点两下都不出事（服务端幂等），但 `_busy` 仍然拦：
          // 拦的不是"撤两次"，是"两次删行撞在一起"——那种时候界面显示的是哪一次？
          onTap: () => _revoke(peer),
        ),
      ],
    );
  }

  /// 答复一条待确认的配对请求。**同意那一下一定过二次确认** —— 契约把这一步定为
  /// `confirmRequired=true / autoApprove=false`，它存在的意义就是有人看过并点过一次。
  ///
  /// 页面交给协调者的**只有一个布尔**：答复词与档位都由协调者从契约取。弹层上写的那一档是
  /// 契约算出来的（`grantableLevel`），不是对方请求的那一档 —— 让用户在他以为的档位上按下同意，
  /// 而实际授出去的是另一档，那一下点得就没有意义。
  ///
  /// ⚠ 参数写成位置式是给 T06 那条守卫留一个不带 `{` 的签名锚点：`blockAfter` 会停在
  ///    命名参数表那个花括号上，取到的是参数表而不是函数体（这条在收件守卫上砸过一次）。
  Future<void> _answer(FnthinkPairRequest request, bool approve) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final willGrant = _contract?.grantableLevel(request.level) ?? request.level;
    if (approve) {
      // T118 同意门：批准配对＝把这一台记到**那台中转机**的关系列上 ⇒ 内容此后会经服务器走。
      // ⚠ 只拦"同意"那一支：拒绝是**把关系挡在门外**，拦它等于让一个还没同意的人既不能同意、
      //    也不能拒绝 —— 那条请求会一直挂在待处理里（而它没有一个"过期"的本地判据）。
      //    文案用通用那一句：那一格的按钮就叫「同意」，拿它当动作名会读成"同意这件事还要同意"。
      if (!await requireFnthinkRelayConsent(context)) {
        return;
      }
      if (!mounted) return;
      final ok = await IosDialogActions.askConfirm(
        context,
        title: l10n.fnthinkPairAskTitle,
        message: l10n.fnthinkPairAskMsg(request.label, willGrant),
        // 确认键不复用列表里那句"同意"：弹层内外两句一模一样，用户分不清自己点的是哪一个，
        // 而 `find.text` 会一次抓到两个。
        confirmText: l10n.confirm,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    _outboundDone = false;
    final answer = await _coordinator.confirmPairing(
      request: request,
      approve: approve,
      // T174：配对这一屏只给档位、**不给逐项**（默认最小授权）。放开哪些项由配对完成后的
      // 设备详情 → 权限页改；拒绝那一支本来也不许带清单（契约 itemsMustBeEmptyOnDeny）。
      items: const <String>[],
    );
    // T171：成功同意一次 ⇒ 本机刚挂出的那枚口令已经用掉了。标记在**答复成功之后**写，
    // 失败/拒绝都不算「用过」（那两件事之后那枚码仍可被重试）。
    if (approve && answer.ok) {
      await FnthinkPairingLifecycleStore.markConsumed();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pairAnswer = (request: request, approve: approve, answer: answer);
    });
    // 名单是这一发的**后果**：不重读一次，用户点完同意，下面那格还是旧的（而它的存在意义
    // 正是"我同意过谁"）。重读走的是同一个读咽喉，不是页面自己数一遍。
    await _loadPeers();
    // T98 片②：勾了就把**本机这两段**当场办掉。为什么放在 `_loadPeers()` 之后：那两段要的
    // 是"名单里已经有这一台"，而这一台正是刚才那一发写进去的 —— 早一步做就是在一行还不存在
    // 的记录上写勾选。
    if (approve && answer.ok && _alsoOutbound) {
      FnthinkPeer? row;
      for (final p in _peers ?? const <FnthinkPeer>[]) {
        if (p.peerAddress == request.requester) row = p;
      }
      // 名单里没有那一行 ⇒ 一段都不代办，也不再补一句"没建成"：上面 `fnthink-pair-answer`
      // 那句说的就是为什么（写不进去／档位不认／换过钥），补第二句是替那句撒第二次谎。
      if (row != null) {
        await _setForward(row, true);
        // 写失败时 `_setForward` 已经把原话放进 `_forwardError`，那句"这边已经能往它发了"
        // 就跟着不许出现。
        _outboundDone = _forwardError == null;
      }
    }
    if (!mounted) return;
    setState(() {});
    // T126：答完那一下要**当场**看得见。下面那格的小字是"事后翻回来还在"的地方，两处同一句
    // 原话（都走 [_pairAnswerText]），这里不另拼措辞 —— 另拼就是第二个词表。
    final entry = _pairAnswer;
    if (entry != null) {
      await showFnthinkOutcome(
        context,
        ok: entry.answer.ok,
        detail: _pairAnswerText(l10n, entry),
      );
    }
  }

  /// 最近一次答复的结论。⚠ 档位那一格用的是**服务端回的** `grantedLevel`，不是用户点的那一档：
  /// 封顶（`pairConfirm.levelCeilingFrom`）在服务端那侧也判一次，本机以为给到了而对面记低了
  /// 是完全可能的，而名单以后就是按这一列显示"我给过谁哪一档"的。
  String _pairAnswerText(
    AppLocalizations l10n,
    ({FnthinkPairRequest request, bool approve, FnthinkPairAnswer answer})
    entry,
  ) {
    final answer = entry.answer;
    if (!answer.ok) return l10n.fnthinkPairFailed(answer.reason ?? 'no-answer');
    final peer = entry.request.requester;
    if (!entry.approve) return l10n.fnthinkPairDenied(peer);
    final skipped = answer.skipped;
    if (skipped == FnthinkPeerSkip.grantedLevelUnusable) {
      return l10n.fnthinkPairNoGrantedLevel;
    }
    if (skipped == FnthinkPeerSkip.storeUnavailable) {
      return l10n.fnthinkPeerStoreUnavailable;
    }
    if (skipped == FnthinkPeerSkip.writeFailed) {
      return l10n.fnthinkPeerWriteFailed;
    }
    if (answer.wrote == FnthinkPeerWrite.keySwapped) {
      return l10n.fnthinkPairKeySwapped(peer);
    }
    final granted = answer.result.grantedLevel;
    if (granted == null) return l10n.fnthinkPairNoGrantedLevel;
    return l10n.fnthinkPairApproved(peer, granted);
  }

  /// 划掉名单里的一台（T31 B 片那一发的入口）。
  ///
  /// ⚠ 参数写成位置式，与 [_answer] 同一条理由：T06 那条守卫的锚点要不带 `{` 的签名
  ///    （`blockAfter` 会停在命名参数表那个花括号上，取到的是参数表而不是函数体）。
  /// ⚠ 页面**只交一个 bool 之外的东西都没有**：撤谁、先后怎么做、`revoked:false` 算不算成，
  ///    全在协调者那一处。页面自己先删行再发请求的话，"授权还在而来源消失"那一种就长在界面里了。
  Future<void> _revoke(FnthinkPeer peer) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.fnthinkRevokeAskTitle,
      message: l10n.fnthinkRevokeAskMsg(peer.peerAddress),
      // 弹层里的确认键不写"撤销"：那与列表里那个按钮同词，`find.text` 一次抓到两个，
      // 而用户也分不清自己点的是"要撤"还是"只是打开了弹层"。
      confirmText: l10n.confirm,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final revoke = await _coordinator.revokePeer(peer);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _peerRevoke = (peer: peer, revoke: revoke);
    });
    // 撤成了那一行就不该再显示；没撤成也要重读一次，因为界面那句结论说的是"此刻名单什么样"。
    // 重读走同一个读咽喉，不是页面自己数一遍（那会长出第二个排序/时间口径）。
    await _loadPeers();
  }

  /// 给这一行起（或抹）一个本机名字（T128 片1）。
  ///
  /// 三件事必须分开说：**改了**、**抹了**、**这一行已经不在了**。
  /// 把第三件说成前两件，用户会带着一张其实没有那台的名单去核对对面；
  /// 而把"抹了"说成"改成了「」"是更常见的假绿 —— 空串也是一种有效的新名字吗？不是，
  /// 那是"这台没有别名"，行里就只剩地址码。
  Future<void> _renamePeer(FnthinkPeer peer) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final typed = await showIosInputDialog(
      context,
      title: l10n.fnthinkPeerRenameTitle,
      initialText: peer.alias,
      // 取消回 null（一个字都不改）；确认回字符串，可能是空串（那就是"抹掉名字"）。
    );
    if (typed == null || !mounted) return;
    setState(() => _busy = true);
    final alias = FnthinkPeer.normalizeAlias(typed);
    final ok = await GetIt.instance<FnthinkPeerService>().rename(
      peer.peerAddress,
      alias,
    );
    if (!mounted) return;
    await _loadPeers();
    if (!mounted) return;
    setState(() => _busy = false);
    await showFnthinkOutcome(
      context,
      ok: ok,
      detail: !ok
          ? l10n.fnthinkPeerRenameGone
          : alias.isEmpty
          ? l10n.fnthinkPeerRenameCleared
          : l10n.fnthinkPeerRenameSaved(alias),
    );
  }

  /// 撤销那一发的结论。⚠ `revoked:false` 走的是**成功**那一路：撤销是幂等的
  /// （契约 `clientEvents.pairRevoke._why`），把它显示成失败会让人再点一次，而那一行一直在。
  String _peerRevokeText(
    AppLocalizations l10n,
    ({FnthinkPeer peer, FnthinkPeerRevoke revoke}) entry,
  ) {
    final revoke = entry.revoke;
    if (!revoke.ok) {
      return l10n.fnthinkRevokeFailed(revoke.reason ?? 'no-revoke');
    }
    final skipped = revoke.skipped;
    if (skipped == FnthinkPeerRemoveSkip.storeUnavailable) {
      return l10n.fnthinkRevokeStoreUnavailable;
    }
    if (skipped == FnthinkPeerRemoveSkip.removeFailed) {
      return l10n.fnthinkRevokeRowRemains;
    }
    final peer = entry.peer.peerAddress;
    if (revoke.result.revoked != true) {
      return l10n.fnthinkRevokeAlreadyGone(peer);
    }
    return l10n.fnthinkRevoked(peer);
  }

  /// 发一条给名单里那一台（T98 片④：从弹层换成一张页）。
  ///
  /// 这一格**只负责把那一台带过去**（`preselectedPeer`），填什么、发不发、结论怎么说都在
  /// [FnthinkSendPage] 上 —— 与远程执行那一格同一个形状，两条路不再有"一边是弹层一边是页"的分裂。
  ///
  /// 两件事按本仓既有纪律摆：
  ///  - **取消 ⇒ 一个字节都不发**：这一发是 push，退出这一页（不点发送）就是取消，
  ///    本页不留任何"发过一半"的状态。
  ///  - **页面不判协议**：授权、配对、去重、时间容差都在内核与服务端判过并反证过。
  Future<void> _sendTo(FnthinkPeer peer) async {
    if (_busy) return;
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => FnthinkSendPage(
          preselectedPeer: peer.peerAddress,
          deps: FnthinkSendDeps(
            loadPeers: _deps.loadPeers,
            send: ({
              required String peer,
              required String title,
              required String text,
            }) => _coordinator.sendNotice(peer: peer, title: title, text: text),
            contractOf: () async => _deps.contracts.load(),
            saveRemoteExecution: saveRemoteExecutionRow,
          ),
        ),
      ),
    );
    // 回来时重读名单：那一台的名字/档位/是否还在，可能已经被对面那台的改动带变了
    // （撤销、重新同意）。不重读的话，这一页会留着进来时那一份。
    if (!mounted) return;
    await _loadPeers();
  }

  /// 「配对另一台设备」那一格（#176 片3，B 侧那发 `pair` 的唯一入口）。
  ///
  /// 三件事按本仓既有纪律摆：
  ///  - **取消 ⇒ 一个字节都不发**：弹层返回 null 就早退。这一发带走的是对端刚挂出的**一次性**口令，
  ///    把半填的表单发出去等于替用户用掉那枚口令（那边下一次挂出来的才是新的一枚）。
  ///  - **页面不判协议**：档位名单、target 能不能等于本机、成功要哪三样都在契约/内核/协调者判过，
  ///    这里只把结论翻成一句人话（唯一作者 [fnthinkPairSubmitText]）。页面自己 min(L?) 一遍的话，
  ///    封顶换档时界面还在说旧的 —— 那正是 `pairRequestableLevels` 存在的理由。
  ///  - **口令不进页面状态**：它只在这次调用里存在，`_pairSubmit` 记的是结论。
  ///
  /// 与「发一条」不同，这一发**不要求接收开关开着**（配对是接收的前置），那条判据在协调者的
  /// `requireEnabled: false` 上，不在这里 —— 页面若自己加一个"先打开关"的判断，就会把
  /// 唯一那条"关着也能配对"的路径堵回去，而界面上看不出来。
  Future<void> _pairWithPeer({FnthinkPairingRequest? prefill}) async {
    if (_busy) return;
    final contract = _contract;
    if (contract == null) return;
    // T118 同意门：发起配对会把地址码与关系记在**那台中转机**上 ⇒ 先过门。
    // ⚠ 门在填表弹层**之前**：让用户先把地址码与那串一次性口令敲完、再被告知"先去同意"，
    //    等于白敲一遍（而口令是现读现用的东西）。
    if (!await requireFnthinkRelayConsent(
      context,
      action: AppLocalizations.of(context).fnthinkPairPeer,
    )) {
      return;
    }
    if (!mounted) return;
    final input = await showFnthinkPairDialog(
      context: context,
      contract: contract,
      prefill: prefill,
      onScan: _openPairScan,
      onLoadSelfQr: _loadSelfPairingQrForDialog,
      onIssueNewCode: _issuePairingForDialog,
    );
    if (input == null || !mounted) return;
    setState(() => _busy = true);
    final result = await _coordinator.pairWithDevice(
      targetAddressCode: input.target,
      pairingCode: input.code,
      level: input.level,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pairSubmit = result;
    });
    // T126：发起那一发的结论同样要当场看得见。⚠ 这句**不重读名单**（下面那条理由留着），
    // 但弹层要说清"这一发做成了、接下来等对面点"，否则"发过去了"会被读成"已经配上了"。
    await showFnthinkOutcome(
      context,
      ok: result.ok,
      detail: fnthinkPairSubmitText(AppLocalizations.of(context), result),
    );
    // 提交成不成都不重读名单：这一发**不会**让本机名单多出任何东西（要等对方点同意，
    // 而那一下由后台那一轮带回来）。在这里 `_loadPeers()` 的话，界面就会把"还没人同意"
    // 显示成刚刷新过的样子，像是这一发已经结了。
  }

  /// 处理"点开的那条配对链接"带进来的那一份（#176 片4）。
  ///
  /// 三条都在这里，理由各不相同：
  ///  - **一次进入只处理一次**（`_pairLinkHandled`）：口令是 singleUse 的，重放不是"再试一次"，
  ///    而是把同一枚口令往"被人再看一眼"的方向推；`didUpdateWidget` 因此**不**重放。
  ///  - **判不过要说一句**（`_pairLinkRejected`），且只说同一句：用户确实点了一条链接，
  ///    "点了没反应"正是这片要修的那个缺陷的形状；而分辨"是前缀不对还是口令形状不对"，
  ///    对着一台自己的设备没有风险、对着一份抄来的链接就是枚举器 —— 所以原因不进界面。
  ///  - **契约没就位就不开弹层**：档位那一排从 `_contract` 读（`pairRequestableLevels`），
  ///    没契约的弹层只能摆一个猜出来的档位，而那一发是要签出去的。
  Future<void> _consumePairLink() async {
    final link = widget.pairLink;
    if (link == null || _pairLinkHandled) return;
    _pairLinkHandled = true;
    final contract = _contract;
    if (!mounted) return;
    if (!link.accepted || link.request == null || contract == null) {
      setState(() => _pairLinkRejected = true);
      return;
    }
    await _pairWithPeer(prefill: link.request);
  }

  /// 「扫码填入」那一枚的出口：推扫码页，带回来的那份请求原样交回弹层。
  ///
  /// 弹层不认识扫码页（widgets 层不反向依赖 pages 层）⇒ 入口由这一页从 `onScan` 递进去。
  /// 扫码只负责「填」：提交仍走 [_pairWithPeer] 里同一发 `pairWithDevice`。
  Future<FnthinkPairingRequest?> _openPairScan(
    BuildContext context,
    FnthinkContract contract,
  ) {
    return Navigator.of(context).push<FnthinkPairingRequest>(
      AppPageRoute<FnthinkPairingRequest>(
        builder: (_) => FnthinkQrScanPage(contract: contract),
      ),
    );
  }
}
