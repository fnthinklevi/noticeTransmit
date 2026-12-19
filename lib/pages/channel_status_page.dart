import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../l10n/app_localizations.dart';
import '../services/active_channels.dart';
import '../services/backup_mode.dart';
import '../services/channel_config_codec.dart';
import '../services/channel_display.dart';
import '../services/channel_failure_summary.dart';
import '../services/channel_health_store.dart';
import '../services/chain_self_check.dart';
import '../services/permission_service.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_info_note_box.dart';
import '../widgets/channel_health_badge.dart';
import '../widgets/lockscreen_diagnostic_card.dart';
import '../theme/app_colors.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/help_note_button.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/pull_to_refresh_list.dart';

/// 通道状态页（T10）：首页「当前推送通道」那点进来，按族分组列出**已启用**的通道，
/// 每行给「通道名 · 类型 · 关键链接 · 最近一次探测」，点一行直接进那条通道的配置页。
///
/// 为什么单独一页而不是就在家常的首页卡里铺开：首页那张卡只放得下"几条、大致怎样"，
/// 而要看某条通道的地址与健康度明细、以及下一步的主备设置（T11），都需要一个落点。
///
/// ⚠ 数据只在 build 时现取（[collectActiveChannels]）：判据与首页同源，两处不会出现
/// 「首页三条、这里两条」。从配置页返回后主动 `setState` 重取一次。
/// ⚠ 第四族（幻念推送）在这一页**读的是同一份健康单点**，重探走它自己那一条
/// （`probeFnthinkChannels`，T106 的非浸入探针 `POST /probe` —— 服务端只查关系与档位，
/// 一条都不投）。它以前不进自动重探的理由是「那一发会真往对面发一条通知」，那个理由
/// 今天不成立了，但「不许退化成真发一条去凑」照旧成立（守卫在 reprobe 那一族里）。
class ChannelStatusPage extends StatefulWidget {
  /// 打开某一族的配置页。用回调而不是页面自己 push：三个配置页都需要"先加载再进页"
  /// （email 要 `loadChannels()`、webhook 要带通道列表），那套逻辑已经在家常的
  /// `MainPage` 里了，不在这里复制第二份。
  final Future<void> Function(String family) onOpenChannel;

  /// 每个通道「最近一次失败」的读口（T220 片2b）。null = 页面自己去读送达日志。
  ///
  /// 做成注入而不是页面里写死一次 `DatabaseHelper()`：这一格在 widget 用例里没法真开库
  /// （测试环境的库路径要靠平台通道，齐了也会拖住 `pumpAndSettle`），
  /// 而"有失败时画那一行、没有就不画"正是这里最该被钉住的判据。
  final Future<Map<String, ChannelFailureSummary>> Function()? loadFailures;

  /// 一键全链路自检的跑法（T220 片2c）。null = 生产实现（四族各挑一条，真发最小载荷）。
  ///
  /// 与 [loadFailures] 同一条理由：widget 用例里不能真发消息，而"按钮按下去会跑、
  /// 结果对话框会列四行"正是这里最该被钉住的判据。
  final Future<List<ChainCheckEntry>> Function()? selfCheck;

  /// T246 排查卡的读数（豁免状态 + 近 24h 失败计数）。null = 生产实现（现读权限 + 送达日志）。
  ///
  /// 注入理由与 [loadFailures] 同一条：widget 用例里不能真开库/读平台通道，
  /// 而"豁免/未豁免、有失败/无失败"正是这张卡最该被钉住的形状。
  final Future<LockscreenDiagnosticData> Function()? loadLockscreenDiagnostics;

  /// T246：未豁免时「去设置」那一发的动作。null = 生产实现（系统豁免弹窗）。
  /// 弹窗回来后卡片要不要变绿，由 [_refreshLockscreenDiagnostics] 重读决定——
  /// 这里只负责发起申请，不假定结果。
  final Future<void> Function()? onRequestBatteryExempt;

  const ChannelStatusPage({
    super.key,
    required this.onOpenChannel,
    this.loadFailures,
    this.selfCheck,
    this.loadLockscreenDiagnostics,
    this.onRequestBatteryExempt,
  });

  @override
  State<ChannelStatusPage> createState() => _ChannelStatusPageState();
}

class _ChannelStatusPageState extends State<ChannelStatusPage> {
  /// 首次进入提示（只弹一次，落 prefs）。键名与 `rule_engine_guide_seen` 同一套写法。
  bool _showGuide = false;

