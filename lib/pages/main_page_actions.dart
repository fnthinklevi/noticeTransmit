part of 'main_page.dart';

/// 导航与配置回调域：各设置/历史/规则页面的打开与结果保存、电池规则 CRUD、
/// 权限检查与前后台服务启停。
/// R3 拆分：mixin 挂在 _MainPageState 上（同 library），行为与拆分前完全一致。
// 同 library 内有意使用 State 的 protected 成员（setState/mounted/context）
// ignore_for_file: invalid_use_of_protected_member
extension _MainPageActions on _MainPageState {
  Future<void> _onChangeLanguage(AppLanguage lang) async {
    final localeService = GetIt.instance<LocaleService>();
    await localeService.setLanguage(lang);
    // 只守卫 rebuild：后面的原生标签同步与父页回调**不该因为本页已销毁而被跳过**
    if (mounted) setState(() {});
    // 同步原生端桌面应用名（最近任务页）为当前实际语言
    AppChannels.notification.invokeMethod(
      'setLocaleLabel',
      localeService.currentLocale.languageCode,
    );
    widget.onLocaleChanged?.call(localeService.currentLocale);
  }

  // 电量/温度设置页不在这份接线里：两页都订阅各自的服务（T16 先例），
  // 从「通知引擎」tab 直接 push。此前这里为 BatteryPage 逐个包一层
  // "调服务 + 父页 setState"，而父页 rebuild 根本到不了被 push 出去的子页 ——
  // 那六层包装等于没有效果的错觉代码。
  Future<void> _checkPermissions() async {
    await _permissionService.checkAllPermissions();
    if (!mounted) return;
    setState(() {});
  }

  /// 首页下拉那一发（#182）：除了权限，还要**立刻**把三族通道各探一遍 ——
  /// 用户拉这个手势的动机就是"首页那张卡上的状态到底准不准"。
  ///
  /// ⚠ 必须 `force: true`：走 stale-only 的话，刚探过的通道一个请求都不发，
  /// 圈转完屏幕上什么都没变 ⇒ 这个手势成了装饰品。回前台那一轮（`didChangeAppLifecycleState`）
  /// 仍是 stale-only，两处不是一件事。
  Future<void> _pullToRefreshHome() async {
    await _checkPermissions();
    await probeChannelsAcrossFamilies(
      force: true,
      onUpdated: () {
        if (mounted) setState(() {});
      },
    );
    if (!mounted) return;
    setState(() {});
  }

  /// 结论落库之后的那一次重画（T114）。
  ///
  /// 为什么单列出来：健康度是**写进 `ChannelHealthStore` 的**（prefs + 内存），而首页那张卡
  /// 读的是 `collectActiveChannels()` 里那份快照 —— 探完了不重画，屏幕上就还是上一轮的结论。
  /// 表现为「打开软件后那四枚要等很久才亮」，而且**没有任何一处报错**（数据其实已经新了）。
  /// 传这个回调 = 每写回一条结论重画一次，与通道状态页、各列表页进页那一头发的是同一形状。
  void _onHealthRecorded() {
    if (mounted) setState(() {});
  }

