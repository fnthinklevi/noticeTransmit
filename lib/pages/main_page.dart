import 'dart:async';
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../l10n/app_localizations.dart';
import '../database/database_helper.dart';
import '../database/database_open_triage.dart';
import '../database/database_recovery.dart';
import '../widgets/ios_dialog_actions.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/platform_channel.dart';
import '../services/services.dart';
import '../services/theme_service.dart';
import '../services/email_service.dart';
import '../services/locale_service.dart';
import '../services/active_channels.dart';
import '../services/update_server_probe.dart';
import '../services/channel_role_guide.dart';
import '../services/app_channel_service.dart';
import '../services/fnthink_inbox_service.dart';
import '../services/fnthink_inbox_display.dart';
import '../services/fnthink_contract_loader.dart';
import '../services/fnthink_l3_grants.dart';
import '../services/fnthink_settings.dart';
import '../services/fnthink_pair_link.dart';
import '../services/fnthink_receive_coordinator.dart';
import '../services/fnthink_remote_runner.dart';
import '../services/fnthink_remote_wiring.dart';
import '../di/service_locator.dart' show getIt;
import '../widgets/remote_execution_banner.dart';
import '../services/sms_service.dart';
import '../update_manager.dart';
import '../models/notification_rule.dart';
import '../models/email_channel.dart';
import '../models/fnthink_channel.dart';
import '../models/fnthink_remote_execution_record.dart';
import '../services/fnthink_channel_mirror.dart';
import '../services/fnthink_channel_service.dart';
import '../theme/app_colors.dart';
import 'notification_page.dart';
import 'channel_status_page.dart';
import 'fnthink_remote_page.dart';
import 'notification_engine_page.dart';
import 'more_page.dart';
import 'history_page.dart';
import 'fnthink_peers_page.dart';
import 'fnthink_channel_list_page.dart';
import 'fnthink_channel_settings_page.dart';
import 'permission_settings_page.dart';
import 'email_settings_page.dart';
import 'webhook_channel_list_page.dart';
import 'app_filter_page.dart';
import 'keywords_page.dart';
import 'rule_list_page.dart';
import 'privacy_policy_page.dart';
import 'notification_forwarding_settings_page.dart';
import 'app_channel_list_page.dart';
import 'update_server_page.dart';
import '../widgets/ios_input_dialog.dart';
import '../widgets/ios_progress_dialog.dart';
import '../widgets/update_dialog_body.dart';

import 'package:notice_transmit/widgets/app_page_route.dart';

// R3 拆分：容器页按域拆分（part 共享 State 私有成员，行为零变化）
// main_page_update: 更新检查/弹窗/下载安装
// main_page_dialogs: 语言切换/权限引导/设备名/关于对话框
// main_page_actions: 页面导航与保存回调、电池规则 CRUD、权限检查与服务启停
part 'main_page_update.dart';
part 'main_page_dialogs.dart';
part 'main_page_actions.dart';

class MainPage extends StatefulWidget {
  final ValueChanged<Locale>? onLocaleChanged;

  const MainPage({super.key, this.onLocaleChanged});

  @override
  State<MainPage> createState() => _MainPageState();
}

