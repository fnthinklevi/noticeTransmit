import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../services/battery_service.dart';
import '../services/device_state_service.dart';
import '../services/fnthink_remote_gate.dart';
import '../services/fnthink_remote_out_record.dart';
import '../services/module_guide.dart';
import '../services/temperature_service.dart';
import '../widgets/app_card_style.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/help_note_button.dart';
import '../widgets/module_guide.dart';
import 'battery_page.dart';
import 'device_state_page.dart';
import '../services/fnthink_contract_loader.dart';
import '../services/fnthink_peer_service.dart';
import '../services/fnthink_receive_coordinator.dart';
import 'fnthink_peers_page.dart';
import 'fnthink_send_page.dart';
import 'fnthink_channel_list_page.dart';
import 'fnthink_channel_settings_page.dart';
import 'fnthink_receive_page.dart';
import 'fnthink_remote_page.dart';
import 'fnthink_settings_page.dart';
import 'fnthink_endpoint_page.dart';
import 'temperature_page.dart';

import 'package:notice_transmit/widgets/app_page_route.dart';

/// 「通知引擎」tab 的骨架页（T15）。
///
/// 这一格管的是**设备侧触发**的告警：电量、温度。与「更多 → 规则约束」不是一回事 ——
/// 那边判"这条已到达的通知要不要转"，这边判"设备自己到了某个状态要不要提醒"。
/// 二分口径来自 roadmap §3，把两件事放进同一个列表会让人以为规则约束也能配温度阈值。
///
/// ⚠ **T94 起这一页多了一块「幻念推送」**，而且它与上面那三格**不是一类东西**：
/// 上面三格是"什么时候主动提醒"（阈值/迟滞/冷却），这一块是"往哪儿发"
/// （渠道、设备绑定、发起推送、接收设置、远程执行）。维护者明确要求两块区域分开：
/// 「更多 → 幻念推送」那一处只做这台设备的渠道信息（服务地址·身份·端点·边界），
/// 而"我和谁有关系、往哪儿发"归这里。⚠ 混在一处时用户改完一件事分不清自己刚动的是哪一个，
/// 而这两个决定的代价完全不同（换地址码要重新配对，撤销一台只影响那一台）。
///
/// 入口只放**今天真的能用**的两个：
/// - 设备状态（T17 快照 + T18 详情页）还没建，不放占位行 —— 点了没反应的行比没有这行更糟；
/// - 「幻念收件」跳转同理，等 T42/T59 落地再加（本 tab 只放跳转，配置入口按 T42 归「更多」）。
///
/// 两条入口的目标页都**订阅各自的服务**（T16 立的先例），所以本页不往下传回调：
/// 传了就会有第三份"父页接线"，而父页 rebuild 根本到不了被 push 出去的子页。
class NotificationEnginePage extends StatefulWidget {
  const NotificationEnginePage({
    super.key,
    this.peersDeps,
    this.receiveDeps,
    this.remoteDeps,
    this.remoteGateOf,
    this.channelProbe,
    this.guideActive = true,
  });

  /// 本 tab 当前是否可见（MainPage 用 IndexedStack 预构建全部 tab）。
  final bool guideActive;

  /// 「设备配对」那一行的依赖（T94）。
  ///
  /// 缺省走 `FnthinkPeersDeps.fromLocator()`；测试里传一份替身。
  /// 为什么这一页要单独开一个参数而不是拿 GetIt：这一页的判据是「入口能不能点不动」，
  /// 而被点开的那一页是跟 GetIt 拿的（没注册就异常）——那样的用例必须先注册三个单例，
  /// 而那三个单例与这一页的判据无关，白白让测试变成装配点的清单。
  final FnthinkPeersDeps? peersDeps;

  /// 「接收与远程执行」那一行要推的那张页的依赖（T94 片2）。
  /// 缺省同样走 `fromLocator()`；测试里传替身。
  final FnthinkReceiveDeps? receiveDeps;

  /// 「远程控制」那一行（T97 片C）：既是它要推的那张页的依赖，也是**前置三选一**的读口。
  ///
  /// ⚠ 与上面两个参数不同，这一个**同时决定 hub 那一行灰不灰** —— 前置的判定要在这一页上
  /// 现算；缺省（null：测试或未接线）时那一行按「还不知道」画（不禁用、中性副标题），
  /// 见 `_readRemoteGate`。
  final FnthinkRemoteDeps? remoteDeps;

