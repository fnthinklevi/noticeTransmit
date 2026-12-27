import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/battery_service.dart';
import '../services/update_service.dart';
import '../services/locale_service.dart';
import '../services/platform_channel.dart';
import '../services/device_info_service.dart';
import '../l10n/app_localizations.dart';
import '../models/email_channel.dart';
import '../models/fnthink_channel.dart';
import '../widgets/app_card_style.dart';
import '../widgets/more_account_card.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/channel_visuals.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/ios_option_picker.dart';
import '../widgets/icon_picker_tile.dart';
import 'account_page.dart';
import 'backup_restore_page.dart';
import 'device_snapshot_page.dart';
import 'feedback_page.dart';
import 'stats_page.dart';
import 'widget_guide_page.dart';

import 'package:notice_transmit/widgets/app_page_route.dart';

/// 同步语言到原生端，更新桌面应用名
/// system 模式按当前系统语言解析（与 LocaleService.currentLocale 保持一致），
/// 避免系统英文时错误同步为中文
void _syncNativeLocale(AppLanguage lang) {
  final localeCode = switch (lang) {
    AppLanguage.en => 'en',
    AppLanguage.zh => 'zh',
    AppLanguage.system =>
      PlatformDispatcher.instance.locale.languageCode == 'zh' ? 'zh' : 'en',
  };
  AppChannels.notification.invokeMethod('setLocaleLabel', localeCode);
}

// N7 诊断模式：版本号连点计数（文件级——MorePage 为 @immutable 且会被父级
// ValueKey 重建，实例字段不适用；顶层变量跨重建保持，2 秒无连点不影响语义）
int _diagTapCount = 0;

class MorePage extends StatelessWidget {
  final List<Map<String, dynamic>> webhookChannels;
  final List<Map<String, dynamic>> appChannels;

  /// 邮件与幻念两族也走**同一句摘要**（T103）：这一组四行是"推送通道"的并列入口，
  /// 读法必须一样 —— 之前这两行画的是静态描述（"SMTP 邮件通知"/"这台设备作为发送方的
  /// 那些转发目标"），另外两行画的是计数，用户扫一眼分不清哪一行配过、哪一行没配。
  final List<EmailChannel> emailChannels;
  final List<FnthinkChannel> fnthinkChannels;
  final String deviceName;
  final int enabledPackagesCount;
  final String appFilterMode; // 'allow' = 通知应用；'block' = 不通知应用
  final int blacklistCount;
  final int whitelistCount;
  final int ruleCount;
  final bool isCheckingUpdate;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final VoidCallback onOpenWebhookSettings;
  final VoidCallback onOpenEmailSettings;
  final VoidCallback onOpenAppChannels;
  final VoidCallback onOpenFnthinkChannels;
  final VoidCallback onShowDeviceNameDialog;
  final VoidCallback onShowAboutDialog;

  /// 「更新内容」那一行（维护者 2026-12-11）：与「关于」条一样弹窗，正文是升级后首启
  /// 那一枚的同一份落盘（首启那一枚只弹一次，这一行是随时可看的入口）。
  final VoidCallback onShowWhatsNewDialog;
  final VoidCallback onOpenAppFilter;
  final VoidCallback onOpenKeywords;
  final VoidCallback onOpenRules;
  final VoidCallback onOpenNotificationForwardingSettings;
  final VoidCallback onCheckUpdate;
  final VoidCallback onOpenUpdateServer;
  final VoidCallback onOpenPrivacyPolicy;
  final ValueChanged<AppLanguage> onChangeLanguage;

  /// 可选账号入口；不传时跳到内置 [AccountPage]（账号是可选能力，不登录也能用推送）。
  final VoidCallback? onOpenAccount;

  /// 当前「更多」tab 是否可见（透传给顶部账号主卡做切回刷新）。
  final bool tabActive;