  /// T220 片2b：每个通道「最近一次失败」的读数（读送达日志派生，不新开存储）。
  /// 空 Map = 还没读到或窗口内没有失败 —— 两种都**不画占位**（"从未失败"不该立个牌子）。
  Map<String, ChannelFailureSummary> _failures = const {};

  /// T220 片2c：自检在跑（按钮据此变灰并改文案，避免连点两次把四族各发两遍）。
  bool _checking = false;

  /// T246：排查卡读数。null = 还没读到——卡片**不画**（"还没读到"不该画成任何结论，
  /// 与 [_backup] 的 null 纪律同一条）。
  LockscreenDiagnosticData? _lockscreenDiag;

  /// 备用模式那一格的读数（T12 锁存 + T135 自动切回留痕）。
  /// null = 还没读到 —— 这时**两句都不说**：把"还没读到"画成"没在走备用"或
  /// "已经回到主通道"都是替用户做一个他没做过的决定。
  BackupModeState? _backup;

  /// 「主通道不可用时自动切到备用通道」那枚开关（T135，默认开）。
  /// 初值取默认值而不是 null：这一格在弹层里，读到之前画出来必须是那个用户没动过的默认档。
  bool _autoBackup = true;

  /// 分组的固定顺序（首页卡是按"应用→webhook→邮件→幻念"的观感排的，这里按族的常用度排，
  /// 幻念在最后一族：它没有自动重探，徽标在多数时刻是「从未探测」，排前面会把这页顶格变成未知）。
  /// 分组顺序**不在这一页数**：族集合只有一个作者 [channelFamilies]（T113）——
  /// 显示分组、主备弹层、`updateChannelRole` 的写路径读同一份，
  /// 三处各数一遍的下场是"这一族能配能显示，快捷入口里却没有它"。
  List<String> get _familyOrder => channelFamilies;