/// PageView 里的 tab 页保活壳：滑走/切走再回来时保留页面 State 与滚动位置。
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _MainPageState extends State<MainPage> with WidgetsBindingObserver {
  int _currentIndex = 0;

  /// 三个 tab 的横向分页容器：支持左右滑动切换，也承载底栏点击时的平滑动效。
  final PageController _pageController = PageController();

  /// 程序化跨页动画（如首页直接点「更多」）会途经中间页，期间不让 onPageChanged
  /// 把选中态改回中间页；每次点击递增序号，旧动画结束时不覆盖新目标。
  bool _programmaticTabSwitch = false;
  int _tabAnimationSerial = 0;

  /// 底栏点击切 tab：更新选中态并平滑滚到目标页（而不是硬切）。
  void _selectTab(int index) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (index == 2) unawaited(_refreshFnthinkChannels());
    final changed = index != _currentIndex;
    if (changed) {
      setState(() => _currentIndex = index);
    }
    if (changed && _pageController.hasClients) {
      final serial = ++_tabAnimationSerial;
      _programmaticTabSwitch = true;
      _pageController
          .animateToPage(
            index,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (!mounted || serial != _tabAnimationSerial) return;
            _programmaticTabSwitch = false;
            final settled = _pageController.hasClients
                ? _pageController.page?.round()
                : index;
            if (settled != null && settled != _currentIndex) {
              setState(() => _currentIndex = settled);
            }
          });
    }
  }

  /// 左右滑动落到某一页时，与底栏点击共用同一套选中态/刷新副作用。
  void _onPageChanged(int index) {
    if (_programmaticTabSwitch || index == _currentIndex) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (index == 2) unawaited(_refreshFnthinkChannels());
    setState(() => _currentIndex = index);
  }

  /// 幻念远程控制那一页的依赖（T97 片C）。**在 State 上建一次**：hub 那一行的前置
  /// 与"点进去要推的那张页"用的是同一份 —— 两份就迟早一个读 prefs 一个读另一处。
  final FnthinkRemoteDeps _fnthinkRemoteDeps = FnthinkRemoteDeps.fromLocator();

  /// 幻念通道详情页那枚「测试这条通道」要的两件（#271）。同样在 State 上建一次：
  /// 两个入口（更多页那一格／引擎 hub 那一行）进的是同一张列表页，两份依赖就迟早分叉。
  final FnthinkChannelProbeDeps _fnthinkChannelProbe =
      FnthinkChannelProbeDeps.fromLocator();

  bool _isCheckingUpdate = false;
  bool _isDownloading = false;
  // 首页推送记录总数（统一以 DB 为准，与更多页统计/状态栏统计共用同一数据源）
  int _notificationTotalCount = 0;

  /// 通道健康度的主动探测节奏（#183）。只在**前台**跑：退到后台就停 ——
  /// 后台的网络轮询在 ROM 那里就是"耗电的常驻服务"，被杀之后的那一轮归 §4-9 那颗闹钟管。
  Timer? _healthProbeTimer;

  /// 首页「幻念收件」那一格的未读数。**这一页不数**，只从收件咽喉取（`FnthinkInboxService`），
  /// 于是它与历史页收件档、详情里那个未读点是同一个数。
  int _fnthinkInboxUnread = 0;

  /// 更多页那一行「幻念推送通道」的读数（T103）。
  ///
  /// 那一行以前画的是静态描述（"这台设备作为发送方的那些转发目标"），而同一组里
  /// webhook／自建应用画的是「已配置 X 个 · 启用 X 个」—— 四行并列、读法却两种，
  /// 扫一眼分不清哪一行配过。现在四行走同一句摘要，所以这一族也得有份条数。
  List<FnthinkChannel> _fnthinkChannels = const [];

  /// 从 DI 取那**一个**实例（T104 片②）：它带着一份内存列表（`cachedChannels`），首页与通道
  /// 状态页那张「当前推送通道」清单读的就是这一份。此前这里与两张幻念页各 new 一份，理由是
  /// "无状态、只是库的一层皮" —— 有了缓存之后那句话不再成立：各 new 一份就是"谁装载的谁看得见"，
  /// 而装载发生在这一份上，清单读另一份永远是空表 ⇒ 配好的幻念通道在首页不出现，还不报任何错。
  final FnthinkChannelStore _fnthinkChannelStore =
      GetIt.instance<FnthinkChannelService>();

  final WebhookService _webhookService = GetIt.instance<WebhookService>();
  final BatteryService _batteryService = GetIt.instance<BatteryService>();
  final NotificationService _notificationService =
      GetIt.instance<NotificationService>();
  final PermissionService _permissionService =
      GetIt.instance<PermissionService>();
  final FilterService _filterService = GetIt.instance<FilterService>();
  final UpdateService _updateService = GetIt.instance<UpdateService>();
  final DeviceInfoService _deviceInfoService =
      GetIt.instance<DeviceInfoService>();
  final ThemeService _themeService = GetIt.instance<ThemeService>();
  final SmsService _smsService = GetIt.instance<SmsService>();
  final FnthinkInboxService _fnthinkInbox =
      GetIt.instance<FnthinkInboxService>();

  /// T176 ④：回前台补一轮的入口。生产装配里一定有；测试容器可能没装它 ⇒ 用可空字段，
  /// 不因为"这一页被单独挂起来测"就抛。
  FnthinkReceiveCoordinator? _fnthinkReceiveCoordinator;

  /// 首页「当前推送通道」：条目、健康态与显示格式都来自 [collectActiveChannels]（第 6 步单点），
  /// 与历史记录入库时的送达键快照同源。这里只做显示形状。
  /// status 四态（ok / error / stale / unknown）来自健康单点 `channel_health_*`：
  /// **没有探测结果就报未知，不再一律报正常**（T01）。
  /// 过期那一档要说"正常"，就必须同屏带出"上次探测于何时"（T115 决定一）⇒ 这里把
  /// `probedAt` 一起交给页面；那句"多久以前"的格式化只有 `channelHealthAgoLabel`
  /// 一个作者，本页与页面都不抄第二份。要让首页少出现"很久以前"，靠的是探测真的
  /// 在跑（#183 的主动节奏），而不是把标签改回恒绿。
  ({List<Map<String, String>> rows, int hiddenOthers}) _getActiveChannels() {
    // 首页只画主通道（T151）；过滤与"藏了几条"这两个数都由 `splitHomeChannels` 一处算，
    // 页面不自己判 role。被藏的仍在通道状态页与推送里 —— 所以这里要把数目带出去说一句。
    final all = collectActiveChannels();
    final split = splitHomeChannels(all);
    return (
      rows: split.homeRows
          .map(
            (c) => {
              'label': c.displayLine,
              'status': c.statusLabel,
              'probedAt': '${c.health?.probedAt ?? 0}',
            },
          )
          .toList(growable: false),
      hiddenOthers: split.hiddenOthers,
    );
  }

  List<Widget> _buildPages() {
    // 只取一次：那两份（显示哪几行 / 藏了几条）必须来自同一遍读，
    // 取两遍会出现"少了一行而那句提示还说另有 2 条"的自相矛盾。
    final homeChannels = _getActiveChannels();
    return [
      NotificationPage(
        guideActive: _currentIndex == 0,
        notificationPermissionGranted:
            _permissionService.notificationListenerGranted,
        foregroundServiceRunning: _notificationService.serviceRunning,
        // 暂停推送是原生那一份独立状态（通知栏/小部件改的），这里只做"读回来的那一份"的搬运。
        pushActive: _notificationService.pushActive,
        notificationCount: _notificationTotalCount,
        activeChannels: homeChannels.rows,
        hiddenChannelCount: homeChannels.hiddenOthers,
        callSmsForwarding: _smsService.callSmsForwarding,
        onStartService: _startForegroundService,
        onStopService: _stopForegroundService,
        onResumePush: _resumePush,
        onOpenNotificationForwardingSettings:
            _openNotificationForwardingSettingsPage,
        onRefresh: _pullToRefreshHome,
        onOpenHistory: _openHistoryPage,
        onOpenChannelStatus: _openChannelStatusPage,
        onOpenPermissionSettings: _openPermissionSettingsPage,
        fnthinkInboxUnread: _fnthinkInboxUnread,
        onOpenInbox: _openFnthinkInboxPage,
      ),
      // 中间那一格＝通知引擎骨架页（T15）：电量/温度两类设备侧告警的入口。
      // 电量页原先直接挂在这里、由本页逐个包回调，现在它订阅自己的服务并由骨架页 push。
      // T97 片C：hub 上「远程控制」那一行的前置要在这台机器上现算（接收已开／已过同意门／
      // 远程执行开关），所以把那一页的依赖（含 gate 读口）交给它 —— 缺省 null 时那一行
      // 按「还不知道」画，不禁用也不撒谎。
      NotificationEnginePage(
        guideActive: _currentIndex == 1,
        remoteDeps: _fnthinkRemoteDeps,
        remoteGateOf: _fnthinkRemoteDeps.gate,
        channelProbe: _fnthinkChannelProbe,
      ),
      MorePage(
        key: ValueKey('more_${_themeService.themeMode.index}'),
        tabActive: _currentIndex == 2,
        webhookChannels: _webhookService.channels,
        appChannels: GetIt.instance<AppChannelService>().channels,
        // 另外两族也报同一个数（T103）：邮件读的是服务里那份内存列表（装配链里已 load 过），
        // 幻念读的是本页 State 上那一份 —— 两个都是"条数"，都不替健康度说话。
        emailChannels: GetIt.instance<EmailService>().cachedChannels,
        fnthinkChannels: _fnthinkChannels,
        deviceName: _deviceInfoService.deviceName,
        enabledPackagesCount: _filterService.enabledPackages.length,
        appFilterMode: _filterService.appFilterMode,
        blacklistCount: _filterService.blacklistKeywords.length,
        whitelistCount: _filterService.whitelistKeywords.length,
        ruleCount: _filterService.notificationRules.length,
        isCheckingUpdate: _isCheckingUpdate,
        themeMode: _themeService.themeMode,
        onThemeModeChanged: (mode) {
          _themeService.setThemeMode(mode);
          setState(() {});
        },
        onOpenWebhookSettings: _openWebhookChannelsPage,
        onOpenEmailSettings: _openEmailSettingsPage,
        onOpenAppChannels: _openAppChannelsSettingsPage,
        // 幻念：这一格只管「这台往哪发」的那些通道；设置从列表页右上齿轮进，
        // 不在这条分组里再长第二格（维护者 2026-10-06 定）。
        onOpenFnthinkChannels: _openFnthinkChannelsPage,
        onShowDeviceNameDialog: _showDeviceNameDialog,
        onShowAboutDialog: _showAboutDialog,
        onShowWhatsNewDialog: _showWhatsNewEntry,
        onOpenAppFilter: _openAppFilterPage,
        onOpenKeywords: _openKeywordsPage,
        onOpenRules: _openRuleListPage,
        onOpenNotificationForwardingSettings:
            _openNotificationForwardingSettingsPage,
        onCheckUpdate: _manualCheckUpdate,
        onOpenUpdateServer: _openUpdateServerPage,
        onOpenPrivacyPolicy: _openPrivacyPolicyPage,
        onChangeLanguage: _onChangeLanguage,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    if (GetIt.instance.isRegistered<FnthinkReceiveCoordinator>()) {
      _fnthinkReceiveCoordinator = GetIt.instance<FnthinkReceiveCoordinator>();
    }
    WidgetsBinding.instance.addObserver(this);
    _setupMethodChannel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _postInit();
      // T83：冷启动（含进程被杀之后从通知进来）那枚 messageId 由**这里**来取，不在原生推：
      // `configureFlutterEngine` 比这个 handler 装起来更早，那时推出去会静默丢掉，
      // 表现正是维护者报的"点了通知只打开软件"。没有待跳的那条时这一发不会做任何导航。
      unawaited(_consumeNotificationOpenTargetOnLaunch());
      // #176 片4：冷启动是"点开配对链接"那一路（系统直接把 VIEW intent 交给 Activity）。
      // 与上面同一条理由：这一刻原生推不动（handler 还没装），只能由 Dart 来取。
      unawaited(_consumeFnthinkPairLink());
      // 白名单通知触发那一路（契约 sources.L1 的第二条来源）：冷启动来取。
      // 与上面两条**完全同一形状** —— 原生在 `configureFlutterEngine` 那一刻推不动，
      // 而通知却可能早于这一刻到达（`NotificationMonitorService` 自己会把进程拉起来）。
      unawaited(_drainLocalRemoteCommands());
      // T147 ③：进程被杀留下的那些「待执行」行，重启后收一次尾。
      // 没有这一发，`sweepInterrupted` 就只有一个测试调用点 —— 而那些行会一直写着
      // 「待执行」，历史页永远说"这条还没开始"，而这台设备其实早就把它忘了。
      unawaited(_sweepInterruptedRemoteExecutions());
    });
  }

  Future<void> _postInit() async {
    try {
      // 自建应用通道：启动加载（送达标签/首页通道状态共用数据源）
      // ⚠ 它在这条 try 之内：库打不开时这一发也是要读库的，过去放在外面会让异常
      //   从 `_postInit` 直接冒出去（页面什么都不说）。
      await GetIt.instance<AppChannelService>().loadChannels();
      // P2：冷启动时把当前实际语言同步给原生端（最近任务页应用名 / Webhook 文案 / 桌面图标别名）。
      // 此前只在"用户手动切换语言"时才调用 setLocaleLabel，system 模式下 flutter.locale 从未写入，
      // 原生端只能退回默认 "zh"，导致系统语言为英文场景下最近任务页仍显示中文；
      // 反向地，曾手动切到英文再切回"默认"时，残留的 flutter.locale="en" 会让中文系统显示英文名。
      // 这里在冷启动即按 LocaleService.currentLocale 校正一次，确保原生端与界面语言一致。
      _syncNativeLocaleOnStartup();

      await _checkPermissions();
      _getDeviceInfo();
      await _batteryService.refreshStatus();
      _batteryService.startRefreshTimer();
      GetIt.instance<TemperatureService>().loadSettings();

      // 首页计数卡刷新。⚠ 这里**不再**向原生同步"今日计数基数"（T131）：那一发把 DB 的
      // 今日记录数灌成常驻通知里那句「当日已推送」，于是暂停转发时那个数照涨 —— 记录与推送
      // 是两个口径，原生扇出那一次才是后者的唯一作者。
      await _refreshTotalCount();
      // 收件未读数与推送总数同一批取：两个都是"首页那两张计数卡"的数字，分两批读就会出现
      // 一格是新的、一格是旧的。
      await _refreshFnthinkInboxUnread();

      // 加载推送通道配置 + 启动每日归档定时器
      await _webhookService.loadChannels();
      final emailService = GetIt.instance<EmailService>();
      await emailService.loadChannels();
      // 幻念通道那一份条数也在这里取（T103）：更多页那一行现在要说「已配置 X 个」，
      // 而它没有像另两族那样的常驻 service 持有列表 —— 取一次、存在本页 State 上。
      await _refreshFnthinkChannels();
      await _smsService.loadSettings();
      _notificationService.startDailyExport();
      // 通道健康度的主动节奏（#183）：冷启动立刻探一轮，之后每
      // [ChannelHealthStore.staleness] 一轮。必须排在三个 loadChannels 之后 ——
      // 探测目标读的是服务里的内存列表，早一步就是对着空列表交一份"无事可做"。
      _startHealthProbeCadence();
      // 装配链里前面已有 4 个 await：页面在此期间被销毁时，裸 setState 抛异常会被下面的
      // catch 吞掉，连带**跳过** `_checkFirstLaunch()` 与延迟启动服务那一段（㊽ 实测冒出来的正是它）。
      // 守卫放在这里而不是靠 catch：语义不变（页面没了就不该继续），但不再靠异常控制流。
      if (!mounted) return;
      setState(() {});

      await _checkFirstLaunch();

      // T199 ②：本次启动确实经历过开库失败时，才问要不要恢复重建前的旧库备份。
      // 正常启动不弹，避免把「磁盘上还留着历史备份」变成每次开屏的打扰。
      if (DatabaseHealth.openFailures > 0) {
        unawaited(_offerDatabaseRecovery());
      }

      // 离线补库（长后台后可能几千条）与送达补偿都放到首帧之后：放在启动页会超过 T253 的
      // 8 秒步，真机表现就是卡在「加载通知记录」。补库是确认制，写失败/中途退出都不会丢。
      // T194 的回执同步排在补库之后（同一批库操作不抢写锁）。
      unawaited(_hydrateOfflineThenSync());

      if (!_notificationService.serviceManuallyStopped) {
        Future.delayed(const Duration(milliseconds: 1000), () {
          if (mounted) {
            _startForegroundService();
          }
        });
      }

      _checkUpdateOnStartup();
    } catch (e) {
      debugPrint('页面初始化失败: $e');
      // 这条 catch 吞掉的不是"一点小毛病"，而是**整条装配链的后半段**：首启引导、
      // 延迟启动前台服务、更新检查都在 catch 之前，异常一抛它们全部没跑（㊽ 的那次实测
      // 就是这个形状）。所以必须让用户看见"这一步没成"，而不是只在日志里留一行。
      // ⚠ 只在 mounted 时说：页面已销毁时 context 不可用，这正是 ㊽ 的原始病灶。
      if (mounted) {
        if (e is DatabaseUnavailableException) {
          // T199 ④：打不开库时不再只留一行日志，也不允许把“已保留的原库”说成损坏。
          unawaited(_showDatabaseUnavailable(e));
        } else {
          _showInfo(AppLocalizations.of(context).pageInitFailed('$e'));
        }
      }
    }
  }

  /// T199 ②：重建过库之后，磁盘上那份 `.corrupt-*` 是唯一能救回历史的原件。
  ///
  /// 只做一件事：把「有一份可校验的旧库」说给用户，并把选择权交给他。校验与覆盖都在
  /// [DatabaseHelper.restoreFromBackup] 里，页面不自己判「这份能不能读」。
  Future<void> _offerDatabaseRecovery() async {
    if (!mounted) return;
    final backup = await DatabaseRecovery().latestBackup();
    if (backup == null || !mounted) return;

    const dismissedKey = 'db_recovery_dismissed_path';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(dismissedKey) == backup.path) return;
    if (!mounted) return;

    final l10n = AppLocalizations.of(context);
    final restore = await IosDialogActions.askConfirm(
      context,
      title: l10n.databaseRecoveryTitle,
      message: l10n.databaseRecoveryBody(
        DatabaseRecovery.formatMoment(backup.modifiedAt),
        DatabaseRecovery.formatBytes(backup.sizeBytes),
      ),
      confirmText: l10n.databaseRecoveryConfirm,
      cancelText: l10n.notNow,
      destructive: true,
      barrierDismissible: false,
    );
    if (!restore) {
      await prefs.setString(dismissedKey, backup.path);
      return;
    }

    try {
      await DatabaseHelper().restoreFromBackup(backup.path);
      await prefs.setString(dismissedKey, backup.path);
      await _notificationService.loadRecords();
      await _refreshTotalCount();
      await _refreshFnthinkInboxUnread();
      if (mounted) {
        setState(() {});
        _showInfo(l10n.databaseRecoveryDone);
      }
    } catch (e) {
      if (mounted) _showInfo(l10n.databaseRecoveryFailed('$e'));
    }
  }

  /// T199 ④：库打不开时的显式出口 —— 原库保留、可重试，不把异常伪装成“页面初始化失败”。
  ///
  /// P1-1：若本次打开前自动留了迁移前快照，这里多给一档「恢复迁移前备份」。
  /// 恢复仍走 [DatabaseHelper.restoreFromBackup] 的「先只读校验、再覆盖、失败回滚」，
  /// 页面不自己判这份备份能不能读。
  Future<void> _showDatabaseUnavailable(
    DatabaseUnavailableException error,
  ) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    debugPrint(
      '[db] open failed (original kept, not rebuilt): ${error.cause}; '
      'snapshot=${error.migrationSnapshotPath ?? "-"}; '
      'diag=${DatabaseHealth.snapshot()}',
    );

    final snapshotPath = error.migrationSnapshotPath;
    final snapshot = snapshotPath == null
        ? null
        : await DatabaseRecovery.infoFor(snapshotPath);
    if (!mounted) return;
    if (snapshot != null) {
      final choice = await IosDialogActions.askDatabaseOpenFailure(
        context,
        title: l10n.databaseMigrationBackupTitle,
        message: l10n.databaseMigrationBackupBody(
          DatabaseRecovery.formatMoment(snapshot.modifiedAt),
          DatabaseRecovery.formatBytes(snapshot.sizeBytes),
        ),
        retryText: l10n.retry,
        restoreText: l10n.databaseMigrationRestore,
        cancelText: l10n.cancel,
      );
      if (!mounted ||
          choice == null ||
          choice == DatabaseOpenFailureChoice.cancel) {
        return;
      }
      if (choice == DatabaseOpenFailureChoice.restoreSnapshot) {
        await _restoreMigrationSnapshot(snapshot.path);
        return;
      }
      await _retryDatabaseOpen();
      return;
    }

    // T222：安全存储不可用时，「重试」救不回来 —— 那句话要写成"去系统设置清数据"
    // 而不是「再打开一次」；两者共用同一个确认框（不新造第二枚弹层）。
    final secureStorage = error.cause is DatabaseSecureStorageException;
    // 走公共确认框：标题/按钮色/barrier 只有一位作者（T199 不新造第二枚弹层）。
    final retry = await IosDialogActions.askConfirm(
      context,
      title: secureStorage
          ? l10n.secureStorageUnavailableTitle
          : l10n.databaseUnavailableTitle,
      message: secureStorage
          ? l10n.secureStorageUnavailableBody
          : l10n.databaseUnavailableBody,
      confirmText: l10n.retry,
      cancelText: l10n.cancel,
      destructive: false,
      barrierDismissible: false,
    );
    if (!retry || !mounted) return;
    await _retryDatabaseOpen();
  }

  /// 重试开库；失败时回到同一个出口（有快照就还是三档选择）。
  Future<void> _retryDatabaseOpen() async {
    try {
      await DatabaseHelper().retryOpen();
      if (!mounted) return;
      unawaited(_postInit());
    } catch (e) {
      if (!mounted) return;
      if (e is DatabaseUnavailableException) {
        await _showDatabaseUnavailable(e);
      } else {
        _showInfo(AppLocalizations.of(context).pageInitFailed('$e'));
      }
    }
  }

  /// 用迁移前快照覆盖当前库并重开。
  ///
  /// 成功时只提示「请重新打开应用」：当前页面是在失败路径上停下的，装配链没有跑完，
  /// 在这里接着跑 `_postInit` 会把刷新定时器启动两遍（部分步骤在失败前已经跑过）。
  Future<void> _restoreMigrationSnapshot(String snapshotPath) async {
    final l10n = AppLocalizations.of(context);
    try {
      await DatabaseHelper().restoreFromBackup(snapshotPath);
      if (mounted) _showInfo(l10n.databaseMigrationRestoreDone);
    } catch (e) {
      if (mounted) _showInfo(l10n.databaseMigrationRestoreFailed('$e'));
    }
  }

  /// P2：把当前语言同步到原生端（幂等）。
  /// system 模式按当前系统语言解析，与 LocaleService.currentLocale 的语义保持一致。
  void _syncNativeLocaleOnStartup() {
    try {
      final localeService = GetIt.instance<LocaleService>();
      final locale = localeService.currentLocale;
      AppChannels.notification.invokeMethod(
        'setLocaleLabel',
        locale.languageCode,
      );
    } catch (e) {
      debugPrint('同步原生语言失败: $e');
    }
  }

  /// 刷新首页"推送历史"总条数（以 DB 为准，统计口径与更多页/状态栏统一）
  Future<void> _refreshTotalCount() async {
    final count = await _notificationService.getTotalCount();
    if (mounted && count != _notificationTotalCount) {
      setState(() => _notificationTotalCount = count);
    }
  }

  /// 刷新首页「幻念收件」那一格的未读数。
  ///
  /// ⚠ 取失败时**保留上一次的数**，不回落成 0：0 在这张卡上的意思是"没有未读"，
  /// 而"没读到"与"没有"是两件事 —— 把它画成 0 等于当着用户的面宣布消息没了（本仓那条
  /// "不静默丢失"的不变量也包括不悄悄把待读说成已读）。首帧本来就是 0，那时还没有过承诺。
  Future<void> _refreshFnthinkInboxUnread() async {
    try {
      final n = await _fnthinkInbox.unreadCount();
      if (mounted && n != _fnthinkInboxUnread) {
        setState(() => _fnthinkInboxUnread = n);
      }
    } catch (e) {
      debugPrint('[fnthink] 收件未读数没取到，沿用上一个数: $e');
    }
  }

  /// 刷新「幻念通道」那一条的读数（T103：更多页那一行现在要说条数）。
  ///
  /// ⚠ 取失败时**保留上一份**，不回落成空列表：空列表在那一行上的意思是「未配置」，
  /// 而"没读到"与"没有"是两件事（与 `_refreshFnthinkInboxUnread` 同一条不变量）。
  Future<void> _refreshFnthinkChannels() async {
    try {
      final rows = await _fnthinkChannelStore.list();
      if (mounted) setState(() => _fnthinkChannels = rows);
      await publishFnthinkChannelMirror(rows);
    } catch (e) {
      debugPrint('[fnthink] 通道条数没读到，沿用上一份: $e');
    }
  }

  Future<void> _checkFirstLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    final hasLaunched = prefs.getBool('has_launched') ?? false;
    if (!hasLaunched) {
      await prefs.setBool('has_launched', true);
    }
    await _maybeShowRoleGuide();
    // T203：每次升级后的那一句「这次更新带来了什么」——排在引导之后，
    // 两枚都是一次性，叠着弹会把前一句顶掉。
    await _maybeShowWhatsNew();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _batteryService.stopRefreshTimer();
    _healthProbeTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      // 首页电量卡只在看得见的时候需要跟着变：后台停掉 30 秒一次的 `getBatteryStatus`，
      // 回前台立刻补一次读数再恢复计时（否则会先显示后台前的旧值，最多 30 秒）。
      _batteryService.startRefreshTimer();
      unawaited(_batteryService.refreshStatus());
      // 监听状态与推送开关都存在**原生那一份**里，而这两处都不会往 Dart 推事件
      //（没有 EventChannel）。用户在通知栏或桌面小部件上按了暂停，回到软件必须重读一次 ——
      // 否则首页那一格还停在上一轮的绿色上，说的正是"一切照旧"那句假话。
      unawaited(
        _notificationService.loadServiceState().then((_) {
          if (mounted) setState(() {});
        }),
      );
      // B64：权限也必须回前台重读一次。通知读取权限可以在 ROM 设置页里被撤掉，而
      // `loadServiceState()` 读的是**用户监听开关**（用户没动过 ⇒ 仍是 true），
      // 只重读服务状态时首页那一格会继续画绿圈说"正在运行" —— 权限这一发才是它
      // 唯一的跟上时机（此前只在 push 进权限页之后才跑，见 main_page_actions 的退页那一发）。
      unawaited(_checkPermissions());
      // 回到前台时再补一次离线队列与送达结果：Activity 被收走期间，原生那边可能又攒了
      // 一批没交接的记录。交接是确认制，重复跑只是按 id 去重，不会重复入库。
      unawaited(_hydrateOfflineOnResume());
      // T176 ④ + T194：回前台补一轮收货，并且**先等发件回执看守取回回执、再清扫**
      // （顺序是判据：清扫读的是「还在路上」那一格，先扫会把刚取到回执的那条标成 no-receipt）。
      unawaited(_syncReceiptsThenSweep());
      // 收件未读数也在这里重取：收货循环在后台跑，它落库的那几条不会往 UI 推事件。
      // 不接实时事件总闸的理由是这一格的时效要求是"回到前台就该对"，而不是"秒级跳变"。
      unawaited(_refreshFnthinkInboxUnread());
      // 通道那一条的读数同理（T103）：新增／删除／启停都发生在应用内，回到前台重取一次
      // 就能保证「更多页那一行说的数」与库里一致，不必再加一条实时事件总闸。
      unawaited(_refreshFnthinkChannels());
      // 通道健康度同理（#174）：6h 时效一过，"上次成功"会被判成「未知」，而此前只有
      // 进那三个族页才会重探 —— 首页这张卡/状态页会一直挂着"未知"没人管。
      // T147 片2：**回前台补一次收尾**。启动链那一发（`addPostFrameCallback`）只在冷启动跑，
      // 而"进程被杀/窗口被系统回收"这条形状**也**会出现在"从后台切回来"这一刻 ——
      // 那些行还写着「待执行」，而工作集里已经没有它们（`sweepInterrupted` 只收
      // 不在工作集里的那些，判据在 runner 内部）。
      // ⚠ 启动链那一发**不能**撤：冷启动时首帧后还没有 `resumed`，撤了就没有下一次。
      // ⚠ 与"回前台重取各页读数"同族同理由：那些事实都是在后台期间变的。
      unawaited(_sweepInterruptedRemoteExecutions());
      // 通道健康度同理（#174 → #183）：时效一过，"上次成功"会被判成「未知」，而此前只有
      // 走进那三个族页才会重探 —— 首页这张卡/通道状态页会一直挂着"未知"没人管。
      // 打开软件（含回前台）立刻探一轮，顺带把定时器重新起起来。
      // 仍是 stale-only：真发请求的只有过时效的那几条 —— 周期与时效是同一个数，
      // 所以"最迟一轮"就等于"过期的那条最多撑一轮"。
      _startHealthProbeCadence();
      final localeService = GetIt.instance<LocaleService>();
      if (localeService.shouldPromptSwitch) {
        await _showLanguageSwitchDialog(localeService);
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // 后台不留网络轮询：ROM 把它算成"耗电的常驻服务"。进程被杀之后的那一轮归 §4-9 那颗闹钟。
      _healthProbeTimer?.cancel();
      // 首页电量卡也停：它每 30 秒发一次 `getBatteryStatus`，后台没人看这张卡。
      // 回前台由 `resumed` 那一支补一次读数并重新起表。
      _batteryService.stopRefreshTimer();
    }
  }

  /// 显示短时效的提示条（2 秒），并在弹出前/跳转前先收起上一条，
  /// 满足“显示时间缩短、跳转到其他页面时消失”的要求。
  void _showInfo(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  /// 统一的页面跳转入口：跳转前收起底部提示条，使其不再残留到其他页面。
  Future<T?> _pushPage<T>(Widget page) {
    if (!mounted) return Future<T?>.value(null);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    return Navigator.push<T>(context, AppPageRoute(builder: (_) => page));
  }

  void _setupMethodChannel() {
    AppChannels.notification.setMethodCallHandler((call) async {
      if (call.method == 'onNotificationReceived') {
        final Map<String, dynamic> record = Map<String, dynamic>.from(
          call.arguments,
        );
        // 返回值 = 落库成功没有。原生据此决定是否把这条从离线队列里删掉：
        // 写失败（库被锁/异常）时返回 false，记录留在原生队列下次再交，而不是两边都没有。
        final persisted = await _notificationService.addRecord(record);
        if (!mounted) return persisted;
        _refreshTotalCount();
        setState(() {});
        return persisted;
      } else if (call.method == 'onDeliveryResult') {
        // webhook 送达结果回传：更新对应记录的状态
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          call.arguments,
        );
        await _notificationService.updateDelivery(
          data['notificationId']?.toString() ?? '',
          data['webhookType']?.toString() ?? '',
          data['status']?.toString() ?? '',
          data['message']?.toString() ?? '',
          httpCode: (data['httpCode'] as num?)?.toInt() ?? 0,
          channelUrl: data['channelUrl']?.toString() ?? '',
          channelId: data['channelId']?.toString() ?? '',
          viaBackup: data['viaBackup'] == true,
          // T220：与 drainPendingDeliveries 读同一对键（原生旧版不带 ⇒ 0 ⇒ 按"没报"处理）。
          attempts: (data['attempts'] as num?)?.toInt() ?? 0,
          elapsedMs: (data['elapsedMs'] as num?)?.toInt() ?? 0,
        );
        setState(() {});
      } else if (call.method == 'onBatteryChanged') {
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          call.arguments,
        );
        _batteryService.updateBatteryStatus(data);
        setState(() {});
      } else if (call.method == 'onSmsPermissionResult') {
        setState(() {});
      } else if (call.method == 'onPhonePermissionResult') {
        setState(() {});
      } else if (call.method == 'onFnthinkNotificationOpened') {
        // T83：App 还活着时点了一条幻念收件通知。原生这一发**只交一个"去问一次"的讯号**，
        // id 仍然只从 `takeFnthinkOpenTarget` 那一个出口走 ⇒ 同一条不会经由两个通道各跳一次。
        unawaited(_openFnthinkMessageFromNotification());
      } else if (call.method == 'onFnthinkPairLinkReceived') {
        // #176 片4：App 活着时点开了配对链接。同样只交一个讯号 —— 那一串只从
        // `takeFnthinkPairLink` 一个出口走，所以冷启动那一发与这一发不可能各弹一次输入层。
        unawaited(_consumeFnthinkPairLink());
      } else if (call.method == 'onLocalRemoteCommand') {
        // 白名单通知触发那一路：原生只交一个「去问一次」的讯号，
        // 真的那一条只从 `RemoteCommandWiring.drainLocalCommands` → 原生 `take()` 一个出口走
        // （与 T83 / #176 同一条纪律：讯号可以重，取不能重）。
        // ⚠ 这条分支挂在 widget 上是**当前代码形状下的唯一位置**：同一个 channel 名的
        //   handler 全仓只有这一处（上面六个分支都在这里），另开一个 `setMethodCallHandler`
        //   会把整个顶掉，收件/送达/电量/T83/#176 六条链一起失灵，而症状只是"通知不刷新"。
        unawaited(_drainLocalRemoteCommands());
      }
    });
  }

  /// 白名单通知触发那一路：把原生那边攒着的指令取空并逐条走判定/执行。
  ///
  /// ⚠ 契约还没读到就**直接返回**，与 `onCommand` 那一格同一条理由：不这么判的话
  ///   下面 `getIt<RemoteCommandWiring>()` 会在 `cached!` 上崩，而这次崩溃落在
  ///   「首帧后回调 + 原生讯号」这两条路上，现场没有任何线索指向它。
  ///   跳过的后果是那一条过 60 秒后被原生丢弃（不执行）—— 这是 fail-safe 那一侧。
  Future<void> _drainLocalRemoteCommands() async {
    if (getIt<FnthinkContractLoader>().cached == null) return;
    await getIt<RemoteCommandWiring>().drainLocalCommands();
  }

  /// 冷启动首帧后：先把原生离线队列/送达结果补进来，再做 T194 那条回执顺序。
  ///
  /// 补库是确认制的（落库成功才 ack），所以这里慢一点不会丢数据；把两者串起来是为了
  /// 同一时刻只有一条重活链在读/写库，不和启动页抢锁。
  Future<void> _hydrateOfflineThenSync() async {
    await _notificationService.hydrateOfflineData();
    await _syncReceiptsThenSweep();
    if (!mounted) return;
    await _refreshTotalCount();
    await _refreshFnthinkInboxUnread();
    if (mounted) setState(() {});
  }

  /// 回前台补库后刷新首页两张计数卡：后台收走 Activity 期间原生攒下的那批已经入库了，
  /// 但首页读数还是离开前那一份。回执同步在 `didChangeAppLifecycleState` 里另有独立一发。
  Future<void> _hydrateOfflineOnResume() async {
    await _notificationService.hydrateOfflineData();
    if (!mounted) return;
    await _refreshTotalCount();
    await _refreshFnthinkInboxUnread();
    if (mounted) setState(() {});
  }

  /// T194：回前台 / 冷启动共用的那条顺序。
  ///
  /// ① 发件回执看守先跑（只取回执，快、不 hold、接收关着也能发）；
  /// ② 补一轮收货（远程执行的回执是一条**消息**，由既有循环收；这一步不等）；
  /// ③ 才轮到 T175 的超时清扫 —— 它读的是「还在路上」那一格，先扫会把一条其实已经
  ///    送达、只是还没人取回执的记录标成 `no-receipt`（反馈⑭ 那条形状）。
  ///
  /// 清扫放在最后而不撤：过了 30 分钟确实没有回执的那些仍要标成没回执；
  /// 有回执的在这一步之前已经变成「已送达」，清扫不会再碰它。
  Future<void> _syncReceiptsThenSweep() async {
    final coordinator = _fnthinkReceiveCoordinator;
    if (coordinator != null) {
      try {
        await coordinator.runReceiptWatchdogNow();
      } catch (e) {
        // 看守失败不改本机任何一格；清扫照旧（没有回执的本来就该落下）。
        debugPrint('[fnthink] 回前台回执同步失败（清扫照旧）：$e');
      }
      unawaited(coordinator.receiveOnce());
    }
    await _notificationService.sweepStaleDeliveries();
  }

  /// 把还写着「待执行」的那些行收一次尾（T147 ③ / 片2）。
  ///
  /// ⚠ **两个调用点不是冗余，是两条不同的路**：
  ///   - 启动链（`addPostFrameCallback`）：冷启动，进程被杀之后第一次进来；
  ///   - `resumed`：**从后台切回来**。系统回收后台进程后用户切回来就是这一格，
  ///     而那一发 `_postInit` 不会再跑（首帧已经过了）⇒ 那些行会一直写着
  ///     「待执行」，工作集里已经没有它们。
  ///   少任何一条，那条形状就复现一次。
  ///
  /// ⚠ 判据与上面同一条：**契约没读到就直接返回**。runner 的注册闭包里读 `cached!`，
  ///   把这一发放进 `setupLocator` 会在装配那一刻崩（#178 片1b 真机那颗），
  ///   而这一串跑在「首帧后回调」里，崩一次现场没有任何线索指向契约加载顺序。
  /// ⚠ 只收**不在本进程工作集里**的那些（判据在 `sweepInterrupted` 内部）——
  ///   本进程刚收下、正在等窗口的那一条不该被这一刀砍掉。
  ///   **这一格也是片2 那个 `dispose` 接线必须留在容器拆卸上的理由**：
  ///   挂到 `paused` 上会撤掉正在等的窗口，于是那一行既没有回执也不在工作集里 ——
  ///   两头都够不着，它就永远停在「待执行」。
  /// 收不了的后果是那几行下次进来再收，不是丢消息。
  Future<void> _sweepInterruptedRemoteExecutions() async {
    if (getIt<FnthinkContractLoader>().cached == null) return;
    // T200：只收 `in` 方向 —— 本机那一发被系统打断＝真的没做成。`out` 方向是我在等
    // 对面回执，重启只说明**状态未知**；runner 那侧只写 `no-receipt`，迟到的回执能翻案。
    final open = await DatabaseHelper().loadUnsettledRemoteExecutions(
      direction: kFnthinkRemoteDirectionIn,
    );
    if (open.isEmpty) return;
    await getIt<RemoteCommandRunner>().sweepInterrupted(open);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = _buildPages();
    return Scaffold(
      // 背景层住在 AppRoot 的 CupertinoApp.builder 里；页面自己不铺底色。
      backgroundColor: Colors.transparent,
      // 底栏是浮在内容上的玻璃胶囊：body 必须一直铺到屏幕底，否则 Scaffold 会把
      // 内容在底栏顶部裁掉，椭圆上方就出现一条「没有内容」的暗带（不是玻璃遮罩，
      // 是 body 被截断）。extendBody 之后只有胶囊本体挡内容，周围仍能透出列表。
      extendBody: true,
      // ⚠ 撤销入口那一半（契约 `delay.cancelChannels` 的 `inAppBanner`）。
      //   放在 **IndexedStack 之上**而不是某一页里：指令可能被任何一个 tab 收到，
      //   而把它挂在某一页上就意味着「只有那一页开着才撤得掉」——
      //   而用户此刻多半就在别的页面（那正是"来不及撤"的时刻）。
      //   另半个入口是状态栏通知（片3c-5，那一半要动原生）。
      //
      // ⚠⚠⚠ `cached == null` 那一格**不是可选的防御**，去掉它就是**冷启动白屏**：
      //   契约是**懒加载**的 —— 全仓只有 `main_page_actions` 的一个动作会调 `load()`，
      //   启动链（`setupLocator` / `_onServicesInitialized`）**从不**读它。所以 `MainPage`
      //   第一次 build 时 `cached` 通常就是 null，而 `RemoteCommandRunner` 的注册闭包里
      //   是 `contract: getIt<FnthinkContractLoader>().cached!` ⇒ 构造即抛
      //   "Null check operator used on a null value"，首页整页起不来。
      //   （这一格是 2026-10-05 在模拟器跑集成冒烟时当场红出来的；此前 widget 测试全绿，
      //   因为那些 harness 预先把契约塞进了 loader。）
      //
      //   为什么"契约还没加载 ⇒ 不画横幅"是对的而不只是自保：**pending 只可能由执行链
      //   产生，而执行链的每一个入口都先判 `cached != null`**（收货那一格、白名单那一格）。
      //   契约不在 ⇒ 不可能有远程执行 ⇒ 这一行本来就没有内容可画。
      body: Column(
        children: [
          if (getIt<FnthinkContractLoader>().cached != null &&
              getIt.isRegistered<RemoteCommandRunner>())
            RemoteExecutionBanner(
              runner: getIt<RemoteCommandRunner>(),
              clock: DateTime.now,
            ),
          Expanded(
            // PageView：三页横向排布，左右滑动可按页切换；KeepAlive 保留每页状态
            // （离开 tab 再回来不重建、不丢滚动位置）。allowImplicitScrolling 让
            // 相邻 tab 提前构建，起滑时不卡在首帧构建上。
            child: PageView(
              controller: _pageController,
              allowImplicitScrolling: true,
              onPageChanged: _onPageChanged,
              children: [for (final page in pages) _KeepAlivePage(child: page)],
            ),
          ),
        ],
      ),
      bottomNavigationBar: GlassTabBar.bottom(
        // 背景层只做「磨砂胶囊」，不跟 selected lens 一起走 premium 的大底面：
        // premium 的 background 会在椭圆外多画一圈矩形玻璃（深色背景下就是
        // 用户看到的那层遮罩）。lens 仍用 premium，保住 demo 的折射效果。
        backgroundQuality: GlassQuality.minimal,
        selectedIndex: _currentIndex,
        onTabSelected: _selectTab,
        // demo 同款：显式铺满整行，否则 GlassTabBar 默认 ~70dp 会把三格居中、指示器偏左。
        tabWidth: (MediaQuery.sizeOf(context).width - 58) / 3,
        tabs: [
          GlassTab(
            icon: const Icon(CupertinoIcons.house),
            activeIcon: const Icon(CupertinoIcons.house_fill),
            label: l10n.tabHome,
          ),
          // 中间这一格是「通知引擎」：电量 / 温度 / 设备状态这类**设备侧触发**的告警
          // 都归它（内容骨架 = T15）。本批只换导航形状，child 暂时仍是电量页 ——
          // 顺序上先立形状，是为了让集成测试的 tab 文案只被改动一次。
          GlassTab(
            icon: const Icon(CupertinoIcons.bolt),
            activeIcon: const Icon(CupertinoIcons.bolt_fill),
            label: l10n.tabNotificationEngine,
          ),
          GlassTab(
            icon: const Icon(CupertinoIcons.ellipsis),
            activeIcon: const Icon(CupertinoIcons.ellipsis),
            label: l10n.tabMore,
          ),
        ],
      ),
    );
  }
}