  /// 通道健康度的**主动**节奏（#183）：立刻探一轮 + 每 [ChannelHealthStore.staleness] 再一轮。
  ///
  /// 三处细节都是刻意的：
  /// ① 周期读的是那个时效常量，不是另写一个「30 分钟」字面量 —— 周期与时效必须是同一个数，
  ///    否则「记录已过期但下一轮还没到」的空档会重新出现（#174 修的就是这类空档）；
  /// ② 每一轮仍是 stale-only：过期的才真发请求，所以一轮的工作量上界就是过期条数；
  /// ③ 冷启动与每次回前台都重起定时器（先 cancel 再起 ⇒ 反复前后台不会叠出两条轮询）；
  /// ④ **两发都带 [onUpdated]**（T114）：这一轮是"探完就完"的 `unawaited`，外面没有人等它，
  ///    不挂重画就会长出「数据新了、屏幕旧的」那一档 —— 立刻那一发与周期那一发少任何一发都不对。
  void _startHealthProbeCadence() {
    // T47：收件保留裁剪同批跑（启动 + 每次回前台各一次）。不放进收货循环每一轮：
    // prune 是一张表的删除扫描，5–60 秒一轮的频率对它毫无意义，而保留下界
    // 也不需要那个频率。失败在 service 那一格已吞（只记日志）。
    unawaited(
      FnthinkInboxService(
        contract: GetIt.instance<FnthinkContractLoader>().cached,
      ).pruneRetention().then((pruned) {
        // 扫过、且真删了东西 ⇒ 首页那个数必须重取。这一发是 `unawaited` 的，外面没人等它，
        // 不补这一发就长出「卡上写着未读 1 条、点进去一行都没有」——闸门 4.3 第一轮红的
        // 正是这个形状（未读数在 `_postInit` 里先取、裁剪在同批之后扫，两条都不等同一条）。
        if (pruned.byAge + pruned.byCap == 0) return;
        unawaited(_refreshFnthinkInboxUnread());
      }),
    );
    unawaited(probeChannelsAcrossFamilies(onUpdated: _onHealthRecorded));
    _healthProbeTimer?.cancel();
    _healthProbeTimer = Timer.periodic(
      ChannelHealthStore.staleness,
      (_) =>
          unawaited(probeChannelsAcrossFamilies(onUpdated: _onHealthRecorded)),
    );
  }