  @override
  void initState() {
    super.initState();
    _checkFirstTime();
    _loadBackupMode();
    unawaited(_loadFailures());
    // T246：排查卡读数（豁免 + 近 24h 失败计数）进页读一轮，下拉刷新再读一轮。
    unawaited(_refreshLockscreenDiagnostics());
    // 时效一过，"上次探测成功"会被判成「未知」—— 而这一页正是用户看那个"未知"的地方。
    // 所以进页顺手把**过期的**探一遍（#174）：stale-only，不是每进必发请求；
    // 探完 setState 让这张表按新结论重画。
    unawaited(
      probeChannelsAcrossFamilies(
        onUpdated: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }

  /// 从送达日志派生每个通道的「最近一次失败」（T220 片2b）。读失败不抛：
  /// 这一格只是取证，读不到就不画那一行，不让整页失败。
  Future<void> _loadFailures() async {
    Map<String, ChannelFailureSummary> next = const {};
    try {
      next = widget.loadFailures != null
          ? await widget.loadFailures!()
          : summarizeChannelFailures(
              await DatabaseHelper().getRecentDeliveryLogs(),
            );
    } catch (_) {
      // 读不到 ⇒ 保持空 Map（不画那一行），下一轮刷新再试。
    }
    if (!mounted) return;
    setState(() => _failures = next);
  }

  /// T246：排查卡读数（豁免状态 + 近 24h 失败计数）。读失败不抛：
  /// 卡片整块不画（与 [_loadFailures] "读不到就不画"同一纪律），下一轮刷新再试。
  Future<void> _refreshLockscreenDiagnostics() async {
    LockscreenDiagnosticData? next;
    try {
      next = widget.loadLockscreenDiagnostics != null
          ? await widget.loadLockscreenDiagnostics!()
          : await _loadLockscreenDiagnosticsFromSources();
    } catch (_) {
      next = null;
    }
    if (!mounted) return;
    setState(() => _lockscreenDiag = next);
  }

  /// T246 生产实现：现读豁免状态（不走缓存）+ 送达日志统计。
  Future<LockscreenDiagnosticData>
  _loadLockscreenDiagnosticsFromSources() async {
    final results = await Future.wait([
      PermissionService().queryBatteryOptimizationIgnored(),
      DatabaseHelper().recentDeliveryFailureStats(),
    ]);
    return LockscreenDiagnosticData(
      batteryExempt: results[0] as bool,
      failureCount: (results[1] as (int, DateTime?)).$1,
      latestFailureAt: (results[1] as (int, DateTime?)).$2,
    );
  }

  /// T246：未豁免时的「去设置」——发起系统豁免弹窗，回来后重读刷新卡片
  /// （用户可能同意也可能拒绝，重读是唯一诚实的路径）。
  Future<void> _requestBatteryExempt() async {
    if (widget.onRequestBatteryExempt != null) {
      await widget.onRequestBatteryExempt!();
    } else {
      await PermissionService().requestBatteryOptimization();
    }
    // 弹窗关闭后稍候一拍再读：系统设置页返回时状态已落，立即读是安全的。
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    await _refreshLockscreenDiagnostics();
  }

  /// 一键全链路自检（T220 片2c）：先确认（要真发测试消息），再串行跑每个已启用通道，
  /// 最后一张结果框。
  ///
  /// 判据与边界都在 [runChainSelfCheck] 里（同族多条全测、串行、不写送达历史、不改主备锁存；
  /// 成功时与手动测试同口径写健康记录，保证清完连续失败计数后下一次路由不再被旧记录挡住）；
  /// 这一层只负责确认与把结论画出来 —— 页面不重算"通没通"。
  Future<void> _runSelfCheck() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await IosDialogActions.askConfirm(
      context,
      title: l10n.channelSelfCheckConfirmTitle,
      message: l10n.channelSelfCheckConfirmBody,
      confirmText: l10n.channelSelfCheck,
      // 发测试消息不是删除：默认那枚红色破坏性样式放在这里会读成"要毁掉什么"。
      destructive: false,
    );
    if (!confirmed || !mounted) return;
    setState(() => _checking = true);
    List<ChainCheckEntry> entries;
    try {
      entries = widget.selfCheck != null
          ? await widget.selfCheck!()
          : await runChainSelfCheck(
              channels: collectActiveChannels(),
              send: defaultChainCheckSend,
              onSuccess: recordChainCheckSuccess,
            );
    } catch (e) {
      // 整轮没跑起来（装配缺失等）：四族都给不出一行结论时，如实说这一轮没跑成。
      entries = [
        for (final family in channelFamilies)
          ChainCheckEntry(
            family: family,
            state: ChainCheckState.failed,
            message: e.toString(),
          ),
      ];
    }
    if (!mounted) return;
    setState(() => _checking = false);
    await IosDialogActions.showInfo(
      context,
      title: l10n.channelSelfCheckResultTitle,
      message: _selfCheckReport(l10n, entries),
    );
  }

  /// 结果框正文：每个被测通道一行；完全没配置的族也占一行（免得"少一行"被读成漏测）。
  String _selfCheckReport(
    AppLocalizations l10n,
    List<ChainCheckEntry> entries,
  ) {
    final rows = <String>[];
    for (final entry in entries) {
      final family = channelFamilyName(entry.family);
      if (entry.state == ChainCheckState.noChannel) {
        rows.add(l10n.channelSelfCheckNoChannelLine(family));
        continue;
      }
      final stateText = entry.state == ChainCheckState.ok
          ? l10n.channelSelfCheckOk
          : l10n.channelSelfCheckFailed;
      final name = entry.channelName ?? '';
      rows.add(
        entry.message.isEmpty
            ? l10n.channelSelfCheckLine(family, name, stateText)
            : l10n.channelSelfCheckLineWithMessage(
                family,
                name,
                stateText,
                entry.message,
              ),
      );
    }
    return rows.join('\n');
  }

  Future<void> _loadBackupMode() async {
    // 两发并发读的是同一格的两半（锁存状态住原生、那枚开关住 prefs），
    // 谁先回来都不影响对方：这一页每次 setState 都是整格重画。
    final backup = await BackupMode.read();
    final auto = await BackupMode.autoBackupEnabled();
    if (!mounted) return;
    setState(() {
      _backup = backup;
      _autoBackup = auto;
    });
  }

  Future<void> _checkFirstTime() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('channel_status_guide_seen') ?? false) return;
    await prefs.setBool('channel_status_guide_seen', true);
    if (!mounted) return;
    setState(() => _showGuide = true);
  }

  Future<void> _open(String family) async {
    await widget.onOpenChannel(family);
    // 备用模式可能在离开这一页期间被原生锁存，回来要重读一次
    await _loadBackupMode();
    // 在配置页里可能重推过一次，失败读数跟着变 —— 同一趟回来一起重取。
    await _loadFailures();
    if (!mounted) return;
    setState(() {});
  }

  /// 备用模式横幅（T12）：降级是自动的，切回也有自动那一条（T135），但手动那一枚留着 ——
  /// 用户不等探测攒够证据时就该能立刻切回去。不写清楚，用户的观感就是
  /// 「我明明修好了主通道，为什么还在推备用」。
  ///
  /// 那句话里的**次数**（`recoveryCount`）不在这个文件数：它是原生判据
  /// （`ChannelRouting.RECOVERY_SUCCESS_COUNT`）的一部分，由 `getBackupMode` 带回来。
  /// 这里抄一个「3」，判据改了界面上就还写着旧的那个数。
  Widget _backupBanner(BuildContext context, AppLocalizations l10n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.orange.withValues(alpha: 0.30)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 16,
            color: AppColors.orange,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.backupModeBanner(_backup?.recoveryCount ?? 0),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.primaryLabel(context),
              ),
            ),
          ),
          FnthinkInlineAction(
            key: const ValueKey('backup-mode-switch-back'),
            label: l10n.backupModeSwitchBack,
            // 中性档：它把备份模式切回自动（可逆、也不破坏什么）——
            // 原来是一枚无色的裸 TextButton，与旁边那句横幅挤在同一行。
            tone: FnthinkActionTone.neutral,
            onPressed: () async {
              await BackupMode.reset();
              await _loadBackupMode();
            },
          ),
        ],
      ),
    );
  }

  /// 「已经回到主通道」那一行（T135 验收③：切回这件事必须用户看得见）。
  ///
  /// 自动那一条尤其要说得出**什么时候、凭什么**：不然表现就是"我昨天配好的东西
  /// 今天自己变了"。这一句由原生那份留痕驱动，而原生只在时效内报它（超过就成了历史，
  /// 不再是状态），下一次降级也会把它抹掉。
  ///
  /// 那句"多久以前"用的是 [fnthinkAgoLabel] 而不是本页别处在用的 [channelHealthAgoLabel]：
  /// 后者那句话自带"探测"这个主语（"40 分钟前探测"），接进这里就成了
  /// "已于 40 分钟前探测 回到主通道"。分档仍是同一个作者（`fnthinkAgoBucket`），只是措辞换了主语。
  Widget _returnedLine(BuildContext context, AppLocalizations l10n) {
    final at = _backup?.releasedAt;
    final ago = fnthinkAgoLabel(l10n, at);
    if (at == null || ago == null) return const SizedBox.shrink();
    final auto = _backup!.releasedAuto;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_outline,
            size: 16,
            color: AppColors.green,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              auto
                  ? l10n.backupModeReturnedAuto(
                      ago,
                      _backup?.recoveryCount ?? 0,
                    )
                  : l10n.backupModeReturnedManual(ago),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final channels = collectActiveChannels();

    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: Text(l10n.channelStatusTitle),
        actions: [
          // T220 片2b：六档分类的读法收进问号（页面里不许成段堆小字）。
          HelpNoteButton(
            keyName: 'channel-status-failure-help',
            title: l10n.channelFailureHelpTitle,
            body: l10n.channelFailureHelpBody,
            bodyHeight: 360,
          ),
          // 主备设置（T11）的入口在右上角：这一页本身是只读视图，改角色是个动作。
          FnthinkInlineAction(
            key: const ValueKey('channel-status-open-roles'),
            label: l10n.mainBackupSettings,
            onPressed: () => _showRoleSheet(),
            // 中性档：这是"去看/改配置"，不是"往前走一步"。
            tone: FnthinkActionTone.neutral,
          ),
        ],
      ),
      body: PullToRefreshList(
        topInset: topInset,
        onRefresh: _pullToRefresh,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        emptyChild: channels.isEmpty
            ? Center(
                child: Text(
                  l10n.noChannels,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              )
            : null,
        children: [
          if (_backup?.engaged == true) _backupBanner(context, l10n),
          // 切回之后那一行（T135）：没有锁存、但有一段"刚回到主通道"的事实要说。
          if (_backup?.engaged == false && _backup?.releasedAt != null)
            _returnedLine(context, l10n),
          if (_showGuide) _guideCard(context, l10n),
          // T220 片2c：四族各一发最小载荷，一次给出一份结论（这一页就是"看状态"的落点）。
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: FnthinkFilledAction(
              key: const ValueKey('channel-self-check'),
              icon: Icons.play_circle_outline,
              label: _checking
                  ? l10n.channelSelfCheckRunning
                  : l10n.channelSelfCheck,
              onPressed: _checking ? null : _runSelfCheck,
            ),
          ),
          // T246：锁屏后推送失败的自助排查卡（豁免状态/失败计数/官方语义说明）。
          // 数据没读到（null）就整块不画——"还没读到"不该画成任何结论。
          if (_lockscreenDiag != null)
            LockscreenDiagnosticCard(
              data: _lockscreenDiag!,
              onRequestExempt: _requestBatteryExempt,
            ),
          for (final family in _familyOrder)
            ..._familySection(context, l10n, family, [
              ...channels.where((c) => c.family == family),
            ]),
        ],
      ),
    );
  }

  /// 下拉刷新（#182）：这一页就是"看状态"的那一页，所以拉一下要把三族**现在**探一遍
  /// （force），顺带重读备用模式。进页那一轮（initState）仍是 stale-only —— 两处不是一件事。
  Future<void> _pullToRefresh() async {
    await _loadBackupMode();
    await _loadFailures();
    await _refreshLockscreenDiagnostics();
    await probeChannelsAcrossFamilies(
      force: true,
      onUpdated: () {
        if (mounted) setState(() {});
      },
    );
    if (!mounted) return;
    setState(() {});
  }

  Widget _guideCard(BuildContext context, AppLocalizations l10n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.channelStatusShort,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.primaryLabel(context),
              ),
            ),
          ),
          // 那半句「点任意一条可直接进入它的配置页」收进问号（§1：页面里不许成段堆小字）。
          // 引导条本身留着可关 —— "读一次就够"由那枚 × 满足；长文一字未删，只换了位置。
          HelpNoteButton(
            keyName: 'channel-status-guide-help',
            title: l10n.channelStatusTitle,
            body: l10n.channelStatusGuide,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => setState(() => _showGuide = false),
          ),
        ],
      ),
    );
  }

  List<Widget> _familySection(
    BuildContext context,
    AppLocalizations l10n,
    String family,
    List<ActiveChannel> items,
  ) {
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Text(
          channelFamilyName(family),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      ),
      ...items.map((c) => _row(context, l10n, c)),
    ];
  }

  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    ActiveChannel channel,
  ) {
    final state = channel.healthState;
    final color = switch (state) {
      ChannelHealthState.ok => AppColors.green,
      ChannelHealthState.error => AppColors.red,
      // 过期 ≠ 未知：下面那一行 `_probeAge` 就在同一张卡上，"正常"与"上次探测于 X 前"
      // 是同屏出现的（T115 决定一的显示契约）—— 少了那一句这里就不许说正常。
      ChannelHealthState.stale => AppColors.green,
      ChannelHealthState.unknown => AppColors.tertiaryLabel(context),
    };
    final statusText = switch (state) {
      ChannelHealthState.ok => l10n.statusOk,
      ChannelHealthState.error => l10n.statusError,
      ChannelHealthState.stale => l10n.statusOk,
      ChannelHealthState.unknown => l10n.statusUnknown,
    };
    final name = channel.configName.trim();
    final details = [
      if (name.isNotEmpty && name != channel.displayName) channel.displayName,
      if (channel.target.isNotEmpty) channel.target,
      _probeAge(l10n, channel.health),
    ].where((s) => s.isNotEmpty).join(' · ');

    // T220 片2b：最近一次失败那一行。**只在真有失败时画** —— "从未失败"不立牌子
    // （那是替用户造一个"有问题"的暗示）。这一格是取证，通道恢复之后照样留着。
    final failure = _failures[channel.deliveryKey];
    final failureLine = failure == null
        ? null
        : l10n.channelFailureLastLine(
            fnthinkAgoLabel(l10n, failure.lastFailedAt) ?? '—',
            channelFailureKindText(l10n, failure.kind),
            failure.consecutiveFailures,
          );

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: AppColors.cardBg(context),
      child: ListTile(
        // 稳定锚点：集成测试与守卫按 family+id 找行，不靠文案
        key: ValueKey('channel-status-${channel.family}-${channel.id}'),
        onTap: () => _open(channel.family),
        leading: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        title: Text(
          name.isNotEmpty ? name : channel.displayName,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppColors.primaryLabel(context),
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              details,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
            if (failureLine != null)
              Text(
                failureLine,
                // 稳定锚点：用例按 family+id 找这一行，不断文案
                key: ValueKey(
                  'channel-failure-${channel.family}-${channel.id}',
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _roleBadge(context, channel.role),
            const SizedBox(width: 6),
            Text(
              statusText,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 主备设置弹层（T11）：三族一起看，每条三个档（主 / 备 / 不参与）。
  ///
  /// 数量**不设硬上限**（维护者的决定），但主通道超过 5 条时给一句提示 ——
  /// 上限卡住会让用户以为"配到第 6 条就自动失效"，而实际只是变慢。
  /// 改一条就立刻写回该族服务（走既有"归一化 → DB → 同步原生"链路），
  /// 弹层保持打开以便连续设置；关闭后本页重取一次。
  Future<void> _showRoleSheet() async {
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final channels = collectActiveChannels();
          final primaryCount = channels
              .where((c) => c.role == ChannelConfigCodec.rolePrimary)
              .length;
          final unsetCount = channels
              .where((c) => c.role == ChannelConfigCodec.roleUnset)
              .length;
          final excludedCount = channels
              .where((c) => c.role == ChannelConfigCodec.roleNone)
              .length;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.mainBackupSettings,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  AppInfoNoteBox(
                    text: l10n.mainBackupHint,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  if (primaryCount > _recommendedPrimaryMax)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        l10n.mainBackupRecommend,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.orange,
                        ),
                      ),
                    ),
                  // 「未设置」是新加通道的起点（1.5.76 反馈 #2）。不解释一句，用户看到那一行
                  // 三段都没选中，只会以为"这控件坏了"。
                  if (unsetCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        l10n.mainBackupUnsetNotice,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.orange,
                        ),
                      ),
                    ),
                  // 对称的那一格：「不参与」有档位、有徽标，却一句话都没有。用户把一条通道
                  // 点成"不参与"之后看到的是它仍躺在列表里但不推送 —— 不解释一句，
                  // "保留配置随时归队"和"这条已经废了"在界面上长得一模一样。
                  if (excludedCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        l10n.mainBackupExcluded,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                  // 设备级那一档，放在逐条通道那张表**之前**：它管的是"这台要不要自动切"，
                  // 而不是"这一条算什么档"。落点按 T113 那份作者走（主备设置只有这一处），
                  // 不在首页另开一格。
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.backupAutoSwitchLabel,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.primaryLabel(context),
                                ),
                              ),
                              // 那句解释只在关掉之后才出现：默认档不需要说明书，
                              // 而"关掉会怎样"必须当场说清（不然下一屏就是"我设的东西怎么不切了"）。
                              if (!_autoBackup)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    l10n.backupAutoSwitchOffNote,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: AppColors.secondaryLabel(context),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        CupertinoSwitch(
                          key: const ValueKey('backup-auto-switch'),
                          value: _autoBackup,
                          activeTrackColor: AppColors.systemGreen(context),
                          onChanged: (v) =>
                              _setAutoBackup(v, () => setSheetState(() {})),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        // 这一份族清单**不在这里数**（`channelFamilies`，T113）：以前这里少数了一族，
                        // 表现就是维护者报的那条"幻念通道能配能显示、主备快捷入口里却没有它"。
                        // 以前不列是有理由的：那一族的角色改只有 `save()` 一条路，而它会**连带重验目标**
                        // （那台设备被取消勾选就抛）⇒「点了主/备没改成」在这里有三种成因，而弹层只有
                        // 一句「这条通道已经不在了」可说 —— 说错的那一句比少一个快捷入口坏得多。
                        // 现在这一族走**只改角色**那条写口（`FnthinkChannelService.setRole`），
                        // 失败只剩"没有这一条"，那一句就说得起了。通道详情页那一格
                        // （`fnthink-channel-role`）仍留着：两个入口改的是同一档，读的是同一份库。
                        for (final family in channelFamilies)
                          for (final c in channels.where(
                            (c) => c.family == family,
                          ))
                            _roleRow(context, l10n, c, () {
                              setSheetState(() {});
                              setState(() {});
                            }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }

  /// 推荐上限：只用于提示，不做硬限制。
  static const int _recommendedPrimaryMax = 5;

  /// 那枚「自动切备」开关（T135）。写的是 prefs 里那把**跨语言**的键：
  /// 作者是这里，读者是原生路由（`BackupModeStore.KEY_AUTO_BACKUP`）——
  /// 所以这一发不通知原生"配置变了"，原生每次路由都现读。
  ///
  /// ⚠ 重画要点两下：弹层是 Navigator 上另一条 route，本页的 `setState` 传不过去 ——
  /// 只点页面的那一下，表现就是"开关拨了、屏幕上没动"（`_roleRow` 同一坑）。
  Future<void> _setAutoBackup(bool value, VoidCallback sheetRefresh) async {
    await BackupMode.setAutoBackupEnabled(value);
    sheetRefresh();
    if (!mounted) return;
    setState(() => _autoBackup = value);
  }

  Widget _roleRow(
    BuildContext context,
    AppLocalizations l10n,
    ActiveChannel channel,
    VoidCallback onChanged,
  ) {
    final options = <(String, String)>[
      (ChannelConfigCodec.rolePrimary, l10n.rolePrimary),
      (ChannelConfigCodec.roleBackup, l10n.roleBackup),
      (ChannelConfigCodec.roleNone, l10n.roleNone),
    ];
    // ⚠ 这里**故意没有**「未设置」这一档：它是新建通道的起点，不是一个可以被选回去的决定。
    // role == unset 时三段都不选中（由上面的 mainBackupUnsetNotice 说明为什么），用户点任意
    // 一段就离开该状态。徽标那侧（_RoleBadge）才需要认得 unset。
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  channel.configName.trim().isNotEmpty
                      ? channel.configName
                      : channel.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.primaryLabel(context),
                  ),
                ),
                Text(
                  '${channel.displayName} · ${channel.target}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SegmentedButton<String>(
            // 一条一行，key 给测试与朗读用
            key: ValueKey('role-picker-${channel.family}-${channel.id}'),
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              for (final (value, label) in options)
                ButtonSegment(value: value, label: Text(label)),
            ],
            selected: {channel.role},
            onSelectionChanged: (selection) async {
              final ok = await updateChannelRole(
                channel.family,
                channel.id,
                selection.first,
              );
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.mainBackupChannelGone)),
                );
              }
              onChanged();
            },
          ),
        ],
      ),
    );
  }

  /// 这一行末尾那句"上次探测于多久以前"。**格式化本身只有一个作者**（[channelHealthAgoLabel]）：
  /// T115 决定一之后，这一句是"过期结论"的一部分（只说正常、不带上次时间就是那句禁令禁的谎），
  /// 各处再抄一份「<1 小时用分钟、否则用小时」就会出现"首页说 3 天前、这里说 72 小时前"。
  /// 这里只补本页的缺省话术：拿不出时间（没记录，或旧的 `email_test_results` 搬进来那种没有时间戳的条目）
  /// 说"从未探测"，而不是留一个空段。
  String _probeAge(AppLocalizations l10n, ChannelHealth? health) {
    return channelHealthAgoLabel(l10n, health?.probedAt) ??
        l10n.channelStatusNeverProbed;
  }
}