  /// 只读前置那一下（widget 测试专用：造一整套 `FnthinkRemoteDeps` 要先有契约与协调者，
  /// 而那两件与本页的判据无关）。缺省 null ⇒ 这一页保持「还不知道」。
  final Future<FnthinkRemoteGate?> Function()? remoteGateOf;

  /// 「通道」那一行推的列表页里，详情页那枚「测试这条通道」要的两件（#271）。
  ///
  /// ⚠ 这里**不写 `?? fromLocator()`**：`FnthinkRemoteDeps` 那条能那么写是因为它在
  ///   「点进去」那一刻才求值，而这一份是 `page:` 参数，**在 build 里就要求值** ——
  ///   于是每个 pump 这一页的用例都得先注册 GetIt 单例（而它与本页判据无关），
  ///   本文件那十条用例实测就是这么红的。缺省 null ⇒ 从这条路进去没有那一枚。
  final FnthinkChannelProbeDeps? channelProbe;

  @override
  State<NotificationEnginePage> createState() => _NotificationEnginePageState();
}

class _NotificationEnginePageState extends State<NotificationEnginePage> {
  final BatteryService _battery = GetIt.instance<BatteryService>();
  final TemperatureService _temperature = GetIt.instance<TemperatureService>();
  final DeviceStateService _deviceState = GetIt.instance<DeviceStateService>();

  /// 远程控制那一行的前置（T97 片C）。null = 还不知道（契约没读到 / 这一页没装配依赖）。
  FnthinkRemoteGate? _remoteGate;

  @override
  void initState() {
    super.initState();
    _battery.addListener(_onServiceChanged);
    _temperature.addListener(_onServiceChanged);
    _deviceState.addListener(_onServiceChanged);
    // 配对那两面的计数走协调者那两份账（T110 ④）：挂监听而不是自己 poll 或自己数 ——
    // 后台每轮带回来的东西要自己上界面，否则"新请求静默等着"就是这一行要修的缺陷。
    // `peersDeps` 可以整包没装配（测试/早期启动）⇒ 那一行就只说常态那句，不猜数。
    final pairs = widget.peersDeps?.coordinator;
    pairs?.pairRequestsListenable.addListener(_onServiceChanged);
    // ⚠ T116 起这一条换成**账本**那一份而不是内存里那份发起面：入口行那句"你在等对面 N"
    // 数的就是账本里还没结论的那几条，挂错了 listenable 会出现"发起完那一行还说常态、
    // 点进去已经有一行"（两处读的不再是同一份）。
    pairs?.pairLedgerListenable.addListener(_onServiceChanged);
    unawaited(_readRemoteGate());
  }

  /// 读前置三选一。**读不到就保持 null（还不知道）**，绝不按「全都没开」画成灰的 ——
  /// 那会把「还没读到契约」说成「你不能用」。
  Future<void> _readRemoteGate() async {
    final read = widget.remoteGateOf;
    if (read == null) return;
    final gate = await read();
    if (!mounted) return;
    setState(() => _remoteGate = gate);
  }

  /// 进「远程控制」。回来再读一次前置 —— 开关就在那一页里（凭据与窗口），
  /// 用户在那边打开之后回到 hub，这一行必须立刻不再是灰的。
  Future<void> _openRemotePage() async {
    final deps = widget.remoteDeps ?? FnthinkRemoteDeps.fromLocator();
    await Navigator.of(
      context,
    ).push(AppPageRoute<void>(builder: (_) => FnthinkRemotePage(deps: deps)));
    if (!mounted) return;
    await _readRemoteGate();
  }