  Future<void> _getDeviceInfo() async {
    await _deviceInfoService.loadDeviceInfo();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _startForegroundService() async {
    await _permissionService.checkAllPermissions();
    if (!_permissionService.notificationListenerGranted) {
      if (mounted) _showNotificationPermissionDialog();
      setState(() {});
      return;
    }
    await _notificationService.startService();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _stopForegroundService() async {
    await _notificationService.stopService();
    if (!mounted) return;
    setState(() {});
  }

  /// 首页那颗圈在"监听开着、推送暂停"那一态下的那一下点击：**只恢复发送**。
  ///
  /// ⚠ 不重读监听状态、不 start/stop 监听：那一发改的是原生 `push_active`，
  ///   监听此刻本来就开着。成功后按服务回的那一份读数重绘，所以圈从橙变绿
  ///   说的就是"发送确实打开了"，而不是"我们点了按钮所以假设它打开了"。
  Future<void> _resumePush() async {
    await _notificationService.resumePush();
    if (!mounted) return;
    setState(() {});
  }

  void _openRuleListPage() async {
    await _pushPage<List<NotificationRule>>(
      RuleListPage(
        rules: _filterService.notificationRules,
        onSave: (rules) {
          _filterService.saveNotificationRules(rules);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  void _openPrivacyPolicyPage() {
    _pushPage(const PrivacyPolicyPage());
  }

  void _openHistoryPage({
    String direction = 'forwarded',
    String? focusMessageId,
  }) {
    _pushPage(
      HistoryPage(
        initialDirection: direction,
        // 只有从通知进来时才非空：页面读完那张表之后自动展开这一条（T83）。
        focusMessageId: focusMessageId,
        // T133 量级①：转发那本账走分页读口 —— 内存全量镜像已退役，
        // 不再传 `records:`（那是"内存列表 = DB 全量"旧决定的读法）。
        forwardedLoader:
            ({
              keyword,
              startTime,
              endTime,
              appName,
              packageName,
              deliveryFilter,
              required limit,
              required offset,
            }) {
              return _notificationService.searchRecords(
                keyword: keyword,
                startTime: startTime,
                endTime: endTime,
                appName: appName,
                packageName: packageName,
                deliveryFilter: deliveryFilter,
                limit: limit,
                offset: offset,
              );
            },
        forwardedCountLoader: () => _notificationService.getTotalCount(),
        onClear: () async {
          await _notificationService.clearRecords();
          await _refreshTotalCount();
          if (mounted) setState(() {});
        },
        onExport: () async {
          // 安全确认：导出前弹出对话框验证用户意图（UI 统一：iOS 分割线双按钮）
          final l10n = AppLocalizations.of(context);
          final confirm = await IosDialogActions.askConfirm(
            context,
            title: l10n.confirmExport,
            message: l10n.exportConfirmDesc,
            confirmText: l10n.exportBtn,
            destructive: false,
          );
          if (!confirm) {
            return {'success': false, 'message': l10n.exportCancelled};
          }
          final json = await _notificationService.buildExportJson(
            _deviceInfoService.deviceName,
            _deviceInfoService.deviceModel,
            _deviceInfoService.manufacturer,
          );
          final result = await AppChannels.notification.invokeMethod(
            'saveFile',
            {
              'fileName':
                  'notice_export_${DateTime.now().millisecondsSinceEpoch}.json',
              'content': json,
            },
          );
          if (result is Map) return Map<String, dynamic>.from(result);
          return {'success': false, 'message': l10n.exportError};
        },
        onClearToday: () async {
          final count = await _notificationService.clearToday();
          await _refreshTotalCount();
          if (mounted) setState(() {});
          return count;
        },
        onClearLastN: (int n) async {
          final count = await _notificationService.clearLastN(n);
          await _refreshTotalCount();
          if (mounted) setState(() {});
          return count;
        },
        // 历史记录「现在推送 / 重推」：只补发这一条里可再发的那几族（片4），
        // 已经成功的那些不重发 —— 收件端多出的是重复消息，不是补发。
        onPushNow: (record) async {
          await _notificationService.repushRecord(record);
          if (mounted) setState(() {});
        },
        // T154 片3：子页里「重推此通道」与底部「全部重推」走同一条落口。
        // ⚠ 可用性与「与当前启用通道取交集」都在 service
        //   （`canRepushChannelIndividually` / `repushChannels`），页面只交"哪几格"
        //   —— 它不判"哪些真的发得出去"，那会是第二个作者。
        channelRepushAvailable:
            _notificationService.canRepushChannelIndividually,
        onPushChannels: (record, channels) async {
          await _notificationService.repushChannels(record, channels);
        },
        // T208：批量标已读之后当场把首页那个数重算一遍（同一个算法），
        // 不等"退出历史页"那一下 —— 用户在页里连做两次批量时，第二次的 N 要读新的。
        onInboxChanged: _refreshFnthinkInboxUnread,
      ),
      // 返回时重取未读数：在收件档里点开读过的那几条，未读数必须跟着下来，
      // 否则首页那一格会一直举着一个已经不存在的数字（"3 条未读"点进去一条都没有）。
    ).then((_) => _refreshFnthinkInboxUnread());
  }

  /// 首页「幻念收件」那一格的去处：**同一个历史页**，但一进来就停在收件档。
  /// 不另开一页的理由与历史页把"方向"做成数据源切换同源：收件行与转发行是两张表，
  /// 分两页会让用户要记住"哪一类在哪一页"。
  void _openFnthinkInboxPage() => _openHistoryPage(direction: 'received');

  /// 点通知跳进来的那一条：**冷启动那一路**的取法（第一帧之后主动来取）。
  ///
  /// 取不到就**一次导航都不做**。这一发每次打开 App 都会跑，"没有待跳的那条"才是常态 ——
  /// 若在这里顺手打开收件列表，副表现就变成"每次启动都被送到历史页"，
  /// 那比原来的"点了没反应"更难以解释。
  Future<void> _consumeNotificationOpenTargetOnLaunch() async {
    final messageId = await FnthinkInboxDisplay().takeOpenTarget();
    if (messageId == null || !mounted) return;
    _openHistoryPage(direction: 'received', focusMessageId: messageId);
  }

  /// 点通知跳进来的那一条：**App 活着时**的那一路（原生 `onNewIntent` 之后推一发讯号过来）。
  ///
  /// 判据③：拿不到 messageId（系统重放一条没有 extra 的老通知）也要把人送到收件列表 ——
  /// 他确实点了一条通知，"打开列表"与"什么都不发生"之间的差别就是这次点击有没有被接住。
  /// 只有讯号、没有 id 的时候不许猜一条。
  Future<void> _openFnthinkMessageFromNotification() async {
    final messageId = await FnthinkInboxDisplay().takeOpenTarget();
    if (!mounted) return;
    _openHistoryPage(direction: 'received', focusMessageId: messageId);
  }

  /// 点开的那条配对链接（#176 片4）。冷启动那一发与热恢复那一发**共用这一个方法**：
  /// 取只有一个出口（原生 `FnthinkPairLink.take()` 取走即清），所以两条路不可能各弹一次。
  ///
  /// ⚠ 与上面那条通知跳转有一个**方向相反**的判据：`take()` 回 null 在这里意味着
  /// "根本没人点过链接"（这一发每次打开 App 都会跑），所以**一次导航都不做**；
  /// 而通知那一路 null 也要打开列表，因为点击确实发生过。把两条写成同一个形状，
  /// 表现就是"每次启动都被送到幻念推送页"。
  /// 非 null 但判不过 ⇒ 仍然导航过去并说一句：用户点了一条链接，"点了没反应"正是这片要修的缺陷形状。
  ///
  /// ⚠ T94：落点是**绑定页**而不是幻念推送页 —— 一条配对链接的主语就是"我和谁有关系"，
  /// 那件事搬去推送引擎那侧的独立页之后，先开渠道信息页再等用户自己点进绑定，
  /// 等于让用户点完链接还要再点一次「设备配对」才看到弹层。
  Future<void> _consumeFnthinkPairLink() async {
    final outcome = await FnthinkPairLinkReader(
      contracts: GetIt.instance<FnthinkContractLoader>(),
    ).take();
    if (outcome == null || !mounted) return;
    await _pushPage(FnthinkPeersPage(pairLink: outcome));
  }

  void _openPermissionSettingsPage() async {
    await _pushPage(
      PermissionSettingsPage(
        // T140 ㉔①：那六枚 bool（通知监听／通知权限／电池优化／短信／电话／应用列表）
        // 已删 —— 页面里一次都没读，状态由它自己经 `_permissionService` 现读。
        loadL3GrantRows: _l3GrantRows,
        manufacturer: _deviceInfoService.manufacturer,
        onRefresh: _checkPermissions,
        // T140：授权页回前台时按新授权重排一次闹钟（精确闹钟的精度只在排程那一刻读）。
        onAuthorizationChanged: () =>
            GetIt.instance<FnthinkReceiveCoordinator>()
                .rearmPresenceAfterAuthorizationChange(),
        onRequestNotificationListenerPermission:
            _permissionService.requestNotificationListenerPermission,
        // T55：通知权限给了之后**顺手**把提升/悬浮通知（POST_PROMOTED_NOTIFICATIONS，36+）
        // 一起申请。
        // ⚠ 为什么挂在这一格而不是权限页另开一行：那一档只在 36+ 存在，在 34/35 的设备上
        //   显示一个永远"已开启"的开关，比不显示更糟（用户会去点一个点不动的东西）。
        // ⚠ 为什么必须真的申请：manifest 里声明了不等于有 —— 声明而不申请，
        //   FLAG_PROMOTED_ONGOING 就是**静默无效**（上不了岛），没有任何报错可查。
        onRequestPostNotificationPermission: () async {
          await _permissionService.requestPostNotificationPermission();
          await _permissionService.requestPromotedNotificationPermission();
        },
        onRequestBatteryOptimization:
            _permissionService.requestBatteryOptimization,
        onRequestXiaomiAutoStart: _permissionService.requestXiaomiAutoStart,
        onRequestMeizuBackground: _permissionService.requestMeizuBackground,
        onRequestHuaweiLaunch: _permissionService.requestHuaweiLaunch,
        onRequestOppoBackground: _permissionService.requestOppoBackground,
        onRequestVivoBackground: _permissionService.requestVivoBackground,
        onRequestSmsPermission: _permissionService.requestSmsPermission,
        onRequestPhonePermission: _permissionService.requestPhonePermission,
        onRequestAppListPermission: _permissionService.requestAppListPermission,
      ),
    );
    await _checkPermissions();
    await _notificationService.loadServiceState();
    if (!mounted) return;
    setState(() {});
  }

  /// 契约 `capabilities.l3.settings` 那几项在这一台设备上的读数（T52 那一格）。
  ///
  /// ⚠ 这里只**取数**，不判状态、不排序：判状态的是 `collectL3GrantRows`（读法只有一处）。
  /// 拿不到读数的一律给 null —— 那显示成「读不到这台设备的状态」，
  /// **猜成 false 会把它显示成「你还没去开」**，而那两件事的修法完全不同（一个是缺口，一个是催用户）。
  Future<List<FnthinkL3GrantRow>> _l3GrantRows() async {
    final l10n = AppLocalizations.of(context);
    // ⚠ 先刷新再读：`serviceRunning` 默认 false，拿旧值出来会被显示成「还没给这台设备授权」——
    // 那是把「我们没问」说成「用户没给」，正是 T52 四态里刻意分开的那两档。
    await _notificationService.loadServiceState();
    final contract = await GetIt.instance<FnthinkContractLoader>().load();
    final settings = FnthinkSettings(contract: contract);
    return collectL3GrantRows(
      contract,
      readers: l3ReadersFrom(
        notification: _permissionService.notificationListenerGranted,
        batteryOptimization: _permissionService.batteryOptimizationIgnored,
        exactAlarm: await _permissionService.canScheduleExactAlarms(),
        // 自启动：原生只有按厂商分流的跳转，系统不提供统一读数。
        autostart: null,
        // 监听开关：原生 `isMonitoringEnabled()`（读 SharedPreferences）经 `isServiceRunning`
        // 通道出来，上面那一次 loadServiceState 就是刷新它。
        monitoring: _notificationService.serviceRunning,
        collectInbox: await settings.receiveEnabled,
        // T189：execute 型能力，没有系统授权读数；本版本支持即 true。
        notificationReply: true,
      ),
      notes: {
        'autostart': l10n.l3NoteAutostart,
        'monitoring': l10n.l3NoteLivesInFnthinkPage,
        'collect_inbox': l10n.l3NoteLivesInFnthinkPage,
      },
    );
  }

  /// 打开「通知转发设置」页（亮屏不转发 / 仅转发电话与短信 / 短信监听）
  void _openNotificationForwardingSettingsPage() async {
    await _pushPage(
      NotificationForwardingSettingsPage(smsService: _smsService),
    );
    if (!mounted) return;
    setState(() {});
  }

  void _openAppFilterPage() async {
    final result = await _pushPage<Map<String, dynamic>>(
      AppFilterPage(
        installedApps: const [],
        initialMode: _filterService.appFilterMode,
        enabledPackages: _filterService.enabledPackages.toList(),
      ),
    );
    if (result != null) {
      final mode = result['mode'] as String? ?? 'allow';
      final packages = List<String>.from(result['packages'] ?? []);
      await _filterService.saveAppFilter(mode, packages);
      if (!mounted) return;
      setState(() {});
    }
  }

  void _openKeywordsPage() async {
    final result = await _pushPage<Map<String, List<String>>>(
      KeywordsPage(
        blacklistKeywords: _filterService.blacklistKeywords,
        whitelistKeywords: _filterService.whitelistKeywords,
      ),
    );
    if (result != null) {
      final blacklist = result['blacklist'] ?? [];
      final whitelist = result['whitelist'] ?? [];
      await _filterService.saveBlacklistKeywords(blacklist);
      await _filterService.saveWhitelistKeywords(whitelist);
      if (!mounted) return;
      setState(() {});
    }
  }

  /// Webhook 通道页（T07-B）：进**列表页**，那一页自己读写 `WebhookService`。
  ///
  /// 不再传构造期快照、也不再收"整表 pop 回来再 saveChannels"的结果 —— 那份快照正是
  /// "只想改一条却把别的通道一起覆盖"的来源，而 pop 契约让设置页没法只写一条。
  Future<void> _openWebhookChannelsPage() async {
    await _pushPage(const WebhookChannelListPage());
    if (!mounted) return;
    setState(() {});
  }

  /// 「幻念推送通道」那一格（维护者 2026-10-06 定：这一格与组内的 webhook 同义 ——
  /// 点进去是通道列表，设置从列表页右上齿轮进，不在推送分组里再长第二格）。
  ///
  /// `probe`（#271）：列表页只是转交，详情页页脚那两枚（「仅探测／探测并保存」，T102）靠它 ——
  /// 依赖在 State 上建一次（`_fnthinkChannelProbe`），与 hub 那一行走的是同一份。
  Future<void> _openFnthinkChannelsPage() async {
    await _pushPage(FnthinkChannelListPage(probe: _fnthinkChannelProbe));
    if (!mounted) return;
    // 那一页可以新建／删除／启停，回来要把「更多页那一行的条数」重取（T103）——
    // 用户是从这一行进来的，退回去时它还说着旧的数就是撒谎。
    await _refreshFnthinkChannels();
    setState(() {});
  }

  /// 「更新服务器」那一格（T95）：走哪一台是个**决定**，所以给它自己一页，
  /// 不塞进「检查更新」那个动作里（一次检查不该顺带替用户改偏好）。
  Future<void> _openUpdateServerPage() async {
    await _pushPage(const UpdateServerPage());
  }

  /// 打开自建应用通道设置页
  Future<void> _openAppChannelsSettingsPage() async {
    await _pushPage(const AppChannelListPage());
    if (!mounted) return;
    setState(() {});
  }

  /// 温度规则页：页面自己订阅 `TemperatureService` 取最新列表，
  /// 所以这里**不再传快照、也不再回调 setState** —— 那些回调从来没能刷新这个路由
  /// （T16 的病灶就是把 push 那一刻的 List 引用传进去，服务换新列表后页面还看着旧列表）。
  Future<void> _openEmailSettingsPage() async {
    final l10n = AppLocalizations.of(context);
    final emailService = GetIt.instance<EmailService>();
    final channels = await emailService.loadChannels();
    final result = await _pushPage<List<Map<String, dynamic>>>(
      EmailSettingsPage(
        emailChannels: channels
            .map((c) => c.toMap(includePassword: true))
            .toList(),
      ),
    );
    if (result != null) {
      final updatedChannels = result
          .map((m) => EmailChannel.fromMap(m))
          .toList();
      await emailService.saveChannels(updatedChannels);
      if (!mounted) return;
      setState(() {});
      _showInfo(l10n.emailConfigSaved);
    }
  }

  /// 升级后的一次性「主备通道」引导（维护者 1.5.76 反馈 #2 的第二半）。
  ///
  /// 判据全在 [ChannelRoleGuide]（纯函数，可脱离界面逐分支测）；这里只负责"弹一次 + 记一次"。
  /// 记的是**应用版本号**而不是布尔：每个新版本还能再提醒一次，而不是这辈子只提醒一次。
  /// ⚠ 版本号取的是 `AppUpdateManager.currentVersion`，原生读数没回来之前是编译期回退值 ——
  ///   两者不一致时最多多提醒一次（不会漏），所以这里不为它加等待。
  /// 「去设置」直接复用首页那条入口（[_openChannelStatusPage]），不另开一条导航路径。
  Future<void> _maybeShowRoleGuide() async {
    final prefs = await SharedPreferences.getInstance();
    final version = AppUpdateManager.instance.currentVersion;
    final decision = ChannelRoleGuide.decide(
      seenVersion: prefs.getString(ChannelRoleGuide.seenVersionKey),
      currentVersion: version,
      channels: collectActiveChannels(),
    );
    if (!decision.prompt || !mounted) return;

    final l10n = AppLocalizations.of(context);
    final go = await IosDialogActions.askConfirm(
      context,
      title: l10n.roleGuideTitle,
      message: l10n.roleGuideBody(decision.count),
      confirmText: l10n.roleGuideAction,
      cancelText: l10n.roleGuideLater,
      destructive: false,
    );
    // 点「以后再说」也算提示过 —— 它的字面意思就是"以后不要再弹"。
    await prefs.setString(ChannelRoleGuide.seenVersionKey, version);
    if (go) await _openChannelStatusPage();
  }

  /// 每次升级后首启弹一次「这次更新带来了什么」（T203；维护者 2026-12-06：
  /// 不再只认大版本，patch 与 build 级升级后的第一次打开也显示）。
  ///
  /// 判据全在 `pickWhatsNewChangelog`（纯函数，能脱离界面逐分支测）：没有待读日志（侧载／
  /// 没走过那次确认安装）、装上的并不是落盘那一版、这一版已经弹过 —— 三种都**什么都不弹**，
  /// 不许弹空壳。正文那半份排版与「发现新版本」弹层同源（[UpdateChangelogBlock]），
  /// 语言裁决也同源（`pickUpdateChangelog`），这里不新写一份。
  /// 「以后再看」不另开入口：既有「检查更新」那一格本来就显示这一版的日志
  /// （在首页顶栏加第三枚入口是 T43 被否过的那种形状）。
  Future<void> _maybeShowWhatsNew() async {
    final manager = AppUpdateManager.instance;
    final text = await manager.readWhatsNewChangelog(
      locale: Localizations.localeOf(context),
    );
    if (text == null || !mounted) return;

    final l10n = AppLocalizations.of(context);
    await IosDialogActions.showExplainer(
      context,
      title: l10n.whatsNewTitle,
      body: UpdateChangelogBlock(changelog: text),
    );
    // 连"点外面关掉"也记成弹过：这一格的意思是一次性，不是"没读完就得再来一遍"。
    await manager.markWhatsNewShown(manager.currentIdentity);
  }

  /// 「更多 → 更新内容」那一行点下去的那一枚（维护者 2026-12-11：与「关于」条一样弹窗）。
  ///
  /// 正文与首启那一枚**同源**（[AppUpdateManager.readWhatsNewEntry] 走同一个纯函数、读同一份落盘），
  /// 排版也同源（[UpdateChangelogBlock]）—— 不在这里另写一份摘要或折叠。
  /// 本机没有这一版的记录（侧载安装 / 没走过应用内升级）时弹一句说明，**不弹空壳**。
  /// ⚠ 这里的读取不看「弹过没有」：首启那一枚是一次性的，这一行是随时可看的入口。
  Future<void> _showWhatsNewEntry() async {
    final manager = AppUpdateManager.instance;
    final text = await manager.readWhatsNewEntry(
      locale: Localizations.localeOf(context),
    );
    if (!mounted) return;

    final l10n = AppLocalizations.of(context);
    await IosDialogActions.showExplainer(
      context,
      title: l10n.whatsNewTitle,
      body: text == null
          ? Text(l10n.whatsNewEntryEmpty)
          : UpdateChangelogBlock(changelog: text),
    );
  }

  /// 通道状态页（T10）：从首页「当前推送通道」那张卡点进来。
  /// 点某一行按族进对应配置页 —— 直接复用上面那几个开页方法：
  /// webhook / email 都是"先把数据取进来、退出时把结果存回去"的形态，
  /// 在状态页里再写一份加载与回存逻辑就会和这里漂移。
  ///
  /// ⚠ 第四族（幻念，T104 片③）必须**单独一条 case**：漏在它上面那个 `default` 里，
  ///   表现是点幻念那一行开的是「自建应用通道」那页 —— 不崩、不报错，只是把人带到别的地方。
  Future<void> _openChannelStatusPage() async {
    await _pushPage(
      ChannelStatusPage(
        onOpenChannel: (family) async {
          switch (family) {
            case 'webhook':
              await _openWebhookChannelsPage();
            case 'email':
              await _openEmailSettingsPage();
            case 'fnthink':
              await _openFnthinkChannelsPage();
            default:
              await _openAppChannelsSettingsPage();
          }
        },
      ),
    );
    if (!mounted) return;
    setState(() {});
  }
}