/// 角色徽标：主 / 备 / 未设置 / 不参与。三族共用一种形状，颜色只在"主"上实心，
/// 避免首页那页出现三种彩色抢占注意力。
///
/// ⚠ 「未设置」必须单独占一格：它的存在就是"用户还没选过"。落到 default 分支会画成「主」，
/// 等于在界面上替用户做了一个他没做过的决定（新建通道不再默认主，见 1.5.76 反馈 #2）。
///
/// ⚠ 形状归 `FnthinkStatusMark`（tier 档，T148 片16），这里只留**角色→(词, 是否实心)** 这一份判定。
///   原先这是一枚私有 `_RoleBadge extends StatelessWidget` —— 那是个壳：全族扫描那把尺当时只认
///   名以 `Chip` 结尾的类，于是"这一族别再长一份自搭壳"对它根本不响。
Widget _roleBadge(BuildContext context, String role) {
  final l10n = AppLocalizations.of(context);
  final (label, filled) = switch (role) {
    ChannelConfigCodec.roleBackup => (l10n.roleBackup, false),
    ChannelConfigCodec.roleUnset => (l10n.roleUnset, false),
    ChannelConfigCodec.roleNone => (l10n.roleNone, false),
    _ => (l10n.rolePrimary, true),
  };
  return FnthinkStatusMark(
    role: FnthinkMarkRole.tier,
    label: label,
    color: AppColors.blue,
    filled: filled,
  );
}