  @override
  void dispose() {
    // 三个服务都是 GetIt 里的长生命周期单例：只摘监听，不 dispose
    _battery.removeListener(_onServiceChanged);
    _temperature.removeListener(_onServiceChanged);
    _deviceState.removeListener(_onServiceChanged);
    final pairs = widget.peersDeps?.coordinator;
    pairs?.pairRequestsListenable.removeListener(_onServiceChanged);
    pairs?.pairLedgerListenable.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  /// 副标题 = 启用中的规则数；开关关了就把「已暂停」带上 ——
  /// 规则还在但一条都不会推，只报数字会让人以为"配了就会响"。
  String _summary(
    AppLocalizations l10n,
    List<Map<String, dynamic>> rules,
    bool paused,
  ) {
    final count = rules.where((r) => r['enabled'] == true).length;
    final base = count == 0 ? l10n.ruleEmpty : l10n.ruleCount(count);
    return paused ? '$base · ${l10n.pushPausedByUser}' : base;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 玻璃顶栏：body 铺到顶栏后面，首行补 inset 免得被盖住。
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: Text(l10n.notificationEngineTitle),
        actions: const [ModuleGuideAction(topic: ModuleGuideTopic.engineHub)],
      ),
      body: ListView(
        // 末尾 126 = 原 24 + 浮底栏 102；底栏是 overlay，不留 inset 最后一行会压在胶囊下。
        padding: EdgeInsets.fromLTRB(16, 8 + topInset, 16, 126),
        children: [
          ModuleGuideBanner(
            topic: ModuleGuideTopic.engineHub,
            active: widget.guideActive,
          ),
          HelpNoteRow(
            noteKey: 'engine-page-desc',
            helpKey: 'engine-page-help',
            text: l10n.notificationEngineShort,
            // 标题另起一个键：`notificationEngineTitle` 已经是这一页的 AppBar 标题，
            // 拿它当弹窗标题只会重复一遍页面名，什么也没多说。
            helpTitle: l10n.notificationEngineScopeTitle,
            helpBody: l10n.notificationEngineDesc,
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.cardBg(context),
              boxShadow: appCardShadows(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.separator(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _entry(
                  key: const ValueKey('engine-battery'),
                  icon: Icons.battery_std,
                  iconColor: AppColors.green,
                  title: l10n.engineBatteryEntry,
                  subtitle: _summary(
                    l10n,
                    _battery.rules,
                    !_battery.notifyEnabled,
                  ),
                  page: const BatteryPage(),
                ),
                _divider(),
                _entry(
                  key: const ValueKey('engine-temperature'),
                  icon: Icons.thermostat,
                  iconColor: AppColors.red,
                  title: l10n.engineTemperatureEntry,
                  subtitle: _summary(
                    l10n,
                    _temperature.rules,
                    !_temperature.notifyEnabled,
                  ),
                  page: const TemperaturePage(),
                ),
                _divider(),
                // T24：亮度与网络（同一族 device_state，引擎按 type 路由）
                _entry(
                  key: const ValueKey('engine-device-state'),
                  icon: Icons.brightness_medium,
                  iconColor: AppColors.orange,
                  title: l10n.deviceStateEntry,
                  subtitle: _summary(
                    l10n,
                    _deviceState.rules,
                    !_deviceState.notifyEnabled,
                  ),
                  page: const DeviceStatePage(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _constraintCard(l10n),
          const SizedBox(height: 12),
          _fnthinkHubCard(l10n),
        ],
      ),
    );
  }

  /// T94：这一块收「往哪儿发」 —— 渠道、设备绑定、发起推送、接收设置、远程执行。
  ///
  /// 这一块现在有四行（设备配对／接收设置／幻念通道／远程执行）—— T94 片2/片3 都已落。
  /// T107 又补了两行（推送设置／接入端点），把原先挂在「更多页 → 通道列表 → 齿轮」那棵树上的
  /// 两页也接进来 ⇒ 幻念那一族只有一个入口面。**不摆占位行** —— 这一页上面那三格为什么只有三个，
  /// 理由就是「点了没反应的行比没有这行更糟」，同一页里摆三行占位会把那条理由自己拆了。
  Widget _fnthinkHubCard(AppLocalizations l10n) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        boxShadow: appCardShadows(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.separator(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.fnthinkHubTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.fnthinkHubDesc,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          // 第一行：接收推送（T117 定的顺序调整 —— 这一组是"这台怎么收／怎么配"，
          // **先把收起来那一档放最前**：它是开关所在，也是新机器上第一次要动的那一枚；
          // 配对是它的后续动作，不放第一位。只搬位置，六行的标题／副标题／去处／key 一个字不改）。
          _entry(
            key: const ValueKey('engine-fnthink-receive'),
            icon: Icons.move_to_inbox,
            iconColor: AppColors.orange,
            title: l10n.fnthinkReceive,
            subtitle: l10n.fnthinkHubReceiveDesc,
            page: FnthinkReceivePage(deps: widget.receiveDeps),
          ),
          _divider(),
          _entry(
            key: const ValueKey('engine-fnthink-peers'),
            icon: Icons.devices_other,
            iconColor: AppColors.blue,
            title: l10n.fnthinkPeersTitle,
            subtitle: _peersSubtitle(l10n),
            page: FnthinkPeersPage(deps: widget.peersDeps),
          ),
          _divider(),
          // T122：一条独立的「发送消息」路 —— 目标二选一（已配对的设备 / Webhook 通道）。
          // 放在「设备配对」之后：「发给谁」这件事先要有名单，再谈发。
          _entry(
            key: const ValueKey('engine-fnthink-send'),
            icon: Icons.outbox_rounded,
            iconColor: AppColors.green,
            title: l10n.fnthinkPeerSend,
            subtitle: l10n.fnthinkHubSendDesc,
            page: FnthinkSendPage(
              deps: FnthinkSendDeps(
                loadPeers: () => GetIt.instance<FnthinkPeerService>().list(),
                send:
                    ({
                      required String peer,
                      required String title,
                      required String text,
                    }) => GetIt.instance<FnthinkReceiveCoordinator>()
                        .sendNotice(peer: peer, title: title, text: text),
                contractOf: () =>
                    GetIt.instance<FnthinkContractLoader>().load(),
                saveRemoteExecution: saveRemoteExecutionRow,
              ),
            ),
          ),
          _divider(),
          _entry(
            key: const ValueKey('engine-fnthink-channels'),
            icon: Icons.send_rounded,
            iconColor: AppColors.purple,
            title: l10n.fnthinkChannelTitle,
            subtitle: l10n.fnthinkHubChannelsDesc,
            // `probe`（#271）从这里也要给到：这一格是「幻念推送 → 通道」的第二个入口，
            // 两个入口进的是同一页，只给一个装、另一个不装的话，用户从哪进决定了他有没有那一枚。
            page: FnthinkChannelListPage(probe: widget.channelProbe),
          ),
          _divider(),
          // 第四行：远程控制（T97 片C 立的这一行，T109 改了它的可点性）。
          // T109：这一行**永远可点**。三档"没开启"（缺接收 / 缺同意 / 缺自己的开关）
          // 没有一档是"做不到"，而那一页正是唯一能把它们开起来的地方 —— 把它做成点不动，
          // 等于把用户锁在门外再告诉他"门后面有开关"。缺的那一条写在副标题里（下面那句），
          // 灰与点不动只留给真的进不去的时候（这里没有那种时候）。
          // ⚠ 判定不在这段代码里：`FnthinkRemoteGate` 一个纯函数，两个读者共用一份。
          FnthinkEntryRow(
            key: const ValueKey('engine-fnthink-remote'),
            icon: Icons.settings_remote,
            iconColor: AppColors.teal,
            title: l10n.fnthinkRemoteTitle,
            subtitle: _remoteSubtitle(l10n),
            onTap: _openRemotePage,
          ),
          _divider(),
          // 第五、六行（T107 加进来的两页；T117 把它们**对调**：接入端点是"往外发的那张嘴"，
          // 日常比设置页更容易要动，而**设置是出口不是日常** —— 它排最后。
          // 这两页原先挂在「更多页 → 幻念推送通道 → 列表页右上角齿轮（→ 齿轮里那一行端点）」
          // 那棵树上，而同一族的另外四件事早在通知引擎里 ⇒ 用户要记两个入口。
          // 旧的齿轮与那一行端点**真删了**（不留兼容跳转）：两条路进同一页，改了一处就会忘了另一处，
          // 而"从哪进决定看得见什么"正是 #271 那条装配点守卫反对的事。
          // ⚠ 这一条**推翻**了维护者 2026-10-06 定的「设置从列表页右上齿轮进，不在推送分组里再长第二格」
          //   与 2026-10-07 拍的「端点归设置 → 高级」—— 原话留在 `fnthink_settings_page.dart` 的注释里，
          //   新口径是 2026-10-08 第 1 条：幻念那一族只长一棵树，入口都在通知引擎。
          _entry(
            key: const ValueKey('engine-fnthink-endpoint'),
            icon: Icons.hub_outlined,
            iconColor: AppColors.indigo,
            // 行标题与目标页 AppBar 读**同一枚词条**（与「设备配对」那一行同一条纪律）：
            // 两边各写各的，就是"改了行没改页"这种半改的源头。
            title: l10n.fnthinkEndpointTitle,
            subtitle: l10n.fnthinkEndpointEntryDesc,
            page: const FnthinkEndpointPage(),
          ),
          _divider(),
          _entry(
            key: const ValueKey('engine-fnthink-settings'),
            icon: Icons.settings_outlined,
            iconColor: AppColors.systemGray(context),
            title: l10n.fnthinkSettingsTitle,
            subtitle: l10n.fnthinkHubSettingsDesc,
            page: const FnthinkSettingsPage(),
          ),
        ],
      ),
    );
  }

  /// T23：设备态告警要不要也过一遍关键词约束。
  ///
  /// 放在这一页而不是电量页/温度页各一枚：它一次作用于**两族**，两处开关迟早会出现
  /// 一个开一个关，而"设备态告警受不受约束"不可能同时有两个答案。
  /// 描述文案里明写了"应用黑白名单不适用"—— 这类告警是本机自己产生的，
  /// 让它受"只转发这些应用"管辖只会得到"配了白名单之后电量告警永远不来"。
  Widget _constraintCard(AppLocalizations l10n) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        boxShadow: appCardShadows(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.separator(context)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.engineConstraintEntry,
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 2),
                HelpNoteRow(
                  noteKey: 'engine-constraint-desc',
                  helpKey: 'engine-constraint-help',
                  text: l10n.engineConstraintShort,
                  helpTitle: l10n.engineConstraintTitle,
                  // 「应用黑白名单不适用」与「被拦下的告警会写进历史并标注原因」两句
                  // 都在弹窗里 —— 前者是这一格最容易被误解的地方。
                  helpBody: l10n.engineConstraintDesc,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          CupertinoSwitch(
            key: const ValueKey('engine-device-constraint'),
            value: _battery.deviceAlertsRespectConstraints,
            onChanged: (v) => _battery.saveDeviceAlertsRespectConstraints(v),
          ),
        ],
      ),
    );
  }

  /// 「进一页那一行」走 §1 定稿的形状①，装配点在 `widgets/fnthink_card.dart`。
  ///
  /// 为什么改成调公共件：hub 这三行与接收页远程执行那三行是**同一件事**（进一页），
  /// 而 T100 片2 之前各搭一份 —— 一份自己搭行壳 + Material 路由、一份是裸的蓝字按钮，
  /// 于是「同页对齐」没有可对齐的东西，点法与转场也各走各的。
  /// ⚠ 与「更多」页那种 InkWell 行不是一件东西：那一族是另一张页的账（T05 已定不抽）。
  Widget _entry({
    required Key key,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget page,
  }) {
    return FnthinkEntryRow(
      key: key,
      icon: icon,
      iconColor: iconColor,
      title: title,
      subtitle: subtitle,
      // 转场走 Cupertino：这本「Material 路由站点」台账只许变薄，而 hub 这三行
      // 就是它在**这个文件里的全部**（换完这一格从账上删掉，不是留 0）。
      onTap: () =>
          Navigator.of(context).push(AppPageRoute<void>(builder: (_) => page)),
    );
  }

  /// 「设备配对」那一行的副标题：有账要说账，没账才说那句常态说明（T110 ④）。
  ///
  /// 两面的优先级不是并列的：**等本机答复的那几条**必须点头或拒绝，是能被这条行推动的；
  /// 本机发起、还在等对面的那几条只能等。所以两个数同时非零时说的是前者 ——
  /// 把"你在等"说成"有人等你"会诱导用户点进去处理一件其实不该他处理的事。
  ///
  /// 数只从协调者那两份账取（`pendingPairRequestCount` / `outgoingPairRequestsWaiting`），
  /// 页面不数第二遍：这一行说 N、进去那张卡画 N+1 行，是这类"两处各数一次"最直接的现形。
  String _peersSubtitle(AppLocalizations l10n) {
    final pairs = widget.peersDeps?.coordinator;
    if (pairs == null) return l10n.fnthinkHubPeersDesc;
    final waiting = pairs.pendingPairRequestCount;
    if (waiting > 0) return l10n.fnthinkHubPeersWaiting(waiting);
    final outgoing = pairs.outgoingPairRequestsWaiting;
    if (outgoing > 0) return l10n.fnthinkHubPeersOutgoing(outgoing);
    return l10n.fnthinkHubPeersDesc;
  }

  /// 远程控制那一行的副标题：**缺哪一条就说哪一条**（四条文案一一对应 `FnthinkRemoteGate`）。
  ///
  /// `null`（还不知道）走中性那句 —— 与 `.ready` 同一句，因为"还没读到契约"不许被画成"缺东西"。
  String _remoteSubtitle(AppLocalizations l10n) {
    switch (_remoteGate) {
      case FnthinkRemoteGate.receiveOff:
        return l10n.fnthinkRemoteNeedsReceive;
      case FnthinkRemoteGate.notConsented:
        return l10n.fnthinkRemoteNeedsConsent;
      case FnthinkRemoteGate.switchOff:
        return l10n.fnthinkRemoteNeedsSwitch;
      case FnthinkRemoteGate.ready:
      case null:
        return l10n.remoteExecShort;
    }
  }

  Widget _divider() {
    return Padding(
      padding: const EdgeInsets.only(left: 52),
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: AppColors.separator(context),
      ),
    );
  }
}