  const MorePage({
    super.key,
    required this.webhookChannels,
    required this.appChannels,
    required this.emailChannels,
    required this.fnthinkChannels,
    required this.deviceName,
    required this.enabledPackagesCount,
    this.appFilterMode = 'allow',
    required this.blacklistCount,
    required this.whitelistCount,
    required this.ruleCount,
    required this.isCheckingUpdate,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onOpenWebhookSettings,
    required this.onOpenEmailSettings,
    required this.onOpenAppChannels,
    required this.onOpenFnthinkChannels,
    required this.onShowDeviceNameDialog,
    required this.onShowAboutDialog,
    required this.onShowWhatsNewDialog,
    required this.onOpenAppFilter,
    required this.onOpenKeywords,
    required this.onOpenRules,
    required this.onOpenNotificationForwardingSettings,
    required this.onCheckUpdate,
    required this.onOpenUpdateServer,
    required this.onOpenPrivacyPolicy,
    required this.onChangeLanguage,
    this.onOpenAccount,
    this.tabActive = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 「这一组四行」的读数口径只有一处：`channelFamilySummary`（T103）。
    // ⚠ 每条通道"是否启用"的读法两族不同（另两族是 Map 行、幻念与邮件是模型），
    //   但**汇成哪一句话**是同一个函数 —— 那才是这一条要收的东西。
    final webhookSummary = channelFamilySummary(
      l10n,
      total: webhookChannels.length,
      enabled: webhookChannels.where((c) => c['enabled'] == true).length,
    );
    final emailSummary = channelFamilySummary(
      l10n,
      total: emailChannels.length,
      enabled: emailChannels.where((c) => c.enabled).length,
    );
    final appSummary = channelFamilySummary(
      l10n,
      total: appChannels.length,
      enabled: appChannels.where((c) => c['enabled'] == true).length,
    );
    final fnthinkSummary = channelFamilySummary(
      l10n,
      total: fnthinkChannels.length,
      enabled: fnthinkChannels.where((c) => c.enabled).length,
    );
    // 玻璃顶栏：body 从 y=0 起，首行要自己让出顶栏高度（含状态栏）。
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(title: Text(l10n.tabMore)),
      body: ListView(
        // 末尾 126 = 原 24 + 浮底栏 102；底栏是 overlay，不留 inset 最后一行会压在胶囊下。
        // 顶部再加 topInset（玻璃顶栏高度 + 状态栏），否则第一张组标题被顶栏盖住。
        padding: EdgeInsets.fromLTRB(16, 8 + topInset, 16, 126),
        children: [
          MoreAccountCard(
            tabActive: tabActive,
            onOpenAccount: () async {
              final custom = onOpenAccount;
              if (custom != null) {
                custom();
                return;
              }
              await Navigator.push(
                context,
                AppPageRoute(builder: (context) => const AccountPage()),
              );
            },
          ),
          const SizedBox(height: 24),
          _buildSectionHeader(
            l10n.pushChannels,
            keyName: 'more-section-push-channels',
          ),
          _buildGroup([
            _buildNavTile(
              icon: Icons.link,
              iconColor: AppColors.blue,
              title: l10n.webhookChannel,
              subtitle: webhookSummary,
              onTap: onOpenWebhookSettings,
              context: context,
            ),
            _buildNavTile(
              icon: Icons.email,
              iconColor: AppColors.orange,
              title: l10n.emailChannel,
              subtitle: emailSummary,
              onTap: onOpenEmailSettings,
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.apps,
              iconColor: AppColors.teal,
              title: l10n.appChannelTitle,
              subtitle: appSummary,
              onTap: onOpenAppChannels,
              context: context,
            ),
            _buildDivider(context),
            // 幻念推送**通道**：与上面三格同义 —— 点进去是一条条通道的列表，设置不混在这里
            //（维护者 2026-10-06：「幻念推送和分组内的 webhook 推送通道一致」「设置放在设置页」）。
            // ⚠ 这里原先那句「这一条是整条收货链路唯一的用户入口」已经不成立：收货的开关、
            //   收取节奏与远程执行都在设置页和通知引擎页那一格，这一格只管「这台往哪发」。
            // ⚠ 2026-10-08 纠正：这一格当时抄的是 email 那一行（静态描述），而不是带计数的
            //   webhook／自建应用 —— 维护者点名的就是这个："为什么不是未配置／已配置 X 个 ·
            //   启用 X 个"。四行现在走同一个 `_channelSummary`。
            _buildNavTile(
              icon: Icons.inbox,
              iconColor: AppColors.purple,
              title: l10n.fnthinkPushChannel,
              subtitle: fnthinkSummary,
              onTap: onOpenFnthinkChannels,
              context: context,
            ),
          ], context),
          const SizedBox(height: 24),
          _buildSectionHeader(
            l10n.filterRules,
            keyName: 'more-section-filter-rules',
          ),
          _buildGroup([
            _buildNavTile(
              icon: Icons.app_blocking,
              iconColor: AppColors.cyan,
              title: l10n.appFilter,
              subtitle: _appFilterSubtitle(context),
              onTap: onOpenAppFilter,
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.filter_list,
              iconColor: AppColors.orange,
              title: l10n.keywordFilter,
              subtitle: l10n.keywordWhitelistBlacklist(
                whitelistCount,
                blacklistCount,
              ),
              onTap: onOpenKeywords,
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.rule,
              iconColor: AppColors.purple,
              title: l10n.ruleEngine,
              subtitle: ruleCount > 0
                  ? l10n.ruleCount(ruleCount)
                  : l10n.ruleEmpty,
              onTap: onOpenRules,
              context: context,
            ),
            _buildDivider(context),
            // 入口与首页当前推送通道下方那一格共用同一页面与同一回调
            // （用户 2026-12-19 拍板：设置归「更多」的过滤与转发组，首页保留快捷入口）。
            _buildNavTile(
              icon: Icons.call_split,
              iconColor: AppColors.green,
              title: l10n.notificationForwardingSettings,
              subtitle: l10n.notificationForwardingSettingsDesc,
              onTap: onOpenNotificationForwardingSettings,
              context: context,
            ),
          ], context),
          const SizedBox(height: 24),
          _buildSectionHeader(
            l10n.appearance,
            keyName: 'more-section-appearance',
          ),
          _buildGroup([
            _buildThemeTile(context),
            _buildDivider(context),
            _buildLanguageTile(context),
            _buildDivider(context),
            const IconPickerTile(),
          ], context),
          const SizedBox(height: 24),
          _buildSectionHeader(l10n.device, keyName: 'more-section-device'),
          _buildGroup([
            _buildNavTile(
              icon: Icons.smartphone,
              iconColor: AppColors.green,
              title: l10n.deviceName,
              subtitle: deviceName.isEmpty ? l10n.notSet : deviceName,
              onTap: onShowDeviceNameDialog,
              context: context,
            ),
            _buildDivider(context),
            // T18：设备状态一行简要，点进是 T17 那份快照的十一项
            _buildNavTile(
              icon: Icons.speed,
              iconColor: AppColors.teal,
              title: l10n.deviceStatusEntry,
              subtitle: _deviceStatusSubtitle(l10n),
              onTap: () => Navigator.push(
                context,
                AppPageRoute(builder: (context) => const DeviceSnapshotPage()),
              ),
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.widgets_outlined,
              iconColor: AppColors.blue,
              title: l10n.widgetGuide,
              subtitle: l10n.widgetGuideDesc,
              onTap: () => Navigator.push(
                context,
                AppPageRoute(
                  builder: (context) => WidgetGuidePage(
                    // 传入厂商用于品牌适配（当前品牌路径置顶 + 失败时品牌引导）
                    manufacturer:
                        GetIt.instance<DeviceInfoService>().manufacturer,
                  ),
                ),
              ),
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.bar_chart,
              iconColor: AppColors.indigo,
              title: l10n.pushStats,
              subtitle: l10n.pushStatsDesc,
              onTap: () => Navigator.push(
                context,
                AppPageRoute(builder: (context) => const StatsPage()),
              ),
              context: context,
            ),
          ], context),
          const SizedBox(height: 24),
          _buildSectionHeader(
            l10n.aboutUpdate,
            keyName: 'more-section-about-update',
          ),
          _buildGroup([
            _buildNavTile(
              icon: Icons.update,
              iconColor: AppColors.blue,
              title: l10n.checkUpdate,
              subtitle: isCheckingUpdate ? l10n.checking : l10n.clickToCheck,
              trailing: isCheckingUpdate
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: isCheckingUpdate ? null : onCheckUpdate,
              context: context,
            ),
            _buildDivider(context),
            // T95：更新走哪一台现在是可以选的了，所以这一格与「检查更新」并列而不是
            // 塞进它的弹层里 —— 一个决定（用哪台）与一次动作（现在查一次）不是一件事。
            _buildNavTile(
              icon: Icons.dns,
              iconColor: AppColors.indigo,
              title: l10n.updateServerTitle,
              subtitle: l10n.updateServerEntryDesc,
              onTap: onOpenUpdateServer,
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.backup_outlined,
              iconColor: AppColors.cyan,
              title: l10n.backupRestoreTitle,
              subtitle: l10n.backupRestoreSubtitle,
              onTap: () => Navigator.push(
                context,
                AppPageRoute(builder: (context) => const BackupRestorePage()),
              ),
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.privacy_tip_outlined,
              iconColor: AppColors.green,
              title: l10n.privacyPolicyTitle,
              subtitle: l10n.privacyPolicyDesc,
              onTap: onOpenPrivacyPolicy,
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.feedback_outlined,
              iconColor: AppColors.orange,
              title: l10n.onlineFeedback,
              subtitle: l10n.onlineFeedbackDesc,
              onTap: () => Navigator.push(
                context,
                AppPageRoute(builder: (context) => const FeedbackPage()),
              ),
              context: context,
            ),
            _buildDivider(context),
            const _CrashReportTile(),
            _buildDivider(context),
            // 「更新内容」= 升级后首启那一枚弹层的**常驻入口**（维护者 2026-12-11 指定：
            // 放在「关于」条的上一行）。首启那一枚是一次性的，这一行点开弹的是同一份正文。
            _buildNavTile(
              icon: Icons.new_releases_outlined,
              iconColor: AppColors.purple,
              title: l10n.whatsNewEntry,
              subtitle: l10n.whatsNewEntryDesc,
              onTap: onShowWhatsNewDialog,
              context: context,
            ),
            _buildDivider(context),
            _buildNavTile(
              icon: Icons.info_outline,
              iconColor: AppColors.secondaryLabel(context),
              title: l10n.aboutTitle,
              subtitle: l10n.aboutDesc,
              onTap: onShowAboutDialog,
              context: context,
            ),
          ], context),
          const SizedBox(height: 32),
          Center(
            child: GestureDetector(
              // N7 诊断模式产品化：连点版本号 7 次 → 翻转开发者诊断日志开关
              //（默认关闭；开启后 logcat 输出规则/聚合链路诊断日志，不含通知内容）
              onTap: () => _onVersionTap(context),
              child: Text(
                'v${GetIt.instance<UpdateService>().currentVersion}',
                style: TextStyle(
                  color: AppColors.secondaryLabel(context),
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  String _appFilterSubtitle(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (enabledPackagesCount > 0) {
      return appFilterMode == 'block'
          ? l10n.appFilterBlocked(enabledPackagesCount)
          : l10n.appFilterSelected(enabledPackagesCount);
    }
    return l10n.appFilterAll;
  }

  // ── N7 诊断模式：连点版本号 7 次翻转开发者诊断日志开关 ──
  Future<void> _onVersionTap(BuildContext context) async {
    _diagTapCount++;
    if (_diagTapCount < 7) return;
    _diagTapCount = 0;
    try {
      final enabled =
          await AppChannels.notification.invokeMethod('toggleDiagLog')
              as bool? ??
          false;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enabled
                ? AppLocalizations.of(context).developerDiagEnabled
                : AppLocalizations.of(context).developerDiagDisabled,
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {}
  }

  /// 组标题走公共件 `FnthinkRowLabel`（T146 片4）：这张页只交出**它在自己版面里的留白**（12px 起），
  /// 画法（13/w600/次要字色）与另外三张清单页同源 —— 以前这里是与另一页**逐字相同**的一把抄本，
  /// 两把之间只差一个字号重量（w500 对 w600）：同一件事在两处各漂各的，正是 T146 要治的那一半。
  /// ⚠ 旧的 `BuildContext context` 形参一并去掉：公共件自己解上下文，留着就是死参数。
  Widget _buildSectionHeader(String title, {required String keyName}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: FnthinkRowLabel(keyName: keyName, label: title),
    );
  }

  Widget _buildGroup(List<Widget> children, BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        boxShadow: appCardShadows(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildDivider(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 52),
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: AppColors.separator(context),
      ),
    );
  }

  Widget _buildThemeTile(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final themeNames = {
      ThemeMode.system: l10n.followSystem,
      ThemeMode.light: l10n.lightMode,
      ThemeMode.dark: l10n.darkMode,
    };
    final themeIcons = {
      ThemeMode.system: Icons.brightness_auto,
      ThemeMode.light: Icons.light_mode,
      ThemeMode.dark: Icons.dark_mode,
    };
    final themeIconColors = {
      ThemeMode.system: AppColors.secondaryLabel(context),
      ThemeMode.light: AppColors.orange,
      ThemeMode.dark: AppColors.indigo,
    };
    return InkWell(
      onTap: () async {
        final picked = await showIosOptionPicker<ThemeMode>(
          context,
          title: l10n.darkMode,
          options: [
            for (final mode in ThemeMode.values)
              IosPickerOption<ThemeMode>(
                value: mode,
                label: themeNames[mode] ?? '',
                icon: themeIcons[mode],
                iconColor: themeIconColors[mode],
              ),
          ],
          selectedValue: themeMode,
        );
        if (picked != null) onThemeModeChanged(picked);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.cyan,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.dark_mode,
                color: AppColors.onAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.darkMode,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    themeNames[themeMode] ?? l10n.followSystem,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: AppColors.tertiaryLabel(context),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageTile(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localeService = GetIt.instance<LocaleService>();
    final langNames = {
      AppLanguage.system: l10n.langDefault,
      AppLanguage.zh: l10n.langChinese,
      AppLanguage.en: l10n.langEnglish,
    };
    final langIcons = {
      AppLanguage.system: Icons.phone_android,
      AppLanguage.zh: Icons.translate,
      AppLanguage.en: Icons.g_translate,
    };
    return InkWell(
      onTap: () async {
        final picked = await showIosOptionPicker<AppLanguage>(
          context,
          title: l10n.language,
          options: [
            for (final lang in AppLanguage.values)
              IosPickerOption<AppLanguage>(
                value: lang,
                label: langNames[lang] ?? '',
                icon: langIcons[lang],
                iconColor: localeService.language == lang
                    ? AppColors.blue
                    : AppColors.secondaryLabel(context),
              ),
          ],
          selectedValue: localeService.language,
        );
        if (picked == null) return;
        // pop 已经发生在组件内部（它返回选中的值），所以"先落盘再刷新页面"这一串
        // 不再嵌在 ListTile.onTap 里 —— 旧写法是 setLanguage().then(...) 里再 pop。
        await localeService.setLanguage(picked);
        onChangeLanguage(picked);
        _syncNativeLocale(picked);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.blue,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.language,
                color: AppColors.onAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.language,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    langNames[localeService.language] ?? l10n.langDefault,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: AppColors.tertiaryLabel(context),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// T18「设备状态」行的简要文案。
  ///
  /// 只读电量服务**当前已知**的那一份（广播 + 30 秒轮询刷新，同步可得），
  /// 不在这里现调 `getDeviceSnapshot`：那是一次异步跨进程读取，而更多页会随主题
  /// 切换整页重建 ⇒ 每次改设置项都可能白读一遍设备。完整快照在详情页里。
  String _deviceStatusSubtitle(AppLocalizations l10n) {
    final model = GetIt.instance<DeviceInfoService>().deviceModel;
    final label = model.isEmpty ? l10n.notSet : model;
    final battery = GetIt.instance<BatteryService>();
    final level = battery.currentLevel;
    if (level < 0) return l10n.deviceStatusBriefNoReading(label);
    return battery.currentIsCharging
        ? l10n.deviceStatusBriefCharging(label, level)
        : l10n.deviceStatusBrief(label, level);
  }

  Widget _buildNavTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    required BuildContext context,
    Widget? trailing,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: AppColors.onAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null)
              trailing
            else if (onTap != null)
              Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.tertiaryLabel(context),
              ),
          ],
        ),
      ),
    );
  }
}

/// 崩溃上报开关（合规：用户同意后才初始化 Bugly）。
/// 默认关闭；开启后立即初始化并开始上报；关闭因 SDK 无反初始化能力，冷启动后完全生效。
/// 开关状态存于 SharedPreferences 的 crash_report_enabled，
/// 原生端以 flutter.crash_report_enabled 键读取（见 MainActivity.maybeInitCrashReport）。
class _CrashReportTile extends StatefulWidget {
  const _CrashReportTile();

  @override
  State<_CrashReportTile> createState() => _CrashReportTileState();
}

class _CrashReportTileState extends State<_CrashReportTile> {
  static const _prefKey = 'crash_report_enabled';

  bool _enabled = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _enabled = prefs.getBool(_prefKey) ?? false;
        _loaded = true;
      });
    });
  }

  Future<void> _onChanged(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
    if (value) {
      // 用户刚同意，立即初始化，无需重启
      try {
        await AppChannels.notification.invokeMethod('initCrashReport');
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _enabled = value);
    if (!value) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).crashReportOffHint),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return InkWell(
      onTap: _loaded ? () => _onChanged(!_enabled) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.red,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.bug_report,
                size: 18,
                color: AppColors.onAccent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.crashReport,
                    style: TextStyle(
                      fontSize: 16,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.crashReportDesc,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
            CupertinoSwitch(value: _enabled, onChanged: _onChanged),
          ],
        ),
      ),
    );
  }
}
