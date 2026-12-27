// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => '通知推送助手';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '确定';

  @override
  String get save => '保存';

  @override
  String get delete => '删除';

  @override
  String get edit => '编辑';

  @override
  String get duplicate => '复制';

  @override
  String copyOfName(String name) {
    return '$name 副本';
  }

  @override
  String get add => '添加';

  @override
  String get test => '测试';

  @override
  String get send => '发送';

  @override
  String get close => '关闭';

  @override
  String get ok => '好的';

  @override
  String get goSettings => '前往设置';

  @override
  String get unknown => '未知';

  @override
  String get notSet => '未设置';

  @override
  String get enabled => '已开启';

  @override
  String get disabled => '未开启';

  @override
  String get tabHome => '首页';

  @override
  String get tabNotificationEngine => '通知引擎';

  @override
  String get tabMore => '更多';

  @override
  String get notificationEngineTitle => '通知引擎';

  @override
  String get notificationEngineShort =>
      '电量、温度等设备自身状态达到条件时提醒；是否转发在「更多 → 筛选与规则」中配置。';

  @override
  String get notificationEngineScopeTitle => '本页的职责范围';

  @override
  String get notificationEngineDesc =>
      '设备自身状态达到条件时提醒：电量、温度。已到达的通知是否转发，在「更多 → 筛选与规则」中配置。';

  @override
  String get engineBatteryEntry => '电量告警';

  @override
  String get engineTemperatureEntry => '温度告警';

  @override
  String get serviceRunning => '通知监听服务正在运行，点击可停止服务';

  @override
  String get serviceStopped => '通知监听服务未启动，点击可启动服务';

  @override
  String get serviceStoppedCallSmsOnly => '通知转发已停止，仅转发电话与短信';

  @override
  String get callSmsForwarding => '仅转发电话与短信';

  @override
  String get callSmsForwardingDesc => '通知监听关闭时仍转发来电与短信';

  @override
  String get unlockedScreenNoForward => '亮屏时不转发通知';

  @override
  String get unlockedScreenNoForwardDesc =>
      '仅在解锁并亮屏时跳过普通通知转发；锁屏亮屏不算亮屏，来电与短信不受影响';

  @override
  String get notificationForwardingSettings => '通知转发设置';

  @override
  String get notificationForwardingSettingsDesc => '管理亮屏不转发、仅转发电话与短信及短信监听';

  @override
  String get forwardScopeSection => '转发范围';

  @override
  String get phoneSmsSection => '电话与短信';

  @override
  String get smsRecognitionSection => '短信识别';

  @override
  String get callSmsOnlyShort => '仅电话短信';

  @override
  String get pushPausedShort => '已暂停';

  @override
  String get servicePausedWhileListening => '当前仍读取设备通知，但推送已暂停；点击可恢复推送';

  @override
  String get running => '运行中';

  @override
  String get stopped => '已停止';

  @override
  String get listenerRevokedShort => '未授权';

  @override
  String get serviceListenerRevoked => '未授予通知读取权限，通知监听已暂停；点击可重新授权';

  @override
  String get currentChannels => '当前推送通道';

  @override
  String homeOnlyPrimaryShown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条',
      one: '1 条',
    );
    return '仅显示主通道，另有 $_temp0在「通道状态」里';
  }

  @override
  String homeNoPrimaryChannel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条',
      one: '1 条',
    );
    return '未设主通道（另有 $_temp0启用，见「通道状态」）';
  }

  @override
  String get noChannels => '未配置推送通道';

  @override
  String get lockscreenDiagTitle => '锁屏后推送失败？';

  @override
  String get lockscreenDiagExemptOk => '电池优化白名单：已豁免（深睡下网络可用）';

  @override
  String get lockscreenDiagExemptMissing => '电池优化白名单：未豁免';

  @override
  String get lockscreenDiagGoSettings => '去设置';

  @override
  String lockscreenDiagFailCount(int n) {
    return '近 24 小时推送失败：$n 次';
  }

  @override
  String lockscreenDiagFailCountWithTime(
    int n,
    String month,
    String day,
    String hour,
    String minute,
  ) {
    return '近 24 小时推送失败：$n 次（最近一次 $month-$day $hour:$minute）';
  }

  @override
  String get lockscreenDiagFailNone => '近 24 小时推送失败：无';

  @override
  String get lockscreenDiagExplain =>
      '灭屏静置且未充电时，Android 会进入 Doze 深睡并暂停应用网络（官方文档原文：Suspends network access）；已加入电池优化白名单的应用在深睡下可继续使用网络并持有唤醒锁。锁屏期间失败的推送已自动转入重试队列，解锁或联网后会自动补发。';

  @override
  String get statusOk => '状态正常';

  @override
  String get statusError => '状态异常';

  @override
  String get statusUnknown => '状态未知';

  @override
  String get channelStatusTitle => '通道状态';

  @override
  String get channelStatusShort => '此处列出所有已启用通道，以及各通道最近一次探测的结果与地址。';

  @override
  String get channelStatusGuide =>
      '此处列出所有已启用通道，以及各通道最近一次探测的结果与地址。点击任意条目可直接进入其配置页。';

  @override
  String get channelStatusNeverProbed => '从未探测';

  @override
  String channelFailureLastLine(String ago, String kind, int count) {
    return '最近一次失败：$ago · $kind · 连续 $count 次';
  }

  @override
  String get channelFailureKindNetwork => '网络没连上';

  @override
  String get channelFailureKindHttpClient => '请求被对端拒绝';

  @override
  String get channelFailureKindHttpServer => '对端服务器出错';

  @override
  String get channelFailureKindRateLimited => '平台限流';

  @override
  String get channelFailureKindBusiness => '平台业务拒绝';

  @override
  String get channelFailureKindInterrupted => '本机中断';

  @override
  String get channelFailureKindUnknown => '没对上号';

  @override
  String get channelFailureHelpTitle => '如何解读最近一次失败';

  @override
  String get channelFailureHelpBody =>
      '此行仅为取证记录，不代表当前判定：即使通道后来恢复，该记录仍会保留。\n\n网络未连通 —— 请求未到达对端（断网、DNS 解析失败或连接超时）。\n服务器返回错误 —— 对端返回 4xx 或 5xx，具体状态码见送达记录。\n平台限流 —— 对端要求降低发送频率（429），系统将自动等待后重试。\n平台业务拒绝 —— HTTP 连接正常，但平台判定内容不合规（errcode 非 0），重试无效。\n本机中断 —— 消息尚未发出即被本机终止（推送已暂停或引擎未运行）。\n无法归类 —— 存在 HTTP 状态码，但为 2xx 或 3xx，且无业务拒绝迹象；系统不作推测。\n\n连续 N 次 —— 截至本次失败，向前连续失败的条数；中间出现一次成功即重新计数。';

  @override
  String get channelSelfCheck => '全链路自检';

  @override
  String get channelSelfCheckConfirmTitle => '向所有已启用通道发送测试消息？';

  @override
  String get channelSelfCheckConfirmBody =>
      '将对每条已启用通道实际发送一条最小测试消息；幻念设备/端点通道仅执行非侵入探针，不投递、不占用额度。自检不写入推送历史，也不改变主备状态。';

  @override
  String get channelSelfCheckRunning => '自检中…';

  @override
  String get channelSelfCheckResultTitle => '全链路自检结果';

  @override
  String get channelSelfCheckOk => '通过';

  @override
  String get channelSelfCheckFailed => '未通过';

  @override
  String channelSelfCheckLine(String family, String channel, String state) {
    return '$family · $channel — $state';
  }

  @override
  String channelSelfCheckLineWithMessage(
    String family,
    String channel,
    String state,
    String message,
  ) {
    return '$family · $channel — $state（$message）';
  }

  @override
  String channelSelfCheckNoChannelLine(String family) {
    return '$family — 此通道族无已启用通道';
  }

  @override
  String get mainBackupSettings => '主备设置';

  @override
  String get mainBackupHint => '主通道全量推送；仅当所有主通道都不可用时，才推给备用通道。同一通知不会被主备各推一次。';

  @override
  String get mainBackupRecommend => '主通道建议不超过 5 条；超出后仍可保存，但通道数量越多，并发发送与失败判定越慢。';

  @override
  String get rolePrimary => '主';

  @override
  String get roleBackup => '备';

  @override
  String get roleNone => '不参与';

  @override
  String get mainBackupExcluded => '标记为「不参与」的通道保留配置但不推送，可随时重新启用。';

  @override
  String get roleUnset => '未设置';

  @override
  String get mainBackupUnsetNotice =>
      '「未设置」是新增通道的初始状态：不会随主通道重复推送，仅在未设置任何主通道时使用。将常用通道设为「主」更为准确。';

  @override
  String get roleGuideTitle => '是否区分主备通道';

  @override
  String roleGuideBody(Object n) {
    return '有 $n 条通道需确认主备角色。若全部标为「主」，同一条通知将重复推送 $n 次；将不常用的通道改为「备」后，仅在所有主通道均不可用时才由其接手。';
  }

  @override
  String get roleGuideAction => '前往设置';

  @override
  String get roleGuideLater => '稍后再说';

  @override
  String get mainBackupChannelGone => '该通道已不存在，本次设置未保存。';

  @override
  String backupModeBanner(int n) {
    return '当前正通过备用通道推送：主通道连续不可用时会自动降级，连续 $n 次探测成功后自动恢复主通道；也可随时手动切回。';
  }

  @override
  String get backupModeSwitchBack => '切回主通道';

  @override
  String backupModeReturnedAuto(String ago, int n) {
    return '已于 $ago 自动回到主通道（连续 $n 次探测成功）。';
  }

  @override
  String backupModeReturnedManual(String ago) {
    return '已于 $ago 切回主通道。';
  }

  @override
  String get backupAutoSwitchLabel => '主通道不可用时自动切到备用通道';

  @override
  String get backupAutoSwitchOffNote =>
      '关闭后仅发送主通道：即使判定主通道不可用仍会发送，失败自动重试，不会切换至备用通道。';

  @override
  String get permSettings => '权限设置';

  @override
  String get permSettingsDesc => '配置通知、电池、后台运行等权限';

  @override
  String get pushHistory => '历史记录';

  @override
  String recordCount(int n) {
    return '共 $n 条记录';
  }

  @override
  String get appearance => '外观设置';

  @override
  String get pushChannels => '推送通道';

  @override
  String get filterRules => '过滤与转发';

  @override
  String get webhookChannel => 'Webhook 推送通道';

  @override
  String get channelNotConfigured => '未配置';

  @override
  String channelConfigured(int n, int m) {
    return '已配置 $n 个 · 启用 $m 个';
  }

  @override
  String get emailChannel => '邮件转发通道';

  @override
  String get appFilter => '应用筛选';

  @override
  String appFilterBlocked(int n) {
    return '已屏蔽 $n 个应用';
  }

  @override
  String appFilterSelected(int n) {
    return '已选择 $n 个应用';
  }

  @override
  String get appFilterAll => '全部应用均推送';

  @override
  String get keywordFilter => '关键词过滤';

  @override
  String keywordWhitelistBlacklist(int n, int m) {
    return '白名单 $n 条 · 黑名单 $m 条';
  }

  @override
  String get ruleEngine => '规则约束';

  @override
  String ruleCount(int n) {
    return '$n 条规则';
  }

  @override
  String get ruleEmpty => '点击以添加规则';

  @override
  String get device => '设备';

  @override
  String get deviceName => '设备名称';

  @override
  String get widgetGuide => '推送开关';

  @override
  String get widgetGuideDesc => '在桌面一键开启或暂停推送服务';

  @override
  String get widgetGuideIntro => '将「推送开关」小部件添加到桌面后，无需打开应用即可一键开启或暂停推送。';

  @override
  String get widgetGuideStep1 => '1. 长按桌面空白处';

  @override
  String get widgetGuideStep2 => '2. 点击「小部件 / 插件 / Widgets」';

  @override
  String get widgetGuideStep3 => '3. 找到「通知推送助手」，将「推送开关」拖动至桌面';

  @override
  String get widgetGuideBrand => '各品牌添加路径';

  @override
  String get widgetBrandXiaomi => '小米 / 红米：桌面长按 → 添加小部件 → 通知推送助手';

  @override
  String get widgetBrandHuawei => '华为 / 荣耀：双指捏合或长按桌面 → 服务卡片 / 小部件 → 通知推送助手';

  @override
  String get widgetBrandOppo => 'OPPO / realme / 一加：桌面长按 → 添加插件 → 通知推送助手';

  @override
  String get widgetBrandVivo => 'vivo / iQOO：桌面长按 → 原子组件 / 小部件 → 通知推送助手';

  @override
  String get widgetBrandSamsung => '三星：桌面长按 → 小组件 → 通知推送助手';

  @override
  String get widgetBrandOthers =>
      '其他品牌（原生 / 谷歌 Pixel / 摩托罗拉 / 索尼等）：桌面长按 → Widgets / 小部件 → 通知推送助手';

  @override
  String get widgetTipsTitle => '使用提示';

  @override
  String get widgetTip1 => '点击小部件即可切换推送状态（推送中 ⇄ 已暂停）';

  @override
  String get widgetTip2 => '暂停后监听仍持续，仅停止发送推送消息';

  @override
  String get widgetTip3 => '部分品牌需允许应用自启动，小部件状态才能实时刷新';

  @override
  String get widgetTip4 => '若桌面找不到小部件，请先打开一次应用或重启桌面启动器';

  @override
  String get widgetPinTitle => '一键添加（推荐）';

  @override
  String get widgetPinDesc => '点击下方按钮，在系统弹窗中确认后即可将 2×2 推送开关小部件添加到桌面，无需手动拖拽。';

  @override
  String get widgetPinAction => '一键添加 2×2 小部件';

  @override
  String get widgetPinWideAction => '添加 4×2 横条小部件';

  @override
  String get widgetPinSuccess => '已发起添加请求，请在桌面上放置小部件';

  @override
  String get widgetPinUnsupported => '当前桌面不支持一键添加，请长按桌面空白处手动添加';

  @override
  String get widgetPinLowApi => '一键添加需要 Android 8.0 及以上，请长按桌面空白处手动添加';

  @override
  String get widgetPin2x2 => '2×2 圆形开关：标题 + 状态圆 + 点击提示';

  @override
  String get widgetPin4x2 => '4×2 横条：标题 + 状态圆 + 当日已推送数量';

  @override
  String get pushStats => '推送统计';

  @override
  String get pushStatsDesc => '查看推送数据统计';

  @override
  String get aboutUpdate => '关于与更新';

  @override
  String get checkUpdate => '检查更新';

  @override
  String get checking => '正在检查...';

  @override
  String get clickToCheck => '点击以检查新版本';

  @override
  String get privacyPolicyTitle => '隐私政策';

  @override
  String get privacyPolicyDesc => '数据采集与隐私保护说明';

  @override
  String get onlineFeedback => '在线反馈';

  @override
  String get onlineFeedbackDesc => '打开飞书表单，提交问题或建议';

  @override
  String get feedbackLoadFailed => '反馈页加载失败，请检查网络后重试';

  @override
  String get feedbackWebViewUnavailable => '当前设备无法加载网页，请稍后重试';

  @override
  String get crashReport => '崩溃上报';

  @override
  String get crashReportDesc => '默认关闭；开启后崩溃日志将上传至腾讯 Bugly 用于问题分析';

  @override
  String get crashReportOffHint => '已关闭，下次启动后完全生效';

  @override
  String get aboutTitle => '关于';

  @override
  String get aboutDesc => '版本信息与作者介绍';

  @override
  String get followSystem => '跟随系统';

  @override
  String get lightMode => '浅色模式';

  @override
  String get darkMode => '深色模式';

  @override
  String get language => '语言';

  @override
  String get langDefault => '默认';

  @override
  String get langChinese => '中文';

  @override
  String get langEnglish => 'English';

  @override
  String get switchLangTitle => '切换语言';

  @override
  String switchLangMsg(String lang) {
    return '检测到系统语言已变为 $lang，是否同步切换应用语言？';
  }

  @override
  String get switchBtn => '切换';

  @override
  String get notNow => '暂不';

  @override
  String get privacyTitle => '隐私政策';

  @override
  String get privacyWelcome => '欢迎使用通知推送助手！';

  @override
  String get privacyBody =>
      '欢迎使用通知推送助手。在开始前，请确认您了解以下要点：\n\n• 通知内容在设备本地完成规则匹配与过滤，仅按您的配置转发到您指定的 Webhook、邮件地址或幻念设备；旁路唤醒（默认关闭）仅在本机比对通知来源应用与关键词，不转发该通知、不写入消息历史\n• 幻念推送及已配对设备间的远程控制消息会经您选定的服务器中转送达对端；不使用幻念推送且未开启网页只读收信归档时，通知内容始终不出本机\n• 远程控制（幻念配对设备之间）：L1 基础状态查询（电量、电池温度、信号、网络、设备信息、存储与内存）配对即有；L2 应用动作与 L3 系统设置默认关闭、逐项授权，L3 每次执行前需本机确认；通话记录、位置、相机、通讯录、短信、最近通知原文等仅在逐项开启并授权后，由已配对设备经中转链路读取，回传内容与回执保存在双方消息历史中\n• 推送历史记录使用 AES-256 加密存储在本地数据库\n• 通道配置（Webhook/邮件）使用 AndroidKeyStore 加密存储\n• 崩溃上报（腾讯 Bugly）默认关闭，仅在你于设置中主动开启后收集必要的崩溃日志用于修复应用问题，不采集个人身份信息\n• 拍照回传（默认关闭）：在你于本机打开「拍照」并授权相机后，已配对的设备可让这台拍一张；照片文件保存在本机，图像随回传消息经你选定的服务器中转发给对端，并保存在双方的消息历史里\n• 可选账号（默认不启用，不影响通知转发、幻念推送与远程控制）：仅在主动注册 / 登录并绑定设备后，用户名、邮箱、密码哈希、会话 Cookie 与设备绑定 / 状态快照保存在所选站点；开启「网页只读收信」后通知标题 / 正文 / 应用 / 包名 / 时间会加密上传至该站点账号库（AES-256-GCM，服务端可解密，非端到端加密），默认保留 7 天、每账号最多 200 条；可在个人中心导出数据或自助注销；头像属于可选功能，默认使用本地生成的首字母头像，不上传任何数据，只有主动选择图片更换头像时才先在设备本地压缩（不超过 256×256、64KB）再上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存于所选站点账号数据库（非端到端加密），用于该站点多端展示，不同站点不互通，更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时按对应规则删除服务端图片与本机缓存，导出包含头像；卸载应用不会注销账号';

  @override
  String get privacyGateLinkAfter => '（同意前即可查看全文）。点击\"同意\"即表示您已阅读并同意该内容。';

  @override
  String get privacyPolicyLink => '《隐私政策》';

  @override
  String get privacyGateLinkBefore => '请阅读 ';

  @override
  String get disagree => '不同意';

  @override
  String get agree => '同意';

  @override
  String get privacyWarnTitle => '注意';

  @override
  String get privacyWarnBody =>
      '您需要同意隐私政策才能使用本软件。\n\n不同意将无法继续使用，软件将会退出。\n\n确定要退出吗？';

  @override
  String get returnAgree => '返回同意';

  @override
  String get confirmExit => '确定退出';

  @override
  String get latestVersion => '当前已是最新版本';

  @override
  String get fileSize => '文件大小：';

  @override
  String get updateNow => '立即更新';

  @override
  String get ignore => '忽略';

  @override
  String get update => '更新';

  @override
  String get enable => '启用';

  @override
  String get confirmExport => '确认导出';

  @override
  String get exportBtn => '确定导出';

  @override
  String get exportCancelled => '已取消';

  @override
  String get exportError => '导出异常';

  @override
  String historyTitle(int n) {
    return '历史记录 ($n)';
  }

  @override
  String get historyGroupMerge => '聚合推送';

  @override
  String get historyGroupDelay => '延迟推送';

  @override
  String get historyGroupBadge => '组';

  @override
  String get historyGroupMembersTitle => '这一组的成员';

  @override
  String get historyGroupMembersEmpty => '这一组没有可显示记录';

  @override
  String get historyGroupMembersNote => '组本身不是一条记录，不能整组重推；要重发请点开成员那条。';

  @override
  String historyGroupTally(int n, int failed) {
    return '扇出 $n · 失败 $failed';
  }

  @override
  String get exportJson => '导出 JSON';

  @override
  String get clearRecords => '清除记录';

  @override
  String get clearToday => '清除今日';

  @override
  String get clearLast10 => '清除最近 10 条';

  @override
  String get clearLast50 => '清除最近 50 条';

  @override
  String get clearAll => '清除全部';

  @override
  String get confirmClear => '确认清除';

  @override
  String clearConfirmMsg(int n) {
    return '确定要清空全部 $n 条记录吗？';
  }

  @override
  String clearedN(int n) {
    return '已清除 $n 条记录';
  }

  @override
  String get searchHint => '搜索标题/内容/应用';

  @override
  String searchResultCount(int n) {
    return '搜索结果 ($n)';
  }

  @override
  String get clearSearchFilter => '清除筛选';

  @override
  String get filterTitle => '筛选条件';

  @override
  String get filterTimeAll => '全部时间';

  @override
  String get filterToday => '今天';

  @override
  String get filterYesterday => '昨天';

  @override
  String get filterLast7Days => '最近 7 天';

  @override
  String get filterLast30Days => '最近 30 天';

  @override
  String get filterCustomRange => '自定义';

  @override
  String get filterDateRange => '日期范围';

  @override
  String get filterAppName => '应用名（含则筛选）';

  @override
  String get filterPackageName => '包名（含则筛选）';

  @override
  String get filterDeliveryStatus => '送达状态';

  @override
  String get deliveryAll => '全部';

  @override
  String get deliveryDeliveredOnly => '已送达';

  @override
  String get deliveryNotDeliveredOnly => '没发出去的';

  @override
  String get filterApply => '应用筛选';

  @override
  String get filterReset => '重置';

  @override
  String get loadMoreHint => '上拉加载更多';

  @override
  String get noRecords => '暂无推送记录';

  @override
  String get noMatchRecords => '无匹配记录';

  @override
  String get notificationDetail => '通知详情';

  @override
  String get detailInfo => '详细信息';

  @override
  String get noTitle => '（无标题）';

  @override
  String get emailSettingsTitle => '邮件转发通道';

  @override
  String get noEmailChannels => '暂无邮件通道';

  @override
  String get clickToAdd => '点击下方按钮以添加通道';

  @override
  String get addEmailChannel => '添加邮件通道';

  @override
  String get editEmailChannel => '编辑邮件通道';

  @override
  String get testAndSave => '测试并保存';

  @override
  String get testOnly => '仅测试';

  @override
  String get turnOn => '开启';

  @override
  String get turnOff => '停用';

  @override
  String get fieldRequired => '必填';

  @override
  String fillRequiredFieldsNamed(String fields) {
    return '保存失败：请填写以下字段：$fields';
  }

  @override
  String get channelName => '通道名称';

  @override
  String get confirmDelete => '确认删除';

  @override
  String deleteChannelConfirm(String name) {
    return '确定删除通道「$name」吗？其凭据与健康记录将一并清除；已推送的历史记录不受影响。';
  }

  @override
  String deleteKeywordConfirm(String keyword) {
    return '确定删除关键词「$keyword」吗？删除后将不再参与过滤。';
  }

  @override
  String get autoSavePath => '自动保存路径';

  @override
  String get autoSavePathDesc => '每日自动归档推送历史 JSON 的保存位置';

  @override
  String get archivePathDefault => '默认（应用专属目录）';

  @override
  String get chooseFolder => '选择自定义文件夹';

  @override
  String get resetToDefault => '恢复默认路径';

  @override
  String get archivePathUpdated => '自动保存路径已更新';

  @override
  String get archivePathReset => '已恢复默认保存路径';

  @override
  String get testPassed => '✅ 验证通过';

  @override
  String get testFailed => '❌ 验证失败';

  @override
  String get testPassedSaved => '测试通过，配置已保存';

  @override
  String verifyFailed(String msg) {
    return '验证失败：$msg';
  }

  @override
  String get testing => '正在测试…';

  @override
  String get channelNameHint => '例如：QQ 邮箱';

  @override
  String get smtpHost => 'SMTP 服务器';

  @override
  String get smtpPort => '端口号';

  @override
  String get smtpAccount => 'SMTP 账号';

  @override
  String get smtpPassword => '密码/授权码';

  @override
  String get fromEmail => '发件人';

  @override
  String get toEmail => '收件人';

  @override
  String get useSSL => 'SSL 加密';

  @override
  String get subjectTemplate => '主题模板（可选）';

  @override
  String get bodyTemplate => '正文模板（可选）';

  @override
  String get presetDefault => '默认';

  @override
  String get presetSimple => '简洁';

  @override
  String get presetDetailed => '详细';

  @override
  String get presetTime => '时间';

  @override
  String get presetCode => '验证码';

  @override
  String get presetDevice => '设备';

  @override
  String get presetStandard => '标准';

  @override
  String get presetComplete => '完整';

  @override
  String get presetMinimal => '极简';

  @override
  String availableVars(String vars) {
    return '可用变量：$vars';
  }

  @override
  String get webhookSettingsTitle => 'Webhook 推送通道';

  @override
  String get webhookUrlRequired => '请先输入 Webhook 地址';

  @override
  String get webhookChannelNewTitle => '新增 Webhook 通道';

  @override
  String get noWebhookChannels => '暂无 Webhook 通道';

  @override
  String get channelUntitled => '未命名通道';

  @override
  String get saveFailedPrefix => '保存失败：';

  @override
  String get webhookErrUrlRequired => '保存失败：Webhook 地址不能为空';

  @override
  String get webhookErrUrlInvalid => '保存失败：Webhook 地址必须以 http(s):// 开头';

  @override
  String get webhookCleartextWarning =>
      '明文 HTTP 会被系统拒绝：本应用禁止明文传输，这条通道的推送与探测都会失败。请改用 https:// 地址。';

  @override
  String get webhookErrSecretRequired =>
      '保存失败：该平台必需的凭据（签名密钥或 Token）不能为空，缺失将被服务端直接拒收';

  @override
  String get addChannel => '添加通道';

  @override
  String get webhookDesc1 => '支持同时配置多个 Webhook 通道，每个通道均可独立开关';

  @override
  String get webhookDesc2 => '自动识别企业微信、钉钉、飞书等平台格式';

  @override
  String get webhookDesc3 => '新增通道默认启用';

  @override
  String get webhookChannelNameHint => '可选，例如 企业微信·通知';

  @override
  String get webhookUrlLabel => 'Webhook 地址';

  @override
  String get webhookUrlPlaceholder => 'https://example.com/webhook';

  @override
  String get webhookSecretLabel => '签名密钥（可选）';

  @override
  String get webhookSigned => '已签名';

  @override
  String get webhookTemplateLabel => '推送模板（可选）';

  @override
  String get webhookFormatLabel => '消息格式';

  @override
  String get webhookHttpMethodLabel => '请求方法';

  @override
  String get webhookHeadersLabel => '自定义请求头（可选）';

  @override
  String get webhookHeadersHint => '每行一个，格式为 Name: Value，例如 X-Api-Key: xxx';

  @override
  String get feishuMarkdownDowngradeHint =>
      '飞书自定义机器人不支持 markdown，将降级为纯文本发送（markdown 符号将原样显示）。建议使用 text 格式。';

  @override
  String get webhookTemplateHint => '留空时使用预置模板；支持的变量：';

  @override
  String get platformWechat => 'WeCom';

  @override
  String get platformDingtalk => 'DingTalk';

  @override
  String get platformFeishu => 'Feishu';

  @override
  String get platformSlack => 'Slack';

  @override
  String get platformDiscord => 'Discord';

  @override
  String get platformGeneric => '通用 JSON';

  @override
  String get platformWechatDesc => '文本格式推送';

  @override
  String get platformFnthinkDesc => '自家幻念端点：URL 带端点口令，POST JSON，2xx 即受理';

  @override
  String get platformGenericDesc => '自定义 JSON 格式';

  @override
  String get channelTypeLabel => '渠道类型';

  @override
  String get channelTypeAuto => '自动识别';

  @override
  String channelTypeAutoWith(String type) {
    return '自动识别（$type）';
  }

  @override
  String get selectChannelType => '选择推送渠道';

  @override
  String get channelTypeWechat => '企业微信群机器人';

  @override
  String get channelTypeDingtalk => '钉钉群机器人';

  @override
  String get channelTypeFeishu => '飞书群机器人';

  @override
  String get channelTypeTelegram => 'Telegram';

  @override
  String get channelTypeBark => 'Bark';

  @override
  String get channelTypeServerChan => 'Server酱';

  @override
  String get channelTypePushPlus => 'PushPlus';

  @override
  String get channelTypeGeneric => '通用 Webhook';

  @override
  String get signingHintWechat => '企业微信群机器人开启「签名校验」后生成的密钥';

  @override
  String get signingHintDingtalk => '钉钉机器人开启「加签」后生成的密钥（SEC 开头）';

  @override
  String get signingHintFeishu => '飞书自定义机器人开启「签名校验」后的密钥';

  @override
  String get signingHintTelegram => 'Telegram 使用 Bot Token 鉴权，无需签名密钥';

  @override
  String get signingHintBark => 'Bark 使用设备 Key 鉴权，无需签名密钥';

  @override
  String get signingHintServerChan => 'Server酱 使用 SendKey 鉴权，无需签名密钥';

  @override
  String get signingHintPushPlus => 'PushPlus 使用 Token 鉴权，无需签名密钥';

  @override
  String get signingHintGeneric => '自建服务端校验签名用的密钥（通过 X-Signature 头传递）';

  @override
  String get msgFormatDefault => '默认格式';

  @override
  String get msgFormatText => '纯文本';

  @override
  String get urlEmpty => '待输入';

  @override
  String get urlPlaceholder => '请输入 Webhook URL';

  @override
  String get permSettingsTitle => '权限设置';

  @override
  String get essentialPerms => '必要权限';

  @override
  String get notifAccessPerm => '通知访问权限';

  @override
  String get allowNotifications => '允许通知';

  @override
  String get ignoreBatteryOpt => '忽略电池优化';

  @override
  String get vendorBgSettings => '厂商后台设置';

  @override
  String get xiaomiAutoStart => '小米自启动';

  @override
  String get meizuBgRun => '魅族后台运行';

  @override
  String get huaweiProtected => '华为自启动/受保护应用';

  @override
  String get oppoAutoStart => 'OPPO自启动管理';

  @override
  String get vivoBgStart => 'vivo后台启动管理';

  @override
  String get samsungSettings => '三星设备设置';

  @override
  String get nativeAndroid => '原生Android设置';

  @override
  String get optionalPerms => '非必要权限';

  @override
  String get smsPerm => '短信权限';

  @override
  String get smsPermDesc => '用于获取短信发送者号码和内容';

  @override
  String get phonePerm => '电话权限';

  @override
  String get phonePermDesc => '用于获取来电号码和通话状态';

  @override
  String get appListPerm => '应用列表权限';

  @override
  String get appListPermDesc => '非必要权限用于提升特定功能的准确性';

  @override
  String get appListPermTitle => '需要应用列表权限';

  @override
  String get appListPermMsg =>
      '此权限用于读取已安装应用列表，以支持按应用过滤通知。\n\n点击「允许」后将跳转至系统设置页，请手动授予权限。';

  @override
  String get appListPermGuideTitle => '应用列表权限需由系统放行';

  @override
  String get appListPermGuideMsg =>
      '系统里这一项名为「读取已安装的应用列表」（部分机型位于「权限」页，部分位于「其他权限」或「应用权限」中）。\n\n点「去开启」将跳转至本应用的系统设置页，请找到该项并允许；设置完成后返回应用即可生效。';

  @override
  String get autostartGuideTitle => '自启动需在厂商设置中开启';

  @override
  String get autostartGuideMsg =>
      '自启动不属于 Android 的标准权限，各厂商将其置于自家的管家类应用内，系统没有统一开关，应用内亦无法申请。\n\n点「去开启」将跳转至本机对应的设置页，请将本应用设为「允许自启动」；设置完成后返回应用即可生效。';

  @override
  String get appListPermExtra => '用于获取已安装应用列表，支持按应用过滤通知功能';

  @override
  String get appListPermUnknown => '该系统版本不提供明确状态，以能否读取应用列表为准';

  @override
  String get clickToSettings => '点击前往设置';

  @override
  String get samsungSmartManagerDesc => '请在智能管理器中将本应用加入自启动白名单';

  @override
  String get nativeBatteryOptDesc => '请在系统设置中确认电池优化已关闭';

  @override
  String get exactAlarmTitle => '精确闹钟（准时推送）';

  @override
  String get exactAlarmDesc => '延迟/定时推送可更准时触发；Android 12 及以上需系统授权';

  @override
  String get exactAlarmGranted => '已授权';

  @override
  String get exactAlarmNeedGrant => '点击以授权';

  @override
  String get keepAliveGuideTitle => '后台保活引导';

  @override
  String get keepAliveGuideDesc => '部分系统会限制后台服务，可能导致无法接收通知。按以下步骤设置可提高稳定性：';

  @override
  String get keepAliveStep1 => '省电策略设为不限制';

  @override
  String get keepAliveStep2 => '允许自启动';

  @override
  String get keepAliveStepAssoc => '允许关联启动（荣耀/华为等系统需要）';

  @override
  String get keepAliveStep3 => '后台运行不受限（任务锁定）';

  @override
  String get keepAliveStep4 => '确认已开启通知使用权';

  @override
  String get keepAliveXiaomiTitle => '小米 / 红米 / POCO：系统侧还有这几项';

  @override
  String get keepAliveXiaomiSteps =>
      '省电策略 → 无限制（应用信息 → 省电策略）\n电池优化 → 不优化（设置 → 应用 → 特殊权限）\n自启动、关联启动 → 允许（手机管家 → 应用管理 → 权限）\n任务锁定 → 在最近任务里下拉这张卡片\n锁屏后断开数据 → 从不（省电与电池 → 齿轮）\n睡眠模式、夜间省电 → 关闭\nWLAN 助理 → 锁屏后休眠 WLAN → 关闭\n通知管理 → 锁屏通知与横幅 → 允许';

  @override
  String get keepAliveXiaomiNote =>
      '名称取自小米官方说明；HyperOS 与 MIUI 各版本叫法可能不同、路径可能不一样，按括号里的上一级菜单找。这几项本机读不到，只能你自己看一眼。';

  @override
  String get fnthinkSelfCheckDesc => '跑一轮收取，把这一屏的读数拼成一段可复制文本（不含消息正文、地址码与签名）。';

  @override
  String fnthinkSelfCheckAt(String at) {
    return '采集时间：$at';
  }

  @override
  String get fnthinkSelfCheckCopied => '自检结果已复制到剪贴板';

  @override
  String get notes => '说明';

  @override
  String get allow => '允许';

  @override
  String get reject => '拒绝';

  @override
  String get batteryTitle => '电量';

  @override
  String get addRule => '添加规则';

  @override
  String get charging => '充电中';

  @override
  String get notCharging => '未充电';

  @override
  String get reminderSettings => '提醒设置';

  @override
  String get batteryNotifToggle => '电量通知总开关';

  @override
  String get notifToggleDesc => '开启后，以下提醒方可生效';

  @override
  String get notifRules => '通知规则';

  @override
  String get batteryNotes1 => '低电量提醒仅在非充电状态下触发';

  @override
  String get batteryNotes2 => '电量回升到阈值以上才会重置提醒状态';

  @override
  String get batteryNotes3 => '电量通知随通知监听服务一同运行';

  @override
  String get batteryNotes4 => '点击规则可编辑；左滑或长按可删除';

  @override
  String get closeBatteryOpt => '关闭电池优化限制';

  @override
  String get batteryOptDesc => '息屏后系统会限制后台运行，可能导致通知监听服务中断';

  @override
  String get ruleStartCharging => '设备接入充电器时推送';

  @override
  String get ruleStopCharging => '设备断开充电器时推送';

  @override
  String ruleAboveThreshold(int n) {
    return '电量达到 $n% 时推送';
  }

  @override
  String ruleBelowThreshold(int n) {
    return '电量低于 $n% 时推送';
  }

  @override
  String ruleEqualThreshold(int n) {
    return '电量等于 $n% 时推送';
  }

  @override
  String get ruleUnknown => '未知规则类型';

  @override
  String get confirmDeleteRule => '确认删除';

  @override
  String confirmDeleteRuleMsg(String title) {
    return '确定要删除规则「$title」吗？';
  }

  @override
  String get editRule => '编辑规则';

  @override
  String get ruleType => '规则类型';

  @override
  String get startCharging => '开始充电';

  @override
  String get stopCharging => '断开充电';

  @override
  String get belowValue => '低于某值';

  @override
  String get aboveValue => '高于某值';

  @override
  String get equalValue => '等于某值';

  @override
  String get threshold => '电量阈值（%）';

  @override
  String get customTitle => '自定义标题（可选）';

  @override
  String get customTitleHint => '留空时使用默认标题';

  @override
  String get batteryReminder => '电量提醒';

  @override
  String get setDeviceName => '设置设备名称';

  @override
  String get deviceNameLabel => '设备名称';

  @override
  String get author => '作者：幻念团队 fnthinklevi';

  @override
  String get ruleListTitle => '规则管理';

  @override
  String get ruleNew => '新规则';

  @override
  String get ruleNoCondition => '无条件';

  @override
  String get ruleNoAction => '无动作';

  @override
  String get ruleListEmpty => '暂无规则';

  @override
  String get ruleAddFirst => '添加第一条规则';

  @override
  String rulePriorityBadge(int n) {
    return '优先级 $n';
  }

  @override
  String get ruleGuideTitle => '规则约束介绍';

  @override
  String get ruleGuideAdd => '添加规则';

  @override
  String get ruleGuideAddDesc => '点击右上角「+」或右下角浮动按钮以创建新规则';

  @override
  String get ruleGuideCondition => '设置条件';

  @override
  String get ruleGuideConditionDesc => '配置规则的触发条件（IF），例如应用包名、关键词、时间等';

  @override
  String get ruleGuideAction => '执行动作';

  @override
  String get ruleGuideActionDesc => '设置条件满足后执行的动作（THEN），例如推送通知、静默忽略等';

  @override
  String get ruleGuideEnable => '启用规则';

  @override
  String get ruleGuideEnableDesc => '通过开关控制规则是否生效，未启用的规则不会执行';

  @override
  String get ruleGuideTip => '提示：规则按优先级顺序执行，匹配第一条规则后即停止。可通过编辑规则调整优先级。';

  @override
  String get ruleGuideGotIt => '了解';

  @override
  String get ruleHelp => '使用帮助';

  @override
  String get ruleAddTooltip => '添加规则';

  @override
  String ruleDeleteMsg(String name) {
    return '确定要删除规则「$name」吗？';
  }

  @override
  String get ruleEditTitle => '编辑规则';

  @override
  String get ruleName => '规则名称';

  @override
  String get ruleNameHint => '请输入规则名称';

  @override
  String get ruleDescription => '规则描述';

  @override
  String get ruleDescriptionHint => '可选；用于描述规则用途';

  @override
  String get ruleConditions => '条件（IF）';

  @override
  String get ruleActions => '动作（THEN）';

  @override
  String get ruleAddCondition => '添加条件';

  @override
  String get ruleAddAction => '添加动作';

  @override
  String get rulePriority => '规则优先级';

  @override
  String get rulePriorityNote => '优先级越高，规则越先执行。相同优先级按添加顺序执行。';

  @override
  String get rulePDefault => '默认 (0)';

  @override
  String get rulePLow => '低 (50)';

  @override
  String get rulePMedium => '中 (100)';

  @override
  String get rulePHigh => '高 (200)';

  @override
  String get rulePHighest => '最高 (500)';

  @override
  String get rulePriorityCustom => '自定义…';

  @override
  String rulePriorityCustomValue(int value) {
    return '自定义…（$value）';
  }

  @override
  String get rulePriorityCustomTitle => '自定义优先级';

  @override
  String get rulePriorityCustomHint => '0-500 的整数';

  @override
  String get rulePriorityCustomInvalid => '请输入 0-500 的整数';

  @override
  String get ruleAppScope => '适用应用';

  @override
  String get ruleAppScopeAll => '全部应用';

  @override
  String ruleAppScopeExcluded(int n) {
    return '已排除 $n 个应用';
  }

  @override
  String get ruleAppScopeDesc => '被排除的应用不再匹配本规则';

  @override
  String get ruleAppPickTitle => '选择适用应用';

  @override
  String get ruleAppNoPermission => '无应用列表读取权限，无法加载应用列表';

  @override
  String get ruleMergeWindowRow => '聚合等待时长';

  @override
  String ruleMergeWindowSummary(int n) {
    return '等待 $n 秒';
  }

  @override
  String get ruleMergeWindowPresets => '常用时长（点击以填入）：';

  @override
  String get ruleMergeWindowInvalid => '请输入 5-86400 的整数（最小 5 秒）';

  @override
  String get historyActionBlockAppShort => '屏蔽该应用';

  @override
  String get historyActionBlockContentShort => '屏蔽内容';

  @override
  String get historyBlockContentDialogTitle => '新增黑名单关键词';

  @override
  String get historyBlockContentEditHint => '可编辑后保存，含此文本的通知将被屏蔽';

  @override
  String get historyBlockContentSuccess => '已加入黑名单关键词';

  @override
  String get historyBlockContentDuplicate => '该关键词已在黑名单中';

  @override
  String historyBlockAppRemoved(String app) {
    return '已将「$app」移出推送白名单';
  }

  @override
  String historyBlockAppAdded(String app) {
    return '已将「$app」加入屏蔽名单';
  }

  @override
  String historyBlockAppAlreadyBlocked(String app) {
    return '「$app」已在屏蔽名单中';
  }

  @override
  String get historyBlockNoAppName => '该记录缺少应用信息，无法屏蔽';

  @override
  String get historyBlockNoText => '该记录无文本内容，无法屏蔽';

  @override
  String get ruleSelect => '请选择';

  @override
  String get ruleEditCondition => '编辑条件';

  @override
  String get ruleAddConditionTitle => '添加条件';

  @override
  String get ruleConditionType => '条件类型';

  @override
  String get ruleConditionValue => '条件值';

  @override
  String get ruleLogic => '逻辑运算符';

  @override
  String get ruleEditAction => '编辑动作';

  @override
  String get ruleAddActionTitle => '添加动作';

  @override
  String get ruleActionType => '动作类型';

  @override
  String get ruleDelayTitle => '延迟推送参数（至少填写一项）';

  @override
  String get ruleDelaySeconds => '延迟秒数';

  @override
  String get ruleDelaySecondsHint => '例如 60 表示延迟 1 分钟';

  @override
  String get ruleScheduleTime => '定时时间';

  @override
  String get ruleScheduleTimeHint => '例如 22:00（当日到点推送）';

  @override
  String get ruleBasicInfo => '基本信息';

  @override
  String get ruleEnableRule => '启用规则';

  @override
  String get ruleEmptyConditions => '暂无条件，点击即可添加';

  @override
  String get ruleEmptyActions => '暂无动作，点击即可添加';

  @override
  String ruleDelayMinute(int n) {
    return '延迟 $n 分钟';
  }

  @override
  String ruleDelaySecond(int n) {
    return '延迟 $n 秒';
  }

  @override
  String ruleScheduleAt(String t) {
    return '定时 $t';
  }

  @override
  String get condPackage => '应用包名';

  @override
  String get condTitleContains => '标题包含';

  @override
  String get condTitleNotContains => '标题不包含';

  @override
  String get condContentContains => '内容包含';

  @override
  String get condContentNotContains => '内容不包含';

  @override
  String get condPriority => '通知优先级';

  @override
  String get mergeWindowSeconds => '合并窗口（秒）';

  @override
  String get mergeWindowHint => '默认 5 秒；同一应用的通知在此窗口内合并为一条推送';

  @override
  String get condTimeRange => '时间范围';

  @override
  String get condRegex => '正则表达式';

  @override
  String get condChargingState => '充电状态';

  @override
  String get condNetworkType => '网络类型';

  @override
  String get condUnknown => '不认得的条件类型';

  @override
  String get hintPackage => '例如：com.example.app';

  @override
  String get hintKeyword => '输入关键词';

  @override
  String get hintPriority => '高/中/低';

  @override
  String get hintTimeRange => '09:00-18:00';

  @override
  String get hintRegex => '正则表达式';

  @override
  String get hintUnknown => '本机不认得这一型条件 ⇒ 一律判不匹配（不会拿它去比标题）；保存时原样保留，不改写成别的类型';

  @override
  String hintAllowedValues(String values) {
    return '填 $values 之一（大小写不敏感）；本机读不到这一项时一律不匹配';
  }

  @override
  String get actionPush => '推送通知';

  @override
  String get actionSilent => '静默忽略';

  @override
  String get actionDelay => '延迟推送';

  @override
  String get actionMerge => '合并推送';

  @override
  String get actionRecord => '仅记录';

  @override
  String get actionPushDesc => '将通知推送到指定渠道';

  @override
  String get actionSilentDesc => '不推送，静默处理';

  @override
  String get actionDelayDesc => '延迟一段时间后推送';

  @override
  String get actionMergeDesc => '合并同应用多条通知';

  @override
  String get actionRecordDesc => '仅记录到历史，不推送';

  @override
  String get logicAnd => '且';

  @override
  String get logicOr => '或';

  @override
  String get keywordTitle => '关键词过滤';

  @override
  String get keywordWhitelist => '白名单';

  @override
  String get keywordBlacklist => '黑名单';

  @override
  String get keywordWhitelistHint => '输入白名单关键词';

  @override
  String get keywordBlacklistHint => '输入黑名单关键词';

  @override
  String get keywordWhitelistDesc => '白名单：通知内容包含任一关键词时，即使应用未被选中也将推送（优先级最高）';

  @override
  String get keywordBlacklistDesc => '黑名单：通知内容包含任一关键词时，即使应用已被选中，也将不予推送';

  @override
  String get keywordWhitelistEmpty => '暂无白名单关键词';

  @override
  String get keywordBlacklistEmpty => '暂无黑名单关键词';

  @override
  String get initializing => '正在初始化…';

  @override
  String get loadWebhook => '正在加载 Webhook 配置…';

  @override
  String get loadBattery => '正在加载电池配置…';

  @override
  String get loadRecords => '正在加载通知记录…';

  @override
  String get loadFilter => '正在加载过滤配置…';

  @override
  String get initUpdate => '正在初始化更新服务…';

  @override
  String get initComplete => '初始化完成';

  @override
  String get initFailed => '应用启动失败';

  @override
  String get initFailedMsg => '依赖注入初始化失败，请重启应用';

  @override
  String initTimeout(int seconds) {
    return '初始化在 $seconds 秒内未完成';
  }

  @override
  String get retry => '重试';

  @override
  String get startupDbStalled => '数据库被后台残留连接占用，初始化无法继续。请点「重启应用」恢复（已保存的数据不受影响）。';

  @override
  String get restartApp => '重启应用';

  @override
  String get databaseUnavailableTitle => '数据库无法打开';

  @override
  String get databaseUnavailableBody =>
      '加密数据库无法打开；原文件已保留，历史记录未被清空。请点击「重试」再次打开。';

  @override
  String get secureStorageUnavailableTitle => '安全存储不可用';

  @override
  String get secureStorageUnavailableBody =>
      '加密数据库的密钥已失效（无法读取 Android Keystore 主密钥），「重试」无法恢复。请前往系统设置 → 应用 → 通知推送助手 → 存储 → 清除应用数据，然后重新打开；历史记录与配对信息将一并丢失，本应用不会代为执行此操作。';

  @override
  String get databaseRecoveryTitle => '检测到旧数据库备份';

  @override
  String databaseRecoveryBody(String time, String size) {
    return '重建前保留的旧数据库备份：$time，$size。恢复将使用此备份覆盖当前数据库；当前数据库会先另行保存，不会被直接删除。';
  }

  @override
  String get databaseRecoveryConfirm => '恢复';

  @override
  String get databaseRecoveryDone => '已从旧数据库备份恢复，正在刷新页面数据。';

  @override
  String databaseRecoveryFailed(String reason) {
    return '旧数据库备份未通过完整性校验，未进行任何覆盖：$reason';
  }

  @override
  String get databaseMigrationBackupTitle => '数据库升级未完成';

  @override
  String databaseMigrationBackupBody(String time, String size) {
    return '升级前已自动备份旧数据库：$time，$size。可恢复此备份（当前数据库会先另行保存），或重试本次升级。';
  }

  @override
  String get databaseMigrationRestore => '恢复备份';

  @override
  String get databaseMigrationRestoreDone =>
      '已恢复迁移前备份，数据库已重新打开。请重新打开应用以完成页面加载。';

  @override
  String databaseMigrationRestoreFailed(String reason) {
    return '恢复迁移前备份失败，当前库未被覆盖：$reason。迁移前备份仍在原处。';
  }

  @override
  String pageInitFailed(String e) {
    return '页面初始化失败：$e';
  }

  @override
  String get unknownError => '未知错误';

  @override
  String testFailedMsg(String e) {
    return '测试失败：$e';
  }

  @override
  String get iconDefault => '默认图标';

  @override
  String get iconBlue => '蓝色';

  @override
  String get iconCyan => '天蓝';

  @override
  String get iconTeal => '青色';

  @override
  String get iconMint => '薄荷';

  @override
  String get iconGreen => '绿色';

  @override
  String get iconYellow => '黄色';

  @override
  String get iconOrange => '橙色';

  @override
  String get iconRed => '红色';

  @override
  String get iconPink => '粉色';

  @override
  String get iconRose => '玫红';

  @override
  String get iconPurple => '紫色';

  @override
  String get iconIndigo => '靛蓝';

  @override
  String get iconBrown => '棕色';

  @override
  String get iconGray => '灰色';

  @override
  String get iconGraphite => '深灰';

  @override
  String get iconBlack => '墨黑';

  @override
  String get appIconTitle => '应用图标';

  @override
  String currentIcon(String label) {
    return '当前：$label';
  }

  @override
  String iconSwitched(String label) {
    return '已切换至「$label」，桌面稍后刷新';
  }

  @override
  String get iconSwitchFailed => '切换失败';

  @override
  String get done => '完成';

  @override
  String get refreshAppList => '刷新应用列表';

  @override
  String get appFilterBlockModeInfo => '当前模式：不通知应用；未选择任何应用时，全部应用的通知均会推送';

  @override
  String appFilterBlockModeSelected(int n) {
    return '已选择 $n 个应用，这些应用的通知不会被推送';
  }

  @override
  String get appFilterAllowModeInfo => '当前模式：通知应用；未选择任何应用时，全部应用的通知均会推送（默认）';

  @override
  String appFilterAllowModeSelected(int n) {
    return '已选择 $n 个应用，仅这些应用的通知会被推送';
  }

  @override
  String get filterNotifyApps => '通知应用';

  @override
  String get filterBlockApps => '不通知应用';

  @override
  String get searchAppHint => '搜索应用名称或包名';

  @override
  String get showSystemApps => '显示系统应用';

  @override
  String get selectAll => '全选';

  @override
  String get deselectAll => '取消全选';

  @override
  String get invertSelection => '反选';

  @override
  String selectedCount(int n) {
    return '已选择 $n';
  }

  @override
  String selectedCountTotal(int visible, int total) {
    return '已选择 $visible / 共 $total';
  }

  @override
  String unselectedCount(int n) {
    return '未选择 $n';
  }

  @override
  String get noAppsFound => '未找到应用';

  @override
  String refreshFailed(String e) {
    return '刷新失败：$e';
  }

  @override
  String get appFilterNoPermPrompt =>
      '当前无应用列表读取权限，无法进行应用筛选。\n若需进行应用筛选，请点击授予应用列表读取权限';

  @override
  String get smsMonitor => '短信监听';

  @override
  String get smsMonitorTotalDesc => '关闭后将不再监听或推送任何短信';

  @override
  String get simFilterTitle => '监听卡';

  @override
  String get simFilterDesc => '同时作用于短信与电话';

  @override
  String get simFilterSingleSim => '当前设备仅检测到一张 SIM 卡，无需选择';

  @override
  String get simFilterAll => '全部';

  @override
  String get simFilterSim1 => '仅卡1';

  @override
  String get simFilterSim2 => '仅卡2';

  @override
  String get simFilterRemindTitle => '部分短信可能无法识别所属卡';

  @override
  String get simFilterRemindMsg =>
      '受小米等系统限制，部分短信无法识别所属 SIM 卡（通知栏兜底链路）。此类短信不受本设置影响，仍会照常推送。';

  @override
  String get codeMonitor => '监听验证码';

  @override
  String get codeMonitorDesc => '关闭后，包含验证码的短信将不再推送';

  @override
  String get widgetBrandCurrentDevice => '当前设备';

  @override
  String get statsToday => '今日推送';

  @override
  String get statsTotal => '总推送数';

  @override
  String get statsApps => '应用数';

  @override
  String get statsTrend => '近 7 天推送趋势';

  @override
  String get statsNoData => '暂无数据';

  @override
  String get statsRank => '应用推送排行';

  @override
  String get deliverySuccess => '推送成功';

  @override
  String get deliveryPeerDelivered => '已送达';

  @override
  String get deliveryPeerDisplayed => '对方已显示';

  @override
  String get deliveryFailed => '推送失败';

  @override
  String get deliveryPending => '发送中';

  @override
  String get deliveryQueued => '已推送到服务器 · 待目标设备上线';

  @override
  String get deliveryNotAccounted => '未入账';

  @override
  String get deliveryUnknown => '状态未知';

  @override
  String get deliveryPausedNotSent => '暂停未发送';

  @override
  String get deliveryBackupDisabled => '备份渠道未启用';

  @override
  String get deliveryNotRouted => '本轮未发送';

  @override
  String get pushPausedByUser => '已暂停';

  @override
  String get deliveryNotPushed => '未推送';

  @override
  String get deliveryBlacklistNotPushed => '黑名单未推送';

  @override
  String get deliveryViaBackupTag => '备用';

  @override
  String get pushNow => '现在推送';

  @override
  String get pushAgain => '再发一次';

  @override
  String historyTallyTotal(int n) {
    return '共 $n 条通道';
  }

  @override
  String historyTallyDone(int n) {
    return '$n 成功';
  }

  @override
  String historyTallyFailed(int n) {
    return '$n 失败';
  }

  @override
  String historyTallyBlacklisted(int n) {
    return '$n 条因黑名单未推送';
  }

  @override
  String historyTallyNotPushed(int n) {
    return '$n 条未推送';
  }

  @override
  String historyTallyInFlight(int n) {
    return '$n 在途';
  }

  @override
  String historyTallyBackupDisabled(int n) {
    return '$n 条未启用';
  }

  @override
  String get historyDeliveryDetail => '查看详情';

  @override
  String get historyDeliveryDetailTitle => '这条推给了谁';

  @override
  String get historyChannelRepush => '重推此通道';

  @override
  String get historyChannelRepushAll => '全部重推';

  @override
  String historyChannelRepushGone(Object n) {
    return '其中 $n 条通道已删除，不能重推';
  }

  @override
  String get deliveryRetryHelpShort => '自动重试与「没拿到回执」的说明';

  @override
  String get deliveryRetryHelpTitle => '自动重试与回执';

  @override
  String get deliveryRetryHelpBody =>
      '· 会重试：网络错误、HTTP 失败与限流。先当场重试 3 次（约 2 秒起逐次加长）；仍失败则进入跨进程重放队列（最多 3 次、间隔约 15 分钟、24 小时内）。\n· 不重试：业务性拒绝（例如企微 errcode 非 0、签名或关键词不匹配）。重试不会成功，还可能让对面群里重复刷屏。\n· 邮件通道没有出站队列，失败后不会自动重发。\n· 「没拿到回执」＝ 发出 30 分钟后本机仍没有结论，且只在打开 App / 回到前台时清扫（没有后台定时器）。它不等于通道失败，也不等于对面没收到。';

  @override
  String get privacyOverviewTitle => '隐私政策概述';

  @override
  String get privacyOverviewContent =>
      '通知推送助手（以下简称\"本应用\"）由幻念团队开发并运营。本应用高度重视您的个人信息与隐私保护，在您使用本应用前，请仔细阅读本隐私政策，了解我们如何收集、使用、存储和保护您的信息。\n\n本政策同时说明可选账号体系（默认不启用）的账号资料、网页只读收信归档、数据导出与注销规则；不注册账号不影响核心通知转发功能。\n\n本政策适用于本应用提供的所有服务。当您安装并使用本应用时，即表示您已阅读、理解并同意本政策的全部内容。';

  @override
  String get privacyInfoTitle => '我们收集的信息';

  @override
  String get privacyInfoContent =>
      '本应用遵循“最小必要”原则，仅收集实现核心功能所必需的信息：\n\n1. 通知内容（本地处理）\n   - 应用通过系统通知监听服务读取通知内容\n   - 通知内容在设备本地完成规则匹配与关键词过滤，仅按您自行配置的目标转发：Webhook、邮件地址或幻念设备\n   - 除您指定的上述目标，以及您在绑定可选账号后显式开启的「网页只读收信」归档外，通知内容不会上传至任何其他服务器；其中「幻念设备」路径经您选定的中转服务器投递，详见第 7、8 项；网页只读收信归档见第 9 项与《可选账号体系》章节\n   - 旁路唤醒（通知门铃，默认关闭）：仅在本机比对通知来源应用与关键词以触发收取，命中后静默消除该通知；不转发该通知、不写入消息历史，也不保存通知正文\n\n2. 崩溃统计信息（腾讯 Bugly，默认关闭）\n   - 仅在您于「更多 → 崩溃上报」主动开启后，才收集应用崩溃时的堆栈信息、设备型号、系统版本、应用版本号、CPU 架构\n   - 未开启时 SDK 不初始化，数据不离开设备；开启后仅用于定位和修复崩溃问题，提升应用稳定性\n\n3. 推送统计与历史记录（本地存储）\n   - 通知记录、推送状态、每日统计等数据使用 AES-256 加密存储在本地数据库\n   - 这些数据仅保存在您的设备上，不会对外发送\n\n4. 延迟推送队列（本地存储）\n   - 规则约束产生的延迟/定时推送任务持久化保存在本机，重启后不丢失\n\n5. 基础状态（本地展示与 L1 只读查询）\n   - 电量及充电状态用于首页展示；已配对设备可通过 L1 基础状态查询经幻念中转链路只读获取本机电量、电池温度、蜂窝/Wi-Fi 信号、网络状态、设备信息、存储与内存，每次仅回传所请求的那一项，不读取通知/短信/通讯录/位置/照片等私人内容\n\n6. 已安装应用列表（本地使用）\n   - 用于规则约束的条件配置、应用过滤、远程触发的应用筛选，以及旁路唤醒（通知门铃）选择门铃应用；仅在本机使用，不上传应用列表\n   - 部分系统需您在系统设置中允许本应用读取已安装应用列表；未授权时，相关选择器会显示权限提示并引导您前往系统设置授权\n\n7. 幻念推送（设备互推 / 第三方经接入端点推给手机，需您显式同意）\n   - 仅在您使用「幻念推送」并在应用内一次性显式同意后，消息才会经您选定的服务器中转送达目标设备；不使用或不同意时（且未开启网页只读收信归档时），通知内容始终不离开本机\n   - 未送达期间，消息正文在服务器端加密暂存，最长保留 7 天，送达或到期后立即删除\n   - 配对口令与身份私钥不上传，服务器与审计日志只保存投递所需的元数据（不含正文）\n   - 若您选择自行部署幻念推送服务器，上述中转与保留规则由您自己的服务器执行，数据处于您掌控的基础设施内\n   - 远程读取（默认关、单独开启）：您在「可被远程读取的内容」中为某一项单独开启开关并授予系统权限后，已配对设备方可经同一条中转链路读回该项数据（例如按关键词检索到的通话记录、收到指令后立刻获取的当前位置（经纬度、高度、精度与地址）、让这台拍的一张照片、按姓名或号码检索到的联系人）；关闭后即失效\n   - 拍照回传：照片文件保存在拍摄设备上（Android 10 及以上保存至相册，9 及以下保存至本应用图片目录）；图像随回传消息经您选定的服务器中转发回发起设备，并保存在双方的消息历史中。该项与其他远程读取项一样默认关闭、单独开启，关闭后不再执行\n   - 「搜索短信」还可检索本机已监听的留存内容（默认关闭）：该留存保存的是监听短信时写入本机数据库的正文，此开关仅决定对端能否检索；关闭时仅查询系统短信库\n   - ⚠ 若您选择的实例属于别人运营的实例：该服务器使用其自身密钥进行落盘加密，「服务器不落明文正文」描述的是存储形态，并不等于运营方无法读取；投递元数据与运维日志亦由其掌握。这与配置 Webhook 转发目标属于同一类决定，请仅连接您信得过的实例\n\n8. 远程控制（幻念已配对设备之间）\n   - L1 消息与只读基础状态查询：配对即有，仅支持纯文本消息与第 5 项列出的六项基础状态查询，不接受参数，不读取通知/短信/通讯录/位置/照片等私人内容\n   - L2 应用动作（默认关闭、逐项勾选授权）：已配对设备可在您授权的范围内让本机响铃与震动提醒、打开已登记入口、启停推送通道、推送设备状态、回传最近的通知原文、按关键词搜索短信、获取当前位置、拍照、按关键词搜索通话记录或通讯录等；涉及敏感内容或系统权限的动作还需满足对应的本机开关（如「可被远程读取的内容」、短信监听开关）与系统授权\n   - L3 系统设置（默认全关、逐项授权、每次执行前需本机确认）：可请求修改通知使用权、精确闹钟、电池优化、自启动、通知监听/接收开关等设置，或回复一条通知\n   - 上述远程读取与操作的回传内容、回执经您选定的服务器中转，并保存在双方的消息历史中；关闭对应开关或撤销授权后立即失效\n\n9. 可选账号体系（默认不启用）\n   - 仅在您主动在所选站点注册、登录并绑定设备后，才向该站点账号库提交用户名、邮箱、密码哈希（scrypt）、会话 Cookie、可选 TOTP 密文与恢复码哈希、设备绑定及（开启时）设备状态快照；不注册不影响通知转发、幻念推送与远程控制\n   - 可选头像：属于可选功能；默认使用本地生成的首字母头像，不上传任何数据；只有你主动选择图片更换头像时，图片才会先在设备或当前浏览器本地压缩（不超过 256×256、64KB），随后上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存在当前所选站点的服务端账号数据库中（非端到端加密），用于本人在该站点账号下多端展示；不同站点之间不互通；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像\n   - 开启「网页只读收信」的设备会将通知标题、正文、应用、包名与时间加密上传至该站点账号库；服务端持有解密子钥（非端到端加密），可在解锁后只读展示；默认保留 7 天、每账号最多 200 条（实例可配置 1–90 天 / 1–1000 条），到期自动删除\n   - 个人中心可导出账号数据或自助注销；卸载应用只清除本机数据，不等于注销账号或删除服务端绑定、状态快照与归档；完整说明见《可选账号体系（默认不启用）》章节';

  @override
  String get privacyNoCollectTitle => '默认不收集的信息';

  @override
  String get privacyNoCollectContent =>
      '除按您配置的通道转发通知内容、经您选定的幻念服务器中转已配对设备消息，以及您主动注册 / 登录可选账号或开启网页只读收信归档外，本应用不会自行收集或上传您的个人隐私信息。下列信息仅在对应功能中逐项开启并授予系统权限后，才会按已配对设备的指令读取并回传，或仅用于本地功能：\n\n• 通讯录、短信内容（短信通知识别转发需 READ_SMS/RECEIVE_SMS；远程搜索短信及「可被远程读取的内容」中的本机短信留存均需开启短信监听并逐项授权）\n• 位置信息（仅「位置」开关开启并授权后，收到指令时立刻获取并回传当前经纬度、高度、精度与地址）\n• 通话记录（仅「通话记录」开关开启并授权后按关键词检索并回传）\n• 最近的通知原文（仅逐项授权 L2 动作后经中转链路回传）\n• 相册、文件内容（不遍历或上传相册与文件；仅在您主动导出历史/保存更新包时写入您指定的位置，以及远程拍照时将照片保存到相册或应用图片目录）\n• 摄像头画面（仅用于扫码配对和经您授权的远程拍照；本应用不采集麦克风数据）\n• 本应用不要求您填写姓名、身份证号、手机号等个人身份信息（可选账号仅需用户名、邮箱与密码，启用二步验证时另有 TOTP 密钥与恢复码）；通讯录、短信、通话记录中的姓名与号码仅在上述逐项授权后按指令读取回传\n\n当您不同意授权时，本应用的相关可选功能将不可用，但核心通知转发功能不受影响。';

  @override
  String get privacyShareTitle => '信息共享与披露';

  @override
  String get privacyShareContent =>
      '本应用不会出售、出租或交易您的个人信息。仅在以下情形中共享必要的信息：\n\n1. 您主动配置的转发目标\n   - 当您配置 Webhook（企业微信、钉钉、飞书、Telegram、Bark、Server酱、PushPlus）或 SMTP 邮件后，您选择转发的通知内容将发送至这些您指定的第三方平台\n   - 发送前需要您明确配置目标地址，未配置不会发生任何数据外发\n\n2. 第三方崩溃统计服务（腾讯 Bugly，默认关闭）\n   - 仅在您主动开启崩溃上报后，才共享崩溃堆栈及设备基础环境信息，用于修复问题\n\n3. 幻念推送与远程控制（需您显式同意并逐项授权）\n   - 使用幻念推送或远程控制时，消息、回传内容与回执经您选定的幻念中转服务器送达目标或已配对设备；该服务器可能是您自行部署或您信任的第三方实例，其数据规则见第 7 项\n   - 远程读取与 L2/L3 动作仅向您授权的已配对设备提供，不会共享给其他第三方\n\n4. 可选账号体系相关服务（仅在你注册、登录、绑定或开启归档后）\n   - 账号资料、设备绑定、状态快照、可选头像与网页归档仅保存在你选择的账号站点，不会共享给其他站点或第三方；官方实例由项目方运营，自部署或第三方实例由部署者运营\n   - 头像属于可选功能：默认使用本地生成的首字母头像且不上传；仅主动更换时先在本机或浏览器本地压缩（不超过 256×256、64KB）再上传，经服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后保存到所选站点账号库（非端到端加密），不同站点不互通\n   - 事务邮件经该实例配置的 SMTP 服务商发送；人机验证由该站点配置的 Cap（自托管）、Cloudflare Turnstile 或 hCaptcha 提供，可能处理 IP、浏览器环境与交互数据\n   - 网页归档仅在你完成邮箱验证码或 TOTP / 恢复码解锁后向账号本人只读展示；服务端运营者可解密归档，详见《可选账号体系（默认不启用）》章节\n\n5. 法律法规要求\n   - 依据法律、法规或有权机关的要求披露相关信息';

  @override
  String get privacyStorageTitle => '数据存储与安全';

  @override
  String get privacyStorageContent =>
      '本应用采用多层安全机制保护您的数据：\n\n1. 本地数据库加密\n   - 通知历史记录、推送统计使用 AES-256 加密存储（sqflite_sqlcipher）\n   - 加密密钥保存在 Android 系统密钥库（AndroidKeyStore）中\n   - 即使设备被他人获取，也无法直接读取数据库内容\n\n2. 敏感配置与账号会话\n   - Webhook URL、SMTP 账号、TOTP 密钥等敏感配置使用 AndroidKeyStore / AES-256-GCM 加密存储\n   - 可选账号的会话凭据保存在 Android 安全存储中（按站点隔离）；服务端会话 Cookie 仅存令牌哈希\n   - 自定义头像在本机缓存于应用私有目录（按站点与账号隔离）；退出登录、恢复默认头像或注销账号时清理本机缓存\n   - 不会以明文形式保存在 SharedPreferences 中\n\n3. 网络传输安全\n   - 全站强制 HTTPS，禁止明文 HTTP 传输\n   - 管理后台 Token 仅通过 HTTP Header 传递，不出现在 URL 中\n\n4. 其他安全措施\n   - 管理后台与可选账号的二步验证（TOTP；账号还提供一次性恢复码）\n   - 应用备份已禁用（allowBackup=false），防止数据通过云备份泄露\n   - 应用内广播接收器已加固，防止外部伪造通知数据\n\n5. 数据保留\n   - 您可随时在应用内清除全部或部分推送历史记录\n   - 卸载应用将清除全部本地数据与本地保存的账号登录状态，但不会删除你已注册的可选账号、服务端设备绑定、状态快照与网页归档；如需删除请在个人中心解绑设备或注销账号\n   - 可选账号与网页归档数据存储在所选账号站点的独立账号库：会话 7 天有效、归档默认保留 7 天（实例可配 1–90 天）、安全审计日志最多 90 天，详见《可选账号体系（默认不启用）》章节\n   - 头像属于可选功能：默认本地首字母头像不上传任何数据；主动更换时先在本机压缩（不超过 256×256、64KB）再上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存于所选站点账号数据库（非端到端加密）；更换头像或恢复默认头像时删除服务端旧图片与本机旧缓存，退出登录清理本机缓存，注销账号时服务端图片随账号删除，数据导出包含头像';

  @override
  String get privacyThirdPartyTitle => '第三方服务';

  @override
  String get privacyThirdPartyContent =>
      '本应用使用以下第三方服务：\n\n腾讯 Bugly（崩溃统计，默认关闭）\n• 服务商：深圳市腾讯计算机系统有限公司\n• 用途：需您在「更多 → 崩溃上报」主动开启后才收集应用崩溃信息，帮助定位和修复问题；关闭后下次启动不再初始化\n• 隐私政策：https://privacy.qq.com/\n• 采集数据：崩溃堆栈、设备型号、系统版本、应用版本、CPU 架构\n\n用户主动配置的推送目标（非 SDK）\n• 企业微信、钉钉、飞书、Telegram、Bark、Server酱、PushPlus、SMTP 邮件服务器\n• 本应用仅向您自行配置的地址发送您选择转发的通知内容，不对第三方平台的数据处理行为负责\n• 涉及上述平台的隐私政策，请查阅对应平台官方文档\n• 幻念推送中转服务器（非 SDK，由您自行部署或选择信任的实例）：仅转发已配对设备消息与远程控制回传，不向其他第三方提供；请仅连接您信得过的实例\n\n可选账号站点与关联服务（非 SDK，仅在你注册 / 登录 / 绑定或开启归档后）\n• 账号站点（官方实例或自部署 / 第三方实例）：保存账号资料、会话、设备绑定、状态快照与（开启时）加密归档；实例运营者规则见《可选账号体系（默认不启用）》章节\n• SMTP 邮件服务商（由站点部署者配置）：用于投递邮箱验证、密码重置、换绑通知、登录提醒、归档解锁验证码与注销通知\n• 人机验证服务：按站点配置使用 Cap（站点自托管）、Cloudflare Turnstile（https://www.cloudflare.com/privacypolicy/）或 hCaptcha（https://www.hcaptcha.com/privacy）；仅在注册、登录或风险校验需要时加载，第三方组件可能处理 IP、浏览器环境与交互数据';

  @override
  String get privacyPermTitle => '权限说明';

  @override
  String get privacyPermContent =>
      '本应用遵循最小权限原则，以下为完整权限清单及用途说明：\n\n核心权限（必需）：\n• 通知使用权（Notification Listener）：读取通知内容，实现转发与规则约束功能、旁路唤醒（通知门铃）本地匹配，以及经逐项授权后的最近通知原文回传\n• 网络访问（INTERNET）：Webhook/邮件推送、版本更新检查，以及你主动启用可选账号后的登录、设备绑定、状态 / 归档同步（账号功能不需要额外系统权限）\n• 前台服务（FOREGROUND_SERVICE 等）：保持通知监听服务常驻，确保消息及时推送\n• 开机自启动（RECEIVE_BOOT_COMPLETED）：设备重启后自动恢复通知监听服务\n• 通知发送（POST_NOTIFICATIONS）：发送本地通知提示\n• 通知提升（POST_PROMOTED_NOTIFICATIONS，Android 16+）：用于提升幻念收件/远程执行等本地通知的显示优先级；未授权时静默降级为普通通知\n• 唤醒锁（WAKE_LOCK）：延迟/定时推送到点唤醒设备\n• 精确闹钟（SCHEDULE_EXACT_ALARM）：用于延迟/定时推送与重试的准点触发；未授权时改用非精确闹钟\n\n辅助权限（可选）：\n• L1 基础状态查询（配对即有）：已配对设备可只读查询本电量、温度、信号、网络、设备信息、存储与内存，不读取通知/短信/通讯录/位置/照片等私人内容\n• 电量优化白名单（REQUEST_IGNORE_BATTERY_OPTIMIZATIONS）：避免系统限制后台服务\n• 短信（RECEIVE_SMS/READ_SMS）：可选，用于短信通知识别与转发；仅开启短信监听并逐项授权 L2 动作「按关键词搜索短信」后，允许已配对设备检索系统短信库\n• 本机短信留存（通知监听写入数据库的部分）：无需额外系统权限；仅在「可被远程读取的内容」中开启此项后，允许已配对设备按关键词检索该留存（关闭时不会查询该留存）\n• 电话状态（READ_PHONE_STATE）：可选，用于来电通知识别；已配对设备也可在 L1 基础状态查询中读取蜂窝信号强度\n• 通话记录（READ_CALL_LOG）：可选，仅在「可被远程读取的内容」中开启并授权后，允许已配对设备按关键词检索本机通话记录\n• 位置（ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION / ACCESS_BACKGROUND_LOCATION）：可选，仅在「可被远程读取的内容」中开启并授权（含在系统设置中将位置权限设为「始终允许」）后，允许已配对设备在收到指令时立刻获取并回传本机当前位置（经纬度、高度、精度与地址）\n• 相机（CAMERA）：可选，用于扫码配对；仅在「可被远程读取的内容」中开启并授权后，允许已配对设备让本机拍一张照片（照片文件保存在本机，图像随回传消息经服务器中转发回发起设备，双方消息历史各保存一份；且要求本应用界面处于开启状态）\n• 通讯录（READ_CONTACTS）：可选，仅在「可被远程读取的内容」中开启并授权后，允许已配对设备按姓名或号码检索本机通讯录（只读，不写入）\n• 存储（READ/WRITE_EXTERNAL_STORAGE）：导出推送历史 JSON、保存更新 APK\n• 安装未知应用（REQUEST_INSTALL_PACKAGES）：应用内在线更新时安装 APK\n• 查询已安装应用（QUERY_ALL_PACKAGES）：用于规则约束的条件配置、应用过滤、远程触发的应用筛选与旁路唤醒（通知门铃）应用选择；仅在本机读取，不上传。部分系统需您在系统设置中允许本应用读取已安装应用列表，未授权时相关选择器会提示并引导授权\n• 振动（VIBRATE）：推送提示振动\n• 网络状态（ACCESS_NETWORK_STATE）：检测网络连接状态\n• Wi-Fi 状态（ACCESS_WIFI_STATE）：读取当前 Wi-Fi 信号强度，用于 L1 基础状态查询\n\n以上辅助权限均在您主动授权后使用，可随时在系统设置中关闭。';

  @override
  String get privacyChildTitle => '儿童隐私';

  @override
  String get privacyChildContent =>
      '本应用面向一般用户，不针对 14 周岁以下儿童设计，也不会故意收集儿童的个人信息。若您是未成年人，请在监护人陪同下阅读本政策，并在监护人同意后使用本应用。';

  @override
  String get privacyRightsTitle => '您的权利';

  @override
  String get privacyRightsContent =>
      '您对本应用所处理的本地数据与可选账号数据享有以下权利：\n\n• 访问权：在应用内查看推送历史记录、统计信息与可选头像；登录官网个人中心查看已绑定设备、状态快照、可选头像与（解锁后）网页归档\n• 删除权：随时清除全部或部分推送历史记录；更换或恢复默认头像（恢复默认、退出登录与注销会按对应规则清理本机头像缓存）；在个人中心解绑设备或注销账号以删除账号资料、绑定、状态快照、可选头像与归档；卸载应用会删除全部本地数据与本地登录状态（含本机头像缓存），但不等于注销账号\n• 数据可携带权：在个人中心导出账号数据（JSON，含账号基本信息、有效设备绑定、可选头像、解密后的归档记录与最近 100 条安全审计事件）\n• 撤回同意权：可在系统设置中关闭任何已授权的权限；可在应用或官网退出登录、撤销会话，并在个人中心解绑设备或注销账号\n• 知情权：本政策将随应用功能变化及时更新并在应用内公示';

  @override
  String get privacyUpdateTitle => '政策更新';

  @override
  String get privacyUpdateContent =>
      '本隐私政策可能会不定期更新。当政策发生变更时，我们将在应用内发布更新后的政策，并更新页面底部的\"最后更新\"日期。您继续使用本应用即表示您同意更新后的政策。';

  @override
  String get privacyContactTitle => '联系我们';

  @override
  String get privacyContactContent =>
      '如果您对本隐私政策或数据处理有任何疑问、意见或建议，可通过以下方式联系我们：\n\n• 在应用内「更多」页查看最新版本与更新说明\n• 通过 GitHub 仓库提交 Issue：https://github.com/fnthinklevi/noticeTransmit\n\n我们将在收到您的反馈后尽快予以回复。';

  @override
  String get lastUpdate => '最后更新：2026年12月27日';

  @override
  String get deliveryLogTitle => '送达记录';

  @override
  String get deliveryLogEmpty => '暂无送达日志（可能已过 30 天保留期，或该通知早于送达日志功能启用）';

  @override
  String get backupRestoreTitle => '备份与恢复';

  @override
  String get backupSectionTitle => '备份配置';

  @override
  String get backupSectionShort => '将全部设置打包为一个文件，换机或重装后可一键恢复。';

  @override
  String get backupSectionDesc =>
      '将全部设置打包为一个文件，换机或重装后可一键恢复。\n\n包含：Webhook 与邮件通道（含密钥）、通知规则、通知转发设置、应用筛选与黑白名单关键词。\n不含：已推送的通知历史。\n\n文件受密码保护，恢复时需输入同一密码，请务必牢记。';

  @override
  String get restoreSectionTitle => '恢复配置';

  @override
  String get restoreSectionDesc => '选择备份文件并输入口令以恢复。检测到现有配置时，可选择覆盖或仅导入空缺项。';

  @override
  String get backupCreate => '生成备份文件';

  @override
  String get restorePick => '选择备份文件以恢复';

  @override
  String get backupPasswordTitle => '设置备份口令';

  @override
  String get backupPasswordHint => '口令（至少 8 位；遗失后将无法恢复）';

  @override
  String get restorePasswordTitle => '输入备份口令';

  @override
  String get backupTooShort => '口令至少 8 位';

  @override
  String get backupOk => '备份已生成并保存';

  @override
  String get backupFailed => '备份失败：';

  @override
  String get restoreWrongPassword => '口令错误或文件已损坏';

  @override
  String get restoreInvalidFile => '不是有效的备份文件';

  @override
  String get restoreConfirmTitle => '检测到现有配置';

  @override
  String get restoreConflictMsg => '当前已存在部分配置。覆盖将替换对应类别的全部内容；仅导入空缺项则保留现有配置不变。';

  @override
  String get restoreOverwriteAll => '覆盖全部';

  @override
  String get restoreFillGaps => '仅导入空缺项';

  @override
  String get restoreDoneReTest => '恢复完成。含凭据的通道（Webhook/邮件）请重新执行「测试」以验证。';

  @override
  String get restoreFailed => '恢复失败：';

  @override
  String restoreSkippedInvalid(int n) {
    return '已跳过 $n 条地址非法的 Webhook 通道';
  }

  @override
  String get restorePartialFailed => '部分配置未能恢复，请逐项检查设置页';

  @override
  String get backupRestoreSubtitle => '加密备份通道、规则与设置，并支持换机恢复';

  @override
  String get developerDiagEnabled => '开发者诊断已开启（logcat 输出规则/聚合链路日志）';

  @override
  String get developerDiagDisabled => '开发者诊断已关闭';

  @override
  String get ruleTesterTitle => '规则测试器';

  @override
  String get ruleTesterTooltip => '规则测试器（模拟通知查看命中链路）';

  @override
  String get testerHint => '输入模拟通知，实时查看完整命中链路（过滤 → 规则 → 动作，与原生引擎逐条对齐）';

  @override
  String get testerInputSection => '模拟通知';

  @override
  String get testerAppPackage => '应用包名';

  @override
  String get testerPickApp => '选择应用';

  @override
  String get testerTitleField => '通知标题';

  @override
  String get testerContentField => '通知内容';

  @override
  String get testerPriorityLabel => '通知优先级';

  @override
  String get testerPriorityHigh => '高';

  @override
  String get testerPriorityMid => '中';

  @override
  String get testerPriorityLow => '低';

  @override
  String testerDeviceStateLine(String charging, String network) {
    return '本机当前状态：充电 $charging · 网络 $network';
  }

  @override
  String get testerDeviceStateUnavailable => '无法读取';

  @override
  String get testerStageFilter => '① 过滤链路';

  @override
  String get testerStageRules => '② 规则匹配';

  @override
  String get testerStageAction => '③ 最终动作';

  @override
  String get testerAllowed => '放行';

  @override
  String get testerBlocked => '拦截';

  @override
  String get testerSrcAppFilter => '被应用过滤拦截（当前模式的应用选择列表未包含或已包含该应用）';

  @override
  String get testerSrcDefault => '默认放行（未命中黑白名单关键词，也未命中应用过滤）';

  @override
  String get testerNoRules => '未命中任何规则 → 默认立即推送';

  @override
  String get testerRuleHit => '命中';

  @override
  String get testerRuleMissed => '未命中';

  @override
  String get testerRuleDisabled => '已禁用';

  @override
  String get testerRuleExcluded => '不适用（该应用已被排除）';

  @override
  String get testerActionPush => '立即推送';

  @override
  String get testerActionSilent => '静默忽略';

  @override
  String get testerActionRecord => '仅记录（不推送）';

  @override
  String get testerFilteredNote => '该通知将被过滤，不会进入规则约束判定与推送链路';

  @override
  String get engineConstraintEntry => '设备状态告警同样受约束';

  @override
  String get engineConstraintTitle => '设备状态告警受哪些约束，以及被拦截后的处理';

  @override
  String get engineConstraintShort => '开启后，电量/温度告警在推送前同样经过关键词黑白名单过滤。';

  @override
  String get engineConstraintDesc =>
      '开启后，电量/温度告警在推送前同样经过关键词黑白名单过滤；应用黑白名单不适用（此类告警由本机自身产生）。被拦截的告警将写入推送历史并标注原因。';

  @override
  String get tempTestEntry => '试运行';

  @override
  String get tempTestTitle => '温度告警试运行';

  @override
  String get tempTestReadings => '当前读数：';

  @override
  String get tempTestSteps => '检查步骤：';

  @override
  String get tempTestFired => '会触发：';

  @override
  String get tempTestSilent => '不会触发：';

  @override
  String get tempTestFailed => '试运行失败（未完成测量，不代表不会触发）';

  @override
  String get tempTestNoDims => '本机无法读取任何温度维度';

  @override
  String get tempOutcomeFire => '触发';

  @override
  String get tempSilenceNoRules => '没有启用中的温度规则';

  @override
  String get tempSilenceNoReading => '本机无法读取该维度';

  @override
  String get tempSilenceNotTriggered => '未达到阈值';

  @override
  String get tempSilenceNotCrossing => '未发生跨越（上一次已在阈值之上）';

  @override
  String get tempSilenceBaseline => '首轮只记录基准，不触发';

  @override
  String get tempSilenceInCooldown => '冷却中';

  @override
  String get tempSilenceDisabled => '温度告警总开关已关闭';

  @override
  String get deviceStateEntry => '设备状态告警';

  @override
  String get deviceStateDesc =>
      '屏幕亮度与网络状态的变化同样可以触发提醒。仅在「跨越」阈值的那一刻计为一次事件（持续低于阈值不会重复提醒）；触发后 30 分钟内同一类别不再重复提醒。';

  @override
  String brightnessPercentOnly(int percent) {
    return '$percent%';
  }

  @override
  String networkCaption(Object network) {
    return '网络：$network';
  }

  @override
  String get temperatureNotes1 =>
      '阈值范围 30–90℃：仅在「跨越」阈值的那一刻计为一次事件；已在阈值之上时不会重复提醒。';

  @override
  String get temperatureNotes2 => '触发后 30 分钟内同一维度不再重复提醒。';

  @override
  String get temperatureNotes3 =>
      '电池温度、设备温度、屏幕温度三个维度分别判定；本机无法读取的维度会在「试运行」中明确说明。';

  @override
  String get deviceStateNotes2 => '亮度按百分比判定；网络类触发仅关注「断网」与「联网」两种事件，无需阈值。';

  @override
  String get deviceStateNotifyEnabled => '设备状态告警推送';

  @override
  String get brightnessBelow => '亮度低于';

  @override
  String get brightnessAbove => '亮度高于';

  @override
  String get networkConnected => '网络恢复时';

  @override
  String get networkDisconnected => '网络断开时';

  @override
  String get deviceStateValueLabel => '亮度阈值（%）';

  @override
  String get deviceStateNoValue => '网络触发无需阈值';

  @override
  String get noDeviceStateRules => '暂无设备状态规则，点击右上角 + 添加';

  @override
  String get deviceStatusEntry => '设备状态快照';

  @override
  String deviceStatusBrief(String model, int level) {
    return '$model · 电量 $level%';
  }

  @override
  String deviceStatusBriefCharging(String model, int level) {
    return '$model · 电量 $level% · 充电中';
  }

  @override
  String deviceStatusBriefNoReading(String model) {
    return '$model · 尚未获取电量读数';
  }

  @override
  String get deviceStatusShort => '以下每一项均来自**同一次**读取。';

  @override
  String get deviceStatusDesc =>
      '以下每一项均来自**同一次**读取。显示「本机无法读取」表示该系统的接口在本机不可用，并不表示数值为 0。';

  @override
  String get deviceStatusSnapshotFailed => '未读取到设备快照（原生通道无响应）';

  @override
  String get deviceStatusRefresh => '重新读取';

  @override
  String snapshotCapturedAt(String time) {
    return '读取于 $time';
  }

  @override
  String get snapshotModel => '型号';

  @override
  String get snapshotManufacturer => '厂商';

  @override
  String get snapshotBrand => '品牌';

  @override
  String get snapshotSystemVersion => '系统版本';

  @override
  String snapshotSystemVersionValue(String version, int sdk) {
    return 'Android $version（API $sdk）';
  }

  @override
  String get snapshotNetwork => '网络';

  @override
  String get netWifi => 'Wi-Fi';

  @override
  String get netCellular => '蜂窝数据';

  @override
  String get netVpn => 'VPN';

  @override
  String get netEthernet => '以太网';

  @override
  String get netNone => '未联网';

  @override
  String get netOther => '其他网络';

  @override
  String get snapshotBattery => '电量';

  @override
  String snapshotBatteryValue(int level, String state) {
    return '$level%（$state）';
  }

  @override
  String get batteryChargingState => '充电中';

  @override
  String get batteryDischargingState => '未充电';

  @override
  String get snapshotBatteryTemp => '电池温度';

  @override
  String snapshotBatteryTempValue(String value) {
    return '$value℃';
  }

  @override
  String get snapshotStorage => '存储';

  @override
  String snapshotStorageValue(String used, String total) {
    return '已用 $used GB / 共 $total GB';
  }

  @override
  String get snapshotMemory => '内存';

  @override
  String snapshotMemoryValue(String available, String total) {
    return '可用 $available GB / 共 $total GB';
  }

  @override
  String get snapshotBrightness => '屏幕亮度';

  @override
  String snapshotBrightnessValue(int percent, String mode) {
    return '$percent%（$mode）';
  }

  @override
  String get brightnessModeAuto => '自动';

  @override
  String get brightnessModeManual => '手动';

  @override
  String get snapshotUptime => '已运行';

  @override
  String snapshotUptimeValue(int days, int hours, int minutes) {
    return '$days 天 $hours 小时 $minutes 分';
  }

  @override
  String get unreadableField => '本机无法读取';

  @override
  String get pushDeviceInfo => '推送设备信息';

  @override
  String get pushDeviceInfoShort => '将上述快照作为一条通知推送至已启用的通道。';

  @override
  String get pushDeviceInfoDesc =>
      '将上述快照作为一条通知推送至已启用的通道；该通知与告警使用同一条推送链，送达结果可在推送历史中查看。';

  @override
  String get pushDeviceInfoSent => '已交由通道推送，结果见推送历史';

  @override
  String get pushDeviceInfoBusy => '正在推送…';

  @override
  String testerSrcBlacklist(String kw) {
    return '黑名单关键词命中：$kw';
  }

  @override
  String testerSrcWhitelist(String kw) {
    return '白名单关键词命中：$kw';
  }

  @override
  String testerActionDelay(String when) {
    return '延迟推送（$when）';
  }

  @override
  String testerActionMerge(int n) {
    return '合并推送（窗口 $n 秒）';
  }

  @override
  String get batchPushEntry => '批量补推';

  @override
  String get batchPushNothingToResend => '当前列表没有可再发的记录';

  @override
  String batchSelectedCount(int n) {
    return '已选择 $n 条';
  }

  @override
  String get batchSelectAll => '全选可重新发送的记录';

  @override
  String get batchSelectNone => '取消全选';

  @override
  String batchPushAction(int n) {
    return '补推 $n 条';
  }

  @override
  String get batchPushConfirmTitle => '确认补推';

  @override
  String batchPushConfirmMsg(int n) {
    return '将对 $n 条有通道没发出去的记录重新发起推送，实际送达结果以记录状态为准。';
  }

  @override
  String batchPushRunning(int done, int total) {
    return '正在补推 $done/$total';
  }

  @override
  String batchPushDone(int n) {
    return '已提交 $n 条补推';
  }

  @override
  String get batchPushUnsupported => '当前页面不支持补推';

  @override
  String get mergeMaxItemsLabel => '达到 N 条时提前推送';

  @override
  String get mergeMaxItemsHint => '达到此条数立即推送；0 或留空表示等待窗口结束（可选）';

  @override
  String get mergeGroupByTitleLabel => '按会话分组';

  @override
  String get mergeGroupByTitleDesc => '同一应用下按标题（联系人或群）分别聚合；默认按应用聚合';

  @override
  String ruleMergeMaxItemsSummary(int n) {
    return '达到 $n 条提前推送';
  }

  @override
  String get ruleMergeGroupByTitleSummary => '按会话分组';

  @override
  String get historyBlockAppSelfToast => '本应用自身的通知由电量规则控制，请在电量设置中调整';

  @override
  String get exportConfirmDesc =>
      '通知记录将导出为 JSON 文件，包含通知内容和设备信息。请选择保存位置；建议导出后妥善保管或及时删除。';

  @override
  String fnthinkExportInboxDesc(Object count) {
    return '幻念收件记录（$count 条）将导出为 JSON 文件，包含消息内容与设备信息。';
  }

  @override
  String fnthinkExportSentDesc(Object count) {
    return '幻念发件记录（$count 条）将导出为 JSON 文件，包含消息内容与设备信息。';
  }

  @override
  String get exportDone => '导出完成';

  @override
  String get historyMoreActions => '更多操作';

  @override
  String get updateAlreadyLatest => '当前已是最新版本';

  @override
  String get updateCheckFailed => '检查更新失败，请检查网络连接';

  @override
  String updateCheckFailedWithError(String error) {
    return '检查更新失败：$error';
  }

  @override
  String updateDownloadFailed(String error) {
    return '下载失败：$error';
  }

  @override
  String get updateForceBadge => '重要更新';

  @override
  String get updateForceRequired => '需更新后方可继续使用';

  @override
  String get updateFoundNew => '发现新版本';

  @override
  String get updateLatestVersionLabel => '最新版本：';

  @override
  String get updateCurrentVersionLabel => '当前版本：';

  @override
  String get updateFileSizeLabel => '文件大小：';

  @override
  String get updateChangelogTitle => '更新内容';

  @override
  String get updateChangelogShowAll => '查看完整更新内容';

  @override
  String get updateChangelogCollapse => '收起';

  @override
  String get updateIgnore => '忽略';

  @override
  String get updateLater => '稍后';

  @override
  String get updateButton => '更新';

  @override
  String get updateDownloading => '正在下载更新';

  @override
  String get webhookConfigSaved => 'Webhook 配置已保存';

  @override
  String get emailConfigSaved => '邮件通道配置已保存';

  @override
  String get emailPasswordSecureUnavailable =>
      '邮件密码未能写入系统加密存储，后台推送将用不到它；已拒绝明文保存，请稍后重试';

  @override
  String get notificationPermOffMsg =>
      '通知读取权限未开启，应用无法读取设备通知内容。\n\n请先前往「权限设置」开启通知读取权限，再启动服务。';

  @override
  String get historyBlockAppWhitelistNote =>
      '已确认屏蔽；注意：白名单关键词命中仍会推送该应用，可删除相关白名单关键词';

  @override
  String get channelTypeNtfy => 'ntfy 推送';

  @override
  String get channelTypeGotify => 'Gotify 推送';

  @override
  String get channelTypeSlack => 'Slack 通知';

  @override
  String get channelTypeDiscord => 'Discord 通知';

  @override
  String get channelTypeFnthink => '幻念推送';

  @override
  String get channelTypeRedetect => '重新识别';

  @override
  String get channelTypeRedetectUnknown => '未识别该端点，仍按通用 Webhook 处理';

  @override
  String get platformNtfyDesc => '向 ntfy topic 推送通知，支持官方与自建服务器（可选访问令牌）';

  @override
  String get platformGotifyDesc => '向自建 Gotify 服务器推送，使用应用 Token 鉴权（填于密钥字段）';

  @override
  String get platformSlackDesc => '通过 Slack Incoming Webhook 发送消息';

  @override
  String get platformDiscordDesc => '通过 Discord Webhook 发送消息，正文上限 2000 字符';

  @override
  String get platformDingtalkDesc => 'URL 加签（timestamp+sign），正文可发 Markdown';

  @override
  String get platformFeishuDesc =>
      '签名写在请求体（timestamp+sign）；正文按纯文本发送，Markdown 会降级';

  @override
  String get platformTelegramDesc =>
      'Bot Token 与 chat_id 取自 URL；纯文本，正文上限 4096 字符';

  @override
  String get platformBarkDesc => '设备 Key 取自 URL 路径；标题与正文以 JSON 发送，无需签名密钥';

  @override
  String get platformServerChanDesc =>
      'SendKey 取自 URL 路径；正文以表单提交（title/desp），无签名';

  @override
  String get platformPushPlusDesc => 'token 取自 URL 并写入请求体，正文按纯文本模板发送，无需签名密钥';

  @override
  String get signingHintNtfy => '可选：ntfy 访问令牌（Bearer Token），自建服务器开启鉴权时填写';

  @override
  String get signingHintGotify => '必填：Gotify 应用 Token（客户端 Token 无法推送）';

  @override
  String get signingHintSlack => 'Slack 使用 Incoming Webhook URL 鉴权，无需签名密钥';

  @override
  String get signingHintDiscord => 'Discord 使用 Webhook URL 鉴权，无需签名密钥';

  @override
  String historyBlockAppSwitchedToBlock(String app) {
    return '已屏蔽「$app」，过滤模式已切换为黑名单（其余应用推送不受影响）';
  }

  @override
  String ruleAppGroupApplied(int n) {
    return '适用 · $n 个';
  }

  @override
  String ruleAppGroupExcludedN(int n) {
    return '已排除 · $n 个';
  }

  @override
  String get ruleAppQuickSelect => '快速选择';

  @override
  String get ruleAppQuickComm => '通讯';

  @override
  String get ruleAppQuickMail => '邮箱';

  @override
  String get ruleAppQuickSms => '短信';

  @override
  String get ruleAppQuickPhone => '电话';

  @override
  String get ruleAppQuickSmsSub => '系统短信 / 信息应用';

  @override
  String get ruleAppQuickPhoneSub => '系统电话 / 通话应用';

  @override
  String ruleAppGroupOthersN(int n) {
    return '其他应用 · $n 个';
  }

  @override
  String get channelTypeWecomApp => '企业微信自建应用';

  @override
  String get ruleTemplateTitle => '规则模板库';

  @override
  String get ruleTemplatePreset => '预设模板';

  @override
  String get ruleTemplateMine => '我的模板';

  @override
  String get ruleTemplateMineEmpty => '暂无自定义模板；在规则卡片上点「存为模板」即可保存';

  @override
  String get ruleTemplateSaveAs => '保存为模板';

  @override
  String ruleTemplateSavedToast(String app) {
    return '已将「$app」保存为模板';
  }

  @override
  String get ruleTemplateImport => '从文件导入';

  @override
  String get ruleTemplateExport => '导出分享';

  @override
  String get ruleTemplateImportPasswordTitle => '输入模板文件口令';

  @override
  String get ruleTemplateImportPasswordHint => '该文件已加密，请输入导出时设置的口令';

  @override
  String get ruleTemplateExportPasswordTitle => '导出口令（可选）';

  @override
  String get ruleTemplateExportPasswordHint => '留空则明文导出；设置口令后需凭口令导入（文件有密码保护）';

  @override
  String get ruleTemplateImportEmpty => '模板文件中没有模板';

  @override
  String get ruleTemplateInvalidFile => '不是有效的模板文件';

  @override
  String get ruleTemplateExportOk => '模板已导出';

  @override
  String get statsDeliveryHealth => '送达健康';

  @override
  String get statsChannelSuccess => '通道成功率';

  @override
  String get statsFailureTop => '失败原因排行';

  @override
  String get statsHourly => '高峰时段分布';

  @override
  String get statsRange7 => '近 7 天';

  @override
  String get statsRange30 => '近 30 天';

  @override
  String get statsNoDeliveryData => '该时间范围内暂无送达记录';

  @override
  String get statsFailNetwork => '网络 / 连接失败';

  @override
  String statsFailCount(int n) {
    return '$n 次';
  }

  @override
  String healthReachable(int n) {
    return '连通 · $n ms';
  }

  @override
  String get healthUnreachable => '连接失败';

  @override
  String get healthFailureCleartextBlocked => '明文 HTTP 被拒';

  @override
  String get healthFailureTimeout => '连接超时';

  @override
  String get healthFailureDns => '域名解析失败';

  @override
  String get healthFailureConnectRefused => '连接被拒';

  @override
  String get healthFailureTls => '证书校验失败';

  @override
  String get healthFailureInvalidUrl => '地址无效';

  @override
  String healthProbedMinutes(int n) {
    return '$n 分钟前探测';
  }

  @override
  String healthProbedHours(int n) {
    return '$n 小时前探测';
  }

  @override
  String get appChannelTitle => '自建应用通道';

  @override
  String get appChannelNewTitle => '新增自建应用通道';

  @override
  String get noAppChannels => '暂无自建应用通道';

  @override
  String get appChannelPageTitle => '自建应用通道的消息发送流程';

  @override
  String get appChannelPageShort =>
      '企业微信／飞书的自建应用：先以凭据换取 token，再向消息端点发送；密钥加密存储。';

  @override
  String get appChannelPageDesc =>
      '自建应用通道走「凭据换 token → 消息端点」的两阶段 API（区别于 webhook），支持企业微信自建应用与飞书自建应用；密钥加密存储，送达结果与失败重试同 webhook 通道。';

  @override
  String get appChannelNameLabel => '通道名称';

  @override
  String get appChannelBaseUrlHint =>
      'API 地址（留空使用官方地址；支持私有化部署，须为 HTTPS 且证书受系统信任）';

  @override
  String get appChannelSecretWecomHint => 'corpsecret（用于获取 access_token）';

  @override
  String get appChannelSecretFeishuHint =>
      'app_secret（用于获取 tenant_access_token）';

  @override
  String get appChannelCorpidLabel => '企业 ID（corpid）';

  @override
  String get appChannelAgentidLabel => '应用 agentid（纯数字）';

  @override
  String get appChannelTouserLabel => '接收人 touser（可选，@all；多人 | 分隔）';

  @override
  String get appChannelAppidLabel => '应用 app_id';

  @override
  String get appChannelReceiveIdTypeLabel => '接收人类型（chat_id 或 open_id）';

  @override
  String get appChannelReceiveIdLabel => '接收人 ID receive_id';

  @override
  String get appChannelDeleteHint => '删除后需点击右上角保存方可生效。';

  @override
  String get appChannelTestFailed => '测试失败：';

  @override
  String get appChannelSaveOk => '自建应用通道已保存并同步';

  @override
  String get appChannelErrNameRequired => '保存失败：通道名称不能为空';

  @override
  String get appChannelErrBaseUrlRequired => '保存失败：API 地址不能为空';

  @override
  String appChannelErrFieldsRequired(String fields) {
    return '保存失败：必填字段未填写（$fields）';
  }

  @override
  String get priorityBadgeHigh => '高';

  @override
  String get priorityBadgeLow => '低';

  @override
  String get channelBadgeFallback => '通';

  @override
  String storageRootPath(String path) {
    return '存储根目录$path';
  }

  @override
  String get recordTypeSms => '短信';

  @override
  String get recordTypeCallIncoming => '来电';

  @override
  String get recordTypeCallAnswered => '接听';

  @override
  String get recordTypeCallEnded => '挂断';

  @override
  String get recordTypeWechat => '微信';

  @override
  String get recordTypeQq => 'QQ';

  @override
  String get recordTypeAlipay => '支付宝';

  @override
  String get recordTypeSystem => '系统';

  @override
  String get recordTypeTest => '测试';

  @override
  String get recordTypeCharging => '充电';

  @override
  String get recordTypeFull => '充满';

  @override
  String get recordTypeLow30 => '低电量30%';

  @override
  String get recordTypeLow20 => '低电量20%';

  @override
  String get recordTypeNotification => '通知';

  @override
  String get emailHintPort => '465 (SSL) 或 587 (STARTTLS)';

  @override
  String get emailHintPassword => 'SMTP 授权码（非邮箱密码）';

  @override
  String get emailHintRecipients => '可多个，逗号分隔';

  @override
  String get emailHintHostExample => 'smtp.qq.com';

  @override
  String get emailHintAddressExample => 'your@email.com';

  @override
  String get emailMetaUnavailable => '通道元数据尚未就绪，请稍后重试（本次操作未更改任何配置）';

  @override
  String get testUnknownResult => '未知结果';

  @override
  String get emailHintSubject => '留空则用默认主题（应用名 + 标题）';

  @override
  String get emailHintBody => '留空则用默认正文（应用/标题/内容/包名/时间/设备）';

  @override
  String get emailPresetSubjectDefault => '🔔 %appName% — %title%';

  @override
  String get emailPresetSubjectSimple => '%appName% — %title%';

  @override
  String get emailPresetSubjectDetailed => '%appName% — %title%\n内容：%content%';

  @override
  String get emailPresetSubjectTime => '%time% %appName% — %title%';

  @override
  String get emailPresetSubjectCode => '[%appName%] 验证码通知 — %title%';

  @override
  String get emailPresetSubjectDevice => '[%deviceName%] %appName% — %title%';

  @override
  String get emailPresetBodyStandard =>
      '应用：%appName%\n标题：%title%\n内容：%content%\n时间：%time%\n设备：%deviceName%';

  @override
  String get emailPresetBodyComplete =>
      '应用：%appName%\n标题：%title%\n内容：%content%\n副标题：%subText%\n包名：%packageName%\n时间：%time%\n设备：%deviceName%';

  @override
  String get emailPresetBodyCode =>
      '验证码：%content%\n来源：%appName%(%packageName%)\n时间：%time%';

  @override
  String get emailPresetBodyMinimal => '%appName%：%title%\n%content%';

  @override
  String get channelTypeFeishuApp => '飞书自建应用';

  @override
  String get appChannelGuideEntry => '首次接入？请点击卡片右上角的「?」查看参数获取步骤';

  @override
  String get appChannelGuideOpen => '查看接入步骤';

  @override
  String get appChannelGuideTitleWecom => '企业微信自建应用 · 接入步骤';

  @override
  String get appChannelGuideTitleFeishu => '飞书自建应用 · 接入步骤';

  @override
  String get appChannelGuidePrepWecom =>
      '前置条件：需要企业微信管理员（或应用管理员）权限，并已在管理后台创建自建应用。';

  @override
  String get appChannelGuidePrepFeishu =>
      '前置条件：需要飞书开放平台开发者权限（可创建企业自建应用），发布版本需企业管理员审批。';

  @override
  String get appChannelGuideWecomS1 => '获取企业 ID（corpid）';

  @override
  String get appChannelGuideWecomS1Desc =>
      '管理后台 work.weixin.qq.com →「我的企业」→「企业信息」→ 滚动至底部复制「企业 ID」。';

  @override
  String get appChannelGuideWecomS2 => '创建自建应用';

  @override
  String get appChannelGuideWecomS2Desc =>
      '「应用管理」→「应用」→「自建」→「创建应用」，填写名称与图标后创建。';

  @override
  String get appChannelGuideWecomS3 => '获取 AgentId 与 Secret';

  @override
  String get appChannelGuideWecomS3Desc =>
      '进入刚创建的应用：顶部显示「AgentId」（纯数字，对应本软件的 agentid）；点击「Secret」旁的「查看」，按提示发送至企业微信后复制该密钥（corpsecret，对应本软件的密钥字段）。';

  @override
  String get appChannelGuideWecomS4 => '设置可见范围（接收人）';

  @override
  String get appChannelGuideWecomS4Desc =>
      '应用详情 →「可见范围」添加需要接收推送的成员/部门。本应用中「接收人」留空即推送至全部可见成员（@all），也可填成员账号（多个用 | 分隔）。';

  @override
  String get appChannelGuideWecomS5 => '（可选）配置企业可信 IP';

  @override
  String get appChannelGuideWecomS5Desc =>
      '若企业开启了「企业可信 IP」限制：应用详情 →「开发者接口」→「企业可信 IP」添加手机的出口 IP；未开启则跳过。';

  @override
  String get appChannelGuideWecomS6 => '填入软件并测试';

  @override
  String get appChannelGuideWecomS6Desc =>
      '在企业 ID / agentid / 密钥 三处填入上述值，点击卡片内「测试」按钮确认可收到消息后保存。';

  @override
  String get appChannelGuideFeishuS1 => '创建企业自建应用';

  @override
  String get appChannelGuideFeishuS1Desc =>
      '打开 open.feishu.cn「开发者后台」→「创建企业自建应用」，填写名称、描述与图标。';

  @override
  String get appChannelGuideFeishuS2 => '获取 App ID 与 App Secret';

  @override
  String get appChannelGuideFeishuS2Desc =>
      '应用详情 →「凭证与基础信息」→ 复制「App ID」与「App Secret」。';

  @override
  String get appChannelGuideFeishuS3 => '开通消息权限';

  @override
  String get appChannelGuideFeishuS3Desc =>
      '「权限管理」中搜索并开通 im:message（发送单聊消息）与 im:message:send_as_bot（以应用身份发消息）权限。';

  @override
  String get appChannelGuideFeishuS4 => '创建版本并发布';

  @override
  String get appChannelGuideFeishuS4Desc =>
      '「版本管理与发布」→「创建版本」→ 申请发布；经企业管理员审批通过后权限才会生效（未发布时推送会失败）。';

  @override
  String get appChannelGuideFeishuS5 => '获取接收人 ID';

  @override
  String get appChannelGuideFeishuS5Desc =>
      'receive_id_type 选择 chat_id（群）或 open_id（用户）。群 ID 可用「API 调试台」调用 im/v1/chats 获取；用户 open_id 可在通讯录成员详情或通过调试台获取。';

  @override
  String get appChannelGuideFeishuS6 => '填入软件并测试';

  @override
  String get appChannelGuideFeishuS6Desc =>
      '填入 App ID / App Secret / 接收人类型 / 接收人 ID，点击卡片内「测试」按钮确认可收到消息后保存。';

  @override
  String get appChannelGuideNoteTitle => '注意事项';

  @override
  String get appChannelGuideNote1 => 'Secret 通常只在创建时可查看，请妥善保存；软件内该字段加密存储。';

  @override
  String get appChannelGuideNote2 => '私有化部署：把「API 地址」改为你的部署地址（留空则使用官方地址）。';

  @override
  String get appChannelGuideNote3 =>
      '推送失败常见原因：权限未开通 / 应用版本未发布 / 接收人不在可见范围 / Secret 或接收人 ID 填错。';

  @override
  String get appChannelGuideNote4 =>
      '自建应用通道与 Webhook 通道互不影响，可同时启用；推送结果与失败重试与 Webhook 一致。';

  @override
  String get appChannelGuideClose => '了解';

  @override
  String get appChannelGuideNote5 =>
      '自定义 API 地址须使用 HTTPS（明文 http 会被系统拒绝）；自签名证书不受系统信任会连接失败——请使用正式证书，或留空以使用官方地址。';

  @override
  String get textMenuCopy => '复制';

  @override
  String get textMenuPaste => '粘贴';

  @override
  String get textMenuCut => '剪切';

  @override
  String get textMenuSelectAll => '全选';

  @override
  String get batteryTempAbove => '电池温度';

  @override
  String get deviceTempAbove => '设备温度';

  @override
  String get screenTempAbove => '屏幕温度';

  @override
  String ruleBatteryTempAbove(int value) {
    return '电池温度达到$value℃';
  }

  @override
  String ruleDeviceTempAbove(int value) {
    return '设备温度达到$value℃';
  }

  @override
  String ruleScreenTempAbove(int value) {
    return '屏幕温度达到$value℃';
  }

  @override
  String get tempThreshold => '温度阈值（℃）';

  @override
  String get temperatureTitle => '温度推送';

  @override
  String get noRules => '暂无温度规则，点击右上角 + 添加';

  @override
  String get disable => '停用';

  @override
  String get temperatureNotifyEnabled => '温度推送通知';

  @override
  String get textMenuShare => '分享';

  @override
  String offlineCacheDropped(int n) {
    return '离线期间缓存已满，$n 条最旧通知没能进历史记录';
  }

  @override
  String get fnthinkPush => '幻念推送';

  @override
  String get fnthinkSettingsTitle => '幻念推送设置';

  @override
  String get fnthinkReceive => '接收推送';

  @override
  String get fnthinkReceiveDesc => '开启后才会从服务器收取消息；关闭后既不发送也不接收';

  @override
  String get fnthinkChannelDisclosure =>
      '收到的推送是否响铃、振动或显示横幅，由系统通知设置中的「幻念推送 · 收件」渠道决定。本机已按最高档创建该渠道：重要性为紧急（显示横幅）、声音为系统默认通知音、振动已开启。部分厂商系统（如小米）在该层之上另有按应用管理的悬浮窗与锁屏开关，需在系统设置中核对。';

  @override
  String get fnthinkOpenChannelSettings => '打开系统渠道设置';

  @override
  String get fnthinkConsentTitle => '允许通知内容经服务器中转？';

  @override
  String get fnthinkConsentMsg =>
      '① 不用幻念推送：全部逻辑在本机完成，通知内容不经过任何服务器。\n② 只用本软件转发通知：同样不经过服务器，服务器不收集任何通知内容。\n③ 使用幻念推送：消息需经服务器中转才能送到这台手机 —— 未送达期间正文在服务端加密暂存，最长 7 天，送达或到期立即删除；配对口令与身份私钥不上传，审计只保存元数据（不含正文）。';

  @override
  String get fnthinkConsentAgree => '我已了解并同意';

  @override
  String get fnthinkConsentGranted => '已同意内容经服务器中转';

  @override
  String get fnthinkConsentPending => '尚未同意中转：经服务器的收发均已停止';

  @override
  String get fnthinkConsentNotGranted => '本机尚未同意内容经服务器中转，本次操作未执行';

  @override
  String get fnthinkRelayConsentSection => '经服务器中转';

  @override
  String get fnthinkConsentRevoke => '撤销同意';

  @override
  String get fnthinkConsentRevokeTitle => '要撤销「经服务器中转」的同意吗？';

  @override
  String get fnthinkConsentRevokeMsg =>
      '撤销后，以下功能立即停止：经服务器的收发（收货循环下一轮起中断）、远程控制、接入端点的增/改/删、发起与批准配对、幻念通道的创建/启用与发送、以及携带正文的测试。非浸入探针不受影响（仅读取能力级，不触发实际投递）。配对名单、接入端点、幻念通道配置、收发历史与配对记录不会删除。恢复需重新完成同意流程';

  @override
  String get fnthinkConsentRevokeDone => '已撤销：经服务器的收发与远程控制均不可用，配置与历史记录未删除。';

  @override
  String get fnthinkConsentGateTitle => '此操作需先将内容交由服务器中转';

  @override
  String fnthinkConsentGateMsg(Object action) {
    return '「$action」须先获得「内容经服务器中转」授权：幻念收发、接入端点管理、配对关系与通道发送均经中转服务器处理，使用前须先行同意。授权入口位于「幻念推送 → 接收推送」页（授权前可阅读完整说明）。完成授权后请返回此处，再次点击即可继续。';
  }

  @override
  String get fnthinkConsentGateGo => '前往该页授权';

  @override
  String get fnthinkConsentGateThisStep => '本操作';

  @override
  String get fnthinkSendTargetGoPair => '前往配对';

  @override
  String get fnthinkSendTargetTitle => '发送目标';

  @override
  String get fnthinkSendTargetDevices => '已配对的设备';

  @override
  String get fnthinkSendTargetNoPeer =>
      '本机尚未配对任何设备，请先在「设备配对」页完成配对，或在下方选择一条 Webhook 通道。';

  @override
  String get fnthinkSendTargetWebhooks => 'Webhook 通道';

  @override
  String get fnthinkSendTargetWebhookEmpty =>
      '尚无已启用的 Webhook 通道，请在「幻念通道」页创建一条（填写接入端点的推送地址并保持启用）。';

  @override
  String get fnthinkSendTargetWebhookOnlyForNotice =>
      '远程指令只能发送至已配对设备；Webhook 通道没有配对关系，也没有档位授权。如需发送至通道，请切换回「一条通知」。';

  @override
  String get fnthinkSendNoticeVsCommand =>
      '「一条通知」是让对端查看一段内容（无需任何授权，也不执行动作）；「一条远程指令」是让对端执行一个动作（需要配对关系与档位授权，最高档位还需通过延时确认）。';

  @override
  String get fnthinkHubSendDesc => '发送至已配对设备，或发送至 Webhook 通道；与「远程指令」不属于同一层级';

  @override
  String get fnthinkHealthNever => '协议面未知：暂无协议请求读数';

  @override
  String get fnthinkHealthReachable => '协议面就绪：最近一次幻念请求成功';

  @override
  String get fnthinkHealthUnreachable => '协议面不可用：最近一次幻念请求失败';

  @override
  String get fnthinkPollGatewayTimeout => '网关超时（源站 25 秒内没有响应）';

  @override
  String get fnthinkPollRoundInProgress => '上一轮还在跑，本次跳过';

  @override
  String fnthinkPollGatewayUnavailable(String code) {
    return '网关暂时不可用（HTTP $code）';
  }

  @override
  String get fnthinkReachabilityLabel => '服务可达';

  @override
  String get fnthinkProtocolLabel => '协议面';

  @override
  String get fnthinkServerVersionLabel => '服务端版本';

  @override
  String fnthinkServerVersionMatch(String version, int files) {
    return '$version · $files 个文件一致';
  }

  @override
  String fnthinkServerVersionDrift(String version, int count) {
    return '$version · 与清单不符 $count 个文件';
  }

  @override
  String get fnthinkServerVersionUnknown => '未知（旧服务端或清单缺失）';

  @override
  String fnthinkReachabilityOk(int n, String ago) {
    return '可达 · $n ms（$ago）';
  }

  @override
  String fnthinkReachabilityFailed(String ago) {
    return '不可达（$ago）';
  }

  @override
  String fnthinkReachabilityStale(String ago) {
    return '上次探测于 $ago，当前未知';
  }

  @override
  String get fnthinkReachabilityNever => '尚未探测';

  @override
  String fnthinkProtocolReadyShort(String ago) {
    return '就绪 · 最近一次幻念请求成功（$ago）';
  }

  @override
  String fnthinkProtocolFailedShort(String ago) {
    return '不可用 · 最近一次幻念请求失败（$ago）';
  }

  @override
  String fnthinkProtocolStale(String ago) {
    return '上次成功于 $ago，当前未知';
  }

  @override
  String get fnthinkProtocolNever => '未知 · 暂无协议请求读数';

  @override
  String get fnthinkProtocolUnverified => '未验证 · 服务有响应，但尚无成功的协议请求';

  @override
  String get fnthinkStatusRunning => '正在收取';

  @override
  String get fnthinkStatusIdle => '当前未运行';

  @override
  String get fnthinkReceiveNow => '立即收取';

  @override
  String get fnthinkReceiveDisabled => '接收功能未开启，本次操作未执行';

  @override
  String get fnthinkReceiveSkipped => '上一轮尚未结束，本轮结果将在其结束后显示';

  @override
  String get fnthinkIdentitySection => '本机身份';

  @override
  String get fnthinkAddressCode => '本机地址码';

  @override
  String get fnthinkAddressCodeNone => '还没生成（第一次挂口令或开始接收时生成）';

  @override
  String get fnthinkCopy => '复制';

  @override
  String get fnthinkCopied => '已复制到剪贴板';

  @override
  String get fnthinkResetCode => '重置地址码';

  @override
  String get fnthinkResetCodeTitle => '更换地址码？';

  @override
  String get fnthinkResetCodeMsg => '本机地址码将在所有对端白名单中立即失效，原有配对关系全部失效，需重新配对。';

  @override
  String get fnthinkResetIdentity => '重置身份';

  @override
  String get fnthinkResetIdentityTitle => '重置本机身份？';

  @override
  String get fnthinkResetIdentityMsg =>
      '本机身份密钥会从系统密钥库删除并重新生成，地址码与配对口令同时作废；所有已配对的对端都需要重新配对。';

  @override
  String get fnthinkResetIdentityFailed => '身份密钥没能删除干净，本次未更换地址码。请重试。';

  @override
  String get fnthinkPairingCode => '配对口令';

  @override
  String get fnthinkPairingNone => '现在没挂出口令';

  @override
  String get fnthinkRevokePairing => '撤掉口令';

  @override
  String get fnthinkArmPairing => '挂出一枚新口令';

  @override
  String fnthinkPairingHeld(String n) {
    return '已挂出 $n';
  }

  @override
  String get fnthinkPairingExpireNote => '是否过期、有没有被用掉都由服务器判，这台手机只负责把它挂出来';

  @override
  String get fnthinkPairingPeersHint => '对端需要以下两项：本机地址码与本次一次性口令';

  @override
  String get fnthinkPairingLifecycleActive => '这一枚看起来还有效：对端现在可以用它配对';

  @override
  String get fnthinkPairingLifecycleConsumed => '这一枚已经用过了：成功配对过一次，它不会再被接受';

  @override
  String get fnthinkPairingLifecycleExpired => '这一枚看起来过期了：请重新生成';

  @override
  String get fnthinkPairingLifecycleNotPublished => '这一枚已失效：服务器没收到它，对端配上不去';

  @override
  String get fnthinkPairingLifecycleUnknown => '这一枚的时限读数不完整（不知道挂了多久/服务器收没收到）';

  @override
  String get fnthinkPairingRegenerate => '重新生成';

  @override
  String get fnthinkIdentityKey => '身份密钥';

  @override
  String get fnthinkKeystoreOn => '由系统密钥库保管';

  @override
  String get fnthinkKeystoreOff => '只存在本机文件（这台设备没有可用的密钥库）';

  @override
  String get fnthinkKeystoreUnknown => '取不到身份 —— 这是身份问题，不是网络问题';

  @override
  String get fnthinkServerSection => '服务器';

  @override
  String get fnthinkHost => '服务地址';

  @override
  String get fnthinkHostEditTitle => '修改服务地址';

  @override
  String get fnthinkHostDesc => '仅填写主机名（可含端口）；scheme 由协议确定，无需填写 https://';

  @override
  String get fnthinkHostReset => '恢复默认';

  @override
  String get fnthinkHostSwitch => '切换服务';

  @override
  String get fnthinkHostProbeNow => '测量延迟';

  @override
  String get fnthinkHostProbing => '正在测量延迟…';

  @override
  String get fnthinkHostRegionInternational => '全球（洛杉矶）';

  @override
  String get fnthinkHostRegionMainland => '中国（成都）';

  @override
  String get fnthinkHostNoCandidates => '协议契约未声明可选的服务地址';

  @override
  String get fnthinkHostUpdateNote => '检查更新使用独立链路，不随此处切换。';

  @override
  String get fnthinkContractVersionMismatch => '服务器上的协议版本较旧，部分消息将无法发送';

  @override
  String get fnthinkContractVersionUnreadable => '无法判断服务器协议版本是否为最新';

  @override
  String get fnthinkBoundary => '开着接收之后，通知内容会经过服务器中转：服务器那一侧看得见消息正文与元数据。';

  @override
  String fnthinkContractUnavailable(String reason) {
    return '无法读取随包协议契约，本页暂时无法修改任何设置：$reason';
  }

  @override
  String get fnthinkDirForwarded => '转发';

  @override
  String get fnthinkDirInbox => '收件（幻念）';

  @override
  String get fnthinkInboxEmpty => '还没有收到过消息';

  @override
  String get fnthinkMessageGoneFromHistory => '这一条已经不在本机的收件历史里（可能被保留策略清掉了）';

  @override
  String get fnthinkInboxEntry => '幻念收件';

  @override
  String fnthinkInboxUnread(int n) {
    return '未读 $n 条';
  }

  @override
  String get fnthinkPairingAcked => '服务器已收到这枚口令，对端现在可以拿它来配';

  @override
  String fnthinkPairingLocalOnly(String reason) {
    return '只有这台设备记下了它，服务器还没收到（$reason）。对端现在扫这串会失败';
  }

  @override
  String get fnthinkPairingAckUnknown => '这台没有问过服务器收没收到 —— 重新挂一枚才能确认';

  @override
  String get fnthinkOutcomeDone => '这一步做完了';

  @override
  String get fnthinkOutcomeFailed => '这一步没做成';

  @override
  String get fnthinkPairRequests => '待你确认的配对请求';

  @override
  String fnthinkPairRequestLine(String peer, String level, String at) {
    return '$peer 请求与本机配对，请求档位为 $level · $at';
  }

  @override
  String get fnthinkPairRefresh => '向服务器查询对端答复';

  @override
  String get fnthinkPairRefreshQuiet => '已向服务器查询，对端暂无新结论';

  @override
  String get fnthinkPairRequestsSent => '本机发起的配对请求';

  @override
  String fnthinkPairSentLine(
    String peer,
    String level,
    String status,
    String at,
  ) {
    return '发送至 $peer · 请求档位 $level · $status · $at';
  }

  @override
  String get fnthinkPairStatePending => '等待对端答复';

  @override
  String get fnthinkPairStateApproved => '对端已同意';

  @override
  String get fnthinkPairStateDenied => '对端已拒绝';

  @override
  String get fnthinkPairStateExpired => '配对口令已过期';

  @override
  String fnthinkPairStateUnknown(String status) {
    return '未知状态：$status';
  }

  @override
  String get fnthinkPairHistoryTitle => '配对历史';

  @override
  String fnthinkPairHistoryWants(String level) {
    return '请求档位 $level';
  }

  @override
  String get fnthinkPairHistoryOutgoing => '本机发起';

  @override
  String get fnthinkPairHistoryIncoming => '对端请求';

  @override
  String get fnthinkPairHistoryManage => '多选';

  @override
  String get fnthinkPairHistorySelectAll => '全选';

  @override
  String get fnthinkPairHistoryDeselectAll => '取消全选';

  @override
  String get fnthinkPairHistorySelectByOutcome => '按结论选择';

  @override
  String get fnthinkPairHistoryDeleteSelected => '删除所选';

  @override
  String get fnthinkPairHistoryClearAll => '全部清空';

  @override
  String get fnthinkPairHistoryDeleteOneTitle => '删除这条配对历史？';

  @override
  String get fnthinkPairHistoryDeleteOneMsg => '将从本机移除这条记录，不影响已配对设备与待确认请求。';

  @override
  String get fnthinkPairHistoryDeleteSelectedTitle => '删除所选的配对历史？';

  @override
  String fnthinkPairHistoryDeleteSelectedMsg(int n) {
    return '将从本机移除所选的 $n 条记录，不影响已配对设备与待确认请求。';
  }

  @override
  String get fnthinkPairHistoryClearAllTitle => '清空全部配对历史？';

  @override
  String fnthinkPairHistoryClearAllMsg(int n) {
    return '将从本机移除全部 $n 条配对历史，不影响已配对设备与待确认请求。';
  }

  @override
  String get fnthinkPairHistoryDeleteFailed => '配对历史删除失败，请稍后重试';

  @override
  String agoMinutes(int n) {
    return '$n 分钟前';
  }

  @override
  String agoHours(int n) {
    return '$n 小时前';
  }

  @override
  String agoSeconds(int n) {
    return '$n 秒前';
  }

  @override
  String fnthinkHubPeersWaiting(int n) {
    return '$n 条待您答复';
  }

  @override
  String fnthinkHubPeersOutgoing(int n) {
    return '$n 条仍在等待对端答复';
  }

  @override
  String fnthinkPairWillGrant(String level) {
    return '本机本次最多可授予 $level；更高档位需在本机确认';
  }

  @override
  String fnthinkPairUnknownLevel(String level) {
    return '对端所报档位「$level」不在本机档位表中，无法同意，仅可拒绝';
  }

  @override
  String get fnthinkPairApprove => '同意';

  @override
  String get fnthinkPairDeny => '拒绝';

  @override
  String get fnthinkPairApproveOutbound => '同意时同时将其设为外发目标';

  @override
  String get fnthinkPairApproveOutboundDesc =>
      '勾选后，本机将立即完成两项：勾选名单项，并创建一条目标为该设备的通道。';

  @override
  String get fnthinkPairChannelIdLabel => '本机哪一条通道（号）';

  @override
  String get fnthinkPairApprovedOneWay =>
      '两台设备现已可互相发送通知：本次确认写入了两段授权，分别保存在被投设备的名单中。尚未完成的是逐项权限：L2 动作与 L3 设置需由对端在其同意界面上自行勾选，本机无法代为操作。';

  @override
  String get fnthinkPairAskTitle => '同意配对？';

  @override
  String fnthinkPairAskMsg(String peer, String level) {
    return '将 $peer 加入本机名单并授予 $level。同意后，该设备可向本机推送消息。';
  }

  @override
  String fnthinkPairApproved(String peer, String level) {
    return '已同意 $peer，服务端记录档位为 $level';
  }

  @override
  String fnthinkPairDenied(String peer) {
    return '已拒绝 $peer';
  }

  @override
  String fnthinkPairKeySwapped(String peer) {
    return '$peer 的地址码上次使用另一把公钥，本机未作任何修改。该设备可能已重建身份，也可能有人冒用该地址码';
  }

  @override
  String fnthinkPairFailed(String reason) {
    return '未获同意：$reason';
  }

  @override
  String get fnthinkPairNoGrantedLevel => '服务端已接受，但未返回记录的档位，本机名单未写入';

  @override
  String get fnthinkPeerStoreUnavailable => '服务端已接受，但本机未接入名单存储，名单未写入';

  @override
  String get fnthinkPeerWriteFailed => '服务端已接受，但本机写入名单失败，名单未写入';

  @override
  String get fnthinkPeersTitle => '设备配对';

  @override
  String get fnthinkSenderDisplayLabel => '收件中发送人的显示方式';

  @override
  String get fnthinkSenderDisplayAliasFirst => '备注优先';

  @override
  String get fnthinkSenderDisplayDeviceName => '设备名';

  @override
  String get fnthinkSenderDisplayBoth => '两者均显示';

  @override
  String get fnthinkHubTitle => '幻念推送';

  @override
  String get fnthinkHubDesc => '发送去向：设备绑定、发起推送与接收设置均位于此区域。';

  @override
  String get fnthinkHubPeersDesc => '显示已配对设备数量，可向设备发送消息，也可撤销指定设备。';

  @override
  String get fnthinkHubReceiveDesc => '接收消息、轮询间隔，以及对端可让本机执行的操作（远程执行），均在此处配置。';

  @override
  String get fnthinkHubSettingsDesc => '本机身份信息（地址码、配对口令、身份密钥），以及所连接的服务器。';

  @override
  String get fnthinkChannelTitle => '幻念通道';

  @override
  String get fnthinkChannelDesc => '本机作为发送方时的转发目标：收到的通知将按此处配置转发。';

  @override
  String get fnthinkPushChannel => '幻念推送通道';

  @override
  String get fnthinkChannelNote =>
      '徽标记录的是最近一次「仅探测/探测并保存」的结果，并非自动探测：幻念通道无法在不打扰对端的情况下判断连通性。';

  @override
  String get fnthinkHubChannelsDesc => '本机作为发送方时的转发目标。';

  @override
  String get fnthinkChannelEmpty => '尚无幻念通道。新建通道后，本机收到的通知将转发至指定目标。';

  @override
  String get fnthinkChannelDeleteAskTitle => '删除此通道？';

  @override
  String fnthinkChannelDeleteAskMsg(Object name) {
    return '删除后，本机将不再向「$name」转发。';
  }

  @override
  String get fnthinkChannelDeleted => '通道已删除';

  @override
  String get fnthinkChannelName => '名称';

  @override
  String get fnthinkChannelNameHint => '为此通道命名';

  @override
  String get fnthinkChannelNameEmpty => '名称不能为空';

  @override
  String get fnthinkChannelTargetKind => '转发目标';

  @override
  String get fnthinkChannelTargetKindDevice => '一台已勾选的设备';

  @override
  String get fnthinkChannelTargetKindWebhook => '一个 Webhook 地址';

  @override
  String get fnthinkChannelTarget => '目标';

  @override
  String get fnthinkChannelTargetEmpty => '目标不能为空';

  @override
  String get fnthinkChannelTargetBadScheme => 'Webhook 目标必须以 https:// 开头';

  @override
  String get fnthinkChannelNoTargetPicked => '尚未勾选任何设备，请先前往「设备配对」勾选一台。';

  @override
  String get fnthinkChannelTargetNotChecked => '此设备尚未勾选为转发目标';

  @override
  String get fnthinkChannelTargetPick => '从名单中选择一台设备';

  @override
  String get fnthinkChannelEnabled => '启用这条通道';

  @override
  String get fnthinkChannelRole => '主备';

  @override
  String get fnthinkChannelProbeOnly => '仅探测';

  @override
  String get fnthinkChannelProbeAndSave => '探测并保存';

  @override
  String get fnthinkChannelProbeUnavailable =>
      'Webhook 目标无法从本页测试（发送实现在原生侧），因此仅保存、不探测。';

  @override
  String get fnthinkChannelProbeWhy => '将实际向对端发送一条消息（此通道族无不打扰对端的探针），对端会收到该消息。';

  @override
  String get fnthinkChannelProbeTitle => '通道测试';

  @override
  String get fnthinkChannelProbeBody => '这是一条从对端设备通道设置中发出的测试消息。';

  @override
  String fnthinkChannelProbeOk(Object ms) {
    return '已发送（$ms 毫秒），徽标记录的就是本次结果。';
  }

  @override
  String get fnthinkChannelProbeRejected => '对端未接受此消息（无报错，但状态不是 accepted）。';

  @override
  String fnthinkChannelProbeFail(Object reason) {
    return '未发送：$reason';
  }

  @override
  String get fnthinkChannelSave => '保存';

  @override
  String get fnthinkChannelSaved => '已保存';

  @override
  String get fnthinkChannelNewTitle => '新建幻念通道';

  @override
  String fnthinkChannelSaveFailed(Object reason) {
    return '没存上：$reason';
  }

  @override
  String get fnthinkPeerForwardToggle => '本机 → 对端 · 可接收本机转发的通知';

  @override
  String get fnthinkPeerForwardChannelMade => '已为对端创建通道，三项条件均已具备';

  @override
  String get fnthinkPeerForwardChannelKept => '已存在通往该对端的通道，未重复创建';

  @override
  String fnthinkPeerPresenceOnline(String ago) {
    return '在线 · 上次收取 $ago';
  }

  @override
  String fnthinkPeerPresenceOffline(String ago) {
    return '离线 · 上次收取 $ago';
  }

  @override
  String get fnthinkPeerPresenceOfflineQueued =>
      '离线只影响到达时间：发给它的消息会排在服务器，等它上线再投。';

  @override
  String get fnthinkPeerPresenceUnknown => '未知 · 还没上过线';

  @override
  String get fnthinkPeerPresenceNotShared => '对方没有共享在线状态';

  @override
  String get fnthinkPeerPresenceLoading => '正在读取对端状态…';

  @override
  String fnthinkPeerPresenceFailed(String reason) {
    return '这次没拿到对端状态（$reason）';
  }

  @override
  String get fnthinkPeerPresenceMissingRoute =>
      '服务器没有对端状态读口（服务端版本较旧）；需要部署新版 server/ 与契约。';

  @override
  String get fnthinkSelfCheck => '自检';

  @override
  String get fnthinkSelfChecking => '自检中…';

  @override
  String get fnthinkSelfCheckPresenceOk => '对端状态读取接口正常';

  @override
  String fnthinkSelfCheckHealth(Object verdict) {
    return '服务可达；契约版本：$verdict';
  }

  @override
  String get fnthinkSelfCheckHealthUnknown => '服务可达；协议契约版本不可读';

  @override
  String get fnthinkPeerForwardHint => '勾选后，本机收到的通知才会转发至该对端。';

  @override
  String fnthinkPeerLine(String level, String at) {
    return '对端 → 本机 · 已授予 $level · $at';
  }

  @override
  String get fnthinkPeersEmpty => '尚未配对任何设备';

  @override
  String fnthinkPeersError(String reason) {
    return '无法读取名单（$reason）；显示失败并不表示没有已配对设备';
  }

  @override
  String get fnthinkPeersBoundary =>
      '此处记录本机已同意的设备。撤销时先由服务器收回授权，本机对应行随后消失；已收到的通知不会被删除。对端授予本机的许可，需由对端自行撤销。';

  @override
  String get fnthinkPeerRevoke => '撤销';

  @override
  String get fnthinkPeerSend => '发送一条';

  @override
  String get fnthinkPeerRename => '改名';

  @override
  String get fnthinkPeerRenameTitle => '为该设备设置名称（仅本机可见）';

  @override
  String fnthinkPeerRenameSaved(String alias) {
    return '名称已改为 $alias';
  }

  @override
  String get fnthinkPeerRenameCleared => '名称已清除';

  @override
  String get fnthinkPeerRenameGone => '该设备已不在名单中';

  @override
  String get fnthinkPeerDetailTitle => '设备详情';

  @override
  String get fnthinkPeerPermissions => '权限';

  @override
  String get fnthinkPeerPermissionsShort => '允许对端在本机执行的操作；修改后请点击保存。';

  @override
  String get fnthinkPeerPermissionsHelp =>
      '本页仅修改「对端 → 本机」方向的授权：保存后服务端立即按新清单判定，本机也同时按新清单放行或拒绝。希望在对方设备上执行的操作，须由对方自行修改。服务器版本较旧时将直接提示无权限修改入口。';

  @override
  String get fnthinkPeerGrantImpact => '允许后，对方可以在这台设备上执行这一项。';

  @override
  String get fnthinkPeerGrantArgumentRequired => '请先填好下面的参数，再开启这一项。';

  @override
  String get fnthinkPeerGrantArgumentInvalid => '参数格式或范围不对，请按提示修改后再开启。';

  @override
  String fnthinkPeerGrantLevelNote(String level) {
    return '档位仍为 $level；本页仅修改逐项清单。';
  }

  @override
  String get fnthinkPeerGrantSave => '保存权限';

  @override
  String get fnthinkPeerGrantNoChange => '无改动';

  @override
  String get fnthinkPeerGrantSaved => '权限已保存；服务端与这台设备都已按新清单执行。';

  @override
  String fnthinkPeerGrantFailed(String reason) {
    return '没保存：$reason';
  }

  @override
  String get fnthinkPeerGrantMissingRoute => '服务器版本旧，没有改权限的入口。先升级服务端，或重新配对。';

  @override
  String get fnthinkPeerGrantNoRelationship => '服务器上已经没有这条配对关系，请重新配对。';

  @override
  String get fnthinkPeerGrantLocalNotWritten =>
      '服务器已按新清单执行，但这台本机的名单没写成；请重新打开这一页确认。';

  @override
  String get fnthinkPairPeer => '与另一台设备配对';

  @override
  String get fnthinkPairPeerTitle => '向该设备发起配对';

  @override
  String get fnthinkPairPeerTargetHint => '对端地址码（那台设备上显示的那一串）';

  @override
  String get fnthinkPairPeerCodeHint => '它刚挂出的一次性口令';

  @override
  String get fnthinkPairPeerCodeNote =>
      '这串口令只活在这一次输入里：这台不留副本、不写日志、不进数据库。关掉这一层就得让对方重新挂一枚。';

  @override
  String fnthinkPairPeerLevelNote(String level) {
    return '这里只列到 $level 为止：更高那一档要在那台设备上本地确认（锁屏或生物认证），远程把它请求过去只会被整条拒。';
  }

  @override
  String get fnthinkPairPeerSubmit => '发过去';

  @override
  String get fnthinkPairPeerIncomplete => '地址码和口令都填了才发得出去';

  @override
  String get fnthinkPairPeerPendingNote =>
      '提交后仅在对端新增一条待确认请求：是否同意由对端决定，本机名单中的对应行将在下一轮收取后出现。';

  @override
  String fnthinkPairPeerSubmitted(String id, String status) {
    return '已发送到服务器，等待对方确认（请求 $id · 状态 $status）。这台还没拿到任何许可。';
  }

  @override
  String get fnthinkPairPeerNotConsented =>
      '这台还没同意过「通知内容经服务器中转」，这一发一个字节都没出去 —— 先到上面翻开同意那一格';

  @override
  String get fnthinkPairPeerNoSignature =>
      '这一发签不出来（本机拿不到那把身份密钥），一个字节都没出去 —— 到上面重置三件套';

  @override
  String get fnthinkPairPeerTransportError =>
      '服务端未在预期窗口内响应。本条指令可能未送达或响应在回途中丢失。请先核对对端的待确认列表后再重试，单枚配对口令仅一次有效';

  @override
  String get fnthinkPairPeerUnsigned => '服务器没认这枚签名：本机身份还没登记，或那把公钥与登记的那枚已经不是同一把';

  @override
  String get fnthinkPairPeerRateLimited => '问得太频繁，这一发被挡回 —— 等一会儿再点一次，连点不会更快';

  @override
  String get fnthinkPairPeerReplayed => '这一发被当成重复提交（nonce 撞了）—— 让对方重新挂一枚口令';

  @override
  String get fnthinkPairPeerNeedsCalibration =>
      '本机时钟与服务器差得太远 —— 先点一次「立即收取」让它校上时，再发这一发';

  @override
  String fnthinkPairPeerFailed(String reason) {
    return '没交上去：$reason';
  }

  @override
  String get fnthinkPairPeerPrefilled => '这两格是刚才那条链接里读出来的，不是你打的 —— 先确认那是你要配的那台';

  @override
  String get fnthinkPairPeerScan => '打开相机扫码';

  @override
  String get fnthinkPairModeManual => '手动输入';

  @override
  String get fnthinkPairModeScan => '扫码配对';

  @override
  String get fnthinkPairShowOwnQr => '展示自己二维码';

  @override
  String get fnthinkPairOwnQrTitle => '本机配对二维码';

  @override
  String get fnthinkPairPeerScanned => '这两格是刚从对端二维码里读出来的，不是你打的 —— 先确认那是你要配的那台';

  @override
  String get fnthinkScanTitle => '扫对端的配对二维码';

  @override
  String get fnthinkScanHint => '把镜头对准另一台设备上显示的配对二维码';

  @override
  String get fnthinkScanRejected => '这张码不是本机的配对二维码，或协议版本对不上 —— 留在此页，换一张再扫';

  @override
  String get fnthinkScanUnavailable => '相机打不开（没有相机或未授权）—— 请返回上一页手动填写';

  @override
  String get fnthinkPairingQrHint => '让对端扫这张码：它带着本机地址码与这枚一次性口令；对端提交后仍要由你在这里确认';

  @override
  String get fnthinkPairLinkRejected =>
      '本机无法使用此链接：该链接不是幻念推送配对链接，或协议版本不匹配。请回到该设备重新生成配对口令后再试';

  @override
  String fnthinkSendSheetTitle(String peer) {
    return '发送至 $peer';
  }

  @override
  String get fnthinkSendTitleHint => '标题（可留空）';

  @override
  String get fnthinkSendBodyHint => '正文';

  @override
  String get fnthinkSendTierLabel => '本次发送内容';

  @override
  String get fnthinkSendTierNotice => '一条通知';

  @override
  String get fnthinkSendTierCommand => '一条远程指令';

  @override
  String get fnthinkSendTierNote => '两档为同一条出站请求的两种载荷；是否执行由对端判定。';

  @override
  String get fnthinkSendNeedsPeer => '尚未选择目标设备';

  @override
  String get fnthinkSendEnvelopeHelpTitle => '标题随正文信封传输';

  @override
  String get fnthinkSendEnvelopeNote =>
      '设备通道的标题随正文信封传输：签名数据中没有独立标题字段，仅端点两种形态具备该字段。收件人看到的标题来自这段正文。';

  @override
  String get fnthinkSendEmptyBody => '正文为空时不发送，对端只会收到空内容';

  @override
  String get fnthinkSendSubmit => '发送';

  @override
  String fnthinkSendSent(String id) {
    return '已提交服务端排队（$id）。送达状态以该设备的回执为准。';
  }

  @override
  String fnthinkSendEvicted(int count) {
    return '另有 $count 条消息因超出每设备上限被移除。';
  }

  @override
  String get fnthinkSendRejectedUnsigned => '签名无法识别：本机身份与服务端记录不一致（可能需要重新配对）';

  @override
  String get fnthinkSendRejectedCapability => '对端拒绝了这一步（回执不含更细的拒绝原因）';

  @override
  String get fnthinkSendReplayed => '触发去重窗口：请稍后重新发送，以免重复触发';

  @override
  String get fnthinkSendNeedsCalibration => '时间未校准：请先执行一次「立即收取」，再发送';

  @override
  String fnthinkSendRateLimited(int seconds) {
    return '本分钟发送次数过多，请在 $seconds 秒后重试';
  }

  @override
  String get fnthinkSendTransportError => '无法连接服务端，本次消息未发送';

  @override
  String get fnthinkSendSigningUnavailable => '本机签名不可用：请在上方重置凭据三件套，或重新配对';

  @override
  String fnthinkSendPrecondition(String reason) {
    return '本机尚未就绪：$reason';
  }

  @override
  String get fnthinkSendBadInput => '正文包含无法发送的字符，本次消息未发送';

  @override
  String get fnthinkSendUnparseable => '服务端已接收但未返回编号，无法追踪本次消息';

  @override
  String get fnthinkSendBoundary =>
      '「发送一条」走设备签名通道，只能发送至名单中的设备；发送成功不等同于送达，仅当该设备实际显示并返回回执后，方可视为送达。';

  @override
  String get fnthinkRevokeAskTitle => '撤销这台设备的推送许可？';

  @override
  String fnthinkRevokeAskMsg(String peer) {
    return '撤销后，$peer 将无法再向本机推送；已收到的通知保留。此次仅终止该方向，本机授予对端的推送权限不受影响（需在对端自行撤销）。此操作需由服务器收回授权，离线时无法完成。';
  }

  @override
  String fnthinkRevoked(String peer) {
    return '已撤销 $peer：该设备此后无法向本机推送';
  }

  @override
  String fnthinkRevokeAlreadyGone(String peer) {
    return '服务器已不存在 $peer 的授权（撤销具有幂等性，目标已达成）';
  }

  @override
  String get fnthinkRevokeStoreUnavailable => '服务器已撤销，但本机未接入名单删除功能，该行仍保留';

  @override
  String get fnthinkRevokeRowRemains => '服务器已撤销，但本机删除该行失败，该行仍保留';

  @override
  String fnthinkRevokeFailed(String reason) {
    return '撤销失败（$reason）；名单中该行仍保留，反映当前实际状态';
  }

  @override
  String get fnthinkEndpointTitle => '接入端点（供 NAS / 脚本使用）';

  @override
  String get fnthinkEndpointWhy =>
      '第三方平台向本机推送通知所用的长期口令。服务端仅保存摘要；下方口令仅在本次显示，离开页面后无法再次查看。';

  @override
  String get fnthinkEndpointEntryDesc => '供 NAS、脚本、监控等外部服务接入的长期口令。多数用户无需修改此项。';

  @override
  String fnthinkEndpointCap(int max) {
    return '本机最多可创建 $max 个端点；达到上限后仅拒绝新建，不会挤占正在使用的端点。';
  }

  @override
  String fnthinkEndpointCountOf(int n, int max) {
    return '本机已有 $n 个端点（上限 $max）。';
  }

  @override
  String get fnthinkEndpointNeverUsed => '从未接收';

  @override
  String fnthinkEndpointLastUsed(String ago) {
    return '上次接收于 $ago';
  }

  @override
  String get fnthinkEndpointLastUsedUnknown => '未报告（对端版本较旧）';

  @override
  String get fnthinkEndpointCreate => '创建端点';

  @override
  String get fnthinkEndpointDefaultName => '在 App 内创建';

  @override
  String fnthinkEndpointId(String id) {
    return '端点 ID：$id';
  }

  @override
  String fnthinkEndpointSecret(String secret) {
    return '口令：$secret';
  }

  @override
  String get fnthinkEndpointOnce => '此口令仅显示一次，请立即复制；此后只能重新创建端点（旧口令无法找回）。';

  @override
  String get fnthinkEndpointTutorial => '调用方式';

  @override
  String get fnthinkEndpointPostWhy => '令牌置于请求头而非 URL，不会出现在反代访问日志中。可直接复制完整请求示例';

  @override
  String get fnthinkEndpointGetWarning =>
      'GET 形态仅用于展示结构：口令位于 URL 路径段，会进入反向代理访问日志。在本站日志脱敏配置完成前，此方式不提供可整行复制的真实口令；如需立即使用，请采用上方的 POST 方式。';

  @override
  String get fnthinkEndpointCopyPushUrl => '复制推送地址';

  @override
  String get fnthinkEndpointPushUrlWhy =>
      '仅需粘贴到其他软件的单个 Webhook 输入框时，此方式将口令放在 URL 最后一段，直接 POST 即可，无需请求头。⚠ 口令进入 URL 后会进入反向代理访问日志；在本站日志脱敏配置完成前，能够发送请求头的客户端应优先使用上方的 Bearer 方式。';

  @override
  String fnthinkEndpointFieldAlias(String title, String body) {
    return '不同平台的字段名存在差异，取第一个非空值：标题依次尝试 $title；正文依次尝试 $body。携带 type／level／item 等字段不影响投递，一律按普通通知处理（令牌仅限投递通知，携带 action／setting 的动作请求将被明确拒绝）。投递目标不可由请求指定 —— 仅限本机接收';
  }

  @override
  String get fnthinkEndpointCopyId => '复制端点 ID';

  @override
  String get fnthinkEndpointCopySecret => '复制口令';

  @override
  String get fnthinkEndpointCopyCommand => '一键复制这条命令';

  @override
  String get fnthinkEndpointCopyHint =>
      '「一键复制」仅在创建（或轮换）后的一段时间内可用：口令只保存在当前页面内存中，离开后返回将无法再填入；如需再次复制，只能轮换口令。';

  @override
  String fnthinkEndpointFailed(String reason) {
    return '端点创建失败（$reason）；服务端未返回口令，因此不存在「已创建但无法复制」的状态。';
  }

  @override
  String get fnthinkEndpointListPending =>
      '尚未查询本机端点数量。「没有」与「尚未查询」含义不同，因此此处不列出任何内容，也不表示没有端点。';

  @override
  String get fnthinkEndpointListRead => '查询本机已创建的端点';

  @override
  String fnthinkEndpointRowNamed(String name, String id) {
    return '「$name」· $id';
  }

  @override
  String fnthinkEndpointRowUnnamed(String id) {
    return '未命名 · $id';
  }

  @override
  String get fnthinkEndpointUsable => '正在接收';

  @override
  String fnthinkEndpointNotUsable(String status) {
    return '已停止接收（服务端记录状态为「$status」）';
  }

  @override
  String get fnthinkEndpointNone => '查询完成：本机名下没有接入端点。如需使用，请点击上方按钮创建。';

  @override
  String fnthinkEndpointListFailed(String reason) {
    return '本次查询失败（$reason）；「查询失败」不等于「没有」，因此此处仍不列出任何内容，也不表示没有端点。';
  }

  @override
  String fnthinkEndpointListCount(int n) {
    return '本机现有 $n 个端点';
  }

  @override
  String get fnthinkEndpointRevoke => '关闭此端点';

  @override
  String get fnthinkEndpointRevokeAskTitle => '关闭此端点？';

  @override
  String fnthinkEndpointRevokeAskMsg(String id) {
    return '关闭「$id」后，持有该口令的调用方将立即被拒绝。口令无法找回：服务端仅保存摘要，如需继续使用须重新创建。';
  }

  @override
  String fnthinkEndpointRevoked(String id) {
    return '已关闭「$id」：该端点不再接收。记录仍保留，列表中可看到其已停止。';
  }

  @override
  String fnthinkEndpointRevokeAlreadyGone(String id) {
    return '「$id」此前已停止接收；本次操作已达到目标，并非失败。';
  }

  @override
  String fnthinkEndpointRevokeFailed(String reason) {
    return '此端点未能关闭（$reason）；它仍在接收，列表显示服务端记录。';
  }

  @override
  String get fnthinkEndpointRotate => '轮换口令';

  @override
  String get fnthinkEndpointRotateAskTitle => '轮换此端点的口令？';

  @override
  String get fnthinkEndpointRotateAskMsg =>
      '轮换后将生成一个新口令，仅显示一次。旧口令可使用至宽限期结束（下方会显示具体时间），此后持有旧口令的调用方将被拒绝。';

  @override
  String fnthinkEndpointRotated(String id) {
    return '已轮换「$id」的口令；新口令仅在上方显示一次。';
  }

  @override
  String fnthinkEndpointRotateGrace(String until) {
    return '旧口令可使用至 $until。';
  }

  @override
  String fnthinkEndpointRotateNotRotated(String id) {
    return '「$id」已停止接收，因此未轮换口令；轮换不会恢复该端点，如需继续使用请重新创建。';
  }

  @override
  String fnthinkEndpointRotateFailed(String reason) {
    return '口令轮换失败（$reason）';
  }

  @override
  String get fnthinkPresenceLive => '后台常驻收取中（长轮询，有消息时立即返回）';

  @override
  String get fnthinkPresenceLiveNoLock => '后台常驻收取中（长轮询，但系统未授予唤醒锁）';

  @override
  String fnthinkPresenceNext(String time, int seconds) {
    return '下次自动唤醒：$time（每 $seconds 秒）';
  }

  @override
  String fnthinkPresenceStreamHealthy(int seconds) {
    return '实时唤醒已连接 · 兜底间隔 $seconds 秒';
  }

  @override
  String fnthinkPresenceNextNoCadence(String time) {
    return '下次自动唤醒：$time（间隔未知）';
  }

  @override
  String fnthinkPresenceBackoff(int minutes, int seconds) {
    return '限流退避中：约 $minutes 分 $seconds 秒后自动重试（本次为一次性退避，非常规间隔）';
  }

  @override
  String get fnthinkPresenceAsleep => '当前未自动运行（开关已关闭，或尚未同意中转）';

  @override
  String get fnthinkPresenceDead => '自动恢复链已中断：本机不再自动唤醒（开关与同意均仍开启）';

  @override
  String get fnthinkPresencePendingFirstRound => '尚未安排首轮收取（刚启动，首轮完成后将自动安排后续轮次）';

  @override
  String get fnthinkPresenceRecover => '立即恢复';

  @override
  String fnthinkLastRoundAt(Object time) {
    return '上次成功收取：$time';
  }

  @override
  String get fnthinkLastRoundNever => '上次成功收取：暂无记录';

  @override
  String fnthinkPersistFailedWarning(int count) {
    return '上一轮有 $count 条幻念消息未能写入本地收件表，可能已丢失；请检查存储空间后重试';
  }

  @override
  String fnthinkPersistQueuedWarning(int count) {
    return '本机仍有 $count 条幻念消息尚未写入收件表，每轮收取开始前将再次尝试写入';
  }

  @override
  String fnthinkPersistAbandonedWarning(int count) {
    return '有 $count 条幻念消息已停止重试（存放超过 24 小时或已尝试 20 次），不会再自动写入收件表';
  }

  @override
  String get fnthinkPersistAbandonedClear => '清除此计数';

  @override
  String fnthinkWorkChain(
    Object fanoutWork,
    Object presenceWork,
    Object queue,
  ) {
    return '后台任务：收取 $presenceWork · 转发 $fanoutWork · 待发 $queue 条';
  }

  @override
  String fnthinkDiagAlarmAt(String time) {
    return '上次闹钟触发：$time';
  }

  @override
  String get fnthinkDiagAlarmNever => '上次闹钟触发：暂无记录';

  @override
  String fnthinkDiagWorkerAt(String result, String time) {
    return '上次后台轮次：$result · $time';
  }

  @override
  String get fnthinkDiagWorkerNever => '上次后台轮次：暂无记录';

  @override
  String fnthinkDiagPollAt(String time, String status) {
    return '上次 poll：$time · $status';
  }

  @override
  String get fnthinkDiagPollNever => '上次 poll：暂无记录';

  @override
  String fnthinkDiagStreamAt(String time) {
    return '上次 SSE 字节：$time';
  }

  @override
  String get fnthinkDiagStreamNever => '上次 SSE 字节：暂无记录';

  @override
  String fnthinkDiagSystem(
    String doze,
    String battery,
    String powerSave,
    String exact,
  ) {
    return '系统：Doze $doze · 电池优化已忽略 $battery · 省电 $powerSave · 精确闹钟 $exact';
  }

  @override
  String get fnthinkDiagYes => '是';

  @override
  String get fnthinkDiagNo => '否';

  @override
  String get fnthinkScreenKeepalive => '锁屏持续接收（耗电增加）';

  @override
  String get fnthinkScreenKeepaliveDesc => '锁屏后仍保持 CPU 唤醒，可更及时收取消息；耗电会明显增加。';

  @override
  String get fnthinkBypassWakeTitle => '旁路唤醒（通知门铃）';

  @override
  String get fnthinkBypassWakeEntryAction => '旁路唤醒设置';

  @override
  String get fnthinkBypassWakeDesc =>
      '选一个能稳定收到消息的应用当「门铃」：它来了符合条件的新通知，只叫醒幻念去服务器取真消息，不转发、不记历史；命中通知会被静默消掉。建议用专用机器人 / 专用主题并填固定关键词。';

  @override
  String get fnthinkBypassWakeAppTitle => '门铃应用';

  @override
  String get fnthinkBypassWakeAppUnset => '未选择';

  @override
  String get fnthinkBypassWakePickApp => '选择应用';

  @override
  String get fnthinkBypassWakeAppGuideTitle => '门铃应用类型与举例';

  @override
  String get fnthinkBypassWakeAppGuideDesc =>
      '应选择能稳定弹出通知、且不会被系统折叠或静音的应用。常见可选类型如下：';

  @override
  String get fnthinkBypassWakeAppTypeMessaging =>
      '即时通讯 / 群机器人：企业微信、钉钉、飞书、Telegram；建议使用专用群或专用机器人。';

  @override
  String get fnthinkBypassWakeAppTypeMail =>
      '邮箱：QQ 邮箱、网易邮箱大师、Gmail；新邮件通知稳定，适合配合转发规则使用。';

  @override
  String get fnthinkBypassWakeAppTypePush => '专用推送工具：Bark、ntfy；仅接收门铃消息，干扰最少。';

  @override
  String get fnthinkBypassWakeAppTypeAvoid =>
      '不建议选择：私人聊天、系统短信或电话、会把多条消息合并成一条通知的应用，容易漏弹通知或无法命中关键词。';

  @override
  String get fnthinkBypassWakeAppTypeCaveat =>
      '部分聊天应用不会把消息正文放入标准通知字段。若关键词始终无法命中，可将关键词留空（按包名唤醒），或改用邮件、群机器人通知。';

  @override
  String get fnthinkBypassWakeKeywordTitle => '门铃关键词（可选）';

  @override
  String get fnthinkBypassWakeKeywordDesc =>
      '只有标题或正文含这个词的通知才叫醒；留空 = 该应用任意通知都算门铃';

  @override
  String get fnthinkBypassWakeReceiveOff => '幻念接收总开关关着，门铃不会触发叫醒。';

  @override
  String get fnthinkBypassWakePrivacy =>
      '只比较包名与关键词，不保存通知内容；门铃消息经门铃 App 及其服务器（不含幻念内容）。';

  @override
  String get fnthinkBypassWakeStatusUnconfigured =>
      '门铃状态：未配置（打开开关并选择门铃应用后开始记录）';

  @override
  String get fnthinkBypassWakeStatusUnavailable => '门铃状态：这一版读不到叫醒记录';

  @override
  String get fnthinkBypassWakeStatusNever => '最近一次门铃叫醒：还没有记录';

  @override
  String fnthinkBypassWakeStatusAt(String time, String result) {
    return '最近一次门铃叫醒：$time · $result';
  }

  @override
  String get fnthinkBypassWakeResultEnqueued => '已排入叫醒';

  @override
  String get fnthinkBypassWakeResultThrottled => '5 秒内重复，已节流跳过';

  @override
  String get fnthinkBypassWakeResultReceiveOff => '幻念接收总开关关着';

  @override
  String get fnthinkBypassWakeResultFailed => '排队失败';

  @override
  String fnthinkDiagScreenLock(String enabled, String held) {
    return '锁屏持续接收：开关 $enabled · 唤醒锁 $held';
  }

  @override
  String get fnthinkExactAlarmMissing => '精确闹钟未授权：后台收取可能延迟。';

  @override
  String get fnthinkBatteryOptMissing => '未忽略电池优化：系统可能限制后台收取。';

  @override
  String get fnthinkGrantNow => '前往授权';

  @override
  String get fnthinkInboxSelfCheckTitle => '通知渠道自检';

  @override
  String get fnthinkInboxSelfCheckOk => '收件渠道配置正常';

  @override
  String get fnthinkInboxIssueNotificationsOff => '系统通知权限已关闭';

  @override
  String get fnthinkInboxIssueChannelMissing => '收件渠道尚未创建（首次收件时将自动创建）';

  @override
  String get fnthinkInboxIssueNotHigh => '渠道已被系统降级（不再显示横幅）';

  @override
  String get fnthinkInboxIssueNoSound => '渠道未设置声音';

  @override
  String get fnthinkInboxIssueNoVibration => '渠道未开启振动';

  @override
  String get fnthinkInboxIssueLockscreen => '锁屏时不显示';

  @override
  String get fnthinkInboxSelfCheckSettings => '系统设置';

  @override
  String get fnthinkInboxSelfCheckRebuild => '重建渠道';

  @override
  String get fnthinkInboxSelfCheckTest => '发送测试通知';

  @override
  String get fnthinkInboxSelfCheckRefresh => '重新自检';

  @override
  String fnthinkInboxSelfCheckRebuilt(Object id) {
    return '已切换至新的高优先级渠道：$id';
  }

  @override
  String get fnthinkInboxSelfCheckTestSent => '测试通知已发出，请查看锁屏以确认响铃与振动';

  @override
  String get fnthinkInboxSelfCheckTestFailed => '测试通知未能发出（请先检查系统通知权限）';

  @override
  String fnthinkRegisterRateLimited(int minutes, int seconds) {
    return '注册被限流，还要等 $minutes 分 $seconds 秒，到点自动重试';
  }

  @override
  String get fnthinkRegisterDayQuota => '今日注册额度已用完，明日恢复；这台会自动重试（不用你手动点）';

  @override
  String get fnthinkReply => '回复';

  @override
  String get fnthinkResend => '重发';

  @override
  String get fnthinkReplySource => '回复源通知';

  @override
  String fnthinkReplySourceHint(String peer) {
    return '这段文字会作为一条 L3 指令发回 $peer，由它的通知栏填进那条通知的快捷回复框。通知已被划掉、或它本来就没有回复框时，对面会回一句失败。';
  }

  @override
  String get fnthinkReplySourceText => '回复内容';

  @override
  String get fnthinkReplySourceNeedsText => '请先写回复内容';

  @override
  String fnthinkReplyTitle(String title) {
    return '回复：$title';
  }

  @override
  String get fnthinkDirSent => '发出（幻念）';

  @override
  String get fnthinkSentEmpty => '还没有发过。这一档只记本机发出去的（对方收到与否要看回执）';

  @override
  String get fnthinkSender => '发送人';

  @override
  String get fnthinkSentAt => '发送时间';

  @override
  String get fnthinkPeerAckedAt => '对端接收时间';

  @override
  String get fnthinkReceivedAt => '接收时间';

  @override
  String get fnthinkRecipient => '收件人';

  @override
  String get l3SettingsSectionTitle => '对端可以请求的系统设置';

  @override
  String get l3SettingsSectionDesc => '本档中的每一项均需在本机手动确认。未授予的项目仍会显示，仅置灰并说明缺失原因。';

  @override
  String get l3StateMissing => '尚未为本机授权';

  @override
  String get l3StateUnreadable => '无法读取本机状态';

  @override
  String get l3StateUnsupported => '本机不支持此项';

  @override
  String get l3ItemAutostart => '自启动（按厂商）';

  @override
  String get l3ItemMonitoring => '通知转发监听';

  @override
  String get l3ItemCollectInbox => '幻念收件开关';

  @override
  String get l3ItemNotificationReply => '回复通知';

  @override
  String get l3NoteAutostart => '系统仅提供各厂商入口，不提供统一读数';

  @override
  String get l3NoteLivesInFnthinkPage => '此开关位于「幻念推送」页';

  @override
  String get updateBlockIntegrityFailed => '更新包校验未通过，已阻止安装';

  @override
  String get updateBlockChecksumMismatch => '更新包完整性校验未通过（校验和不匹配），已阻止安装';

  @override
  String get updateBlockUnverifiable => '无法完成安全性校验，已阻止安装';

  @override
  String get updateFailAllUrls => '所有下载地址均下载失败';

  @override
  String get updateFailDownloaderStart => '无法启动系统下载器';

  @override
  String get updateFailProgressQuery => '获取下载进度失败';

  @override
  String updateFailDownloader(String detail) {
    return '系统下载器下载失败$detail';
  }

  @override
  String updateFailHttpStatus(int code) {
    return '下载失败：HTTP $code';
  }

  @override
  String get updateSizeUnknown => '未知';

  @override
  String get updateNotificationTitle => '通知推送助手更新';

  @override
  String get updateServerTitle => '更新服务器';

  @override
  String get updateServerEntryDesc => '选择检查更新所使用的服务器（中国或全球）';

  @override
  String get updateServerShort => '检查更新与下载安装包所使用的服务器由本页决定，不影响幻念推送的服务地址。';

  @override
  String get updateServerHelpTitle => '两种模式的含义与选择方式';

  @override
  String get updateServerHelpBody =>
      '软件在两台服务器上发布更新：中国服务器为 notice.fnthink.com，全球服务器为 notice.fnthink.top；除域名后缀与 CDN 主机名外，两台的链接逐字一致。首次进入时按网络实测时延选择一台；此后每次打开本页都会分别探测两台。也可切换为手动模式固定某一台，固定后不会自动更改。「自动」表示跟随最近一次实测结果：若不打开本页，仍沿用上次测得的那一台。安装包的实际下载地址由所选服务器自行下发；两台的版本信息分别维护，可能短暂不一致。此时本页会分别列出两台报告的最新版本，供用户判断应切换至哪一台。';

  @override
  String get updateServerModeSection => '选择方式';

  @override
  String get updateServerModeAuto => '自动（按实测时延选择）';

  @override
  String get updateServerModeManual => '手动（固定一台）';

  @override
  String get updateServerListSection => '两台服务器';

  @override
  String get updateRegionMainland => '中国';

  @override
  String get updateRegionInternational => '全球';

  @override
  String get updateServerInUse => '当前用这一台';

  @override
  String get updateServerProbeNow => '立即探测';

  @override
  String get updateServerProbing => '正在探测…';

  @override
  String get updateServerAutoUnprobed => '自动模式尚无实测结果：当前使用默认服务器。';

  @override
  String get updateServerBothDown => '两台服务器均探测失败：暂时使用默认服务器，可稍后重新探测，或手动指定一台。';

  @override
  String get updateServerUnprobed => '尚未探测';

  @override
  String get updateServerNoAnswer => '无响应（网络或域名解析失败）';

  @override
  String updateServerHttpStatus(int code) {
    return '该服务器返回 HTTP $code';
  }

  @override
  String updateServerLatestLine(String version, String build) {
    return '该服务器报告的最新版本：$version+$build';
  }

  @override
  String updateServerCdnLine(String host) {
    return '安装包下载地址：$host';
  }

  @override
  String updateServerCdnMismatch(Object actual, Object expected) {
    return '注意：安装包实际来自 $actual，与本档约定的 $expected 不一致';
  }

  @override
  String get updateServerAnswerEmpty => '连接成功，但该服务器未返回版本信息';

  @override
  String get remoteExecSection => '远程执行';

  @override
  String get remoteExecWhyTitle => '远程执行的安全边界由什么决定';

  @override
  String get remoteExecShort => '他方可让本机执行操作；默认关闭，升级不会自动开启。';

  @override
  String get remoteExecWhy =>
      '他方可让本机执行操作。安全边界由两项决定：指令来自哪条渠道，以及是否携带凭据。开关默认关闭，升级不会替用户作出该决定。';

  @override
  String get remoteExecEnabledOn => '已开启';

  @override
  String get remoteExecEnabledOff => '已关闭';

  @override
  String get remoteExecNeedsCredential => '已开启但未设置任何凭据，高风险（L3）指令将无法进入。';

  @override
  String get remoteExecLocalTriggerSection => '本机通知触发';

  @override
  String get remoteExecLocalTriggerShort => '使选中应用通知正文中的指令在本机执行';

  @override
  String get remoteExecLocalTriggerWhyTitle => '本机通知触发机制说明';

  @override
  String get remoteExecLocalTriggerWhy =>
      '此路径不携带凭据：它读取通知栏正文，因此任何能向自身通知写入文本的应用都可能成为指令来源。开启后，来自下方所选应用且命中白名单关键词的通知，若正文以指令信封开头，将在本机执行（仅限 L2 应用动作，不能执行 L3 系统设置）。默认关闭；关闭不影响已配对设备经幻念推送发来的指令。⚠ 此处「可触发的应用」与「需转发的应用」是两份独立清单：前者决定哪些应用的通知可操作本机，后者决定哪些应用的通知需要转发。';

  @override
  String get remoteExecLocalTriggerOn => '已开启：仍仅限所选应用且命中关键词的通知才可能触发';

  @override
  String get remoteExecLocalTriggerOff => '已关闭：任何通知正文均不会被执行';

  @override
  String get remoteExecLocalTriggerApps => '可触发的应用';

  @override
  String get remoteTriggerFilterTitle => '可触发的应用';

  @override
  String get remoteTriggerAllow => '允许触发';

  @override
  String get remoteTriggerBlock => '禁止触发';

  @override
  String get remoteTriggerAllowModeInfo => '当前模式：允许触发；仅已选应用的通知正文可触发本机远程指令';

  @override
  String remoteTriggerAllowModeSelected(int n) {
    return '已选择 $n 个应用，仅这些应用的通知能触发远程指令';
  }

  @override
  String get remoteTriggerBlockModeInfo => '当前模式：禁止触发；除已选应用外，其余应用的通知均可触发';

  @override
  String remoteTriggerBlockModeSelected(int n) {
    return '已选择 $n 个应用，这些应用的通知不会触发远程指令';
  }

  @override
  String get remoteExecLocalTriggerAllowNone => '允许 0 个应用，任何通知均不会触发';

  @override
  String remoteExecLocalTriggerAllowCount(int count) {
    return '允许 $count 个应用';
  }

  @override
  String remoteExecLocalTriggerBlockCount(int count) {
    return '除 $count 个应用外均可触发';
  }

  @override
  String get remoteExecOpenSettings => '远程执行设置';

  @override
  String get remoteExecSendPage => '远程指令发送';

  @override
  String get remoteExecHistory => '远程执行历史';

  @override
  String get remoteExecDelayTitle => '延时执行';

  @override
  String remoteExecDelayUsingDefault(int seconds) {
    return '本条将在 $seconds 秒后自动执行（协议默认值）';
  }

  @override
  String remoteExecDelayChosen(int seconds) {
    return '本条将在 $seconds 秒后自动执行（自定义值）';
  }

  @override
  String remoteExecDelayRange(int min, int max) {
    return '可设范围 $min–$max 秒，由协议规定，并非本机偏好';
  }

  @override
  String get remoteExecDelayReset => '恢复协议默认值';

  @override
  String remoteExecDelayInvalid(String reason) {
    return '延时设置未生效：$reason';
  }

  @override
  String remoteExecPendingBanner(String item, int seconds) {
    return '远程指令「$item」等 $seconds 秒后自动执行';
  }

  @override
  String get remoteExecCancel => '撤销';

  @override
  String get remoteExecCancelled => '已撤销：那一条不会执行';

  @override
  String get remoteExecCancelTooLate => '已经动手了，撤不回来（动作可能做完了一半）';

  @override
  String get remoteCredWhyTitle => '凭据与设备身份为何是两把不同的密钥';

  @override
  String get remoteCredShort => '此密钥用于授权他方让本机执行操作，与「证明本机身份」所用的密钥不同。';

  @override
  String get remoteCredWhy =>
      '凭据用于授权某一条远程指令，与设备身份是两把不同的密钥：一把证明本机身份，另一把授权他方让本机执行操作。';

  @override
  String get remoteCredKeySection => '高级密钥';

  @override
  String get remoteCredKeyNone => '尚未设置';

  @override
  String get remoteCredKeySetNoFingerprint => '已设置（本机无其指纹，无法辨别具体密钥）';

  @override
  String remoteCredKeySet(String fingerprint) {
    return '已设置，指纹 $fingerprint';
  }

  @override
  String remoteCredKeyMin(int min) {
    return '至少 $min 个字符，由协议规定';
  }

  @override
  String get remoteCredKeyGenerate => '生成密钥';

  @override
  String get remoteCredKeyCustom => '自行设置密钥';

  @override
  String get remoteCredKeyOnce =>
      '此密钥串仅显示一次：请立即保存至仅有你可访问的位置，或当面交付对端设备。关闭本页后，本机仅保留哈希，任何人（包括你本人）都无法再次读取该密钥串。';

  @override
  String get remoteCredKeyReset => '移除此密钥';

  @override
  String get remoteCredKeyResetAsk => '移除后，对端持有的旧密钥将立即失效；须重新生成并当面交付。';

  @override
  String get remoteCredTotpSection => '二步验证码（TOTP）';

  @override
  String get remoteCredTotpNone => '尚未设置';

  @override
  String get remoteCredTotpSet => '已设置';

  @override
  String get remoteCredTotpGenerate => '生成种子';

  @override
  String get remoteCredTotpLink => '添加至验证器 App 的链接';

  @override
  String get remoteCredTotpSecret => '密钥串（也可在验证器 App 中手动输入）';

  @override
  String get remoteCredTotpOnce =>
      '此验证码种子仅显示一次，且仅存在于接收端：请立即录入对端设备的验证器 App，或当面交付对方录入。此后由验证器保管，不经过任何服务器；本机关闭本页后仅保留该种子。';

  @override
  String get remoteCredTotpClear => '移除此种子';

  @override
  String remoteCredProblem(String reason) {
    return '本机的凭据不可用：$reason';
  }

  @override
  String get remoteCredResetAll => '全部重置';

  @override
  String get remoteCredResetAllAsk =>
      '全部重置后，对端持有的高级密钥与验证码种子将立即失效。如需继续远程执行，须重新生成并当面交付。';

  @override
  String get remotePeersReadFailed =>
      '无法读取名单（未能读取数据库中该表）。这不表示「尚未配对设备」，请先查看「设备配对」页。';

  @override
  String get remoteActionListenerStart => '让对面开始监听通知';

  @override
  String get remoteActionListenerStop => '让对面停止监听通知';

  @override
  String get remoteActionChannelToggle => '启停对面某一条推送通道';

  @override
  String get remoteActionBatteryGet => '查询对面设备电量';

  @override
  String get remoteActionTemperatureGet => '查询对面设备温度';

  @override
  String get remoteActionSignalGet => '查询对面设备信号状态';

  @override
  String get remoteActionNetworkGet => '查询对面设备网络状态';

  @override
  String get remoteActionDeviceInfo => '查询对面设备信息';

  @override
  String get remoteActionStorageGet => '查询对面存储与内存';

  @override
  String get remoteActionDeviceStatePush => '让对面立刻回一份设备状态';

  @override
  String get remoteActionNotificationsReport => '让对面回传最近的通知原文';

  @override
  String get remoteActionNotificationReply => '让对面回复一条通知';

  @override
  String get remoteActionAlertRing => '让对面响铃＋震动提醒';

  @override
  String get remoteActionSmsSearch => '让对面按关键词搜短信';

  @override
  String get remoteActionAppLaunch => '让对面打开一个已登记的入口';

  @override
  String get remoteActionCallsSearch => '让对面按关键词搜通话记录';

  @override
  String get remoteActionLocationGet => '让对面立刻定位并回传当前位置';

  @override
  String get remoteActionCameraSnap => '让对面拍一张照片';

  @override
  String get remoteActionContactsSearch => '让对面按关键词搜通讯录';

  @override
  String get fnthinkReadContactsTitle => '通讯录';

  @override
  String get fnthinkReadContactsSubtitle => '允许已配对设备按姓名或号码搜索本机通讯录';

  @override
  String get fnthinkReadContactsDenied =>
      '未获得通讯录权限，该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。';

  @override
  String get fnthinkReadSmsRetentionTitle => '已监听的短信留存';

  @override
  String get fnthinkReadSmsRetentionSubtitle => '允许已配对设备按关键词搜索本机已监听的短信';

  @override
  String get fnthinkReadSmsRetentionDenied => '此项无需系统权限：检索的是本机数据库中的记录';

  @override
  String get fnthinkReadCameraTitle => '拍照';

  @override
  String get fnthinkReadCameraSubtitle =>
      '允许已配对设备让本机拍摄一张照片（照片文件保存在本机，图像随回传消息经中转服务器发回至发起设备；本应用界面须处于开启状态）';

  @override
  String get fnthinkReadCameraDenied =>
      '未获得相机权限，该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。';

  @override
  String get fnthinkPhotoLabel => '照片';

  @override
  String get fnthinkPhotoBroken => '这张照片没能显示出来';

  @override
  String get fnthinkPhotoOmitted => '照片未随本条回传';

  @override
  String get fnthinkReadLocationTitle => '位置';

  @override
  String get fnthinkReadLocationSubtitle =>
      '允许已配对设备在收到指令时立刻获取本机当前位置（经纬度、高度、精度与地址）并回传';

  @override
  String get fnthinkReadLocationDenied =>
      '未获得定位权限（远程读取需在系统设置中将位置权限设为「始终允许」），该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。';

  @override
  String get fnthinkReadPageTitle => '可被远程读取的内容';

  @override
  String get fnthinkReadEntryShort => '对端可读取本机的哪些内容；每一项默认关闭，需单独开启。';

  @override
  String get fnthinkReadWhy => '各项默认关闭：开启某项后，已配对设备方可远程读取（开启时会向系统申请相应权限）。';

  @override
  String get fnthinkReadWhyTitle => '「可被远程读取」的拦截机制';

  @override
  String get fnthinkReadWhyBody =>
      '须同时启用两项开关：① 本页开关：本机持有者的显式决定，默认关闭，可随时变更，关闭后立即生效；② Android 运行时权限：首次使用时申请，可在系统设置中随时修改。仅已配对设备通过远程指令面发起的读取才会生效；读取内容以普通消息形式回传（带回执并进入收件箱），并不授予设备对本机的任意读取权。';

  @override
  String get fnthinkReadCallsTitle => '通话记录';

  @override
  String get fnthinkReadCallsSubtitle => '允许已配对设备按关键词搜索本机通话记录（号码与姓名）';

  @override
  String get fnthinkReadCallsDenied =>
      '未获得通话记录权限，该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。';

  @override
  String get remoteSendCallsKeywordLabel => '搜索词或号码';

  @override
  String get remoteSendCallsKeywordWhy =>
      '仅回传命中的记录（时间／方向／对方／时长）。对端「可被远程读取的内容」中该项关闭时，本次指令不会执行。';

  @override
  String remoteSendNeedsCallsKeyword(int min, int max) {
    return '关键词长度须为 $min–$max 个字符，且不得包含控制字符。';
  }

  @override
  String get fnthinkShortcutsTitle => '可被远程打开的入口';

  @override
  String get fnthinkShortcutsWhy =>
      '对端仅可打开您在此登记的入口：填写名称，再填写用于打开它的目标——该应用自身公开的链接，或本机的「包名/类名」。';

  @override
  String get fnthinkShortcutsEmpty =>
      '尚未登记任何入口：缺少入口时，对端的「打开某个入口」操作将无法匹配名称，不会执行任何动作。';

  @override
  String get fnthinkShortcutsAdd => '新增一条';

  @override
  String get fnthinkShortcutsNameLabel => '名称（对端按此名称调用）';

  @override
  String get fnthinkShortcutsTargetLabel => '目标（链接或包名/类名）';

  @override
  String get fnthinkShortcutsNameInvalid => '名称须为 1–32 个字符，且不得包含控制字符。';

  @override
  String get fnthinkShortcutsTargetInvalid => '目标须为带 scheme 的链接，或「包名/类名」。';

  @override
  String get fnthinkShortcutsDuplicate => '该名称已登记。';

  @override
  String fnthinkShortcutsDeleteAsk(String name) {
    return '删除「$name」后，对端再次按此名称调用将无法打开。是否继续？';
  }

  @override
  String get fnthinkShortcutsBrokenTag => '打不开';

  @override
  String fnthinkShortcutsBrokenExplain(String name) {
    return '「$name」是旧版本登记的入口，系统打不开它；对端按此名称调用会收到「已拒绝」。请删除后重新登记。';
  }

  @override
  String get remoteSettingNotification => '请对面打开「通知监听」权限页';

  @override
  String get remoteSettingExactAlarm => '请对面打开「精确闹钟」权限页';

  @override
  String get remoteSettingBatteryOptimization => '请对面去关掉「电池优化」';

  @override
  String get remoteSettingAutostart => '请对面打开「自启动」（按厂商分流）';

  @override
  String get remoteSettingMonitoring => '开／关对面的通知转发总开关';

  @override
  String get remoteSettingCollectInbox => '开／关对面的幻念收件采集';

  @override
  String get remoteCategoryListening => '监听与转发';

  @override
  String get remoteCategoryChannels => '通道与状态';

  @override
  String get remoteCategorySearch => '查找内容';

  @override
  String get remoteCategoryDevice => '设备动作';

  @override
  String get remoteCategorySystem => '系统与权限';

  @override
  String get remoteCategoryUncategorized => '未分类（这张表还没跟上契约）';

  @override
  String get remoteOutcomePerformed => '这一项本机做完了';

  @override
  String get remoteOutcomeReported => '查到的东西已经送回发起的那一台';

  @override
  String get remoteOutcomeSet => '那一档已经改成对面要的值';

  @override
  String get remoteSendFamilyLabel => '通道族';

  @override
  String get remoteSendChannelIdWhy =>
      '仅此项需手动填写：本机无法查看对端已配置的通道（需协议支持列表查询）。族与开关目标均在下方选择，并按对端可识别的格式拼接。';

  @override
  String get remoteSendWantOn => '设为开启';

  @override
  String get remoteSendWantOff => '设为关闭';

  @override
  String get remoteSendNeedsFamily => '尚未选择通道族。';

  @override
  String get remoteSendNeedsWant => '尚未选择目标开关状态；仅指定「切换」而不指定目标状态时，重复投递会恢复原状。';

  @override
  String get remoteSendLevel => '选择发送档位';

  @override
  String get remoteSendLevelL1 =>
      '基础状态：只读查询对方电量、温度、信号、网络、设备信息与存储；配对即有、无需逐项授权，不执行动作或修改设置';

  @override
  String get remoteSendLevelL2 => '应用动作：仅经幻念推送，凭据可选；只列 L2 应用动作，逐项授权后执行';

  @override
  String get remoteSendLevelL3 => '系统设置：仅经幻念推送，必须携带密钥或二步验证码；默认全关、每次执行需本机确认';

  @override
  String get remoteSendAction => '选择动作';

  @override
  String get remoteSendArgument => '参数（目标通道标识）';

  @override
  String get remoteSendKeyRequired => '高级密钥（本档必填）';

  @override
  String get remoteSendTotpRequired => '二步验证码（本档必填）';

  @override
  String get remoteSendSubmit => '发送';

  @override
  String get remoteSendCancelNote => '取消后不会发送任何数据；本次输入中的凭据也不会带出。';

  @override
  String get remoteSendNeedsCredential => '本档必须携带高级密钥或二步验证码之一；两项均为空时无法发送。';

  @override
  String get remoteSendNeedsArgument => '此项需要参数（目标通道标识），为空时无法发送。';

  @override
  String get remoteSendReportCountLabel => '回传条数';

  @override
  String get remoteSendReportCountWhy =>
      '仅回传以下文字：时间、应用、标题与正文。对端收到的是一条消息，而非设备的读取权限。';

  @override
  String remoteSendNeedsReportCount(int min, int max) {
    return '回传条数必须为 $min–$max 之间的整数。';
  }

  @override
  String get remoteSendSmsKeywordLabel => '搜索关键词';

  @override
  String get remoteSendSmsKeywordWhy =>
      '仅回传命中的消息（时间／号码／正文）。对端的短信监听关闭时，本次指令不会执行。';

  @override
  String remoteSendNeedsSmsKeyword(int min, int max) {
    return '关键词长度须为 $min–$max 个字符，且不得包含控制字符。';
  }

  @override
  String get remoteSendShortcutNameLabel => '打开哪一项';

  @override
  String get remoteSendShortcutNameWhy =>
      '填写对端在本机登记过的名称（本机无法查看该清单）。名称不匹配时，本次指令不会执行。';

  @override
  String remoteSendNeedsShortcutName(int min, int max) {
    return '名称长度须为 $min–$max 个字符，且不得包含控制字符。';
  }

  @override
  String get remoteSendContactsKeywordLabel => '搜索姓名或号码';

  @override
  String get remoteSendContactsKeywordWhy =>
      '仅回传命中的记录（姓名／号码）。对端「可被远程读取的内容」中该项关闭时，本次指令不会执行。';

  @override
  String remoteSendNeedsContactsKeyword(int min, int max) {
    return '姓名或号码长度须为 $min–$max 个字符，且不得包含控制字符。';
  }

  @override
  String get remoteSendStartedNote =>
      '已发出。请等待对端返回「正在执行」与「执行完毕」两条回执，它们将显示在远程执行历史中。';

  @override
  String remoteSendFailed(String reason) {
    return '本次发送未成功：$reason';
  }

  @override
  String remoteSendLevelUnknown(String level) {
    return '档位（$level）不在协议词表中，无法发送。';
  }

  @override
  String get remoteHistoryIn => '收到的指令';

  @override
  String get remoteHistoryOut => '发出的指令';

  @override
  String get remoteHistoryAll => '全部';

  @override
  String get remoteHistoryEmpty => '暂无远程执行记录。';

  @override
  String get fnthinkRemoteCommandRowTitle => '一条远程指令';

  @override
  String get fnthinkRetentionLabel => '收件保留';

  @override
  String get fnthinkRetentionDaysUnit => '天';

  @override
  String get fnthinkRetentionDefault => '默认档';

  @override
  String get fnthinkRetentionPick => '选择档位';

  @override
  String get remoteHistoryPending => '等执行';

  @override
  String get remoteHistoryNoReceipt => '这一轮没拿到回执，状态未知';

  @override
  String get remoteHistoryExecuting => '执行中';

  @override
  String get remoteHistoryDone => '执行完毕';

  @override
  String get remoteHistoryFailed => '没做成';

  @override
  String get remoteHistoryCancelled => '已取消';

  @override
  String remoteHistoryStateUnknown(String state) {
    return '不认得的执行状态（$state）';
  }

  @override
  String remoteHistoryResult(String result) {
    return '结果：$result';
  }

  @override
  String remoteHistoryReason(String reason) {
    return '理由：$reason';
  }

  @override
  String remoteHistoryArgument(String argument) {
    return '参数：$argument';
  }

  @override
  String remoteHistoryFromPeer(String peer) {
    return '来自 $peer';
  }

  @override
  String remoteHistoryToPeer(String peer) {
    return '发给 $peer';
  }

  @override
  String get remoteHistoryLocalTrigger => '由本机应用通知触发（无远端发送方）';

  @override
  String get remoteReasonSwitchOff => '远程执行总开关关着';

  @override
  String get remoteReasonLocalTriggerOff => '本机通知触发那颗开关关着';

  @override
  String get remoteReasonAppNotAllowed => '这条通知来自没被允许触发的那类应用';

  @override
  String get remoteReasonMissingItem => '指令没带要做的那一项';

  @override
  String get remoteReasonConfirmRequired => '这一项要求本机当场确认一次';

  @override
  String remoteReasonNotGranted(String x) {
    return '对端没被授权做这一项：$x';
  }

  @override
  String remoteReasonMissingGrant(String x) {
    return '这一项要先在本机开着：$x';
  }

  @override
  String remoteReasonUnknownAction(String x) {
    return '认不出这个动作：$x';
  }

  @override
  String remoteReasonUnknownSetting(String x) {
    return '认不出这项设置：$x';
  }

  @override
  String remoteReasonUnknownItem(String x) {
    return '授权清单里有一项认不出：$x';
  }

  @override
  String remoteReasonUnknownCeiling(String x) {
    return '对端那一行的档位天花板认不出：$x';
  }

  @override
  String remoteReasonLevel(String x) {
    return '这一档超出对端被授予的范围：$x';
  }

  @override
  String remoteReasonSourceNotAllowed(String x) {
    return '这一档不许从这个来源进来：$x';
  }

  @override
  String get remoteReasonAuthWrong => '凭据不对';

  @override
  String get remoteReasonAuthMissing => '这一档必须带凭据，而这条没带';

  @override
  String get remoteReasonAuthMode => '用的凭据方式协议里没有';

  @override
  String get remoteReasonTerminalState => '这条已经走到终态，状态不再改它';

  @override
  String get remoteReasonIllegalMove => '状态机被要求走一步不允许的转换';

  @override
  String get remoteReasonInterrupted => '这一轮被打断（应用被重启过）';

  @override
  String get remoteReasonNoReceipt => '这一轮没拿到回执，状态未知';

  @override
  String get remoteReasonCancelledByUser => '你在撤销窗口里撤掉了它';

  @override
  String get remoteReasonCancelledStatusBar => '你在状态栏上撤掉了它';

  @override
  String get remoteReasonReportNotSent => '结果报告没发出去';

  @override
  String get remoteReasonReportFailed => '报告这一发没做成';

  @override
  String get remoteReasonSmsDisabled => '短信检索被本机开关关着';

  @override
  String get remoteReasonSmsRefused => '短信读取被拒（对端没给短信权限）';

  @override
  String get remoteReasonSmsFailed => '短信检索没做成';

  @override
  String get remoteReasonCallsDisabled => '通话记录读取被本机开关关着';

  @override
  String get remoteReasonCallsRefused => '通话记录读取被拒（对端没给通话记录权限）';

  @override
  String get remoteReasonCallsFailed => '通话记录检索没做成';

  @override
  String get remoteReasonLocationDisabled => '定位读取被本机开关关着';

  @override
  String get remoteReasonLocationRefused => '定位读取被拒（对端没给定位权限）';

  @override
  String get remoteReasonLocationUnavailable => '对端此刻无法取得定位（未授权、定位服务关闭或位置暂不可用）';

  @override
  String get remoteReasonLocationFailed => '定位没拿到';

  @override
  String get remoteReasonCameraDisabled => '拍照被本机开关关着';

  @override
  String get remoteReasonCameraRefused => '拍照被拒（对端没给相机权限）';

  @override
  String get remoteReasonCameraNoForeground => '对端现在没有可见界面，系统不允许后台拍照';

  @override
  String get remoteReasonCameraFailed => '拍照没成功';

  @override
  String get remoteReasonContactsDisabled => '通讯录读取被本机开关关着';

  @override
  String get remoteReasonContactsRefused => '通讯录读取被拒（对端没给通讯录权限）';

  @override
  String get remoteReasonContactsFailed => '联系人检索没做成';

  @override
  String get remoteReasonAppLaunchUnknownName => '对端没有登记这个应用名';

  @override
  String get remoteReasonAppLaunchRefused => '对端系统拒绝打开这个应用';

  @override
  String get remoteReasonAppLaunchFailed => '对端打开应用时出错了';

  @override
  String get remoteReasonDeviceStateRefused => '设备状态推送被拒';

  @override
  String get remoteReasonAlertRefused => '响铃被拒';

  @override
  String remoteReasonUnmappedAction(String x) {
    return '这个动作还没有执行器：$x';
  }

  @override
  String get remoteReasonListenerStart => '监听没开起来';

  @override
  String get remoteReasonListenerStop => '监听没停下来';

  @override
  String remoteReasonNotApplied(String x) {
    return '这项设置没有真的改变：$x';
  }

  @override
  String remoteReasonThrew(String x) {
    return '执行时抛了异常：$x';
  }

  @override
  String remoteReasonBadArgumentKind(String x) {
    return '这个动作不接受这一类参数：$x';
  }

  @override
  String remoteReasonBadArgumentFormat(String x) {
    return '参数不是 JSON 对象（$x）';
  }

  @override
  String remoteReasonBadArgumentJson(String x) {
    return '参数 JSON 解析失败（$x）';
  }

  @override
  String remoteReasonBadChannelArgument(String x) {
    return '通道那一段参数不对：$x';
  }

  @override
  String remoteReasonBadKeyword(String x) {
    return '关键词那一项不成形：$x';
  }

  @override
  String remoteReasonBadReportCount(String x) {
    return '报告条数不成形：$x';
  }

  @override
  String remoteReasonMissingArgument(String x) {
    return '这一项要带参数：$x';
  }

  @override
  String remoteReasonNoSuchChannel(String x) {
    return '没有这条通道：$x';
  }

  @override
  String remoteReasonUnexpectedArgument(String x) {
    return '这个动作不接受参数：$x';
  }

  @override
  String remoteReasonUnknownTargetWord(String x) {
    return '目标那一段认不出：$x';
  }

  @override
  String remoteReasonUnknown(String x) {
    return '（没有更多原因可读：$x）';
  }

  @override
  String get remoteHistoryCancel => '取消此条';

  @override
  String get remoteHistoryCancelNote => '取消仅对尚未开始执行的记录有效；已开始执行的记录不受此窗口影响。';

  @override
  String get remoteHistoryBoundary =>
      '远程执行历史仅记录本机这一份：收到的与发出的指令均予记录。凭据与指令正文不进入本层，而是随该消息的密文正文传递；回执与留痕各自保存。';

  @override
  String get remoteHistoryBoundaryShort => '本页仅记录本机这一份';

  @override
  String get fnthinkPeersBoundaryShort => '此处记录本机已同意的设备';

  @override
  String get fnthinkPairPeerPendingNoteShort => '提交后仅在对端新增一条待确认请求';

  @override
  String get fnthinkPairApprovedOneWayShort => '双向发送已开通，逐项权限仍需对端自行勾选';

  @override
  String get fnthinkPairLinkRejectedShort => '本机无法使用此链接';

  @override
  String get fnthinkSendNoticeVsCommandShort => '通知：让对端查看内容；指令：让对端执行动作';

  @override
  String get fnthinkSendTargetWebhookOnlyForNoticeShort => '指令仅发送至已配对设备';

  @override
  String get fnthinkSendTargetWebhookEmptyShort => '尚无已启用的 Webhook 通道';

  @override
  String get remoteSendReportCountWhyShort => '仅回传这段文字，不涉及读取权限';

  @override
  String get remoteSendChannelIdWhyShort => '此项需手动填写：本机无法查看对端通道';

  @override
  String get fnthinkEndpointWhyShort => '接入端点：供第三方平台向本机推送通知';

  @override
  String get fnthinkEndpointListPendingShort => '尚未查询本机端点数量';

  @override
  String fnthinkEndpointListFailedShort(String reason) {
    return '本次查询失败（$reason）';
  }

  @override
  String get fnthinkShortcutsWhyShort => '对端仅可打开您在此登记的入口';

  @override
  String get fnthinkShortcutsEmptyShort => '尚未登记任何入口';

  @override
  String get remotePeersReadFailedShort => '无法读取名单，并不表示尚未配对设备';

  @override
  String get remoteCredKeyOnceShort => '此密钥串仅显示一次，请立即保存';

  @override
  String get remoteCredTotpOnceShort => '此验证码种子仅显示一次，请立即录入对端验证器';

  @override
  String get fnthinkChannelDisclosureShort => '是否响铃、振动或显示横幅，由系统侧的通知渠道决定';

  @override
  String get fnthinkRemoteTitle => '远程控制';

  @override
  String get fnthinkRemoteNeedsReceive => '请先启用接收：本页功能依赖本机开启幻念接收权限';

  @override
  String get fnthinkRemoteNeedsConsent => '尚未通过同意确认：请前往「接收」页阅读说明并同意';

  @override
  String get fnthinkRemoteNeedsSwitch => '远程执行默认关闭：请进入并开启';

  @override
  String get testerSampleAppName => '微信';

  @override
  String get testerSampleTitle => '张三';

  @override
  String get testerSampleContent => '在吗？';

  @override
  String errorWithDetail(String e) {
    return '出错了：$e';
  }

  @override
  String webhookTestTimeout(int seconds) {
    return '原生端在 $seconds 秒内未返回测试结果';
  }

  @override
  String testerRuleHitSummary(String name, int priority) {
    return '$name（P$priority）';
  }

  @override
  String deviceStateThresholdSummary(int value) {
    return '阈值 $value%';
  }

  @override
  String updateCheckCdnBlocked(int code) {
    return '检查更新被 CDN 拦截（HTTP $code），请稍后重试，或访问 GitHub Releases 手动下载最新版';
  }

  @override
  String updateCheckHttpStatus(int code) {
    return '检查更新失败：服务器返回 HTTP $code';
  }

  @override
  String get inboxMarkAllRead => '一键已读';

  @override
  String get inboxMarkReadAction => '确认已读';

  @override
  String inboxMarkAllConfirmMsg(int n) {
    return '将把收件档里的 $n 条未读标为已读。';
  }

  @override
  String inboxMarkReadDone(int n) {
    return '已标记 $n 条为已读';
  }

  @override
  String get fnthinkAppLabel => '应用';

  @override
  String get remoteReasonSendAccepted => '服务器已受理（还不等于对方收到）';

  @override
  String get remoteReasonSendRejectedUnsigned => '服务器没认下这台设备的签名（要重新登记或配对）';

  @override
  String get remoteReasonSendRejectedCapability =>
      '身份已证明，但对端拒绝了这一步（回执不含更细的拒绝原因）';

  @override
  String get remoteReasonSendReplayed => '同一个 nonce 已经用过（重发要换一个 nonce）';

  @override
  String get remoteReasonSendNeedsCalibration => '本机时间与服务器差得太多（先校准时间再重试）';

  @override
  String get remoteReasonSendRateLimited => '被服务器限流（按提示等一会再试）';

  @override
  String get remoteReasonSendTransportError => '没连上服务器（网络、代理或证书）—— 这一发什么都没发生';

  @override
  String get remoteReasonSendSigningUnavailable => '本机签不出名（Keystore 被拒或没有私钥）';

  @override
  String get remoteReasonSendPreconditionFailed => '本机还没就绪（地址、契约或开关不完整）';

  @override
  String get remoteReasonSendBadInput => '这一条本身发不出去（内容含签名字段分隔符，或类型不在词表）';

  @override
  String get remoteReasonSendUnparseable => '服务器答了，但载荷看不懂（例如“已受理”却没有消息号）';

  @override
  String get remoteReasonTsExpired => '签名时间超出服务器的容差（先学到服务器时间再重签）';

  @override
  String get remoteReasonNonceReplayed => 'nonce 撞上了服务端的去重窗口（换一个 nonce 重签）';

  @override
  String get remoteReasonUnsignedOrUnknown => '签名没被认下，或服务端没有这台设备';

  @override
  String get remoteReasonAcceptedWithoutId => '服务器说收下了，却没给消息号（这一条追不回来）';

  @override
  String remoteReasonSigningFailed(String x) {
    return '本机签不出名（底层异常：$x）';
  }

  @override
  String remoteReasonTransportFailed(String x) {
    return '没连上服务器（底层异常：$x）—— 这一发什么都没发生';
  }

  @override
  String remoteReasonRateLimitFamily(String x) {
    return '被服务器限流（建议等待秒数：$x）';
  }

  @override
  String remoteReasonCapabilityFamily(String x) {
    return '身份已证明，但这一步不被允许（服务端回执：$x）';
  }

  @override
  String remoteReasonUnexpectedStatus(String x) {
    return '服务器回了一个本机没见过的状态码（$x）';
  }

  @override
  String get remoteReasonBizFail => '通道的业务性拒绝（重试不会成功；例如企微 errcode 非 0）';

  @override
  String get remoteReasonHttpFail => '通道回了 HTTP 失败（会当场重试；仍失败则进入重放队列）';

  @override
  String get remoteReasonNetworkFail => '没能连上通道（会当场重试；仍失败则进入重放队列）';

  @override
  String get remoteReasonRateLimitedNative => '通道限流（会按 Retry-After 等待后重试）';

  @override
  String remoteReasonUnknownCode(String code) {
    return '这条我们还没写过说明（原文：$code）';
  }

  @override
  String get remoteReasonHelpTitle => '此条报错说明';

  @override
  String get remoteReasonHelpShort => '报错说明与常见原因';

  @override
  String get remoteReasonHelpIntro => '下面只说明当前这一条报错码；没有写过的码会连同原文一起显示，并提示反馈开发者。';

  @override
  String remoteReasonMissSeen(int n) {
    return '本页有 $n 条理由本机还没写过说明（原文见各行）。';
  }

  @override
  String get whatsNewTitle => '本次更新的内容';

  @override
  String get whatsNewEntry => '更新内容';

  @override
  String get whatsNewEntryDesc => '查看本次更新带来的变化';

  @override
  String get whatsNewEntryEmpty =>
      '本机没有这一版的更新内容记录（侧载安装、或不是通过应用内更新升级的，不会有这份记录）。';

  @override
  String get remoteReasonStageSend => '发送链路';

  @override
  String get remoteReasonStageReceive => '本机接收判定';

  @override
  String get remoteReasonStageDecision => '对端配对与授权判定';

  @override
  String get remoteReasonStageAuth => '凭据校验';

  @override
  String get remoteReasonStageExecute => '目标机执行';

  @override
  String get remoteReasonStageReport => '结果回传';

  @override
  String get remoteReasonStageDelivery => '送达与回执';

  @override
  String get remoteReasonStageState => '状态机与历史';

  @override
  String get remoteReasonStageUnknown => '未知环节';

  @override
  String get remoteReasonAdviceRemoteSettings =>
      '到本机「远程控制 → 远程执行设置」核对远程执行总开关、本机通知触发与可触发的应用清单。';

  @override
  String get remoteReasonAdvicePairing =>
      '到「设备配对」确认这台设备仍在名单里，并在对端设备详情核对档位与逐项授权；必要时重新配对。';

  @override
  String get remoteReasonAdviceArgument => '回到发送页按动作要求重新选择或填写参数后重发。';

  @override
  String get remoteReasonAdviceCredential =>
      '到本机「远程控制 → 远程执行设置」核对或重新生成高级密钥或 TOTP 种子，再把新值带上重发。';

  @override
  String get remoteReasonAdviceCredentialMode =>
      '改用协议列出的凭据方式；若两端版本不一致，先升级两端应用再重试。';

  @override
  String get remoteReasonAdviceVersion => '两端协议版本或动作词表不一致；升级两端应用后重试。';

  @override
  String get remoteReasonAdviceState => '这条记录已经走到终态或不允许再迁移；回到远程历史确认状态，不要重复操作。';

  @override
  String get remoteReasonAdviceRetry => '稍等片刻后重发；若仍失败，检查本机网络与服务地址。';

  @override
  String get remoteReasonAdviceConnection => '检查本机网络与「幻念推送」里的服务地址，确认服务器可达后重试。';

  @override
  String get remoteReasonAdviceCalibration =>
      '先校准本机时间，或在「幻念推送」里执行一次「立即收取」，再重试。';

  @override
  String get remoteReasonAdviceSigning =>
      '到「幻念推送」检查本机身份与凭据是否正常；身份重置或凭据损坏后需要重新配对。';

  @override
  String get remoteReasonAdviceReceipt => '到远程历史查看这一条的后续回执；状态未知时不要连续重发，稍后再查一次。';

  @override
  String get remoteReasonAdviceCancelled => '这条已被撤销，不需要再处理；如仍需要执行，请重新发一条。';

  @override
  String get remoteReasonAdviceExecution =>
      '到对端设备确认该动作依赖的系统权限、功能开关与前台状态（定位/拍照等后台可能被系统拦下）后再重发。';

  @override
  String get remoteReasonAdviceLocalData =>
      '到对端设备确认对应功能/读取开关已打开、所需权限已授予（位置、拍照、通话记录、通讯录在「远程控制 → 可被远程读取的内容」）后再重发。';

  @override
  String get remoteReasonAdviceChannel => '到对端设备确认这条通道存在且启用，再核对通道号后重发。';

  @override
  String get remoteReasonAdviceConfirm => '在对端设备当场确认这一次指令，再查看后续回执。';

  @override
  String get remoteReasonAdviceDelivery =>
      '到远程历史查看这条的后续回执；若是结果报告失败，可在对端确认权限后重新执行。';

  @override
  String get remoteReasonAdviceEndpoint =>
      '到本机「幻念推送 → 接入端点」核对 Webhook 地址与口令，确认是本机服务认可的端点后再重发。';

  @override
  String get remoteReasonAdvicePrecondition => '核对本机服务地址、接入端点与协议资源是否就绪后再重试。';

  @override
  String get remoteReasonAdviceFeedback => '请把原始码反馈给开发者；同时可先核对对端设备状态与网络后重试一次。';

  @override
  String get remoteReasonSendUnpaired => '本机配对名单里没有这台设备（可能已在任一端撤销配对）';

  @override
  String get remoteReasonSendRejectedOther => '对端拒绝了这一步，本机看不到更细的拒绝原因';

  @override
  String remoteReasonSendLevelInsufficient(String x) {
    return '本机记录的对端档位低于本次要用的 $x';
  }

  @override
  String remoteReasonSendItemNotGranted(String x) {
    return '对端未逐项授权这一项，或已撤销配对：$x';
  }

  @override
  String remoteReasonSendUnknownItem(String x) {
    return '动作不在本机协议词表里：$x';
  }

  @override
  String get remoteReasonNotEndpointTarget => '这条 Webhook 地址不是本机服务认可的接入端点';

  @override
  String get remoteReasonContractUnavailable => '读不到协议契约，无法确认这一步是否允许';

  @override
  String remoteReasonEndpointHttp(String x) {
    return '接入端点返回 HTTP $x';
  }

  @override
  String get remoteReasonEndpointRejected => '接入端点拒绝了这条消息（口令不对或没有权限）';

  @override
  String remoteReasonHelpStageLine(String stage) {
    return '发生环节：$stage';
  }

  @override
  String remoteReasonHelpCauseLine(String cause) {
    return '具体原因：$cause';
  }

  @override
  String remoteReasonHelpNextLine(String next) {
    return '下一步：$next';
  }

  @override
  String remoteReasonHelpCodeLine(String code) {
    return '原始码：$code';
  }

  @override
  String get remoteSelfCheckTitle => '发送前自检';

  @override
  String get remoteSelfCheckShort => '检查本机能看到的前置；问题会写清去哪修，能跳的给按钮。';

  @override
  String get remoteSelfCheckRun => '运行自检';

  @override
  String get remoteSelfCheckRerun => '重新检查';

  @override
  String get remoteSelfCheckRunning => '正在检查…';

  @override
  String get remoteSelfCheckReceiveTitle => '本机接收开关';

  @override
  String get remoteSelfCheckReceiveOn => '本机接收总开关已开。';

  @override
  String get remoteSelfCheckReceiveOff => '本机接收总开关关着：不挡这一发发出，但之后收不到对端回执。';

  @override
  String get remoteSelfCheckConsentTitle => '中转同意';

  @override
  String get remoteSelfCheckConsentOn => '已同意通知内容经服务器中转。';

  @override
  String get remoteSelfCheckConsentOff => '尚未同意通知内容经服务器中转；不先同意就无法发送。';

  @override
  String get remoteSelfCheckRemoteSwitchTitle => '远程执行总开关';

  @override
  String get remoteSelfCheckRemoteSwitchOn => '本机远程执行总开关已开。';

  @override
  String get remoteSelfCheckRemoteSwitchOff =>
      '本机远程执行总开关关着：不影响本机发出指令，但别人无法指挥这台设备。';

  @override
  String get remoteSelfCheckLocalTriggerTitle => '本机通知触发与应用白名单';

  @override
  String get remoteSelfCheckLocalTriggerOff =>
      '本机通知触发关着：应用通知不会成为指令来源（不影响本页发送）。';

  @override
  String get remoteSelfCheckLocalTriggerEmpty => '本机通知触发开着，但允许名单为空，等于没有应用能触发。';

  @override
  String remoteSelfCheckLocalTriggerOn(int count) {
    return '本机通知触发已配置（清单 $count 项）。';
  }

  @override
  String get remoteSelfCheckPairingTitle => '配对关系与档位';

  @override
  String get remoteSelfCheckNoPeer => '尚未选择目标设备；请先在「设备配对」选择或完成配对。';

  @override
  String get remoteSelfCheckPeerMissing => '本机配对名单里没有这台设备，可能已在任一端撤销配对。';

  @override
  String get remoteSelfCheckLevelUnknown => '所选档位不在协议词表里，请重新选择档位。';

  @override
  String remoteSelfCheckLevelTooHigh(String peerLevel, String level) {
    return '本机记录的对端档位是 $peerLevel，低于本次要用的 $level；请在对端设备详情确认或提高授权。';
  }

  @override
  String remoteSelfCheckPairingOk(String peer, String level) {
    return '已选中 $peer，本次档位 $level 在本机记录范围内。';
  }

  @override
  String get remoteSelfCheckItemTitle => '动作选择';

  @override
  String remoteSelfCheckItemUnknown(String item) {
    return '动作不在本机协议词表里：$item';
  }

  @override
  String get remoteSelfCheckCredentialTitle => '凭据要求';

  @override
  String get remoteSelfCheckCredentialNeededMissing =>
      '这一档必须带高级密钥或二步验证码；当前两项都没填。';

  @override
  String get remoteSelfCheckCredentialNeededOk =>
      '这一档要求凭据，已填写；对端还需配置对应的密钥或 TOTP 种子。';

  @override
  String get remoteSelfCheckCredentialOptionalEmpty =>
      '这一档不强制凭据；如对端已设凭据，请按对端要求填写。';

  @override
  String get remoteSelfCheckCredentialOptionalOk => '已填写凭据；这一档不强制要求。';

  @override
  String get remoteSelfCheckPresenceTitle => '对端在线状态';

  @override
  String get remoteSelfCheckPresenceOnline => '对端在线。';

  @override
  String get remoteSelfCheckPresenceOffline => '对端当前离线。';

  @override
  String get remoteSelfCheckPresenceUnknown => '对端没有共享在线状态。';

  @override
  String get remoteSelfCheckPresenceUnread => '这次没读到对端在线状态。';

  @override
  String get remoteSelfCheckStillSendable => '仍可发送，未送达部分会在服务端排队或留待回执确认。';

  @override
  String get remoteSelfCheckTargetPermTitle => '目标机所需权限';

  @override
  String get remoteSelfCheckTargetPermUnknown =>
      '协议不提供目标机权限读数：请到对端设备确认动作依赖的系统权限、功能开关与凭据要求。';

  @override
  String get remoteSelfCheckFixReceive => '去接收设置';

  @override
  String get remoteSelfCheckFixConsent => '去同意';

  @override
  String get remoteSelfCheckFixRemote => '去远程控制设置';

  @override
  String get remoteSelfCheckFixLocalTrigger => '去通知触发设置';

  @override
  String get remoteSelfCheckFixWhitelist => '去配置白名单';

  @override
  String get remoteSelfCheckFixPeers => '去设备配对';

  @override
  String get remoteSelfCheckFixPeerDetail => '查看对端详情';

  @override
  String get fnthinkGrantLevelL1Title => 'L1 · 消息与基础状态';

  @override
  String get fnthinkGrantLevelL1Desc =>
      '配对即有：可接收纯文本通知，并只读查询电量、温度、信号、网络、设备信息与存储；不执行动作、不修改设置。';

  @override
  String fnthinkGrantLevelL1Items(String items) {
    return '包含：$items';
  }

  @override
  String get fnthinkGrantLevelL2Title => 'L2 · 应用动作';

  @override
  String get fnthinkGrantLevelL2Desc => '逐项开启；只有勾选并保存的项才会被允许执行。';

  @override
  String get fnthinkGrantLevelL3Title => 'L3 · 系统设置';

  @override
  String get fnthinkGrantLevelL3Desc => '默认全关、逐项开启；每次执行都需要本机确认，并携带凭据。';

  @override
  String get fnthinkReportTitleDeviceState => '设备信息回传';

  @override
  String get fnthinkReportTitleBattery => '电量回传';

  @override
  String get fnthinkReportTitleTemperature => '温度回传';

  @override
  String get fnthinkReportTitleSignal => '信号状态回传';

  @override
  String get fnthinkReportTitleNetwork => '网络状态回传';

  @override
  String get fnthinkReportTitleStorage => '存储与内存回传';

  @override
  String get fnthinkReportSignalCellular => '蜂窝信号';

  @override
  String get fnthinkReportSignalWifi => 'Wi-Fi 信号';

  @override
  String fnthinkReportSignalValue(int dbm, int level) {
    return '$dbm dBm（$level 格）';
  }

  @override
  String get fnthinkReportNetworkValidated => '互联网连通验证';

  @override
  String get fnthinkReportNetworkYes => '通过';

  @override
  String get fnthinkReportNetworkNo => '未通过';

  @override
  String get fnthinkReportNetworkMetered => '按流量计费';

  @override
  String get fnthinkReportNetworkMeteredYes => '是';

  @override
  String get fnthinkReportNetworkMeteredNo => '否';

  @override
  String get fnthinkReportNetworkDown => '下行带宽';

  @override
  String get fnthinkReportNetworkUp => '上行带宽';

  @override
  String fnthinkReportKbps(int kbps) {
    return '$kbps kbps';
  }

  @override
  String get fnthinkReportTitleNotifications => '通知记录回传';

  @override
  String get fnthinkReportTitleSms => '短信搜索回传';

  @override
  String get fnthinkReportTitleCalls => '通话记录回传';

  @override
  String get fnthinkReportTitleContacts => '通讯录搜索回传';

  @override
  String get fnthinkReportTitleLocation => '当前位置回传';

  @override
  String get fnthinkReportTitleCamera => '拍照回传';

  @override
  String fnthinkReportLine(String label, String value) {
    return '$label：$value';
  }

  @override
  String get fnthinkReportLocationLat => '纬度';

  @override
  String get fnthinkReportLocationLon => '经度';

  @override
  String get fnthinkReportLocationAltitude => '高度';

  @override
  String fnthinkReportLocationAltitudeValue(String value) {
    return '$value 米';
  }

  @override
  String get fnthinkReportLocationAccuracy => '精度';

  @override
  String fnthinkReportLocationAccuracyValue(String value) {
    return '±$value 米';
  }

  @override
  String get fnthinkReportLocationAddress => '地址';

  @override
  String get fnthinkReportLocationProvider => '定位来源';

  @override
  String get fnthinkReportLocationProviderNetwork => '网络定位';

  @override
  String get fnthinkReportLocationProviderPassive => '被动定位';

  @override
  String get fnthinkReportLocationProviderFused => '融合定位';

  @override
  String get fnthinkReportLocationTime => '定位时间';

  @override
  String get fnthinkReportLocationLive => '定位方式';

  @override
  String get fnthinkReportLocationLiveCurrent => '收到指令后实时定位';

  @override
  String get fnthinkReportLocationLiveLastKnown => '最近一次已知定位（实时定位未取得）';

  @override
  String get fnthinkReportLocationUnavailableValue => '未提供';

  @override
  String get moduleGuideLabel => '使用引导';

  @override
  String get moduleGuideWhat => '做什么';

  @override
  String get moduleGuideSteps => '关键步骤';

  @override
  String get moduleGuideNote => '注意与下一步';

  @override
  String get moduleGuideOpen => '查看引导';

  @override
  String get moduleGuideDismiss => '知道了';

  @override
  String get moduleGuideNoMore => '不再提示';

  @override
  String get moduleGuideButtonTooltip => '查看本页使用引导';

  @override
  String get moduleGuideRulesWhat => '用规则约束决定哪些通知需要转发，以及满足条件后执行什么动作。';

  @override
  String get moduleGuideChannelsTitle => '通道与通道状态导览';

  @override
  String get moduleGuideChannelsSteps =>
      '1. 在「更多 → 通道」或通知引擎里添加并启用 webhook、自建应用、邮件或幻念通道。\n2. 在通道状态页点「主备设置」，为每条通道选择主通道、备用或不参与。\n3. 下拉刷新重探健康状态，或点「全链路自检」逐条真发测试；手动验证成功后会按通道重置连续失败计数。';

  @override
  String get moduleGuideHomeTitle => '首页导览';

  @override
  String get moduleGuideHomeWhat => '这里集中显示监听与推送状态：大圆按钮一键启停，下方是当前通道与状态摘要。';

  @override
  String get moduleGuideHomeSteps =>
      '1. 确认通知读取权限后，点大圆开启监听与推送。\n2. 看「当前推送通道」核对已启用通道与健康状态。\n3. 点通道卡进入通道状态页，查看探测结果与主备设置。';

  @override
  String get moduleGuideHomeNote =>
      '停止监听不会删除配置；一直不转发时先检查通道状态、权限与保活，再点通道状态页的「全链路自检」。';

  @override
  String get moduleGuideHistoryTitle => '通知历史导览';

  @override
  String get moduleGuideHistoryWhat => '这里按接收、发送与全部方向查看转发记录，支持搜索、筛选与批量操作。';

  @override
  String get moduleGuideHistorySteps =>
      '1. 在顶部搜索框输入关键词，或用右上角筛选按钮按时间与应用过滤。\n2. 左右滑动或点方向芯片切换「已接收 / 已发送 / 全部」。\n3. 点开一条看详情与送达结果；长按或进入多选后可批量补推、标记或删除。';

  @override
  String get moduleGuideHistoryNote => '删除或清理历史不会影响通道配置；补推只针对已保存的记录重新发送。';

  @override
  String get moduleGuideAppFilterTitle => '应用过滤导览';

  @override
  String get moduleGuideAppFilterWhat => '选择哪些应用的通知参与转发：可以只转发选中应用，或屏蔽选中应用。';

  @override
  String get moduleGuideAppFilterSteps =>
      '1. 在顶部选择「仅转发选中应用」或「屏蔽选中应用」。\n2. 搜索应用，或用快捷分组、全选与反选勾选名单。\n3. 点右上角「完成」保存并返回；列表有变化时点刷新按钮重读应用。';

  @override
  String get moduleGuideAppFilterNote =>
      '白名单模式下未选中的应用会被跳过；系统应用默认隐藏，可手动打开显示后再选。';

  @override
  String get moduleGuideKeywordsTitle => '关键词过滤导览';

  @override
  String get moduleGuideKeywordsWhat => '设置关键词白名单与黑名单，对通知文本进行保留或排除。';

  @override
  String get moduleGuideKeywordsSteps =>
      '1. 在「白名单」或「黑名单」分页输入关键词，可一次添加多个。\n2. 点添加并检查词条列表；不需要的词条左滑或删除。\n3. 最后点右上角「保存」应用并返回。';

  @override
  String get moduleGuideKeywordsNote =>
      '关键词只做文本匹配，不替代应用过滤和规则约束；保存后新通知才会按新名单判断。';

  @override
  String get moduleGuidePermissionsTitle => '权限与保活导览';

  @override
  String get moduleGuidePermissionsWhat => '集中检查并申请通知读取、通知显示、电池优化与厂商后台保活权限。';

  @override
  String get moduleGuidePermissionsSteps =>
      '1. 先处理「基础权限」里未开启的项，按提示跳转系统设置。\n2. 按机型查看保活引导，逐一完成自启动、后台运行与电池白名单设置。\n3. 回到本页下拉刷新，确认各项显示「已开启」。';

  @override
  String get moduleGuidePermissionsNote => '权限被系统回收后服务可能停止监听；升级或重启手机后建议回来复查一次。';

  @override
  String get moduleGuideEngineHubTitle => '通知引擎导览';

  @override
  String get moduleGuideEngineHubWhat =>
      '这里是设备状态告警与幻念推送的统一入口，管理电量、温度、设备状态与幻念相关页面。';

  @override
  String get moduleGuideEngineHubSteps =>
      '1. 在电量、温度、设备状态卡片里设置提醒开关与阈值规则。\n2. 在幻念推送分组里进入接收设置、设备配对、通道、远程控制与接入端点。\n3. 用分组顶部的总开关决定设备状态告警是否受关键词约束。';

  @override
  String get moduleGuideEngineHubNote =>
      '温度与设备状态页顶部的预览按钮只用于试跑规则，不会真的发送告警；正式告警需要开启对应提醒开关。';

  @override
  String get moduleGuideFnthinkPairTitle => '幻念配对与设备详情导览';

  @override
  String get moduleGuideFnthinkPairWhat =>
      '管理已配对设备、待处理的配对请求与本机身份；点开一条设备可查看并调整它的权限档位。';

  @override
  String get moduleGuideFnthinkPairSteps =>
      '1. 在本机身份卡里查看地址码与二维码，把身份信息提供给对方发起配对。\n2. 收到请求后在待处理区选择批准或拒绝；发出的请求可在列表中查看状态。\n3. 点已配对设备进入详情页，按 L1 / L2 / L3 档位调整权限并保存。';

  @override
  String get moduleGuideFnthinkPairNote =>
      '配对成功后只获得默认档位；每次调高权限或远程执行前，都要确认对方身份与所需档位。';

  @override
  String get moduleGuideReceiveSettingsTitle => '接收设置导览';

  @override
  String get moduleGuideReceiveSettingsWhat =>
      '控制这台设备是否接收幻念推送，并查看收取状态、同意授权与旁路唤醒设置。';

  @override
  String get moduleGuideReceiveSettingsSteps =>
      '1. 打开「接收推送」总开关；首次使用先完成中转同意门确认。\n2. 查看收取循环与诊断行，确认最近一次收取或轮询是否正常。\n3. 需要锁屏继续收信时，检查后台权限并配置旁路唤醒应用与关键词。';

  @override
  String get moduleGuideReceiveSettingsNote =>
      '关闭接收推送会停止本机收取幻念消息；已存在的远程控制设置不会被删除，但远程链路无法接通。';

  @override
  String get moduleGuideRemoteControlTitle => '远程控制导览';

  @override
  String get moduleGuideRemoteControlWhat =>
      '统一管理本机远程执行凭据与窗口、向对端发送通知或指令，以及查看收发历史。';

  @override
  String get moduleGuideRemoteControlSteps =>
      '1. 先确认接收已开启并通过远程执行前置检查，再进入「远程执行设置」开启总开关、调整延迟窗口并生成或重置高级密钥与 TOTP。\n2. 点「发一条」选择目标设备与通知 / 指令档位，补齐标题与正文后提交；命令档需要先完成发送前自检。\n3. 在「历史」按传入、传出或全部查看回执、失败原因与可撤销状态。';

  @override
  String get moduleGuideRemoteControlNote =>
      '远程执行默认关闭，升级不会自动替你打开；凭据只显示一次，离开页面无法再次查看，必须重新生成。';

  @override
  String get moduleGuideEndpointTitle => '接入端点导览';

  @override
  String get moduleGuideEndpointWhat => '创建并管理外部服务向本机推送内容的接入端点；口令只在创建或轮换后显示一次。';

  @override
  String get moduleGuideEndpointSteps =>
      '1. 点「创建端点」生成入口，立即复制推送地址与口令并妥善保存。\n2. 点「读取我建过的入口」查看哪些端点还在收信、上次使用时间；不再使用的端点及时关闭。\n3. 怀疑口令泄露时点轮换，按提示抄走新口令，并留意旧口令的宽限期截止时间。';

  @override
  String get moduleGuideEndpointNote => '端点口令不会保存到本机或备份；忘记或遗失只能重新创建或轮换。';

  @override
  String get moduleGuideShortcutsTitle => '快捷入口导览';

  @override
  String get moduleGuideShortcutsWhat => '登记本机允许被远程指令打开的应用页面或链接，只列出这里登记过的入口。';

  @override
  String get moduleGuideShortcutsSteps =>
      '1. 点「添加快捷方式」，填写名称并选择或输入目标页面 / 链接。\n2. 保存后检查列表，坏行会标红并给出原因，按提示修正或删除。\n3. 远程端发起打开指令时，只能选择这里的有效条目。';

  @override
  String get moduleGuideShortcutsNote => '新增或修改快捷入口只影响之后的远程打开指令，不会改变已有历史记录。';

  @override
  String get moduleGuideReadCapsTitle => '读取能力导览';

  @override
  String get moduleGuideReadCapsWhat =>
      '逐项决定远程对端可以读取本机的哪些数据：短信、通话、通讯录、定位与拍照等，默认全部关闭。';

  @override
  String get moduleGuideReadCapsSteps =>
      '1. 检查每一项读取能力的说明、所需系统权限与保留策略。\n2. 只为确有必要的一项打开开关，并在系统权限弹窗中授予对应权限。\n3. 定期回来复查，不再需要时立刻关闭开关。';

  @override
  String get moduleGuideReadCapsNote =>
      '未授予系统权限或开关关闭时，远程读取会直接失败并返回原因；打开开关不会自动获得系统权限，需要另行授权。';

  @override
  String get moduleGuideBackupTitle => '备份恢复导览';

  @override
  String get moduleGuideBackupWhat => '加密备份本机配置与数据，或从备份文件恢复；适合换机与定期留档。';

  @override
  String get moduleGuideBackupSteps =>
      '1. 点「创建备份」，设置不少于要求长度的备份密码并选择保存位置。\n2. 恢复时点「选择备份文件」，输入同一密码并选择冲突处理方式。\n3. 恢复完成后按页面提示复查通道连通与权限，再继续使用。';

  @override
  String get moduleGuideBackupNote => '备份密码无法找回；覆盖全部会替换现有数据，仅补齐空缺项不会改动已有配置。';

  @override
  String get moduleGuideStatsTitle => '推送统计导览';

  @override
  String get moduleGuideStatsWhat => '查看今日与累计推送量、按天趋势、送达健康度以及应用维度排行。';

  @override
  String get moduleGuideStatsSteps =>
      '1. 在顶部汇总卡确认今日与累计数量及失败次数。\n2. 往下看每日趋势、送达健康分布与失败原因排行。\n3. 点右上角刷新按钮重新统计；结合通道状态页排查持续失败。';

  @override
  String get moduleGuideStatsNote =>
      '统计来自本机送达记录，清理历史后对应数字会随之减少；没有数据时显示空态而不是零值推断。';

  @override
  String get moduleGuideTemperatureTitle => '温度告警导览';

  @override
  String get moduleGuideTemperatureWhat => '监控电池温度，并按电池、设备或屏幕温度规则在本机发出告警通知。';

  @override
  String get moduleGuideTemperatureSteps =>
      '1. 打开提醒设置里的总开关。\n2. 点右上角「+」新增阈值规则，选择温度类型与触发方向并保存。\n3. 调整规则后先用右上角预览按钮试跑，再下拉刷新当前读数。';

  @override
  String get moduleGuideTemperatureNote =>
      '顶部读数只显示电池温度；预览只验证规则不会真的发送通知，正式告警依赖总开关与规则同时开启。';

  @override
  String get moduleGuideBatteryTitle => '电量告警导览';

  @override
  String get moduleGuideBatteryWhat => '查看当前电量与充电状态，并设置高电量、低电量或指定状态的提醒规则。';

  @override
  String get moduleGuideBatterySteps =>
      '1. 打开提醒设置里的总开关。\n2. 点右上角「+」新增规则，选择触发条件与阈值，填写规则名称。\n3. 保存后检查规则列表；不需要的规则可编辑、复制或删除。';

  @override
  String get moduleGuideBatteryNote =>
      '电量告警由本机触发，默认不受应用过滤与关键词约束；可在通知引擎页打开「设备状态告警同样受约束」让关键词过滤生效。';

  @override
  String get moduleGuideDeviceStateTitle => '设备状态导览';

  @override
  String get moduleGuideDeviceStateWhat => '监控屏幕亮度与网络连接变化，并在跨越阈值或连接状态改变时提醒。';

  @override
  String get moduleGuideDeviceStateSteps =>
      '1. 打开提醒设置里的总开关，确认顶部读数与网络状态可读。\n2. 点右上角「+」新增亮度或网络规则，设置阈值与方向并保存。\n3. 下拉刷新当前读数；点击规则可编辑，左滑或长按可删除。';

  @override
  String get moduleGuideDeviceStateNote =>
      '只有跨过阈值的那一刻才计为一次事件，持续低于阈值不会重复提醒；触发后 30 分钟内同类事件不会再次提醒。';

  @override
  String get moduleGuideNotificationForwardingTitle => '通知转发设置导览';

  @override
  String get moduleGuideNotificationForwardingWhat =>
      '集中控制亮屏时是否转发通知、电话短信转发与短信监听。';

  @override
  String get moduleGuideNotificationForwardingSteps =>
      '1. 打开「亮屏不转发通知」后，普通通知仅在锁屏时转发；锁屏但亮屏仍算锁屏。\n2. 按需打开电话短信转发，并选择 SIM 卡过滤范围。\n3. 需要转发短信时打开短信监听，并按提示授予所需权限。';

  @override
  String get moduleGuideNotificationForwardingNote =>
      '来电与短信是独立链路，不受普通通知的亮屏开关影响；双卡用户可在 SIM 卡过滤里限定来源。';

  @override
  String get moduleGuideBypassWakeTitle => '旁路唤醒导览';

  @override
  String get moduleGuideBypassWakeWhat =>
      '以指定应用的通知作为门铃，收到匹配通知时叫醒幻念从服务器收取真实消息；门铃通知不转发、不记历史，并在匹配后静默消除。';

  @override
  String get moduleGuideBypassWakeSteps =>
      '1. 打开旁路唤醒开关，并确认「接收推送」总开关已开启。\n2. 选择能够稳定送达通知的应用，建议使用专用群机器人、专用邮箱或推送工具。\n3. 按需填写固定关键词，再向门铃应用发送一条测试消息，核对最近一次门铃叫醒记录。\n4. 若关键词无法命中，可留空关键词按包名唤醒，或改用邮件、群机器人通知。';

  @override
  String get moduleGuideBypassWakeNote =>
      '仅比较包名与关键词，不保存通知正文；建议使用专用机器人或专用邮箱，避免使用私人聊天、系统短信或电话作为门铃应用。';

  @override
  String get accountTitle => '账号与设备';

  @override
  String get accountSiteTitle => '账号站点';

  @override
  String get accountSiteCn => '中国站';

  @override
  String get accountSiteGlobal => '全球站';

  @override
  String get accountSiteCustom => '自定义站';

  @override
  String get accountSiteCustomCompact => '自定义';

  @override
  String get accountSiteHint => '各站账号与绑定互不通用；不登录也能继续使用推送、配对与远程控制。';

  @override
  String get accountCustomSiteManage => '自定义站点设置';

  @override
  String get accountCustomSiteTitle => '自定义站点';

  @override
  String get accountCustomSiteDesc =>
      '接入同一套通知推送助手服务端的其他部署。启用后会作为独立站点显示在账号站点首位，账号、绑定与登录会话均与其他站点互不通用。';

  @override
  String get accountCustomSiteUrlLabel => '站点地址';

  @override
  String get accountCustomSiteUrlHint =>
      '例如 account.example.com 或 https://account.example.com';

  @override
  String get accountCustomSiteUrlNote =>
      '仅支持 HTTPS，只需填写站点域名，不要带路径或参数。修改地址或停用会清除该站登录会话与本机绑定。';

  @override
  String get accountCustomSiteEnable => '保存并启用';

  @override
  String get accountCustomSiteUpdate => '保存修改';

  @override
  String get accountCustomSiteDisable => '停用自定义站点';

  @override
  String get accountCustomSiteDisableConfirmTitle => '停用自定义站点？';

  @override
  String get accountCustomSiteDisableConfirmBody =>
      '停用后会退出该站登录并清除本机绑定，保留已填写的站点地址；中国站与全球站不受影响。';

  @override
  String get accountCustomSiteErrorInvalid =>
      '请输入有效的 HTTPS 站点地址，例如 account.example.com（不要带路径、参数或账号信息）';

  @override
  String get accountNotLoggedIn => '未登录';

  @override
  String accountLoggedInAs(String username) {
    return '已登录：$username';
  }

  @override
  String get accountLoginTitle => '登录账号';

  @override
  String get accountIdentifierLabel => '用户名或邮箱';

  @override
  String get accountPasswordLabel => '密码';

  @override
  String get accountLoginButton => '登录';

  @override
  String get accountLoggingIn => '登录中…';

  @override
  String get accountForgotPassword => '忘记密码';

  @override
  String get accountNoAccountHint => '还没有账号？请先在对应站点官网注册并完成邮箱验证，再回来登录。';

  @override
  String get accountCaptchaTitle => '人机验证';

  @override
  String get accountCaptchaRequired => '连续失败后需要先完成人机验证，再提交登录。';

  @override
  String get accountCaptchaButton => '进行人机验证';

  @override
  String get accountCaptchaDone => '人机验证已完成，可以继续提交';

  @override
  String get accountCaptchaFailed => '人机验证未完成，请重试';

  @override
  String get accountTwoFactorTitle => '二步验证';

  @override
  String get accountTwoFactorHint => '输入验证器 App 的 6 位动态码，或使用一枚恢复码。';

  @override
  String get accountTwoFactorLabel => '动态码或恢复码';

  @override
  String get accountTwoFactorButton => '验证并登录';

  @override
  String get accountResendVerification => '重新发送验证邮件';

  @override
  String get accountVerificationSent => '如果该邮箱存在待验证账号，验证邮件已重新发送。';

  @override
  String get accountForgotHint => '输入注册邮箱，我们会发送重置链接；请查收邮件并在官网打开链接完成重置。';

  @override
  String get accountEmailLabel => '邮箱';

  @override
  String get accountSendReset => '发送重置邮件';

  @override
  String get accountResetSent => '如果该邮箱已注册，我们已发送重置邮件，请查收。';

  @override
  String get accountBackToLogin => '返回登录';

  @override
  String get accountMeTitle => '我的账号';

  @override
  String accountEmail(String email) {
    return '邮箱：$email';
  }

  @override
  String get accountTotpOn => '二步验证：已开启';

  @override
  String get accountTotpOff => '二步验证：未开启';

  @override
  String get accountRefresh => '刷新';

  @override
  String get accountLogout => '退出登录';

  @override
  String get accountLogoutConfirmTitle => '退出登录？';

  @override
  String get accountLogoutConfirmBody =>
      '退出后会清除本机保存的账号会话；本机在服务端的绑定保留，下次登录会自动恢复。推送、配对与授权不受影响。';

  @override
  String get accountBindingTitle => '本机绑定';

  @override
  String get accountBindingDesc => '绑定后可在官网个人中心查看本机状态快照；不改设备身份、配对或推送授权。';

  @override
  String accountLocalAddressCode(String code) {
    return '本机地址码：$code';
  }

  @override
  String get accountLocalAddressNone => '本机地址码尚未生成（点击「填入本机地址码」或提交绑定时生成）';

  @override
  String get accountBindAddressLabel => '18 位设备地址码';

  @override
  String get accountBindScan => '扫码填入';

  @override
  String get accountBindFillLocal => '填入本机地址码';

  @override
  String get accountBindAliasLabel => '备注名（可选）';

  @override
  String get accountBindStatusVisible => '向账号显示设备状态';

  @override
  String get accountBindStatusVisibleDesc => '开启后按节奏上报电量、网络、存储等快照；关闭后不上报。';

  @override
  String get accountBindButton => '绑定本机';

  @override
  String get accountRebindButton => '更新绑定设置';

  @override
  String get accountBindingBusy => '处理中…';

  @override
  String accountBoundTo(String username, String site) {
    return '已绑定到 $username（$site）';
  }

  @override
  String accountBoundAlias(String alias) {
    return '备注名：$alias';
  }

  @override
  String get accountUnbind => '解除绑定';

  @override
  String get accountUnbindConfirmTitle => '解除绑定？';

  @override
  String get accountUnbindConfirmBody => '解除后官网将不再显示这台设备；设备身份、配对与推送授权不受影响。';

  @override
  String accountStatusLastReport(String time) {
    return '最近上报：$time';
  }

  @override
  String get accountStatusNotReported => '尚未上报设备状态';

  @override
  String get accountStatusHiddenHint => '已关闭「向账号显示设备状态」，不会上报快照。';

  @override
  String accountStatusError(String error) {
    return '上次上报失败：$error';
  }

  @override
  String get accountBindingHintNeedRegister =>
      '绑定会使用本机 Ed25519 私钥签名；本机需已在幻念推送服务完成设备登记。';

  @override
  String get accountBindMismatchHint => '只能绑定当前这台设备；输入的地址码必须与本机地址码一致。';

  @override
  String get accountBindSuccess => '已绑定本机并开始同步状态';

  @override
  String get accountUnbindSuccess => '已解除绑定';

  @override
  String get accountScanTitle => '扫描设备地址码';

  @override
  String get accountScanHint => '将本机地址码二维码放进取景框';

  @override
  String get accountScanRejected => '不是有效的 18 位设备地址码，请重试';

  @override
  String get accountScanUnavailable => '当前无法使用相机，请返回并手动输入 18 位地址码';

  @override
  String get accountErrorNetwork => '网络不可用或请求超时，请稍后重试';

  @override
  String get accountErrorInvalidCredentials => '用户名、邮箱或密码错误';

  @override
  String get accountErrorCaptchaFailed => '人机验证无效或已过期，请重新验证';

  @override
  String get accountErrorCaptchaUnavailable => '当前站点的人机验证暂不可用，请稍后再试';

  @override
  String get accountErrorTooManyAttempts => '尝试次数过多，请稍后再试';

  @override
  String get accountErrorEmailNotVerified => '邮箱尚未验证，请查收验证邮件';

  @override
  String get accountErrorInvalid2fa => '动态码或恢复码不正确';

  @override
  String get accountErrorChallengeExpired => '验证已过期，请重新登录';

  @override
  String get accountErrorMailNotConfigured => '当前站点尚未配置邮件服务';

  @override
  String get accountErrorInvalidEmail => '邮箱格式不正确';

  @override
  String get accountErrorInvalidAddress => '地址码格式不正确';

  @override
  String get accountErrorLocalMismatch => '只能绑定当前这台设备（输入的地址码与本机不一致）';

  @override
  String get accountErrorInvalidAlias => '备注名过长或包含无效字符';

  @override
  String get accountErrorSigning => '本机签名不可用，请确认设备身份正常';

  @override
  String get accountErrorBoundElsewhere => '该设备已被其他账号绑定';

  @override
  String get accountErrorNotBound => '设备尚未绑定或已解绑';

  @override
  String get accountErrorInvalidSignature => '设备签名校验失败；请确认本机已在幻念推送服务完成设备登记';

  @override
  String get accountErrorNonceReused => '请求重复，请重试';

  @override
  String get accountErrorUnauthorized => '登录已失效，请重新登录';

  @override
  String get accountErrorEncryption => '站点未配置加密密钥，暂不支持二步验证';

  @override
  String get accountBindSameAccountL1 => '同账号快捷 L1';

  @override
  String get accountBindSameAccountL1Desc =>
      '需与本账号发送端完成幻念配对授权。在此基础上，开启后才允许通过官网快捷请求向本机发起只读状态类 L1 指令（L2/L3 永远不行）；不会跳过配对授权。';

  @override
  String get accountBindArchiveEnabled => '网页只读收信';

  @override
  String get accountBindArchiveEnabledDesc =>
      '开启后，本机通知会签名并加密上传到当前站点账号库，登录并完成验证码/TOTP 验证后可在个人中心只读查看。服务端持有解密子钥（非端到端加密）；默认保留 7 天、每账号最多 200 条，实例可调。';

  @override
  String get accountArchiveQueueIdle => '网页归档已开启，通知入库后会自动同步。';

  @override
  String accountArchiveQueuePending(int count) {
    return '有 $count 条归档等待上传。';
  }

  @override
  String accountArchiveQueuePendingError(int count, String code) {
    return '有 $count 条归档等待重试（$code）。';
  }

  @override
  String get accountTrustedSwitchTitle => '设为本账号的可信设备';

  @override
  String get accountTrustedSwitchDesc =>
      '开启后，可在本机批准或拒绝官网上的敏感操作（修改密码、换邮箱、关闭 TOTP、导出数据、注销账号）以及新增可信设备的申请。';

  @override
  String get accountTrustedHint => '请只把你自己的主力设备设为可信设备。';

  @override
  String get accountTrustedEnable => '设为可信';

  @override
  String get accountTrustedDisable => '取消可信';

  @override
  String get accountTrustedConfirmTitle => '设为可信设备？';

  @override
  String get accountTrustedConfirmBody =>
      '首台可信设备需在官网个人中心验证密码（及 TOTP）开通；若账号已有其他可信设备，本次开启会向对方手机发批准请求，批准后方可生效。可信设备可以签批官网上的改密、换邮箱、关闭 TOTP、数据导出与注销操作。';

  @override
  String get accountTrustedDisableConfirmTitle => '取消可信设备？';

  @override
  String get accountTrustedDisableConfirmBody =>
      '取消后本机不再收到官网敏感操作确认，也不能再签批。最后一个可信设备需在官网个人中心验证密码后取消。';

  @override
  String get accountTrustedEnabledInfo => '已设为本账号可信设备';

  @override
  String get accountTrustedDisabledInfo => '已取消可信设备';

  @override
  String get accountTrustApprovalPending =>
      '已向账号下其他可信设备发送开通申请，请在对方手机的「可信设备」待确认列表中批准后，点下方「完成可信开通」。';

  @override
  String get accountTrustRetryButton => '完成可信开通';

  @override
  String get accountErrorTrustGrantNeedsPassword =>
      '首台可信设备需在官网个人中心输入账号密码（及 TOTP）开通，手机端不能仅凭本机签名自行开启。';

  @override
  String get accountErrorTrustRevokeNeedsPassword =>
      '这是最后一个可信设备，取消后官网敏感操作将不再需要设备确认；请在官网个人中心验证密码（及 TOTP）后取消。';

  @override
  String get accountConfirmRefresh => '刷新待确认操作';

  @override
  String get accountConfirmEmpty => '当前没有等待确认的敏感操作。';

  @override
  String get accountConfirmApproveTitle => '批准该操作？';

  @override
  String get accountConfirmRejectTitle => '拒绝该操作？';

  @override
  String get accountConfirmApprove => '批准';

  @override
  String get accountConfirmReject => '拒绝';

  @override
  String get accountConfirmApprovedInfo => '已批准，官网操作可继续';

  @override
  String get accountConfirmRejectedInfo => '已拒绝该操作';

  @override
  String get accountErrorRelayConsent => '本机尚未同意幻念通知中转而无法发送';

  @override
  String get accountErrorTrustedRequired => '仅可信设备可以处理该确认';

  @override
  String get accountErrorConfirmNotPending => '该确认已处理或已过期';

  @override
  String get accountErrorTargetNotAuthorized =>
      '目标设备尚未在幻念配对中授权发送端（快捷 L1 还需目标开启同账号快捷 L1）';

  @override
  String accountErrorGeneric(String code) {
    return '操作失败（$code）';
  }

  @override
  String get privacyAccountTitle => '可选账号体系（默认不启用）';

  @override
  String get privacyAccountContent =>
      '可选账号体系默认不启用；不注册账号不会影响通知转发、幻念推送与远程控制。设备之间仍以设备地址码与 Ed25519 设备身份为主键，账号只作控制面，账号网页会话不能替代设备签名调用幻念数据接口。\n\n每个站点 / 部署实例拥有独立的账号库、密钥、会话与设备绑定，数据互不共享、不互通。官方实例由项目方运营；自部署或第三方实例由部署者运营，其账号库数据、邮件与运维日志由该运营者掌控，请仅使用你信任的实例。\n\n1. 主动注册 / 登录时提交的账号资料\n   - 用户名、邮箱与密码；密码仅保存为 scrypt 哈希，不保存明文\n   - 邮箱验证、找回密码、换绑邮箱等一次性邮件令牌的哈希与有效期（30 分钟）\n   - 可选的二步验证（TOTP）密钥（经服务端 ENCRYPTION_KEY 派生子钥以 AES-256-GCM 加密）与一次性恢复码的 scrypt 哈希\n   - 可选头像（属于可选功能）：默认使用本地生成的首字母头像，不上传任何数据；只有你主动选择图片更换头像时，图片才会先在设备或当前浏览器本地压缩（不超过 256×256、64KB），随后上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存在当前所选站点的服务端账号数据库中（非端到端加密），用于本人在该站点账号下多端展示；不同站点之间不互通；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像\n   - 登录会话：Cookie 名为 fn_account_sid（HttpOnly、SameSite=Lax、Path=/，经 HTTPS 反代时加 Secure，有效期 7 天，不滑动续期）；服务端仅保存令牌哈希、过期与吊销时间、最近活动时间、IP 与 User-Agent。该 Cookie 仅用于维持登录与安全校验，不用于广告或跨站跟踪\n   - 登录风控信息（失败次数与锁定状态）与安全审计记录（事件、时间、IP、User-Agent、必要摘要，不含密码、会话令牌、TOTP 密钥或恢复码明文）；安全审计日志最多保留 90 天\n   - 可选的人机验证：由所选站点配置 Cap（站点自托管）、Cloudflare Turnstile 或 hCaptcha 提供，用于防刷与防重放；第三方组件可能处理 IP、浏览器环境与交互数据\n   - 事务邮件（验证、重发验证、找回 / 重置密码、换绑邮箱确认与旧邮箱通知、登录提醒、归档解锁验证码、注销通知）经该实例配置的 SMTP 服务发送，邮箱地址与邮件内容会交由该 SMTP 服务商投递\n\n2. 设备绑定与状态快照（主动绑定并开启后）\n   - 绑定记录：设备地址码、备注名、角色、是否向账号显示状态、是否开启网页只读收信、绑定时间与来源；同一台设备同一时间只能绑定一个账号\n   - 设备状态快照（仅在开启「向账号显示状态」后按节奏上报）：电量与充电状态、电池温度、信号、网络状态、设备信息、存储与内存；关闭后不再上报新快照，解绑或注销时删除\n\n3. 网页只读收信归档（仅设备显式开启后）\n   - 仅当已绑定账号的设备主动开启「网页只读收信」后，才把通知标题、正文、应用、包名与时间加密上传到所选站点的账号库\n   - 归档载荷以服务端 ENCRYPTION_KEY 经 HKDF 派生的子钥做 AES-256-GCM 静态加密；这不是端到端加密，服务端持有解密子钥，可在你完成解锁验证后解密并只读展示\n   - 网页个人中心需邮箱验证码（10 分钟有效、60 秒重发冷却、连错 5 次锁定 15 分钟）或 TOTP / 恢复码解锁；解锁仅对当前会话生效（有效期 5 分钟至 24 小时可调，默认 15 分钟，解锁后可查看剩余有效期与到期时间并立即刷新）；网页只读，不能发送通知或执行远程控制\n   - 归档默认保留 7 天、每账号最多 200 条；部署实例可配置保留 1–90 天、每账号 1–1000 条，到期自动删除；你也可在网页逐条删除或随时重新锁定\n\n4. 同账号快捷请求与可信设备确认\n   - 网页发起的同账号快捷消息 / L1 快捷请求会保存目标设备、请求内容、执行结果与状态，待执行请求 10 分钟过期，终态记录在 24 小时后清理；实际发送仍由目标设备签名后走幻念数据面\n   - 改密、换绑邮箱、关闭 TOTP、导出数据、注销账号等敏感操作可要求已有可信设备确认；确认摘要、状态与决定方保存至确认过期或终态清理（待确认 5 分钟过期，终态记录 24 小时后清理）\n\n5. 导出、解绑与注销\n   - 个人中心可导出账号数据（需当前密码；启用 TOTP 时还需动态码或恢复码；配置了可信设备时需可信设备确认）：导出账号基本信息、有效设备绑定、可选头像、解密后的归档记录与最近 100 条安全审计（不含 IP / User-Agent，也不含高频状态上报与归档上传事件），以 JSON 文件下载\n   - 个人中心可自助注销账号（需当前密码 + 启用时的 TOTP / 恢复码 + 输入当前用户名确认，必要时经可信设备确认）：事务内删除账号、会话、邮件令牌、二步验证密钥与恢复码、登录风控与挑战、设备绑定、状态快照、归档与解锁状态、可选头像、快捷请求与可信确认记录，并 best-effort 发送注销通知邮件；注销后仅保留最多 90 天的安全审计记录（含事件、时间、IP、User-Agent 与摘要）\n   - 可在个人中心解绑单台设备，解绑会清除该设备的状态快照与归档；注销账号或解绑设备不影响设备自身的通知转发、配对与授权\n   - 卸载应用只清除本机应用数据与本地保存的登录状态，不等于注销账号或删除服务端设备绑定、状态快照与归档；如需删除请先在个人中心解绑设备或注销账号';

  @override
  String get moreAccountGuestSubtitle => '可选功能 · 不登录也能正常推送';

  @override
  String get moreAccountBoundBadge => '已绑定';

  @override
  String get accountAvatarChange => '更换头像';

  @override
  String get accountAvatarReset => '恢复默认';

  @override
  String get accountAvatarResetConfirmTitle => '恢复默认头像？';

  @override
  String get accountAvatarResetConfirmBody =>
      '恢复后将删除自定义头像，所有端都显示用户名首字母默认头像；本机缓存也会一并清理。';

  @override
  String get accountAvatarHint =>
      '支持 JPG/PNG/WebP；选择后会在本机自动压缩到 256×256、64KB 以内再上传，服务端校验并重编码为 JPEG 保存。';

  @override
  String get accountAvatarBusy => '正在处理头像…';

  @override
  String get accountAvatarUpdated => '头像已更新';

  @override
  String get accountAvatarResetDone => '已恢复默认头像';

  @override
  String get accountAvatarInvalid => '头像图片格式无效或已损坏';

  @override
  String get accountAvatarTooLarge => '头像图片过大，无法压缩到 64KB 以内，请换一张更简单的图片';

  @override
  String get accountAvatarNotSet => '尚未设置头像';

  @override
  String get accountAvatarReadFailed => '读取图片失败，请重试';

  @override
  String get accountReportIntervalTitle => '上报频率';

  @override
  String get accountReportIntervalDesc => 'App 存活且开启状态可见时按此间隔上报，可调 30 秒至 60 分钟';

  @override
  String get accountReportIntervalUnitSecond => '秒';

  @override
  String get accountReportIntervalUnitMinute => '分钟';

  @override
  String get accountReportIntervalSave => '保存频率';

  @override
  String get accountReportIntervalSaved => '上报频率已保存并生效';

  @override
  String get accountReportNowButton => '立即上报';

  @override
  String get accountReportNowDone => '已立即上报一次设备状态';

  @override
  String get accountReportNowSkipped => '本次未上报：请开启「允许查看设备状态」或检查本机地址码';

  @override
  String get accountErrorInvalidReportInterval => '上报间隔需为 30 到 3600 秒之间的整数';
}
