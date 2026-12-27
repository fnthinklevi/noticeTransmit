import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appName.
  ///
  /// In zh, this message translates to:
  /// **'通知推送助手'**
  String get appName;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get confirm;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get edit;

  /// No description provided for @duplicate.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get duplicate;

  /// No description provided for @copyOfName.
  ///
  /// In zh, this message translates to:
  /// **'{name} 副本'**
  String copyOfName(String name);

  /// No description provided for @add.
  ///
  /// In zh, this message translates to:
  /// **'添加'**
  String get add;

  /// No description provided for @test.
  ///
  /// In zh, this message translates to:
  /// **'测试'**
  String get test;

  /// No description provided for @send.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get send;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// No description provided for @ok.
  ///
  /// In zh, this message translates to:
  /// **'好的'**
  String get ok;

  /// No description provided for @goSettings.
  ///
  /// In zh, this message translates to:
  /// **'前往设置'**
  String get goSettings;

  /// No description provided for @unknown.
  ///
  /// In zh, this message translates to:
  /// **'未知'**
  String get unknown;

  /// No description provided for @notSet.
  ///
  /// In zh, this message translates to:
  /// **'未设置'**
  String get notSet;

  /// No description provided for @enabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get enabled;

  /// No description provided for @disabled.
  ///
  /// In zh, this message translates to:
  /// **'未开启'**
  String get disabled;

  /// No description provided for @tabHome.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get tabHome;

  /// No description provided for @tabNotificationEngine.
  ///
  /// In zh, this message translates to:
  /// **'通知引擎'**
  String get tabNotificationEngine;

  /// No description provided for @tabMore.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get tabMore;

  /// No description provided for @notificationEngineTitle.
  ///
  /// In zh, this message translates to:
  /// **'通知引擎'**
  String get notificationEngineTitle;

  /// No description provided for @notificationEngineShort.
  ///
  /// In zh, this message translates to:
  /// **'电量、温度等设备自身状态达到条件时提醒；是否转发在「更多 → 筛选与规则」中配置。'**
  String get notificationEngineShort;

  /// No description provided for @notificationEngineScopeTitle.
  ///
  /// In zh, this message translates to:
  /// **'本页的职责范围'**
  String get notificationEngineScopeTitle;

  /// No description provided for @notificationEngineDesc.
  ///
  /// In zh, this message translates to:
  /// **'设备自身状态达到条件时提醒：电量、温度。已到达的通知是否转发，在「更多 → 筛选与规则」中配置。'**
  String get notificationEngineDesc;

  /// No description provided for @engineBatteryEntry.
  ///
  /// In zh, this message translates to:
  /// **'电量告警'**
  String get engineBatteryEntry;

  /// No description provided for @engineTemperatureEntry.
  ///
  /// In zh, this message translates to:
  /// **'温度告警'**
  String get engineTemperatureEntry;

  /// No description provided for @serviceRunning.
  ///
  /// In zh, this message translates to:
  /// **'通知监听服务正在运行，点击可停止服务'**
  String get serviceRunning;

  /// No description provided for @serviceStopped.
  ///
  /// In zh, this message translates to:
  /// **'通知监听服务未启动，点击可启动服务'**
  String get serviceStopped;

  /// No description provided for @serviceStoppedCallSmsOnly.
  ///
  /// In zh, this message translates to:
  /// **'通知转发已停止，仅转发电话与短信'**
  String get serviceStoppedCallSmsOnly;

  /// No description provided for @callSmsForwarding.
  ///
  /// In zh, this message translates to:
  /// **'仅转发电话与短信'**
  String get callSmsForwarding;

  /// No description provided for @callSmsForwardingDesc.
  ///
  /// In zh, this message translates to:
  /// **'通知监听关闭时仍转发来电与短信'**
  String get callSmsForwardingDesc;

  /// No description provided for @unlockedScreenNoForward.
  ///
  /// In zh, this message translates to:
  /// **'亮屏时不转发通知'**
  String get unlockedScreenNoForward;

  /// No description provided for @unlockedScreenNoForwardDesc.
  ///
  /// In zh, this message translates to:
  /// **'仅在解锁并亮屏时跳过普通通知转发；锁屏亮屏不算亮屏，来电与短信不受影响'**
  String get unlockedScreenNoForwardDesc;

  /// No description provided for @notificationForwardingSettings.
  ///
  /// In zh, this message translates to:
  /// **'通知转发设置'**
  String get notificationForwardingSettings;

  /// No description provided for @notificationForwardingSettingsDesc.
  ///
  /// In zh, this message translates to:
  /// **'管理亮屏不转发、仅转发电话与短信及短信监听'**
  String get notificationForwardingSettingsDesc;

  /// No description provided for @forwardScopeSection.
  ///
  /// In zh, this message translates to:
  /// **'转发范围'**
  String get forwardScopeSection;

  /// No description provided for @phoneSmsSection.
  ///
  /// In zh, this message translates to:
  /// **'电话与短信'**
  String get phoneSmsSection;

  /// No description provided for @smsRecognitionSection.
  ///
  /// In zh, this message translates to:
  /// **'短信识别'**
  String get smsRecognitionSection;

  /// No description provided for @callSmsOnlyShort.
  ///
  /// In zh, this message translates to:
  /// **'仅电话短信'**
  String get callSmsOnlyShort;

  /// No description provided for @pushPausedShort.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get pushPausedShort;

  /// No description provided for @servicePausedWhileListening.
  ///
  /// In zh, this message translates to:
  /// **'当前仍读取设备通知，但推送已暂停；点击可恢复推送'**
  String get servicePausedWhileListening;

  /// No description provided for @running.
  ///
  /// In zh, this message translates to:
  /// **'运行中'**
  String get running;

  /// No description provided for @stopped.
  ///
  /// In zh, this message translates to:
  /// **'已停止'**
  String get stopped;

  /// No description provided for @listenerRevokedShort.
  ///
  /// In zh, this message translates to:
  /// **'未授权'**
  String get listenerRevokedShort;

  /// No description provided for @serviceListenerRevoked.
  ///
  /// In zh, this message translates to:
  /// **'未授予通知读取权限，通知监听已暂停；点击可重新授权'**
  String get serviceListenerRevoked;

  /// No description provided for @currentChannels.
  ///
  /// In zh, this message translates to:
  /// **'当前推送通道'**
  String get currentChannels;

  /// No description provided for @homeOnlyPrimaryShown.
  ///
  /// In zh, this message translates to:
  /// **'仅显示主通道，另有 {count, plural, =1{1 条} other{{count} 条}}在「通道状态」里'**
  String homeOnlyPrimaryShown(int count);

  /// No description provided for @homeNoPrimaryChannel.
  ///
  /// In zh, this message translates to:
  /// **'未设主通道（另有 {count, plural, =1{1 条} other{{count} 条}}启用，见「通道状态」）'**
  String homeNoPrimaryChannel(int count);

  /// No description provided for @noChannels.
  ///
  /// In zh, this message translates to:
  /// **'未配置推送通道'**
  String get noChannels;

  /// No description provided for @lockscreenDiagTitle.
  ///
  /// In zh, this message translates to:
  /// **'锁屏后推送失败？'**
  String get lockscreenDiagTitle;

  /// No description provided for @lockscreenDiagExemptOk.
  ///
  /// In zh, this message translates to:
  /// **'电池优化白名单：已豁免（深睡下网络可用）'**
  String get lockscreenDiagExemptOk;

  /// No description provided for @lockscreenDiagExemptMissing.
  ///
  /// In zh, this message translates to:
  /// **'电池优化白名单：未豁免'**
  String get lockscreenDiagExemptMissing;

  /// No description provided for @lockscreenDiagGoSettings.
  ///
  /// In zh, this message translates to:
  /// **'去设置'**
  String get lockscreenDiagGoSettings;

  /// No description provided for @lockscreenDiagFailCount.
  ///
  /// In zh, this message translates to:
  /// **'近 24 小时推送失败：{n} 次'**
  String lockscreenDiagFailCount(int n);

  /// No description provided for @lockscreenDiagFailCountWithTime.
  ///
  /// In zh, this message translates to:
  /// **'近 24 小时推送失败：{n} 次（最近一次 {month}-{day} {hour}:{minute}）'**
  String lockscreenDiagFailCountWithTime(
    int n,
    String month,
    String day,
    String hour,
    String minute,
  );

  /// No description provided for @lockscreenDiagFailNone.
  ///
  /// In zh, this message translates to:
  /// **'近 24 小时推送失败：无'**
  String get lockscreenDiagFailNone;

  /// No description provided for @lockscreenDiagExplain.
  ///
  /// In zh, this message translates to:
  /// **'灭屏静置且未充电时，Android 会进入 Doze 深睡并暂停应用网络（官方文档原文：Suspends network access）；已加入电池优化白名单的应用在深睡下可继续使用网络并持有唤醒锁。锁屏期间失败的推送已自动转入重试队列，解锁或联网后会自动补发。'**
  String get lockscreenDiagExplain;

  /// No description provided for @statusOk.
  ///
  /// In zh, this message translates to:
  /// **'状态正常'**
  String get statusOk;

  /// No description provided for @statusError.
  ///
  /// In zh, this message translates to:
  /// **'状态异常'**
  String get statusError;

  /// No description provided for @statusUnknown.
  ///
  /// In zh, this message translates to:
  /// **'状态未知'**
  String get statusUnknown;

  /// No description provided for @channelStatusTitle.
  ///
  /// In zh, this message translates to:
  /// **'通道状态'**
  String get channelStatusTitle;

  /// No description provided for @channelStatusShort.
  ///
  /// In zh, this message translates to:
  /// **'此处列出所有已启用通道，以及各通道最近一次探测的结果与地址。'**
  String get channelStatusShort;

  /// No description provided for @channelStatusGuide.
  ///
  /// In zh, this message translates to:
  /// **'此处列出所有已启用通道，以及各通道最近一次探测的结果与地址。点击任意条目可直接进入其配置页。'**
  String get channelStatusGuide;

  /// No description provided for @channelStatusNeverProbed.
  ///
  /// In zh, this message translates to:
  /// **'从未探测'**
  String get channelStatusNeverProbed;

  /// No description provided for @channelFailureLastLine.
  ///
  /// In zh, this message translates to:
  /// **'最近一次失败：{ago} · {kind} · 连续 {count} 次'**
  String channelFailureLastLine(String ago, String kind, int count);

  /// No description provided for @channelFailureKindNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络没连上'**
  String get channelFailureKindNetwork;

  /// No description provided for @channelFailureKindHttpClient.
  ///
  /// In zh, this message translates to:
  /// **'请求被对端拒绝'**
  String get channelFailureKindHttpClient;

  /// No description provided for @channelFailureKindHttpServer.
  ///
  /// In zh, this message translates to:
  /// **'对端服务器出错'**
  String get channelFailureKindHttpServer;

  /// No description provided for @channelFailureKindRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'平台限流'**
  String get channelFailureKindRateLimited;

  /// No description provided for @channelFailureKindBusiness.
  ///
  /// In zh, this message translates to:
  /// **'平台业务拒绝'**
  String get channelFailureKindBusiness;

  /// No description provided for @channelFailureKindInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'本机中断'**
  String get channelFailureKindInterrupted;

  /// No description provided for @channelFailureKindUnknown.
  ///
  /// In zh, this message translates to:
  /// **'没对上号'**
  String get channelFailureKindUnknown;

  /// No description provided for @channelFailureHelpTitle.
  ///
  /// In zh, this message translates to:
  /// **'如何解读最近一次失败'**
  String get channelFailureHelpTitle;

  /// No description provided for @channelFailureHelpBody.
  ///
  /// In zh, this message translates to:
  /// **'此行仅为取证记录，不代表当前判定：即使通道后来恢复，该记录仍会保留。\n\n网络未连通 —— 请求未到达对端（断网、DNS 解析失败或连接超时）。\n服务器返回错误 —— 对端返回 4xx 或 5xx，具体状态码见送达记录。\n平台限流 —— 对端要求降低发送频率（429），系统将自动等待后重试。\n平台业务拒绝 —— HTTP 连接正常，但平台判定内容不合规（errcode 非 0），重试无效。\n本机中断 —— 消息尚未发出即被本机终止（推送已暂停或引擎未运行）。\n无法归类 —— 存在 HTTP 状态码，但为 2xx 或 3xx，且无业务拒绝迹象；系统不作推测。\n\n连续 N 次 —— 截至本次失败，向前连续失败的条数；中间出现一次成功即重新计数。'**
  String get channelFailureHelpBody;

  /// No description provided for @channelSelfCheck.
  ///
  /// In zh, this message translates to:
  /// **'全链路自检'**
  String get channelSelfCheck;

  /// No description provided for @channelSelfCheckConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'向所有已启用通道发送测试消息？'**
  String get channelSelfCheckConfirmTitle;

  /// No description provided for @channelSelfCheckConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'将对每条已启用通道实际发送一条最小测试消息；幻念设备/端点通道仅执行非侵入探针，不投递、不占用额度。自检不写入推送历史，也不改变主备状态。'**
  String get channelSelfCheckConfirmBody;

  /// No description provided for @channelSelfCheckRunning.
  ///
  /// In zh, this message translates to:
  /// **'自检中…'**
  String get channelSelfCheckRunning;

  /// No description provided for @channelSelfCheckResultTitle.
  ///
  /// In zh, this message translates to:
  /// **'全链路自检结果'**
  String get channelSelfCheckResultTitle;

  /// No description provided for @channelSelfCheckOk.
  ///
  /// In zh, this message translates to:
  /// **'通过'**
  String get channelSelfCheckOk;

  /// No description provided for @channelSelfCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'未通过'**
  String get channelSelfCheckFailed;

  /// No description provided for @channelSelfCheckLine.
  ///
  /// In zh, this message translates to:
  /// **'{family} · {channel} — {state}'**
  String channelSelfCheckLine(String family, String channel, String state);

  /// No description provided for @channelSelfCheckLineWithMessage.
  ///
  /// In zh, this message translates to:
  /// **'{family} · {channel} — {state}（{message}）'**
  String channelSelfCheckLineWithMessage(
    String family,
    String channel,
    String state,
    String message,
  );

  /// No description provided for @channelSelfCheckNoChannelLine.
  ///
  /// In zh, this message translates to:
  /// **'{family} — 此通道族无已启用通道'**
  String channelSelfCheckNoChannelLine(String family);

  /// No description provided for @mainBackupSettings.
  ///
  /// In zh, this message translates to:
  /// **'主备设置'**
  String get mainBackupSettings;

  /// No description provided for @mainBackupHint.
  ///
  /// In zh, this message translates to:
  /// **'主通道全量推送；仅当所有主通道都不可用时，才推给备用通道。同一通知不会被主备各推一次。'**
  String get mainBackupHint;

  /// No description provided for @mainBackupRecommend.
  ///
  /// In zh, this message translates to:
  /// **'主通道建议不超过 5 条；超出后仍可保存，但通道数量越多，并发发送与失败判定越慢。'**
  String get mainBackupRecommend;

  /// No description provided for @rolePrimary.
  ///
  /// In zh, this message translates to:
  /// **'主'**
  String get rolePrimary;

  /// No description provided for @roleBackup.
  ///
  /// In zh, this message translates to:
  /// **'备'**
  String get roleBackup;

  /// No description provided for @roleNone.
  ///
  /// In zh, this message translates to:
  /// **'不参与'**
  String get roleNone;

  /// No description provided for @mainBackupExcluded.
  ///
  /// In zh, this message translates to:
  /// **'标记为「不参与」的通道保留配置但不推送，可随时重新启用。'**
  String get mainBackupExcluded;

  /// No description provided for @roleUnset.
  ///
  /// In zh, this message translates to:
  /// **'未设置'**
  String get roleUnset;

  /// No description provided for @mainBackupUnsetNotice.
  ///
  /// In zh, this message translates to:
  /// **'「未设置」是新增通道的初始状态：不会随主通道重复推送，仅在未设置任何主通道时使用。将常用通道设为「主」更为准确。'**
  String get mainBackupUnsetNotice;

  /// No description provided for @roleGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'是否区分主备通道'**
  String get roleGuideTitle;

  /// No description provided for @roleGuideBody.
  ///
  /// In zh, this message translates to:
  /// **'有 {n} 条通道需确认主备角色。若全部标为「主」，同一条通知将重复推送 {n} 次；将不常用的通道改为「备」后，仅在所有主通道均不可用时才由其接手。'**
  String roleGuideBody(Object n);

  /// No description provided for @roleGuideAction.
  ///
  /// In zh, this message translates to:
  /// **'前往设置'**
  String get roleGuideAction;

  /// No description provided for @roleGuideLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后再说'**
  String get roleGuideLater;

  /// No description provided for @mainBackupChannelGone.
  ///
  /// In zh, this message translates to:
  /// **'该通道已不存在，本次设置未保存。'**
  String get mainBackupChannelGone;

  /// No description provided for @backupModeBanner.
  ///
  /// In zh, this message translates to:
  /// **'当前正通过备用通道推送：主通道连续不可用时会自动降级，连续 {n} 次探测成功后自动恢复主通道；也可随时手动切回。'**
  String backupModeBanner(int n);

  /// No description provided for @backupModeSwitchBack.
  ///
  /// In zh, this message translates to:
  /// **'切回主通道'**
  String get backupModeSwitchBack;

  /// No description provided for @backupModeReturnedAuto.
  ///
  /// In zh, this message translates to:
  /// **'已于 {ago} 自动回到主通道（连续 {n} 次探测成功）。'**
  String backupModeReturnedAuto(String ago, int n);

  /// No description provided for @backupModeReturnedManual.
  ///
  /// In zh, this message translates to:
  /// **'已于 {ago} 切回主通道。'**
  String backupModeReturnedManual(String ago);

  /// No description provided for @backupAutoSwitchLabel.
  ///
  /// In zh, this message translates to:
  /// **'主通道不可用时自动切到备用通道'**
  String get backupAutoSwitchLabel;

  /// No description provided for @backupAutoSwitchOffNote.
  ///
  /// In zh, this message translates to:
  /// **'关闭后仅发送主通道：即使判定主通道不可用仍会发送，失败自动重试，不会切换至备用通道。'**
  String get backupAutoSwitchOffNote;

  /// No description provided for @permSettings.
  ///
  /// In zh, this message translates to:
  /// **'权限设置'**
  String get permSettings;

  /// No description provided for @permSettingsDesc.
  ///
  /// In zh, this message translates to:
  /// **'配置通知、电池、后台运行等权限'**
  String get permSettingsDesc;

  /// No description provided for @pushHistory.
  ///
  /// In zh, this message translates to:
  /// **'历史记录'**
  String get pushHistory;

  /// No description provided for @recordCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {n} 条记录'**
  String recordCount(int n);

  /// No description provided for @appearance.
  ///
  /// In zh, this message translates to:
  /// **'外观设置'**
  String get appearance;

  /// No description provided for @pushChannels.
  ///
  /// In zh, this message translates to:
  /// **'推送通道'**
  String get pushChannels;

  /// No description provided for @filterRules.
  ///
  /// In zh, this message translates to:
  /// **'过滤与转发'**
  String get filterRules;

  /// No description provided for @webhookChannel.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 推送通道'**
  String get webhookChannel;

  /// No description provided for @channelNotConfigured.
  ///
  /// In zh, this message translates to:
  /// **'未配置'**
  String get channelNotConfigured;

  /// No description provided for @channelConfigured.
  ///
  /// In zh, this message translates to:
  /// **'已配置 {n} 个 · 启用 {m} 个'**
  String channelConfigured(int n, int m);

  /// No description provided for @emailChannel.
  ///
  /// In zh, this message translates to:
  /// **'邮件转发通道'**
  String get emailChannel;

  /// No description provided for @appFilter.
  ///
  /// In zh, this message translates to:
  /// **'应用筛选'**
  String get appFilter;

  /// No description provided for @appFilterBlocked.
  ///
  /// In zh, this message translates to:
  /// **'已屏蔽 {n} 个应用'**
  String appFilterBlocked(int n);

  /// No description provided for @appFilterSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n} 个应用'**
  String appFilterSelected(int n);

  /// No description provided for @appFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部应用均推送'**
  String get appFilterAll;

  /// No description provided for @keywordFilter.
  ///
  /// In zh, this message translates to:
  /// **'关键词过滤'**
  String get keywordFilter;

  /// No description provided for @keywordWhitelistBlacklist.
  ///
  /// In zh, this message translates to:
  /// **'白名单 {n} 条 · 黑名单 {m} 条'**
  String keywordWhitelistBlacklist(int n, int m);

  /// No description provided for @ruleEngine.
  ///
  /// In zh, this message translates to:
  /// **'规则约束'**
  String get ruleEngine;

  /// No description provided for @ruleCount.
  ///
  /// In zh, this message translates to:
  /// **'{n} 条规则'**
  String ruleCount(int n);

  /// No description provided for @ruleEmpty.
  ///
  /// In zh, this message translates to:
  /// **'点击以添加规则'**
  String get ruleEmpty;

  /// No description provided for @device.
  ///
  /// In zh, this message translates to:
  /// **'设备'**
  String get device;

  /// No description provided for @deviceName.
  ///
  /// In zh, this message translates to:
  /// **'设备名称'**
  String get deviceName;

  /// No description provided for @widgetGuide.
  ///
  /// In zh, this message translates to:
  /// **'推送开关'**
  String get widgetGuide;

  /// No description provided for @widgetGuideDesc.
  ///
  /// In zh, this message translates to:
  /// **'在桌面一键开启或暂停推送服务'**
  String get widgetGuideDesc;

  /// No description provided for @widgetGuideIntro.
  ///
  /// In zh, this message translates to:
  /// **'将「推送开关」小部件添加到桌面后，无需打开应用即可一键开启或暂停推送。'**
  String get widgetGuideIntro;

  /// No description provided for @widgetGuideStep1.
  ///
  /// In zh, this message translates to:
  /// **'1. 长按桌面空白处'**
  String get widgetGuideStep1;

  /// No description provided for @widgetGuideStep2.
  ///
  /// In zh, this message translates to:
  /// **'2. 点击「小部件 / 插件 / Widgets」'**
  String get widgetGuideStep2;

  /// No description provided for @widgetGuideStep3.
  ///
  /// In zh, this message translates to:
  /// **'3. 找到「通知推送助手」，将「推送开关」拖动至桌面'**
  String get widgetGuideStep3;

  /// No description provided for @widgetGuideBrand.
  ///
  /// In zh, this message translates to:
  /// **'各品牌添加路径'**
  String get widgetGuideBrand;

  /// No description provided for @widgetBrandXiaomi.
  ///
  /// In zh, this message translates to:
  /// **'小米 / 红米：桌面长按 → 添加小部件 → 通知推送助手'**
  String get widgetBrandXiaomi;

  /// No description provided for @widgetBrandHuawei.
  ///
  /// In zh, this message translates to:
  /// **'华为 / 荣耀：双指捏合或长按桌面 → 服务卡片 / 小部件 → 通知推送助手'**
  String get widgetBrandHuawei;

  /// No description provided for @widgetBrandOppo.
  ///
  /// In zh, this message translates to:
  /// **'OPPO / realme / 一加：桌面长按 → 添加插件 → 通知推送助手'**
  String get widgetBrandOppo;

  /// No description provided for @widgetBrandVivo.
  ///
  /// In zh, this message translates to:
  /// **'vivo / iQOO：桌面长按 → 原子组件 / 小部件 → 通知推送助手'**
  String get widgetBrandVivo;

  /// No description provided for @widgetBrandSamsung.
  ///
  /// In zh, this message translates to:
  /// **'三星：桌面长按 → 小组件 → 通知推送助手'**
  String get widgetBrandSamsung;

  /// No description provided for @widgetBrandOthers.
  ///
  /// In zh, this message translates to:
  /// **'其他品牌（原生 / 谷歌 Pixel / 摩托罗拉 / 索尼等）：桌面长按 → Widgets / 小部件 → 通知推送助手'**
  String get widgetBrandOthers;

  /// No description provided for @widgetTipsTitle.
  ///
  /// In zh, this message translates to:
  /// **'使用提示'**
  String get widgetTipsTitle;

  /// No description provided for @widgetTip1.
  ///
  /// In zh, this message translates to:
  /// **'点击小部件即可切换推送状态（推送中 ⇄ 已暂停）'**
  String get widgetTip1;

  /// No description provided for @widgetTip2.
  ///
  /// In zh, this message translates to:
  /// **'暂停后监听仍持续，仅停止发送推送消息'**
  String get widgetTip2;

  /// No description provided for @widgetTip3.
  ///
  /// In zh, this message translates to:
  /// **'部分品牌需允许应用自启动，小部件状态才能实时刷新'**
  String get widgetTip3;

  /// No description provided for @widgetTip4.
  ///
  /// In zh, this message translates to:
  /// **'若桌面找不到小部件，请先打开一次应用或重启桌面启动器'**
  String get widgetTip4;

  /// No description provided for @widgetPinTitle.
  ///
  /// In zh, this message translates to:
  /// **'一键添加（推荐）'**
  String get widgetPinTitle;

  /// No description provided for @widgetPinDesc.
  ///
  /// In zh, this message translates to:
  /// **'点击下方按钮，在系统弹窗中确认后即可将 2×2 推送开关小部件添加到桌面，无需手动拖拽。'**
  String get widgetPinDesc;

  /// No description provided for @widgetPinAction.
  ///
  /// In zh, this message translates to:
  /// **'一键添加 2×2 小部件'**
  String get widgetPinAction;

  /// No description provided for @widgetPinWideAction.
  ///
  /// In zh, this message translates to:
  /// **'添加 4×2 横条小部件'**
  String get widgetPinWideAction;

  /// No description provided for @widgetPinSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已发起添加请求，请在桌面上放置小部件'**
  String get widgetPinSuccess;

  /// No description provided for @widgetPinUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前桌面不支持一键添加，请长按桌面空白处手动添加'**
  String get widgetPinUnsupported;

  /// No description provided for @widgetPinLowApi.
  ///
  /// In zh, this message translates to:
  /// **'一键添加需要 Android 8.0 及以上，请长按桌面空白处手动添加'**
  String get widgetPinLowApi;

  /// No description provided for @widgetPin2x2.
  ///
  /// In zh, this message translates to:
  /// **'2×2 圆形开关：标题 + 状态圆 + 点击提示'**
  String get widgetPin2x2;

  /// No description provided for @widgetPin4x2.
  ///
  /// In zh, this message translates to:
  /// **'4×2 横条：标题 + 状态圆 + 当日已推送数量'**
  String get widgetPin4x2;

  /// No description provided for @pushStats.
  ///
  /// In zh, this message translates to:
  /// **'推送统计'**
  String get pushStats;

  /// No description provided for @pushStatsDesc.
  ///
  /// In zh, this message translates to:
  /// **'查看推送数据统计'**
  String get pushStatsDesc;

  /// No description provided for @aboutUpdate.
  ///
  /// In zh, this message translates to:
  /// **'关于与更新'**
  String get aboutUpdate;

  /// No description provided for @checkUpdate.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get checkUpdate;

  /// No description provided for @checking.
  ///
  /// In zh, this message translates to:
  /// **'正在检查...'**
  String get checking;

  /// No description provided for @clickToCheck.
  ///
  /// In zh, this message translates to:
  /// **'点击以检查新版本'**
  String get clickToCheck;

  /// No description provided for @privacyPolicyTitle.
  ///
  /// In zh, this message translates to:
  /// **'隐私政策'**
  String get privacyPolicyTitle;

  /// No description provided for @privacyPolicyDesc.
  ///
  /// In zh, this message translates to:
  /// **'数据采集与隐私保护说明'**
  String get privacyPolicyDesc;

  /// No description provided for @onlineFeedback.
  ///
  /// In zh, this message translates to:
  /// **'在线反馈'**
  String get onlineFeedback;

  /// No description provided for @onlineFeedbackDesc.
  ///
  /// In zh, this message translates to:
  /// **'打开飞书表单，提交问题或建议'**
  String get onlineFeedbackDesc;

  /// No description provided for @feedbackLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'反馈页加载失败，请检查网络后重试'**
  String get feedbackLoadFailed;

  /// No description provided for @feedbackWebViewUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前设备无法加载网页，请稍后重试'**
  String get feedbackWebViewUnavailable;

  /// No description provided for @crashReport.
  ///
  /// In zh, this message translates to:
  /// **'崩溃上报'**
  String get crashReport;

  /// No description provided for @crashReportDesc.
  ///
  /// In zh, this message translates to:
  /// **'默认关闭；开启后崩溃日志将上传至腾讯 Bugly 用于问题分析'**
  String get crashReportDesc;

  /// No description provided for @crashReportOffHint.
  ///
  /// In zh, this message translates to:
  /// **'已关闭，下次启动后完全生效'**
  String get crashReportOffHint;

  /// No description provided for @aboutTitle.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get aboutTitle;

  /// No description provided for @aboutDesc.
  ///
  /// In zh, this message translates to:
  /// **'版本信息与作者介绍'**
  String get aboutDesc;

  /// No description provided for @followSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get followSystem;

  /// No description provided for @lightMode.
  ///
  /// In zh, this message translates to:
  /// **'浅色模式'**
  String get lightMode;

  /// No description provided for @darkMode.
  ///
  /// In zh, this message translates to:
  /// **'深色模式'**
  String get darkMode;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @langDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get langDefault;

  /// No description provided for @langChinese.
  ///
  /// In zh, this message translates to:
  /// **'中文'**
  String get langChinese;

  /// No description provided for @langEnglish.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// No description provided for @switchLangTitle.
  ///
  /// In zh, this message translates to:
  /// **'切换语言'**
  String get switchLangTitle;

  /// No description provided for @switchLangMsg.
  ///
  /// In zh, this message translates to:
  /// **'检测到系统语言已变为 {lang}，是否同步切换应用语言？'**
  String switchLangMsg(String lang);

  /// No description provided for @switchBtn.
  ///
  /// In zh, this message translates to:
  /// **'切换'**
  String get switchBtn;

  /// No description provided for @notNow.
  ///
  /// In zh, this message translates to:
  /// **'暂不'**
  String get notNow;

  /// No description provided for @privacyTitle.
  ///
  /// In zh, this message translates to:
  /// **'隐私政策'**
  String get privacyTitle;

  /// No description provided for @privacyWelcome.
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用通知推送助手！'**
  String get privacyWelcome;

  /// No description provided for @privacyBody.
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用通知推送助手。在开始前，请确认您了解以下要点：\n\n• 通知内容在设备本地完成规则匹配与过滤，仅按您的配置转发到您指定的 Webhook、邮件地址或幻念设备；旁路唤醒（默认关闭）仅在本机比对通知来源应用与关键词，不转发该通知、不写入消息历史\n• 幻念推送及已配对设备间的远程控制消息会经您选定的服务器中转送达对端；不使用幻念推送且未开启网页只读收信归档时，通知内容始终不出本机\n• 远程控制（幻念配对设备之间）：L1 基础状态查询（电量、电池温度、信号、网络、设备信息、存储与内存）配对即有；L2 应用动作与 L3 系统设置默认关闭、逐项授权，L3 每次执行前需本机确认；通话记录、位置、相机、通讯录、短信、最近通知原文等仅在逐项开启并授权后，由已配对设备经中转链路读取，回传内容与回执保存在双方消息历史中\n• 推送历史记录使用 AES-256 加密存储在本地数据库\n• 通道配置（Webhook/邮件）使用 AndroidKeyStore 加密存储\n• 崩溃上报（腾讯 Bugly）默认关闭，仅在你于设置中主动开启后收集必要的崩溃日志用于修复应用问题，不采集个人身份信息\n• 拍照回传（默认关闭）：在你于本机打开「拍照」并授权相机后，已配对的设备可让这台拍一张；照片文件保存在本机，图像随回传消息经你选定的服务器中转发给对端，并保存在双方的消息历史里\n• 可选账号（默认不启用，不影响通知转发、幻念推送与远程控制）：仅在主动注册 / 登录并绑定设备后，用户名、邮箱、密码哈希、会话 Cookie 与设备绑定 / 状态快照保存在所选站点；开启「网页只读收信」后通知标题 / 正文 / 应用 / 包名 / 时间会加密上传至该站点账号库（AES-256-GCM，服务端可解密，非端到端加密），默认保留 7 天、每账号最多 200 条；可在个人中心导出数据或自助注销；头像属于可选功能，默认使用本地生成的首字母头像，不上传任何数据，只有主动选择图片更换头像时才先在设备本地压缩（不超过 256×256、64KB）再上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存于所选站点账号数据库（非端到端加密），用于该站点多端展示，不同站点不互通，更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时按对应规则删除服务端图片与本机缓存，导出包含头像；卸载应用不会注销账号'**
  String get privacyBody;

  /// No description provided for @privacyGateLinkAfter.
  ///
  /// In zh, this message translates to:
  /// **'（同意前即可查看全文）。点击\"同意\"即表示您已阅读并同意该内容。'**
  String get privacyGateLinkAfter;

  /// No description provided for @privacyPolicyLink.
  ///
  /// In zh, this message translates to:
  /// **'《隐私政策》'**
  String get privacyPolicyLink;

  /// No description provided for @privacyGateLinkBefore.
  ///
  /// In zh, this message translates to:
  /// **'请阅读 '**
  String get privacyGateLinkBefore;

  /// No description provided for @disagree.
  ///
  /// In zh, this message translates to:
  /// **'不同意'**
  String get disagree;

  /// No description provided for @agree.
  ///
  /// In zh, this message translates to:
  /// **'同意'**
  String get agree;

  /// No description provided for @privacyWarnTitle.
  ///
  /// In zh, this message translates to:
  /// **'注意'**
  String get privacyWarnTitle;

  /// No description provided for @privacyWarnBody.
  ///
  /// In zh, this message translates to:
  /// **'您需要同意隐私政策才能使用本软件。\n\n不同意将无法继续使用，软件将会退出。\n\n确定要退出吗？'**
  String get privacyWarnBody;

  /// No description provided for @returnAgree.
  ///
  /// In zh, this message translates to:
  /// **'返回同意'**
  String get returnAgree;

  /// No description provided for @confirmExit.
  ///
  /// In zh, this message translates to:
  /// **'确定退出'**
  String get confirmExit;

  /// No description provided for @latestVersion.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本'**
  String get latestVersion;

  /// No description provided for @fileSize.
  ///
  /// In zh, this message translates to:
  /// **'文件大小：'**
  String get fileSize;

  /// No description provided for @updateNow.
  ///
  /// In zh, this message translates to:
  /// **'立即更新'**
  String get updateNow;

  /// No description provided for @ignore.
  ///
  /// In zh, this message translates to:
  /// **'忽略'**
  String get ignore;

  /// No description provided for @update.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get update;

  /// No description provided for @enable.
  ///
  /// In zh, this message translates to:
  /// **'启用'**
  String get enable;

  /// No description provided for @confirmExport.
  ///
  /// In zh, this message translates to:
  /// **'确认导出'**
  String get confirmExport;

  /// No description provided for @exportBtn.
  ///
  /// In zh, this message translates to:
  /// **'确定导出'**
  String get exportBtn;

  /// No description provided for @exportCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get exportCancelled;

  /// No description provided for @exportError.
  ///
  /// In zh, this message translates to:
  /// **'导出异常'**
  String get exportError;

  /// No description provided for @historyTitle.
  ///
  /// In zh, this message translates to:
  /// **'历史记录 ({n})'**
  String historyTitle(int n);

  /// No description provided for @historyGroupMerge.
  ///
  /// In zh, this message translates to:
  /// **'聚合推送'**
  String get historyGroupMerge;

  /// No description provided for @historyGroupDelay.
  ///
  /// In zh, this message translates to:
  /// **'延迟推送'**
  String get historyGroupDelay;

  /// No description provided for @historyGroupBadge.
  ///
  /// In zh, this message translates to:
  /// **'组'**
  String get historyGroupBadge;

  /// No description provided for @historyGroupMembersTitle.
  ///
  /// In zh, this message translates to:
  /// **'这一组的成员'**
  String get historyGroupMembersTitle;

  /// No description provided for @historyGroupMembersEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这一组没有可显示记录'**
  String get historyGroupMembersEmpty;

  /// No description provided for @historyGroupMembersNote.
  ///
  /// In zh, this message translates to:
  /// **'组本身不是一条记录，不能整组重推；要重发请点开成员那条。'**
  String get historyGroupMembersNote;

  /// No description provided for @historyGroupTally.
  ///
  /// In zh, this message translates to:
  /// **'扇出 {n} · 失败 {failed}'**
  String historyGroupTally(int n, int failed);

  /// No description provided for @exportJson.
  ///
  /// In zh, this message translates to:
  /// **'导出 JSON'**
  String get exportJson;

  /// No description provided for @clearRecords.
  ///
  /// In zh, this message translates to:
  /// **'清除记录'**
  String get clearRecords;

  /// No description provided for @clearToday.
  ///
  /// In zh, this message translates to:
  /// **'清除今日'**
  String get clearToday;

  /// No description provided for @clearLast10.
  ///
  /// In zh, this message translates to:
  /// **'清除最近 10 条'**
  String get clearLast10;

  /// No description provided for @clearLast50.
  ///
  /// In zh, this message translates to:
  /// **'清除最近 50 条'**
  String get clearLast50;

  /// No description provided for @clearAll.
  ///
  /// In zh, this message translates to:
  /// **'清除全部'**
  String get clearAll;

  /// No description provided for @confirmClear.
  ///
  /// In zh, this message translates to:
  /// **'确认清除'**
  String get confirmClear;

  /// No description provided for @clearConfirmMsg.
  ///
  /// In zh, this message translates to:
  /// **'确定要清空全部 {n} 条记录吗？'**
  String clearConfirmMsg(int n);

  /// No description provided for @clearedN.
  ///
  /// In zh, this message translates to:
  /// **'已清除 {n} 条记录'**
  String clearedN(int n);

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索标题/内容/应用'**
  String get searchHint;

  /// No description provided for @searchResultCount.
  ///
  /// In zh, this message translates to:
  /// **'搜索结果 ({n})'**
  String searchResultCount(int n);

  /// No description provided for @clearSearchFilter.
  ///
  /// In zh, this message translates to:
  /// **'清除筛选'**
  String get clearSearchFilter;

  /// No description provided for @filterTitle.
  ///
  /// In zh, this message translates to:
  /// **'筛选条件'**
  String get filterTitle;

  /// No description provided for @filterTimeAll.
  ///
  /// In zh, this message translates to:
  /// **'全部时间'**
  String get filterTimeAll;

  /// No description provided for @filterToday.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get filterToday;

  /// No description provided for @filterYesterday.
  ///
  /// In zh, this message translates to:
  /// **'昨天'**
  String get filterYesterday;

  /// No description provided for @filterLast7Days.
  ///
  /// In zh, this message translates to:
  /// **'最近 7 天'**
  String get filterLast7Days;

  /// No description provided for @filterLast30Days.
  ///
  /// In zh, this message translates to:
  /// **'最近 30 天'**
  String get filterLast30Days;

  /// No description provided for @filterCustomRange.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get filterCustomRange;

  /// No description provided for @filterDateRange.
  ///
  /// In zh, this message translates to:
  /// **'日期范围'**
  String get filterDateRange;

  /// No description provided for @filterAppName.
  ///
  /// In zh, this message translates to:
  /// **'应用名（含则筛选）'**
  String get filterAppName;

  /// No description provided for @filterPackageName.
  ///
  /// In zh, this message translates to:
  /// **'包名（含则筛选）'**
  String get filterPackageName;

  /// No description provided for @filterDeliveryStatus.
  ///
  /// In zh, this message translates to:
  /// **'送达状态'**
  String get filterDeliveryStatus;

  /// No description provided for @deliveryAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get deliveryAll;

  /// No description provided for @deliveryDeliveredOnly.
  ///
  /// In zh, this message translates to:
  /// **'已送达'**
  String get deliveryDeliveredOnly;

  /// No description provided for @deliveryNotDeliveredOnly.
  ///
  /// In zh, this message translates to:
  /// **'没发出去的'**
  String get deliveryNotDeliveredOnly;

  /// No description provided for @filterApply.
  ///
  /// In zh, this message translates to:
  /// **'应用筛选'**
  String get filterApply;

  /// No description provided for @filterReset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get filterReset;

  /// No description provided for @loadMoreHint.
  ///
  /// In zh, this message translates to:
  /// **'上拉加载更多'**
  String get loadMoreHint;

  /// No description provided for @noRecords.
  ///
  /// In zh, this message translates to:
  /// **'暂无推送记录'**
  String get noRecords;

  /// No description provided for @noMatchRecords.
  ///
  /// In zh, this message translates to:
  /// **'无匹配记录'**
  String get noMatchRecords;

  /// No description provided for @notificationDetail.
  ///
  /// In zh, this message translates to:
  /// **'通知详情'**
  String get notificationDetail;

  /// No description provided for @detailInfo.
  ///
  /// In zh, this message translates to:
  /// **'详细信息'**
  String get detailInfo;

  /// No description provided for @noTitle.
  ///
  /// In zh, this message translates to:
  /// **'（无标题）'**
  String get noTitle;

  /// No description provided for @emailSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'邮件转发通道'**
  String get emailSettingsTitle;

  /// No description provided for @noEmailChannels.
  ///
  /// In zh, this message translates to:
  /// **'暂无邮件通道'**
  String get noEmailChannels;

  /// No description provided for @clickToAdd.
  ///
  /// In zh, this message translates to:
  /// **'点击下方按钮以添加通道'**
  String get clickToAdd;

  /// No description provided for @addEmailChannel.
  ///
  /// In zh, this message translates to:
  /// **'添加邮件通道'**
  String get addEmailChannel;

  /// No description provided for @editEmailChannel.
  ///
  /// In zh, this message translates to:
  /// **'编辑邮件通道'**
  String get editEmailChannel;

  /// No description provided for @testAndSave.
  ///
  /// In zh, this message translates to:
  /// **'测试并保存'**
  String get testAndSave;

  /// No description provided for @testOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅测试'**
  String get testOnly;

  /// No description provided for @turnOn.
  ///
  /// In zh, this message translates to:
  /// **'开启'**
  String get turnOn;

  /// No description provided for @turnOff.
  ///
  /// In zh, this message translates to:
  /// **'停用'**
  String get turnOff;

  /// No description provided for @fieldRequired.
  ///
  /// In zh, this message translates to:
  /// **'必填'**
  String get fieldRequired;

  /// No description provided for @fillRequiredFieldsNamed.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：请填写以下字段：{fields}'**
  String fillRequiredFieldsNamed(String fields);

  /// No description provided for @channelName.
  ///
  /// In zh, this message translates to:
  /// **'通道名称'**
  String get channelName;

  /// No description provided for @confirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get confirmDelete;

  /// No description provided for @deleteChannelConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定删除通道「{name}」吗？其凭据与健康记录将一并清除；已推送的历史记录不受影响。'**
  String deleteChannelConfirm(String name);

  /// No description provided for @deleteKeywordConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定删除关键词「{keyword}」吗？删除后将不再参与过滤。'**
  String deleteKeywordConfirm(String keyword);

  /// No description provided for @autoSavePath.
  ///
  /// In zh, this message translates to:
  /// **'自动保存路径'**
  String get autoSavePath;

  /// No description provided for @autoSavePathDesc.
  ///
  /// In zh, this message translates to:
  /// **'每日自动归档推送历史 JSON 的保存位置'**
  String get autoSavePathDesc;

  /// No description provided for @archivePathDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认（应用专属目录）'**
  String get archivePathDefault;

  /// No description provided for @chooseFolder.
  ///
  /// In zh, this message translates to:
  /// **'选择自定义文件夹'**
  String get chooseFolder;

  /// No description provided for @resetToDefault.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认路径'**
  String get resetToDefault;

  /// No description provided for @archivePathUpdated.
  ///
  /// In zh, this message translates to:
  /// **'自动保存路径已更新'**
  String get archivePathUpdated;

  /// No description provided for @archivePathReset.
  ///
  /// In zh, this message translates to:
  /// **'已恢复默认保存路径'**
  String get archivePathReset;

  /// No description provided for @testPassed.
  ///
  /// In zh, this message translates to:
  /// **'✅ 验证通过'**
  String get testPassed;

  /// No description provided for @testFailed.
  ///
  /// In zh, this message translates to:
  /// **'❌ 验证失败'**
  String get testFailed;

  /// No description provided for @testPassedSaved.
  ///
  /// In zh, this message translates to:
  /// **'测试通过，配置已保存'**
  String get testPassedSaved;

  /// No description provided for @verifyFailed.
  ///
  /// In zh, this message translates to:
  /// **'验证失败：{msg}'**
  String verifyFailed(String msg);

  /// No description provided for @testing.
  ///
  /// In zh, this message translates to:
  /// **'正在测试…'**
  String get testing;

  /// No description provided for @channelNameHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：QQ 邮箱'**
  String get channelNameHint;

  /// No description provided for @smtpHost.
  ///
  /// In zh, this message translates to:
  /// **'SMTP 服务器'**
  String get smtpHost;

  /// No description provided for @smtpPort.
  ///
  /// In zh, this message translates to:
  /// **'端口号'**
  String get smtpPort;

  /// No description provided for @smtpAccount.
  ///
  /// In zh, this message translates to:
  /// **'SMTP 账号'**
  String get smtpAccount;

  /// No description provided for @smtpPassword.
  ///
  /// In zh, this message translates to:
  /// **'密码/授权码'**
  String get smtpPassword;

  /// No description provided for @fromEmail.
  ///
  /// In zh, this message translates to:
  /// **'发件人'**
  String get fromEmail;

  /// No description provided for @toEmail.
  ///
  /// In zh, this message translates to:
  /// **'收件人'**
  String get toEmail;

  /// No description provided for @useSSL.
  ///
  /// In zh, this message translates to:
  /// **'SSL 加密'**
  String get useSSL;

  /// No description provided for @subjectTemplate.
  ///
  /// In zh, this message translates to:
  /// **'主题模板（可选）'**
  String get subjectTemplate;

  /// No description provided for @bodyTemplate.
  ///
  /// In zh, this message translates to:
  /// **'正文模板（可选）'**
  String get bodyTemplate;

  /// No description provided for @presetDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get presetDefault;

  /// No description provided for @presetSimple.
  ///
  /// In zh, this message translates to:
  /// **'简洁'**
  String get presetSimple;

  /// No description provided for @presetDetailed.
  ///
  /// In zh, this message translates to:
  /// **'详细'**
  String get presetDetailed;

  /// No description provided for @presetTime.
  ///
  /// In zh, this message translates to:
  /// **'时间'**
  String get presetTime;

  /// No description provided for @presetCode.
  ///
  /// In zh, this message translates to:
  /// **'验证码'**
  String get presetCode;

  /// No description provided for @presetDevice.
  ///
  /// In zh, this message translates to:
  /// **'设备'**
  String get presetDevice;

  /// No description provided for @presetStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get presetStandard;

  /// No description provided for @presetComplete.
  ///
  /// In zh, this message translates to:
  /// **'完整'**
  String get presetComplete;

  /// No description provided for @presetMinimal.
  ///
  /// In zh, this message translates to:
  /// **'极简'**
  String get presetMinimal;

  /// No description provided for @availableVars.
  ///
  /// In zh, this message translates to:
  /// **'可用变量：{vars}'**
  String availableVars(String vars);

  /// No description provided for @webhookSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 推送通道'**
  String get webhookSettingsTitle;

  /// No description provided for @webhookUrlRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先输入 Webhook 地址'**
  String get webhookUrlRequired;

  /// No description provided for @webhookChannelNewTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增 Webhook 通道'**
  String get webhookChannelNewTitle;

  /// No description provided for @noWebhookChannels.
  ///
  /// In zh, this message translates to:
  /// **'暂无 Webhook 通道'**
  String get noWebhookChannels;

  /// No description provided for @channelUntitled.
  ///
  /// In zh, this message translates to:
  /// **'未命名通道'**
  String get channelUntitled;

  /// No description provided for @saveFailedPrefix.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：'**
  String get saveFailedPrefix;

  /// No description provided for @webhookErrUrlRequired.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：Webhook 地址不能为空'**
  String get webhookErrUrlRequired;

  /// No description provided for @webhookErrUrlInvalid.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：Webhook 地址必须以 http(s):// 开头'**
  String get webhookErrUrlInvalid;

  /// No description provided for @webhookCleartextWarning.
  ///
  /// In zh, this message translates to:
  /// **'明文 HTTP 会被系统拒绝：本应用禁止明文传输，这条通道的推送与探测都会失败。请改用 https:// 地址。'**
  String get webhookCleartextWarning;

  /// No description provided for @webhookErrSecretRequired.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：该平台必需的凭据（签名密钥或 Token）不能为空，缺失将被服务端直接拒收'**
  String get webhookErrSecretRequired;

  /// No description provided for @addChannel.
  ///
  /// In zh, this message translates to:
  /// **'添加通道'**
  String get addChannel;

  /// No description provided for @webhookDesc1.
  ///
  /// In zh, this message translates to:
  /// **'支持同时配置多个 Webhook 通道，每个通道均可独立开关'**
  String get webhookDesc1;

  /// No description provided for @webhookDesc2.
  ///
  /// In zh, this message translates to:
  /// **'自动识别企业微信、钉钉、飞书等平台格式'**
  String get webhookDesc2;

  /// No description provided for @webhookDesc3.
  ///
  /// In zh, this message translates to:
  /// **'新增通道默认启用'**
  String get webhookDesc3;

  /// No description provided for @webhookChannelNameHint.
  ///
  /// In zh, this message translates to:
  /// **'可选，例如 企业微信·通知'**
  String get webhookChannelNameHint;

  /// No description provided for @webhookUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 地址'**
  String get webhookUrlLabel;

  /// No description provided for @webhookUrlPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'https://example.com/webhook'**
  String get webhookUrlPlaceholder;

  /// No description provided for @webhookSecretLabel.
  ///
  /// In zh, this message translates to:
  /// **'签名密钥（可选）'**
  String get webhookSecretLabel;

  /// No description provided for @webhookSigned.
  ///
  /// In zh, this message translates to:
  /// **'已签名'**
  String get webhookSigned;

  /// No description provided for @webhookTemplateLabel.
  ///
  /// In zh, this message translates to:
  /// **'推送模板（可选）'**
  String get webhookTemplateLabel;

  /// No description provided for @webhookFormatLabel.
  ///
  /// In zh, this message translates to:
  /// **'消息格式'**
  String get webhookFormatLabel;

  /// No description provided for @webhookHttpMethodLabel.
  ///
  /// In zh, this message translates to:
  /// **'请求方法'**
  String get webhookHttpMethodLabel;

  /// No description provided for @webhookHeadersLabel.
  ///
  /// In zh, this message translates to:
  /// **'自定义请求头（可选）'**
  String get webhookHeadersLabel;

  /// No description provided for @webhookHeadersHint.
  ///
  /// In zh, this message translates to:
  /// **'每行一个，格式为 Name: Value，例如 X-Api-Key: xxx'**
  String get webhookHeadersHint;

  /// No description provided for @feishuMarkdownDowngradeHint.
  ///
  /// In zh, this message translates to:
  /// **'飞书自定义机器人不支持 markdown，将降级为纯文本发送（markdown 符号将原样显示）。建议使用 text 格式。'**
  String get feishuMarkdownDowngradeHint;

  /// No description provided for @webhookTemplateHint.
  ///
  /// In zh, this message translates to:
  /// **'留空时使用预置模板；支持的变量：'**
  String get webhookTemplateHint;

  /// No description provided for @platformWechat.
  ///
  /// In zh, this message translates to:
  /// **'WeCom'**
  String get platformWechat;

  /// No description provided for @platformDingtalk.
  ///
  /// In zh, this message translates to:
  /// **'DingTalk'**
  String get platformDingtalk;

  /// No description provided for @platformFeishu.
  ///
  /// In zh, this message translates to:
  /// **'Feishu'**
  String get platformFeishu;

  /// No description provided for @platformSlack.
  ///
  /// In zh, this message translates to:
  /// **'Slack'**
  String get platformSlack;

  /// No description provided for @platformDiscord.
  ///
  /// In zh, this message translates to:
  /// **'Discord'**
  String get platformDiscord;

  /// No description provided for @platformGeneric.
  ///
  /// In zh, this message translates to:
  /// **'通用 JSON'**
  String get platformGeneric;

  /// No description provided for @platformWechatDesc.
  ///
  /// In zh, this message translates to:
  /// **'文本格式推送'**
  String get platformWechatDesc;

  /// No description provided for @platformFnthinkDesc.
  ///
  /// In zh, this message translates to:
  /// **'自家幻念端点：URL 带端点口令，POST JSON，2xx 即受理'**
  String get platformFnthinkDesc;

  /// No description provided for @platformGenericDesc.
  ///
  /// In zh, this message translates to:
  /// **'自定义 JSON 格式'**
  String get platformGenericDesc;

  /// No description provided for @channelTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'渠道类型'**
  String get channelTypeLabel;

  /// No description provided for @channelTypeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动识别'**
  String get channelTypeAuto;

  /// No description provided for @channelTypeAutoWith.
  ///
  /// In zh, this message translates to:
  /// **'自动识别（{type}）'**
  String channelTypeAutoWith(String type);

  /// No description provided for @selectChannelType.
  ///
  /// In zh, this message translates to:
  /// **'选择推送渠道'**
  String get selectChannelType;

  /// No description provided for @channelTypeWechat.
  ///
  /// In zh, this message translates to:
  /// **'企业微信群机器人'**
  String get channelTypeWechat;

  /// No description provided for @channelTypeDingtalk.
  ///
  /// In zh, this message translates to:
  /// **'钉钉群机器人'**
  String get channelTypeDingtalk;

  /// No description provided for @channelTypeFeishu.
  ///
  /// In zh, this message translates to:
  /// **'飞书群机器人'**
  String get channelTypeFeishu;

  /// No description provided for @channelTypeTelegram.
  ///
  /// In zh, this message translates to:
  /// **'Telegram'**
  String get channelTypeTelegram;

  /// No description provided for @channelTypeBark.
  ///
  /// In zh, this message translates to:
  /// **'Bark'**
  String get channelTypeBark;

  /// No description provided for @channelTypeServerChan.
  ///
  /// In zh, this message translates to:
  /// **'Server酱'**
  String get channelTypeServerChan;

  /// No description provided for @channelTypePushPlus.
  ///
  /// In zh, this message translates to:
  /// **'PushPlus'**
  String get channelTypePushPlus;

  /// No description provided for @channelTypeGeneric.
  ///
  /// In zh, this message translates to:
  /// **'通用 Webhook'**
  String get channelTypeGeneric;

  /// No description provided for @signingHintWechat.
  ///
  /// In zh, this message translates to:
  /// **'企业微信群机器人开启「签名校验」后生成的密钥'**
  String get signingHintWechat;

  /// No description provided for @signingHintDingtalk.
  ///
  /// In zh, this message translates to:
  /// **'钉钉机器人开启「加签」后生成的密钥（SEC 开头）'**
  String get signingHintDingtalk;

  /// No description provided for @signingHintFeishu.
  ///
  /// In zh, this message translates to:
  /// **'飞书自定义机器人开启「签名校验」后的密钥'**
  String get signingHintFeishu;

  /// No description provided for @signingHintTelegram.
  ///
  /// In zh, this message translates to:
  /// **'Telegram 使用 Bot Token 鉴权，无需签名密钥'**
  String get signingHintTelegram;

  /// No description provided for @signingHintBark.
  ///
  /// In zh, this message translates to:
  /// **'Bark 使用设备 Key 鉴权，无需签名密钥'**
  String get signingHintBark;

  /// No description provided for @signingHintServerChan.
  ///
  /// In zh, this message translates to:
  /// **'Server酱 使用 SendKey 鉴权，无需签名密钥'**
  String get signingHintServerChan;

  /// No description provided for @signingHintPushPlus.
  ///
  /// In zh, this message translates to:
  /// **'PushPlus 使用 Token 鉴权，无需签名密钥'**
  String get signingHintPushPlus;

  /// No description provided for @signingHintGeneric.
  ///
  /// In zh, this message translates to:
  /// **'自建服务端校验签名用的密钥（通过 X-Signature 头传递）'**
  String get signingHintGeneric;

  /// No description provided for @msgFormatDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认格式'**
  String get msgFormatDefault;

  /// No description provided for @msgFormatText.
  ///
  /// In zh, this message translates to:
  /// **'纯文本'**
  String get msgFormatText;

  /// No description provided for @urlEmpty.
  ///
  /// In zh, this message translates to:
  /// **'待输入'**
  String get urlEmpty;

  /// No description provided for @urlPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'请输入 Webhook URL'**
  String get urlPlaceholder;

  /// No description provided for @permSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'权限设置'**
  String get permSettingsTitle;

  /// No description provided for @essentialPerms.
  ///
  /// In zh, this message translates to:
  /// **'必要权限'**
  String get essentialPerms;

  /// No description provided for @notifAccessPerm.
  ///
  /// In zh, this message translates to:
  /// **'通知访问权限'**
  String get notifAccessPerm;

  /// No description provided for @allowNotifications.
  ///
  /// In zh, this message translates to:
  /// **'允许通知'**
  String get allowNotifications;

  /// No description provided for @ignoreBatteryOpt.
  ///
  /// In zh, this message translates to:
  /// **'忽略电池优化'**
  String get ignoreBatteryOpt;

  /// No description provided for @vendorBgSettings.
  ///
  /// In zh, this message translates to:
  /// **'厂商后台设置'**
  String get vendorBgSettings;

  /// No description provided for @xiaomiAutoStart.
  ///
  /// In zh, this message translates to:
  /// **'小米自启动'**
  String get xiaomiAutoStart;

  /// No description provided for @meizuBgRun.
  ///
  /// In zh, this message translates to:
  /// **'魅族后台运行'**
  String get meizuBgRun;

  /// No description provided for @huaweiProtected.
  ///
  /// In zh, this message translates to:
  /// **'华为自启动/受保护应用'**
  String get huaweiProtected;

  /// No description provided for @oppoAutoStart.
  ///
  /// In zh, this message translates to:
  /// **'OPPO自启动管理'**
  String get oppoAutoStart;

  /// No description provided for @vivoBgStart.
  ///
  /// In zh, this message translates to:
  /// **'vivo后台启动管理'**
  String get vivoBgStart;

  /// No description provided for @samsungSettings.
  ///
  /// In zh, this message translates to:
  /// **'三星设备设置'**
  String get samsungSettings;

  /// No description provided for @nativeAndroid.
  ///
  /// In zh, this message translates to:
  /// **'原生Android设置'**
  String get nativeAndroid;

  /// No description provided for @optionalPerms.
  ///
  /// In zh, this message translates to:
  /// **'非必要权限'**
  String get optionalPerms;

  /// No description provided for @smsPerm.
  ///
  /// In zh, this message translates to:
  /// **'短信权限'**
  String get smsPerm;

  /// No description provided for @smsPermDesc.
  ///
  /// In zh, this message translates to:
  /// **'用于获取短信发送者号码和内容'**
  String get smsPermDesc;

  /// No description provided for @phonePerm.
  ///
  /// In zh, this message translates to:
  /// **'电话权限'**
  String get phonePerm;

  /// No description provided for @phonePermDesc.
  ///
  /// In zh, this message translates to:
  /// **'用于获取来电号码和通话状态'**
  String get phonePermDesc;

  /// No description provided for @appListPerm.
  ///
  /// In zh, this message translates to:
  /// **'应用列表权限'**
  String get appListPerm;

  /// No description provided for @appListPermDesc.
  ///
  /// In zh, this message translates to:
  /// **'非必要权限用于提升特定功能的准确性'**
  String get appListPermDesc;

  /// No description provided for @appListPermTitle.
  ///
  /// In zh, this message translates to:
  /// **'需要应用列表权限'**
  String get appListPermTitle;

  /// No description provided for @appListPermMsg.
  ///
  /// In zh, this message translates to:
  /// **'此权限用于读取已安装应用列表，以支持按应用过滤通知。\n\n点击「允许」后将跳转至系统设置页，请手动授予权限。'**
  String get appListPermMsg;

  /// No description provided for @appListPermGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'应用列表权限需由系统放行'**
  String get appListPermGuideTitle;

  /// No description provided for @appListPermGuideMsg.
  ///
  /// In zh, this message translates to:
  /// **'系统里这一项名为「读取已安装的应用列表」（部分机型位于「权限」页，部分位于「其他权限」或「应用权限」中）。\n\n点「去开启」将跳转至本应用的系统设置页，请找到该项并允许；设置完成后返回应用即可生效。'**
  String get appListPermGuideMsg;

  /// No description provided for @autostartGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'自启动需在厂商设置中开启'**
  String get autostartGuideTitle;

  /// No description provided for @autostartGuideMsg.
  ///
  /// In zh, this message translates to:
  /// **'自启动不属于 Android 的标准权限，各厂商将其置于自家的管家类应用内，系统没有统一开关，应用内亦无法申请。\n\n点「去开启」将跳转至本机对应的设置页，请将本应用设为「允许自启动」；设置完成后返回应用即可生效。'**
  String get autostartGuideMsg;

  /// No description provided for @appListPermExtra.
  ///
  /// In zh, this message translates to:
  /// **'用于获取已安装应用列表，支持按应用过滤通知功能'**
  String get appListPermExtra;

  /// No description provided for @appListPermUnknown.
  ///
  /// In zh, this message translates to:
  /// **'该系统版本不提供明确状态，以能否读取应用列表为准'**
  String get appListPermUnknown;

  /// No description provided for @clickToSettings.
  ///
  /// In zh, this message translates to:
  /// **'点击前往设置'**
  String get clickToSettings;

  /// No description provided for @samsungSmartManagerDesc.
  ///
  /// In zh, this message translates to:
  /// **'请在智能管理器中将本应用加入自启动白名单'**
  String get samsungSmartManagerDesc;

  /// No description provided for @nativeBatteryOptDesc.
  ///
  /// In zh, this message translates to:
  /// **'请在系统设置中确认电池优化已关闭'**
  String get nativeBatteryOptDesc;

  /// No description provided for @exactAlarmTitle.
  ///
  /// In zh, this message translates to:
  /// **'精确闹钟（准时推送）'**
  String get exactAlarmTitle;

  /// No description provided for @exactAlarmDesc.
  ///
  /// In zh, this message translates to:
  /// **'延迟/定时推送可更准时触发；Android 12 及以上需系统授权'**
  String get exactAlarmDesc;

  /// No description provided for @exactAlarmGranted.
  ///
  /// In zh, this message translates to:
  /// **'已授权'**
  String get exactAlarmGranted;

  /// No description provided for @exactAlarmNeedGrant.
  ///
  /// In zh, this message translates to:
  /// **'点击以授权'**
  String get exactAlarmNeedGrant;

  /// No description provided for @keepAliveGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'后台保活引导'**
  String get keepAliveGuideTitle;

  /// No description provided for @keepAliveGuideDesc.
  ///
  /// In zh, this message translates to:
  /// **'部分系统会限制后台服务，可能导致无法接收通知。按以下步骤设置可提高稳定性：'**
  String get keepAliveGuideDesc;

  /// No description provided for @keepAliveStep1.
  ///
  /// In zh, this message translates to:
  /// **'省电策略设为不限制'**
  String get keepAliveStep1;

  /// No description provided for @keepAliveStep2.
  ///
  /// In zh, this message translates to:
  /// **'允许自启动'**
  String get keepAliveStep2;

  /// No description provided for @keepAliveStepAssoc.
  ///
  /// In zh, this message translates to:
  /// **'允许关联启动（荣耀/华为等系统需要）'**
  String get keepAliveStepAssoc;

  /// No description provided for @keepAliveStep3.
  ///
  /// In zh, this message translates to:
  /// **'后台运行不受限（任务锁定）'**
  String get keepAliveStep3;

  /// No description provided for @keepAliveStep4.
  ///
  /// In zh, this message translates to:
  /// **'确认已开启通知使用权'**
  String get keepAliveStep4;

  /// No description provided for @keepAliveXiaomiTitle.
  ///
  /// In zh, this message translates to:
  /// **'小米 / 红米 / POCO：系统侧还有这几项'**
  String get keepAliveXiaomiTitle;

  /// No description provided for @keepAliveXiaomiSteps.
  ///
  /// In zh, this message translates to:
  /// **'省电策略 → 无限制（应用信息 → 省电策略）\n电池优化 → 不优化（设置 → 应用 → 特殊权限）\n自启动、关联启动 → 允许（手机管家 → 应用管理 → 权限）\n任务锁定 → 在最近任务里下拉这张卡片\n锁屏后断开数据 → 从不（省电与电池 → 齿轮）\n睡眠模式、夜间省电 → 关闭\nWLAN 助理 → 锁屏后休眠 WLAN → 关闭\n通知管理 → 锁屏通知与横幅 → 允许'**
  String get keepAliveXiaomiSteps;

  /// No description provided for @keepAliveXiaomiNote.
  ///
  /// In zh, this message translates to:
  /// **'名称取自小米官方说明；HyperOS 与 MIUI 各版本叫法可能不同、路径可能不一样，按括号里的上一级菜单找。这几项本机读不到，只能你自己看一眼。'**
  String get keepAliveXiaomiNote;

  /// No description provided for @fnthinkSelfCheckDesc.
  ///
  /// In zh, this message translates to:
  /// **'跑一轮收取，把这一屏的读数拼成一段可复制文本（不含消息正文、地址码与签名）。'**
  String get fnthinkSelfCheckDesc;

  /// No description provided for @fnthinkSelfCheckAt.
  ///
  /// In zh, this message translates to:
  /// **'采集时间：{at}'**
  String fnthinkSelfCheckAt(String at);

  /// No description provided for @fnthinkSelfCheckCopied.
  ///
  /// In zh, this message translates to:
  /// **'自检结果已复制到剪贴板'**
  String get fnthinkSelfCheckCopied;

  /// No description provided for @notes.
  ///
  /// In zh, this message translates to:
  /// **'说明'**
  String get notes;

  /// No description provided for @allow.
  ///
  /// In zh, this message translates to:
  /// **'允许'**
  String get allow;

  /// No description provided for @reject.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get reject;

  /// No description provided for @batteryTitle.
  ///
  /// In zh, this message translates to:
  /// **'电量'**
  String get batteryTitle;

  /// No description provided for @addRule.
  ///
  /// In zh, this message translates to:
  /// **'添加规则'**
  String get addRule;

  /// No description provided for @charging.
  ///
  /// In zh, this message translates to:
  /// **'充电中'**
  String get charging;

  /// No description provided for @notCharging.
  ///
  /// In zh, this message translates to:
  /// **'未充电'**
  String get notCharging;

  /// No description provided for @reminderSettings.
  ///
  /// In zh, this message translates to:
  /// **'提醒设置'**
  String get reminderSettings;

  /// No description provided for @batteryNotifToggle.
  ///
  /// In zh, this message translates to:
  /// **'电量通知总开关'**
  String get batteryNotifToggle;

  /// No description provided for @notifToggleDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后，以下提醒方可生效'**
  String get notifToggleDesc;

  /// No description provided for @notifRules.
  ///
  /// In zh, this message translates to:
  /// **'通知规则'**
  String get notifRules;

  /// No description provided for @batteryNotes1.
  ///
  /// In zh, this message translates to:
  /// **'低电量提醒仅在非充电状态下触发'**
  String get batteryNotes1;

  /// No description provided for @batteryNotes2.
  ///
  /// In zh, this message translates to:
  /// **'电量回升到阈值以上才会重置提醒状态'**
  String get batteryNotes2;

  /// No description provided for @batteryNotes3.
  ///
  /// In zh, this message translates to:
  /// **'电量通知随通知监听服务一同运行'**
  String get batteryNotes3;

  /// No description provided for @batteryNotes4.
  ///
  /// In zh, this message translates to:
  /// **'点击规则可编辑；左滑或长按可删除'**
  String get batteryNotes4;

  /// No description provided for @closeBatteryOpt.
  ///
  /// In zh, this message translates to:
  /// **'关闭电池优化限制'**
  String get closeBatteryOpt;

  /// No description provided for @batteryOptDesc.
  ///
  /// In zh, this message translates to:
  /// **'息屏后系统会限制后台运行，可能导致通知监听服务中断'**
  String get batteryOptDesc;

  /// No description provided for @ruleStartCharging.
  ///
  /// In zh, this message translates to:
  /// **'设备接入充电器时推送'**
  String get ruleStartCharging;

  /// No description provided for @ruleStopCharging.
  ///
  /// In zh, this message translates to:
  /// **'设备断开充电器时推送'**
  String get ruleStopCharging;

  /// No description provided for @ruleAboveThreshold.
  ///
  /// In zh, this message translates to:
  /// **'电量达到 {n}% 时推送'**
  String ruleAboveThreshold(int n);

  /// No description provided for @ruleBelowThreshold.
  ///
  /// In zh, this message translates to:
  /// **'电量低于 {n}% 时推送'**
  String ruleBelowThreshold(int n);

  /// No description provided for @ruleEqualThreshold.
  ///
  /// In zh, this message translates to:
  /// **'电量等于 {n}% 时推送'**
  String ruleEqualThreshold(int n);

  /// No description provided for @ruleUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知规则类型'**
  String get ruleUnknown;

  /// No description provided for @confirmDeleteRule.
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get confirmDeleteRule;

  /// No description provided for @confirmDeleteRuleMsg.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除规则「{title}」吗？'**
  String confirmDeleteRuleMsg(String title);

  /// No description provided for @editRule.
  ///
  /// In zh, this message translates to:
  /// **'编辑规则'**
  String get editRule;

  /// No description provided for @ruleType.
  ///
  /// In zh, this message translates to:
  /// **'规则类型'**
  String get ruleType;

  /// No description provided for @startCharging.
  ///
  /// In zh, this message translates to:
  /// **'开始充电'**
  String get startCharging;

  /// No description provided for @stopCharging.
  ///
  /// In zh, this message translates to:
  /// **'断开充电'**
  String get stopCharging;

  /// No description provided for @belowValue.
  ///
  /// In zh, this message translates to:
  /// **'低于某值'**
  String get belowValue;

  /// No description provided for @aboveValue.
  ///
  /// In zh, this message translates to:
  /// **'高于某值'**
  String get aboveValue;

  /// No description provided for @equalValue.
  ///
  /// In zh, this message translates to:
  /// **'等于某值'**
  String get equalValue;

  /// No description provided for @threshold.
  ///
  /// In zh, this message translates to:
  /// **'电量阈值（%）'**
  String get threshold;

  /// No description provided for @customTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义标题（可选）'**
  String get customTitle;

  /// No description provided for @customTitleHint.
  ///
  /// In zh, this message translates to:
  /// **'留空时使用默认标题'**
  String get customTitleHint;

  /// No description provided for @batteryReminder.
  ///
  /// In zh, this message translates to:
  /// **'电量提醒'**
  String get batteryReminder;

  /// No description provided for @setDeviceName.
  ///
  /// In zh, this message translates to:
  /// **'设置设备名称'**
  String get setDeviceName;

  /// No description provided for @deviceNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'设备名称'**
  String get deviceNameLabel;

  /// No description provided for @author.
  ///
  /// In zh, this message translates to:
  /// **'作者：幻念团队 fnthinklevi'**
  String get author;

  /// No description provided for @ruleListTitle.
  ///
  /// In zh, this message translates to:
  /// **'规则管理'**
  String get ruleListTitle;

  /// No description provided for @ruleNew.
  ///
  /// In zh, this message translates to:
  /// **'新规则'**
  String get ruleNew;

  /// No description provided for @ruleNoCondition.
  ///
  /// In zh, this message translates to:
  /// **'无条件'**
  String get ruleNoCondition;

  /// No description provided for @ruleNoAction.
  ///
  /// In zh, this message translates to:
  /// **'无动作'**
  String get ruleNoAction;

  /// No description provided for @ruleListEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无规则'**
  String get ruleListEmpty;

  /// No description provided for @ruleAddFirst.
  ///
  /// In zh, this message translates to:
  /// **'添加第一条规则'**
  String get ruleAddFirst;

  /// No description provided for @rulePriorityBadge.
  ///
  /// In zh, this message translates to:
  /// **'优先级 {n}'**
  String rulePriorityBadge(int n);

  /// No description provided for @ruleGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'规则约束介绍'**
  String get ruleGuideTitle;

  /// No description provided for @ruleGuideAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加规则'**
  String get ruleGuideAdd;

  /// No description provided for @ruleGuideAddDesc.
  ///
  /// In zh, this message translates to:
  /// **'点击右上角「+」或右下角浮动按钮以创建新规则'**
  String get ruleGuideAddDesc;

  /// No description provided for @ruleGuideCondition.
  ///
  /// In zh, this message translates to:
  /// **'设置条件'**
  String get ruleGuideCondition;

  /// No description provided for @ruleGuideConditionDesc.
  ///
  /// In zh, this message translates to:
  /// **'配置规则的触发条件（IF），例如应用包名、关键词、时间等'**
  String get ruleGuideConditionDesc;

  /// No description provided for @ruleGuideAction.
  ///
  /// In zh, this message translates to:
  /// **'执行动作'**
  String get ruleGuideAction;

  /// No description provided for @ruleGuideActionDesc.
  ///
  /// In zh, this message translates to:
  /// **'设置条件满足后执行的动作（THEN），例如推送通知、静默忽略等'**
  String get ruleGuideActionDesc;

  /// No description provided for @ruleGuideEnable.
  ///
  /// In zh, this message translates to:
  /// **'启用规则'**
  String get ruleGuideEnable;

  /// No description provided for @ruleGuideEnableDesc.
  ///
  /// In zh, this message translates to:
  /// **'通过开关控制规则是否生效，未启用的规则不会执行'**
  String get ruleGuideEnableDesc;

  /// No description provided for @ruleGuideTip.
  ///
  /// In zh, this message translates to:
  /// **'提示：规则按优先级顺序执行，匹配第一条规则后即停止。可通过编辑规则调整优先级。'**
  String get ruleGuideTip;

  /// No description provided for @ruleGuideGotIt.
  ///
  /// In zh, this message translates to:
  /// **'了解'**
  String get ruleGuideGotIt;

  /// No description provided for @ruleHelp.
  ///
  /// In zh, this message translates to:
  /// **'使用帮助'**
  String get ruleHelp;

  /// No description provided for @ruleAddTooltip.
  ///
  /// In zh, this message translates to:
  /// **'添加规则'**
  String get ruleAddTooltip;

  /// No description provided for @ruleDeleteMsg.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除规则「{name}」吗？'**
  String ruleDeleteMsg(String name);

  /// No description provided for @ruleEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑规则'**
  String get ruleEditTitle;

  /// No description provided for @ruleName.
  ///
  /// In zh, this message translates to:
  /// **'规则名称'**
  String get ruleName;

  /// No description provided for @ruleNameHint.
  ///
  /// In zh, this message translates to:
  /// **'请输入规则名称'**
  String get ruleNameHint;

  /// No description provided for @ruleDescription.
  ///
  /// In zh, this message translates to:
  /// **'规则描述'**
  String get ruleDescription;

  /// No description provided for @ruleDescriptionHint.
  ///
  /// In zh, this message translates to:
  /// **'可选；用于描述规则用途'**
  String get ruleDescriptionHint;

  /// No description provided for @ruleConditions.
  ///
  /// In zh, this message translates to:
  /// **'条件（IF）'**
  String get ruleConditions;

  /// No description provided for @ruleActions.
  ///
  /// In zh, this message translates to:
  /// **'动作（THEN）'**
  String get ruleActions;

  /// No description provided for @ruleAddCondition.
  ///
  /// In zh, this message translates to:
  /// **'添加条件'**
  String get ruleAddCondition;

  /// No description provided for @ruleAddAction.
  ///
  /// In zh, this message translates to:
  /// **'添加动作'**
  String get ruleAddAction;

  /// No description provided for @rulePriority.
  ///
  /// In zh, this message translates to:
  /// **'规则优先级'**
  String get rulePriority;

  /// No description provided for @rulePriorityNote.
  ///
  /// In zh, this message translates to:
  /// **'优先级越高，规则越先执行。相同优先级按添加顺序执行。'**
  String get rulePriorityNote;

  /// No description provided for @rulePDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认 (0)'**
  String get rulePDefault;

  /// No description provided for @rulePLow.
  ///
  /// In zh, this message translates to:
  /// **'低 (50)'**
  String get rulePLow;

  /// No description provided for @rulePMedium.
  ///
  /// In zh, this message translates to:
  /// **'中 (100)'**
  String get rulePMedium;

  /// No description provided for @rulePHigh.
  ///
  /// In zh, this message translates to:
  /// **'高 (200)'**
  String get rulePHigh;

  /// No description provided for @rulePHighest.
  ///
  /// In zh, this message translates to:
  /// **'最高 (500)'**
  String get rulePHighest;

  /// No description provided for @rulePriorityCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义…'**
  String get rulePriorityCustom;

  /// No description provided for @rulePriorityCustomValue.
  ///
  /// In zh, this message translates to:
  /// **'自定义…（{value}）'**
  String rulePriorityCustomValue(int value);

  /// No description provided for @rulePriorityCustomTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义优先级'**
  String get rulePriorityCustomTitle;

  /// No description provided for @rulePriorityCustomHint.
  ///
  /// In zh, this message translates to:
  /// **'0-500 的整数'**
  String get rulePriorityCustomHint;

  /// No description provided for @rulePriorityCustomInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入 0-500 的整数'**
  String get rulePriorityCustomInvalid;

  /// No description provided for @ruleAppScope.
  ///
  /// In zh, this message translates to:
  /// **'适用应用'**
  String get ruleAppScope;

  /// No description provided for @ruleAppScopeAll.
  ///
  /// In zh, this message translates to:
  /// **'全部应用'**
  String get ruleAppScopeAll;

  /// No description provided for @ruleAppScopeExcluded.
  ///
  /// In zh, this message translates to:
  /// **'已排除 {n} 个应用'**
  String ruleAppScopeExcluded(int n);

  /// No description provided for @ruleAppScopeDesc.
  ///
  /// In zh, this message translates to:
  /// **'被排除的应用不再匹配本规则'**
  String get ruleAppScopeDesc;

  /// No description provided for @ruleAppPickTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择适用应用'**
  String get ruleAppPickTitle;

  /// No description provided for @ruleAppNoPermission.
  ///
  /// In zh, this message translates to:
  /// **'无应用列表读取权限，无法加载应用列表'**
  String get ruleAppNoPermission;

  /// No description provided for @ruleMergeWindowRow.
  ///
  /// In zh, this message translates to:
  /// **'聚合等待时长'**
  String get ruleMergeWindowRow;

  /// No description provided for @ruleMergeWindowSummary.
  ///
  /// In zh, this message translates to:
  /// **'等待 {n} 秒'**
  String ruleMergeWindowSummary(int n);

  /// No description provided for @ruleMergeWindowPresets.
  ///
  /// In zh, this message translates to:
  /// **'常用时长（点击以填入）：'**
  String get ruleMergeWindowPresets;

  /// No description provided for @ruleMergeWindowInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入 5-86400 的整数（最小 5 秒）'**
  String get ruleMergeWindowInvalid;

  /// No description provided for @historyActionBlockAppShort.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽该应用'**
  String get historyActionBlockAppShort;

  /// No description provided for @historyActionBlockContentShort.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽内容'**
  String get historyActionBlockContentShort;

  /// No description provided for @historyBlockContentDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增黑名单关键词'**
  String get historyBlockContentDialogTitle;

  /// No description provided for @historyBlockContentEditHint.
  ///
  /// In zh, this message translates to:
  /// **'可编辑后保存，含此文本的通知将被屏蔽'**
  String get historyBlockContentEditHint;

  /// No description provided for @historyBlockContentSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已加入黑名单关键词'**
  String get historyBlockContentSuccess;

  /// No description provided for @historyBlockContentDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'该关键词已在黑名单中'**
  String get historyBlockContentDuplicate;

  /// No description provided for @historyBlockAppRemoved.
  ///
  /// In zh, this message translates to:
  /// **'已将「{app}」移出推送白名单'**
  String historyBlockAppRemoved(String app);

  /// No description provided for @historyBlockAppAdded.
  ///
  /// In zh, this message translates to:
  /// **'已将「{app}」加入屏蔽名单'**
  String historyBlockAppAdded(String app);

  /// No description provided for @historyBlockAppAlreadyBlocked.
  ///
  /// In zh, this message translates to:
  /// **'「{app}」已在屏蔽名单中'**
  String historyBlockAppAlreadyBlocked(String app);

  /// No description provided for @historyBlockNoAppName.
  ///
  /// In zh, this message translates to:
  /// **'该记录缺少应用信息，无法屏蔽'**
  String get historyBlockNoAppName;

  /// No description provided for @historyBlockNoText.
  ///
  /// In zh, this message translates to:
  /// **'该记录无文本内容，无法屏蔽'**
  String get historyBlockNoText;

  /// No description provided for @ruleSelect.
  ///
  /// In zh, this message translates to:
  /// **'请选择'**
  String get ruleSelect;

  /// No description provided for @ruleEditCondition.
  ///
  /// In zh, this message translates to:
  /// **'编辑条件'**
  String get ruleEditCondition;

  /// No description provided for @ruleAddConditionTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加条件'**
  String get ruleAddConditionTitle;

  /// No description provided for @ruleConditionType.
  ///
  /// In zh, this message translates to:
  /// **'条件类型'**
  String get ruleConditionType;

  /// No description provided for @ruleConditionValue.
  ///
  /// In zh, this message translates to:
  /// **'条件值'**
  String get ruleConditionValue;

  /// No description provided for @ruleLogic.
  ///
  /// In zh, this message translates to:
  /// **'逻辑运算符'**
  String get ruleLogic;

  /// No description provided for @ruleEditAction.
  ///
  /// In zh, this message translates to:
  /// **'编辑动作'**
  String get ruleEditAction;

  /// No description provided for @ruleAddActionTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加动作'**
  String get ruleAddActionTitle;

  /// No description provided for @ruleActionType.
  ///
  /// In zh, this message translates to:
  /// **'动作类型'**
  String get ruleActionType;

  /// No description provided for @ruleDelayTitle.
  ///
  /// In zh, this message translates to:
  /// **'延迟推送参数（至少填写一项）'**
  String get ruleDelayTitle;

  /// No description provided for @ruleDelaySeconds.
  ///
  /// In zh, this message translates to:
  /// **'延迟秒数'**
  String get ruleDelaySeconds;

  /// No description provided for @ruleDelaySecondsHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 60 表示延迟 1 分钟'**
  String get ruleDelaySecondsHint;

  /// No description provided for @ruleScheduleTime.
  ///
  /// In zh, this message translates to:
  /// **'定时时间'**
  String get ruleScheduleTime;

  /// No description provided for @ruleScheduleTimeHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 22:00（当日到点推送）'**
  String get ruleScheduleTimeHint;

  /// No description provided for @ruleBasicInfo.
  ///
  /// In zh, this message translates to:
  /// **'基本信息'**
  String get ruleBasicInfo;

  /// No description provided for @ruleEnableRule.
  ///
  /// In zh, this message translates to:
  /// **'启用规则'**
  String get ruleEnableRule;

  /// No description provided for @ruleEmptyConditions.
  ///
  /// In zh, this message translates to:
  /// **'暂无条件，点击即可添加'**
  String get ruleEmptyConditions;

  /// No description provided for @ruleEmptyActions.
  ///
  /// In zh, this message translates to:
  /// **'暂无动作，点击即可添加'**
  String get ruleEmptyActions;

  /// No description provided for @ruleDelayMinute.
  ///
  /// In zh, this message translates to:
  /// **'延迟 {n} 分钟'**
  String ruleDelayMinute(int n);

  /// No description provided for @ruleDelaySecond.
  ///
  /// In zh, this message translates to:
  /// **'延迟 {n} 秒'**
  String ruleDelaySecond(int n);

  /// No description provided for @ruleScheduleAt.
  ///
  /// In zh, this message translates to:
  /// **'定时 {t}'**
  String ruleScheduleAt(String t);

  /// No description provided for @condPackage.
  ///
  /// In zh, this message translates to:
  /// **'应用包名'**
  String get condPackage;

  /// No description provided for @condTitleContains.
  ///
  /// In zh, this message translates to:
  /// **'标题包含'**
  String get condTitleContains;

  /// No description provided for @condTitleNotContains.
  ///
  /// In zh, this message translates to:
  /// **'标题不包含'**
  String get condTitleNotContains;

  /// No description provided for @condContentContains.
  ///
  /// In zh, this message translates to:
  /// **'内容包含'**
  String get condContentContains;

  /// No description provided for @condContentNotContains.
  ///
  /// In zh, this message translates to:
  /// **'内容不包含'**
  String get condContentNotContains;

  /// No description provided for @condPriority.
  ///
  /// In zh, this message translates to:
  /// **'通知优先级'**
  String get condPriority;

  /// No description provided for @mergeWindowSeconds.
  ///
  /// In zh, this message translates to:
  /// **'合并窗口（秒）'**
  String get mergeWindowSeconds;

  /// No description provided for @mergeWindowHint.
  ///
  /// In zh, this message translates to:
  /// **'默认 5 秒；同一应用的通知在此窗口内合并为一条推送'**
  String get mergeWindowHint;

  /// No description provided for @condTimeRange.
  ///
  /// In zh, this message translates to:
  /// **'时间范围'**
  String get condTimeRange;

  /// No description provided for @condRegex.
  ///
  /// In zh, this message translates to:
  /// **'正则表达式'**
  String get condRegex;

  /// No description provided for @condChargingState.
  ///
  /// In zh, this message translates to:
  /// **'充电状态'**
  String get condChargingState;

  /// No description provided for @condNetworkType.
  ///
  /// In zh, this message translates to:
  /// **'网络类型'**
  String get condNetworkType;

  /// No description provided for @condUnknown.
  ///
  /// In zh, this message translates to:
  /// **'不认得的条件类型'**
  String get condUnknown;

  /// No description provided for @hintPackage.
  ///
  /// In zh, this message translates to:
  /// **'例如：com.example.app'**
  String get hintPackage;

  /// No description provided for @hintKeyword.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词'**
  String get hintKeyword;

  /// No description provided for @hintPriority.
  ///
  /// In zh, this message translates to:
  /// **'高/中/低'**
  String get hintPriority;

  /// No description provided for @hintTimeRange.
  ///
  /// In zh, this message translates to:
  /// **'09:00-18:00'**
  String get hintTimeRange;

  /// No description provided for @hintRegex.
  ///
  /// In zh, this message translates to:
  /// **'正则表达式'**
  String get hintRegex;

  /// No description provided for @hintUnknown.
  ///
  /// In zh, this message translates to:
  /// **'本机不认得这一型条件 ⇒ 一律判不匹配（不会拿它去比标题）；保存时原样保留，不改写成别的类型'**
  String get hintUnknown;

  /// No description provided for @hintAllowedValues.
  ///
  /// In zh, this message translates to:
  /// **'填 {values} 之一（大小写不敏感）；本机读不到这一项时一律不匹配'**
  String hintAllowedValues(String values);

  /// No description provided for @actionPush.
  ///
  /// In zh, this message translates to:
  /// **'推送通知'**
  String get actionPush;

  /// No description provided for @actionSilent.
  ///
  /// In zh, this message translates to:
  /// **'静默忽略'**
  String get actionSilent;

  /// No description provided for @actionDelay.
  ///
  /// In zh, this message translates to:
  /// **'延迟推送'**
  String get actionDelay;

  /// No description provided for @actionMerge.
  ///
  /// In zh, this message translates to:
  /// **'合并推送'**
  String get actionMerge;

  /// No description provided for @actionRecord.
  ///
  /// In zh, this message translates to:
  /// **'仅记录'**
  String get actionRecord;

  /// No description provided for @actionPushDesc.
  ///
  /// In zh, this message translates to:
  /// **'将通知推送到指定渠道'**
  String get actionPushDesc;

  /// No description provided for @actionSilentDesc.
  ///
  /// In zh, this message translates to:
  /// **'不推送，静默处理'**
  String get actionSilentDesc;

  /// No description provided for @actionDelayDesc.
  ///
  /// In zh, this message translates to:
  /// **'延迟一段时间后推送'**
  String get actionDelayDesc;

  /// No description provided for @actionMergeDesc.
  ///
  /// In zh, this message translates to:
  /// **'合并同应用多条通知'**
  String get actionMergeDesc;

  /// No description provided for @actionRecordDesc.
  ///
  /// In zh, this message translates to:
  /// **'仅记录到历史，不推送'**
  String get actionRecordDesc;

  /// No description provided for @logicAnd.
  ///
  /// In zh, this message translates to:
  /// **'且'**
  String get logicAnd;

  /// No description provided for @logicOr.
  ///
  /// In zh, this message translates to:
  /// **'或'**
  String get logicOr;

  /// No description provided for @keywordTitle.
  ///
  /// In zh, this message translates to:
  /// **'关键词过滤'**
  String get keywordTitle;

  /// No description provided for @keywordWhitelist.
  ///
  /// In zh, this message translates to:
  /// **'白名单'**
  String get keywordWhitelist;

  /// No description provided for @keywordBlacklist.
  ///
  /// In zh, this message translates to:
  /// **'黑名单'**
  String get keywordBlacklist;

  /// No description provided for @keywordWhitelistHint.
  ///
  /// In zh, this message translates to:
  /// **'输入白名单关键词'**
  String get keywordWhitelistHint;

  /// No description provided for @keywordBlacklistHint.
  ///
  /// In zh, this message translates to:
  /// **'输入黑名单关键词'**
  String get keywordBlacklistHint;

  /// No description provided for @keywordWhitelistDesc.
  ///
  /// In zh, this message translates to:
  /// **'白名单：通知内容包含任一关键词时，即使应用未被选中也将推送（优先级最高）'**
  String get keywordWhitelistDesc;

  /// No description provided for @keywordBlacklistDesc.
  ///
  /// In zh, this message translates to:
  /// **'黑名单：通知内容包含任一关键词时，即使应用已被选中，也将不予推送'**
  String get keywordBlacklistDesc;

  /// No description provided for @keywordWhitelistEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无白名单关键词'**
  String get keywordWhitelistEmpty;

  /// No description provided for @keywordBlacklistEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无黑名单关键词'**
  String get keywordBlacklistEmpty;

  /// No description provided for @initializing.
  ///
  /// In zh, this message translates to:
  /// **'正在初始化…'**
  String get initializing;

  /// No description provided for @loadWebhook.
  ///
  /// In zh, this message translates to:
  /// **'正在加载 Webhook 配置…'**
  String get loadWebhook;

  /// No description provided for @loadBattery.
  ///
  /// In zh, this message translates to:
  /// **'正在加载电池配置…'**
  String get loadBattery;

  /// No description provided for @loadRecords.
  ///
  /// In zh, this message translates to:
  /// **'正在加载通知记录…'**
  String get loadRecords;

  /// No description provided for @loadFilter.
  ///
  /// In zh, this message translates to:
  /// **'正在加载过滤配置…'**
  String get loadFilter;

  /// No description provided for @initUpdate.
  ///
  /// In zh, this message translates to:
  /// **'正在初始化更新服务…'**
  String get initUpdate;

  /// No description provided for @initComplete.
  ///
  /// In zh, this message translates to:
  /// **'初始化完成'**
  String get initComplete;

  /// No description provided for @initFailed.
  ///
  /// In zh, this message translates to:
  /// **'应用启动失败'**
  String get initFailed;

  /// No description provided for @initFailedMsg.
  ///
  /// In zh, this message translates to:
  /// **'依赖注入初始化失败，请重启应用'**
  String get initFailedMsg;

  /// No description provided for @initTimeout.
  ///
  /// In zh, this message translates to:
  /// **'初始化在 {seconds} 秒内未完成'**
  String initTimeout(int seconds);

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @startupDbStalled.
  ///
  /// In zh, this message translates to:
  /// **'数据库被后台残留连接占用，初始化无法继续。请点「重启应用」恢复（已保存的数据不受影响）。'**
  String get startupDbStalled;

  /// No description provided for @restartApp.
  ///
  /// In zh, this message translates to:
  /// **'重启应用'**
  String get restartApp;

  /// No description provided for @databaseUnavailableTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据库无法打开'**
  String get databaseUnavailableTitle;

  /// No description provided for @databaseUnavailableBody.
  ///
  /// In zh, this message translates to:
  /// **'加密数据库无法打开；原文件已保留，历史记录未被清空。请点击「重试」再次打开。'**
  String get databaseUnavailableBody;

  /// No description provided for @secureStorageUnavailableTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全存储不可用'**
  String get secureStorageUnavailableTitle;

  /// No description provided for @secureStorageUnavailableBody.
  ///
  /// In zh, this message translates to:
  /// **'加密数据库的密钥已失效（无法读取 Android Keystore 主密钥），「重试」无法恢复。请前往系统设置 → 应用 → 通知推送助手 → 存储 → 清除应用数据，然后重新打开；历史记录与配对信息将一并丢失，本应用不会代为执行此操作。'**
  String get secureStorageUnavailableBody;

  /// No description provided for @databaseRecoveryTitle.
  ///
  /// In zh, this message translates to:
  /// **'检测到旧数据库备份'**
  String get databaseRecoveryTitle;

  /// No description provided for @databaseRecoveryBody.
  ///
  /// In zh, this message translates to:
  /// **'重建前保留的旧数据库备份：{time}，{size}。恢复将使用此备份覆盖当前数据库；当前数据库会先另行保存，不会被直接删除。'**
  String databaseRecoveryBody(String time, String size);

  /// No description provided for @databaseRecoveryConfirm.
  ///
  /// In zh, this message translates to:
  /// **'恢复'**
  String get databaseRecoveryConfirm;

  /// No description provided for @databaseRecoveryDone.
  ///
  /// In zh, this message translates to:
  /// **'已从旧数据库备份恢复，正在刷新页面数据。'**
  String get databaseRecoveryDone;

  /// No description provided for @databaseRecoveryFailed.
  ///
  /// In zh, this message translates to:
  /// **'旧数据库备份未通过完整性校验，未进行任何覆盖：{reason}'**
  String databaseRecoveryFailed(String reason);

  /// No description provided for @databaseMigrationBackupTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据库升级未完成'**
  String get databaseMigrationBackupTitle;

  /// No description provided for @databaseMigrationBackupBody.
  ///
  /// In zh, this message translates to:
  /// **'升级前已自动备份旧数据库：{time}，{size}。可恢复此备份（当前数据库会先另行保存），或重试本次升级。'**
  String databaseMigrationBackupBody(String time, String size);

  /// No description provided for @databaseMigrationRestore.
  ///
  /// In zh, this message translates to:
  /// **'恢复备份'**
  String get databaseMigrationRestore;

  /// No description provided for @databaseMigrationRestoreDone.
  ///
  /// In zh, this message translates to:
  /// **'已恢复迁移前备份，数据库已重新打开。请重新打开应用以完成页面加载。'**
  String get databaseMigrationRestoreDone;

  /// No description provided for @databaseMigrationRestoreFailed.
  ///
  /// In zh, this message translates to:
  /// **'恢复迁移前备份失败，当前库未被覆盖：{reason}。迁移前备份仍在原处。'**
  String databaseMigrationRestoreFailed(String reason);

  /// No description provided for @pageInitFailed.
  ///
  /// In zh, this message translates to:
  /// **'页面初始化失败：{e}'**
  String pageInitFailed(String e);

  /// No description provided for @unknownError.
  ///
  /// In zh, this message translates to:
  /// **'未知错误'**
  String get unknownError;

  /// No description provided for @testFailedMsg.
  ///
  /// In zh, this message translates to:
  /// **'测试失败：{e}'**
  String testFailedMsg(String e);

  /// No description provided for @iconDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认图标'**
  String get iconDefault;

  /// No description provided for @iconBlue.
  ///
  /// In zh, this message translates to:
  /// **'蓝色'**
  String get iconBlue;

  /// No description provided for @iconCyan.
  ///
  /// In zh, this message translates to:
  /// **'天蓝'**
  String get iconCyan;

  /// No description provided for @iconTeal.
  ///
  /// In zh, this message translates to:
  /// **'青色'**
  String get iconTeal;

  /// No description provided for @iconMint.
  ///
  /// In zh, this message translates to:
  /// **'薄荷'**
  String get iconMint;

  /// No description provided for @iconGreen.
  ///
  /// In zh, this message translates to:
  /// **'绿色'**
  String get iconGreen;

  /// No description provided for @iconYellow.
  ///
  /// In zh, this message translates to:
  /// **'黄色'**
  String get iconYellow;

  /// No description provided for @iconOrange.
  ///
  /// In zh, this message translates to:
  /// **'橙色'**
  String get iconOrange;

  /// No description provided for @iconRed.
  ///
  /// In zh, this message translates to:
  /// **'红色'**
  String get iconRed;

  /// No description provided for @iconPink.
  ///
  /// In zh, this message translates to:
  /// **'粉色'**
  String get iconPink;

  /// No description provided for @iconRose.
  ///
  /// In zh, this message translates to:
  /// **'玫红'**
  String get iconRose;

  /// No description provided for @iconPurple.
  ///
  /// In zh, this message translates to:
  /// **'紫色'**
  String get iconPurple;

  /// No description provided for @iconIndigo.
  ///
  /// In zh, this message translates to:
  /// **'靛蓝'**
  String get iconIndigo;

  /// No description provided for @iconBrown.
  ///
  /// In zh, this message translates to:
  /// **'棕色'**
  String get iconBrown;

  /// No description provided for @iconGray.
  ///
  /// In zh, this message translates to:
  /// **'灰色'**
  String get iconGray;

  /// No description provided for @iconGraphite.
  ///
  /// In zh, this message translates to:
  /// **'深灰'**
  String get iconGraphite;

  /// No description provided for @iconBlack.
  ///
  /// In zh, this message translates to:
  /// **'墨黑'**
  String get iconBlack;

  /// No description provided for @appIconTitle.
  ///
  /// In zh, this message translates to:
  /// **'应用图标'**
  String get appIconTitle;

  /// No description provided for @currentIcon.
  ///
  /// In zh, this message translates to:
  /// **'当前：{label}'**
  String currentIcon(String label);

  /// No description provided for @iconSwitched.
  ///
  /// In zh, this message translates to:
  /// **'已切换至「{label}」，桌面稍后刷新'**
  String iconSwitched(String label);

  /// No description provided for @iconSwitchFailed.
  ///
  /// In zh, this message translates to:
  /// **'切换失败'**
  String get iconSwitchFailed;

  /// No description provided for @done.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get done;

  /// No description provided for @refreshAppList.
  ///
  /// In zh, this message translates to:
  /// **'刷新应用列表'**
  String get refreshAppList;

  /// No description provided for @appFilterBlockModeInfo.
  ///
  /// In zh, this message translates to:
  /// **'当前模式：不通知应用；未选择任何应用时，全部应用的通知均会推送'**
  String get appFilterBlockModeInfo;

  /// No description provided for @appFilterBlockModeSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n} 个应用，这些应用的通知不会被推送'**
  String appFilterBlockModeSelected(int n);

  /// No description provided for @appFilterAllowModeInfo.
  ///
  /// In zh, this message translates to:
  /// **'当前模式：通知应用；未选择任何应用时，全部应用的通知均会推送（默认）'**
  String get appFilterAllowModeInfo;

  /// No description provided for @appFilterAllowModeSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n} 个应用，仅这些应用的通知会被推送'**
  String appFilterAllowModeSelected(int n);

  /// No description provided for @filterNotifyApps.
  ///
  /// In zh, this message translates to:
  /// **'通知应用'**
  String get filterNotifyApps;

  /// No description provided for @filterBlockApps.
  ///
  /// In zh, this message translates to:
  /// **'不通知应用'**
  String get filterBlockApps;

  /// No description provided for @searchAppHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索应用名称或包名'**
  String get searchAppHint;

  /// No description provided for @showSystemApps.
  ///
  /// In zh, this message translates to:
  /// **'显示系统应用'**
  String get showSystemApps;

  /// No description provided for @selectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAll;

  /// No description provided for @deselectAll.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get deselectAll;

  /// No description provided for @invertSelection.
  ///
  /// In zh, this message translates to:
  /// **'反选'**
  String get invertSelection;

  /// No description provided for @selectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n}'**
  String selectedCount(int n);

  /// No description provided for @selectedCountTotal.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {visible} / 共 {total}'**
  String selectedCountTotal(int visible, int total);

  /// No description provided for @unselectedCount.
  ///
  /// In zh, this message translates to:
  /// **'未选择 {n}'**
  String unselectedCount(int n);

  /// No description provided for @noAppsFound.
  ///
  /// In zh, this message translates to:
  /// **'未找到应用'**
  String get noAppsFound;

  /// No description provided for @refreshFailed.
  ///
  /// In zh, this message translates to:
  /// **'刷新失败：{e}'**
  String refreshFailed(String e);

  /// No description provided for @appFilterNoPermPrompt.
  ///
  /// In zh, this message translates to:
  /// **'当前无应用列表读取权限，无法进行应用筛选。\n若需进行应用筛选，请点击授予应用列表读取权限'**
  String get appFilterNoPermPrompt;

  /// No description provided for @smsMonitor.
  ///
  /// In zh, this message translates to:
  /// **'短信监听'**
  String get smsMonitor;

  /// No description provided for @smsMonitorTotalDesc.
  ///
  /// In zh, this message translates to:
  /// **'关闭后将不再监听或推送任何短信'**
  String get smsMonitorTotalDesc;

  /// No description provided for @simFilterTitle.
  ///
  /// In zh, this message translates to:
  /// **'监听卡'**
  String get simFilterTitle;

  /// No description provided for @simFilterDesc.
  ///
  /// In zh, this message translates to:
  /// **'同时作用于短信与电话'**
  String get simFilterDesc;

  /// No description provided for @simFilterSingleSim.
  ///
  /// In zh, this message translates to:
  /// **'当前设备仅检测到一张 SIM 卡，无需选择'**
  String get simFilterSingleSim;

  /// No description provided for @simFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get simFilterAll;

  /// No description provided for @simFilterSim1.
  ///
  /// In zh, this message translates to:
  /// **'仅卡1'**
  String get simFilterSim1;

  /// No description provided for @simFilterSim2.
  ///
  /// In zh, this message translates to:
  /// **'仅卡2'**
  String get simFilterSim2;

  /// No description provided for @simFilterRemindTitle.
  ///
  /// In zh, this message translates to:
  /// **'部分短信可能无法识别所属卡'**
  String get simFilterRemindTitle;

  /// No description provided for @simFilterRemindMsg.
  ///
  /// In zh, this message translates to:
  /// **'受小米等系统限制，部分短信无法识别所属 SIM 卡（通知栏兜底链路）。此类短信不受本设置影响，仍会照常推送。'**
  String get simFilterRemindMsg;

  /// No description provided for @codeMonitor.
  ///
  /// In zh, this message translates to:
  /// **'监听验证码'**
  String get codeMonitor;

  /// No description provided for @codeMonitorDesc.
  ///
  /// In zh, this message translates to:
  /// **'关闭后，包含验证码的短信将不再推送'**
  String get codeMonitorDesc;

  /// No description provided for @widgetBrandCurrentDevice.
  ///
  /// In zh, this message translates to:
  /// **'当前设备'**
  String get widgetBrandCurrentDevice;

  /// No description provided for @statsToday.
  ///
  /// In zh, this message translates to:
  /// **'今日推送'**
  String get statsToday;

  /// No description provided for @statsTotal.
  ///
  /// In zh, this message translates to:
  /// **'总推送数'**
  String get statsTotal;

  /// No description provided for @statsApps.
  ///
  /// In zh, this message translates to:
  /// **'应用数'**
  String get statsApps;

  /// No description provided for @statsTrend.
  ///
  /// In zh, this message translates to:
  /// **'近 7 天推送趋势'**
  String get statsTrend;

  /// No description provided for @statsNoData.
  ///
  /// In zh, this message translates to:
  /// **'暂无数据'**
  String get statsNoData;

  /// No description provided for @statsRank.
  ///
  /// In zh, this message translates to:
  /// **'应用推送排行'**
  String get statsRank;

  /// No description provided for @deliverySuccess.
  ///
  /// In zh, this message translates to:
  /// **'推送成功'**
  String get deliverySuccess;

  /// No description provided for @deliveryPeerDelivered.
  ///
  /// In zh, this message translates to:
  /// **'已送达'**
  String get deliveryPeerDelivered;

  /// No description provided for @deliveryPeerDisplayed.
  ///
  /// In zh, this message translates to:
  /// **'对方已显示'**
  String get deliveryPeerDisplayed;

  /// No description provided for @deliveryFailed.
  ///
  /// In zh, this message translates to:
  /// **'推送失败'**
  String get deliveryFailed;

  /// No description provided for @deliveryPending.
  ///
  /// In zh, this message translates to:
  /// **'发送中'**
  String get deliveryPending;

  /// No description provided for @deliveryQueued.
  ///
  /// In zh, this message translates to:
  /// **'已推送到服务器 · 待目标设备上线'**
  String get deliveryQueued;

  /// No description provided for @deliveryNotAccounted.
  ///
  /// In zh, this message translates to:
  /// **'未入账'**
  String get deliveryNotAccounted;

  /// No description provided for @deliveryUnknown.
  ///
  /// In zh, this message translates to:
  /// **'状态未知'**
  String get deliveryUnknown;

  /// No description provided for @deliveryPausedNotSent.
  ///
  /// In zh, this message translates to:
  /// **'暂停未发送'**
  String get deliveryPausedNotSent;

  /// No description provided for @deliveryBackupDisabled.
  ///
  /// In zh, this message translates to:
  /// **'备份渠道未启用'**
  String get deliveryBackupDisabled;

  /// No description provided for @deliveryNotRouted.
  ///
  /// In zh, this message translates to:
  /// **'本轮未发送'**
  String get deliveryNotRouted;

  /// No description provided for @pushPausedByUser.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get pushPausedByUser;

  /// No description provided for @deliveryNotPushed.
  ///
  /// In zh, this message translates to:
  /// **'未推送'**
  String get deliveryNotPushed;

  /// No description provided for @deliveryBlacklistNotPushed.
  ///
  /// In zh, this message translates to:
  /// **'黑名单未推送'**
  String get deliveryBlacklistNotPushed;

  /// No description provided for @deliveryViaBackupTag.
  ///
  /// In zh, this message translates to:
  /// **'备用'**
  String get deliveryViaBackupTag;

  /// No description provided for @pushNow.
  ///
  /// In zh, this message translates to:
  /// **'现在推送'**
  String get pushNow;

  /// No description provided for @pushAgain.
  ///
  /// In zh, this message translates to:
  /// **'再发一次'**
  String get pushAgain;

  /// No description provided for @historyTallyTotal.
  ///
  /// In zh, this message translates to:
  /// **'共 {n} 条通道'**
  String historyTallyTotal(int n);

  /// No description provided for @historyTallyDone.
  ///
  /// In zh, this message translates to:
  /// **'{n} 成功'**
  String historyTallyDone(int n);

  /// No description provided for @historyTallyFailed.
  ///
  /// In zh, this message translates to:
  /// **'{n} 失败'**
  String historyTallyFailed(int n);

  /// No description provided for @historyTallyBlacklisted.
  ///
  /// In zh, this message translates to:
  /// **'{n} 条因黑名单未推送'**
  String historyTallyBlacklisted(int n);

  /// No description provided for @historyTallyNotPushed.
  ///
  /// In zh, this message translates to:
  /// **'{n} 条未推送'**
  String historyTallyNotPushed(int n);

  /// No description provided for @historyTallyInFlight.
  ///
  /// In zh, this message translates to:
  /// **'{n} 在途'**
  String historyTallyInFlight(int n);

  /// No description provided for @historyTallyBackupDisabled.
  ///
  /// In zh, this message translates to:
  /// **'{n} 条未启用'**
  String historyTallyBackupDisabled(int n);

  /// No description provided for @historyDeliveryDetail.
  ///
  /// In zh, this message translates to:
  /// **'查看详情'**
  String get historyDeliveryDetail;

  /// No description provided for @historyDeliveryDetailTitle.
  ///
  /// In zh, this message translates to:
  /// **'这条推给了谁'**
  String get historyDeliveryDetailTitle;

  /// No description provided for @historyChannelRepush.
  ///
  /// In zh, this message translates to:
  /// **'重推此通道'**
  String get historyChannelRepush;

  /// No description provided for @historyChannelRepushAll.
  ///
  /// In zh, this message translates to:
  /// **'全部重推'**
  String get historyChannelRepushAll;

  /// No description provided for @historyChannelRepushGone.
  ///
  /// In zh, this message translates to:
  /// **'其中 {n} 条通道已删除，不能重推'**
  String historyChannelRepushGone(Object n);

  /// No description provided for @deliveryRetryHelpShort.
  ///
  /// In zh, this message translates to:
  /// **'自动重试与「没拿到回执」的说明'**
  String get deliveryRetryHelpShort;

  /// No description provided for @deliveryRetryHelpTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动重试与回执'**
  String get deliveryRetryHelpTitle;

  /// No description provided for @deliveryRetryHelpBody.
  ///
  /// In zh, this message translates to:
  /// **'· 会重试：网络错误、HTTP 失败与限流。先当场重试 3 次（约 2 秒起逐次加长）；仍失败则进入跨进程重放队列（最多 3 次、间隔约 15 分钟、24 小时内）。\n· 不重试：业务性拒绝（例如企微 errcode 非 0、签名或关键词不匹配）。重试不会成功，还可能让对面群里重复刷屏。\n· 邮件通道没有出站队列，失败后不会自动重发。\n· 「没拿到回执」＝ 发出 30 分钟后本机仍没有结论，且只在打开 App / 回到前台时清扫（没有后台定时器）。它不等于通道失败，也不等于对面没收到。'**
  String get deliveryRetryHelpBody;

  /// No description provided for @privacyOverviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'隐私政策概述'**
  String get privacyOverviewTitle;

  /// No description provided for @privacyOverviewContent.
  ///
  /// In zh, this message translates to:
  /// **'通知推送助手（以下简称\"本应用\"）由幻念团队开发并运营。本应用高度重视您的个人信息与隐私保护，在您使用本应用前，请仔细阅读本隐私政策，了解我们如何收集、使用、存储和保护您的信息。\n\n本政策同时说明可选账号体系（默认不启用）的账号资料、网页只读收信归档、数据导出与注销规则；不注册账号不影响核心通知转发功能。\n\n本政策适用于本应用提供的所有服务。当您安装并使用本应用时，即表示您已阅读、理解并同意本政策的全部内容。'**
  String get privacyOverviewContent;

  /// No description provided for @privacyInfoTitle.
  ///
  /// In zh, this message translates to:
  /// **'我们收集的信息'**
  String get privacyInfoTitle;

  /// No description provided for @privacyInfoContent.
  ///
  /// In zh, this message translates to:
  /// **'本应用遵循“最小必要”原则，仅收集实现核心功能所必需的信息：\n\n1. 通知内容（本地处理）\n   - 应用通过系统通知监听服务读取通知内容\n   - 通知内容在设备本地完成规则匹配与关键词过滤，仅按您自行配置的目标转发：Webhook、邮件地址或幻念设备\n   - 除您指定的上述目标，以及您在绑定可选账号后显式开启的「网页只读收信」归档外，通知内容不会上传至任何其他服务器；其中「幻念设备」路径经您选定的中转服务器投递，详见第 7、8 项；网页只读收信归档见第 9 项与《可选账号体系》章节\n   - 旁路唤醒（通知门铃，默认关闭）：仅在本机比对通知来源应用与关键词以触发收取，命中后静默消除该通知；不转发该通知、不写入消息历史，也不保存通知正文\n\n2. 崩溃统计信息（腾讯 Bugly，默认关闭）\n   - 仅在您于「更多 → 崩溃上报」主动开启后，才收集应用崩溃时的堆栈信息、设备型号、系统版本、应用版本号、CPU 架构\n   - 未开启时 SDK 不初始化，数据不离开设备；开启后仅用于定位和修复崩溃问题，提升应用稳定性\n\n3. 推送统计与历史记录（本地存储）\n   - 通知记录、推送状态、每日统计等数据使用 AES-256 加密存储在本地数据库\n   - 这些数据仅保存在您的设备上，不会对外发送\n\n4. 延迟推送队列（本地存储）\n   - 规则约束产生的延迟/定时推送任务持久化保存在本机，重启后不丢失\n\n5. 基础状态（本地展示与 L1 只读查询）\n   - 电量及充电状态用于首页展示；已配对设备可通过 L1 基础状态查询经幻念中转链路只读获取本机电量、电池温度、蜂窝/Wi-Fi 信号、网络状态、设备信息、存储与内存，每次仅回传所请求的那一项，不读取通知/短信/通讯录/位置/照片等私人内容\n\n6. 已安装应用列表（本地使用）\n   - 用于规则约束的条件配置、应用过滤、远程触发的应用筛选，以及旁路唤醒（通知门铃）选择门铃应用；仅在本机使用，不上传应用列表\n   - 部分系统需您在系统设置中允许本应用读取已安装应用列表；未授权时，相关选择器会显示权限提示并引导您前往系统设置授权\n\n7. 幻念推送（设备互推 / 第三方经接入端点推给手机，需您显式同意）\n   - 仅在您使用「幻念推送」并在应用内一次性显式同意后，消息才会经您选定的服务器中转送达目标设备；不使用或不同意时（且未开启网页只读收信归档时），通知内容始终不离开本机\n   - 未送达期间，消息正文在服务器端加密暂存，最长保留 7 天，送达或到期后立即删除\n   - 配对口令与身份私钥不上传，服务器与审计日志只保存投递所需的元数据（不含正文）\n   - 若您选择自行部署幻念推送服务器，上述中转与保留规则由您自己的服务器执行，数据处于您掌控的基础设施内\n   - 远程读取（默认关、单独开启）：您在「可被远程读取的内容」中为某一项单独开启开关并授予系统权限后，已配对设备方可经同一条中转链路读回该项数据（例如按关键词检索到的通话记录、收到指令后立刻获取的当前位置（经纬度、高度、精度与地址）、让这台拍的一张照片、按姓名或号码检索到的联系人）；关闭后即失效\n   - 拍照回传：照片文件保存在拍摄设备上（Android 10 及以上保存至相册，9 及以下保存至本应用图片目录）；图像随回传消息经您选定的服务器中转发回发起设备，并保存在双方的消息历史中。该项与其他远程读取项一样默认关闭、单独开启，关闭后不再执行\n   - 「搜索短信」还可检索本机已监听的留存内容（默认关闭）：该留存保存的是监听短信时写入本机数据库的正文，此开关仅决定对端能否检索；关闭时仅查询系统短信库\n   - ⚠ 若您选择的实例属于别人运营的实例：该服务器使用其自身密钥进行落盘加密，「服务器不落明文正文」描述的是存储形态，并不等于运营方无法读取；投递元数据与运维日志亦由其掌握。这与配置 Webhook 转发目标属于同一类决定，请仅连接您信得过的实例\n\n8. 远程控制（幻念已配对设备之间）\n   - L1 消息与只读基础状态查询：配对即有，仅支持纯文本消息与第 5 项列出的六项基础状态查询，不接受参数，不读取通知/短信/通讯录/位置/照片等私人内容\n   - L2 应用动作（默认关闭、逐项勾选授权）：已配对设备可在您授权的范围内让本机响铃与震动提醒、打开已登记入口、启停推送通道、推送设备状态、回传最近的通知原文、按关键词搜索短信、获取当前位置、拍照、按关键词搜索通话记录或通讯录等；涉及敏感内容或系统权限的动作还需满足对应的本机开关（如「可被远程读取的内容」、短信监听开关）与系统授权\n   - L3 系统设置（默认全关、逐项授权、每次执行前需本机确认）：可请求修改通知使用权、精确闹钟、电池优化、自启动、通知监听/接收开关等设置，或回复一条通知\n   - 上述远程读取与操作的回传内容、回执经您选定的服务器中转，并保存在双方的消息历史中；关闭对应开关或撤销授权后立即失效\n\n9. 可选账号体系（默认不启用）\n   - 仅在您主动在所选站点注册、登录并绑定设备后，才向该站点账号库提交用户名、邮箱、密码哈希（scrypt）、会话 Cookie、可选 TOTP 密文与恢复码哈希、设备绑定及（开启时）设备状态快照；不注册不影响通知转发、幻念推送与远程控制\n   - 可选头像：属于可选功能；默认使用本地生成的首字母头像，不上传任何数据；只有你主动选择图片更换头像时，图片才会先在设备或当前浏览器本地压缩（不超过 256×256、64KB），随后上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存在当前所选站点的服务端账号数据库中（非端到端加密），用于本人在该站点账号下多端展示；不同站点之间不互通；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像\n   - 开启「网页只读收信」的设备会将通知标题、正文、应用、包名与时间加密上传至该站点账号库；服务端持有解密子钥（非端到端加密），可在解锁后只读展示；默认保留 7 天、每账号最多 200 条（实例可配置 1–90 天 / 1–1000 条），到期自动删除\n   - 个人中心可导出账号数据或自助注销；卸载应用只清除本机数据，不等于注销账号或删除服务端绑定、状态快照与归档；完整说明见《可选账号体系（默认不启用）》章节'**
  String get privacyInfoContent;

  /// No description provided for @privacyNoCollectTitle.
  ///
  /// In zh, this message translates to:
  /// **'默认不收集的信息'**
  String get privacyNoCollectTitle;

  /// No description provided for @privacyNoCollectContent.
  ///
  /// In zh, this message translates to:
  /// **'除按您配置的通道转发通知内容、经您选定的幻念服务器中转已配对设备消息，以及您主动注册 / 登录可选账号或开启网页只读收信归档外，本应用不会自行收集或上传您的个人隐私信息。下列信息仅在对应功能中逐项开启并授予系统权限后，才会按已配对设备的指令读取并回传，或仅用于本地功能：\n\n• 通讯录、短信内容（短信通知识别转发需 READ_SMS/RECEIVE_SMS；远程搜索短信及「可被远程读取的内容」中的本机短信留存均需开启短信监听并逐项授权）\n• 位置信息（仅「位置」开关开启并授权后，收到指令时立刻获取并回传当前经纬度、高度、精度与地址）\n• 通话记录（仅「通话记录」开关开启并授权后按关键词检索并回传）\n• 最近的通知原文（仅逐项授权 L2 动作后经中转链路回传）\n• 相册、文件内容（不遍历或上传相册与文件；仅在您主动导出历史/保存更新包时写入您指定的位置，以及远程拍照时将照片保存到相册或应用图片目录）\n• 摄像头画面（仅用于扫码配对和经您授权的远程拍照；本应用不采集麦克风数据）\n• 本应用不要求您填写姓名、身份证号、手机号等个人身份信息（可选账号仅需用户名、邮箱与密码，启用二步验证时另有 TOTP 密钥与恢复码）；通讯录、短信、通话记录中的姓名与号码仅在上述逐项授权后按指令读取回传\n\n当您不同意授权时，本应用的相关可选功能将不可用，但核心通知转发功能不受影响。'**
  String get privacyNoCollectContent;

  /// No description provided for @privacyShareTitle.
  ///
  /// In zh, this message translates to:
  /// **'信息共享与披露'**
  String get privacyShareTitle;

  /// No description provided for @privacyShareContent.
  ///
  /// In zh, this message translates to:
  /// **'本应用不会出售、出租或交易您的个人信息。仅在以下情形中共享必要的信息：\n\n1. 您主动配置的转发目标\n   - 当您配置 Webhook（企业微信、钉钉、飞书、Telegram、Bark、Server酱、PushPlus）或 SMTP 邮件后，您选择转发的通知内容将发送至这些您指定的第三方平台\n   - 发送前需要您明确配置目标地址，未配置不会发生任何数据外发\n\n2. 第三方崩溃统计服务（腾讯 Bugly，默认关闭）\n   - 仅在您主动开启崩溃上报后，才共享崩溃堆栈及设备基础环境信息，用于修复问题\n\n3. 幻念推送与远程控制（需您显式同意并逐项授权）\n   - 使用幻念推送或远程控制时，消息、回传内容与回执经您选定的幻念中转服务器送达目标或已配对设备；该服务器可能是您自行部署或您信任的第三方实例，其数据规则见第 7 项\n   - 远程读取与 L2/L3 动作仅向您授权的已配对设备提供，不会共享给其他第三方\n\n4. 可选账号体系相关服务（仅在你注册、登录、绑定或开启归档后）\n   - 账号资料、设备绑定、状态快照、可选头像与网页归档仅保存在你选择的账号站点，不会共享给其他站点或第三方；官方实例由项目方运营，自部署或第三方实例由部署者运营\n   - 头像属于可选功能：默认使用本地生成的首字母头像且不上传；仅主动更换时先在本机或浏览器本地压缩（不超过 256×256、64KB）再上传，经服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后保存到所选站点账号库（非端到端加密），不同站点不互通\n   - 事务邮件经该实例配置的 SMTP 服务商发送；人机验证由该站点配置的 Cap（自托管）、Cloudflare Turnstile 或 hCaptcha 提供，可能处理 IP、浏览器环境与交互数据\n   - 网页归档仅在你完成邮箱验证码或 TOTP / 恢复码解锁后向账号本人只读展示；服务端运营者可解密归档，详见《可选账号体系（默认不启用）》章节\n\n5. 法律法规要求\n   - 依据法律、法规或有权机关的要求披露相关信息'**
  String get privacyShareContent;

  /// No description provided for @privacyStorageTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据存储与安全'**
  String get privacyStorageTitle;

  /// No description provided for @privacyStorageContent.
  ///
  /// In zh, this message translates to:
  /// **'本应用采用多层安全机制保护您的数据：\n\n1. 本地数据库加密\n   - 通知历史记录、推送统计使用 AES-256 加密存储（sqflite_sqlcipher）\n   - 加密密钥保存在 Android 系统密钥库（AndroidKeyStore）中\n   - 即使设备被他人获取，也无法直接读取数据库内容\n\n2. 敏感配置与账号会话\n   - Webhook URL、SMTP 账号、TOTP 密钥等敏感配置使用 AndroidKeyStore / AES-256-GCM 加密存储\n   - 可选账号的会话凭据保存在 Android 安全存储中（按站点隔离）；服务端会话 Cookie 仅存令牌哈希\n   - 自定义头像在本机缓存于应用私有目录（按站点与账号隔离）；退出登录、恢复默认头像或注销账号时清理本机缓存\n   - 不会以明文形式保存在 SharedPreferences 中\n\n3. 网络传输安全\n   - 全站强制 HTTPS，禁止明文 HTTP 传输\n   - 管理后台 Token 仅通过 HTTP Header 传递，不出现在 URL 中\n\n4. 其他安全措施\n   - 管理后台与可选账号的二步验证（TOTP；账号还提供一次性恢复码）\n   - 应用备份已禁用（allowBackup=false），防止数据通过云备份泄露\n   - 应用内广播接收器已加固，防止外部伪造通知数据\n\n5. 数据保留\n   - 您可随时在应用内清除全部或部分推送历史记录\n   - 卸载应用将清除全部本地数据与本地保存的账号登录状态，但不会删除你已注册的可选账号、服务端设备绑定、状态快照与网页归档；如需删除请在个人中心解绑设备或注销账号\n   - 可选账号与网页归档数据存储在所选账号站点的独立账号库：会话 7 天有效、归档默认保留 7 天（实例可配 1–90 天）、安全审计日志最多 90 天，详见《可选账号体系（默认不启用）》章节\n   - 头像属于可选功能：默认本地首字母头像不上传任何数据；主动更换时先在本机压缩（不超过 256×256、64KB）再上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存于所选站点账号数据库（非端到端加密）；更换头像或恢复默认头像时删除服务端旧图片与本机旧缓存，退出登录清理本机缓存，注销账号时服务端图片随账号删除，数据导出包含头像'**
  String get privacyStorageContent;

  /// No description provided for @privacyThirdPartyTitle.
  ///
  /// In zh, this message translates to:
  /// **'第三方服务'**
  String get privacyThirdPartyTitle;

  /// No description provided for @privacyThirdPartyContent.
  ///
  /// In zh, this message translates to:
  /// **'本应用使用以下第三方服务：\n\n腾讯 Bugly（崩溃统计，默认关闭）\n• 服务商：深圳市腾讯计算机系统有限公司\n• 用途：需您在「更多 → 崩溃上报」主动开启后才收集应用崩溃信息，帮助定位和修复问题；关闭后下次启动不再初始化\n• 隐私政策：https://privacy.qq.com/\n• 采集数据：崩溃堆栈、设备型号、系统版本、应用版本、CPU 架构\n\n用户主动配置的推送目标（非 SDK）\n• 企业微信、钉钉、飞书、Telegram、Bark、Server酱、PushPlus、SMTP 邮件服务器\n• 本应用仅向您自行配置的地址发送您选择转发的通知内容，不对第三方平台的数据处理行为负责\n• 涉及上述平台的隐私政策，请查阅对应平台官方文档\n• 幻念推送中转服务器（非 SDK，由您自行部署或选择信任的实例）：仅转发已配对设备消息与远程控制回传，不向其他第三方提供；请仅连接您信得过的实例\n\n可选账号站点与关联服务（非 SDK，仅在你注册 / 登录 / 绑定或开启归档后）\n• 账号站点（官方实例或自部署 / 第三方实例）：保存账号资料、会话、设备绑定、状态快照与（开启时）加密归档；实例运营者规则见《可选账号体系（默认不启用）》章节\n• SMTP 邮件服务商（由站点部署者配置）：用于投递邮箱验证、密码重置、换绑通知、登录提醒、归档解锁验证码与注销通知\n• 人机验证服务：按站点配置使用 Cap（站点自托管）、Cloudflare Turnstile（https://www.cloudflare.com/privacypolicy/）或 hCaptcha（https://www.hcaptcha.com/privacy）；仅在注册、登录或风险校验需要时加载，第三方组件可能处理 IP、浏览器环境与交互数据'**
  String get privacyThirdPartyContent;

  /// No description provided for @privacyPermTitle.
  ///
  /// In zh, this message translates to:
  /// **'权限说明'**
  String get privacyPermTitle;

  /// No description provided for @privacyPermContent.
  ///
  /// In zh, this message translates to:
  /// **'本应用遵循最小权限原则，以下为完整权限清单及用途说明：\n\n核心权限（必需）：\n• 通知使用权（Notification Listener）：读取通知内容，实现转发与规则约束功能、旁路唤醒（通知门铃）本地匹配，以及经逐项授权后的最近通知原文回传\n• 网络访问（INTERNET）：Webhook/邮件推送、版本更新检查，以及你主动启用可选账号后的登录、设备绑定、状态 / 归档同步（账号功能不需要额外系统权限）\n• 前台服务（FOREGROUND_SERVICE 等）：保持通知监听服务常驻，确保消息及时推送\n• 开机自启动（RECEIVE_BOOT_COMPLETED）：设备重启后自动恢复通知监听服务\n• 通知发送（POST_NOTIFICATIONS）：发送本地通知提示\n• 通知提升（POST_PROMOTED_NOTIFICATIONS，Android 16+）：用于提升幻念收件/远程执行等本地通知的显示优先级；未授权时静默降级为普通通知\n• 唤醒锁（WAKE_LOCK）：延迟/定时推送到点唤醒设备\n• 精确闹钟（SCHEDULE_EXACT_ALARM）：用于延迟/定时推送与重试的准点触发；未授权时改用非精确闹钟\n\n辅助权限（可选）：\n• L1 基础状态查询（配对即有）：已配对设备可只读查询本电量、温度、信号、网络、设备信息、存储与内存，不读取通知/短信/通讯录/位置/照片等私人内容\n• 电量优化白名单（REQUEST_IGNORE_BATTERY_OPTIMIZATIONS）：避免系统限制后台服务\n• 短信（RECEIVE_SMS/READ_SMS）：可选，用于短信通知识别与转发；仅开启短信监听并逐项授权 L2 动作「按关键词搜索短信」后，允许已配对设备检索系统短信库\n• 本机短信留存（通知监听写入数据库的部分）：无需额外系统权限；仅在「可被远程读取的内容」中开启此项后，允许已配对设备按关键词检索该留存（关闭时不会查询该留存）\n• 电话状态（READ_PHONE_STATE）：可选，用于来电通知识别；已配对设备也可在 L1 基础状态查询中读取蜂窝信号强度\n• 通话记录（READ_CALL_LOG）：可选，仅在「可被远程读取的内容」中开启并授权后，允许已配对设备按关键词检索本机通话记录\n• 位置（ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION / ACCESS_BACKGROUND_LOCATION）：可选，仅在「可被远程读取的内容」中开启并授权（含在系统设置中将位置权限设为「始终允许」）后，允许已配对设备在收到指令时立刻获取并回传本机当前位置（经纬度、高度、精度与地址）\n• 相机（CAMERA）：可选，用于扫码配对；仅在「可被远程读取的内容」中开启并授权后，允许已配对设备让本机拍一张照片（照片文件保存在本机，图像随回传消息经服务器中转发回发起设备，双方消息历史各保存一份；且要求本应用界面处于开启状态）\n• 通讯录（READ_CONTACTS）：可选，仅在「可被远程读取的内容」中开启并授权后，允许已配对设备按姓名或号码检索本机通讯录（只读，不写入）\n• 存储（READ/WRITE_EXTERNAL_STORAGE）：导出推送历史 JSON、保存更新 APK\n• 安装未知应用（REQUEST_INSTALL_PACKAGES）：应用内在线更新时安装 APK\n• 查询已安装应用（QUERY_ALL_PACKAGES）：用于规则约束的条件配置、应用过滤、远程触发的应用筛选与旁路唤醒（通知门铃）应用选择；仅在本机读取，不上传。部分系统需您在系统设置中允许本应用读取已安装应用列表，未授权时相关选择器会提示并引导授权\n• 振动（VIBRATE）：推送提示振动\n• 网络状态（ACCESS_NETWORK_STATE）：检测网络连接状态\n• Wi-Fi 状态（ACCESS_WIFI_STATE）：读取当前 Wi-Fi 信号强度，用于 L1 基础状态查询\n\n以上辅助权限均在您主动授权后使用，可随时在系统设置中关闭。'**
  String get privacyPermContent;

  /// No description provided for @privacyChildTitle.
  ///
  /// In zh, this message translates to:
  /// **'儿童隐私'**
  String get privacyChildTitle;

  /// No description provided for @privacyChildContent.
  ///
  /// In zh, this message translates to:
  /// **'本应用面向一般用户，不针对 14 周岁以下儿童设计，也不会故意收集儿童的个人信息。若您是未成年人，请在监护人陪同下阅读本政策，并在监护人同意后使用本应用。'**
  String get privacyChildContent;

  /// No description provided for @privacyRightsTitle.
  ///
  /// In zh, this message translates to:
  /// **'您的权利'**
  String get privacyRightsTitle;

  /// No description provided for @privacyRightsContent.
  ///
  /// In zh, this message translates to:
  /// **'您对本应用所处理的本地数据与可选账号数据享有以下权利：\n\n• 访问权：在应用内查看推送历史记录、统计信息与可选头像；登录官网个人中心查看已绑定设备、状态快照、可选头像与（解锁后）网页归档\n• 删除权：随时清除全部或部分推送历史记录；更换或恢复默认头像（恢复默认、退出登录与注销会按对应规则清理本机头像缓存）；在个人中心解绑设备或注销账号以删除账号资料、绑定、状态快照、可选头像与归档；卸载应用会删除全部本地数据与本地登录状态（含本机头像缓存），但不等于注销账号\n• 数据可携带权：在个人中心导出账号数据（JSON，含账号基本信息、有效设备绑定、可选头像、解密后的归档记录与最近 100 条安全审计事件）\n• 撤回同意权：可在系统设置中关闭任何已授权的权限；可在应用或官网退出登录、撤销会话，并在个人中心解绑设备或注销账号\n• 知情权：本政策将随应用功能变化及时更新并在应用内公示'**
  String get privacyRightsContent;

  /// No description provided for @privacyUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'政策更新'**
  String get privacyUpdateTitle;

  /// No description provided for @privacyUpdateContent.
  ///
  /// In zh, this message translates to:
  /// **'本隐私政策可能会不定期更新。当政策发生变更时，我们将在应用内发布更新后的政策，并更新页面底部的\"最后更新\"日期。您继续使用本应用即表示您同意更新后的政策。'**
  String get privacyUpdateContent;

  /// No description provided for @privacyContactTitle.
  ///
  /// In zh, this message translates to:
  /// **'联系我们'**
  String get privacyContactTitle;

  /// No description provided for @privacyContactContent.
  ///
  /// In zh, this message translates to:
  /// **'如果您对本隐私政策或数据处理有任何疑问、意见或建议，可通过以下方式联系我们：\n\n• 在应用内「更多」页查看最新版本与更新说明\n• 通过 GitHub 仓库提交 Issue：https://github.com/fnthinklevi/noticeTransmit\n\n我们将在收到您的反馈后尽快予以回复。'**
  String get privacyContactContent;

  /// No description provided for @lastUpdate.
  ///
  /// In zh, this message translates to:
  /// **'最后更新：2026年12月27日'**
  String get lastUpdate;

  /// No description provided for @deliveryLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'送达记录'**
  String get deliveryLogTitle;

  /// No description provided for @deliveryLogEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无送达日志（可能已过 30 天保留期，或该通知早于送达日志功能启用）'**
  String get deliveryLogEmpty;

  /// No description provided for @backupRestoreTitle.
  ///
  /// In zh, this message translates to:
  /// **'备份与恢复'**
  String get backupRestoreTitle;

  /// No description provided for @backupSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'备份配置'**
  String get backupSectionTitle;

  /// No description provided for @backupSectionShort.
  ///
  /// In zh, this message translates to:
  /// **'将全部设置打包为一个文件，换机或重装后可一键恢复。'**
  String get backupSectionShort;

  /// No description provided for @backupSectionDesc.
  ///
  /// In zh, this message translates to:
  /// **'将全部设置打包为一个文件，换机或重装后可一键恢复。\n\n包含：Webhook 与邮件通道（含密钥）、通知规则、通知转发设置、应用筛选与黑白名单关键词。\n不含：已推送的通知历史。\n\n文件受密码保护，恢复时需输入同一密码，请务必牢记。'**
  String get backupSectionDesc;

  /// No description provided for @restoreSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'恢复配置'**
  String get restoreSectionTitle;

  /// No description provided for @restoreSectionDesc.
  ///
  /// In zh, this message translates to:
  /// **'选择备份文件并输入口令以恢复。检测到现有配置时，可选择覆盖或仅导入空缺项。'**
  String get restoreSectionDesc;

  /// No description provided for @backupCreate.
  ///
  /// In zh, this message translates to:
  /// **'生成备份文件'**
  String get backupCreate;

  /// No description provided for @restorePick.
  ///
  /// In zh, this message translates to:
  /// **'选择备份文件以恢复'**
  String get restorePick;

  /// No description provided for @backupPasswordTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置备份口令'**
  String get backupPasswordTitle;

  /// No description provided for @backupPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'口令（至少 8 位；遗失后将无法恢复）'**
  String get backupPasswordHint;

  /// No description provided for @restorePasswordTitle.
  ///
  /// In zh, this message translates to:
  /// **'输入备份口令'**
  String get restorePasswordTitle;

  /// No description provided for @backupTooShort.
  ///
  /// In zh, this message translates to:
  /// **'口令至少 8 位'**
  String get backupTooShort;

  /// No description provided for @backupOk.
  ///
  /// In zh, this message translates to:
  /// **'备份已生成并保存'**
  String get backupOk;

  /// No description provided for @backupFailed.
  ///
  /// In zh, this message translates to:
  /// **'备份失败：'**
  String get backupFailed;

  /// No description provided for @restoreWrongPassword.
  ///
  /// In zh, this message translates to:
  /// **'口令错误或文件已损坏'**
  String get restoreWrongPassword;

  /// No description provided for @restoreInvalidFile.
  ///
  /// In zh, this message translates to:
  /// **'不是有效的备份文件'**
  String get restoreInvalidFile;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'检测到现有配置'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConflictMsg.
  ///
  /// In zh, this message translates to:
  /// **'当前已存在部分配置。覆盖将替换对应类别的全部内容；仅导入空缺项则保留现有配置不变。'**
  String get restoreConflictMsg;

  /// No description provided for @restoreOverwriteAll.
  ///
  /// In zh, this message translates to:
  /// **'覆盖全部'**
  String get restoreOverwriteAll;

  /// No description provided for @restoreFillGaps.
  ///
  /// In zh, this message translates to:
  /// **'仅导入空缺项'**
  String get restoreFillGaps;

  /// No description provided for @restoreDoneReTest.
  ///
  /// In zh, this message translates to:
  /// **'恢复完成。含凭据的通道（Webhook/邮件）请重新执行「测试」以验证。'**
  String get restoreDoneReTest;

  /// No description provided for @restoreFailed.
  ///
  /// In zh, this message translates to:
  /// **'恢复失败：'**
  String get restoreFailed;

  /// No description provided for @restoreSkippedInvalid.
  ///
  /// In zh, this message translates to:
  /// **'已跳过 {n} 条地址非法的 Webhook 通道'**
  String restoreSkippedInvalid(int n);

  /// No description provided for @restorePartialFailed.
  ///
  /// In zh, this message translates to:
  /// **'部分配置未能恢复，请逐项检查设置页'**
  String get restorePartialFailed;

  /// No description provided for @backupRestoreSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'加密备份通道、规则与设置，并支持换机恢复'**
  String get backupRestoreSubtitle;

  /// No description provided for @developerDiagEnabled.
  ///
  /// In zh, this message translates to:
  /// **'开发者诊断已开启（logcat 输出规则/聚合链路日志）'**
  String get developerDiagEnabled;

  /// No description provided for @developerDiagDisabled.
  ///
  /// In zh, this message translates to:
  /// **'开发者诊断已关闭'**
  String get developerDiagDisabled;

  /// No description provided for @ruleTesterTitle.
  ///
  /// In zh, this message translates to:
  /// **'规则测试器'**
  String get ruleTesterTitle;

  /// No description provided for @ruleTesterTooltip.
  ///
  /// In zh, this message translates to:
  /// **'规则测试器（模拟通知查看命中链路）'**
  String get ruleTesterTooltip;

  /// No description provided for @testerHint.
  ///
  /// In zh, this message translates to:
  /// **'输入模拟通知，实时查看完整命中链路（过滤 → 规则 → 动作，与原生引擎逐条对齐）'**
  String get testerHint;

  /// No description provided for @testerInputSection.
  ///
  /// In zh, this message translates to:
  /// **'模拟通知'**
  String get testerInputSection;

  /// No description provided for @testerAppPackage.
  ///
  /// In zh, this message translates to:
  /// **'应用包名'**
  String get testerAppPackage;

  /// No description provided for @testerPickApp.
  ///
  /// In zh, this message translates to:
  /// **'选择应用'**
  String get testerPickApp;

  /// No description provided for @testerTitleField.
  ///
  /// In zh, this message translates to:
  /// **'通知标题'**
  String get testerTitleField;

  /// No description provided for @testerContentField.
  ///
  /// In zh, this message translates to:
  /// **'通知内容'**
  String get testerContentField;

  /// No description provided for @testerPriorityLabel.
  ///
  /// In zh, this message translates to:
  /// **'通知优先级'**
  String get testerPriorityLabel;

  /// No description provided for @testerPriorityHigh.
  ///
  /// In zh, this message translates to:
  /// **'高'**
  String get testerPriorityHigh;

  /// No description provided for @testerPriorityMid.
  ///
  /// In zh, this message translates to:
  /// **'中'**
  String get testerPriorityMid;

  /// No description provided for @testerPriorityLow.
  ///
  /// In zh, this message translates to:
  /// **'低'**
  String get testerPriorityLow;

  /// No description provided for @testerDeviceStateLine.
  ///
  /// In zh, this message translates to:
  /// **'本机当前状态：充电 {charging} · 网络 {network}'**
  String testerDeviceStateLine(String charging, String network);

  /// No description provided for @testerDeviceStateUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取'**
  String get testerDeviceStateUnavailable;

  /// No description provided for @testerStageFilter.
  ///
  /// In zh, this message translates to:
  /// **'① 过滤链路'**
  String get testerStageFilter;

  /// No description provided for @testerStageRules.
  ///
  /// In zh, this message translates to:
  /// **'② 规则匹配'**
  String get testerStageRules;

  /// No description provided for @testerStageAction.
  ///
  /// In zh, this message translates to:
  /// **'③ 最终动作'**
  String get testerStageAction;

  /// No description provided for @testerAllowed.
  ///
  /// In zh, this message translates to:
  /// **'放行'**
  String get testerAllowed;

  /// No description provided for @testerBlocked.
  ///
  /// In zh, this message translates to:
  /// **'拦截'**
  String get testerBlocked;

  /// No description provided for @testerSrcAppFilter.
  ///
  /// In zh, this message translates to:
  /// **'被应用过滤拦截（当前模式的应用选择列表未包含或已包含该应用）'**
  String get testerSrcAppFilter;

  /// No description provided for @testerSrcDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认放行（未命中黑白名单关键词，也未命中应用过滤）'**
  String get testerSrcDefault;

  /// No description provided for @testerNoRules.
  ///
  /// In zh, this message translates to:
  /// **'未命中任何规则 → 默认立即推送'**
  String get testerNoRules;

  /// No description provided for @testerRuleHit.
  ///
  /// In zh, this message translates to:
  /// **'命中'**
  String get testerRuleHit;

  /// No description provided for @testerRuleMissed.
  ///
  /// In zh, this message translates to:
  /// **'未命中'**
  String get testerRuleMissed;

  /// No description provided for @testerRuleDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已禁用'**
  String get testerRuleDisabled;

  /// No description provided for @testerRuleExcluded.
  ///
  /// In zh, this message translates to:
  /// **'不适用（该应用已被排除）'**
  String get testerRuleExcluded;

  /// No description provided for @testerActionPush.
  ///
  /// In zh, this message translates to:
  /// **'立即推送'**
  String get testerActionPush;

  /// No description provided for @testerActionSilent.
  ///
  /// In zh, this message translates to:
  /// **'静默忽略'**
  String get testerActionSilent;

  /// No description provided for @testerActionRecord.
  ///
  /// In zh, this message translates to:
  /// **'仅记录（不推送）'**
  String get testerActionRecord;

  /// No description provided for @testerFilteredNote.
  ///
  /// In zh, this message translates to:
  /// **'该通知将被过滤，不会进入规则约束判定与推送链路'**
  String get testerFilteredNote;

  /// No description provided for @engineConstraintEntry.
  ///
  /// In zh, this message translates to:
  /// **'设备状态告警同样受约束'**
  String get engineConstraintEntry;

  /// No description provided for @engineConstraintTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备状态告警受哪些约束，以及被拦截后的处理'**
  String get engineConstraintTitle;

  /// No description provided for @engineConstraintShort.
  ///
  /// In zh, this message translates to:
  /// **'开启后，电量/温度告警在推送前同样经过关键词黑白名单过滤。'**
  String get engineConstraintShort;

  /// No description provided for @engineConstraintDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后，电量/温度告警在推送前同样经过关键词黑白名单过滤；应用黑白名单不适用（此类告警由本机自身产生）。被拦截的告警将写入推送历史并标注原因。'**
  String get engineConstraintDesc;

  /// No description provided for @tempTestEntry.
  ///
  /// In zh, this message translates to:
  /// **'试运行'**
  String get tempTestEntry;

  /// No description provided for @tempTestTitle.
  ///
  /// In zh, this message translates to:
  /// **'温度告警试运行'**
  String get tempTestTitle;

  /// No description provided for @tempTestReadings.
  ///
  /// In zh, this message translates to:
  /// **'当前读数：'**
  String get tempTestReadings;

  /// No description provided for @tempTestSteps.
  ///
  /// In zh, this message translates to:
  /// **'检查步骤：'**
  String get tempTestSteps;

  /// No description provided for @tempTestFired.
  ///
  /// In zh, this message translates to:
  /// **'会触发：'**
  String get tempTestFired;

  /// No description provided for @tempTestSilent.
  ///
  /// In zh, this message translates to:
  /// **'不会触发：'**
  String get tempTestSilent;

  /// No description provided for @tempTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'试运行失败（未完成测量，不代表不会触发）'**
  String get tempTestFailed;

  /// No description provided for @tempTestNoDims.
  ///
  /// In zh, this message translates to:
  /// **'本机无法读取任何温度维度'**
  String get tempTestNoDims;

  /// No description provided for @tempOutcomeFire.
  ///
  /// In zh, this message translates to:
  /// **'触发'**
  String get tempOutcomeFire;

  /// No description provided for @tempSilenceNoRules.
  ///
  /// In zh, this message translates to:
  /// **'没有启用中的温度规则'**
  String get tempSilenceNoRules;

  /// No description provided for @tempSilenceNoReading.
  ///
  /// In zh, this message translates to:
  /// **'本机无法读取该维度'**
  String get tempSilenceNoReading;

  /// No description provided for @tempSilenceNotTriggered.
  ///
  /// In zh, this message translates to:
  /// **'未达到阈值'**
  String get tempSilenceNotTriggered;

  /// No description provided for @tempSilenceNotCrossing.
  ///
  /// In zh, this message translates to:
  /// **'未发生跨越（上一次已在阈值之上）'**
  String get tempSilenceNotCrossing;

  /// No description provided for @tempSilenceBaseline.
  ///
  /// In zh, this message translates to:
  /// **'首轮只记录基准，不触发'**
  String get tempSilenceBaseline;

  /// No description provided for @tempSilenceInCooldown.
  ///
  /// In zh, this message translates to:
  /// **'冷却中'**
  String get tempSilenceInCooldown;

  /// No description provided for @tempSilenceDisabled.
  ///
  /// In zh, this message translates to:
  /// **'温度告警总开关已关闭'**
  String get tempSilenceDisabled;

  /// No description provided for @deviceStateEntry.
  ///
  /// In zh, this message translates to:
  /// **'设备状态告警'**
  String get deviceStateEntry;

  /// No description provided for @deviceStateDesc.
  ///
  /// In zh, this message translates to:
  /// **'屏幕亮度与网络状态的变化同样可以触发提醒。仅在「跨越」阈值的那一刻计为一次事件（持续低于阈值不会重复提醒）；触发后 30 分钟内同一类别不再重复提醒。'**
  String get deviceStateDesc;

  /// No description provided for @brightnessPercentOnly.
  ///
  /// In zh, this message translates to:
  /// **'{percent}%'**
  String brightnessPercentOnly(int percent);

  /// No description provided for @networkCaption.
  ///
  /// In zh, this message translates to:
  /// **'网络：{network}'**
  String networkCaption(Object network);

  /// No description provided for @temperatureNotes1.
  ///
  /// In zh, this message translates to:
  /// **'阈值范围 30–90℃：仅在「跨越」阈值的那一刻计为一次事件；已在阈值之上时不会重复提醒。'**
  String get temperatureNotes1;

  /// No description provided for @temperatureNotes2.
  ///
  /// In zh, this message translates to:
  /// **'触发后 30 分钟内同一维度不再重复提醒。'**
  String get temperatureNotes2;

  /// No description provided for @temperatureNotes3.
  ///
  /// In zh, this message translates to:
  /// **'电池温度、设备温度、屏幕温度三个维度分别判定；本机无法读取的维度会在「试运行」中明确说明。'**
  String get temperatureNotes3;

  /// No description provided for @deviceStateNotes2.
  ///
  /// In zh, this message translates to:
  /// **'亮度按百分比判定；网络类触发仅关注「断网」与「联网」两种事件，无需阈值。'**
  String get deviceStateNotes2;

  /// No description provided for @deviceStateNotifyEnabled.
  ///
  /// In zh, this message translates to:
  /// **'设备状态告警推送'**
  String get deviceStateNotifyEnabled;

  /// No description provided for @brightnessBelow.
  ///
  /// In zh, this message translates to:
  /// **'亮度低于'**
  String get brightnessBelow;

  /// No description provided for @brightnessAbove.
  ///
  /// In zh, this message translates to:
  /// **'亮度高于'**
  String get brightnessAbove;

  /// No description provided for @networkConnected.
  ///
  /// In zh, this message translates to:
  /// **'网络恢复时'**
  String get networkConnected;

  /// No description provided for @networkDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'网络断开时'**
  String get networkDisconnected;

  /// No description provided for @deviceStateValueLabel.
  ///
  /// In zh, this message translates to:
  /// **'亮度阈值（%）'**
  String get deviceStateValueLabel;

  /// No description provided for @deviceStateNoValue.
  ///
  /// In zh, this message translates to:
  /// **'网络触发无需阈值'**
  String get deviceStateNoValue;

  /// No description provided for @noDeviceStateRules.
  ///
  /// In zh, this message translates to:
  /// **'暂无设备状态规则，点击右上角 + 添加'**
  String get noDeviceStateRules;

  /// No description provided for @deviceStatusEntry.
  ///
  /// In zh, this message translates to:
  /// **'设备状态快照'**
  String get deviceStatusEntry;

  /// No description provided for @deviceStatusBrief.
  ///
  /// In zh, this message translates to:
  /// **'{model} · 电量 {level}%'**
  String deviceStatusBrief(String model, int level);

  /// No description provided for @deviceStatusBriefCharging.
  ///
  /// In zh, this message translates to:
  /// **'{model} · 电量 {level}% · 充电中'**
  String deviceStatusBriefCharging(String model, int level);

  /// No description provided for @deviceStatusBriefNoReading.
  ///
  /// In zh, this message translates to:
  /// **'{model} · 尚未获取电量读数'**
  String deviceStatusBriefNoReading(String model);

  /// No description provided for @deviceStatusShort.
  ///
  /// In zh, this message translates to:
  /// **'以下每一项均来自**同一次**读取。'**
  String get deviceStatusShort;

  /// No description provided for @deviceStatusDesc.
  ///
  /// In zh, this message translates to:
  /// **'以下每一项均来自**同一次**读取。显示「本机无法读取」表示该系统的接口在本机不可用，并不表示数值为 0。'**
  String get deviceStatusDesc;

  /// No description provided for @deviceStatusSnapshotFailed.
  ///
  /// In zh, this message translates to:
  /// **'未读取到设备快照（原生通道无响应）'**
  String get deviceStatusSnapshotFailed;

  /// No description provided for @deviceStatusRefresh.
  ///
  /// In zh, this message translates to:
  /// **'重新读取'**
  String get deviceStatusRefresh;

  /// No description provided for @snapshotCapturedAt.
  ///
  /// In zh, this message translates to:
  /// **'读取于 {time}'**
  String snapshotCapturedAt(String time);

  /// No description provided for @snapshotModel.
  ///
  /// In zh, this message translates to:
  /// **'型号'**
  String get snapshotModel;

  /// No description provided for @snapshotManufacturer.
  ///
  /// In zh, this message translates to:
  /// **'厂商'**
  String get snapshotManufacturer;

  /// No description provided for @snapshotBrand.
  ///
  /// In zh, this message translates to:
  /// **'品牌'**
  String get snapshotBrand;

  /// No description provided for @snapshotSystemVersion.
  ///
  /// In zh, this message translates to:
  /// **'系统版本'**
  String get snapshotSystemVersion;

  /// No description provided for @snapshotSystemVersionValue.
  ///
  /// In zh, this message translates to:
  /// **'Android {version}（API {sdk}）'**
  String snapshotSystemVersionValue(String version, int sdk);

  /// No description provided for @snapshotNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络'**
  String get snapshotNetwork;

  /// No description provided for @netWifi.
  ///
  /// In zh, this message translates to:
  /// **'Wi-Fi'**
  String get netWifi;

  /// No description provided for @netCellular.
  ///
  /// In zh, this message translates to:
  /// **'蜂窝数据'**
  String get netCellular;

  /// No description provided for @netVpn.
  ///
  /// In zh, this message translates to:
  /// **'VPN'**
  String get netVpn;

  /// No description provided for @netEthernet.
  ///
  /// In zh, this message translates to:
  /// **'以太网'**
  String get netEthernet;

  /// No description provided for @netNone.
  ///
  /// In zh, this message translates to:
  /// **'未联网'**
  String get netNone;

  /// No description provided for @netOther.
  ///
  /// In zh, this message translates to:
  /// **'其他网络'**
  String get netOther;

  /// No description provided for @snapshotBattery.
  ///
  /// In zh, this message translates to:
  /// **'电量'**
  String get snapshotBattery;

  /// No description provided for @snapshotBatteryValue.
  ///
  /// In zh, this message translates to:
  /// **'{level}%（{state}）'**
  String snapshotBatteryValue(int level, String state);

  /// No description provided for @batteryChargingState.
  ///
  /// In zh, this message translates to:
  /// **'充电中'**
  String get batteryChargingState;

  /// No description provided for @batteryDischargingState.
  ///
  /// In zh, this message translates to:
  /// **'未充电'**
  String get batteryDischargingState;

  /// No description provided for @snapshotBatteryTemp.
  ///
  /// In zh, this message translates to:
  /// **'电池温度'**
  String get snapshotBatteryTemp;

  /// No description provided for @snapshotBatteryTempValue.
  ///
  /// In zh, this message translates to:
  /// **'{value}℃'**
  String snapshotBatteryTempValue(String value);

  /// No description provided for @snapshotStorage.
  ///
  /// In zh, this message translates to:
  /// **'存储'**
  String get snapshotStorage;

  /// No description provided for @snapshotStorageValue.
  ///
  /// In zh, this message translates to:
  /// **'已用 {used} GB / 共 {total} GB'**
  String snapshotStorageValue(String used, String total);

  /// No description provided for @snapshotMemory.
  ///
  /// In zh, this message translates to:
  /// **'内存'**
  String get snapshotMemory;

  /// No description provided for @snapshotMemoryValue.
  ///
  /// In zh, this message translates to:
  /// **'可用 {available} GB / 共 {total} GB'**
  String snapshotMemoryValue(String available, String total);

  /// No description provided for @snapshotBrightness.
  ///
  /// In zh, this message translates to:
  /// **'屏幕亮度'**
  String get snapshotBrightness;

  /// No description provided for @snapshotBrightnessValue.
  ///
  /// In zh, this message translates to:
  /// **'{percent}%（{mode}）'**
  String snapshotBrightnessValue(int percent, String mode);

  /// No description provided for @brightnessModeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get brightnessModeAuto;

  /// No description provided for @brightnessModeManual.
  ///
  /// In zh, this message translates to:
  /// **'手动'**
  String get brightnessModeManual;

  /// No description provided for @snapshotUptime.
  ///
  /// In zh, this message translates to:
  /// **'已运行'**
  String get snapshotUptime;

  /// No description provided for @snapshotUptimeValue.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天 {hours} 小时 {minutes} 分'**
  String snapshotUptimeValue(int days, int hours, int minutes);

  /// No description provided for @unreadableField.
  ///
  /// In zh, this message translates to:
  /// **'本机无法读取'**
  String get unreadableField;

  /// No description provided for @pushDeviceInfo.
  ///
  /// In zh, this message translates to:
  /// **'推送设备信息'**
  String get pushDeviceInfo;

  /// No description provided for @pushDeviceInfoShort.
  ///
  /// In zh, this message translates to:
  /// **'将上述快照作为一条通知推送至已启用的通道。'**
  String get pushDeviceInfoShort;

  /// No description provided for @pushDeviceInfoDesc.
  ///
  /// In zh, this message translates to:
  /// **'将上述快照作为一条通知推送至已启用的通道；该通知与告警使用同一条推送链，送达结果可在推送历史中查看。'**
  String get pushDeviceInfoDesc;

  /// No description provided for @pushDeviceInfoSent.
  ///
  /// In zh, this message translates to:
  /// **'已交由通道推送，结果见推送历史'**
  String get pushDeviceInfoSent;

  /// No description provided for @pushDeviceInfoBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在推送…'**
  String get pushDeviceInfoBusy;

  /// No description provided for @testerSrcBlacklist.
  ///
  /// In zh, this message translates to:
  /// **'黑名单关键词命中：{kw}'**
  String testerSrcBlacklist(String kw);

  /// No description provided for @testerSrcWhitelist.
  ///
  /// In zh, this message translates to:
  /// **'白名单关键词命中：{kw}'**
  String testerSrcWhitelist(String kw);

  /// No description provided for @testerActionDelay.
  ///
  /// In zh, this message translates to:
  /// **'延迟推送（{when}）'**
  String testerActionDelay(String when);

  /// No description provided for @testerActionMerge.
  ///
  /// In zh, this message translates to:
  /// **'合并推送（窗口 {n} 秒）'**
  String testerActionMerge(int n);

  /// No description provided for @batchPushEntry.
  ///
  /// In zh, this message translates to:
  /// **'批量补推'**
  String get batchPushEntry;

  /// No description provided for @batchPushNothingToResend.
  ///
  /// In zh, this message translates to:
  /// **'当前列表没有可再发的记录'**
  String get batchPushNothingToResend;

  /// No description provided for @batchSelectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n} 条'**
  String batchSelectedCount(int n);

  /// No description provided for @batchSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选可重新发送的记录'**
  String get batchSelectAll;

  /// No description provided for @batchSelectNone.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get batchSelectNone;

  /// No description provided for @batchPushAction.
  ///
  /// In zh, this message translates to:
  /// **'补推 {n} 条'**
  String batchPushAction(int n);

  /// No description provided for @batchPushConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认补推'**
  String get batchPushConfirmTitle;

  /// No description provided for @batchPushConfirmMsg.
  ///
  /// In zh, this message translates to:
  /// **'将对 {n} 条有通道没发出去的记录重新发起推送，实际送达结果以记录状态为准。'**
  String batchPushConfirmMsg(int n);

  /// No description provided for @batchPushRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在补推 {done}/{total}'**
  String batchPushRunning(int done, int total);

  /// No description provided for @batchPushDone.
  ///
  /// In zh, this message translates to:
  /// **'已提交 {n} 条补推'**
  String batchPushDone(int n);

  /// No description provided for @batchPushUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前页面不支持补推'**
  String get batchPushUnsupported;

  /// No description provided for @mergeMaxItemsLabel.
  ///
  /// In zh, this message translates to:
  /// **'达到 N 条时提前推送'**
  String get mergeMaxItemsLabel;

  /// No description provided for @mergeMaxItemsHint.
  ///
  /// In zh, this message translates to:
  /// **'达到此条数立即推送；0 或留空表示等待窗口结束（可选）'**
  String get mergeMaxItemsHint;

  /// No description provided for @mergeGroupByTitleLabel.
  ///
  /// In zh, this message translates to:
  /// **'按会话分组'**
  String get mergeGroupByTitleLabel;

  /// No description provided for @mergeGroupByTitleDesc.
  ///
  /// In zh, this message translates to:
  /// **'同一应用下按标题（联系人或群）分别聚合；默认按应用聚合'**
  String get mergeGroupByTitleDesc;

  /// No description provided for @ruleMergeMaxItemsSummary.
  ///
  /// In zh, this message translates to:
  /// **'达到 {n} 条提前推送'**
  String ruleMergeMaxItemsSummary(int n);

  /// No description provided for @ruleMergeGroupByTitleSummary.
  ///
  /// In zh, this message translates to:
  /// **'按会话分组'**
  String get ruleMergeGroupByTitleSummary;

  /// No description provided for @historyBlockAppSelfToast.
  ///
  /// In zh, this message translates to:
  /// **'本应用自身的通知由电量规则控制，请在电量设置中调整'**
  String get historyBlockAppSelfToast;

  /// No description provided for @exportConfirmDesc.
  ///
  /// In zh, this message translates to:
  /// **'通知记录将导出为 JSON 文件，包含通知内容和设备信息。请选择保存位置；建议导出后妥善保管或及时删除。'**
  String get exportConfirmDesc;

  /// No description provided for @fnthinkExportInboxDesc.
  ///
  /// In zh, this message translates to:
  /// **'幻念收件记录（{count} 条）将导出为 JSON 文件，包含消息内容与设备信息。'**
  String fnthinkExportInboxDesc(Object count);

  /// No description provided for @fnthinkExportSentDesc.
  ///
  /// In zh, this message translates to:
  /// **'幻念发件记录（{count} 条）将导出为 JSON 文件，包含消息内容与设备信息。'**
  String fnthinkExportSentDesc(Object count);

  /// No description provided for @exportDone.
  ///
  /// In zh, this message translates to:
  /// **'导出完成'**
  String get exportDone;

  /// No description provided for @historyMoreActions.
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get historyMoreActions;

  /// No description provided for @updateAlreadyLatest.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本'**
  String get updateAlreadyLatest;

  /// No description provided for @updateCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请检查网络连接'**
  String get updateCheckFailed;

  /// No description provided for @updateCheckFailedWithError.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败：{error}'**
  String updateCheckFailedWithError(String error);

  /// No description provided for @updateDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载失败：{error}'**
  String updateDownloadFailed(String error);

  /// No description provided for @updateForceBadge.
  ///
  /// In zh, this message translates to:
  /// **'重要更新'**
  String get updateForceBadge;

  /// No description provided for @updateForceRequired.
  ///
  /// In zh, this message translates to:
  /// **'需更新后方可继续使用'**
  String get updateForceRequired;

  /// No description provided for @updateFoundNew.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本'**
  String get updateFoundNew;

  /// No description provided for @updateLatestVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'最新版本：'**
  String get updateLatestVersionLabel;

  /// No description provided for @updateCurrentVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：'**
  String get updateCurrentVersionLabel;

  /// No description provided for @updateFileSizeLabel.
  ///
  /// In zh, this message translates to:
  /// **'文件大小：'**
  String get updateFileSizeLabel;

  /// No description provided for @updateChangelogTitle.
  ///
  /// In zh, this message translates to:
  /// **'更新内容'**
  String get updateChangelogTitle;

  /// No description provided for @updateChangelogShowAll.
  ///
  /// In zh, this message translates to:
  /// **'查看完整更新内容'**
  String get updateChangelogShowAll;

  /// No description provided for @updateChangelogCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get updateChangelogCollapse;

  /// No description provided for @updateIgnore.
  ///
  /// In zh, this message translates to:
  /// **'忽略'**
  String get updateIgnore;

  /// No description provided for @updateLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get updateLater;

  /// No description provided for @updateButton.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get updateButton;

  /// No description provided for @updateDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下载更新'**
  String get updateDownloading;

  /// No description provided for @webhookConfigSaved.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 配置已保存'**
  String get webhookConfigSaved;

  /// No description provided for @emailConfigSaved.
  ///
  /// In zh, this message translates to:
  /// **'邮件通道配置已保存'**
  String get emailConfigSaved;

  /// No description provided for @emailPasswordSecureUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'邮件密码未能写入系统加密存储，后台推送将用不到它；已拒绝明文保存，请稍后重试'**
  String get emailPasswordSecureUnavailable;

  /// No description provided for @notificationPermOffMsg.
  ///
  /// In zh, this message translates to:
  /// **'通知读取权限未开启，应用无法读取设备通知内容。\n\n请先前往「权限设置」开启通知读取权限，再启动服务。'**
  String get notificationPermOffMsg;

  /// No description provided for @historyBlockAppWhitelistNote.
  ///
  /// In zh, this message translates to:
  /// **'已确认屏蔽；注意：白名单关键词命中仍会推送该应用，可删除相关白名单关键词'**
  String get historyBlockAppWhitelistNote;

  /// No description provided for @channelTypeNtfy.
  ///
  /// In zh, this message translates to:
  /// **'ntfy 推送'**
  String get channelTypeNtfy;

  /// No description provided for @channelTypeGotify.
  ///
  /// In zh, this message translates to:
  /// **'Gotify 推送'**
  String get channelTypeGotify;

  /// No description provided for @channelTypeSlack.
  ///
  /// In zh, this message translates to:
  /// **'Slack 通知'**
  String get channelTypeSlack;

  /// No description provided for @channelTypeDiscord.
  ///
  /// In zh, this message translates to:
  /// **'Discord 通知'**
  String get channelTypeDiscord;

  /// No description provided for @channelTypeFnthink.
  ///
  /// In zh, this message translates to:
  /// **'幻念推送'**
  String get channelTypeFnthink;

  /// No description provided for @channelTypeRedetect.
  ///
  /// In zh, this message translates to:
  /// **'重新识别'**
  String get channelTypeRedetect;

  /// No description provided for @channelTypeRedetectUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未识别该端点，仍按通用 Webhook 处理'**
  String get channelTypeRedetectUnknown;

  /// No description provided for @platformNtfyDesc.
  ///
  /// In zh, this message translates to:
  /// **'向 ntfy topic 推送通知，支持官方与自建服务器（可选访问令牌）'**
  String get platformNtfyDesc;

  /// No description provided for @platformGotifyDesc.
  ///
  /// In zh, this message translates to:
  /// **'向自建 Gotify 服务器推送，使用应用 Token 鉴权（填于密钥字段）'**
  String get platformGotifyDesc;

  /// No description provided for @platformSlackDesc.
  ///
  /// In zh, this message translates to:
  /// **'通过 Slack Incoming Webhook 发送消息'**
  String get platformSlackDesc;

  /// No description provided for @platformDiscordDesc.
  ///
  /// In zh, this message translates to:
  /// **'通过 Discord Webhook 发送消息，正文上限 2000 字符'**
  String get platformDiscordDesc;

  /// No description provided for @platformDingtalkDesc.
  ///
  /// In zh, this message translates to:
  /// **'URL 加签（timestamp+sign），正文可发 Markdown'**
  String get platformDingtalkDesc;

  /// No description provided for @platformFeishuDesc.
  ///
  /// In zh, this message translates to:
  /// **'签名写在请求体（timestamp+sign）；正文按纯文本发送，Markdown 会降级'**
  String get platformFeishuDesc;

  /// No description provided for @platformTelegramDesc.
  ///
  /// In zh, this message translates to:
  /// **'Bot Token 与 chat_id 取自 URL；纯文本，正文上限 4096 字符'**
  String get platformTelegramDesc;

  /// No description provided for @platformBarkDesc.
  ///
  /// In zh, this message translates to:
  /// **'设备 Key 取自 URL 路径；标题与正文以 JSON 发送，无需签名密钥'**
  String get platformBarkDesc;

  /// No description provided for @platformServerChanDesc.
  ///
  /// In zh, this message translates to:
  /// **'SendKey 取自 URL 路径；正文以表单提交（title/desp），无签名'**
  String get platformServerChanDesc;

  /// No description provided for @platformPushPlusDesc.
  ///
  /// In zh, this message translates to:
  /// **'token 取自 URL 并写入请求体，正文按纯文本模板发送，无需签名密钥'**
  String get platformPushPlusDesc;

  /// No description provided for @signingHintNtfy.
  ///
  /// In zh, this message translates to:
  /// **'可选：ntfy 访问令牌（Bearer Token），自建服务器开启鉴权时填写'**
  String get signingHintNtfy;

  /// No description provided for @signingHintGotify.
  ///
  /// In zh, this message translates to:
  /// **'必填：Gotify 应用 Token（客户端 Token 无法推送）'**
  String get signingHintGotify;

  /// No description provided for @signingHintSlack.
  ///
  /// In zh, this message translates to:
  /// **'Slack 使用 Incoming Webhook URL 鉴权，无需签名密钥'**
  String get signingHintSlack;

  /// No description provided for @signingHintDiscord.
  ///
  /// In zh, this message translates to:
  /// **'Discord 使用 Webhook URL 鉴权，无需签名密钥'**
  String get signingHintDiscord;

  /// No description provided for @historyBlockAppSwitchedToBlock.
  ///
  /// In zh, this message translates to:
  /// **'已屏蔽「{app}」，过滤模式已切换为黑名单（其余应用推送不受影响）'**
  String historyBlockAppSwitchedToBlock(String app);

  /// No description provided for @ruleAppGroupApplied.
  ///
  /// In zh, this message translates to:
  /// **'适用 · {n} 个'**
  String ruleAppGroupApplied(int n);

  /// No description provided for @ruleAppGroupExcludedN.
  ///
  /// In zh, this message translates to:
  /// **'已排除 · {n} 个'**
  String ruleAppGroupExcludedN(int n);

  /// No description provided for @ruleAppQuickSelect.
  ///
  /// In zh, this message translates to:
  /// **'快速选择'**
  String get ruleAppQuickSelect;

  /// No description provided for @ruleAppQuickComm.
  ///
  /// In zh, this message translates to:
  /// **'通讯'**
  String get ruleAppQuickComm;

  /// No description provided for @ruleAppQuickMail.
  ///
  /// In zh, this message translates to:
  /// **'邮箱'**
  String get ruleAppQuickMail;

  /// No description provided for @ruleAppQuickSms.
  ///
  /// In zh, this message translates to:
  /// **'短信'**
  String get ruleAppQuickSms;

  /// No description provided for @ruleAppQuickPhone.
  ///
  /// In zh, this message translates to:
  /// **'电话'**
  String get ruleAppQuickPhone;

  /// No description provided for @ruleAppQuickSmsSub.
  ///
  /// In zh, this message translates to:
  /// **'系统短信 / 信息应用'**
  String get ruleAppQuickSmsSub;

  /// No description provided for @ruleAppQuickPhoneSub.
  ///
  /// In zh, this message translates to:
  /// **'系统电话 / 通话应用'**
  String get ruleAppQuickPhoneSub;

  /// No description provided for @ruleAppGroupOthersN.
  ///
  /// In zh, this message translates to:
  /// **'其他应用 · {n} 个'**
  String ruleAppGroupOthersN(int n);

  /// No description provided for @channelTypeWecomApp.
  ///
  /// In zh, this message translates to:
  /// **'企业微信自建应用'**
  String get channelTypeWecomApp;

  /// No description provided for @ruleTemplateTitle.
  ///
  /// In zh, this message translates to:
  /// **'规则模板库'**
  String get ruleTemplateTitle;

  /// No description provided for @ruleTemplatePreset.
  ///
  /// In zh, this message translates to:
  /// **'预设模板'**
  String get ruleTemplatePreset;

  /// No description provided for @ruleTemplateMine.
  ///
  /// In zh, this message translates to:
  /// **'我的模板'**
  String get ruleTemplateMine;

  /// No description provided for @ruleTemplateMineEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无自定义模板；在规则卡片上点「存为模板」即可保存'**
  String get ruleTemplateMineEmpty;

  /// No description provided for @ruleTemplateSaveAs.
  ///
  /// In zh, this message translates to:
  /// **'保存为模板'**
  String get ruleTemplateSaveAs;

  /// No description provided for @ruleTemplateSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已将「{app}」保存为模板'**
  String ruleTemplateSavedToast(String app);

  /// No description provided for @ruleTemplateImport.
  ///
  /// In zh, this message translates to:
  /// **'从文件导入'**
  String get ruleTemplateImport;

  /// No description provided for @ruleTemplateExport.
  ///
  /// In zh, this message translates to:
  /// **'导出分享'**
  String get ruleTemplateExport;

  /// No description provided for @ruleTemplateImportPasswordTitle.
  ///
  /// In zh, this message translates to:
  /// **'输入模板文件口令'**
  String get ruleTemplateImportPasswordTitle;

  /// No description provided for @ruleTemplateImportPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'该文件已加密，请输入导出时设置的口令'**
  String get ruleTemplateImportPasswordHint;

  /// No description provided for @ruleTemplateExportPasswordTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出口令（可选）'**
  String get ruleTemplateExportPasswordTitle;

  /// No description provided for @ruleTemplateExportPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'留空则明文导出；设置口令后需凭口令导入（文件有密码保护）'**
  String get ruleTemplateExportPasswordHint;

  /// No description provided for @ruleTemplateImportEmpty.
  ///
  /// In zh, this message translates to:
  /// **'模板文件中没有模板'**
  String get ruleTemplateImportEmpty;

  /// No description provided for @ruleTemplateInvalidFile.
  ///
  /// In zh, this message translates to:
  /// **'不是有效的模板文件'**
  String get ruleTemplateInvalidFile;

  /// No description provided for @ruleTemplateExportOk.
  ///
  /// In zh, this message translates to:
  /// **'模板已导出'**
  String get ruleTemplateExportOk;

  /// No description provided for @statsDeliveryHealth.
  ///
  /// In zh, this message translates to:
  /// **'送达健康'**
  String get statsDeliveryHealth;

  /// No description provided for @statsChannelSuccess.
  ///
  /// In zh, this message translates to:
  /// **'通道成功率'**
  String get statsChannelSuccess;

  /// No description provided for @statsFailureTop.
  ///
  /// In zh, this message translates to:
  /// **'失败原因排行'**
  String get statsFailureTop;

  /// No description provided for @statsHourly.
  ///
  /// In zh, this message translates to:
  /// **'高峰时段分布'**
  String get statsHourly;

  /// No description provided for @statsRange7.
  ///
  /// In zh, this message translates to:
  /// **'近 7 天'**
  String get statsRange7;

  /// No description provided for @statsRange30.
  ///
  /// In zh, this message translates to:
  /// **'近 30 天'**
  String get statsRange30;

  /// No description provided for @statsNoDeliveryData.
  ///
  /// In zh, this message translates to:
  /// **'该时间范围内暂无送达记录'**
  String get statsNoDeliveryData;

  /// No description provided for @statsFailNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络 / 连接失败'**
  String get statsFailNetwork;

  /// No description provided for @statsFailCount.
  ///
  /// In zh, this message translates to:
  /// **'{n} 次'**
  String statsFailCount(int n);

  /// No description provided for @healthReachable.
  ///
  /// In zh, this message translates to:
  /// **'连通 · {n} ms'**
  String healthReachable(int n);

  /// No description provided for @healthUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连接失败'**
  String get healthUnreachable;

  /// No description provided for @healthFailureCleartextBlocked.
  ///
  /// In zh, this message translates to:
  /// **'明文 HTTP 被拒'**
  String get healthFailureCleartextBlocked;

  /// No description provided for @healthFailureTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接超时'**
  String get healthFailureTimeout;

  /// No description provided for @healthFailureDns.
  ///
  /// In zh, this message translates to:
  /// **'域名解析失败'**
  String get healthFailureDns;

  /// No description provided for @healthFailureConnectRefused.
  ///
  /// In zh, this message translates to:
  /// **'连接被拒'**
  String get healthFailureConnectRefused;

  /// No description provided for @healthFailureTls.
  ///
  /// In zh, this message translates to:
  /// **'证书校验失败'**
  String get healthFailureTls;

  /// No description provided for @healthFailureInvalidUrl.
  ///
  /// In zh, this message translates to:
  /// **'地址无效'**
  String get healthFailureInvalidUrl;

  /// No description provided for @healthProbedMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{n} 分钟前探测'**
  String healthProbedMinutes(int n);

  /// No description provided for @healthProbedHours.
  ///
  /// In zh, this message translates to:
  /// **'{n} 小时前探测'**
  String healthProbedHours(int n);

  /// No description provided for @appChannelTitle.
  ///
  /// In zh, this message translates to:
  /// **'自建应用通道'**
  String get appChannelTitle;

  /// No description provided for @appChannelNewTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增自建应用通道'**
  String get appChannelNewTitle;

  /// No description provided for @noAppChannels.
  ///
  /// In zh, this message translates to:
  /// **'暂无自建应用通道'**
  String get noAppChannels;

  /// No description provided for @appChannelPageTitle.
  ///
  /// In zh, this message translates to:
  /// **'自建应用通道的消息发送流程'**
  String get appChannelPageTitle;

  /// No description provided for @appChannelPageShort.
  ///
  /// In zh, this message translates to:
  /// **'企业微信／飞书的自建应用：先以凭据换取 token，再向消息端点发送；密钥加密存储。'**
  String get appChannelPageShort;

  /// No description provided for @appChannelPageDesc.
  ///
  /// In zh, this message translates to:
  /// **'自建应用通道走「凭据换 token → 消息端点」的两阶段 API（区别于 webhook），支持企业微信自建应用与飞书自建应用；密钥加密存储，送达结果与失败重试同 webhook 通道。'**
  String get appChannelPageDesc;

  /// No description provided for @appChannelNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'通道名称'**
  String get appChannelNameLabel;

  /// No description provided for @appChannelBaseUrlHint.
  ///
  /// In zh, this message translates to:
  /// **'API 地址（留空使用官方地址；支持私有化部署，须为 HTTPS 且证书受系统信任）'**
  String get appChannelBaseUrlHint;

  /// No description provided for @appChannelSecretWecomHint.
  ///
  /// In zh, this message translates to:
  /// **'corpsecret（用于获取 access_token）'**
  String get appChannelSecretWecomHint;

  /// No description provided for @appChannelSecretFeishuHint.
  ///
  /// In zh, this message translates to:
  /// **'app_secret（用于获取 tenant_access_token）'**
  String get appChannelSecretFeishuHint;

  /// No description provided for @appChannelCorpidLabel.
  ///
  /// In zh, this message translates to:
  /// **'企业 ID（corpid）'**
  String get appChannelCorpidLabel;

  /// No description provided for @appChannelAgentidLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用 agentid（纯数字）'**
  String get appChannelAgentidLabel;

  /// No description provided for @appChannelTouserLabel.
  ///
  /// In zh, this message translates to:
  /// **'接收人 touser（可选，@all；多人 | 分隔）'**
  String get appChannelTouserLabel;

  /// No description provided for @appChannelAppidLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用 app_id'**
  String get appChannelAppidLabel;

  /// No description provided for @appChannelReceiveIdTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'接收人类型（chat_id 或 open_id）'**
  String get appChannelReceiveIdTypeLabel;

  /// No description provided for @appChannelReceiveIdLabel.
  ///
  /// In zh, this message translates to:
  /// **'接收人 ID receive_id'**
  String get appChannelReceiveIdLabel;

  /// No description provided for @appChannelDeleteHint.
  ///
  /// In zh, this message translates to:
  /// **'删除后需点击右上角保存方可生效。'**
  String get appChannelDeleteHint;

  /// No description provided for @appChannelTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'测试失败：'**
  String get appChannelTestFailed;

  /// No description provided for @appChannelSaveOk.
  ///
  /// In zh, this message translates to:
  /// **'自建应用通道已保存并同步'**
  String get appChannelSaveOk;

  /// No description provided for @appChannelErrNameRequired.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：通道名称不能为空'**
  String get appChannelErrNameRequired;

  /// No description provided for @appChannelErrBaseUrlRequired.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：API 地址不能为空'**
  String get appChannelErrBaseUrlRequired;

  /// No description provided for @appChannelErrFieldsRequired.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：必填字段未填写（{fields}）'**
  String appChannelErrFieldsRequired(String fields);

  /// No description provided for @priorityBadgeHigh.
  ///
  /// In zh, this message translates to:
  /// **'高'**
  String get priorityBadgeHigh;

  /// No description provided for @priorityBadgeLow.
  ///
  /// In zh, this message translates to:
  /// **'低'**
  String get priorityBadgeLow;

  /// No description provided for @channelBadgeFallback.
  ///
  /// In zh, this message translates to:
  /// **'通'**
  String get channelBadgeFallback;

  /// No description provided for @storageRootPath.
  ///
  /// In zh, this message translates to:
  /// **'存储根目录{path}'**
  String storageRootPath(String path);

  /// No description provided for @recordTypeSms.
  ///
  /// In zh, this message translates to:
  /// **'短信'**
  String get recordTypeSms;

  /// No description provided for @recordTypeCallIncoming.
  ///
  /// In zh, this message translates to:
  /// **'来电'**
  String get recordTypeCallIncoming;

  /// No description provided for @recordTypeCallAnswered.
  ///
  /// In zh, this message translates to:
  /// **'接听'**
  String get recordTypeCallAnswered;

  /// No description provided for @recordTypeCallEnded.
  ///
  /// In zh, this message translates to:
  /// **'挂断'**
  String get recordTypeCallEnded;

  /// No description provided for @recordTypeWechat.
  ///
  /// In zh, this message translates to:
  /// **'微信'**
  String get recordTypeWechat;

  /// No description provided for @recordTypeQq.
  ///
  /// In zh, this message translates to:
  /// **'QQ'**
  String get recordTypeQq;

  /// No description provided for @recordTypeAlipay.
  ///
  /// In zh, this message translates to:
  /// **'支付宝'**
  String get recordTypeAlipay;

  /// No description provided for @recordTypeSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统'**
  String get recordTypeSystem;

  /// No description provided for @recordTypeTest.
  ///
  /// In zh, this message translates to:
  /// **'测试'**
  String get recordTypeTest;

  /// No description provided for @recordTypeCharging.
  ///
  /// In zh, this message translates to:
  /// **'充电'**
  String get recordTypeCharging;

  /// No description provided for @recordTypeFull.
  ///
  /// In zh, this message translates to:
  /// **'充满'**
  String get recordTypeFull;

  /// No description provided for @recordTypeLow30.
  ///
  /// In zh, this message translates to:
  /// **'低电量30%'**
  String get recordTypeLow30;

  /// No description provided for @recordTypeLow20.
  ///
  /// In zh, this message translates to:
  /// **'低电量20%'**
  String get recordTypeLow20;

  /// No description provided for @recordTypeNotification.
  ///
  /// In zh, this message translates to:
  /// **'通知'**
  String get recordTypeNotification;

  /// No description provided for @emailHintPort.
  ///
  /// In zh, this message translates to:
  /// **'465 (SSL) 或 587 (STARTTLS)'**
  String get emailHintPort;

  /// No description provided for @emailHintPassword.
  ///
  /// In zh, this message translates to:
  /// **'SMTP 授权码（非邮箱密码）'**
  String get emailHintPassword;

  /// No description provided for @emailHintRecipients.
  ///
  /// In zh, this message translates to:
  /// **'可多个，逗号分隔'**
  String get emailHintRecipients;

  /// No description provided for @emailHintHostExample.
  ///
  /// In zh, this message translates to:
  /// **'smtp.qq.com'**
  String get emailHintHostExample;

  /// No description provided for @emailHintAddressExample.
  ///
  /// In zh, this message translates to:
  /// **'your@email.com'**
  String get emailHintAddressExample;

  /// No description provided for @emailMetaUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'通道元数据尚未就绪，请稍后重试（本次操作未更改任何配置）'**
  String get emailMetaUnavailable;

  /// No description provided for @testUnknownResult.
  ///
  /// In zh, this message translates to:
  /// **'未知结果'**
  String get testUnknownResult;

  /// No description provided for @emailHintSubject.
  ///
  /// In zh, this message translates to:
  /// **'留空则用默认主题（应用名 + 标题）'**
  String get emailHintSubject;

  /// No description provided for @emailHintBody.
  ///
  /// In zh, this message translates to:
  /// **'留空则用默认正文（应用/标题/内容/包名/时间/设备）'**
  String get emailHintBody;

  /// No description provided for @emailPresetSubjectDefault.
  ///
  /// In zh, this message translates to:
  /// **'🔔 %appName% — %title%'**
  String get emailPresetSubjectDefault;

  /// No description provided for @emailPresetSubjectSimple.
  ///
  /// In zh, this message translates to:
  /// **'%appName% — %title%'**
  String get emailPresetSubjectSimple;

  /// No description provided for @emailPresetSubjectDetailed.
  ///
  /// In zh, this message translates to:
  /// **'%appName% — %title%\n内容：%content%'**
  String get emailPresetSubjectDetailed;

  /// No description provided for @emailPresetSubjectTime.
  ///
  /// In zh, this message translates to:
  /// **'%time% %appName% — %title%'**
  String get emailPresetSubjectTime;

  /// No description provided for @emailPresetSubjectCode.
  ///
  /// In zh, this message translates to:
  /// **'[%appName%] 验证码通知 — %title%'**
  String get emailPresetSubjectCode;

  /// No description provided for @emailPresetSubjectDevice.
  ///
  /// In zh, this message translates to:
  /// **'[%deviceName%] %appName% — %title%'**
  String get emailPresetSubjectDevice;

  /// No description provided for @emailPresetBodyStandard.
  ///
  /// In zh, this message translates to:
  /// **'应用：%appName%\n标题：%title%\n内容：%content%\n时间：%time%\n设备：%deviceName%'**
  String get emailPresetBodyStandard;

  /// No description provided for @emailPresetBodyComplete.
  ///
  /// In zh, this message translates to:
  /// **'应用：%appName%\n标题：%title%\n内容：%content%\n副标题：%subText%\n包名：%packageName%\n时间：%time%\n设备：%deviceName%'**
  String get emailPresetBodyComplete;

  /// No description provided for @emailPresetBodyCode.
  ///
  /// In zh, this message translates to:
  /// **'验证码：%content%\n来源：%appName%(%packageName%)\n时间：%time%'**
  String get emailPresetBodyCode;

  /// No description provided for @emailPresetBodyMinimal.
  ///
  /// In zh, this message translates to:
  /// **'%appName%：%title%\n%content%'**
  String get emailPresetBodyMinimal;

  /// No description provided for @channelTypeFeishuApp.
  ///
  /// In zh, this message translates to:
  /// **'飞书自建应用'**
  String get channelTypeFeishuApp;

  /// No description provided for @appChannelGuideEntry.
  ///
  /// In zh, this message translates to:
  /// **'首次接入？请点击卡片右上角的「?」查看参数获取步骤'**
  String get appChannelGuideEntry;

  /// No description provided for @appChannelGuideOpen.
  ///
  /// In zh, this message translates to:
  /// **'查看接入步骤'**
  String get appChannelGuideOpen;

  /// No description provided for @appChannelGuideTitleWecom.
  ///
  /// In zh, this message translates to:
  /// **'企业微信自建应用 · 接入步骤'**
  String get appChannelGuideTitleWecom;

  /// No description provided for @appChannelGuideTitleFeishu.
  ///
  /// In zh, this message translates to:
  /// **'飞书自建应用 · 接入步骤'**
  String get appChannelGuideTitleFeishu;

  /// No description provided for @appChannelGuidePrepWecom.
  ///
  /// In zh, this message translates to:
  /// **'前置条件：需要企业微信管理员（或应用管理员）权限，并已在管理后台创建自建应用。'**
  String get appChannelGuidePrepWecom;

  /// No description provided for @appChannelGuidePrepFeishu.
  ///
  /// In zh, this message translates to:
  /// **'前置条件：需要飞书开放平台开发者权限（可创建企业自建应用），发布版本需企业管理员审批。'**
  String get appChannelGuidePrepFeishu;

  /// No description provided for @appChannelGuideWecomS1.
  ///
  /// In zh, this message translates to:
  /// **'获取企业 ID（corpid）'**
  String get appChannelGuideWecomS1;

  /// No description provided for @appChannelGuideWecomS1Desc.
  ///
  /// In zh, this message translates to:
  /// **'管理后台 work.weixin.qq.com →「我的企业」→「企业信息」→ 滚动至底部复制「企业 ID」。'**
  String get appChannelGuideWecomS1Desc;

  /// No description provided for @appChannelGuideWecomS2.
  ///
  /// In zh, this message translates to:
  /// **'创建自建应用'**
  String get appChannelGuideWecomS2;

  /// No description provided for @appChannelGuideWecomS2Desc.
  ///
  /// In zh, this message translates to:
  /// **'「应用管理」→「应用」→「自建」→「创建应用」，填写名称与图标后创建。'**
  String get appChannelGuideWecomS2Desc;

  /// No description provided for @appChannelGuideWecomS3.
  ///
  /// In zh, this message translates to:
  /// **'获取 AgentId 与 Secret'**
  String get appChannelGuideWecomS3;

  /// No description provided for @appChannelGuideWecomS3Desc.
  ///
  /// In zh, this message translates to:
  /// **'进入刚创建的应用：顶部显示「AgentId」（纯数字，对应本软件的 agentid）；点击「Secret」旁的「查看」，按提示发送至企业微信后复制该密钥（corpsecret，对应本软件的密钥字段）。'**
  String get appChannelGuideWecomS3Desc;

  /// No description provided for @appChannelGuideWecomS4.
  ///
  /// In zh, this message translates to:
  /// **'设置可见范围（接收人）'**
  String get appChannelGuideWecomS4;

  /// No description provided for @appChannelGuideWecomS4Desc.
  ///
  /// In zh, this message translates to:
  /// **'应用详情 →「可见范围」添加需要接收推送的成员/部门。本应用中「接收人」留空即推送至全部可见成员（@all），也可填成员账号（多个用 | 分隔）。'**
  String get appChannelGuideWecomS4Desc;

  /// No description provided for @appChannelGuideWecomS5.
  ///
  /// In zh, this message translates to:
  /// **'（可选）配置企业可信 IP'**
  String get appChannelGuideWecomS5;

  /// No description provided for @appChannelGuideWecomS5Desc.
  ///
  /// In zh, this message translates to:
  /// **'若企业开启了「企业可信 IP」限制：应用详情 →「开发者接口」→「企业可信 IP」添加手机的出口 IP；未开启则跳过。'**
  String get appChannelGuideWecomS5Desc;

  /// No description provided for @appChannelGuideWecomS6.
  ///
  /// In zh, this message translates to:
  /// **'填入软件并测试'**
  String get appChannelGuideWecomS6;

  /// No description provided for @appChannelGuideWecomS6Desc.
  ///
  /// In zh, this message translates to:
  /// **'在企业 ID / agentid / 密钥 三处填入上述值，点击卡片内「测试」按钮确认可收到消息后保存。'**
  String get appChannelGuideWecomS6Desc;

  /// No description provided for @appChannelGuideFeishuS1.
  ///
  /// In zh, this message translates to:
  /// **'创建企业自建应用'**
  String get appChannelGuideFeishuS1;

  /// No description provided for @appChannelGuideFeishuS1Desc.
  ///
  /// In zh, this message translates to:
  /// **'打开 open.feishu.cn「开发者后台」→「创建企业自建应用」，填写名称、描述与图标。'**
  String get appChannelGuideFeishuS1Desc;

  /// No description provided for @appChannelGuideFeishuS2.
  ///
  /// In zh, this message translates to:
  /// **'获取 App ID 与 App Secret'**
  String get appChannelGuideFeishuS2;

  /// No description provided for @appChannelGuideFeishuS2Desc.
  ///
  /// In zh, this message translates to:
  /// **'应用详情 →「凭证与基础信息」→ 复制「App ID」与「App Secret」。'**
  String get appChannelGuideFeishuS2Desc;

  /// No description provided for @appChannelGuideFeishuS3.
  ///
  /// In zh, this message translates to:
  /// **'开通消息权限'**
  String get appChannelGuideFeishuS3;

  /// No description provided for @appChannelGuideFeishuS3Desc.
  ///
  /// In zh, this message translates to:
  /// **'「权限管理」中搜索并开通 im:message（发送单聊消息）与 im:message:send_as_bot（以应用身份发消息）权限。'**
  String get appChannelGuideFeishuS3Desc;

  /// No description provided for @appChannelGuideFeishuS4.
  ///
  /// In zh, this message translates to:
  /// **'创建版本并发布'**
  String get appChannelGuideFeishuS4;

  /// No description provided for @appChannelGuideFeishuS4Desc.
  ///
  /// In zh, this message translates to:
  /// **'「版本管理与发布」→「创建版本」→ 申请发布；经企业管理员审批通过后权限才会生效（未发布时推送会失败）。'**
  String get appChannelGuideFeishuS4Desc;

  /// No description provided for @appChannelGuideFeishuS5.
  ///
  /// In zh, this message translates to:
  /// **'获取接收人 ID'**
  String get appChannelGuideFeishuS5;

  /// No description provided for @appChannelGuideFeishuS5Desc.
  ///
  /// In zh, this message translates to:
  /// **'receive_id_type 选择 chat_id（群）或 open_id（用户）。群 ID 可用「API 调试台」调用 im/v1/chats 获取；用户 open_id 可在通讯录成员详情或通过调试台获取。'**
  String get appChannelGuideFeishuS5Desc;

  /// No description provided for @appChannelGuideFeishuS6.
  ///
  /// In zh, this message translates to:
  /// **'填入软件并测试'**
  String get appChannelGuideFeishuS6;

  /// No description provided for @appChannelGuideFeishuS6Desc.
  ///
  /// In zh, this message translates to:
  /// **'填入 App ID / App Secret / 接收人类型 / 接收人 ID，点击卡片内「测试」按钮确认可收到消息后保存。'**
  String get appChannelGuideFeishuS6Desc;

  /// No description provided for @appChannelGuideNoteTitle.
  ///
  /// In zh, this message translates to:
  /// **'注意事项'**
  String get appChannelGuideNoteTitle;

  /// No description provided for @appChannelGuideNote1.
  ///
  /// In zh, this message translates to:
  /// **'Secret 通常只在创建时可查看，请妥善保存；软件内该字段加密存储。'**
  String get appChannelGuideNote1;

  /// No description provided for @appChannelGuideNote2.
  ///
  /// In zh, this message translates to:
  /// **'私有化部署：把「API 地址」改为你的部署地址（留空则使用官方地址）。'**
  String get appChannelGuideNote2;

  /// No description provided for @appChannelGuideNote3.
  ///
  /// In zh, this message translates to:
  /// **'推送失败常见原因：权限未开通 / 应用版本未发布 / 接收人不在可见范围 / Secret 或接收人 ID 填错。'**
  String get appChannelGuideNote3;

  /// No description provided for @appChannelGuideNote4.
  ///
  /// In zh, this message translates to:
  /// **'自建应用通道与 Webhook 通道互不影响，可同时启用；推送结果与失败重试与 Webhook 一致。'**
  String get appChannelGuideNote4;

  /// No description provided for @appChannelGuideClose.
  ///
  /// In zh, this message translates to:
  /// **'了解'**
  String get appChannelGuideClose;

  /// No description provided for @appChannelGuideNote5.
  ///
  /// In zh, this message translates to:
  /// **'自定义 API 地址须使用 HTTPS（明文 http 会被系统拒绝）；自签名证书不受系统信任会连接失败——请使用正式证书，或留空以使用官方地址。'**
  String get appChannelGuideNote5;

  /// No description provided for @textMenuCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get textMenuCopy;

  /// No description provided for @textMenuPaste.
  ///
  /// In zh, this message translates to:
  /// **'粘贴'**
  String get textMenuPaste;

  /// No description provided for @textMenuCut.
  ///
  /// In zh, this message translates to:
  /// **'剪切'**
  String get textMenuCut;

  /// No description provided for @textMenuSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get textMenuSelectAll;

  /// No description provided for @batteryTempAbove.
  ///
  /// In zh, this message translates to:
  /// **'电池温度'**
  String get batteryTempAbove;

  /// No description provided for @deviceTempAbove.
  ///
  /// In zh, this message translates to:
  /// **'设备温度'**
  String get deviceTempAbove;

  /// No description provided for @screenTempAbove.
  ///
  /// In zh, this message translates to:
  /// **'屏幕温度'**
  String get screenTempAbove;

  /// No description provided for @ruleBatteryTempAbove.
  ///
  /// In zh, this message translates to:
  /// **'电池温度达到{value}℃'**
  String ruleBatteryTempAbove(int value);

  /// No description provided for @ruleDeviceTempAbove.
  ///
  /// In zh, this message translates to:
  /// **'设备温度达到{value}℃'**
  String ruleDeviceTempAbove(int value);

  /// No description provided for @ruleScreenTempAbove.
  ///
  /// In zh, this message translates to:
  /// **'屏幕温度达到{value}℃'**
  String ruleScreenTempAbove(int value);

  /// No description provided for @tempThreshold.
  ///
  /// In zh, this message translates to:
  /// **'温度阈值（℃）'**
  String get tempThreshold;

  /// No description provided for @temperatureTitle.
  ///
  /// In zh, this message translates to:
  /// **'温度推送'**
  String get temperatureTitle;

  /// No description provided for @noRules.
  ///
  /// In zh, this message translates to:
  /// **'暂无温度规则，点击右上角 + 添加'**
  String get noRules;

  /// No description provided for @disable.
  ///
  /// In zh, this message translates to:
  /// **'停用'**
  String get disable;

  /// No description provided for @temperatureNotifyEnabled.
  ///
  /// In zh, this message translates to:
  /// **'温度推送通知'**
  String get temperatureNotifyEnabled;

  /// No description provided for @textMenuShare.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get textMenuShare;

  /// No description provided for @offlineCacheDropped.
  ///
  /// In zh, this message translates to:
  /// **'离线期间缓存已满，{n} 条最旧通知没能进历史记录'**
  String offlineCacheDropped(int n);

  /// No description provided for @fnthinkPush.
  ///
  /// In zh, this message translates to:
  /// **'幻念推送'**
  String get fnthinkPush;

  /// No description provided for @fnthinkSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'幻念推送设置'**
  String get fnthinkSettingsTitle;

  /// No description provided for @fnthinkReceive.
  ///
  /// In zh, this message translates to:
  /// **'接收推送'**
  String get fnthinkReceive;

  /// No description provided for @fnthinkReceiveDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后才会从服务器收取消息；关闭后既不发送也不接收'**
  String get fnthinkReceiveDesc;

  /// No description provided for @fnthinkChannelDisclosure.
  ///
  /// In zh, this message translates to:
  /// **'收到的推送是否响铃、振动或显示横幅，由系统通知设置中的「幻念推送 · 收件」渠道决定。本机已按最高档创建该渠道：重要性为紧急（显示横幅）、声音为系统默认通知音、振动已开启。部分厂商系统（如小米）在该层之上另有按应用管理的悬浮窗与锁屏开关，需在系统设置中核对。'**
  String get fnthinkChannelDisclosure;

  /// No description provided for @fnthinkOpenChannelSettings.
  ///
  /// In zh, this message translates to:
  /// **'打开系统渠道设置'**
  String get fnthinkOpenChannelSettings;

  /// No description provided for @fnthinkConsentTitle.
  ///
  /// In zh, this message translates to:
  /// **'允许通知内容经服务器中转？'**
  String get fnthinkConsentTitle;

  /// No description provided for @fnthinkConsentMsg.
  ///
  /// In zh, this message translates to:
  /// **'① 不用幻念推送：全部逻辑在本机完成，通知内容不经过任何服务器。\n② 只用本软件转发通知：同样不经过服务器，服务器不收集任何通知内容。\n③ 使用幻念推送：消息需经服务器中转才能送到这台手机 —— 未送达期间正文在服务端加密暂存，最长 7 天，送达或到期立即删除；配对口令与身份私钥不上传，审计只保存元数据（不含正文）。'**
  String get fnthinkConsentMsg;

  /// No description provided for @fnthinkConsentAgree.
  ///
  /// In zh, this message translates to:
  /// **'我已了解并同意'**
  String get fnthinkConsentAgree;

  /// No description provided for @fnthinkConsentGranted.
  ///
  /// In zh, this message translates to:
  /// **'已同意内容经服务器中转'**
  String get fnthinkConsentGranted;

  /// No description provided for @fnthinkConsentPending.
  ///
  /// In zh, this message translates to:
  /// **'尚未同意中转：经服务器的收发均已停止'**
  String get fnthinkConsentPending;

  /// No description provided for @fnthinkConsentNotGranted.
  ///
  /// In zh, this message translates to:
  /// **'本机尚未同意内容经服务器中转，本次操作未执行'**
  String get fnthinkConsentNotGranted;

  /// No description provided for @fnthinkRelayConsentSection.
  ///
  /// In zh, this message translates to:
  /// **'经服务器中转'**
  String get fnthinkRelayConsentSection;

  /// No description provided for @fnthinkConsentRevoke.
  ///
  /// In zh, this message translates to:
  /// **'撤销同意'**
  String get fnthinkConsentRevoke;

  /// No description provided for @fnthinkConsentRevokeTitle.
  ///
  /// In zh, this message translates to:
  /// **'要撤销「经服务器中转」的同意吗？'**
  String get fnthinkConsentRevokeTitle;

  /// No description provided for @fnthinkConsentRevokeMsg.
  ///
  /// In zh, this message translates to:
  /// **'撤销后，以下功能立即停止：经服务器的收发（收货循环下一轮起中断）、远程控制、接入端点的增/改/删、发起与批准配对、幻念通道的创建/启用与发送、以及携带正文的测试。非浸入探针不受影响（仅读取能力级，不触发实际投递）。配对名单、接入端点、幻念通道配置、收发历史与配对记录不会删除。恢复需重新完成同意流程'**
  String get fnthinkConsentRevokeMsg;

  /// No description provided for @fnthinkConsentRevokeDone.
  ///
  /// In zh, this message translates to:
  /// **'已撤销：经服务器的收发与远程控制均不可用，配置与历史记录未删除。'**
  String get fnthinkConsentRevokeDone;

  /// No description provided for @fnthinkConsentGateTitle.
  ///
  /// In zh, this message translates to:
  /// **'此操作需先将内容交由服务器中转'**
  String get fnthinkConsentGateTitle;

  /// No description provided for @fnthinkConsentGateMsg.
  ///
  /// In zh, this message translates to:
  /// **'「{action}」须先获得「内容经服务器中转」授权：幻念收发、接入端点管理、配对关系与通道发送均经中转服务器处理，使用前须先行同意。授权入口位于「幻念推送 → 接收推送」页（授权前可阅读完整说明）。完成授权后请返回此处，再次点击即可继续。'**
  String fnthinkConsentGateMsg(Object action);

  /// No description provided for @fnthinkConsentGateGo.
  ///
  /// In zh, this message translates to:
  /// **'前往该页授权'**
  String get fnthinkConsentGateGo;

  /// No description provided for @fnthinkConsentGateThisStep.
  ///
  /// In zh, this message translates to:
  /// **'本操作'**
  String get fnthinkConsentGateThisStep;

  /// No description provided for @fnthinkSendTargetGoPair.
  ///
  /// In zh, this message translates to:
  /// **'前往配对'**
  String get fnthinkSendTargetGoPair;

  /// No description provided for @fnthinkSendTargetTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送目标'**
  String get fnthinkSendTargetTitle;

  /// No description provided for @fnthinkSendTargetDevices.
  ///
  /// In zh, this message translates to:
  /// **'已配对的设备'**
  String get fnthinkSendTargetDevices;

  /// No description provided for @fnthinkSendTargetNoPeer.
  ///
  /// In zh, this message translates to:
  /// **'本机尚未配对任何设备，请先在「设备配对」页完成配对，或在下方选择一条 Webhook 通道。'**
  String get fnthinkSendTargetNoPeer;

  /// No description provided for @fnthinkSendTargetWebhooks.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 通道'**
  String get fnthinkSendTargetWebhooks;

  /// No description provided for @fnthinkSendTargetWebhookEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚无已启用的 Webhook 通道，请在「幻念通道」页创建一条（填写接入端点的推送地址并保持启用）。'**
  String get fnthinkSendTargetWebhookEmpty;

  /// No description provided for @fnthinkSendTargetWebhookOnlyForNotice.
  ///
  /// In zh, this message translates to:
  /// **'远程指令只能发送至已配对设备；Webhook 通道没有配对关系，也没有档位授权。如需发送至通道，请切换回「一条通知」。'**
  String get fnthinkSendTargetWebhookOnlyForNotice;

  /// No description provided for @fnthinkSendNoticeVsCommand.
  ///
  /// In zh, this message translates to:
  /// **'「一条通知」是让对端查看一段内容（无需任何授权，也不执行动作）；「一条远程指令」是让对端执行一个动作（需要配对关系与档位授权，最高档位还需通过延时确认）。'**
  String get fnthinkSendNoticeVsCommand;

  /// No description provided for @fnthinkHubSendDesc.
  ///
  /// In zh, this message translates to:
  /// **'发送至已配对设备，或发送至 Webhook 通道；与「远程指令」不属于同一层级'**
  String get fnthinkHubSendDesc;

  /// No description provided for @fnthinkHealthNever.
  ///
  /// In zh, this message translates to:
  /// **'协议面未知：暂无协议请求读数'**
  String get fnthinkHealthNever;

  /// No description provided for @fnthinkHealthReachable.
  ///
  /// In zh, this message translates to:
  /// **'协议面就绪：最近一次幻念请求成功'**
  String get fnthinkHealthReachable;

  /// No description provided for @fnthinkHealthUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'协议面不可用：最近一次幻念请求失败'**
  String get fnthinkHealthUnreachable;

  /// No description provided for @fnthinkPollGatewayTimeout.
  ///
  /// In zh, this message translates to:
  /// **'网关超时（源站 25 秒内没有响应）'**
  String get fnthinkPollGatewayTimeout;

  /// No description provided for @fnthinkPollRoundInProgress.
  ///
  /// In zh, this message translates to:
  /// **'上一轮还在跑，本次跳过'**
  String get fnthinkPollRoundInProgress;

  /// No description provided for @fnthinkPollGatewayUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'网关暂时不可用（HTTP {code}）'**
  String fnthinkPollGatewayUnavailable(String code);

  /// No description provided for @fnthinkReachabilityLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务可达'**
  String get fnthinkReachabilityLabel;

  /// No description provided for @fnthinkProtocolLabel.
  ///
  /// In zh, this message translates to:
  /// **'协议面'**
  String get fnthinkProtocolLabel;

  /// No description provided for @fnthinkServerVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'服务端版本'**
  String get fnthinkServerVersionLabel;

  /// No description provided for @fnthinkServerVersionMatch.
  ///
  /// In zh, this message translates to:
  /// **'{version} · {files} 个文件一致'**
  String fnthinkServerVersionMatch(String version, int files);

  /// No description provided for @fnthinkServerVersionDrift.
  ///
  /// In zh, this message translates to:
  /// **'{version} · 与清单不符 {count} 个文件'**
  String fnthinkServerVersionDrift(String version, int count);

  /// No description provided for @fnthinkServerVersionUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知（旧服务端或清单缺失）'**
  String get fnthinkServerVersionUnknown;

  /// No description provided for @fnthinkReachabilityOk.
  ///
  /// In zh, this message translates to:
  /// **'可达 · {n} ms（{ago}）'**
  String fnthinkReachabilityOk(int n, String ago);

  /// No description provided for @fnthinkReachabilityFailed.
  ///
  /// In zh, this message translates to:
  /// **'不可达（{ago}）'**
  String fnthinkReachabilityFailed(String ago);

  /// No description provided for @fnthinkReachabilityStale.
  ///
  /// In zh, this message translates to:
  /// **'上次探测于 {ago}，当前未知'**
  String fnthinkReachabilityStale(String ago);

  /// No description provided for @fnthinkReachabilityNever.
  ///
  /// In zh, this message translates to:
  /// **'尚未探测'**
  String get fnthinkReachabilityNever;

  /// No description provided for @fnthinkProtocolReadyShort.
  ///
  /// In zh, this message translates to:
  /// **'就绪 · 最近一次幻念请求成功（{ago}）'**
  String fnthinkProtocolReadyShort(String ago);

  /// No description provided for @fnthinkProtocolFailedShort.
  ///
  /// In zh, this message translates to:
  /// **'不可用 · 最近一次幻念请求失败（{ago}）'**
  String fnthinkProtocolFailedShort(String ago);

  /// No description provided for @fnthinkProtocolStale.
  ///
  /// In zh, this message translates to:
  /// **'上次成功于 {ago}，当前未知'**
  String fnthinkProtocolStale(String ago);

  /// No description provided for @fnthinkProtocolNever.
  ///
  /// In zh, this message translates to:
  /// **'未知 · 暂无协议请求读数'**
  String get fnthinkProtocolNever;

  /// No description provided for @fnthinkProtocolUnverified.
  ///
  /// In zh, this message translates to:
  /// **'未验证 · 服务有响应，但尚无成功的协议请求'**
  String get fnthinkProtocolUnverified;

  /// No description provided for @fnthinkStatusRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在收取'**
  String get fnthinkStatusRunning;

  /// No description provided for @fnthinkStatusIdle.
  ///
  /// In zh, this message translates to:
  /// **'当前未运行'**
  String get fnthinkStatusIdle;

  /// No description provided for @fnthinkReceiveNow.
  ///
  /// In zh, this message translates to:
  /// **'立即收取'**
  String get fnthinkReceiveNow;

  /// No description provided for @fnthinkReceiveDisabled.
  ///
  /// In zh, this message translates to:
  /// **'接收功能未开启，本次操作未执行'**
  String get fnthinkReceiveDisabled;

  /// No description provided for @fnthinkReceiveSkipped.
  ///
  /// In zh, this message translates to:
  /// **'上一轮尚未结束，本轮结果将在其结束后显示'**
  String get fnthinkReceiveSkipped;

  /// No description provided for @fnthinkIdentitySection.
  ///
  /// In zh, this message translates to:
  /// **'本机身份'**
  String get fnthinkIdentitySection;

  /// No description provided for @fnthinkAddressCode.
  ///
  /// In zh, this message translates to:
  /// **'本机地址码'**
  String get fnthinkAddressCode;

  /// No description provided for @fnthinkAddressCodeNone.
  ///
  /// In zh, this message translates to:
  /// **'还没生成（第一次挂口令或开始接收时生成）'**
  String get fnthinkAddressCodeNone;

  /// No description provided for @fnthinkCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get fnthinkCopy;

  /// No description provided for @fnthinkCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制到剪贴板'**
  String get fnthinkCopied;

  /// No description provided for @fnthinkResetCode.
  ///
  /// In zh, this message translates to:
  /// **'重置地址码'**
  String get fnthinkResetCode;

  /// No description provided for @fnthinkResetCodeTitle.
  ///
  /// In zh, this message translates to:
  /// **'更换地址码？'**
  String get fnthinkResetCodeTitle;

  /// No description provided for @fnthinkResetCodeMsg.
  ///
  /// In zh, this message translates to:
  /// **'本机地址码将在所有对端白名单中立即失效，原有配对关系全部失效，需重新配对。'**
  String get fnthinkResetCodeMsg;

  /// No description provided for @fnthinkResetIdentity.
  ///
  /// In zh, this message translates to:
  /// **'重置身份'**
  String get fnthinkResetIdentity;

  /// No description provided for @fnthinkResetIdentityTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置本机身份？'**
  String get fnthinkResetIdentityTitle;

  /// No description provided for @fnthinkResetIdentityMsg.
  ///
  /// In zh, this message translates to:
  /// **'本机身份密钥会从系统密钥库删除并重新生成，地址码与配对口令同时作废；所有已配对的对端都需要重新配对。'**
  String get fnthinkResetIdentityMsg;

  /// No description provided for @fnthinkResetIdentityFailed.
  ///
  /// In zh, this message translates to:
  /// **'身份密钥没能删除干净，本次未更换地址码。请重试。'**
  String get fnthinkResetIdentityFailed;

  /// No description provided for @fnthinkPairingCode.
  ///
  /// In zh, this message translates to:
  /// **'配对口令'**
  String get fnthinkPairingCode;

  /// No description provided for @fnthinkPairingNone.
  ///
  /// In zh, this message translates to:
  /// **'现在没挂出口令'**
  String get fnthinkPairingNone;

  /// No description provided for @fnthinkRevokePairing.
  ///
  /// In zh, this message translates to:
  /// **'撤掉口令'**
  String get fnthinkRevokePairing;

  /// No description provided for @fnthinkArmPairing.
  ///
  /// In zh, this message translates to:
  /// **'挂出一枚新口令'**
  String get fnthinkArmPairing;

  /// No description provided for @fnthinkPairingHeld.
  ///
  /// In zh, this message translates to:
  /// **'已挂出 {n}'**
  String fnthinkPairingHeld(String n);

  /// No description provided for @fnthinkPairingExpireNote.
  ///
  /// In zh, this message translates to:
  /// **'是否过期、有没有被用掉都由服务器判，这台手机只负责把它挂出来'**
  String get fnthinkPairingExpireNote;

  /// No description provided for @fnthinkPairingPeersHint.
  ///
  /// In zh, this message translates to:
  /// **'对端需要以下两项：本机地址码与本次一次性口令'**
  String get fnthinkPairingPeersHint;

  /// No description provided for @fnthinkPairingLifecycleActive.
  ///
  /// In zh, this message translates to:
  /// **'这一枚看起来还有效：对端现在可以用它配对'**
  String get fnthinkPairingLifecycleActive;

  /// No description provided for @fnthinkPairingLifecycleConsumed.
  ///
  /// In zh, this message translates to:
  /// **'这一枚已经用过了：成功配对过一次，它不会再被接受'**
  String get fnthinkPairingLifecycleConsumed;

  /// No description provided for @fnthinkPairingLifecycleExpired.
  ///
  /// In zh, this message translates to:
  /// **'这一枚看起来过期了：请重新生成'**
  String get fnthinkPairingLifecycleExpired;

  /// No description provided for @fnthinkPairingLifecycleNotPublished.
  ///
  /// In zh, this message translates to:
  /// **'这一枚已失效：服务器没收到它，对端配上不去'**
  String get fnthinkPairingLifecycleNotPublished;

  /// No description provided for @fnthinkPairingLifecycleUnknown.
  ///
  /// In zh, this message translates to:
  /// **'这一枚的时限读数不完整（不知道挂了多久/服务器收没收到）'**
  String get fnthinkPairingLifecycleUnknown;

  /// No description provided for @fnthinkPairingRegenerate.
  ///
  /// In zh, this message translates to:
  /// **'重新生成'**
  String get fnthinkPairingRegenerate;

  /// No description provided for @fnthinkIdentityKey.
  ///
  /// In zh, this message translates to:
  /// **'身份密钥'**
  String get fnthinkIdentityKey;

  /// No description provided for @fnthinkKeystoreOn.
  ///
  /// In zh, this message translates to:
  /// **'由系统密钥库保管'**
  String get fnthinkKeystoreOn;

  /// No description provided for @fnthinkKeystoreOff.
  ///
  /// In zh, this message translates to:
  /// **'只存在本机文件（这台设备没有可用的密钥库）'**
  String get fnthinkKeystoreOff;

  /// No description provided for @fnthinkKeystoreUnknown.
  ///
  /// In zh, this message translates to:
  /// **'取不到身份 —— 这是身份问题，不是网络问题'**
  String get fnthinkKeystoreUnknown;

  /// No description provided for @fnthinkServerSection.
  ///
  /// In zh, this message translates to:
  /// **'服务器'**
  String get fnthinkServerSection;

  /// No description provided for @fnthinkHost.
  ///
  /// In zh, this message translates to:
  /// **'服务地址'**
  String get fnthinkHost;

  /// No description provided for @fnthinkHostEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改服务地址'**
  String get fnthinkHostEditTitle;

  /// No description provided for @fnthinkHostDesc.
  ///
  /// In zh, this message translates to:
  /// **'仅填写主机名（可含端口）；scheme 由协议确定，无需填写 https://'**
  String get fnthinkHostDesc;

  /// No description provided for @fnthinkHostReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get fnthinkHostReset;

  /// No description provided for @fnthinkHostSwitch.
  ///
  /// In zh, this message translates to:
  /// **'切换服务'**
  String get fnthinkHostSwitch;

  /// No description provided for @fnthinkHostProbeNow.
  ///
  /// In zh, this message translates to:
  /// **'测量延迟'**
  String get fnthinkHostProbeNow;

  /// No description provided for @fnthinkHostProbing.
  ///
  /// In zh, this message translates to:
  /// **'正在测量延迟…'**
  String get fnthinkHostProbing;

  /// No description provided for @fnthinkHostRegionInternational.
  ///
  /// In zh, this message translates to:
  /// **'全球（洛杉矶）'**
  String get fnthinkHostRegionInternational;

  /// No description provided for @fnthinkHostRegionMainland.
  ///
  /// In zh, this message translates to:
  /// **'中国（成都）'**
  String get fnthinkHostRegionMainland;

  /// No description provided for @fnthinkHostNoCandidates.
  ///
  /// In zh, this message translates to:
  /// **'协议契约未声明可选的服务地址'**
  String get fnthinkHostNoCandidates;

  /// No description provided for @fnthinkHostUpdateNote.
  ///
  /// In zh, this message translates to:
  /// **'检查更新使用独立链路，不随此处切换。'**
  String get fnthinkHostUpdateNote;

  /// No description provided for @fnthinkContractVersionMismatch.
  ///
  /// In zh, this message translates to:
  /// **'服务器上的协议版本较旧，部分消息将无法发送'**
  String get fnthinkContractVersionMismatch;

  /// No description provided for @fnthinkContractVersionUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'无法判断服务器协议版本是否为最新'**
  String get fnthinkContractVersionUnreadable;

  /// No description provided for @fnthinkBoundary.
  ///
  /// In zh, this message translates to:
  /// **'开着接收之后，通知内容会经过服务器中转：服务器那一侧看得见消息正文与元数据。'**
  String get fnthinkBoundary;

  /// No description provided for @fnthinkContractUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取随包协议契约，本页暂时无法修改任何设置：{reason}'**
  String fnthinkContractUnavailable(String reason);

  /// No description provided for @fnthinkDirForwarded.
  ///
  /// In zh, this message translates to:
  /// **'转发'**
  String get fnthinkDirForwarded;

  /// No description provided for @fnthinkDirInbox.
  ///
  /// In zh, this message translates to:
  /// **'收件（幻念）'**
  String get fnthinkDirInbox;

  /// No description provided for @fnthinkInboxEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有收到过消息'**
  String get fnthinkInboxEmpty;

  /// No description provided for @fnthinkMessageGoneFromHistory.
  ///
  /// In zh, this message translates to:
  /// **'这一条已经不在本机的收件历史里（可能被保留策略清掉了）'**
  String get fnthinkMessageGoneFromHistory;

  /// No description provided for @fnthinkInboxEntry.
  ///
  /// In zh, this message translates to:
  /// **'幻念收件'**
  String get fnthinkInboxEntry;

  /// No description provided for @fnthinkInboxUnread.
  ///
  /// In zh, this message translates to:
  /// **'未读 {n} 条'**
  String fnthinkInboxUnread(int n);

  /// No description provided for @fnthinkPairingAcked.
  ///
  /// In zh, this message translates to:
  /// **'服务器已收到这枚口令，对端现在可以拿它来配'**
  String get fnthinkPairingAcked;

  /// No description provided for @fnthinkPairingLocalOnly.
  ///
  /// In zh, this message translates to:
  /// **'只有这台设备记下了它，服务器还没收到（{reason}）。对端现在扫这串会失败'**
  String fnthinkPairingLocalOnly(String reason);

  /// No description provided for @fnthinkPairingAckUnknown.
  ///
  /// In zh, this message translates to:
  /// **'这台没有问过服务器收没收到 —— 重新挂一枚才能确认'**
  String get fnthinkPairingAckUnknown;

  /// No description provided for @fnthinkOutcomeDone.
  ///
  /// In zh, this message translates to:
  /// **'这一步做完了'**
  String get fnthinkOutcomeDone;

  /// No description provided for @fnthinkOutcomeFailed.
  ///
  /// In zh, this message translates to:
  /// **'这一步没做成'**
  String get fnthinkOutcomeFailed;

  /// No description provided for @fnthinkPairRequests.
  ///
  /// In zh, this message translates to:
  /// **'待你确认的配对请求'**
  String get fnthinkPairRequests;

  /// No description provided for @fnthinkPairRequestLine.
  ///
  /// In zh, this message translates to:
  /// **'{peer} 请求与本机配对，请求档位为 {level} · {at}'**
  String fnthinkPairRequestLine(String peer, String level, String at);

  /// No description provided for @fnthinkPairRefresh.
  ///
  /// In zh, this message translates to:
  /// **'向服务器查询对端答复'**
  String get fnthinkPairRefresh;

  /// No description provided for @fnthinkPairRefreshQuiet.
  ///
  /// In zh, this message translates to:
  /// **'已向服务器查询，对端暂无新结论'**
  String get fnthinkPairRefreshQuiet;

  /// No description provided for @fnthinkPairRequestsSent.
  ///
  /// In zh, this message translates to:
  /// **'本机发起的配对请求'**
  String get fnthinkPairRequestsSent;

  /// No description provided for @fnthinkPairSentLine.
  ///
  /// In zh, this message translates to:
  /// **'发送至 {peer} · 请求档位 {level} · {status} · {at}'**
  String fnthinkPairSentLine(
    String peer,
    String level,
    String status,
    String at,
  );

  /// No description provided for @fnthinkPairStatePending.
  ///
  /// In zh, this message translates to:
  /// **'等待对端答复'**
  String get fnthinkPairStatePending;

  /// No description provided for @fnthinkPairStateApproved.
  ///
  /// In zh, this message translates to:
  /// **'对端已同意'**
  String get fnthinkPairStateApproved;

  /// No description provided for @fnthinkPairStateDenied.
  ///
  /// In zh, this message translates to:
  /// **'对端已拒绝'**
  String get fnthinkPairStateDenied;

  /// No description provided for @fnthinkPairStateExpired.
  ///
  /// In zh, this message translates to:
  /// **'配对口令已过期'**
  String get fnthinkPairStateExpired;

  /// No description provided for @fnthinkPairStateUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知状态：{status}'**
  String fnthinkPairStateUnknown(String status);

  /// No description provided for @fnthinkPairHistoryTitle.
  ///
  /// In zh, this message translates to:
  /// **'配对历史'**
  String get fnthinkPairHistoryTitle;

  /// No description provided for @fnthinkPairHistoryWants.
  ///
  /// In zh, this message translates to:
  /// **'请求档位 {level}'**
  String fnthinkPairHistoryWants(String level);

  /// No description provided for @fnthinkPairHistoryOutgoing.
  ///
  /// In zh, this message translates to:
  /// **'本机发起'**
  String get fnthinkPairHistoryOutgoing;

  /// No description provided for @fnthinkPairHistoryIncoming.
  ///
  /// In zh, this message translates to:
  /// **'对端请求'**
  String get fnthinkPairHistoryIncoming;

  /// No description provided for @fnthinkPairHistoryManage.
  ///
  /// In zh, this message translates to:
  /// **'多选'**
  String get fnthinkPairHistoryManage;

  /// No description provided for @fnthinkPairHistorySelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get fnthinkPairHistorySelectAll;

  /// No description provided for @fnthinkPairHistoryDeselectAll.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get fnthinkPairHistoryDeselectAll;

  /// No description provided for @fnthinkPairHistorySelectByOutcome.
  ///
  /// In zh, this message translates to:
  /// **'按结论选择'**
  String get fnthinkPairHistorySelectByOutcome;

  /// No description provided for @fnthinkPairHistoryDeleteSelected.
  ///
  /// In zh, this message translates to:
  /// **'删除所选'**
  String get fnthinkPairHistoryDeleteSelected;

  /// No description provided for @fnthinkPairHistoryClearAll.
  ///
  /// In zh, this message translates to:
  /// **'全部清空'**
  String get fnthinkPairHistoryClearAll;

  /// No description provided for @fnthinkPairHistoryDeleteOneTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除这条配对历史？'**
  String get fnthinkPairHistoryDeleteOneTitle;

  /// No description provided for @fnthinkPairHistoryDeleteOneMsg.
  ///
  /// In zh, this message translates to:
  /// **'将从本机移除这条记录，不影响已配对设备与待确认请求。'**
  String get fnthinkPairHistoryDeleteOneMsg;

  /// No description provided for @fnthinkPairHistoryDeleteSelectedTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除所选的配对历史？'**
  String get fnthinkPairHistoryDeleteSelectedTitle;

  /// No description provided for @fnthinkPairHistoryDeleteSelectedMsg.
  ///
  /// In zh, this message translates to:
  /// **'将从本机移除所选的 {n} 条记录，不影响已配对设备与待确认请求。'**
  String fnthinkPairHistoryDeleteSelectedMsg(int n);

  /// No description provided for @fnthinkPairHistoryClearAllTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空全部配对历史？'**
  String get fnthinkPairHistoryClearAllTitle;

  /// No description provided for @fnthinkPairHistoryClearAllMsg.
  ///
  /// In zh, this message translates to:
  /// **'将从本机移除全部 {n} 条配对历史，不影响已配对设备与待确认请求。'**
  String fnthinkPairHistoryClearAllMsg(int n);

  /// No description provided for @fnthinkPairHistoryDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'配对历史删除失败，请稍后重试'**
  String get fnthinkPairHistoryDeleteFailed;

  /// No description provided for @agoMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{n} 分钟前'**
  String agoMinutes(int n);

  /// No description provided for @agoHours.
  ///
  /// In zh, this message translates to:
  /// **'{n} 小时前'**
  String agoHours(int n);

  /// No description provided for @agoSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{n} 秒前'**
  String agoSeconds(int n);

  /// No description provided for @fnthinkHubPeersWaiting.
  ///
  /// In zh, this message translates to:
  /// **'{n} 条待您答复'**
  String fnthinkHubPeersWaiting(int n);

  /// No description provided for @fnthinkHubPeersOutgoing.
  ///
  /// In zh, this message translates to:
  /// **'{n} 条仍在等待对端答复'**
  String fnthinkHubPeersOutgoing(int n);

  /// No description provided for @fnthinkPairWillGrant.
  ///
  /// In zh, this message translates to:
  /// **'本机本次最多可授予 {level}；更高档位需在本机确认'**
  String fnthinkPairWillGrant(String level);

  /// No description provided for @fnthinkPairUnknownLevel.
  ///
  /// In zh, this message translates to:
  /// **'对端所报档位「{level}」不在本机档位表中，无法同意，仅可拒绝'**
  String fnthinkPairUnknownLevel(String level);

  /// No description provided for @fnthinkPairApprove.
  ///
  /// In zh, this message translates to:
  /// **'同意'**
  String get fnthinkPairApprove;

  /// No description provided for @fnthinkPairDeny.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get fnthinkPairDeny;

  /// No description provided for @fnthinkPairApproveOutbound.
  ///
  /// In zh, this message translates to:
  /// **'同意时同时将其设为外发目标'**
  String get fnthinkPairApproveOutbound;

  /// No description provided for @fnthinkPairApproveOutboundDesc.
  ///
  /// In zh, this message translates to:
  /// **'勾选后，本机将立即完成两项：勾选名单项，并创建一条目标为该设备的通道。'**
  String get fnthinkPairApproveOutboundDesc;

  /// No description provided for @fnthinkPairChannelIdLabel.
  ///
  /// In zh, this message translates to:
  /// **'本机哪一条通道（号）'**
  String get fnthinkPairChannelIdLabel;

  /// No description provided for @fnthinkPairApprovedOneWay.
  ///
  /// In zh, this message translates to:
  /// **'两台设备现已可互相发送通知：本次确认写入了两段授权，分别保存在被投设备的名单中。尚未完成的是逐项权限：L2 动作与 L3 设置需由对端在其同意界面上自行勾选，本机无法代为操作。'**
  String get fnthinkPairApprovedOneWay;

  /// No description provided for @fnthinkPairAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'同意配对？'**
  String get fnthinkPairAskTitle;

  /// No description provided for @fnthinkPairAskMsg.
  ///
  /// In zh, this message translates to:
  /// **'将 {peer} 加入本机名单并授予 {level}。同意后，该设备可向本机推送消息。'**
  String fnthinkPairAskMsg(String peer, String level);

  /// No description provided for @fnthinkPairApproved.
  ///
  /// In zh, this message translates to:
  /// **'已同意 {peer}，服务端记录档位为 {level}'**
  String fnthinkPairApproved(String peer, String level);

  /// No description provided for @fnthinkPairDenied.
  ///
  /// In zh, this message translates to:
  /// **'已拒绝 {peer}'**
  String fnthinkPairDenied(String peer);

  /// No description provided for @fnthinkPairKeySwapped.
  ///
  /// In zh, this message translates to:
  /// **'{peer} 的地址码上次使用另一把公钥，本机未作任何修改。该设备可能已重建身份，也可能有人冒用该地址码'**
  String fnthinkPairKeySwapped(String peer);

  /// No description provided for @fnthinkPairFailed.
  ///
  /// In zh, this message translates to:
  /// **'未获同意：{reason}'**
  String fnthinkPairFailed(String reason);

  /// No description provided for @fnthinkPairNoGrantedLevel.
  ///
  /// In zh, this message translates to:
  /// **'服务端已接受，但未返回记录的档位，本机名单未写入'**
  String get fnthinkPairNoGrantedLevel;

  /// No description provided for @fnthinkPeerStoreUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'服务端已接受，但本机未接入名单存储，名单未写入'**
  String get fnthinkPeerStoreUnavailable;

  /// No description provided for @fnthinkPeerWriteFailed.
  ///
  /// In zh, this message translates to:
  /// **'服务端已接受，但本机写入名单失败，名单未写入'**
  String get fnthinkPeerWriteFailed;

  /// No description provided for @fnthinkPeersTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备配对'**
  String get fnthinkPeersTitle;

  /// No description provided for @fnthinkSenderDisplayLabel.
  ///
  /// In zh, this message translates to:
  /// **'收件中发送人的显示方式'**
  String get fnthinkSenderDisplayLabel;

  /// No description provided for @fnthinkSenderDisplayAliasFirst.
  ///
  /// In zh, this message translates to:
  /// **'备注优先'**
  String get fnthinkSenderDisplayAliasFirst;

  /// No description provided for @fnthinkSenderDisplayDeviceName.
  ///
  /// In zh, this message translates to:
  /// **'设备名'**
  String get fnthinkSenderDisplayDeviceName;

  /// No description provided for @fnthinkSenderDisplayBoth.
  ///
  /// In zh, this message translates to:
  /// **'两者均显示'**
  String get fnthinkSenderDisplayBoth;

  /// No description provided for @fnthinkHubTitle.
  ///
  /// In zh, this message translates to:
  /// **'幻念推送'**
  String get fnthinkHubTitle;

  /// No description provided for @fnthinkHubDesc.
  ///
  /// In zh, this message translates to:
  /// **'发送去向：设备绑定、发起推送与接收设置均位于此区域。'**
  String get fnthinkHubDesc;

  /// No description provided for @fnthinkHubPeersDesc.
  ///
  /// In zh, this message translates to:
  /// **'显示已配对设备数量，可向设备发送消息，也可撤销指定设备。'**
  String get fnthinkHubPeersDesc;

  /// No description provided for @fnthinkHubReceiveDesc.
  ///
  /// In zh, this message translates to:
  /// **'接收消息、轮询间隔，以及对端可让本机执行的操作（远程执行），均在此处配置。'**
  String get fnthinkHubReceiveDesc;

  /// No description provided for @fnthinkHubSettingsDesc.
  ///
  /// In zh, this message translates to:
  /// **'本机身份信息（地址码、配对口令、身份密钥），以及所连接的服务器。'**
  String get fnthinkHubSettingsDesc;

  /// No description provided for @fnthinkChannelTitle.
  ///
  /// In zh, this message translates to:
  /// **'幻念通道'**
  String get fnthinkChannelTitle;

  /// No description provided for @fnthinkChannelDesc.
  ///
  /// In zh, this message translates to:
  /// **'本机作为发送方时的转发目标：收到的通知将按此处配置转发。'**
  String get fnthinkChannelDesc;

  /// No description provided for @fnthinkPushChannel.
  ///
  /// In zh, this message translates to:
  /// **'幻念推送通道'**
  String get fnthinkPushChannel;

  /// No description provided for @fnthinkChannelNote.
  ///
  /// In zh, this message translates to:
  /// **'徽标记录的是最近一次「仅探测/探测并保存」的结果，并非自动探测：幻念通道无法在不打扰对端的情况下判断连通性。'**
  String get fnthinkChannelNote;

  /// No description provided for @fnthinkHubChannelsDesc.
  ///
  /// In zh, this message translates to:
  /// **'本机作为发送方时的转发目标。'**
  String get fnthinkHubChannelsDesc;

  /// No description provided for @fnthinkChannelEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚无幻念通道。新建通道后，本机收到的通知将转发至指定目标。'**
  String get fnthinkChannelEmpty;

  /// No description provided for @fnthinkChannelDeleteAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除此通道？'**
  String get fnthinkChannelDeleteAskTitle;

  /// No description provided for @fnthinkChannelDeleteAskMsg.
  ///
  /// In zh, this message translates to:
  /// **'删除后，本机将不再向「{name}」转发。'**
  String fnthinkChannelDeleteAskMsg(Object name);

  /// No description provided for @fnthinkChannelDeleted.
  ///
  /// In zh, this message translates to:
  /// **'通道已删除'**
  String get fnthinkChannelDeleted;

  /// No description provided for @fnthinkChannelName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get fnthinkChannelName;

  /// No description provided for @fnthinkChannelNameHint.
  ///
  /// In zh, this message translates to:
  /// **'为此通道命名'**
  String get fnthinkChannelNameHint;

  /// No description provided for @fnthinkChannelNameEmpty.
  ///
  /// In zh, this message translates to:
  /// **'名称不能为空'**
  String get fnthinkChannelNameEmpty;

  /// No description provided for @fnthinkChannelTargetKind.
  ///
  /// In zh, this message translates to:
  /// **'转发目标'**
  String get fnthinkChannelTargetKind;

  /// No description provided for @fnthinkChannelTargetKindDevice.
  ///
  /// In zh, this message translates to:
  /// **'一台已勾选的设备'**
  String get fnthinkChannelTargetKindDevice;

  /// No description provided for @fnthinkChannelTargetKindWebhook.
  ///
  /// In zh, this message translates to:
  /// **'一个 Webhook 地址'**
  String get fnthinkChannelTargetKindWebhook;

  /// No description provided for @fnthinkChannelTarget.
  ///
  /// In zh, this message translates to:
  /// **'目标'**
  String get fnthinkChannelTarget;

  /// No description provided for @fnthinkChannelTargetEmpty.
  ///
  /// In zh, this message translates to:
  /// **'目标不能为空'**
  String get fnthinkChannelTargetEmpty;

  /// No description provided for @fnthinkChannelTargetBadScheme.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 目标必须以 https:// 开头'**
  String get fnthinkChannelTargetBadScheme;

  /// No description provided for @fnthinkChannelNoTargetPicked.
  ///
  /// In zh, this message translates to:
  /// **'尚未勾选任何设备，请先前往「设备配对」勾选一台。'**
  String get fnthinkChannelNoTargetPicked;

  /// No description provided for @fnthinkChannelTargetNotChecked.
  ///
  /// In zh, this message translates to:
  /// **'此设备尚未勾选为转发目标'**
  String get fnthinkChannelTargetNotChecked;

  /// No description provided for @fnthinkChannelTargetPick.
  ///
  /// In zh, this message translates to:
  /// **'从名单中选择一台设备'**
  String get fnthinkChannelTargetPick;

  /// No description provided for @fnthinkChannelEnabled.
  ///
  /// In zh, this message translates to:
  /// **'启用这条通道'**
  String get fnthinkChannelEnabled;

  /// No description provided for @fnthinkChannelRole.
  ///
  /// In zh, this message translates to:
  /// **'主备'**
  String get fnthinkChannelRole;

  /// No description provided for @fnthinkChannelProbeOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅探测'**
  String get fnthinkChannelProbeOnly;

  /// No description provided for @fnthinkChannelProbeAndSave.
  ///
  /// In zh, this message translates to:
  /// **'探测并保存'**
  String get fnthinkChannelProbeAndSave;

  /// No description provided for @fnthinkChannelProbeUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'Webhook 目标无法从本页测试（发送实现在原生侧），因此仅保存、不探测。'**
  String get fnthinkChannelProbeUnavailable;

  /// No description provided for @fnthinkChannelProbeWhy.
  ///
  /// In zh, this message translates to:
  /// **'将实际向对端发送一条消息（此通道族无不打扰对端的探针），对端会收到该消息。'**
  String get fnthinkChannelProbeWhy;

  /// No description provided for @fnthinkChannelProbeTitle.
  ///
  /// In zh, this message translates to:
  /// **'通道测试'**
  String get fnthinkChannelProbeTitle;

  /// No description provided for @fnthinkChannelProbeBody.
  ///
  /// In zh, this message translates to:
  /// **'这是一条从对端设备通道设置中发出的测试消息。'**
  String get fnthinkChannelProbeBody;

  /// No description provided for @fnthinkChannelProbeOk.
  ///
  /// In zh, this message translates to:
  /// **'已发送（{ms} 毫秒），徽标记录的就是本次结果。'**
  String fnthinkChannelProbeOk(Object ms);

  /// No description provided for @fnthinkChannelProbeRejected.
  ///
  /// In zh, this message translates to:
  /// **'对端未接受此消息（无报错，但状态不是 accepted）。'**
  String get fnthinkChannelProbeRejected;

  /// No description provided for @fnthinkChannelProbeFail.
  ///
  /// In zh, this message translates to:
  /// **'未发送：{reason}'**
  String fnthinkChannelProbeFail(Object reason);

  /// No description provided for @fnthinkChannelSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get fnthinkChannelSave;

  /// No description provided for @fnthinkChannelSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get fnthinkChannelSaved;

  /// No description provided for @fnthinkChannelNewTitle.
  ///
  /// In zh, this message translates to:
  /// **'新建幻念通道'**
  String get fnthinkChannelNewTitle;

  /// No description provided for @fnthinkChannelSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'没存上：{reason}'**
  String fnthinkChannelSaveFailed(Object reason);

  /// No description provided for @fnthinkPeerForwardToggle.
  ///
  /// In zh, this message translates to:
  /// **'本机 → 对端 · 可接收本机转发的通知'**
  String get fnthinkPeerForwardToggle;

  /// No description provided for @fnthinkPeerForwardChannelMade.
  ///
  /// In zh, this message translates to:
  /// **'已为对端创建通道，三项条件均已具备'**
  String get fnthinkPeerForwardChannelMade;

  /// No description provided for @fnthinkPeerForwardChannelKept.
  ///
  /// In zh, this message translates to:
  /// **'已存在通往该对端的通道，未重复创建'**
  String get fnthinkPeerForwardChannelKept;

  /// No description provided for @fnthinkPeerPresenceOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线 · 上次收取 {ago}'**
  String fnthinkPeerPresenceOnline(String ago);

  /// No description provided for @fnthinkPeerPresenceOffline.
  ///
  /// In zh, this message translates to:
  /// **'离线 · 上次收取 {ago}'**
  String fnthinkPeerPresenceOffline(String ago);

  /// No description provided for @fnthinkPeerPresenceOfflineQueued.
  ///
  /// In zh, this message translates to:
  /// **'离线只影响到达时间：发给它的消息会排在服务器，等它上线再投。'**
  String get fnthinkPeerPresenceOfflineQueued;

  /// No description provided for @fnthinkPeerPresenceUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知 · 还没上过线'**
  String get fnthinkPeerPresenceUnknown;

  /// No description provided for @fnthinkPeerPresenceNotShared.
  ///
  /// In zh, this message translates to:
  /// **'对方没有共享在线状态'**
  String get fnthinkPeerPresenceNotShared;

  /// No description provided for @fnthinkPeerPresenceLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在读取对端状态…'**
  String get fnthinkPeerPresenceLoading;

  /// No description provided for @fnthinkPeerPresenceFailed.
  ///
  /// In zh, this message translates to:
  /// **'这次没拿到对端状态（{reason}）'**
  String fnthinkPeerPresenceFailed(String reason);

  /// No description provided for @fnthinkPeerPresenceMissingRoute.
  ///
  /// In zh, this message translates to:
  /// **'服务器没有对端状态读口（服务端版本较旧）；需要部署新版 server/ 与契约。'**
  String get fnthinkPeerPresenceMissingRoute;

  /// No description provided for @fnthinkSelfCheck.
  ///
  /// In zh, this message translates to:
  /// **'自检'**
  String get fnthinkSelfCheck;

  /// No description provided for @fnthinkSelfChecking.
  ///
  /// In zh, this message translates to:
  /// **'自检中…'**
  String get fnthinkSelfChecking;

  /// No description provided for @fnthinkSelfCheckPresenceOk.
  ///
  /// In zh, this message translates to:
  /// **'对端状态读取接口正常'**
  String get fnthinkSelfCheckPresenceOk;

  /// No description provided for @fnthinkSelfCheckHealth.
  ///
  /// In zh, this message translates to:
  /// **'服务可达；契约版本：{verdict}'**
  String fnthinkSelfCheckHealth(Object verdict);

  /// No description provided for @fnthinkSelfCheckHealthUnknown.
  ///
  /// In zh, this message translates to:
  /// **'服务可达；协议契约版本不可读'**
  String get fnthinkSelfCheckHealthUnknown;

  /// No description provided for @fnthinkPeerForwardHint.
  ///
  /// In zh, this message translates to:
  /// **'勾选后，本机收到的通知才会转发至该对端。'**
  String get fnthinkPeerForwardHint;

  /// No description provided for @fnthinkPeerLine.
  ///
  /// In zh, this message translates to:
  /// **'对端 → 本机 · 已授予 {level} · {at}'**
  String fnthinkPeerLine(String level, String at);

  /// No description provided for @fnthinkPeersEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚未配对任何设备'**
  String get fnthinkPeersEmpty;

  /// No description provided for @fnthinkPeersError.
  ///
  /// In zh, this message translates to:
  /// **'无法读取名单（{reason}）；显示失败并不表示没有已配对设备'**
  String fnthinkPeersError(String reason);

  /// No description provided for @fnthinkPeersBoundary.
  ///
  /// In zh, this message translates to:
  /// **'此处记录本机已同意的设备。撤销时先由服务器收回授权，本机对应行随后消失；已收到的通知不会被删除。对端授予本机的许可，需由对端自行撤销。'**
  String get fnthinkPeersBoundary;

  /// No description provided for @fnthinkPeerRevoke.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get fnthinkPeerRevoke;

  /// No description provided for @fnthinkPeerSend.
  ///
  /// In zh, this message translates to:
  /// **'发送一条'**
  String get fnthinkPeerSend;

  /// No description provided for @fnthinkPeerRename.
  ///
  /// In zh, this message translates to:
  /// **'改名'**
  String get fnthinkPeerRename;

  /// No description provided for @fnthinkPeerRenameTitle.
  ///
  /// In zh, this message translates to:
  /// **'为该设备设置名称（仅本机可见）'**
  String get fnthinkPeerRenameTitle;

  /// No description provided for @fnthinkPeerRenameSaved.
  ///
  /// In zh, this message translates to:
  /// **'名称已改为 {alias}'**
  String fnthinkPeerRenameSaved(String alias);

  /// No description provided for @fnthinkPeerRenameCleared.
  ///
  /// In zh, this message translates to:
  /// **'名称已清除'**
  String get fnthinkPeerRenameCleared;

  /// No description provided for @fnthinkPeerRenameGone.
  ///
  /// In zh, this message translates to:
  /// **'该设备已不在名单中'**
  String get fnthinkPeerRenameGone;

  /// No description provided for @fnthinkPeerDetailTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备详情'**
  String get fnthinkPeerDetailTitle;

  /// No description provided for @fnthinkPeerPermissions.
  ///
  /// In zh, this message translates to:
  /// **'权限'**
  String get fnthinkPeerPermissions;

  /// No description provided for @fnthinkPeerPermissionsShort.
  ///
  /// In zh, this message translates to:
  /// **'允许对端在本机执行的操作；修改后请点击保存。'**
  String get fnthinkPeerPermissionsShort;

  /// No description provided for @fnthinkPeerPermissionsHelp.
  ///
  /// In zh, this message translates to:
  /// **'本页仅修改「对端 → 本机」方向的授权：保存后服务端立即按新清单判定，本机也同时按新清单放行或拒绝。希望在对方设备上执行的操作，须由对方自行修改。服务器版本较旧时将直接提示无权限修改入口。'**
  String get fnthinkPeerPermissionsHelp;

  /// No description provided for @fnthinkPeerGrantImpact.
  ///
  /// In zh, this message translates to:
  /// **'允许后，对方可以在这台设备上执行这一项。'**
  String get fnthinkPeerGrantImpact;

  /// No description provided for @fnthinkPeerGrantArgumentRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先填好下面的参数，再开启这一项。'**
  String get fnthinkPeerGrantArgumentRequired;

  /// No description provided for @fnthinkPeerGrantArgumentInvalid.
  ///
  /// In zh, this message translates to:
  /// **'参数格式或范围不对，请按提示修改后再开启。'**
  String get fnthinkPeerGrantArgumentInvalid;

  /// No description provided for @fnthinkPeerGrantLevelNote.
  ///
  /// In zh, this message translates to:
  /// **'档位仍为 {level}；本页仅修改逐项清单。'**
  String fnthinkPeerGrantLevelNote(String level);

  /// No description provided for @fnthinkPeerGrantSave.
  ///
  /// In zh, this message translates to:
  /// **'保存权限'**
  String get fnthinkPeerGrantSave;

  /// No description provided for @fnthinkPeerGrantNoChange.
  ///
  /// In zh, this message translates to:
  /// **'无改动'**
  String get fnthinkPeerGrantNoChange;

  /// No description provided for @fnthinkPeerGrantSaved.
  ///
  /// In zh, this message translates to:
  /// **'权限已保存；服务端与这台设备都已按新清单执行。'**
  String get fnthinkPeerGrantSaved;

  /// No description provided for @fnthinkPeerGrantFailed.
  ///
  /// In zh, this message translates to:
  /// **'没保存：{reason}'**
  String fnthinkPeerGrantFailed(String reason);

  /// No description provided for @fnthinkPeerGrantMissingRoute.
  ///
  /// In zh, this message translates to:
  /// **'服务器版本旧，没有改权限的入口。先升级服务端，或重新配对。'**
  String get fnthinkPeerGrantMissingRoute;

  /// No description provided for @fnthinkPeerGrantNoRelationship.
  ///
  /// In zh, this message translates to:
  /// **'服务器上已经没有这条配对关系，请重新配对。'**
  String get fnthinkPeerGrantNoRelationship;

  /// No description provided for @fnthinkPeerGrantLocalNotWritten.
  ///
  /// In zh, this message translates to:
  /// **'服务器已按新清单执行，但这台本机的名单没写成；请重新打开这一页确认。'**
  String get fnthinkPeerGrantLocalNotWritten;

  /// No description provided for @fnthinkPairPeer.
  ///
  /// In zh, this message translates to:
  /// **'与另一台设备配对'**
  String get fnthinkPairPeer;

  /// No description provided for @fnthinkPairPeerTitle.
  ///
  /// In zh, this message translates to:
  /// **'向该设备发起配对'**
  String get fnthinkPairPeerTitle;

  /// No description provided for @fnthinkPairPeerTargetHint.
  ///
  /// In zh, this message translates to:
  /// **'对端地址码（那台设备上显示的那一串）'**
  String get fnthinkPairPeerTargetHint;

  /// No description provided for @fnthinkPairPeerCodeHint.
  ///
  /// In zh, this message translates to:
  /// **'它刚挂出的一次性口令'**
  String get fnthinkPairPeerCodeHint;

  /// No description provided for @fnthinkPairPeerCodeNote.
  ///
  /// In zh, this message translates to:
  /// **'这串口令只活在这一次输入里：这台不留副本、不写日志、不进数据库。关掉这一层就得让对方重新挂一枚。'**
  String get fnthinkPairPeerCodeNote;

  /// No description provided for @fnthinkPairPeerLevelNote.
  ///
  /// In zh, this message translates to:
  /// **'这里只列到 {level} 为止：更高那一档要在那台设备上本地确认（锁屏或生物认证），远程把它请求过去只会被整条拒。'**
  String fnthinkPairPeerLevelNote(String level);

  /// No description provided for @fnthinkPairPeerSubmit.
  ///
  /// In zh, this message translates to:
  /// **'发过去'**
  String get fnthinkPairPeerSubmit;

  /// No description provided for @fnthinkPairPeerIncomplete.
  ///
  /// In zh, this message translates to:
  /// **'地址码和口令都填了才发得出去'**
  String get fnthinkPairPeerIncomplete;

  /// No description provided for @fnthinkPairPeerPendingNote.
  ///
  /// In zh, this message translates to:
  /// **'提交后仅在对端新增一条待确认请求：是否同意由对端决定，本机名单中的对应行将在下一轮收取后出现。'**
  String get fnthinkPairPeerPendingNote;

  /// No description provided for @fnthinkPairPeerSubmitted.
  ///
  /// In zh, this message translates to:
  /// **'已发送到服务器，等待对方确认（请求 {id} · 状态 {status}）。这台还没拿到任何许可。'**
  String fnthinkPairPeerSubmitted(String id, String status);

  /// No description provided for @fnthinkPairPeerNotConsented.
  ///
  /// In zh, this message translates to:
  /// **'这台还没同意过「通知内容经服务器中转」，这一发一个字节都没出去 —— 先到上面翻开同意那一格'**
  String get fnthinkPairPeerNotConsented;

  /// No description provided for @fnthinkPairPeerNoSignature.
  ///
  /// In zh, this message translates to:
  /// **'这一发签不出来（本机拿不到那把身份密钥），一个字节都没出去 —— 到上面重置三件套'**
  String get fnthinkPairPeerNoSignature;

  /// No description provided for @fnthinkPairPeerTransportError.
  ///
  /// In zh, this message translates to:
  /// **'服务端未在预期窗口内响应。本条指令可能未送达或响应在回途中丢失。请先核对对端的待确认列表后再重试，单枚配对口令仅一次有效'**
  String get fnthinkPairPeerTransportError;

  /// No description provided for @fnthinkPairPeerUnsigned.
  ///
  /// In zh, this message translates to:
  /// **'服务器没认这枚签名：本机身份还没登记，或那把公钥与登记的那枚已经不是同一把'**
  String get fnthinkPairPeerUnsigned;

  /// No description provided for @fnthinkPairPeerRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'问得太频繁，这一发被挡回 —— 等一会儿再点一次，连点不会更快'**
  String get fnthinkPairPeerRateLimited;

  /// No description provided for @fnthinkPairPeerReplayed.
  ///
  /// In zh, this message translates to:
  /// **'这一发被当成重复提交（nonce 撞了）—— 让对方重新挂一枚口令'**
  String get fnthinkPairPeerReplayed;

  /// No description provided for @fnthinkPairPeerNeedsCalibration.
  ///
  /// In zh, this message translates to:
  /// **'本机时钟与服务器差得太远 —— 先点一次「立即收取」让它校上时，再发这一发'**
  String get fnthinkPairPeerNeedsCalibration;

  /// No description provided for @fnthinkPairPeerFailed.
  ///
  /// In zh, this message translates to:
  /// **'没交上去：{reason}'**
  String fnthinkPairPeerFailed(String reason);

  /// No description provided for @fnthinkPairPeerPrefilled.
  ///
  /// In zh, this message translates to:
  /// **'这两格是刚才那条链接里读出来的，不是你打的 —— 先确认那是你要配的那台'**
  String get fnthinkPairPeerPrefilled;

  /// No description provided for @fnthinkPairPeerScan.
  ///
  /// In zh, this message translates to:
  /// **'打开相机扫码'**
  String get fnthinkPairPeerScan;

  /// No description provided for @fnthinkPairModeManual.
  ///
  /// In zh, this message translates to:
  /// **'手动输入'**
  String get fnthinkPairModeManual;

  /// No description provided for @fnthinkPairModeScan.
  ///
  /// In zh, this message translates to:
  /// **'扫码配对'**
  String get fnthinkPairModeScan;

  /// No description provided for @fnthinkPairShowOwnQr.
  ///
  /// In zh, this message translates to:
  /// **'展示自己二维码'**
  String get fnthinkPairShowOwnQr;

  /// No description provided for @fnthinkPairOwnQrTitle.
  ///
  /// In zh, this message translates to:
  /// **'本机配对二维码'**
  String get fnthinkPairOwnQrTitle;

  /// No description provided for @fnthinkPairPeerScanned.
  ///
  /// In zh, this message translates to:
  /// **'这两格是刚从对端二维码里读出来的，不是你打的 —— 先确认那是你要配的那台'**
  String get fnthinkPairPeerScanned;

  /// No description provided for @fnthinkScanTitle.
  ///
  /// In zh, this message translates to:
  /// **'扫对端的配对二维码'**
  String get fnthinkScanTitle;

  /// No description provided for @fnthinkScanHint.
  ///
  /// In zh, this message translates to:
  /// **'把镜头对准另一台设备上显示的配对二维码'**
  String get fnthinkScanHint;

  /// No description provided for @fnthinkScanRejected.
  ///
  /// In zh, this message translates to:
  /// **'这张码不是本机的配对二维码，或协议版本对不上 —— 留在此页，换一张再扫'**
  String get fnthinkScanRejected;

  /// No description provided for @fnthinkScanUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'相机打不开（没有相机或未授权）—— 请返回上一页手动填写'**
  String get fnthinkScanUnavailable;

  /// No description provided for @fnthinkPairingQrHint.
  ///
  /// In zh, this message translates to:
  /// **'让对端扫这张码：它带着本机地址码与这枚一次性口令；对端提交后仍要由你在这里确认'**
  String get fnthinkPairingQrHint;

  /// No description provided for @fnthinkPairLinkRejected.
  ///
  /// In zh, this message translates to:
  /// **'本机无法使用此链接：该链接不是幻念推送配对链接，或协议版本不匹配。请回到该设备重新生成配对口令后再试'**
  String get fnthinkPairLinkRejected;

  /// No description provided for @fnthinkSendSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送至 {peer}'**
  String fnthinkSendSheetTitle(String peer);

  /// No description provided for @fnthinkSendTitleHint.
  ///
  /// In zh, this message translates to:
  /// **'标题（可留空）'**
  String get fnthinkSendTitleHint;

  /// No description provided for @fnthinkSendBodyHint.
  ///
  /// In zh, this message translates to:
  /// **'正文'**
  String get fnthinkSendBodyHint;

  /// No description provided for @fnthinkSendTierLabel.
  ///
  /// In zh, this message translates to:
  /// **'本次发送内容'**
  String get fnthinkSendTierLabel;

  /// No description provided for @fnthinkSendTierNotice.
  ///
  /// In zh, this message translates to:
  /// **'一条通知'**
  String get fnthinkSendTierNotice;

  /// No description provided for @fnthinkSendTierCommand.
  ///
  /// In zh, this message translates to:
  /// **'一条远程指令'**
  String get fnthinkSendTierCommand;

  /// No description provided for @fnthinkSendTierNote.
  ///
  /// In zh, this message translates to:
  /// **'两档为同一条出站请求的两种载荷；是否执行由对端判定。'**
  String get fnthinkSendTierNote;

  /// No description provided for @fnthinkSendNeedsPeer.
  ///
  /// In zh, this message translates to:
  /// **'尚未选择目标设备'**
  String get fnthinkSendNeedsPeer;

  /// No description provided for @fnthinkSendEnvelopeHelpTitle.
  ///
  /// In zh, this message translates to:
  /// **'标题随正文信封传输'**
  String get fnthinkSendEnvelopeHelpTitle;

  /// No description provided for @fnthinkSendEnvelopeNote.
  ///
  /// In zh, this message translates to:
  /// **'设备通道的标题随正文信封传输：签名数据中没有独立标题字段，仅端点两种形态具备该字段。收件人看到的标题来自这段正文。'**
  String get fnthinkSendEnvelopeNote;

  /// No description provided for @fnthinkSendEmptyBody.
  ///
  /// In zh, this message translates to:
  /// **'正文为空时不发送，对端只会收到空内容'**
  String get fnthinkSendEmptyBody;

  /// No description provided for @fnthinkSendSubmit.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get fnthinkSendSubmit;

  /// No description provided for @fnthinkSendSent.
  ///
  /// In zh, this message translates to:
  /// **'已提交服务端排队（{id}）。送达状态以该设备的回执为准。'**
  String fnthinkSendSent(String id);

  /// No description provided for @fnthinkSendEvicted.
  ///
  /// In zh, this message translates to:
  /// **'另有 {count} 条消息因超出每设备上限被移除。'**
  String fnthinkSendEvicted(int count);

  /// No description provided for @fnthinkSendRejectedUnsigned.
  ///
  /// In zh, this message translates to:
  /// **'签名无法识别：本机身份与服务端记录不一致（可能需要重新配对）'**
  String get fnthinkSendRejectedUnsigned;

  /// No description provided for @fnthinkSendRejectedCapability.
  ///
  /// In zh, this message translates to:
  /// **'对端拒绝了这一步（回执不含更细的拒绝原因）'**
  String get fnthinkSendRejectedCapability;

  /// No description provided for @fnthinkSendReplayed.
  ///
  /// In zh, this message translates to:
  /// **'触发去重窗口：请稍后重新发送，以免重复触发'**
  String get fnthinkSendReplayed;

  /// No description provided for @fnthinkSendNeedsCalibration.
  ///
  /// In zh, this message translates to:
  /// **'时间未校准：请先执行一次「立即收取」，再发送'**
  String get fnthinkSendNeedsCalibration;

  /// No description provided for @fnthinkSendRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'本分钟发送次数过多，请在 {seconds} 秒后重试'**
  String fnthinkSendRateLimited(int seconds);

  /// No description provided for @fnthinkSendTransportError.
  ///
  /// In zh, this message translates to:
  /// **'无法连接服务端，本次消息未发送'**
  String get fnthinkSendTransportError;

  /// No description provided for @fnthinkSendSigningUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'本机签名不可用：请在上方重置凭据三件套，或重新配对'**
  String get fnthinkSendSigningUnavailable;

  /// No description provided for @fnthinkSendPrecondition.
  ///
  /// In zh, this message translates to:
  /// **'本机尚未就绪：{reason}'**
  String fnthinkSendPrecondition(String reason);

  /// No description provided for @fnthinkSendBadInput.
  ///
  /// In zh, this message translates to:
  /// **'正文包含无法发送的字符，本次消息未发送'**
  String get fnthinkSendBadInput;

  /// No description provided for @fnthinkSendUnparseable.
  ///
  /// In zh, this message translates to:
  /// **'服务端已接收但未返回编号，无法追踪本次消息'**
  String get fnthinkSendUnparseable;

  /// No description provided for @fnthinkSendBoundary.
  ///
  /// In zh, this message translates to:
  /// **'「发送一条」走设备签名通道，只能发送至名单中的设备；发送成功不等同于送达，仅当该设备实际显示并返回回执后，方可视为送达。'**
  String get fnthinkSendBoundary;

  /// No description provided for @fnthinkRevokeAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'撤销这台设备的推送许可？'**
  String get fnthinkRevokeAskTitle;

  /// No description provided for @fnthinkRevokeAskMsg.
  ///
  /// In zh, this message translates to:
  /// **'撤销后，{peer} 将无法再向本机推送；已收到的通知保留。此次仅终止该方向，本机授予对端的推送权限不受影响（需在对端自行撤销）。此操作需由服务器收回授权，离线时无法完成。'**
  String fnthinkRevokeAskMsg(String peer);

  /// No description provided for @fnthinkRevoked.
  ///
  /// In zh, this message translates to:
  /// **'已撤销 {peer}：该设备此后无法向本机推送'**
  String fnthinkRevoked(String peer);

  /// No description provided for @fnthinkRevokeAlreadyGone.
  ///
  /// In zh, this message translates to:
  /// **'服务器已不存在 {peer} 的授权（撤销具有幂等性，目标已达成）'**
  String fnthinkRevokeAlreadyGone(String peer);

  /// No description provided for @fnthinkRevokeStoreUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'服务器已撤销，但本机未接入名单删除功能，该行仍保留'**
  String get fnthinkRevokeStoreUnavailable;

  /// No description provided for @fnthinkRevokeRowRemains.
  ///
  /// In zh, this message translates to:
  /// **'服务器已撤销，但本机删除该行失败，该行仍保留'**
  String get fnthinkRevokeRowRemains;

  /// No description provided for @fnthinkRevokeFailed.
  ///
  /// In zh, this message translates to:
  /// **'撤销失败（{reason}）；名单中该行仍保留，反映当前实际状态'**
  String fnthinkRevokeFailed(String reason);

  /// No description provided for @fnthinkEndpointTitle.
  ///
  /// In zh, this message translates to:
  /// **'接入端点（供 NAS / 脚本使用）'**
  String get fnthinkEndpointTitle;

  /// No description provided for @fnthinkEndpointWhy.
  ///
  /// In zh, this message translates to:
  /// **'第三方平台向本机推送通知所用的长期口令。服务端仅保存摘要；下方口令仅在本次显示，离开页面后无法再次查看。'**
  String get fnthinkEndpointWhy;

  /// No description provided for @fnthinkEndpointEntryDesc.
  ///
  /// In zh, this message translates to:
  /// **'供 NAS、脚本、监控等外部服务接入的长期口令。多数用户无需修改此项。'**
  String get fnthinkEndpointEntryDesc;

  /// No description provided for @fnthinkEndpointCap.
  ///
  /// In zh, this message translates to:
  /// **'本机最多可创建 {max} 个端点；达到上限后仅拒绝新建，不会挤占正在使用的端点。'**
  String fnthinkEndpointCap(int max);

  /// No description provided for @fnthinkEndpointCountOf.
  ///
  /// In zh, this message translates to:
  /// **'本机已有 {n} 个端点（上限 {max}）。'**
  String fnthinkEndpointCountOf(int n, int max);

  /// No description provided for @fnthinkEndpointNeverUsed.
  ///
  /// In zh, this message translates to:
  /// **'从未接收'**
  String get fnthinkEndpointNeverUsed;

  /// No description provided for @fnthinkEndpointLastUsed.
  ///
  /// In zh, this message translates to:
  /// **'上次接收于 {ago}'**
  String fnthinkEndpointLastUsed(String ago);

  /// No description provided for @fnthinkEndpointLastUsedUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未报告（对端版本较旧）'**
  String get fnthinkEndpointLastUsedUnknown;

  /// No description provided for @fnthinkEndpointCreate.
  ///
  /// In zh, this message translates to:
  /// **'创建端点'**
  String get fnthinkEndpointCreate;

  /// No description provided for @fnthinkEndpointDefaultName.
  ///
  /// In zh, this message translates to:
  /// **'在 App 内创建'**
  String get fnthinkEndpointDefaultName;

  /// No description provided for @fnthinkEndpointId.
  ///
  /// In zh, this message translates to:
  /// **'端点 ID：{id}'**
  String fnthinkEndpointId(String id);

  /// No description provided for @fnthinkEndpointSecret.
  ///
  /// In zh, this message translates to:
  /// **'口令：{secret}'**
  String fnthinkEndpointSecret(String secret);

  /// No description provided for @fnthinkEndpointOnce.
  ///
  /// In zh, this message translates to:
  /// **'此口令仅显示一次，请立即复制；此后只能重新创建端点（旧口令无法找回）。'**
  String get fnthinkEndpointOnce;

  /// No description provided for @fnthinkEndpointTutorial.
  ///
  /// In zh, this message translates to:
  /// **'调用方式'**
  String get fnthinkEndpointTutorial;

  /// No description provided for @fnthinkEndpointPostWhy.
  ///
  /// In zh, this message translates to:
  /// **'令牌置于请求头而非 URL，不会出现在反代访问日志中。可直接复制完整请求示例'**
  String get fnthinkEndpointPostWhy;

  /// No description provided for @fnthinkEndpointGetWarning.
  ///
  /// In zh, this message translates to:
  /// **'GET 形态仅用于展示结构：口令位于 URL 路径段，会进入反向代理访问日志。在本站日志脱敏配置完成前，此方式不提供可整行复制的真实口令；如需立即使用，请采用上方的 POST 方式。'**
  String get fnthinkEndpointGetWarning;

  /// No description provided for @fnthinkEndpointCopyPushUrl.
  ///
  /// In zh, this message translates to:
  /// **'复制推送地址'**
  String get fnthinkEndpointCopyPushUrl;

  /// No description provided for @fnthinkEndpointPushUrlWhy.
  ///
  /// In zh, this message translates to:
  /// **'仅需粘贴到其他软件的单个 Webhook 输入框时，此方式将口令放在 URL 最后一段，直接 POST 即可，无需请求头。⚠ 口令进入 URL 后会进入反向代理访问日志；在本站日志脱敏配置完成前，能够发送请求头的客户端应优先使用上方的 Bearer 方式。'**
  String get fnthinkEndpointPushUrlWhy;

  /// No description provided for @fnthinkEndpointFieldAlias.
  ///
  /// In zh, this message translates to:
  /// **'不同平台的字段名存在差异，取第一个非空值：标题依次尝试 {title}；正文依次尝试 {body}。携带 type／level／item 等字段不影响投递，一律按普通通知处理（令牌仅限投递通知，携带 action／setting 的动作请求将被明确拒绝）。投递目标不可由请求指定 —— 仅限本机接收'**
  String fnthinkEndpointFieldAlias(String title, String body);

  /// No description provided for @fnthinkEndpointCopyId.
  ///
  /// In zh, this message translates to:
  /// **'复制端点 ID'**
  String get fnthinkEndpointCopyId;

  /// No description provided for @fnthinkEndpointCopySecret.
  ///
  /// In zh, this message translates to:
  /// **'复制口令'**
  String get fnthinkEndpointCopySecret;

  /// No description provided for @fnthinkEndpointCopyCommand.
  ///
  /// In zh, this message translates to:
  /// **'一键复制这条命令'**
  String get fnthinkEndpointCopyCommand;

  /// No description provided for @fnthinkEndpointCopyHint.
  ///
  /// In zh, this message translates to:
  /// **'「一键复制」仅在创建（或轮换）后的一段时间内可用：口令只保存在当前页面内存中，离开后返回将无法再填入；如需再次复制，只能轮换口令。'**
  String get fnthinkEndpointCopyHint;

  /// No description provided for @fnthinkEndpointFailed.
  ///
  /// In zh, this message translates to:
  /// **'端点创建失败（{reason}）；服务端未返回口令，因此不存在「已创建但无法复制」的状态。'**
  String fnthinkEndpointFailed(String reason);

  /// No description provided for @fnthinkEndpointListPending.
  ///
  /// In zh, this message translates to:
  /// **'尚未查询本机端点数量。「没有」与「尚未查询」含义不同，因此此处不列出任何内容，也不表示没有端点。'**
  String get fnthinkEndpointListPending;

  /// No description provided for @fnthinkEndpointListRead.
  ///
  /// In zh, this message translates to:
  /// **'查询本机已创建的端点'**
  String get fnthinkEndpointListRead;

  /// No description provided for @fnthinkEndpointRowNamed.
  ///
  /// In zh, this message translates to:
  /// **'「{name}」· {id}'**
  String fnthinkEndpointRowNamed(String name, String id);

  /// No description provided for @fnthinkEndpointRowUnnamed.
  ///
  /// In zh, this message translates to:
  /// **'未命名 · {id}'**
  String fnthinkEndpointRowUnnamed(String id);

  /// No description provided for @fnthinkEndpointUsable.
  ///
  /// In zh, this message translates to:
  /// **'正在接收'**
  String get fnthinkEndpointUsable;

  /// No description provided for @fnthinkEndpointNotUsable.
  ///
  /// In zh, this message translates to:
  /// **'已停止接收（服务端记录状态为「{status}」）'**
  String fnthinkEndpointNotUsable(String status);

  /// No description provided for @fnthinkEndpointNone.
  ///
  /// In zh, this message translates to:
  /// **'查询完成：本机名下没有接入端点。如需使用，请点击上方按钮创建。'**
  String get fnthinkEndpointNone;

  /// No description provided for @fnthinkEndpointListFailed.
  ///
  /// In zh, this message translates to:
  /// **'本次查询失败（{reason}）；「查询失败」不等于「没有」，因此此处仍不列出任何内容，也不表示没有端点。'**
  String fnthinkEndpointListFailed(String reason);

  /// No description provided for @fnthinkEndpointListCount.
  ///
  /// In zh, this message translates to:
  /// **'本机现有 {n} 个端点'**
  String fnthinkEndpointListCount(int n);

  /// No description provided for @fnthinkEndpointRevoke.
  ///
  /// In zh, this message translates to:
  /// **'关闭此端点'**
  String get fnthinkEndpointRevoke;

  /// No description provided for @fnthinkEndpointRevokeAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭此端点？'**
  String get fnthinkEndpointRevokeAskTitle;

  /// No description provided for @fnthinkEndpointRevokeAskMsg.
  ///
  /// In zh, this message translates to:
  /// **'关闭「{id}」后，持有该口令的调用方将立即被拒绝。口令无法找回：服务端仅保存摘要，如需继续使用须重新创建。'**
  String fnthinkEndpointRevokeAskMsg(String id);

  /// No description provided for @fnthinkEndpointRevoked.
  ///
  /// In zh, this message translates to:
  /// **'已关闭「{id}」：该端点不再接收。记录仍保留，列表中可看到其已停止。'**
  String fnthinkEndpointRevoked(String id);

  /// No description provided for @fnthinkEndpointRevokeAlreadyGone.
  ///
  /// In zh, this message translates to:
  /// **'「{id}」此前已停止接收；本次操作已达到目标，并非失败。'**
  String fnthinkEndpointRevokeAlreadyGone(String id);

  /// No description provided for @fnthinkEndpointRevokeFailed.
  ///
  /// In zh, this message translates to:
  /// **'此端点未能关闭（{reason}）；它仍在接收，列表显示服务端记录。'**
  String fnthinkEndpointRevokeFailed(String reason);

  /// No description provided for @fnthinkEndpointRotate.
  ///
  /// In zh, this message translates to:
  /// **'轮换口令'**
  String get fnthinkEndpointRotate;

  /// No description provided for @fnthinkEndpointRotateAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'轮换此端点的口令？'**
  String get fnthinkEndpointRotateAskTitle;

  /// No description provided for @fnthinkEndpointRotateAskMsg.
  ///
  /// In zh, this message translates to:
  /// **'轮换后将生成一个新口令，仅显示一次。旧口令可使用至宽限期结束（下方会显示具体时间），此后持有旧口令的调用方将被拒绝。'**
  String get fnthinkEndpointRotateAskMsg;

  /// No description provided for @fnthinkEndpointRotated.
  ///
  /// In zh, this message translates to:
  /// **'已轮换「{id}」的口令；新口令仅在上方显示一次。'**
  String fnthinkEndpointRotated(String id);

  /// No description provided for @fnthinkEndpointRotateGrace.
  ///
  /// In zh, this message translates to:
  /// **'旧口令可使用至 {until}。'**
  String fnthinkEndpointRotateGrace(String until);

  /// No description provided for @fnthinkEndpointRotateNotRotated.
  ///
  /// In zh, this message translates to:
  /// **'「{id}」已停止接收，因此未轮换口令；轮换不会恢复该端点，如需继续使用请重新创建。'**
  String fnthinkEndpointRotateNotRotated(String id);

  /// No description provided for @fnthinkEndpointRotateFailed.
  ///
  /// In zh, this message translates to:
  /// **'口令轮换失败（{reason}）'**
  String fnthinkEndpointRotateFailed(String reason);

  /// No description provided for @fnthinkPresenceLive.
  ///
  /// In zh, this message translates to:
  /// **'后台常驻收取中（长轮询，有消息时立即返回）'**
  String get fnthinkPresenceLive;

  /// No description provided for @fnthinkPresenceLiveNoLock.
  ///
  /// In zh, this message translates to:
  /// **'后台常驻收取中（长轮询，但系统未授予唤醒锁）'**
  String get fnthinkPresenceLiveNoLock;

  /// No description provided for @fnthinkPresenceNext.
  ///
  /// In zh, this message translates to:
  /// **'下次自动唤醒：{time}（每 {seconds} 秒）'**
  String fnthinkPresenceNext(String time, int seconds);

  /// No description provided for @fnthinkPresenceStreamHealthy.
  ///
  /// In zh, this message translates to:
  /// **'实时唤醒已连接 · 兜底间隔 {seconds} 秒'**
  String fnthinkPresenceStreamHealthy(int seconds);

  /// No description provided for @fnthinkPresenceNextNoCadence.
  ///
  /// In zh, this message translates to:
  /// **'下次自动唤醒：{time}（间隔未知）'**
  String fnthinkPresenceNextNoCadence(String time);

  /// No description provided for @fnthinkPresenceBackoff.
  ///
  /// In zh, this message translates to:
  /// **'限流退避中：约 {minutes} 分 {seconds} 秒后自动重试（本次为一次性退避，非常规间隔）'**
  String fnthinkPresenceBackoff(int minutes, int seconds);

  /// No description provided for @fnthinkPresenceAsleep.
  ///
  /// In zh, this message translates to:
  /// **'当前未自动运行（开关已关闭，或尚未同意中转）'**
  String get fnthinkPresenceAsleep;

  /// No description provided for @fnthinkPresenceDead.
  ///
  /// In zh, this message translates to:
  /// **'自动恢复链已中断：本机不再自动唤醒（开关与同意均仍开启）'**
  String get fnthinkPresenceDead;

  /// No description provided for @fnthinkPresencePendingFirstRound.
  ///
  /// In zh, this message translates to:
  /// **'尚未安排首轮收取（刚启动，首轮完成后将自动安排后续轮次）'**
  String get fnthinkPresencePendingFirstRound;

  /// No description provided for @fnthinkPresenceRecover.
  ///
  /// In zh, this message translates to:
  /// **'立即恢复'**
  String get fnthinkPresenceRecover;

  /// No description provided for @fnthinkLastRoundAt.
  ///
  /// In zh, this message translates to:
  /// **'上次成功收取：{time}'**
  String fnthinkLastRoundAt(Object time);

  /// No description provided for @fnthinkLastRoundNever.
  ///
  /// In zh, this message translates to:
  /// **'上次成功收取：暂无记录'**
  String get fnthinkLastRoundNever;

  /// No description provided for @fnthinkPersistFailedWarning.
  ///
  /// In zh, this message translates to:
  /// **'上一轮有 {count} 条幻念消息未能写入本地收件表，可能已丢失；请检查存储空间后重试'**
  String fnthinkPersistFailedWarning(int count);

  /// No description provided for @fnthinkPersistQueuedWarning.
  ///
  /// In zh, this message translates to:
  /// **'本机仍有 {count} 条幻念消息尚未写入收件表，每轮收取开始前将再次尝试写入'**
  String fnthinkPersistQueuedWarning(int count);

  /// No description provided for @fnthinkPersistAbandonedWarning.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 条幻念消息已停止重试（存放超过 24 小时或已尝试 20 次），不会再自动写入收件表'**
  String fnthinkPersistAbandonedWarning(int count);

  /// No description provided for @fnthinkPersistAbandonedClear.
  ///
  /// In zh, this message translates to:
  /// **'清除此计数'**
  String get fnthinkPersistAbandonedClear;

  /// No description provided for @fnthinkWorkChain.
  ///
  /// In zh, this message translates to:
  /// **'后台任务：收取 {presenceWork} · 转发 {fanoutWork} · 待发 {queue} 条'**
  String fnthinkWorkChain(Object fanoutWork, Object presenceWork, Object queue);

  /// No description provided for @fnthinkDiagAlarmAt.
  ///
  /// In zh, this message translates to:
  /// **'上次闹钟触发：{time}'**
  String fnthinkDiagAlarmAt(String time);

  /// No description provided for @fnthinkDiagAlarmNever.
  ///
  /// In zh, this message translates to:
  /// **'上次闹钟触发：暂无记录'**
  String get fnthinkDiagAlarmNever;

  /// No description provided for @fnthinkDiagWorkerAt.
  ///
  /// In zh, this message translates to:
  /// **'上次后台轮次：{result} · {time}'**
  String fnthinkDiagWorkerAt(String result, String time);

  /// No description provided for @fnthinkDiagWorkerNever.
  ///
  /// In zh, this message translates to:
  /// **'上次后台轮次：暂无记录'**
  String get fnthinkDiagWorkerNever;

  /// No description provided for @fnthinkDiagPollAt.
  ///
  /// In zh, this message translates to:
  /// **'上次 poll：{time} · {status}'**
  String fnthinkDiagPollAt(String time, String status);

  /// No description provided for @fnthinkDiagPollNever.
  ///
  /// In zh, this message translates to:
  /// **'上次 poll：暂无记录'**
  String get fnthinkDiagPollNever;

  /// No description provided for @fnthinkDiagStreamAt.
  ///
  /// In zh, this message translates to:
  /// **'上次 SSE 字节：{time}'**
  String fnthinkDiagStreamAt(String time);

  /// No description provided for @fnthinkDiagStreamNever.
  ///
  /// In zh, this message translates to:
  /// **'上次 SSE 字节：暂无记录'**
  String get fnthinkDiagStreamNever;

  /// No description provided for @fnthinkDiagSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统：Doze {doze} · 电池优化已忽略 {battery} · 省电 {powerSave} · 精确闹钟 {exact}'**
  String fnthinkDiagSystem(
    String doze,
    String battery,
    String powerSave,
    String exact,
  );

  /// No description provided for @fnthinkDiagYes.
  ///
  /// In zh, this message translates to:
  /// **'是'**
  String get fnthinkDiagYes;

  /// No description provided for @fnthinkDiagNo.
  ///
  /// In zh, this message translates to:
  /// **'否'**
  String get fnthinkDiagNo;

  /// No description provided for @fnthinkScreenKeepalive.
  ///
  /// In zh, this message translates to:
  /// **'锁屏持续接收（耗电增加）'**
  String get fnthinkScreenKeepalive;

  /// No description provided for @fnthinkScreenKeepaliveDesc.
  ///
  /// In zh, this message translates to:
  /// **'锁屏后仍保持 CPU 唤醒，可更及时收取消息；耗电会明显增加。'**
  String get fnthinkScreenKeepaliveDesc;

  /// No description provided for @fnthinkBypassWakeTitle.
  ///
  /// In zh, this message translates to:
  /// **'旁路唤醒（通知门铃）'**
  String get fnthinkBypassWakeTitle;

  /// No description provided for @fnthinkBypassWakeEntryAction.
  ///
  /// In zh, this message translates to:
  /// **'旁路唤醒设置'**
  String get fnthinkBypassWakeEntryAction;

  /// No description provided for @fnthinkBypassWakeDesc.
  ///
  /// In zh, this message translates to:
  /// **'选一个能稳定收到消息的应用当「门铃」：它来了符合条件的新通知，只叫醒幻念去服务器取真消息，不转发、不记历史；命中通知会被静默消掉。建议用专用机器人 / 专用主题并填固定关键词。'**
  String get fnthinkBypassWakeDesc;

  /// No description provided for @fnthinkBypassWakeAppTitle.
  ///
  /// In zh, this message translates to:
  /// **'门铃应用'**
  String get fnthinkBypassWakeAppTitle;

  /// No description provided for @fnthinkBypassWakeAppUnset.
  ///
  /// In zh, this message translates to:
  /// **'未选择'**
  String get fnthinkBypassWakeAppUnset;

  /// No description provided for @fnthinkBypassWakePickApp.
  ///
  /// In zh, this message translates to:
  /// **'选择应用'**
  String get fnthinkBypassWakePickApp;

  /// No description provided for @fnthinkBypassWakeAppGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'门铃应用类型与举例'**
  String get fnthinkBypassWakeAppGuideTitle;

  /// No description provided for @fnthinkBypassWakeAppGuideDesc.
  ///
  /// In zh, this message translates to:
  /// **'应选择能稳定弹出通知、且不会被系统折叠或静音的应用。常见可选类型如下：'**
  String get fnthinkBypassWakeAppGuideDesc;

  /// No description provided for @fnthinkBypassWakeAppTypeMessaging.
  ///
  /// In zh, this message translates to:
  /// **'即时通讯 / 群机器人：企业微信、钉钉、飞书、Telegram；建议使用专用群或专用机器人。'**
  String get fnthinkBypassWakeAppTypeMessaging;

  /// No description provided for @fnthinkBypassWakeAppTypeMail.
  ///
  /// In zh, this message translates to:
  /// **'邮箱：QQ 邮箱、网易邮箱大师、Gmail；新邮件通知稳定，适合配合转发规则使用。'**
  String get fnthinkBypassWakeAppTypeMail;

  /// No description provided for @fnthinkBypassWakeAppTypePush.
  ///
  /// In zh, this message translates to:
  /// **'专用推送工具：Bark、ntfy；仅接收门铃消息，干扰最少。'**
  String get fnthinkBypassWakeAppTypePush;

  /// No description provided for @fnthinkBypassWakeAppTypeAvoid.
  ///
  /// In zh, this message translates to:
  /// **'不建议选择：私人聊天、系统短信或电话、会把多条消息合并成一条通知的应用，容易漏弹通知或无法命中关键词。'**
  String get fnthinkBypassWakeAppTypeAvoid;

  /// No description provided for @fnthinkBypassWakeAppTypeCaveat.
  ///
  /// In zh, this message translates to:
  /// **'部分聊天应用不会把消息正文放入标准通知字段。若关键词始终无法命中，可将关键词留空（按包名唤醒），或改用邮件、群机器人通知。'**
  String get fnthinkBypassWakeAppTypeCaveat;

  /// No description provided for @fnthinkBypassWakeKeywordTitle.
  ///
  /// In zh, this message translates to:
  /// **'门铃关键词（可选）'**
  String get fnthinkBypassWakeKeywordTitle;

  /// No description provided for @fnthinkBypassWakeKeywordDesc.
  ///
  /// In zh, this message translates to:
  /// **'只有标题或正文含这个词的通知才叫醒；留空 = 该应用任意通知都算门铃'**
  String get fnthinkBypassWakeKeywordDesc;

  /// No description provided for @fnthinkBypassWakeReceiveOff.
  ///
  /// In zh, this message translates to:
  /// **'幻念接收总开关关着，门铃不会触发叫醒。'**
  String get fnthinkBypassWakeReceiveOff;

  /// No description provided for @fnthinkBypassWakePrivacy.
  ///
  /// In zh, this message translates to:
  /// **'只比较包名与关键词，不保存通知内容；门铃消息经门铃 App 及其服务器（不含幻念内容）。'**
  String get fnthinkBypassWakePrivacy;

  /// No description provided for @fnthinkBypassWakeStatusUnconfigured.
  ///
  /// In zh, this message translates to:
  /// **'门铃状态：未配置（打开开关并选择门铃应用后开始记录）'**
  String get fnthinkBypassWakeStatusUnconfigured;

  /// No description provided for @fnthinkBypassWakeStatusUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'门铃状态：这一版读不到叫醒记录'**
  String get fnthinkBypassWakeStatusUnavailable;

  /// No description provided for @fnthinkBypassWakeStatusNever.
  ///
  /// In zh, this message translates to:
  /// **'最近一次门铃叫醒：还没有记录'**
  String get fnthinkBypassWakeStatusNever;

  /// No description provided for @fnthinkBypassWakeStatusAt.
  ///
  /// In zh, this message translates to:
  /// **'最近一次门铃叫醒：{time} · {result}'**
  String fnthinkBypassWakeStatusAt(String time, String result);

  /// No description provided for @fnthinkBypassWakeResultEnqueued.
  ///
  /// In zh, this message translates to:
  /// **'已排入叫醒'**
  String get fnthinkBypassWakeResultEnqueued;

  /// No description provided for @fnthinkBypassWakeResultThrottled.
  ///
  /// In zh, this message translates to:
  /// **'5 秒内重复，已节流跳过'**
  String get fnthinkBypassWakeResultThrottled;

  /// No description provided for @fnthinkBypassWakeResultReceiveOff.
  ///
  /// In zh, this message translates to:
  /// **'幻念接收总开关关着'**
  String get fnthinkBypassWakeResultReceiveOff;

  /// No description provided for @fnthinkBypassWakeResultFailed.
  ///
  /// In zh, this message translates to:
  /// **'排队失败'**
  String get fnthinkBypassWakeResultFailed;

  /// No description provided for @fnthinkDiagScreenLock.
  ///
  /// In zh, this message translates to:
  /// **'锁屏持续接收：开关 {enabled} · 唤醒锁 {held}'**
  String fnthinkDiagScreenLock(String enabled, String held);

  /// No description provided for @fnthinkExactAlarmMissing.
  ///
  /// In zh, this message translates to:
  /// **'精确闹钟未授权：后台收取可能延迟。'**
  String get fnthinkExactAlarmMissing;

  /// No description provided for @fnthinkBatteryOptMissing.
  ///
  /// In zh, this message translates to:
  /// **'未忽略电池优化：系统可能限制后台收取。'**
  String get fnthinkBatteryOptMissing;

  /// No description provided for @fnthinkGrantNow.
  ///
  /// In zh, this message translates to:
  /// **'前往授权'**
  String get fnthinkGrantNow;

  /// No description provided for @fnthinkInboxSelfCheckTitle.
  ///
  /// In zh, this message translates to:
  /// **'通知渠道自检'**
  String get fnthinkInboxSelfCheckTitle;

  /// No description provided for @fnthinkInboxSelfCheckOk.
  ///
  /// In zh, this message translates to:
  /// **'收件渠道配置正常'**
  String get fnthinkInboxSelfCheckOk;

  /// No description provided for @fnthinkInboxIssueNotificationsOff.
  ///
  /// In zh, this message translates to:
  /// **'系统通知权限已关闭'**
  String get fnthinkInboxIssueNotificationsOff;

  /// No description provided for @fnthinkInboxIssueChannelMissing.
  ///
  /// In zh, this message translates to:
  /// **'收件渠道尚未创建（首次收件时将自动创建）'**
  String get fnthinkInboxIssueChannelMissing;

  /// No description provided for @fnthinkInboxIssueNotHigh.
  ///
  /// In zh, this message translates to:
  /// **'渠道已被系统降级（不再显示横幅）'**
  String get fnthinkInboxIssueNotHigh;

  /// No description provided for @fnthinkInboxIssueNoSound.
  ///
  /// In zh, this message translates to:
  /// **'渠道未设置声音'**
  String get fnthinkInboxIssueNoSound;

  /// No description provided for @fnthinkInboxIssueNoVibration.
  ///
  /// In zh, this message translates to:
  /// **'渠道未开启振动'**
  String get fnthinkInboxIssueNoVibration;

  /// No description provided for @fnthinkInboxIssueLockscreen.
  ///
  /// In zh, this message translates to:
  /// **'锁屏时不显示'**
  String get fnthinkInboxIssueLockscreen;

  /// No description provided for @fnthinkInboxSelfCheckSettings.
  ///
  /// In zh, this message translates to:
  /// **'系统设置'**
  String get fnthinkInboxSelfCheckSettings;

  /// No description provided for @fnthinkInboxSelfCheckRebuild.
  ///
  /// In zh, this message translates to:
  /// **'重建渠道'**
  String get fnthinkInboxSelfCheckRebuild;

  /// No description provided for @fnthinkInboxSelfCheckTest.
  ///
  /// In zh, this message translates to:
  /// **'发送测试通知'**
  String get fnthinkInboxSelfCheckTest;

  /// No description provided for @fnthinkInboxSelfCheckRefresh.
  ///
  /// In zh, this message translates to:
  /// **'重新自检'**
  String get fnthinkInboxSelfCheckRefresh;

  /// No description provided for @fnthinkInboxSelfCheckRebuilt.
  ///
  /// In zh, this message translates to:
  /// **'已切换至新的高优先级渠道：{id}'**
  String fnthinkInboxSelfCheckRebuilt(Object id);

  /// No description provided for @fnthinkInboxSelfCheckTestSent.
  ///
  /// In zh, this message translates to:
  /// **'测试通知已发出，请查看锁屏以确认响铃与振动'**
  String get fnthinkInboxSelfCheckTestSent;

  /// No description provided for @fnthinkInboxSelfCheckTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'测试通知未能发出（请先检查系统通知权限）'**
  String get fnthinkInboxSelfCheckTestFailed;

  /// No description provided for @fnthinkRegisterRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'注册被限流，还要等 {minutes} 分 {seconds} 秒，到点自动重试'**
  String fnthinkRegisterRateLimited(int minutes, int seconds);

  /// No description provided for @fnthinkRegisterDayQuota.
  ///
  /// In zh, this message translates to:
  /// **'今日注册额度已用完，明日恢复；这台会自动重试（不用你手动点）'**
  String get fnthinkRegisterDayQuota;

  /// No description provided for @fnthinkReply.
  ///
  /// In zh, this message translates to:
  /// **'回复'**
  String get fnthinkReply;

  /// No description provided for @fnthinkResend.
  ///
  /// In zh, this message translates to:
  /// **'重发'**
  String get fnthinkResend;

  /// No description provided for @fnthinkReplySource.
  ///
  /// In zh, this message translates to:
  /// **'回复源通知'**
  String get fnthinkReplySource;

  /// No description provided for @fnthinkReplySourceHint.
  ///
  /// In zh, this message translates to:
  /// **'这段文字会作为一条 L3 指令发回 {peer}，由它的通知栏填进那条通知的快捷回复框。通知已被划掉、或它本来就没有回复框时，对面会回一句失败。'**
  String fnthinkReplySourceHint(String peer);

  /// No description provided for @fnthinkReplySourceText.
  ///
  /// In zh, this message translates to:
  /// **'回复内容'**
  String get fnthinkReplySourceText;

  /// No description provided for @fnthinkReplySourceNeedsText.
  ///
  /// In zh, this message translates to:
  /// **'请先写回复内容'**
  String get fnthinkReplySourceNeedsText;

  /// No description provided for @fnthinkReplyTitle.
  ///
  /// In zh, this message translates to:
  /// **'回复：{title}'**
  String fnthinkReplyTitle(String title);

  /// No description provided for @fnthinkDirSent.
  ///
  /// In zh, this message translates to:
  /// **'发出（幻念）'**
  String get fnthinkDirSent;

  /// No description provided for @fnthinkSentEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有发过。这一档只记本机发出去的（对方收到与否要看回执）'**
  String get fnthinkSentEmpty;

  /// No description provided for @fnthinkSender.
  ///
  /// In zh, this message translates to:
  /// **'发送人'**
  String get fnthinkSender;

  /// No description provided for @fnthinkSentAt.
  ///
  /// In zh, this message translates to:
  /// **'发送时间'**
  String get fnthinkSentAt;

  /// No description provided for @fnthinkPeerAckedAt.
  ///
  /// In zh, this message translates to:
  /// **'对端接收时间'**
  String get fnthinkPeerAckedAt;

  /// No description provided for @fnthinkReceivedAt.
  ///
  /// In zh, this message translates to:
  /// **'接收时间'**
  String get fnthinkReceivedAt;

  /// No description provided for @fnthinkRecipient.
  ///
  /// In zh, this message translates to:
  /// **'收件人'**
  String get fnthinkRecipient;

  /// No description provided for @l3SettingsSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'对端可以请求的系统设置'**
  String get l3SettingsSectionTitle;

  /// No description provided for @l3SettingsSectionDesc.
  ///
  /// In zh, this message translates to:
  /// **'本档中的每一项均需在本机手动确认。未授予的项目仍会显示，仅置灰并说明缺失原因。'**
  String get l3SettingsSectionDesc;

  /// No description provided for @l3StateMissing.
  ///
  /// In zh, this message translates to:
  /// **'尚未为本机授权'**
  String get l3StateMissing;

  /// No description provided for @l3StateUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取本机状态'**
  String get l3StateUnreadable;

  /// No description provided for @l3StateUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'本机不支持此项'**
  String get l3StateUnsupported;

  /// No description provided for @l3ItemAutostart.
  ///
  /// In zh, this message translates to:
  /// **'自启动（按厂商）'**
  String get l3ItemAutostart;

  /// No description provided for @l3ItemMonitoring.
  ///
  /// In zh, this message translates to:
  /// **'通知转发监听'**
  String get l3ItemMonitoring;

  /// No description provided for @l3ItemCollectInbox.
  ///
  /// In zh, this message translates to:
  /// **'幻念收件开关'**
  String get l3ItemCollectInbox;

  /// No description provided for @l3ItemNotificationReply.
  ///
  /// In zh, this message translates to:
  /// **'回复通知'**
  String get l3ItemNotificationReply;

  /// No description provided for @l3NoteAutostart.
  ///
  /// In zh, this message translates to:
  /// **'系统仅提供各厂商入口，不提供统一读数'**
  String get l3NoteAutostart;

  /// No description provided for @l3NoteLivesInFnthinkPage.
  ///
  /// In zh, this message translates to:
  /// **'此开关位于「幻念推送」页'**
  String get l3NoteLivesInFnthinkPage;

  /// No description provided for @updateBlockIntegrityFailed.
  ///
  /// In zh, this message translates to:
  /// **'更新包校验未通过，已阻止安装'**
  String get updateBlockIntegrityFailed;

  /// No description provided for @updateBlockChecksumMismatch.
  ///
  /// In zh, this message translates to:
  /// **'更新包完整性校验未通过（校验和不匹配），已阻止安装'**
  String get updateBlockChecksumMismatch;

  /// No description provided for @updateBlockUnverifiable.
  ///
  /// In zh, this message translates to:
  /// **'无法完成安全性校验，已阻止安装'**
  String get updateBlockUnverifiable;

  /// No description provided for @updateFailAllUrls.
  ///
  /// In zh, this message translates to:
  /// **'所有下载地址均下载失败'**
  String get updateFailAllUrls;

  /// No description provided for @updateFailDownloaderStart.
  ///
  /// In zh, this message translates to:
  /// **'无法启动系统下载器'**
  String get updateFailDownloaderStart;

  /// No description provided for @updateFailProgressQuery.
  ///
  /// In zh, this message translates to:
  /// **'获取下载进度失败'**
  String get updateFailProgressQuery;

  /// 系统下载器失败那一句；{detail} 是原生给的 reasonText（带括号或空串）
  ///
  /// In zh, this message translates to:
  /// **'系统下载器下载失败{detail}'**
  String updateFailDownloader(String detail);

  /// 按 HTTP 状态码报失败；{code} 是状态码
  ///
  /// In zh, this message translates to:
  /// **'下载失败：HTTP {code}'**
  String updateFailHttpStatus(int code);

  /// No description provided for @updateSizeUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知'**
  String get updateSizeUnknown;

  /// No description provided for @updateNotificationTitle.
  ///
  /// In zh, this message translates to:
  /// **'通知推送助手更新'**
  String get updateNotificationTitle;

  /// No description provided for @updateServerTitle.
  ///
  /// In zh, this message translates to:
  /// **'更新服务器'**
  String get updateServerTitle;

  /// No description provided for @updateServerEntryDesc.
  ///
  /// In zh, this message translates to:
  /// **'选择检查更新所使用的服务器（中国或全球）'**
  String get updateServerEntryDesc;

  /// No description provided for @updateServerShort.
  ///
  /// In zh, this message translates to:
  /// **'检查更新与下载安装包所使用的服务器由本页决定，不影响幻念推送的服务地址。'**
  String get updateServerShort;

  /// No description provided for @updateServerHelpTitle.
  ///
  /// In zh, this message translates to:
  /// **'两种模式的含义与选择方式'**
  String get updateServerHelpTitle;

  /// No description provided for @updateServerHelpBody.
  ///
  /// In zh, this message translates to:
  /// **'软件在两台服务器上发布更新：中国服务器为 notice.fnthink.com，全球服务器为 notice.fnthink.top；除域名后缀与 CDN 主机名外，两台的链接逐字一致。首次进入时按网络实测时延选择一台；此后每次打开本页都会分别探测两台。也可切换为手动模式固定某一台，固定后不会自动更改。「自动」表示跟随最近一次实测结果：若不打开本页，仍沿用上次测得的那一台。安装包的实际下载地址由所选服务器自行下发；两台的版本信息分别维护，可能短暂不一致。此时本页会分别列出两台报告的最新版本，供用户判断应切换至哪一台。'**
  String get updateServerHelpBody;

  /// No description provided for @updateServerModeSection.
  ///
  /// In zh, this message translates to:
  /// **'选择方式'**
  String get updateServerModeSection;

  /// No description provided for @updateServerModeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动（按实测时延选择）'**
  String get updateServerModeAuto;

  /// No description provided for @updateServerModeManual.
  ///
  /// In zh, this message translates to:
  /// **'手动（固定一台）'**
  String get updateServerModeManual;

  /// No description provided for @updateServerListSection.
  ///
  /// In zh, this message translates to:
  /// **'两台服务器'**
  String get updateServerListSection;

  /// No description provided for @updateRegionMainland.
  ///
  /// In zh, this message translates to:
  /// **'中国'**
  String get updateRegionMainland;

  /// No description provided for @updateRegionInternational.
  ///
  /// In zh, this message translates to:
  /// **'全球'**
  String get updateRegionInternational;

  /// No description provided for @updateServerInUse.
  ///
  /// In zh, this message translates to:
  /// **'当前用这一台'**
  String get updateServerInUse;

  /// No description provided for @updateServerProbeNow.
  ///
  /// In zh, this message translates to:
  /// **'立即探测'**
  String get updateServerProbeNow;

  /// No description provided for @updateServerProbing.
  ///
  /// In zh, this message translates to:
  /// **'正在探测…'**
  String get updateServerProbing;

  /// No description provided for @updateServerAutoUnprobed.
  ///
  /// In zh, this message translates to:
  /// **'自动模式尚无实测结果：当前使用默认服务器。'**
  String get updateServerAutoUnprobed;

  /// No description provided for @updateServerBothDown.
  ///
  /// In zh, this message translates to:
  /// **'两台服务器均探测失败：暂时使用默认服务器，可稍后重新探测，或手动指定一台。'**
  String get updateServerBothDown;

  /// No description provided for @updateServerUnprobed.
  ///
  /// In zh, this message translates to:
  /// **'尚未探测'**
  String get updateServerUnprobed;

  /// No description provided for @updateServerNoAnswer.
  ///
  /// In zh, this message translates to:
  /// **'无响应（网络或域名解析失败）'**
  String get updateServerNoAnswer;

  /// No description provided for @updateServerHttpStatus.
  ///
  /// In zh, this message translates to:
  /// **'该服务器返回 HTTP {code}'**
  String updateServerHttpStatus(int code);

  /// No description provided for @updateServerLatestLine.
  ///
  /// In zh, this message translates to:
  /// **'该服务器报告的最新版本：{version}+{build}'**
  String updateServerLatestLine(String version, String build);

  /// No description provided for @updateServerCdnLine.
  ///
  /// In zh, this message translates to:
  /// **'安装包下载地址：{host}'**
  String updateServerCdnLine(String host);

  /// No description provided for @updateServerCdnMismatch.
  ///
  /// In zh, this message translates to:
  /// **'注意：安装包实际来自 {actual}，与本档约定的 {expected} 不一致'**
  String updateServerCdnMismatch(Object actual, Object expected);

  /// No description provided for @updateServerAnswerEmpty.
  ///
  /// In zh, this message translates to:
  /// **'连接成功，但该服务器未返回版本信息'**
  String get updateServerAnswerEmpty;

  /// No description provided for @remoteExecSection.
  ///
  /// In zh, this message translates to:
  /// **'远程执行'**
  String get remoteExecSection;

  /// No description provided for @remoteExecWhyTitle.
  ///
  /// In zh, this message translates to:
  /// **'远程执行的安全边界由什么决定'**
  String get remoteExecWhyTitle;

  /// No description provided for @remoteExecShort.
  ///
  /// In zh, this message translates to:
  /// **'他方可让本机执行操作；默认关闭，升级不会自动开启。'**
  String get remoteExecShort;

  /// No description provided for @remoteExecWhy.
  ///
  /// In zh, this message translates to:
  /// **'他方可让本机执行操作。安全边界由两项决定：指令来自哪条渠道，以及是否携带凭据。开关默认关闭，升级不会替用户作出该决定。'**
  String get remoteExecWhy;

  /// No description provided for @remoteExecEnabledOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get remoteExecEnabledOn;

  /// No description provided for @remoteExecEnabledOff.
  ///
  /// In zh, this message translates to:
  /// **'已关闭'**
  String get remoteExecEnabledOff;

  /// No description provided for @remoteExecNeedsCredential.
  ///
  /// In zh, this message translates to:
  /// **'已开启但未设置任何凭据，高风险（L3）指令将无法进入。'**
  String get remoteExecNeedsCredential;

  /// No description provided for @remoteExecLocalTriggerSection.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发'**
  String get remoteExecLocalTriggerSection;

  /// No description provided for @remoteExecLocalTriggerShort.
  ///
  /// In zh, this message translates to:
  /// **'使选中应用通知正文中的指令在本机执行'**
  String get remoteExecLocalTriggerShort;

  /// No description provided for @remoteExecLocalTriggerWhyTitle.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发机制说明'**
  String get remoteExecLocalTriggerWhyTitle;

  /// No description provided for @remoteExecLocalTriggerWhy.
  ///
  /// In zh, this message translates to:
  /// **'此路径不携带凭据：它读取通知栏正文，因此任何能向自身通知写入文本的应用都可能成为指令来源。开启后，来自下方所选应用且命中白名单关键词的通知，若正文以指令信封开头，将在本机执行（仅限 L2 应用动作，不能执行 L3 系统设置）。默认关闭；关闭不影响已配对设备经幻念推送发来的指令。⚠ 此处「可触发的应用」与「需转发的应用」是两份独立清单：前者决定哪些应用的通知可操作本机，后者决定哪些应用的通知需要转发。'**
  String get remoteExecLocalTriggerWhy;

  /// No description provided for @remoteExecLocalTriggerOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启：仍仅限所选应用且命中关键词的通知才可能触发'**
  String get remoteExecLocalTriggerOn;

  /// No description provided for @remoteExecLocalTriggerOff.
  ///
  /// In zh, this message translates to:
  /// **'已关闭：任何通知正文均不会被执行'**
  String get remoteExecLocalTriggerOff;

  /// No description provided for @remoteExecLocalTriggerApps.
  ///
  /// In zh, this message translates to:
  /// **'可触发的应用'**
  String get remoteExecLocalTriggerApps;

  /// No description provided for @remoteTriggerFilterTitle.
  ///
  /// In zh, this message translates to:
  /// **'可触发的应用'**
  String get remoteTriggerFilterTitle;

  /// No description provided for @remoteTriggerAllow.
  ///
  /// In zh, this message translates to:
  /// **'允许触发'**
  String get remoteTriggerAllow;

  /// No description provided for @remoteTriggerBlock.
  ///
  /// In zh, this message translates to:
  /// **'禁止触发'**
  String get remoteTriggerBlock;

  /// No description provided for @remoteTriggerAllowModeInfo.
  ///
  /// In zh, this message translates to:
  /// **'当前模式：允许触发；仅已选应用的通知正文可触发本机远程指令'**
  String get remoteTriggerAllowModeInfo;

  /// No description provided for @remoteTriggerAllowModeSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n} 个应用，仅这些应用的通知能触发远程指令'**
  String remoteTriggerAllowModeSelected(int n);

  /// No description provided for @remoteTriggerBlockModeInfo.
  ///
  /// In zh, this message translates to:
  /// **'当前模式：禁止触发；除已选应用外，其余应用的通知均可触发'**
  String get remoteTriggerBlockModeInfo;

  /// No description provided for @remoteTriggerBlockModeSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {n} 个应用，这些应用的通知不会触发远程指令'**
  String remoteTriggerBlockModeSelected(int n);

  /// No description provided for @remoteExecLocalTriggerAllowNone.
  ///
  /// In zh, this message translates to:
  /// **'允许 0 个应用，任何通知均不会触发'**
  String get remoteExecLocalTriggerAllowNone;

  /// No description provided for @remoteExecLocalTriggerAllowCount.
  ///
  /// In zh, this message translates to:
  /// **'允许 {count} 个应用'**
  String remoteExecLocalTriggerAllowCount(int count);

  /// No description provided for @remoteExecLocalTriggerBlockCount.
  ///
  /// In zh, this message translates to:
  /// **'除 {count} 个应用外均可触发'**
  String remoteExecLocalTriggerBlockCount(int count);

  /// No description provided for @remoteExecOpenSettings.
  ///
  /// In zh, this message translates to:
  /// **'远程执行设置'**
  String get remoteExecOpenSettings;

  /// No description provided for @remoteExecSendPage.
  ///
  /// In zh, this message translates to:
  /// **'远程指令发送'**
  String get remoteExecSendPage;

  /// No description provided for @remoteExecHistory.
  ///
  /// In zh, this message translates to:
  /// **'远程执行历史'**
  String get remoteExecHistory;

  /// No description provided for @remoteExecDelayTitle.
  ///
  /// In zh, this message translates to:
  /// **'延时执行'**
  String get remoteExecDelayTitle;

  /// No description provided for @remoteExecDelayUsingDefault.
  ///
  /// In zh, this message translates to:
  /// **'本条将在 {seconds} 秒后自动执行（协议默认值）'**
  String remoteExecDelayUsingDefault(int seconds);

  /// No description provided for @remoteExecDelayChosen.
  ///
  /// In zh, this message translates to:
  /// **'本条将在 {seconds} 秒后自动执行（自定义值）'**
  String remoteExecDelayChosen(int seconds);

  /// No description provided for @remoteExecDelayRange.
  ///
  /// In zh, this message translates to:
  /// **'可设范围 {min}–{max} 秒，由协议规定，并非本机偏好'**
  String remoteExecDelayRange(int min, int max);

  /// No description provided for @remoteExecDelayReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复协议默认值'**
  String get remoteExecDelayReset;

  /// No description provided for @remoteExecDelayInvalid.
  ///
  /// In zh, this message translates to:
  /// **'延时设置未生效：{reason}'**
  String remoteExecDelayInvalid(String reason);

  /// No description provided for @remoteExecPendingBanner.
  ///
  /// In zh, this message translates to:
  /// **'远程指令「{item}」等 {seconds} 秒后自动执行'**
  String remoteExecPendingBanner(String item, int seconds);

  /// No description provided for @remoteExecCancel.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get remoteExecCancel;

  /// No description provided for @remoteExecCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已撤销：那一条不会执行'**
  String get remoteExecCancelled;

  /// No description provided for @remoteExecCancelTooLate.
  ///
  /// In zh, this message translates to:
  /// **'已经动手了，撤不回来（动作可能做完了一半）'**
  String get remoteExecCancelTooLate;

  /// No description provided for @remoteCredWhyTitle.
  ///
  /// In zh, this message translates to:
  /// **'凭据与设备身份为何是两把不同的密钥'**
  String get remoteCredWhyTitle;

  /// No description provided for @remoteCredShort.
  ///
  /// In zh, this message translates to:
  /// **'此密钥用于授权他方让本机执行操作，与「证明本机身份」所用的密钥不同。'**
  String get remoteCredShort;

  /// No description provided for @remoteCredWhy.
  ///
  /// In zh, this message translates to:
  /// **'凭据用于授权某一条远程指令，与设备身份是两把不同的密钥：一把证明本机身份，另一把授权他方让本机执行操作。'**
  String get remoteCredWhy;

  /// No description provided for @remoteCredKeySection.
  ///
  /// In zh, this message translates to:
  /// **'高级密钥'**
  String get remoteCredKeySection;

  /// No description provided for @remoteCredKeyNone.
  ///
  /// In zh, this message translates to:
  /// **'尚未设置'**
  String get remoteCredKeyNone;

  /// No description provided for @remoteCredKeySetNoFingerprint.
  ///
  /// In zh, this message translates to:
  /// **'已设置（本机无其指纹，无法辨别具体密钥）'**
  String get remoteCredKeySetNoFingerprint;

  /// No description provided for @remoteCredKeySet.
  ///
  /// In zh, this message translates to:
  /// **'已设置，指纹 {fingerprint}'**
  String remoteCredKeySet(String fingerprint);

  /// No description provided for @remoteCredKeyMin.
  ///
  /// In zh, this message translates to:
  /// **'至少 {min} 个字符，由协议规定'**
  String remoteCredKeyMin(int min);

  /// No description provided for @remoteCredKeyGenerate.
  ///
  /// In zh, this message translates to:
  /// **'生成密钥'**
  String get remoteCredKeyGenerate;

  /// No description provided for @remoteCredKeyCustom.
  ///
  /// In zh, this message translates to:
  /// **'自行设置密钥'**
  String get remoteCredKeyCustom;

  /// No description provided for @remoteCredKeyOnce.
  ///
  /// In zh, this message translates to:
  /// **'此密钥串仅显示一次：请立即保存至仅有你可访问的位置，或当面交付对端设备。关闭本页后，本机仅保留哈希，任何人（包括你本人）都无法再次读取该密钥串。'**
  String get remoteCredKeyOnce;

  /// No description provided for @remoteCredKeyReset.
  ///
  /// In zh, this message translates to:
  /// **'移除此密钥'**
  String get remoteCredKeyReset;

  /// No description provided for @remoteCredKeyResetAsk.
  ///
  /// In zh, this message translates to:
  /// **'移除后，对端持有的旧密钥将立即失效；须重新生成并当面交付。'**
  String get remoteCredKeyResetAsk;

  /// No description provided for @remoteCredTotpSection.
  ///
  /// In zh, this message translates to:
  /// **'二步验证码（TOTP）'**
  String get remoteCredTotpSection;

  /// No description provided for @remoteCredTotpNone.
  ///
  /// In zh, this message translates to:
  /// **'尚未设置'**
  String get remoteCredTotpNone;

  /// No description provided for @remoteCredTotpSet.
  ///
  /// In zh, this message translates to:
  /// **'已设置'**
  String get remoteCredTotpSet;

  /// No description provided for @remoteCredTotpGenerate.
  ///
  /// In zh, this message translates to:
  /// **'生成种子'**
  String get remoteCredTotpGenerate;

  /// No description provided for @remoteCredTotpLink.
  ///
  /// In zh, this message translates to:
  /// **'添加至验证器 App 的链接'**
  String get remoteCredTotpLink;

  /// No description provided for @remoteCredTotpSecret.
  ///
  /// In zh, this message translates to:
  /// **'密钥串（也可在验证器 App 中手动输入）'**
  String get remoteCredTotpSecret;

  /// No description provided for @remoteCredTotpOnce.
  ///
  /// In zh, this message translates to:
  /// **'此验证码种子仅显示一次，且仅存在于接收端：请立即录入对端设备的验证器 App，或当面交付对方录入。此后由验证器保管，不经过任何服务器；本机关闭本页后仅保留该种子。'**
  String get remoteCredTotpOnce;

  /// No description provided for @remoteCredTotpClear.
  ///
  /// In zh, this message translates to:
  /// **'移除此种子'**
  String get remoteCredTotpClear;

  /// No description provided for @remoteCredProblem.
  ///
  /// In zh, this message translates to:
  /// **'本机的凭据不可用：{reason}'**
  String remoteCredProblem(String reason);

  /// No description provided for @remoteCredResetAll.
  ///
  /// In zh, this message translates to:
  /// **'全部重置'**
  String get remoteCredResetAll;

  /// No description provided for @remoteCredResetAllAsk.
  ///
  /// In zh, this message translates to:
  /// **'全部重置后，对端持有的高级密钥与验证码种子将立即失效。如需继续远程执行，须重新生成并当面交付。'**
  String get remoteCredResetAllAsk;

  /// No description provided for @remotePeersReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取名单（未能读取数据库中该表）。这不表示「尚未配对设备」，请先查看「设备配对」页。'**
  String get remotePeersReadFailed;

  /// No description provided for @remoteActionListenerStart.
  ///
  /// In zh, this message translates to:
  /// **'让对面开始监听通知'**
  String get remoteActionListenerStart;

  /// No description provided for @remoteActionListenerStop.
  ///
  /// In zh, this message translates to:
  /// **'让对面停止监听通知'**
  String get remoteActionListenerStop;

  /// No description provided for @remoteActionChannelToggle.
  ///
  /// In zh, this message translates to:
  /// **'启停对面某一条推送通道'**
  String get remoteActionChannelToggle;

  /// No description provided for @remoteActionBatteryGet.
  ///
  /// In zh, this message translates to:
  /// **'查询对面设备电量'**
  String get remoteActionBatteryGet;

  /// No description provided for @remoteActionTemperatureGet.
  ///
  /// In zh, this message translates to:
  /// **'查询对面设备温度'**
  String get remoteActionTemperatureGet;

  /// No description provided for @remoteActionSignalGet.
  ///
  /// In zh, this message translates to:
  /// **'查询对面设备信号状态'**
  String get remoteActionSignalGet;

  /// No description provided for @remoteActionNetworkGet.
  ///
  /// In zh, this message translates to:
  /// **'查询对面设备网络状态'**
  String get remoteActionNetworkGet;

  /// No description provided for @remoteActionDeviceInfo.
  ///
  /// In zh, this message translates to:
  /// **'查询对面设备信息'**
  String get remoteActionDeviceInfo;

  /// No description provided for @remoteActionStorageGet.
  ///
  /// In zh, this message translates to:
  /// **'查询对面存储与内存'**
  String get remoteActionStorageGet;

  /// No description provided for @remoteActionDeviceStatePush.
  ///
  /// In zh, this message translates to:
  /// **'让对面立刻回一份设备状态'**
  String get remoteActionDeviceStatePush;

  /// No description provided for @remoteActionNotificationsReport.
  ///
  /// In zh, this message translates to:
  /// **'让对面回传最近的通知原文'**
  String get remoteActionNotificationsReport;

  /// No description provided for @remoteActionNotificationReply.
  ///
  /// In zh, this message translates to:
  /// **'让对面回复一条通知'**
  String get remoteActionNotificationReply;

  /// No description provided for @remoteActionAlertRing.
  ///
  /// In zh, this message translates to:
  /// **'让对面响铃＋震动提醒'**
  String get remoteActionAlertRing;

  /// No description provided for @remoteActionSmsSearch.
  ///
  /// In zh, this message translates to:
  /// **'让对面按关键词搜短信'**
  String get remoteActionSmsSearch;

  /// No description provided for @remoteActionAppLaunch.
  ///
  /// In zh, this message translates to:
  /// **'让对面打开一个已登记的入口'**
  String get remoteActionAppLaunch;

  /// No description provided for @remoteActionCallsSearch.
  ///
  /// In zh, this message translates to:
  /// **'让对面按关键词搜通话记录'**
  String get remoteActionCallsSearch;

  /// No description provided for @remoteActionLocationGet.
  ///
  /// In zh, this message translates to:
  /// **'让对面立刻定位并回传当前位置'**
  String get remoteActionLocationGet;

  /// No description provided for @remoteActionCameraSnap.
  ///
  /// In zh, this message translates to:
  /// **'让对面拍一张照片'**
  String get remoteActionCameraSnap;

  /// No description provided for @remoteActionContactsSearch.
  ///
  /// In zh, this message translates to:
  /// **'让对面按关键词搜通讯录'**
  String get remoteActionContactsSearch;

  /// No description provided for @fnthinkReadContactsTitle.
  ///
  /// In zh, this message translates to:
  /// **'通讯录'**
  String get fnthinkReadContactsTitle;

  /// No description provided for @fnthinkReadContactsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'允许已配对设备按姓名或号码搜索本机通讯录'**
  String get fnthinkReadContactsSubtitle;

  /// No description provided for @fnthinkReadContactsDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得通讯录权限，该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。'**
  String get fnthinkReadContactsDenied;

  /// No description provided for @fnthinkReadSmsRetentionTitle.
  ///
  /// In zh, this message translates to:
  /// **'已监听的短信留存'**
  String get fnthinkReadSmsRetentionTitle;

  /// No description provided for @fnthinkReadSmsRetentionSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'允许已配对设备按关键词搜索本机已监听的短信'**
  String get fnthinkReadSmsRetentionSubtitle;

  /// No description provided for @fnthinkReadSmsRetentionDenied.
  ///
  /// In zh, this message translates to:
  /// **'此项无需系统权限：检索的是本机数据库中的记录'**
  String get fnthinkReadSmsRetentionDenied;

  /// No description provided for @fnthinkReadCameraTitle.
  ///
  /// In zh, this message translates to:
  /// **'拍照'**
  String get fnthinkReadCameraTitle;

  /// No description provided for @fnthinkReadCameraSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'允许已配对设备让本机拍摄一张照片（照片文件保存在本机，图像随回传消息经中转服务器发回至发起设备；本应用界面须处于开启状态）'**
  String get fnthinkReadCameraSubtitle;

  /// No description provided for @fnthinkReadCameraDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得相机权限，该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。'**
  String get fnthinkReadCameraDenied;

  /// No description provided for @fnthinkPhotoLabel.
  ///
  /// In zh, this message translates to:
  /// **'照片'**
  String get fnthinkPhotoLabel;

  /// No description provided for @fnthinkPhotoBroken.
  ///
  /// In zh, this message translates to:
  /// **'这张照片没能显示出来'**
  String get fnthinkPhotoBroken;

  /// No description provided for @fnthinkPhotoOmitted.
  ///
  /// In zh, this message translates to:
  /// **'照片未随本条回传'**
  String get fnthinkPhotoOmitted;

  /// No description provided for @fnthinkReadLocationTitle.
  ///
  /// In zh, this message translates to:
  /// **'位置'**
  String get fnthinkReadLocationTitle;

  /// No description provided for @fnthinkReadLocationSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'允许已配对设备在收到指令时立刻获取本机当前位置（经纬度、高度、精度与地址）并回传'**
  String get fnthinkReadLocationSubtitle;

  /// No description provided for @fnthinkReadLocationDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得定位权限（远程读取需在系统设置中将位置权限设为「始终允许」），该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。'**
  String get fnthinkReadLocationDenied;

  /// No description provided for @fnthinkReadPageTitle.
  ///
  /// In zh, this message translates to:
  /// **'可被远程读取的内容'**
  String get fnthinkReadPageTitle;

  /// No description provided for @fnthinkReadEntryShort.
  ///
  /// In zh, this message translates to:
  /// **'对端可读取本机的哪些内容；每一项默认关闭，需单独开启。'**
  String get fnthinkReadEntryShort;

  /// No description provided for @fnthinkReadWhy.
  ///
  /// In zh, this message translates to:
  /// **'各项默认关闭：开启某项后，已配对设备方可远程读取（开启时会向系统申请相应权限）。'**
  String get fnthinkReadWhy;

  /// No description provided for @fnthinkReadWhyTitle.
  ///
  /// In zh, this message translates to:
  /// **'「可被远程读取」的拦截机制'**
  String get fnthinkReadWhyTitle;

  /// No description provided for @fnthinkReadWhyBody.
  ///
  /// In zh, this message translates to:
  /// **'须同时启用两项开关：① 本页开关：本机持有者的显式决定，默认关闭，可随时变更，关闭后立即生效；② Android 运行时权限：首次使用时申请，可在系统设置中随时修改。仅已配对设备通过远程指令面发起的读取才会生效；读取内容以普通消息形式回传（带回执并进入收件箱），并不授予设备对本机的任意读取权。'**
  String get fnthinkReadWhyBody;

  /// No description provided for @fnthinkReadCallsTitle.
  ///
  /// In zh, this message translates to:
  /// **'通话记录'**
  String get fnthinkReadCallsTitle;

  /// No description provided for @fnthinkReadCallsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'允许已配对设备按关键词搜索本机通话记录（号码与姓名）'**
  String get fnthinkReadCallsSubtitle;

  /// No description provided for @fnthinkReadCallsDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得通话记录权限，该项仍为关闭状态。请再次点击开关重试，或前往系统设置中开启。'**
  String get fnthinkReadCallsDenied;

  /// No description provided for @remoteSendCallsKeywordLabel.
  ///
  /// In zh, this message translates to:
  /// **'搜索词或号码'**
  String get remoteSendCallsKeywordLabel;

  /// No description provided for @remoteSendCallsKeywordWhy.
  ///
  /// In zh, this message translates to:
  /// **'仅回传命中的记录（时间／方向／对方／时长）。对端「可被远程读取的内容」中该项关闭时，本次指令不会执行。'**
  String get remoteSendCallsKeywordWhy;

  /// No description provided for @remoteSendNeedsCallsKeyword.
  ///
  /// In zh, this message translates to:
  /// **'关键词长度须为 {min}–{max} 个字符，且不得包含控制字符。'**
  String remoteSendNeedsCallsKeyword(int min, int max);

  /// No description provided for @fnthinkShortcutsTitle.
  ///
  /// In zh, this message translates to:
  /// **'可被远程打开的入口'**
  String get fnthinkShortcutsTitle;

  /// No description provided for @fnthinkShortcutsWhy.
  ///
  /// In zh, this message translates to:
  /// **'对端仅可打开您在此登记的入口：填写名称，再填写用于打开它的目标——该应用自身公开的链接，或本机的「包名/类名」。'**
  String get fnthinkShortcutsWhy;

  /// No description provided for @fnthinkShortcutsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚未登记任何入口：缺少入口时，对端的「打开某个入口」操作将无法匹配名称，不会执行任何动作。'**
  String get fnthinkShortcutsEmpty;

  /// No description provided for @fnthinkShortcutsAdd.
  ///
  /// In zh, this message translates to:
  /// **'新增一条'**
  String get fnthinkShortcutsAdd;

  /// No description provided for @fnthinkShortcutsNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'名称（对端按此名称调用）'**
  String get fnthinkShortcutsNameLabel;

  /// No description provided for @fnthinkShortcutsTargetLabel.
  ///
  /// In zh, this message translates to:
  /// **'目标（链接或包名/类名）'**
  String get fnthinkShortcutsTargetLabel;

  /// No description provided for @fnthinkShortcutsNameInvalid.
  ///
  /// In zh, this message translates to:
  /// **'名称须为 1–32 个字符，且不得包含控制字符。'**
  String get fnthinkShortcutsNameInvalid;

  /// No description provided for @fnthinkShortcutsTargetInvalid.
  ///
  /// In zh, this message translates to:
  /// **'目标须为带 scheme 的链接，或「包名/类名」。'**
  String get fnthinkShortcutsTargetInvalid;

  /// No description provided for @fnthinkShortcutsDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'该名称已登记。'**
  String get fnthinkShortcutsDuplicate;

  /// No description provided for @fnthinkShortcutsDeleteAsk.
  ///
  /// In zh, this message translates to:
  /// **'删除「{name}」后，对端再次按此名称调用将无法打开。是否继续？'**
  String fnthinkShortcutsDeleteAsk(String name);

  /// No description provided for @fnthinkShortcutsBrokenTag.
  ///
  /// In zh, this message translates to:
  /// **'打不开'**
  String get fnthinkShortcutsBrokenTag;

  /// No description provided for @fnthinkShortcutsBrokenExplain.
  ///
  /// In zh, this message translates to:
  /// **'「{name}」是旧版本登记的入口，系统打不开它；对端按此名称调用会收到「已拒绝」。请删除后重新登记。'**
  String fnthinkShortcutsBrokenExplain(String name);

  /// No description provided for @remoteSettingNotification.
  ///
  /// In zh, this message translates to:
  /// **'请对面打开「通知监听」权限页'**
  String get remoteSettingNotification;

  /// No description provided for @remoteSettingExactAlarm.
  ///
  /// In zh, this message translates to:
  /// **'请对面打开「精确闹钟」权限页'**
  String get remoteSettingExactAlarm;

  /// No description provided for @remoteSettingBatteryOptimization.
  ///
  /// In zh, this message translates to:
  /// **'请对面去关掉「电池优化」'**
  String get remoteSettingBatteryOptimization;

  /// No description provided for @remoteSettingAutostart.
  ///
  /// In zh, this message translates to:
  /// **'请对面打开「自启动」（按厂商分流）'**
  String get remoteSettingAutostart;

  /// No description provided for @remoteSettingMonitoring.
  ///
  /// In zh, this message translates to:
  /// **'开／关对面的通知转发总开关'**
  String get remoteSettingMonitoring;

  /// No description provided for @remoteSettingCollectInbox.
  ///
  /// In zh, this message translates to:
  /// **'开／关对面的幻念收件采集'**
  String get remoteSettingCollectInbox;

  /// No description provided for @remoteCategoryListening.
  ///
  /// In zh, this message translates to:
  /// **'监听与转发'**
  String get remoteCategoryListening;

  /// No description provided for @remoteCategoryChannels.
  ///
  /// In zh, this message translates to:
  /// **'通道与状态'**
  String get remoteCategoryChannels;

  /// No description provided for @remoteCategorySearch.
  ///
  /// In zh, this message translates to:
  /// **'查找内容'**
  String get remoteCategorySearch;

  /// No description provided for @remoteCategoryDevice.
  ///
  /// In zh, this message translates to:
  /// **'设备动作'**
  String get remoteCategoryDevice;

  /// No description provided for @remoteCategorySystem.
  ///
  /// In zh, this message translates to:
  /// **'系统与权限'**
  String get remoteCategorySystem;

  /// No description provided for @remoteCategoryUncategorized.
  ///
  /// In zh, this message translates to:
  /// **'未分类（这张表还没跟上契约）'**
  String get remoteCategoryUncategorized;

  /// No description provided for @remoteOutcomePerformed.
  ///
  /// In zh, this message translates to:
  /// **'这一项本机做完了'**
  String get remoteOutcomePerformed;

  /// No description provided for @remoteOutcomeReported.
  ///
  /// In zh, this message translates to:
  /// **'查到的东西已经送回发起的那一台'**
  String get remoteOutcomeReported;

  /// No description provided for @remoteOutcomeSet.
  ///
  /// In zh, this message translates to:
  /// **'那一档已经改成对面要的值'**
  String get remoteOutcomeSet;

  /// No description provided for @remoteSendFamilyLabel.
  ///
  /// In zh, this message translates to:
  /// **'通道族'**
  String get remoteSendFamilyLabel;

  /// No description provided for @remoteSendChannelIdWhy.
  ///
  /// In zh, this message translates to:
  /// **'仅此项需手动填写：本机无法查看对端已配置的通道（需协议支持列表查询）。族与开关目标均在下方选择，并按对端可识别的格式拼接。'**
  String get remoteSendChannelIdWhy;

  /// No description provided for @remoteSendWantOn.
  ///
  /// In zh, this message translates to:
  /// **'设为开启'**
  String get remoteSendWantOn;

  /// No description provided for @remoteSendWantOff.
  ///
  /// In zh, this message translates to:
  /// **'设为关闭'**
  String get remoteSendWantOff;

  /// No description provided for @remoteSendNeedsFamily.
  ///
  /// In zh, this message translates to:
  /// **'尚未选择通道族。'**
  String get remoteSendNeedsFamily;

  /// No description provided for @remoteSendNeedsWant.
  ///
  /// In zh, this message translates to:
  /// **'尚未选择目标开关状态；仅指定「切换」而不指定目标状态时，重复投递会恢复原状。'**
  String get remoteSendNeedsWant;

  /// No description provided for @remoteSendLevel.
  ///
  /// In zh, this message translates to:
  /// **'选择发送档位'**
  String get remoteSendLevel;

  /// No description provided for @remoteSendLevelL1.
  ///
  /// In zh, this message translates to:
  /// **'基础状态：只读查询对方电量、温度、信号、网络、设备信息与存储；配对即有、无需逐项授权，不执行动作或修改设置'**
  String get remoteSendLevelL1;

  /// No description provided for @remoteSendLevelL2.
  ///
  /// In zh, this message translates to:
  /// **'应用动作：仅经幻念推送，凭据可选；只列 L2 应用动作，逐项授权后执行'**
  String get remoteSendLevelL2;

  /// No description provided for @remoteSendLevelL3.
  ///
  /// In zh, this message translates to:
  /// **'系统设置：仅经幻念推送，必须携带密钥或二步验证码；默认全关、每次执行需本机确认'**
  String get remoteSendLevelL3;

  /// No description provided for @remoteSendAction.
  ///
  /// In zh, this message translates to:
  /// **'选择动作'**
  String get remoteSendAction;

  /// No description provided for @remoteSendArgument.
  ///
  /// In zh, this message translates to:
  /// **'参数（目标通道标识）'**
  String get remoteSendArgument;

  /// No description provided for @remoteSendKeyRequired.
  ///
  /// In zh, this message translates to:
  /// **'高级密钥（本档必填）'**
  String get remoteSendKeyRequired;

  /// No description provided for @remoteSendTotpRequired.
  ///
  /// In zh, this message translates to:
  /// **'二步验证码（本档必填）'**
  String get remoteSendTotpRequired;

  /// No description provided for @remoteSendSubmit.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get remoteSendSubmit;

  /// No description provided for @remoteSendCancelNote.
  ///
  /// In zh, this message translates to:
  /// **'取消后不会发送任何数据；本次输入中的凭据也不会带出。'**
  String get remoteSendCancelNote;

  /// No description provided for @remoteSendNeedsCredential.
  ///
  /// In zh, this message translates to:
  /// **'本档必须携带高级密钥或二步验证码之一；两项均为空时无法发送。'**
  String get remoteSendNeedsCredential;

  /// No description provided for @remoteSendNeedsArgument.
  ///
  /// In zh, this message translates to:
  /// **'此项需要参数（目标通道标识），为空时无法发送。'**
  String get remoteSendNeedsArgument;

  /// No description provided for @remoteSendReportCountLabel.
  ///
  /// In zh, this message translates to:
  /// **'回传条数'**
  String get remoteSendReportCountLabel;

  /// No description provided for @remoteSendReportCountWhy.
  ///
  /// In zh, this message translates to:
  /// **'仅回传以下文字：时间、应用、标题与正文。对端收到的是一条消息，而非设备的读取权限。'**
  String get remoteSendReportCountWhy;

  /// No description provided for @remoteSendNeedsReportCount.
  ///
  /// In zh, this message translates to:
  /// **'回传条数必须为 {min}–{max} 之间的整数。'**
  String remoteSendNeedsReportCount(int min, int max);

  /// No description provided for @remoteSendSmsKeywordLabel.
  ///
  /// In zh, this message translates to:
  /// **'搜索关键词'**
  String get remoteSendSmsKeywordLabel;

  /// No description provided for @remoteSendSmsKeywordWhy.
  ///
  /// In zh, this message translates to:
  /// **'仅回传命中的消息（时间／号码／正文）。对端的短信监听关闭时，本次指令不会执行。'**
  String get remoteSendSmsKeywordWhy;

  /// No description provided for @remoteSendNeedsSmsKeyword.
  ///
  /// In zh, this message translates to:
  /// **'关键词长度须为 {min}–{max} 个字符，且不得包含控制字符。'**
  String remoteSendNeedsSmsKeyword(int min, int max);

  /// No description provided for @remoteSendShortcutNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'打开哪一项'**
  String get remoteSendShortcutNameLabel;

  /// No description provided for @remoteSendShortcutNameWhy.
  ///
  /// In zh, this message translates to:
  /// **'填写对端在本机登记过的名称（本机无法查看该清单）。名称不匹配时，本次指令不会执行。'**
  String get remoteSendShortcutNameWhy;

  /// No description provided for @remoteSendNeedsShortcutName.
  ///
  /// In zh, this message translates to:
  /// **'名称长度须为 {min}–{max} 个字符，且不得包含控制字符。'**
  String remoteSendNeedsShortcutName(int min, int max);

  /// No description provided for @remoteSendContactsKeywordLabel.
  ///
  /// In zh, this message translates to:
  /// **'搜索姓名或号码'**
  String get remoteSendContactsKeywordLabel;

  /// No description provided for @remoteSendContactsKeywordWhy.
  ///
  /// In zh, this message translates to:
  /// **'仅回传命中的记录（姓名／号码）。对端「可被远程读取的内容」中该项关闭时，本次指令不会执行。'**
  String get remoteSendContactsKeywordWhy;

  /// No description provided for @remoteSendNeedsContactsKeyword.
  ///
  /// In zh, this message translates to:
  /// **'姓名或号码长度须为 {min}–{max} 个字符，且不得包含控制字符。'**
  String remoteSendNeedsContactsKeyword(int min, int max);

  /// No description provided for @remoteSendStartedNote.
  ///
  /// In zh, this message translates to:
  /// **'已发出。请等待对端返回「正在执行」与「执行完毕」两条回执，它们将显示在远程执行历史中。'**
  String get remoteSendStartedNote;

  /// No description provided for @remoteSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'本次发送未成功：{reason}'**
  String remoteSendFailed(String reason);

  /// No description provided for @remoteSendLevelUnknown.
  ///
  /// In zh, this message translates to:
  /// **'档位（{level}）不在协议词表中，无法发送。'**
  String remoteSendLevelUnknown(String level);

  /// No description provided for @remoteHistoryIn.
  ///
  /// In zh, this message translates to:
  /// **'收到的指令'**
  String get remoteHistoryIn;

  /// No description provided for @remoteHistoryOut.
  ///
  /// In zh, this message translates to:
  /// **'发出的指令'**
  String get remoteHistoryOut;

  /// No description provided for @remoteHistoryAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get remoteHistoryAll;

  /// No description provided for @remoteHistoryEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无远程执行记录。'**
  String get remoteHistoryEmpty;

  /// No description provided for @fnthinkRemoteCommandRowTitle.
  ///
  /// In zh, this message translates to:
  /// **'一条远程指令'**
  String get fnthinkRemoteCommandRowTitle;

  /// No description provided for @fnthinkRetentionLabel.
  ///
  /// In zh, this message translates to:
  /// **'收件保留'**
  String get fnthinkRetentionLabel;

  /// No description provided for @fnthinkRetentionDaysUnit.
  ///
  /// In zh, this message translates to:
  /// **'天'**
  String get fnthinkRetentionDaysUnit;

  /// No description provided for @fnthinkRetentionDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认档'**
  String get fnthinkRetentionDefault;

  /// No description provided for @fnthinkRetentionPick.
  ///
  /// In zh, this message translates to:
  /// **'选择档位'**
  String get fnthinkRetentionPick;

  /// No description provided for @remoteHistoryPending.
  ///
  /// In zh, this message translates to:
  /// **'等执行'**
  String get remoteHistoryPending;

  /// No description provided for @remoteHistoryNoReceipt.
  ///
  /// In zh, this message translates to:
  /// **'这一轮没拿到回执，状态未知'**
  String get remoteHistoryNoReceipt;

  /// No description provided for @remoteHistoryExecuting.
  ///
  /// In zh, this message translates to:
  /// **'执行中'**
  String get remoteHistoryExecuting;

  /// No description provided for @remoteHistoryDone.
  ///
  /// In zh, this message translates to:
  /// **'执行完毕'**
  String get remoteHistoryDone;

  /// No description provided for @remoteHistoryFailed.
  ///
  /// In zh, this message translates to:
  /// **'没做成'**
  String get remoteHistoryFailed;

  /// No description provided for @remoteHistoryCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get remoteHistoryCancelled;

  /// No description provided for @remoteHistoryStateUnknown.
  ///
  /// In zh, this message translates to:
  /// **'不认得的执行状态（{state}）'**
  String remoteHistoryStateUnknown(String state);

  /// No description provided for @remoteHistoryResult.
  ///
  /// In zh, this message translates to:
  /// **'结果：{result}'**
  String remoteHistoryResult(String result);

  /// No description provided for @remoteHistoryReason.
  ///
  /// In zh, this message translates to:
  /// **'理由：{reason}'**
  String remoteHistoryReason(String reason);

  /// No description provided for @remoteHistoryArgument.
  ///
  /// In zh, this message translates to:
  /// **'参数：{argument}'**
  String remoteHistoryArgument(String argument);

  /// No description provided for @remoteHistoryFromPeer.
  ///
  /// In zh, this message translates to:
  /// **'来自 {peer}'**
  String remoteHistoryFromPeer(String peer);

  /// No description provided for @remoteHistoryToPeer.
  ///
  /// In zh, this message translates to:
  /// **'发给 {peer}'**
  String remoteHistoryToPeer(String peer);

  /// No description provided for @remoteHistoryLocalTrigger.
  ///
  /// In zh, this message translates to:
  /// **'由本机应用通知触发（无远端发送方）'**
  String get remoteHistoryLocalTrigger;

  /// No description provided for @remoteReasonSwitchOff.
  ///
  /// In zh, this message translates to:
  /// **'远程执行总开关关着'**
  String get remoteReasonSwitchOff;

  /// No description provided for @remoteReasonLocalTriggerOff.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发那颗开关关着'**
  String get remoteReasonLocalTriggerOff;

  /// No description provided for @remoteReasonAppNotAllowed.
  ///
  /// In zh, this message translates to:
  /// **'这条通知来自没被允许触发的那类应用'**
  String get remoteReasonAppNotAllowed;

  /// No description provided for @remoteReasonMissingItem.
  ///
  /// In zh, this message translates to:
  /// **'指令没带要做的那一项'**
  String get remoteReasonMissingItem;

  /// No description provided for @remoteReasonConfirmRequired.
  ///
  /// In zh, this message translates to:
  /// **'这一项要求本机当场确认一次'**
  String get remoteReasonConfirmRequired;

  /// No description provided for @remoteReasonNotGranted.
  ///
  /// In zh, this message translates to:
  /// **'对端没被授权做这一项：{x}'**
  String remoteReasonNotGranted(String x);

  /// No description provided for @remoteReasonMissingGrant.
  ///
  /// In zh, this message translates to:
  /// **'这一项要先在本机开着：{x}'**
  String remoteReasonMissingGrant(String x);

  /// No description provided for @remoteReasonUnknownAction.
  ///
  /// In zh, this message translates to:
  /// **'认不出这个动作：{x}'**
  String remoteReasonUnknownAction(String x);

  /// No description provided for @remoteReasonUnknownSetting.
  ///
  /// In zh, this message translates to:
  /// **'认不出这项设置：{x}'**
  String remoteReasonUnknownSetting(String x);

  /// No description provided for @remoteReasonUnknownItem.
  ///
  /// In zh, this message translates to:
  /// **'授权清单里有一项认不出：{x}'**
  String remoteReasonUnknownItem(String x);

  /// No description provided for @remoteReasonUnknownCeiling.
  ///
  /// In zh, this message translates to:
  /// **'对端那一行的档位天花板认不出：{x}'**
  String remoteReasonUnknownCeiling(String x);

  /// No description provided for @remoteReasonLevel.
  ///
  /// In zh, this message translates to:
  /// **'这一档超出对端被授予的范围：{x}'**
  String remoteReasonLevel(String x);

  /// No description provided for @remoteReasonSourceNotAllowed.
  ///
  /// In zh, this message translates to:
  /// **'这一档不许从这个来源进来：{x}'**
  String remoteReasonSourceNotAllowed(String x);

  /// No description provided for @remoteReasonAuthWrong.
  ///
  /// In zh, this message translates to:
  /// **'凭据不对'**
  String get remoteReasonAuthWrong;

  /// No description provided for @remoteReasonAuthMissing.
  ///
  /// In zh, this message translates to:
  /// **'这一档必须带凭据，而这条没带'**
  String get remoteReasonAuthMissing;

  /// No description provided for @remoteReasonAuthMode.
  ///
  /// In zh, this message translates to:
  /// **'用的凭据方式协议里没有'**
  String get remoteReasonAuthMode;

  /// No description provided for @remoteReasonTerminalState.
  ///
  /// In zh, this message translates to:
  /// **'这条已经走到终态，状态不再改它'**
  String get remoteReasonTerminalState;

  /// No description provided for @remoteReasonIllegalMove.
  ///
  /// In zh, this message translates to:
  /// **'状态机被要求走一步不允许的转换'**
  String get remoteReasonIllegalMove;

  /// No description provided for @remoteReasonInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'这一轮被打断（应用被重启过）'**
  String get remoteReasonInterrupted;

  /// No description provided for @remoteReasonNoReceipt.
  ///
  /// In zh, this message translates to:
  /// **'这一轮没拿到回执，状态未知'**
  String get remoteReasonNoReceipt;

  /// No description provided for @remoteReasonCancelledByUser.
  ///
  /// In zh, this message translates to:
  /// **'你在撤销窗口里撤掉了它'**
  String get remoteReasonCancelledByUser;

  /// No description provided for @remoteReasonCancelledStatusBar.
  ///
  /// In zh, this message translates to:
  /// **'你在状态栏上撤掉了它'**
  String get remoteReasonCancelledStatusBar;

  /// No description provided for @remoteReasonReportNotSent.
  ///
  /// In zh, this message translates to:
  /// **'结果报告没发出去'**
  String get remoteReasonReportNotSent;

  /// No description provided for @remoteReasonReportFailed.
  ///
  /// In zh, this message translates to:
  /// **'报告这一发没做成'**
  String get remoteReasonReportFailed;

  /// No description provided for @remoteReasonSmsDisabled.
  ///
  /// In zh, this message translates to:
  /// **'短信检索被本机开关关着'**
  String get remoteReasonSmsDisabled;

  /// No description provided for @remoteReasonSmsRefused.
  ///
  /// In zh, this message translates to:
  /// **'短信读取被拒（对端没给短信权限）'**
  String get remoteReasonSmsRefused;

  /// No description provided for @remoteReasonSmsFailed.
  ///
  /// In zh, this message translates to:
  /// **'短信检索没做成'**
  String get remoteReasonSmsFailed;

  /// No description provided for @remoteReasonCallsDisabled.
  ///
  /// In zh, this message translates to:
  /// **'通话记录读取被本机开关关着'**
  String get remoteReasonCallsDisabled;

  /// No description provided for @remoteReasonCallsRefused.
  ///
  /// In zh, this message translates to:
  /// **'通话记录读取被拒（对端没给通话记录权限）'**
  String get remoteReasonCallsRefused;

  /// No description provided for @remoteReasonCallsFailed.
  ///
  /// In zh, this message translates to:
  /// **'通话记录检索没做成'**
  String get remoteReasonCallsFailed;

  /// No description provided for @remoteReasonLocationDisabled.
  ///
  /// In zh, this message translates to:
  /// **'定位读取被本机开关关着'**
  String get remoteReasonLocationDisabled;

  /// No description provided for @remoteReasonLocationRefused.
  ///
  /// In zh, this message translates to:
  /// **'定位读取被拒（对端没给定位权限）'**
  String get remoteReasonLocationRefused;

  /// No description provided for @remoteReasonLocationUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'对端此刻无法取得定位（未授权、定位服务关闭或位置暂不可用）'**
  String get remoteReasonLocationUnavailable;

  /// No description provided for @remoteReasonLocationFailed.
  ///
  /// In zh, this message translates to:
  /// **'定位没拿到'**
  String get remoteReasonLocationFailed;

  /// No description provided for @remoteReasonCameraDisabled.
  ///
  /// In zh, this message translates to:
  /// **'拍照被本机开关关着'**
  String get remoteReasonCameraDisabled;

  /// No description provided for @remoteReasonCameraRefused.
  ///
  /// In zh, this message translates to:
  /// **'拍照被拒（对端没给相机权限）'**
  String get remoteReasonCameraRefused;

  /// No description provided for @remoteReasonCameraNoForeground.
  ///
  /// In zh, this message translates to:
  /// **'对端现在没有可见界面，系统不允许后台拍照'**
  String get remoteReasonCameraNoForeground;

  /// No description provided for @remoteReasonCameraFailed.
  ///
  /// In zh, this message translates to:
  /// **'拍照没成功'**
  String get remoteReasonCameraFailed;

  /// No description provided for @remoteReasonContactsDisabled.
  ///
  /// In zh, this message translates to:
  /// **'通讯录读取被本机开关关着'**
  String get remoteReasonContactsDisabled;

  /// No description provided for @remoteReasonContactsRefused.
  ///
  /// In zh, this message translates to:
  /// **'通讯录读取被拒（对端没给通讯录权限）'**
  String get remoteReasonContactsRefused;

  /// No description provided for @remoteReasonContactsFailed.
  ///
  /// In zh, this message translates to:
  /// **'联系人检索没做成'**
  String get remoteReasonContactsFailed;

  /// No description provided for @remoteReasonAppLaunchUnknownName.
  ///
  /// In zh, this message translates to:
  /// **'对端没有登记这个应用名'**
  String get remoteReasonAppLaunchUnknownName;

  /// No description provided for @remoteReasonAppLaunchRefused.
  ///
  /// In zh, this message translates to:
  /// **'对端系统拒绝打开这个应用'**
  String get remoteReasonAppLaunchRefused;

  /// No description provided for @remoteReasonAppLaunchFailed.
  ///
  /// In zh, this message translates to:
  /// **'对端打开应用时出错了'**
  String get remoteReasonAppLaunchFailed;

  /// No description provided for @remoteReasonDeviceStateRefused.
  ///
  /// In zh, this message translates to:
  /// **'设备状态推送被拒'**
  String get remoteReasonDeviceStateRefused;

  /// No description provided for @remoteReasonAlertRefused.
  ///
  /// In zh, this message translates to:
  /// **'响铃被拒'**
  String get remoteReasonAlertRefused;

  /// No description provided for @remoteReasonUnmappedAction.
  ///
  /// In zh, this message translates to:
  /// **'这个动作还没有执行器：{x}'**
  String remoteReasonUnmappedAction(String x);

  /// No description provided for @remoteReasonListenerStart.
  ///
  /// In zh, this message translates to:
  /// **'监听没开起来'**
  String get remoteReasonListenerStart;

  /// No description provided for @remoteReasonListenerStop.
  ///
  /// In zh, this message translates to:
  /// **'监听没停下来'**
  String get remoteReasonListenerStop;

  /// No description provided for @remoteReasonNotApplied.
  ///
  /// In zh, this message translates to:
  /// **'这项设置没有真的改变：{x}'**
  String remoteReasonNotApplied(String x);

  /// No description provided for @remoteReasonThrew.
  ///
  /// In zh, this message translates to:
  /// **'执行时抛了异常：{x}'**
  String remoteReasonThrew(String x);

  /// No description provided for @remoteReasonBadArgumentKind.
  ///
  /// In zh, this message translates to:
  /// **'这个动作不接受这一类参数：{x}'**
  String remoteReasonBadArgumentKind(String x);

  /// No description provided for @remoteReasonBadArgumentFormat.
  ///
  /// In zh, this message translates to:
  /// **'参数不是 JSON 对象（{x}）'**
  String remoteReasonBadArgumentFormat(String x);

  /// No description provided for @remoteReasonBadArgumentJson.
  ///
  /// In zh, this message translates to:
  /// **'参数 JSON 解析失败（{x}）'**
  String remoteReasonBadArgumentJson(String x);

  /// No description provided for @remoteReasonBadChannelArgument.
  ///
  /// In zh, this message translates to:
  /// **'通道那一段参数不对：{x}'**
  String remoteReasonBadChannelArgument(String x);

  /// No description provided for @remoteReasonBadKeyword.
  ///
  /// In zh, this message translates to:
  /// **'关键词那一项不成形：{x}'**
  String remoteReasonBadKeyword(String x);

  /// No description provided for @remoteReasonBadReportCount.
  ///
  /// In zh, this message translates to:
  /// **'报告条数不成形：{x}'**
  String remoteReasonBadReportCount(String x);

  /// No description provided for @remoteReasonMissingArgument.
  ///
  /// In zh, this message translates to:
  /// **'这一项要带参数：{x}'**
  String remoteReasonMissingArgument(String x);

  /// No description provided for @remoteReasonNoSuchChannel.
  ///
  /// In zh, this message translates to:
  /// **'没有这条通道：{x}'**
  String remoteReasonNoSuchChannel(String x);

  /// No description provided for @remoteReasonUnexpectedArgument.
  ///
  /// In zh, this message translates to:
  /// **'这个动作不接受参数：{x}'**
  String remoteReasonUnexpectedArgument(String x);

  /// No description provided for @remoteReasonUnknownTargetWord.
  ///
  /// In zh, this message translates to:
  /// **'目标那一段认不出：{x}'**
  String remoteReasonUnknownTargetWord(String x);

  /// No description provided for @remoteReasonUnknown.
  ///
  /// In zh, this message translates to:
  /// **'（没有更多原因可读：{x}）'**
  String remoteReasonUnknown(String x);

  /// No description provided for @remoteHistoryCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消此条'**
  String get remoteHistoryCancel;

  /// No description provided for @remoteHistoryCancelNote.
  ///
  /// In zh, this message translates to:
  /// **'取消仅对尚未开始执行的记录有效；已开始执行的记录不受此窗口影响。'**
  String get remoteHistoryCancelNote;

  /// No description provided for @remoteHistoryBoundary.
  ///
  /// In zh, this message translates to:
  /// **'远程执行历史仅记录本机这一份：收到的与发出的指令均予记录。凭据与指令正文不进入本层，而是随该消息的密文正文传递；回执与留痕各自保存。'**
  String get remoteHistoryBoundary;

  /// No description provided for @remoteHistoryBoundaryShort.
  ///
  /// In zh, this message translates to:
  /// **'本页仅记录本机这一份'**
  String get remoteHistoryBoundaryShort;

  /// No description provided for @fnthinkPeersBoundaryShort.
  ///
  /// In zh, this message translates to:
  /// **'此处记录本机已同意的设备'**
  String get fnthinkPeersBoundaryShort;

  /// No description provided for @fnthinkPairPeerPendingNoteShort.
  ///
  /// In zh, this message translates to:
  /// **'提交后仅在对端新增一条待确认请求'**
  String get fnthinkPairPeerPendingNoteShort;

  /// No description provided for @fnthinkPairApprovedOneWayShort.
  ///
  /// In zh, this message translates to:
  /// **'双向发送已开通，逐项权限仍需对端自行勾选'**
  String get fnthinkPairApprovedOneWayShort;

  /// No description provided for @fnthinkPairLinkRejectedShort.
  ///
  /// In zh, this message translates to:
  /// **'本机无法使用此链接'**
  String get fnthinkPairLinkRejectedShort;

  /// No description provided for @fnthinkSendNoticeVsCommandShort.
  ///
  /// In zh, this message translates to:
  /// **'通知：让对端查看内容；指令：让对端执行动作'**
  String get fnthinkSendNoticeVsCommandShort;

  /// No description provided for @fnthinkSendTargetWebhookOnlyForNoticeShort.
  ///
  /// In zh, this message translates to:
  /// **'指令仅发送至已配对设备'**
  String get fnthinkSendTargetWebhookOnlyForNoticeShort;

  /// No description provided for @fnthinkSendTargetWebhookEmptyShort.
  ///
  /// In zh, this message translates to:
  /// **'尚无已启用的 Webhook 通道'**
  String get fnthinkSendTargetWebhookEmptyShort;

  /// No description provided for @remoteSendReportCountWhyShort.
  ///
  /// In zh, this message translates to:
  /// **'仅回传这段文字，不涉及读取权限'**
  String get remoteSendReportCountWhyShort;

  /// No description provided for @remoteSendChannelIdWhyShort.
  ///
  /// In zh, this message translates to:
  /// **'此项需手动填写：本机无法查看对端通道'**
  String get remoteSendChannelIdWhyShort;

  /// No description provided for @fnthinkEndpointWhyShort.
  ///
  /// In zh, this message translates to:
  /// **'接入端点：供第三方平台向本机推送通知'**
  String get fnthinkEndpointWhyShort;

  /// No description provided for @fnthinkEndpointListPendingShort.
  ///
  /// In zh, this message translates to:
  /// **'尚未查询本机端点数量'**
  String get fnthinkEndpointListPendingShort;

  /// No description provided for @fnthinkEndpointListFailedShort.
  ///
  /// In zh, this message translates to:
  /// **'本次查询失败（{reason}）'**
  String fnthinkEndpointListFailedShort(String reason);

  /// No description provided for @fnthinkShortcutsWhyShort.
  ///
  /// In zh, this message translates to:
  /// **'对端仅可打开您在此登记的入口'**
  String get fnthinkShortcutsWhyShort;

  /// No description provided for @fnthinkShortcutsEmptyShort.
  ///
  /// In zh, this message translates to:
  /// **'尚未登记任何入口'**
  String get fnthinkShortcutsEmptyShort;

  /// No description provided for @remotePeersReadFailedShort.
  ///
  /// In zh, this message translates to:
  /// **'无法读取名单，并不表示尚未配对设备'**
  String get remotePeersReadFailedShort;

  /// No description provided for @remoteCredKeyOnceShort.
  ///
  /// In zh, this message translates to:
  /// **'此密钥串仅显示一次，请立即保存'**
  String get remoteCredKeyOnceShort;

  /// No description provided for @remoteCredTotpOnceShort.
  ///
  /// In zh, this message translates to:
  /// **'此验证码种子仅显示一次，请立即录入对端验证器'**
  String get remoteCredTotpOnceShort;

  /// No description provided for @fnthinkChannelDisclosureShort.
  ///
  /// In zh, this message translates to:
  /// **'是否响铃、振动或显示横幅，由系统侧的通知渠道决定'**
  String get fnthinkChannelDisclosureShort;

  /// No description provided for @fnthinkRemoteTitle.
  ///
  /// In zh, this message translates to:
  /// **'远程控制'**
  String get fnthinkRemoteTitle;

  /// No description provided for @fnthinkRemoteNeedsReceive.
  ///
  /// In zh, this message translates to:
  /// **'请先启用接收：本页功能依赖本机开启幻念接收权限'**
  String get fnthinkRemoteNeedsReceive;

  /// No description provided for @fnthinkRemoteNeedsConsent.
  ///
  /// In zh, this message translates to:
  /// **'尚未通过同意确认：请前往「接收」页阅读说明并同意'**
  String get fnthinkRemoteNeedsConsent;

  /// No description provided for @fnthinkRemoteNeedsSwitch.
  ///
  /// In zh, this message translates to:
  /// **'远程执行默认关闭：请进入并开启'**
  String get fnthinkRemoteNeedsSwitch;

  /// No description provided for @testerSampleAppName.
  ///
  /// In zh, this message translates to:
  /// **'微信'**
  String get testerSampleAppName;

  /// No description provided for @testerSampleTitle.
  ///
  /// In zh, this message translates to:
  /// **'张三'**
  String get testerSampleTitle;

  /// No description provided for @testerSampleContent.
  ///
  /// In zh, this message translates to:
  /// **'在吗？'**
  String get testerSampleContent;

  /// No description provided for @errorWithDetail.
  ///
  /// In zh, this message translates to:
  /// **'出错了：{e}'**
  String errorWithDetail(String e);

  /// No description provided for @webhookTestTimeout.
  ///
  /// In zh, this message translates to:
  /// **'原生端在 {seconds} 秒内未返回测试结果'**
  String webhookTestTimeout(int seconds);

  /// No description provided for @testerRuleHitSummary.
  ///
  /// In zh, this message translates to:
  /// **'{name}（P{priority}）'**
  String testerRuleHitSummary(String name, int priority);

  /// No description provided for @deviceStateThresholdSummary.
  ///
  /// In zh, this message translates to:
  /// **'阈值 {value}%'**
  String deviceStateThresholdSummary(int value);

  /// No description provided for @updateCheckCdnBlocked.
  ///
  /// In zh, this message translates to:
  /// **'检查更新被 CDN 拦截（HTTP {code}），请稍后重试，或访问 GitHub Releases 手动下载最新版'**
  String updateCheckCdnBlocked(int code);

  /// No description provided for @updateCheckHttpStatus.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败：服务器返回 HTTP {code}'**
  String updateCheckHttpStatus(int code);

  /// No description provided for @inboxMarkAllRead.
  ///
  /// In zh, this message translates to:
  /// **'一键已读'**
  String get inboxMarkAllRead;

  /// No description provided for @inboxMarkReadAction.
  ///
  /// In zh, this message translates to:
  /// **'确认已读'**
  String get inboxMarkReadAction;

  /// No description provided for @inboxMarkAllConfirmMsg.
  ///
  /// In zh, this message translates to:
  /// **'将把收件档里的 {n} 条未读标为已读。'**
  String inboxMarkAllConfirmMsg(int n);

  /// No description provided for @inboxMarkReadDone.
  ///
  /// In zh, this message translates to:
  /// **'已标记 {n} 条为已读'**
  String inboxMarkReadDone(int n);

  /// No description provided for @fnthinkAppLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get fnthinkAppLabel;

  /// No description provided for @remoteReasonSendAccepted.
  ///
  /// In zh, this message translates to:
  /// **'服务器已受理（还不等于对方收到）'**
  String get remoteReasonSendAccepted;

  /// No description provided for @remoteReasonSendRejectedUnsigned.
  ///
  /// In zh, this message translates to:
  /// **'服务器没认下这台设备的签名（要重新登记或配对）'**
  String get remoteReasonSendRejectedUnsigned;

  /// No description provided for @remoteReasonSendRejectedCapability.
  ///
  /// In zh, this message translates to:
  /// **'身份已证明，但对端拒绝了这一步（回执不含更细的拒绝原因）'**
  String get remoteReasonSendRejectedCapability;

  /// No description provided for @remoteReasonSendReplayed.
  ///
  /// In zh, this message translates to:
  /// **'同一个 nonce 已经用过（重发要换一个 nonce）'**
  String get remoteReasonSendReplayed;

  /// No description provided for @remoteReasonSendNeedsCalibration.
  ///
  /// In zh, this message translates to:
  /// **'本机时间与服务器差得太多（先校准时间再重试）'**
  String get remoteReasonSendNeedsCalibration;

  /// No description provided for @remoteReasonSendRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'被服务器限流（按提示等一会再试）'**
  String get remoteReasonSendRateLimited;

  /// No description provided for @remoteReasonSendTransportError.
  ///
  /// In zh, this message translates to:
  /// **'没连上服务器（网络、代理或证书）—— 这一发什么都没发生'**
  String get remoteReasonSendTransportError;

  /// No description provided for @remoteReasonSendSigningUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'本机签不出名（Keystore 被拒或没有私钥）'**
  String get remoteReasonSendSigningUnavailable;

  /// No description provided for @remoteReasonSendPreconditionFailed.
  ///
  /// In zh, this message translates to:
  /// **'本机还没就绪（地址、契约或开关不完整）'**
  String get remoteReasonSendPreconditionFailed;

  /// No description provided for @remoteReasonSendBadInput.
  ///
  /// In zh, this message translates to:
  /// **'这一条本身发不出去（内容含签名字段分隔符，或类型不在词表）'**
  String get remoteReasonSendBadInput;

  /// No description provided for @remoteReasonSendUnparseable.
  ///
  /// In zh, this message translates to:
  /// **'服务器答了，但载荷看不懂（例如“已受理”却没有消息号）'**
  String get remoteReasonSendUnparseable;

  /// No description provided for @remoteReasonTsExpired.
  ///
  /// In zh, this message translates to:
  /// **'签名时间超出服务器的容差（先学到服务器时间再重签）'**
  String get remoteReasonTsExpired;

  /// No description provided for @remoteReasonNonceReplayed.
  ///
  /// In zh, this message translates to:
  /// **'nonce 撞上了服务端的去重窗口（换一个 nonce 重签）'**
  String get remoteReasonNonceReplayed;

  /// No description provided for @remoteReasonUnsignedOrUnknown.
  ///
  /// In zh, this message translates to:
  /// **'签名没被认下，或服务端没有这台设备'**
  String get remoteReasonUnsignedOrUnknown;

  /// No description provided for @remoteReasonAcceptedWithoutId.
  ///
  /// In zh, this message translates to:
  /// **'服务器说收下了，却没给消息号（这一条追不回来）'**
  String get remoteReasonAcceptedWithoutId;

  /// No description provided for @remoteReasonSigningFailed.
  ///
  /// In zh, this message translates to:
  /// **'本机签不出名（底层异常：{x}）'**
  String remoteReasonSigningFailed(String x);

  /// No description provided for @remoteReasonTransportFailed.
  ///
  /// In zh, this message translates to:
  /// **'没连上服务器（底层异常：{x}）—— 这一发什么都没发生'**
  String remoteReasonTransportFailed(String x);

  /// No description provided for @remoteReasonRateLimitFamily.
  ///
  /// In zh, this message translates to:
  /// **'被服务器限流（建议等待秒数：{x}）'**
  String remoteReasonRateLimitFamily(String x);

  /// No description provided for @remoteReasonCapabilityFamily.
  ///
  /// In zh, this message translates to:
  /// **'身份已证明，但这一步不被允许（服务端回执：{x}）'**
  String remoteReasonCapabilityFamily(String x);

  /// No description provided for @remoteReasonUnexpectedStatus.
  ///
  /// In zh, this message translates to:
  /// **'服务器回了一个本机没见过的状态码（{x}）'**
  String remoteReasonUnexpectedStatus(String x);

  /// No description provided for @remoteReasonBizFail.
  ///
  /// In zh, this message translates to:
  /// **'通道的业务性拒绝（重试不会成功；例如企微 errcode 非 0）'**
  String get remoteReasonBizFail;

  /// No description provided for @remoteReasonHttpFail.
  ///
  /// In zh, this message translates to:
  /// **'通道回了 HTTP 失败（会当场重试；仍失败则进入重放队列）'**
  String get remoteReasonHttpFail;

  /// No description provided for @remoteReasonNetworkFail.
  ///
  /// In zh, this message translates to:
  /// **'没能连上通道（会当场重试；仍失败则进入重放队列）'**
  String get remoteReasonNetworkFail;

  /// No description provided for @remoteReasonRateLimitedNative.
  ///
  /// In zh, this message translates to:
  /// **'通道限流（会按 Retry-After 等待后重试）'**
  String get remoteReasonRateLimitedNative;

  /// No description provided for @remoteReasonUnknownCode.
  ///
  /// In zh, this message translates to:
  /// **'这条我们还没写过说明（原文：{code}）'**
  String remoteReasonUnknownCode(String code);

  /// No description provided for @remoteReasonHelpTitle.
  ///
  /// In zh, this message translates to:
  /// **'此条报错说明'**
  String get remoteReasonHelpTitle;

  /// No description provided for @remoteReasonHelpShort.
  ///
  /// In zh, this message translates to:
  /// **'报错说明与常见原因'**
  String get remoteReasonHelpShort;

  /// No description provided for @remoteReasonHelpIntro.
  ///
  /// In zh, this message translates to:
  /// **'下面只说明当前这一条报错码；没有写过的码会连同原文一起显示，并提示反馈开发者。'**
  String get remoteReasonHelpIntro;

  /// No description provided for @remoteReasonMissSeen.
  ///
  /// In zh, this message translates to:
  /// **'本页有 {n} 条理由本机还没写过说明（原文见各行）。'**
  String remoteReasonMissSeen(int n);

  /// No description provided for @whatsNewTitle.
  ///
  /// In zh, this message translates to:
  /// **'本次更新的内容'**
  String get whatsNewTitle;

  /// No description provided for @whatsNewEntry.
  ///
  /// In zh, this message translates to:
  /// **'更新内容'**
  String get whatsNewEntry;

  /// No description provided for @whatsNewEntryDesc.
  ///
  /// In zh, this message translates to:
  /// **'查看本次更新带来的变化'**
  String get whatsNewEntryDesc;

  /// No description provided for @whatsNewEntryEmpty.
  ///
  /// In zh, this message translates to:
  /// **'本机没有这一版的更新内容记录（侧载安装、或不是通过应用内更新升级的，不会有这份记录）。'**
  String get whatsNewEntryEmpty;

  /// No description provided for @remoteReasonStageSend.
  ///
  /// In zh, this message translates to:
  /// **'发送链路'**
  String get remoteReasonStageSend;

  /// No description provided for @remoteReasonStageReceive.
  ///
  /// In zh, this message translates to:
  /// **'本机接收判定'**
  String get remoteReasonStageReceive;

  /// No description provided for @remoteReasonStageDecision.
  ///
  /// In zh, this message translates to:
  /// **'对端配对与授权判定'**
  String get remoteReasonStageDecision;

  /// No description provided for @remoteReasonStageAuth.
  ///
  /// In zh, this message translates to:
  /// **'凭据校验'**
  String get remoteReasonStageAuth;

  /// No description provided for @remoteReasonStageExecute.
  ///
  /// In zh, this message translates to:
  /// **'目标机执行'**
  String get remoteReasonStageExecute;

  /// No description provided for @remoteReasonStageReport.
  ///
  /// In zh, this message translates to:
  /// **'结果回传'**
  String get remoteReasonStageReport;

  /// No description provided for @remoteReasonStageDelivery.
  ///
  /// In zh, this message translates to:
  /// **'送达与回执'**
  String get remoteReasonStageDelivery;

  /// No description provided for @remoteReasonStageState.
  ///
  /// In zh, this message translates to:
  /// **'状态机与历史'**
  String get remoteReasonStageState;

  /// No description provided for @remoteReasonStageUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知环节'**
  String get remoteReasonStageUnknown;

  /// No description provided for @remoteReasonAdviceRemoteSettings.
  ///
  /// In zh, this message translates to:
  /// **'到本机「远程控制 → 远程执行设置」核对远程执行总开关、本机通知触发与可触发的应用清单。'**
  String get remoteReasonAdviceRemoteSettings;

  /// No description provided for @remoteReasonAdvicePairing.
  ///
  /// In zh, this message translates to:
  /// **'到「设备配对」确认这台设备仍在名单里，并在对端设备详情核对档位与逐项授权；必要时重新配对。'**
  String get remoteReasonAdvicePairing;

  /// No description provided for @remoteReasonAdviceArgument.
  ///
  /// In zh, this message translates to:
  /// **'回到发送页按动作要求重新选择或填写参数后重发。'**
  String get remoteReasonAdviceArgument;

  /// No description provided for @remoteReasonAdviceCredential.
  ///
  /// In zh, this message translates to:
  /// **'到本机「远程控制 → 远程执行设置」核对或重新生成高级密钥或 TOTP 种子，再把新值带上重发。'**
  String get remoteReasonAdviceCredential;

  /// No description provided for @remoteReasonAdviceCredentialMode.
  ///
  /// In zh, this message translates to:
  /// **'改用协议列出的凭据方式；若两端版本不一致，先升级两端应用再重试。'**
  String get remoteReasonAdviceCredentialMode;

  /// No description provided for @remoteReasonAdviceVersion.
  ///
  /// In zh, this message translates to:
  /// **'两端协议版本或动作词表不一致；升级两端应用后重试。'**
  String get remoteReasonAdviceVersion;

  /// No description provided for @remoteReasonAdviceState.
  ///
  /// In zh, this message translates to:
  /// **'这条记录已经走到终态或不允许再迁移；回到远程历史确认状态，不要重复操作。'**
  String get remoteReasonAdviceState;

  /// No description provided for @remoteReasonAdviceRetry.
  ///
  /// In zh, this message translates to:
  /// **'稍等片刻后重发；若仍失败，检查本机网络与服务地址。'**
  String get remoteReasonAdviceRetry;

  /// No description provided for @remoteReasonAdviceConnection.
  ///
  /// In zh, this message translates to:
  /// **'检查本机网络与「幻念推送」里的服务地址，确认服务器可达后重试。'**
  String get remoteReasonAdviceConnection;

  /// No description provided for @remoteReasonAdviceCalibration.
  ///
  /// In zh, this message translates to:
  /// **'先校准本机时间，或在「幻念推送」里执行一次「立即收取」，再重试。'**
  String get remoteReasonAdviceCalibration;

  /// No description provided for @remoteReasonAdviceSigning.
  ///
  /// In zh, this message translates to:
  /// **'到「幻念推送」检查本机身份与凭据是否正常；身份重置或凭据损坏后需要重新配对。'**
  String get remoteReasonAdviceSigning;

  /// No description provided for @remoteReasonAdviceReceipt.
  ///
  /// In zh, this message translates to:
  /// **'到远程历史查看这一条的后续回执；状态未知时不要连续重发，稍后再查一次。'**
  String get remoteReasonAdviceReceipt;

  /// No description provided for @remoteReasonAdviceCancelled.
  ///
  /// In zh, this message translates to:
  /// **'这条已被撤销，不需要再处理；如仍需要执行，请重新发一条。'**
  String get remoteReasonAdviceCancelled;

  /// No description provided for @remoteReasonAdviceExecution.
  ///
  /// In zh, this message translates to:
  /// **'到对端设备确认该动作依赖的系统权限、功能开关与前台状态（定位/拍照等后台可能被系统拦下）后再重发。'**
  String get remoteReasonAdviceExecution;

  /// No description provided for @remoteReasonAdviceLocalData.
  ///
  /// In zh, this message translates to:
  /// **'到对端设备确认对应功能/读取开关已打开、所需权限已授予（位置、拍照、通话记录、通讯录在「远程控制 → 可被远程读取的内容」）后再重发。'**
  String get remoteReasonAdviceLocalData;

  /// No description provided for @remoteReasonAdviceChannel.
  ///
  /// In zh, this message translates to:
  /// **'到对端设备确认这条通道存在且启用，再核对通道号后重发。'**
  String get remoteReasonAdviceChannel;

  /// No description provided for @remoteReasonAdviceConfirm.
  ///
  /// In zh, this message translates to:
  /// **'在对端设备当场确认这一次指令，再查看后续回执。'**
  String get remoteReasonAdviceConfirm;

  /// No description provided for @remoteReasonAdviceDelivery.
  ///
  /// In zh, this message translates to:
  /// **'到远程历史查看这条的后续回执；若是结果报告失败，可在对端确认权限后重新执行。'**
  String get remoteReasonAdviceDelivery;

  /// No description provided for @remoteReasonAdviceEndpoint.
  ///
  /// In zh, this message translates to:
  /// **'到本机「幻念推送 → 接入端点」核对 Webhook 地址与口令，确认是本机服务认可的端点后再重发。'**
  String get remoteReasonAdviceEndpoint;

  /// No description provided for @remoteReasonAdvicePrecondition.
  ///
  /// In zh, this message translates to:
  /// **'核对本机服务地址、接入端点与协议资源是否就绪后再重试。'**
  String get remoteReasonAdvicePrecondition;

  /// No description provided for @remoteReasonAdviceFeedback.
  ///
  /// In zh, this message translates to:
  /// **'请把原始码反馈给开发者；同时可先核对对端设备状态与网络后重试一次。'**
  String get remoteReasonAdviceFeedback;

  /// No description provided for @remoteReasonSendUnpaired.
  ///
  /// In zh, this message translates to:
  /// **'本机配对名单里没有这台设备（可能已在任一端撤销配对）'**
  String get remoteReasonSendUnpaired;

  /// No description provided for @remoteReasonSendRejectedOther.
  ///
  /// In zh, this message translates to:
  /// **'对端拒绝了这一步，本机看不到更细的拒绝原因'**
  String get remoteReasonSendRejectedOther;

  /// No description provided for @remoteReasonSendLevelInsufficient.
  ///
  /// In zh, this message translates to:
  /// **'本机记录的对端档位低于本次要用的 {x}'**
  String remoteReasonSendLevelInsufficient(String x);

  /// No description provided for @remoteReasonSendItemNotGranted.
  ///
  /// In zh, this message translates to:
  /// **'对端未逐项授权这一项，或已撤销配对：{x}'**
  String remoteReasonSendItemNotGranted(String x);

  /// No description provided for @remoteReasonSendUnknownItem.
  ///
  /// In zh, this message translates to:
  /// **'动作不在本机协议词表里：{x}'**
  String remoteReasonSendUnknownItem(String x);

  /// No description provided for @remoteReasonNotEndpointTarget.
  ///
  /// In zh, this message translates to:
  /// **'这条 Webhook 地址不是本机服务认可的接入端点'**
  String get remoteReasonNotEndpointTarget;

  /// No description provided for @remoteReasonContractUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'读不到协议契约，无法确认这一步是否允许'**
  String get remoteReasonContractUnavailable;

  /// No description provided for @remoteReasonEndpointHttp.
  ///
  /// In zh, this message translates to:
  /// **'接入端点返回 HTTP {x}'**
  String remoteReasonEndpointHttp(String x);

  /// No description provided for @remoteReasonEndpointRejected.
  ///
  /// In zh, this message translates to:
  /// **'接入端点拒绝了这条消息（口令不对或没有权限）'**
  String get remoteReasonEndpointRejected;

  /// No description provided for @remoteReasonHelpStageLine.
  ///
  /// In zh, this message translates to:
  /// **'发生环节：{stage}'**
  String remoteReasonHelpStageLine(String stage);

  /// No description provided for @remoteReasonHelpCauseLine.
  ///
  /// In zh, this message translates to:
  /// **'具体原因：{cause}'**
  String remoteReasonHelpCauseLine(String cause);

  /// No description provided for @remoteReasonHelpNextLine.
  ///
  /// In zh, this message translates to:
  /// **'下一步：{next}'**
  String remoteReasonHelpNextLine(String next);

  /// No description provided for @remoteReasonHelpCodeLine.
  ///
  /// In zh, this message translates to:
  /// **'原始码：{code}'**
  String remoteReasonHelpCodeLine(String code);

  /// No description provided for @remoteSelfCheckTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送前自检'**
  String get remoteSelfCheckTitle;

  /// No description provided for @remoteSelfCheckShort.
  ///
  /// In zh, this message translates to:
  /// **'检查本机能看到的前置；问题会写清去哪修，能跳的给按钮。'**
  String get remoteSelfCheckShort;

  /// No description provided for @remoteSelfCheckRun.
  ///
  /// In zh, this message translates to:
  /// **'运行自检'**
  String get remoteSelfCheckRun;

  /// No description provided for @remoteSelfCheckRerun.
  ///
  /// In zh, this message translates to:
  /// **'重新检查'**
  String get remoteSelfCheckRerun;

  /// No description provided for @remoteSelfCheckRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在检查…'**
  String get remoteSelfCheckRunning;

  /// No description provided for @remoteSelfCheckReceiveTitle.
  ///
  /// In zh, this message translates to:
  /// **'本机接收开关'**
  String get remoteSelfCheckReceiveTitle;

  /// No description provided for @remoteSelfCheckReceiveOn.
  ///
  /// In zh, this message translates to:
  /// **'本机接收总开关已开。'**
  String get remoteSelfCheckReceiveOn;

  /// No description provided for @remoteSelfCheckReceiveOff.
  ///
  /// In zh, this message translates to:
  /// **'本机接收总开关关着：不挡这一发发出，但之后收不到对端回执。'**
  String get remoteSelfCheckReceiveOff;

  /// No description provided for @remoteSelfCheckConsentTitle.
  ///
  /// In zh, this message translates to:
  /// **'中转同意'**
  String get remoteSelfCheckConsentTitle;

  /// No description provided for @remoteSelfCheckConsentOn.
  ///
  /// In zh, this message translates to:
  /// **'已同意通知内容经服务器中转。'**
  String get remoteSelfCheckConsentOn;

  /// No description provided for @remoteSelfCheckConsentOff.
  ///
  /// In zh, this message translates to:
  /// **'尚未同意通知内容经服务器中转；不先同意就无法发送。'**
  String get remoteSelfCheckConsentOff;

  /// No description provided for @remoteSelfCheckRemoteSwitchTitle.
  ///
  /// In zh, this message translates to:
  /// **'远程执行总开关'**
  String get remoteSelfCheckRemoteSwitchTitle;

  /// No description provided for @remoteSelfCheckRemoteSwitchOn.
  ///
  /// In zh, this message translates to:
  /// **'本机远程执行总开关已开。'**
  String get remoteSelfCheckRemoteSwitchOn;

  /// No description provided for @remoteSelfCheckRemoteSwitchOff.
  ///
  /// In zh, this message translates to:
  /// **'本机远程执行总开关关着：不影响本机发出指令，但别人无法指挥这台设备。'**
  String get remoteSelfCheckRemoteSwitchOff;

  /// No description provided for @remoteSelfCheckLocalTriggerTitle.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发与应用白名单'**
  String get remoteSelfCheckLocalTriggerTitle;

  /// No description provided for @remoteSelfCheckLocalTriggerOff.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发关着：应用通知不会成为指令来源（不影响本页发送）。'**
  String get remoteSelfCheckLocalTriggerOff;

  /// No description provided for @remoteSelfCheckLocalTriggerEmpty.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发开着，但允许名单为空，等于没有应用能触发。'**
  String get remoteSelfCheckLocalTriggerEmpty;

  /// No description provided for @remoteSelfCheckLocalTriggerOn.
  ///
  /// In zh, this message translates to:
  /// **'本机通知触发已配置（清单 {count} 项）。'**
  String remoteSelfCheckLocalTriggerOn(int count);

  /// No description provided for @remoteSelfCheckPairingTitle.
  ///
  /// In zh, this message translates to:
  /// **'配对关系与档位'**
  String get remoteSelfCheckPairingTitle;

  /// No description provided for @remoteSelfCheckNoPeer.
  ///
  /// In zh, this message translates to:
  /// **'尚未选择目标设备；请先在「设备配对」选择或完成配对。'**
  String get remoteSelfCheckNoPeer;

  /// No description provided for @remoteSelfCheckPeerMissing.
  ///
  /// In zh, this message translates to:
  /// **'本机配对名单里没有这台设备，可能已在任一端撤销配对。'**
  String get remoteSelfCheckPeerMissing;

  /// No description provided for @remoteSelfCheckLevelUnknown.
  ///
  /// In zh, this message translates to:
  /// **'所选档位不在协议词表里，请重新选择档位。'**
  String get remoteSelfCheckLevelUnknown;

  /// No description provided for @remoteSelfCheckLevelTooHigh.
  ///
  /// In zh, this message translates to:
  /// **'本机记录的对端档位是 {peerLevel}，低于本次要用的 {level}；请在对端设备详情确认或提高授权。'**
  String remoteSelfCheckLevelTooHigh(String peerLevel, String level);

  /// No description provided for @remoteSelfCheckPairingOk.
  ///
  /// In zh, this message translates to:
  /// **'已选中 {peer}，本次档位 {level} 在本机记录范围内。'**
  String remoteSelfCheckPairingOk(String peer, String level);

  /// No description provided for @remoteSelfCheckItemTitle.
  ///
  /// In zh, this message translates to:
  /// **'动作选择'**
  String get remoteSelfCheckItemTitle;

  /// No description provided for @remoteSelfCheckItemUnknown.
  ///
  /// In zh, this message translates to:
  /// **'动作不在本机协议词表里：{item}'**
  String remoteSelfCheckItemUnknown(String item);

  /// No description provided for @remoteSelfCheckCredentialTitle.
  ///
  /// In zh, this message translates to:
  /// **'凭据要求'**
  String get remoteSelfCheckCredentialTitle;

  /// No description provided for @remoteSelfCheckCredentialNeededMissing.
  ///
  /// In zh, this message translates to:
  /// **'这一档必须带高级密钥或二步验证码；当前两项都没填。'**
  String get remoteSelfCheckCredentialNeededMissing;

  /// No description provided for @remoteSelfCheckCredentialNeededOk.
  ///
  /// In zh, this message translates to:
  /// **'这一档要求凭据，已填写；对端还需配置对应的密钥或 TOTP 种子。'**
  String get remoteSelfCheckCredentialNeededOk;

  /// No description provided for @remoteSelfCheckCredentialOptionalEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这一档不强制凭据；如对端已设凭据，请按对端要求填写。'**
  String get remoteSelfCheckCredentialOptionalEmpty;

  /// No description provided for @remoteSelfCheckCredentialOptionalOk.
  ///
  /// In zh, this message translates to:
  /// **'已填写凭据；这一档不强制要求。'**
  String get remoteSelfCheckCredentialOptionalOk;

  /// No description provided for @remoteSelfCheckPresenceTitle.
  ///
  /// In zh, this message translates to:
  /// **'对端在线状态'**
  String get remoteSelfCheckPresenceTitle;

  /// No description provided for @remoteSelfCheckPresenceOnline.
  ///
  /// In zh, this message translates to:
  /// **'对端在线。'**
  String get remoteSelfCheckPresenceOnline;

  /// No description provided for @remoteSelfCheckPresenceOffline.
  ///
  /// In zh, this message translates to:
  /// **'对端当前离线。'**
  String get remoteSelfCheckPresenceOffline;

  /// No description provided for @remoteSelfCheckPresenceUnknown.
  ///
  /// In zh, this message translates to:
  /// **'对端没有共享在线状态。'**
  String get remoteSelfCheckPresenceUnknown;

  /// No description provided for @remoteSelfCheckPresenceUnread.
  ///
  /// In zh, this message translates to:
  /// **'这次没读到对端在线状态。'**
  String get remoteSelfCheckPresenceUnread;

  /// No description provided for @remoteSelfCheckStillSendable.
  ///
  /// In zh, this message translates to:
  /// **'仍可发送，未送达部分会在服务端排队或留待回执确认。'**
  String get remoteSelfCheckStillSendable;

  /// No description provided for @remoteSelfCheckTargetPermTitle.
  ///
  /// In zh, this message translates to:
  /// **'目标机所需权限'**
  String get remoteSelfCheckTargetPermTitle;

  /// No description provided for @remoteSelfCheckTargetPermUnknown.
  ///
  /// In zh, this message translates to:
  /// **'协议不提供目标机权限读数：请到对端设备确认动作依赖的系统权限、功能开关与凭据要求。'**
  String get remoteSelfCheckTargetPermUnknown;

  /// No description provided for @remoteSelfCheckFixReceive.
  ///
  /// In zh, this message translates to:
  /// **'去接收设置'**
  String get remoteSelfCheckFixReceive;

  /// No description provided for @remoteSelfCheckFixConsent.
  ///
  /// In zh, this message translates to:
  /// **'去同意'**
  String get remoteSelfCheckFixConsent;

  /// No description provided for @remoteSelfCheckFixRemote.
  ///
  /// In zh, this message translates to:
  /// **'去远程控制设置'**
  String get remoteSelfCheckFixRemote;

  /// No description provided for @remoteSelfCheckFixLocalTrigger.
  ///
  /// In zh, this message translates to:
  /// **'去通知触发设置'**
  String get remoteSelfCheckFixLocalTrigger;

  /// No description provided for @remoteSelfCheckFixWhitelist.
  ///
  /// In zh, this message translates to:
  /// **'去配置白名单'**
  String get remoteSelfCheckFixWhitelist;

  /// No description provided for @remoteSelfCheckFixPeers.
  ///
  /// In zh, this message translates to:
  /// **'去设备配对'**
  String get remoteSelfCheckFixPeers;

  /// No description provided for @remoteSelfCheckFixPeerDetail.
  ///
  /// In zh, this message translates to:
  /// **'查看对端详情'**
  String get remoteSelfCheckFixPeerDetail;

  /// No description provided for @fnthinkGrantLevelL1Title.
  ///
  /// In zh, this message translates to:
  /// **'L1 · 消息与基础状态'**
  String get fnthinkGrantLevelL1Title;

  /// No description provided for @fnthinkGrantLevelL1Desc.
  ///
  /// In zh, this message translates to:
  /// **'配对即有：可接收纯文本通知，并只读查询电量、温度、信号、网络、设备信息与存储；不执行动作、不修改设置。'**
  String get fnthinkGrantLevelL1Desc;

  /// No description provided for @fnthinkGrantLevelL1Items.
  ///
  /// In zh, this message translates to:
  /// **'包含：{items}'**
  String fnthinkGrantLevelL1Items(String items);

  /// No description provided for @fnthinkGrantLevelL2Title.
  ///
  /// In zh, this message translates to:
  /// **'L2 · 应用动作'**
  String get fnthinkGrantLevelL2Title;

  /// No description provided for @fnthinkGrantLevelL2Desc.
  ///
  /// In zh, this message translates to:
  /// **'逐项开启；只有勾选并保存的项才会被允许执行。'**
  String get fnthinkGrantLevelL2Desc;

  /// No description provided for @fnthinkGrantLevelL3Title.
  ///
  /// In zh, this message translates to:
  /// **'L3 · 系统设置'**
  String get fnthinkGrantLevelL3Title;

  /// No description provided for @fnthinkGrantLevelL3Desc.
  ///
  /// In zh, this message translates to:
  /// **'默认全关、逐项开启；每次执行都需要本机确认，并携带凭据。'**
  String get fnthinkGrantLevelL3Desc;

  /// No description provided for @fnthinkReportTitleDeviceState.
  ///
  /// In zh, this message translates to:
  /// **'设备信息回传'**
  String get fnthinkReportTitleDeviceState;

  /// No description provided for @fnthinkReportTitleBattery.
  ///
  /// In zh, this message translates to:
  /// **'电量回传'**
  String get fnthinkReportTitleBattery;

  /// No description provided for @fnthinkReportTitleTemperature.
  ///
  /// In zh, this message translates to:
  /// **'温度回传'**
  String get fnthinkReportTitleTemperature;

  /// No description provided for @fnthinkReportTitleSignal.
  ///
  /// In zh, this message translates to:
  /// **'信号状态回传'**
  String get fnthinkReportTitleSignal;

  /// No description provided for @fnthinkReportTitleNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络状态回传'**
  String get fnthinkReportTitleNetwork;

  /// No description provided for @fnthinkReportTitleStorage.
  ///
  /// In zh, this message translates to:
  /// **'存储与内存回传'**
  String get fnthinkReportTitleStorage;

  /// No description provided for @fnthinkReportSignalCellular.
  ///
  /// In zh, this message translates to:
  /// **'蜂窝信号'**
  String get fnthinkReportSignalCellular;

  /// No description provided for @fnthinkReportSignalWifi.
  ///
  /// In zh, this message translates to:
  /// **'Wi-Fi 信号'**
  String get fnthinkReportSignalWifi;

  /// No description provided for @fnthinkReportSignalValue.
  ///
  /// In zh, this message translates to:
  /// **'{dbm} dBm（{level} 格）'**
  String fnthinkReportSignalValue(int dbm, int level);

  /// No description provided for @fnthinkReportNetworkValidated.
  ///
  /// In zh, this message translates to:
  /// **'互联网连通验证'**
  String get fnthinkReportNetworkValidated;

  /// No description provided for @fnthinkReportNetworkYes.
  ///
  /// In zh, this message translates to:
  /// **'通过'**
  String get fnthinkReportNetworkYes;

  /// No description provided for @fnthinkReportNetworkNo.
  ///
  /// In zh, this message translates to:
  /// **'未通过'**
  String get fnthinkReportNetworkNo;

  /// No description provided for @fnthinkReportNetworkMetered.
  ///
  /// In zh, this message translates to:
  /// **'按流量计费'**
  String get fnthinkReportNetworkMetered;

  /// No description provided for @fnthinkReportNetworkMeteredYes.
  ///
  /// In zh, this message translates to:
  /// **'是'**
  String get fnthinkReportNetworkMeteredYes;

  /// No description provided for @fnthinkReportNetworkMeteredNo.
  ///
  /// In zh, this message translates to:
  /// **'否'**
  String get fnthinkReportNetworkMeteredNo;

  /// No description provided for @fnthinkReportNetworkDown.
  ///
  /// In zh, this message translates to:
  /// **'下行带宽'**
  String get fnthinkReportNetworkDown;

  /// No description provided for @fnthinkReportNetworkUp.
  ///
  /// In zh, this message translates to:
  /// **'上行带宽'**
  String get fnthinkReportNetworkUp;

  /// No description provided for @fnthinkReportKbps.
  ///
  /// In zh, this message translates to:
  /// **'{kbps} kbps'**
  String fnthinkReportKbps(int kbps);

  /// No description provided for @fnthinkReportTitleNotifications.
  ///
  /// In zh, this message translates to:
  /// **'通知记录回传'**
  String get fnthinkReportTitleNotifications;

  /// No description provided for @fnthinkReportTitleSms.
  ///
  /// In zh, this message translates to:
  /// **'短信搜索回传'**
  String get fnthinkReportTitleSms;

  /// No description provided for @fnthinkReportTitleCalls.
  ///
  /// In zh, this message translates to:
  /// **'通话记录回传'**
  String get fnthinkReportTitleCalls;

  /// No description provided for @fnthinkReportTitleContacts.
  ///
  /// In zh, this message translates to:
  /// **'通讯录搜索回传'**
  String get fnthinkReportTitleContacts;

  /// No description provided for @fnthinkReportTitleLocation.
  ///
  /// In zh, this message translates to:
  /// **'当前位置回传'**
  String get fnthinkReportTitleLocation;

  /// No description provided for @fnthinkReportTitleCamera.
  ///
  /// In zh, this message translates to:
  /// **'拍照回传'**
  String get fnthinkReportTitleCamera;

  /// No description provided for @fnthinkReportLine.
  ///
  /// In zh, this message translates to:
  /// **'{label}：{value}'**
  String fnthinkReportLine(String label, String value);

  /// No description provided for @fnthinkReportLocationLat.
  ///
  /// In zh, this message translates to:
  /// **'纬度'**
  String get fnthinkReportLocationLat;

  /// No description provided for @fnthinkReportLocationLon.
  ///
  /// In zh, this message translates to:
  /// **'经度'**
  String get fnthinkReportLocationLon;

  /// No description provided for @fnthinkReportLocationAltitude.
  ///
  /// In zh, this message translates to:
  /// **'高度'**
  String get fnthinkReportLocationAltitude;

  /// No description provided for @fnthinkReportLocationAltitudeValue.
  ///
  /// In zh, this message translates to:
  /// **'{value} 米'**
  String fnthinkReportLocationAltitudeValue(String value);

  /// No description provided for @fnthinkReportLocationAccuracy.
  ///
  /// In zh, this message translates to:
  /// **'精度'**
  String get fnthinkReportLocationAccuracy;

  /// No description provided for @fnthinkReportLocationAccuracyValue.
  ///
  /// In zh, this message translates to:
  /// **'±{value} 米'**
  String fnthinkReportLocationAccuracyValue(String value);

  /// No description provided for @fnthinkReportLocationAddress.
  ///
  /// In zh, this message translates to:
  /// **'地址'**
  String get fnthinkReportLocationAddress;

  /// No description provided for @fnthinkReportLocationProvider.
  ///
  /// In zh, this message translates to:
  /// **'定位来源'**
  String get fnthinkReportLocationProvider;

  /// No description provided for @fnthinkReportLocationProviderNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络定位'**
  String get fnthinkReportLocationProviderNetwork;

  /// No description provided for @fnthinkReportLocationProviderPassive.
  ///
  /// In zh, this message translates to:
  /// **'被动定位'**
  String get fnthinkReportLocationProviderPassive;

  /// No description provided for @fnthinkReportLocationProviderFused.
  ///
  /// In zh, this message translates to:
  /// **'融合定位'**
  String get fnthinkReportLocationProviderFused;

  /// No description provided for @fnthinkReportLocationTime.
  ///
  /// In zh, this message translates to:
  /// **'定位时间'**
  String get fnthinkReportLocationTime;

  /// No description provided for @fnthinkReportLocationLive.
  ///
  /// In zh, this message translates to:
  /// **'定位方式'**
  String get fnthinkReportLocationLive;

  /// No description provided for @fnthinkReportLocationLiveCurrent.
  ///
  /// In zh, this message translates to:
  /// **'收到指令后实时定位'**
  String get fnthinkReportLocationLiveCurrent;

  /// No description provided for @fnthinkReportLocationLiveLastKnown.
  ///
  /// In zh, this message translates to:
  /// **'最近一次已知定位（实时定位未取得）'**
  String get fnthinkReportLocationLiveLastKnown;

  /// No description provided for @fnthinkReportLocationUnavailableValue.
  ///
  /// In zh, this message translates to:
  /// **'未提供'**
  String get fnthinkReportLocationUnavailableValue;

  /// No description provided for @moduleGuideLabel.
  ///
  /// In zh, this message translates to:
  /// **'使用引导'**
  String get moduleGuideLabel;

  /// No description provided for @moduleGuideWhat.
  ///
  /// In zh, this message translates to:
  /// **'做什么'**
  String get moduleGuideWhat;

  /// No description provided for @moduleGuideSteps.
  ///
  /// In zh, this message translates to:
  /// **'关键步骤'**
  String get moduleGuideSteps;

  /// No description provided for @moduleGuideNote.
  ///
  /// In zh, this message translates to:
  /// **'注意与下一步'**
  String get moduleGuideNote;

  /// No description provided for @moduleGuideOpen.
  ///
  /// In zh, this message translates to:
  /// **'查看引导'**
  String get moduleGuideOpen;

  /// No description provided for @moduleGuideDismiss.
  ///
  /// In zh, this message translates to:
  /// **'知道了'**
  String get moduleGuideDismiss;

  /// No description provided for @moduleGuideNoMore.
  ///
  /// In zh, this message translates to:
  /// **'不再提示'**
  String get moduleGuideNoMore;

  /// No description provided for @moduleGuideButtonTooltip.
  ///
  /// In zh, this message translates to:
  /// **'查看本页使用引导'**
  String get moduleGuideButtonTooltip;

  /// No description provided for @moduleGuideRulesWhat.
  ///
  /// In zh, this message translates to:
  /// **'用规则约束决定哪些通知需要转发，以及满足条件后执行什么动作。'**
  String get moduleGuideRulesWhat;

  /// No description provided for @moduleGuideChannelsTitle.
  ///
  /// In zh, this message translates to:
  /// **'通道与通道状态导览'**
  String get moduleGuideChannelsTitle;

  /// No description provided for @moduleGuideChannelsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在「更多 → 通道」或通知引擎里添加并启用 webhook、自建应用、邮件或幻念通道。\n2. 在通道状态页点「主备设置」，为每条通道选择主通道、备用或不参与。\n3. 下拉刷新重探健康状态，或点「全链路自检」逐条真发测试；手动验证成功后会按通道重置连续失败计数。'**
  String get moduleGuideChannelsSteps;

  /// No description provided for @moduleGuideHomeTitle.
  ///
  /// In zh, this message translates to:
  /// **'首页导览'**
  String get moduleGuideHomeTitle;

  /// No description provided for @moduleGuideHomeWhat.
  ///
  /// In zh, this message translates to:
  /// **'这里集中显示监听与推送状态：大圆按钮一键启停，下方是当前通道与状态摘要。'**
  String get moduleGuideHomeWhat;

  /// No description provided for @moduleGuideHomeSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 确认通知读取权限后，点大圆开启监听与推送。\n2. 看「当前推送通道」核对已启用通道与健康状态。\n3. 点通道卡进入通道状态页，查看探测结果与主备设置。'**
  String get moduleGuideHomeSteps;

  /// No description provided for @moduleGuideHomeNote.
  ///
  /// In zh, this message translates to:
  /// **'停止监听不会删除配置；一直不转发时先检查通道状态、权限与保活，再点通道状态页的「全链路自检」。'**
  String get moduleGuideHomeNote;

  /// No description provided for @moduleGuideHistoryTitle.
  ///
  /// In zh, this message translates to:
  /// **'通知历史导览'**
  String get moduleGuideHistoryTitle;

  /// No description provided for @moduleGuideHistoryWhat.
  ///
  /// In zh, this message translates to:
  /// **'这里按接收、发送与全部方向查看转发记录，支持搜索、筛选与批量操作。'**
  String get moduleGuideHistoryWhat;

  /// No description provided for @moduleGuideHistorySteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在顶部搜索框输入关键词，或用右上角筛选按钮按时间与应用过滤。\n2. 左右滑动或点方向芯片切换「已接收 / 已发送 / 全部」。\n3. 点开一条看详情与送达结果；长按或进入多选后可批量补推、标记或删除。'**
  String get moduleGuideHistorySteps;

  /// No description provided for @moduleGuideHistoryNote.
  ///
  /// In zh, this message translates to:
  /// **'删除或清理历史不会影响通道配置；补推只针对已保存的记录重新发送。'**
  String get moduleGuideHistoryNote;

  /// No description provided for @moduleGuideAppFilterTitle.
  ///
  /// In zh, this message translates to:
  /// **'应用过滤导览'**
  String get moduleGuideAppFilterTitle;

  /// No description provided for @moduleGuideAppFilterWhat.
  ///
  /// In zh, this message translates to:
  /// **'选择哪些应用的通知参与转发：可以只转发选中应用，或屏蔽选中应用。'**
  String get moduleGuideAppFilterWhat;

  /// No description provided for @moduleGuideAppFilterSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在顶部选择「仅转发选中应用」或「屏蔽选中应用」。\n2. 搜索应用，或用快捷分组、全选与反选勾选名单。\n3. 点右上角「完成」保存并返回；列表有变化时点刷新按钮重读应用。'**
  String get moduleGuideAppFilterSteps;

  /// No description provided for @moduleGuideAppFilterNote.
  ///
  /// In zh, this message translates to:
  /// **'白名单模式下未选中的应用会被跳过；系统应用默认隐藏，可手动打开显示后再选。'**
  String get moduleGuideAppFilterNote;

  /// No description provided for @moduleGuideKeywordsTitle.
  ///
  /// In zh, this message translates to:
  /// **'关键词过滤导览'**
  String get moduleGuideKeywordsTitle;

  /// No description provided for @moduleGuideKeywordsWhat.
  ///
  /// In zh, this message translates to:
  /// **'设置关键词白名单与黑名单，对通知文本进行保留或排除。'**
  String get moduleGuideKeywordsWhat;

  /// No description provided for @moduleGuideKeywordsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在「白名单」或「黑名单」分页输入关键词，可一次添加多个。\n2. 点添加并检查词条列表；不需要的词条左滑或删除。\n3. 最后点右上角「保存」应用并返回。'**
  String get moduleGuideKeywordsSteps;

  /// No description provided for @moduleGuideKeywordsNote.
  ///
  /// In zh, this message translates to:
  /// **'关键词只做文本匹配，不替代应用过滤和规则约束；保存后新通知才会按新名单判断。'**
  String get moduleGuideKeywordsNote;

  /// No description provided for @moduleGuidePermissionsTitle.
  ///
  /// In zh, this message translates to:
  /// **'权限与保活导览'**
  String get moduleGuidePermissionsTitle;

  /// No description provided for @moduleGuidePermissionsWhat.
  ///
  /// In zh, this message translates to:
  /// **'集中检查并申请通知读取、通知显示、电池优化与厂商后台保活权限。'**
  String get moduleGuidePermissionsWhat;

  /// No description provided for @moduleGuidePermissionsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 先处理「基础权限」里未开启的项，按提示跳转系统设置。\n2. 按机型查看保活引导，逐一完成自启动、后台运行与电池白名单设置。\n3. 回到本页下拉刷新，确认各项显示「已开启」。'**
  String get moduleGuidePermissionsSteps;

  /// No description provided for @moduleGuidePermissionsNote.
  ///
  /// In zh, this message translates to:
  /// **'权限被系统回收后服务可能停止监听；升级或重启手机后建议回来复查一次。'**
  String get moduleGuidePermissionsNote;

  /// No description provided for @moduleGuideEngineHubTitle.
  ///
  /// In zh, this message translates to:
  /// **'通知引擎导览'**
  String get moduleGuideEngineHubTitle;

  /// No description provided for @moduleGuideEngineHubWhat.
  ///
  /// In zh, this message translates to:
  /// **'这里是设备状态告警与幻念推送的统一入口，管理电量、温度、设备状态与幻念相关页面。'**
  String get moduleGuideEngineHubWhat;

  /// No description provided for @moduleGuideEngineHubSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在电量、温度、设备状态卡片里设置提醒开关与阈值规则。\n2. 在幻念推送分组里进入接收设置、设备配对、通道、远程控制与接入端点。\n3. 用分组顶部的总开关决定设备状态告警是否受关键词约束。'**
  String get moduleGuideEngineHubSteps;

  /// No description provided for @moduleGuideEngineHubNote.
  ///
  /// In zh, this message translates to:
  /// **'温度与设备状态页顶部的预览按钮只用于试跑规则，不会真的发送告警；正式告警需要开启对应提醒开关。'**
  String get moduleGuideEngineHubNote;

  /// No description provided for @moduleGuideFnthinkPairTitle.
  ///
  /// In zh, this message translates to:
  /// **'幻念配对与设备详情导览'**
  String get moduleGuideFnthinkPairTitle;

  /// No description provided for @moduleGuideFnthinkPairWhat.
  ///
  /// In zh, this message translates to:
  /// **'管理已配对设备、待处理的配对请求与本机身份；点开一条设备可查看并调整它的权限档位。'**
  String get moduleGuideFnthinkPairWhat;

  /// No description provided for @moduleGuideFnthinkPairSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在本机身份卡里查看地址码与二维码，把身份信息提供给对方发起配对。\n2. 收到请求后在待处理区选择批准或拒绝；发出的请求可在列表中查看状态。\n3. 点已配对设备进入详情页，按 L1 / L2 / L3 档位调整权限并保存。'**
  String get moduleGuideFnthinkPairSteps;

  /// No description provided for @moduleGuideFnthinkPairNote.
  ///
  /// In zh, this message translates to:
  /// **'配对成功后只获得默认档位；每次调高权限或远程执行前，都要确认对方身份与所需档位。'**
  String get moduleGuideFnthinkPairNote;

  /// No description provided for @moduleGuideReceiveSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'接收设置导览'**
  String get moduleGuideReceiveSettingsTitle;

  /// No description provided for @moduleGuideReceiveSettingsWhat.
  ///
  /// In zh, this message translates to:
  /// **'控制这台设备是否接收幻念推送，并查看收取状态、同意授权与旁路唤醒设置。'**
  String get moduleGuideReceiveSettingsWhat;

  /// No description provided for @moduleGuideReceiveSettingsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 打开「接收推送」总开关；首次使用先完成中转同意门确认。\n2. 查看收取循环与诊断行，确认最近一次收取或轮询是否正常。\n3. 需要锁屏继续收信时，检查后台权限并配置旁路唤醒应用与关键词。'**
  String get moduleGuideReceiveSettingsSteps;

  /// No description provided for @moduleGuideReceiveSettingsNote.
  ///
  /// In zh, this message translates to:
  /// **'关闭接收推送会停止本机收取幻念消息；已存在的远程控制设置不会被删除，但远程链路无法接通。'**
  String get moduleGuideReceiveSettingsNote;

  /// No description provided for @moduleGuideRemoteControlTitle.
  ///
  /// In zh, this message translates to:
  /// **'远程控制导览'**
  String get moduleGuideRemoteControlTitle;

  /// No description provided for @moduleGuideRemoteControlWhat.
  ///
  /// In zh, this message translates to:
  /// **'统一管理本机远程执行凭据与窗口、向对端发送通知或指令，以及查看收发历史。'**
  String get moduleGuideRemoteControlWhat;

  /// No description provided for @moduleGuideRemoteControlSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 先确认接收已开启并通过远程执行前置检查，再进入「远程执行设置」开启总开关、调整延迟窗口并生成或重置高级密钥与 TOTP。\n2. 点「发一条」选择目标设备与通知 / 指令档位，补齐标题与正文后提交；命令档需要先完成发送前自检。\n3. 在「历史」按传入、传出或全部查看回执、失败原因与可撤销状态。'**
  String get moduleGuideRemoteControlSteps;

  /// No description provided for @moduleGuideRemoteControlNote.
  ///
  /// In zh, this message translates to:
  /// **'远程执行默认关闭，升级不会自动替你打开；凭据只显示一次，离开页面无法再次查看，必须重新生成。'**
  String get moduleGuideRemoteControlNote;

  /// No description provided for @moduleGuideEndpointTitle.
  ///
  /// In zh, this message translates to:
  /// **'接入端点导览'**
  String get moduleGuideEndpointTitle;

  /// No description provided for @moduleGuideEndpointWhat.
  ///
  /// In zh, this message translates to:
  /// **'创建并管理外部服务向本机推送内容的接入端点；口令只在创建或轮换后显示一次。'**
  String get moduleGuideEndpointWhat;

  /// No description provided for @moduleGuideEndpointSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 点「创建端点」生成入口，立即复制推送地址与口令并妥善保存。\n2. 点「读取我建过的入口」查看哪些端点还在收信、上次使用时间；不再使用的端点及时关闭。\n3. 怀疑口令泄露时点轮换，按提示抄走新口令，并留意旧口令的宽限期截止时间。'**
  String get moduleGuideEndpointSteps;

  /// No description provided for @moduleGuideEndpointNote.
  ///
  /// In zh, this message translates to:
  /// **'端点口令不会保存到本机或备份；忘记或遗失只能重新创建或轮换。'**
  String get moduleGuideEndpointNote;

  /// No description provided for @moduleGuideShortcutsTitle.
  ///
  /// In zh, this message translates to:
  /// **'快捷入口导览'**
  String get moduleGuideShortcutsTitle;

  /// No description provided for @moduleGuideShortcutsWhat.
  ///
  /// In zh, this message translates to:
  /// **'登记本机允许被远程指令打开的应用页面或链接，只列出这里登记过的入口。'**
  String get moduleGuideShortcutsWhat;

  /// No description provided for @moduleGuideShortcutsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 点「添加快捷方式」，填写名称并选择或输入目标页面 / 链接。\n2. 保存后检查列表，坏行会标红并给出原因，按提示修正或删除。\n3. 远程端发起打开指令时，只能选择这里的有效条目。'**
  String get moduleGuideShortcutsSteps;

  /// No description provided for @moduleGuideShortcutsNote.
  ///
  /// In zh, this message translates to:
  /// **'新增或修改快捷入口只影响之后的远程打开指令，不会改变已有历史记录。'**
  String get moduleGuideShortcutsNote;

  /// No description provided for @moduleGuideReadCapsTitle.
  ///
  /// In zh, this message translates to:
  /// **'读取能力导览'**
  String get moduleGuideReadCapsTitle;

  /// No description provided for @moduleGuideReadCapsWhat.
  ///
  /// In zh, this message translates to:
  /// **'逐项决定远程对端可以读取本机的哪些数据：短信、通话、通讯录、定位与拍照等，默认全部关闭。'**
  String get moduleGuideReadCapsWhat;

  /// No description provided for @moduleGuideReadCapsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 检查每一项读取能力的说明、所需系统权限与保留策略。\n2. 只为确有必要的一项打开开关，并在系统权限弹窗中授予对应权限。\n3. 定期回来复查，不再需要时立刻关闭开关。'**
  String get moduleGuideReadCapsSteps;

  /// No description provided for @moduleGuideReadCapsNote.
  ///
  /// In zh, this message translates to:
  /// **'未授予系统权限或开关关闭时，远程读取会直接失败并返回原因；打开开关不会自动获得系统权限，需要另行授权。'**
  String get moduleGuideReadCapsNote;

  /// No description provided for @moduleGuideBackupTitle.
  ///
  /// In zh, this message translates to:
  /// **'备份恢复导览'**
  String get moduleGuideBackupTitle;

  /// No description provided for @moduleGuideBackupWhat.
  ///
  /// In zh, this message translates to:
  /// **'加密备份本机配置与数据，或从备份文件恢复；适合换机与定期留档。'**
  String get moduleGuideBackupWhat;

  /// No description provided for @moduleGuideBackupSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 点「创建备份」，设置不少于要求长度的备份密码并选择保存位置。\n2. 恢复时点「选择备份文件」，输入同一密码并选择冲突处理方式。\n3. 恢复完成后按页面提示复查通道连通与权限，再继续使用。'**
  String get moduleGuideBackupSteps;

  /// No description provided for @moduleGuideBackupNote.
  ///
  /// In zh, this message translates to:
  /// **'备份密码无法找回；覆盖全部会替换现有数据，仅补齐空缺项不会改动已有配置。'**
  String get moduleGuideBackupNote;

  /// No description provided for @moduleGuideStatsTitle.
  ///
  /// In zh, this message translates to:
  /// **'推送统计导览'**
  String get moduleGuideStatsTitle;

  /// No description provided for @moduleGuideStatsWhat.
  ///
  /// In zh, this message translates to:
  /// **'查看今日与累计推送量、按天趋势、送达健康度以及应用维度排行。'**
  String get moduleGuideStatsWhat;

  /// No description provided for @moduleGuideStatsSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 在顶部汇总卡确认今日与累计数量及失败次数。\n2. 往下看每日趋势、送达健康分布与失败原因排行。\n3. 点右上角刷新按钮重新统计；结合通道状态页排查持续失败。'**
  String get moduleGuideStatsSteps;

  /// No description provided for @moduleGuideStatsNote.
  ///
  /// In zh, this message translates to:
  /// **'统计来自本机送达记录，清理历史后对应数字会随之减少；没有数据时显示空态而不是零值推断。'**
  String get moduleGuideStatsNote;

  /// No description provided for @moduleGuideTemperatureTitle.
  ///
  /// In zh, this message translates to:
  /// **'温度告警导览'**
  String get moduleGuideTemperatureTitle;

  /// No description provided for @moduleGuideTemperatureWhat.
  ///
  /// In zh, this message translates to:
  /// **'监控电池温度，并按电池、设备或屏幕温度规则在本机发出告警通知。'**
  String get moduleGuideTemperatureWhat;

  /// No description provided for @moduleGuideTemperatureSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 打开提醒设置里的总开关。\n2. 点右上角「+」新增阈值规则，选择温度类型与触发方向并保存。\n3. 调整规则后先用右上角预览按钮试跑，再下拉刷新当前读数。'**
  String get moduleGuideTemperatureSteps;

  /// No description provided for @moduleGuideTemperatureNote.
  ///
  /// In zh, this message translates to:
  /// **'顶部读数只显示电池温度；预览只验证规则不会真的发送通知，正式告警依赖总开关与规则同时开启。'**
  String get moduleGuideTemperatureNote;

  /// No description provided for @moduleGuideBatteryTitle.
  ///
  /// In zh, this message translates to:
  /// **'电量告警导览'**
  String get moduleGuideBatteryTitle;

  /// No description provided for @moduleGuideBatteryWhat.
  ///
  /// In zh, this message translates to:
  /// **'查看当前电量与充电状态，并设置高电量、低电量或指定状态的提醒规则。'**
  String get moduleGuideBatteryWhat;

  /// No description provided for @moduleGuideBatterySteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 打开提醒设置里的总开关。\n2. 点右上角「+」新增规则，选择触发条件与阈值，填写规则名称。\n3. 保存后检查规则列表；不需要的规则可编辑、复制或删除。'**
  String get moduleGuideBatterySteps;

  /// No description provided for @moduleGuideBatteryNote.
  ///
  /// In zh, this message translates to:
  /// **'电量告警由本机触发，默认不受应用过滤与关键词约束；可在通知引擎页打开「设备状态告警同样受约束」让关键词过滤生效。'**
  String get moduleGuideBatteryNote;

  /// No description provided for @moduleGuideDeviceStateTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备状态导览'**
  String get moduleGuideDeviceStateTitle;

  /// No description provided for @moduleGuideDeviceStateWhat.
  ///
  /// In zh, this message translates to:
  /// **'监控屏幕亮度与网络连接变化，并在跨越阈值或连接状态改变时提醒。'**
  String get moduleGuideDeviceStateWhat;

  /// No description provided for @moduleGuideDeviceStateSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 打开提醒设置里的总开关，确认顶部读数与网络状态可读。\n2. 点右上角「+」新增亮度或网络规则，设置阈值与方向并保存。\n3. 下拉刷新当前读数；点击规则可编辑，左滑或长按可删除。'**
  String get moduleGuideDeviceStateSteps;

  /// No description provided for @moduleGuideDeviceStateNote.
  ///
  /// In zh, this message translates to:
  /// **'只有跨过阈值的那一刻才计为一次事件，持续低于阈值不会重复提醒；触发后 30 分钟内同类事件不会再次提醒。'**
  String get moduleGuideDeviceStateNote;

  /// No description provided for @moduleGuideNotificationForwardingTitle.
  ///
  /// In zh, this message translates to:
  /// **'通知转发设置导览'**
  String get moduleGuideNotificationForwardingTitle;

  /// No description provided for @moduleGuideNotificationForwardingWhat.
  ///
  /// In zh, this message translates to:
  /// **'集中控制亮屏时是否转发通知、电话短信转发与短信监听。'**
  String get moduleGuideNotificationForwardingWhat;

  /// No description provided for @moduleGuideNotificationForwardingSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 打开「亮屏不转发通知」后，普通通知仅在锁屏时转发；锁屏但亮屏仍算锁屏。\n2. 按需打开电话短信转发，并选择 SIM 卡过滤范围。\n3. 需要转发短信时打开短信监听，并按提示授予所需权限。'**
  String get moduleGuideNotificationForwardingSteps;

  /// No description provided for @moduleGuideNotificationForwardingNote.
  ///
  /// In zh, this message translates to:
  /// **'来电与短信是独立链路，不受普通通知的亮屏开关影响；双卡用户可在 SIM 卡过滤里限定来源。'**
  String get moduleGuideNotificationForwardingNote;

  /// No description provided for @moduleGuideBypassWakeTitle.
  ///
  /// In zh, this message translates to:
  /// **'旁路唤醒导览'**
  String get moduleGuideBypassWakeTitle;

  /// No description provided for @moduleGuideBypassWakeWhat.
  ///
  /// In zh, this message translates to:
  /// **'以指定应用的通知作为门铃，收到匹配通知时叫醒幻念从服务器收取真实消息；门铃通知不转发、不记历史，并在匹配后静默消除。'**
  String get moduleGuideBypassWakeWhat;

  /// No description provided for @moduleGuideBypassWakeSteps.
  ///
  /// In zh, this message translates to:
  /// **'1. 打开旁路唤醒开关，并确认「接收推送」总开关已开启。\n2. 选择能够稳定送达通知的应用，建议使用专用群机器人、专用邮箱或推送工具。\n3. 按需填写固定关键词，再向门铃应用发送一条测试消息，核对最近一次门铃叫醒记录。\n4. 若关键词无法命中，可留空关键词按包名唤醒，或改用邮件、群机器人通知。'**
  String get moduleGuideBypassWakeSteps;

  /// No description provided for @moduleGuideBypassWakeNote.
  ///
  /// In zh, this message translates to:
  /// **'仅比较包名与关键词，不保存通知正文；建议使用专用机器人或专用邮箱，避免使用私人聊天、系统短信或电话作为门铃应用。'**
  String get moduleGuideBypassWakeNote;

  /// No description provided for @accountTitle.
  ///
  /// In zh, this message translates to:
  /// **'账号与设备'**
  String get accountTitle;

  /// No description provided for @accountSiteTitle.
  ///
  /// In zh, this message translates to:
  /// **'账号站点'**
  String get accountSiteTitle;

  /// No description provided for @accountSiteCn.
  ///
  /// In zh, this message translates to:
  /// **'中国站'**
  String get accountSiteCn;

  /// No description provided for @accountSiteGlobal.
  ///
  /// In zh, this message translates to:
  /// **'全球站'**
  String get accountSiteGlobal;

  /// No description provided for @accountSiteCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义站'**
  String get accountSiteCustom;

  /// No description provided for @accountSiteCustomCompact.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get accountSiteCustomCompact;

  /// No description provided for @accountSiteHint.
  ///
  /// In zh, this message translates to:
  /// **'各站账号与绑定互不通用；不登录也能继续使用推送、配对与远程控制。'**
  String get accountSiteHint;

  /// No description provided for @accountCustomSiteManage.
  ///
  /// In zh, this message translates to:
  /// **'自定义站点设置'**
  String get accountCustomSiteManage;

  /// No description provided for @accountCustomSiteTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义站点'**
  String get accountCustomSiteTitle;

  /// No description provided for @accountCustomSiteDesc.
  ///
  /// In zh, this message translates to:
  /// **'接入同一套通知推送助手服务端的其他部署。启用后会作为独立站点显示在账号站点首位，账号、绑定与登录会话均与其他站点互不通用。'**
  String get accountCustomSiteDesc;

  /// No description provided for @accountCustomSiteUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'站点地址'**
  String get accountCustomSiteUrlLabel;

  /// No description provided for @accountCustomSiteUrlHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 account.example.com 或 https://account.example.com'**
  String get accountCustomSiteUrlHint;

  /// No description provided for @accountCustomSiteUrlNote.
  ///
  /// In zh, this message translates to:
  /// **'仅支持 HTTPS，只需填写站点域名，不要带路径或参数。修改地址或停用会清除该站登录会话与本机绑定。'**
  String get accountCustomSiteUrlNote;

  /// No description provided for @accountCustomSiteEnable.
  ///
  /// In zh, this message translates to:
  /// **'保存并启用'**
  String get accountCustomSiteEnable;

  /// No description provided for @accountCustomSiteUpdate.
  ///
  /// In zh, this message translates to:
  /// **'保存修改'**
  String get accountCustomSiteUpdate;

  /// No description provided for @accountCustomSiteDisable.
  ///
  /// In zh, this message translates to:
  /// **'停用自定义站点'**
  String get accountCustomSiteDisable;

  /// No description provided for @accountCustomSiteDisableConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'停用自定义站点？'**
  String get accountCustomSiteDisableConfirmTitle;

  /// No description provided for @accountCustomSiteDisableConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'停用后会退出该站登录并清除本机绑定，保留已填写的站点地址；中国站与全球站不受影响。'**
  String get accountCustomSiteDisableConfirmBody;

  /// No description provided for @accountCustomSiteErrorInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的 HTTPS 站点地址，例如 account.example.com（不要带路径、参数或账号信息）'**
  String get accountCustomSiteErrorInvalid;

  /// No description provided for @accountNotLoggedIn.
  ///
  /// In zh, this message translates to:
  /// **'未登录'**
  String get accountNotLoggedIn;

  /// No description provided for @accountLoggedInAs.
  ///
  /// In zh, this message translates to:
  /// **'已登录：{username}'**
  String accountLoggedInAs(String username);

  /// No description provided for @accountLoginTitle.
  ///
  /// In zh, this message translates to:
  /// **'登录账号'**
  String get accountLoginTitle;

  /// No description provided for @accountIdentifierLabel.
  ///
  /// In zh, this message translates to:
  /// **'用户名或邮箱'**
  String get accountIdentifierLabel;

  /// No description provided for @accountPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get accountPasswordLabel;

  /// No description provided for @accountLoginButton.
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get accountLoginButton;

  /// No description provided for @accountLoggingIn.
  ///
  /// In zh, this message translates to:
  /// **'登录中…'**
  String get accountLoggingIn;

  /// No description provided for @accountForgotPassword.
  ///
  /// In zh, this message translates to:
  /// **'忘记密码'**
  String get accountForgotPassword;

  /// No description provided for @accountNoAccountHint.
  ///
  /// In zh, this message translates to:
  /// **'还没有账号？请先在对应站点官网注册并完成邮箱验证，再回来登录。'**
  String get accountNoAccountHint;

  /// No description provided for @accountCaptchaTitle.
  ///
  /// In zh, this message translates to:
  /// **'人机验证'**
  String get accountCaptchaTitle;

  /// No description provided for @accountCaptchaRequired.
  ///
  /// In zh, this message translates to:
  /// **'连续失败后需要先完成人机验证，再提交登录。'**
  String get accountCaptchaRequired;

  /// No description provided for @accountCaptchaButton.
  ///
  /// In zh, this message translates to:
  /// **'进行人机验证'**
  String get accountCaptchaButton;

  /// No description provided for @accountCaptchaDone.
  ///
  /// In zh, this message translates to:
  /// **'人机验证已完成，可以继续提交'**
  String get accountCaptchaDone;

  /// No description provided for @accountCaptchaFailed.
  ///
  /// In zh, this message translates to:
  /// **'人机验证未完成，请重试'**
  String get accountCaptchaFailed;

  /// No description provided for @accountTwoFactorTitle.
  ///
  /// In zh, this message translates to:
  /// **'二步验证'**
  String get accountTwoFactorTitle;

  /// No description provided for @accountTwoFactorHint.
  ///
  /// In zh, this message translates to:
  /// **'输入验证器 App 的 6 位动态码，或使用一枚恢复码。'**
  String get accountTwoFactorHint;

  /// No description provided for @accountTwoFactorLabel.
  ///
  /// In zh, this message translates to:
  /// **'动态码或恢复码'**
  String get accountTwoFactorLabel;

  /// No description provided for @accountTwoFactorButton.
  ///
  /// In zh, this message translates to:
  /// **'验证并登录'**
  String get accountTwoFactorButton;

  /// No description provided for @accountResendVerification.
  ///
  /// In zh, this message translates to:
  /// **'重新发送验证邮件'**
  String get accountResendVerification;

  /// No description provided for @accountVerificationSent.
  ///
  /// In zh, this message translates to:
  /// **'如果该邮箱存在待验证账号，验证邮件已重新发送。'**
  String get accountVerificationSent;

  /// No description provided for @accountForgotHint.
  ///
  /// In zh, this message translates to:
  /// **'输入注册邮箱，我们会发送重置链接；请查收邮件并在官网打开链接完成重置。'**
  String get accountForgotHint;

  /// No description provided for @accountEmailLabel.
  ///
  /// In zh, this message translates to:
  /// **'邮箱'**
  String get accountEmailLabel;

  /// No description provided for @accountSendReset.
  ///
  /// In zh, this message translates to:
  /// **'发送重置邮件'**
  String get accountSendReset;

  /// No description provided for @accountResetSent.
  ///
  /// In zh, this message translates to:
  /// **'如果该邮箱已注册，我们已发送重置邮件，请查收。'**
  String get accountResetSent;

  /// No description provided for @accountBackToLogin.
  ///
  /// In zh, this message translates to:
  /// **'返回登录'**
  String get accountBackToLogin;

  /// No description provided for @accountMeTitle.
  ///
  /// In zh, this message translates to:
  /// **'我的账号'**
  String get accountMeTitle;

  /// No description provided for @accountEmail.
  ///
  /// In zh, this message translates to:
  /// **'邮箱：{email}'**
  String accountEmail(String email);

  /// No description provided for @accountTotpOn.
  ///
  /// In zh, this message translates to:
  /// **'二步验证：已开启'**
  String get accountTotpOn;

  /// No description provided for @accountTotpOff.
  ///
  /// In zh, this message translates to:
  /// **'二步验证：未开启'**
  String get accountTotpOff;

  /// No description provided for @accountRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get accountRefresh;

  /// No description provided for @accountLogout.
  ///
  /// In zh, this message translates to:
  /// **'退出登录'**
  String get accountLogout;

  /// No description provided for @accountLogoutConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'退出登录？'**
  String get accountLogoutConfirmTitle;

  /// No description provided for @accountLogoutConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'退出后会清除本机保存的账号会话；本机在服务端的绑定保留，下次登录会自动恢复。推送、配对与授权不受影响。'**
  String get accountLogoutConfirmBody;

  /// No description provided for @accountBindingTitle.
  ///
  /// In zh, this message translates to:
  /// **'本机绑定'**
  String get accountBindingTitle;

  /// No description provided for @accountBindingDesc.
  ///
  /// In zh, this message translates to:
  /// **'绑定后可在官网个人中心查看本机状态快照；不改设备身份、配对或推送授权。'**
  String get accountBindingDesc;

  /// No description provided for @accountLocalAddressCode.
  ///
  /// In zh, this message translates to:
  /// **'本机地址码：{code}'**
  String accountLocalAddressCode(String code);

  /// No description provided for @accountLocalAddressNone.
  ///
  /// In zh, this message translates to:
  /// **'本机地址码尚未生成（点击「填入本机地址码」或提交绑定时生成）'**
  String get accountLocalAddressNone;

  /// No description provided for @accountBindAddressLabel.
  ///
  /// In zh, this message translates to:
  /// **'18 位设备地址码'**
  String get accountBindAddressLabel;

  /// No description provided for @accountBindScan.
  ///
  /// In zh, this message translates to:
  /// **'扫码填入'**
  String get accountBindScan;

  /// No description provided for @accountBindFillLocal.
  ///
  /// In zh, this message translates to:
  /// **'填入本机地址码'**
  String get accountBindFillLocal;

  /// No description provided for @accountBindAliasLabel.
  ///
  /// In zh, this message translates to:
  /// **'备注名（可选）'**
  String get accountBindAliasLabel;

  /// No description provided for @accountBindStatusVisible.
  ///
  /// In zh, this message translates to:
  /// **'向账号显示设备状态'**
  String get accountBindStatusVisible;

  /// No description provided for @accountBindStatusVisibleDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后按节奏上报电量、网络、存储等快照；关闭后不上报。'**
  String get accountBindStatusVisibleDesc;

  /// No description provided for @accountBindButton.
  ///
  /// In zh, this message translates to:
  /// **'绑定本机'**
  String get accountBindButton;

  /// No description provided for @accountRebindButton.
  ///
  /// In zh, this message translates to:
  /// **'更新绑定设置'**
  String get accountRebindButton;

  /// No description provided for @accountBindingBusy.
  ///
  /// In zh, this message translates to:
  /// **'处理中…'**
  String get accountBindingBusy;

  /// No description provided for @accountBoundTo.
  ///
  /// In zh, this message translates to:
  /// **'已绑定到 {username}（{site}）'**
  String accountBoundTo(String username, String site);

  /// No description provided for @accountBoundAlias.
  ///
  /// In zh, this message translates to:
  /// **'备注名：{alias}'**
  String accountBoundAlias(String alias);

  /// No description provided for @accountUnbind.
  ///
  /// In zh, this message translates to:
  /// **'解除绑定'**
  String get accountUnbind;

  /// No description provided for @accountUnbindConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'解除绑定？'**
  String get accountUnbindConfirmTitle;

  /// No description provided for @accountUnbindConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'解除后官网将不再显示这台设备；设备身份、配对与推送授权不受影响。'**
  String get accountUnbindConfirmBody;

  /// No description provided for @accountStatusLastReport.
  ///
  /// In zh, this message translates to:
  /// **'最近上报：{time}'**
  String accountStatusLastReport(String time);

  /// No description provided for @accountStatusNotReported.
  ///
  /// In zh, this message translates to:
  /// **'尚未上报设备状态'**
  String get accountStatusNotReported;

  /// No description provided for @accountStatusHiddenHint.
  ///
  /// In zh, this message translates to:
  /// **'已关闭「向账号显示设备状态」，不会上报快照。'**
  String get accountStatusHiddenHint;

  /// No description provided for @accountStatusError.
  ///
  /// In zh, this message translates to:
  /// **'上次上报失败：{error}'**
  String accountStatusError(String error);

  /// No description provided for @accountBindingHintNeedRegister.
  ///
  /// In zh, this message translates to:
  /// **'绑定会使用本机 Ed25519 私钥签名；本机需已在幻念推送服务完成设备登记。'**
  String get accountBindingHintNeedRegister;

  /// No description provided for @accountBindMismatchHint.
  ///
  /// In zh, this message translates to:
  /// **'只能绑定当前这台设备；输入的地址码必须与本机地址码一致。'**
  String get accountBindMismatchHint;

  /// No description provided for @accountBindSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已绑定本机并开始同步状态'**
  String get accountBindSuccess;

  /// No description provided for @accountUnbindSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已解除绑定'**
  String get accountUnbindSuccess;

  /// No description provided for @accountScanTitle.
  ///
  /// In zh, this message translates to:
  /// **'扫描设备地址码'**
  String get accountScanTitle;

  /// No description provided for @accountScanHint.
  ///
  /// In zh, this message translates to:
  /// **'将本机地址码二维码放进取景框'**
  String get accountScanHint;

  /// No description provided for @accountScanRejected.
  ///
  /// In zh, this message translates to:
  /// **'不是有效的 18 位设备地址码，请重试'**
  String get accountScanRejected;

  /// No description provided for @accountScanUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前无法使用相机，请返回并手动输入 18 位地址码'**
  String get accountScanUnavailable;

  /// No description provided for @accountErrorNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络不可用或请求超时，请稍后重试'**
  String get accountErrorNetwork;

  /// No description provided for @accountErrorInvalidCredentials.
  ///
  /// In zh, this message translates to:
  /// **'用户名、邮箱或密码错误'**
  String get accountErrorInvalidCredentials;

  /// No description provided for @accountErrorCaptchaFailed.
  ///
  /// In zh, this message translates to:
  /// **'人机验证无效或已过期，请重新验证'**
  String get accountErrorCaptchaFailed;

  /// No description provided for @accountErrorCaptchaUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前站点的人机验证暂不可用，请稍后再试'**
  String get accountErrorCaptchaUnavailable;

  /// No description provided for @accountErrorTooManyAttempts.
  ///
  /// In zh, this message translates to:
  /// **'尝试次数过多，请稍后再试'**
  String get accountErrorTooManyAttempts;

  /// No description provided for @accountErrorEmailNotVerified.
  ///
  /// In zh, this message translates to:
  /// **'邮箱尚未验证，请查收验证邮件'**
  String get accountErrorEmailNotVerified;

  /// No description provided for @accountErrorInvalid2fa.
  ///
  /// In zh, this message translates to:
  /// **'动态码或恢复码不正确'**
  String get accountErrorInvalid2fa;

  /// No description provided for @accountErrorChallengeExpired.
  ///
  /// In zh, this message translates to:
  /// **'验证已过期，请重新登录'**
  String get accountErrorChallengeExpired;

  /// No description provided for @accountErrorMailNotConfigured.
  ///
  /// In zh, this message translates to:
  /// **'当前站点尚未配置邮件服务'**
  String get accountErrorMailNotConfigured;

  /// No description provided for @accountErrorInvalidEmail.
  ///
  /// In zh, this message translates to:
  /// **'邮箱格式不正确'**
  String get accountErrorInvalidEmail;

  /// No description provided for @accountErrorInvalidAddress.
  ///
  /// In zh, this message translates to:
  /// **'地址码格式不正确'**
  String get accountErrorInvalidAddress;

  /// No description provided for @accountErrorLocalMismatch.
  ///
  /// In zh, this message translates to:
  /// **'只能绑定当前这台设备（输入的地址码与本机不一致）'**
  String get accountErrorLocalMismatch;

  /// No description provided for @accountErrorInvalidAlias.
  ///
  /// In zh, this message translates to:
  /// **'备注名过长或包含无效字符'**
  String get accountErrorInvalidAlias;

  /// No description provided for @accountErrorSigning.
  ///
  /// In zh, this message translates to:
  /// **'本机签名不可用，请确认设备身份正常'**
  String get accountErrorSigning;

  /// No description provided for @accountErrorBoundElsewhere.
  ///
  /// In zh, this message translates to:
  /// **'该设备已被其他账号绑定'**
  String get accountErrorBoundElsewhere;

  /// No description provided for @accountErrorNotBound.
  ///
  /// In zh, this message translates to:
  /// **'设备尚未绑定或已解绑'**
  String get accountErrorNotBound;

  /// No description provided for @accountErrorInvalidSignature.
  ///
  /// In zh, this message translates to:
  /// **'设备签名校验失败；请确认本机已在幻念推送服务完成设备登记'**
  String get accountErrorInvalidSignature;

  /// No description provided for @accountErrorNonceReused.
  ///
  /// In zh, this message translates to:
  /// **'请求重复，请重试'**
  String get accountErrorNonceReused;

  /// No description provided for @accountErrorUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'登录已失效，请重新登录'**
  String get accountErrorUnauthorized;

  /// No description provided for @accountErrorEncryption.
  ///
  /// In zh, this message translates to:
  /// **'站点未配置加密密钥，暂不支持二步验证'**
  String get accountErrorEncryption;

  /// No description provided for @accountBindSameAccountL1.
  ///
  /// In zh, this message translates to:
  /// **'同账号快捷 L1'**
  String get accountBindSameAccountL1;

  /// No description provided for @accountBindSameAccountL1Desc.
  ///
  /// In zh, this message translates to:
  /// **'需与本账号发送端完成幻念配对授权。在此基础上，开启后才允许通过官网快捷请求向本机发起只读状态类 L1 指令（L2/L3 永远不行）；不会跳过配对授权。'**
  String get accountBindSameAccountL1Desc;

  /// No description provided for @accountBindArchiveEnabled.
  ///
  /// In zh, this message translates to:
  /// **'网页只读收信'**
  String get accountBindArchiveEnabled;

  /// No description provided for @accountBindArchiveEnabledDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后，本机通知会签名并加密上传到当前站点账号库，登录并完成验证码/TOTP 验证后可在个人中心只读查看。服务端持有解密子钥（非端到端加密）；默认保留 7 天、每账号最多 200 条，实例可调。'**
  String get accountBindArchiveEnabledDesc;

  /// No description provided for @accountArchiveQueueIdle.
  ///
  /// In zh, this message translates to:
  /// **'网页归档已开启，通知入库后会自动同步。'**
  String get accountArchiveQueueIdle;

  /// No description provided for @accountArchiveQueuePending.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 条归档等待上传。'**
  String accountArchiveQueuePending(int count);

  /// No description provided for @accountArchiveQueuePendingError.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 条归档等待重试（{code}）。'**
  String accountArchiveQueuePendingError(int count, String code);

  /// No description provided for @accountTrustedSwitchTitle.
  ///
  /// In zh, this message translates to:
  /// **'设为本账号的可信设备'**
  String get accountTrustedSwitchTitle;

  /// No description provided for @accountTrustedSwitchDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后，可在本机批准或拒绝官网上的敏感操作（修改密码、换邮箱、关闭 TOTP、导出数据、注销账号）以及新增可信设备的申请。'**
  String get accountTrustedSwitchDesc;

  /// No description provided for @accountTrustedHint.
  ///
  /// In zh, this message translates to:
  /// **'请只把你自己的主力设备设为可信设备。'**
  String get accountTrustedHint;

  /// No description provided for @accountTrustedEnable.
  ///
  /// In zh, this message translates to:
  /// **'设为可信'**
  String get accountTrustedEnable;

  /// No description provided for @accountTrustedDisable.
  ///
  /// In zh, this message translates to:
  /// **'取消可信'**
  String get accountTrustedDisable;

  /// No description provided for @accountTrustedConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'设为可信设备？'**
  String get accountTrustedConfirmTitle;

  /// No description provided for @accountTrustedConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'首台可信设备需在官网个人中心验证密码（及 TOTP）开通；若账号已有其他可信设备，本次开启会向对方手机发批准请求，批准后方可生效。可信设备可以签批官网上的改密、换邮箱、关闭 TOTP、数据导出与注销操作。'**
  String get accountTrustedConfirmBody;

  /// No description provided for @accountTrustedDisableConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'取消可信设备？'**
  String get accountTrustedDisableConfirmTitle;

  /// No description provided for @accountTrustedDisableConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'取消后本机不再收到官网敏感操作确认，也不能再签批。最后一个可信设备需在官网个人中心验证密码后取消。'**
  String get accountTrustedDisableConfirmBody;

  /// No description provided for @accountTrustedEnabledInfo.
  ///
  /// In zh, this message translates to:
  /// **'已设为本账号可信设备'**
  String get accountTrustedEnabledInfo;

  /// No description provided for @accountTrustedDisabledInfo.
  ///
  /// In zh, this message translates to:
  /// **'已取消可信设备'**
  String get accountTrustedDisabledInfo;

  /// No description provided for @accountTrustApprovalPending.
  ///
  /// In zh, this message translates to:
  /// **'已向账号下其他可信设备发送开通申请，请在对方手机的「可信设备」待确认列表中批准后，点下方「完成可信开通」。'**
  String get accountTrustApprovalPending;

  /// No description provided for @accountTrustRetryButton.
  ///
  /// In zh, this message translates to:
  /// **'完成可信开通'**
  String get accountTrustRetryButton;

  /// No description provided for @accountErrorTrustGrantNeedsPassword.
  ///
  /// In zh, this message translates to:
  /// **'首台可信设备需在官网个人中心输入账号密码（及 TOTP）开通，手机端不能仅凭本机签名自行开启。'**
  String get accountErrorTrustGrantNeedsPassword;

  /// No description provided for @accountErrorTrustRevokeNeedsPassword.
  ///
  /// In zh, this message translates to:
  /// **'这是最后一个可信设备，取消后官网敏感操作将不再需要设备确认；请在官网个人中心验证密码（及 TOTP）后取消。'**
  String get accountErrorTrustRevokeNeedsPassword;

  /// No description provided for @accountConfirmRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新待确认操作'**
  String get accountConfirmRefresh;

  /// No description provided for @accountConfirmEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前没有等待确认的敏感操作。'**
  String get accountConfirmEmpty;

  /// No description provided for @accountConfirmApproveTitle.
  ///
  /// In zh, this message translates to:
  /// **'批准该操作？'**
  String get accountConfirmApproveTitle;

  /// No description provided for @accountConfirmRejectTitle.
  ///
  /// In zh, this message translates to:
  /// **'拒绝该操作？'**
  String get accountConfirmRejectTitle;

  /// No description provided for @accountConfirmApprove.
  ///
  /// In zh, this message translates to:
  /// **'批准'**
  String get accountConfirmApprove;

  /// No description provided for @accountConfirmReject.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get accountConfirmReject;

  /// No description provided for @accountConfirmApprovedInfo.
  ///
  /// In zh, this message translates to:
  /// **'已批准，官网操作可继续'**
  String get accountConfirmApprovedInfo;

  /// No description provided for @accountConfirmRejectedInfo.
  ///
  /// In zh, this message translates to:
  /// **'已拒绝该操作'**
  String get accountConfirmRejectedInfo;

  /// No description provided for @accountErrorRelayConsent.
  ///
  /// In zh, this message translates to:
  /// **'本机尚未同意幻念通知中转而无法发送'**
  String get accountErrorRelayConsent;

  /// No description provided for @accountErrorTrustedRequired.
  ///
  /// In zh, this message translates to:
  /// **'仅可信设备可以处理该确认'**
  String get accountErrorTrustedRequired;

  /// No description provided for @accountErrorConfirmNotPending.
  ///
  /// In zh, this message translates to:
  /// **'该确认已处理或已过期'**
  String get accountErrorConfirmNotPending;

  /// No description provided for @accountErrorTargetNotAuthorized.
  ///
  /// In zh, this message translates to:
  /// **'目标设备尚未在幻念配对中授权发送端（快捷 L1 还需目标开启同账号快捷 L1）'**
  String get accountErrorTargetNotAuthorized;

  /// No description provided for @accountErrorGeneric.
  ///
  /// In zh, this message translates to:
  /// **'操作失败（{code}）'**
  String accountErrorGeneric(String code);

  /// No description provided for @privacyAccountTitle.
  ///
  /// In zh, this message translates to:
  /// **'可选账号体系（默认不启用）'**
  String get privacyAccountTitle;

  /// No description provided for @privacyAccountContent.
  ///
  /// In zh, this message translates to:
  /// **'可选账号体系默认不启用；不注册账号不会影响通知转发、幻念推送与远程控制。设备之间仍以设备地址码与 Ed25519 设备身份为主键，账号只作控制面，账号网页会话不能替代设备签名调用幻念数据接口。\n\n每个站点 / 部署实例拥有独立的账号库、密钥、会话与设备绑定，数据互不共享、不互通。官方实例由项目方运营；自部署或第三方实例由部署者运营，其账号库数据、邮件与运维日志由该运营者掌控，请仅使用你信任的实例。\n\n1. 主动注册 / 登录时提交的账号资料\n   - 用户名、邮箱与密码；密码仅保存为 scrypt 哈希，不保存明文\n   - 邮箱验证、找回密码、换绑邮箱等一次性邮件令牌的哈希与有效期（30 分钟）\n   - 可选的二步验证（TOTP）密钥（经服务端 ENCRYPTION_KEY 派生子钥以 AES-256-GCM 加密）与一次性恢复码的 scrypt 哈希\n   - 可选头像（属于可选功能）：默认使用本地生成的首字母头像，不上传任何数据；只有你主动选择图片更换头像时，图片才会先在设备或当前浏览器本地压缩（不超过 256×256、64KB），随后上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存在当前所选站点的服务端账号数据库中（非端到端加密），用于本人在该站点账号下多端展示；不同站点之间不互通；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像\n   - 登录会话：Cookie 名为 fn_account_sid（HttpOnly、SameSite=Lax、Path=/，经 HTTPS 反代时加 Secure，有效期 7 天，不滑动续期）；服务端仅保存令牌哈希、过期与吊销时间、最近活动时间、IP 与 User-Agent。该 Cookie 仅用于维持登录与安全校验，不用于广告或跨站跟踪\n   - 登录风控信息（失败次数与锁定状态）与安全审计记录（事件、时间、IP、User-Agent、必要摘要，不含密码、会话令牌、TOTP 密钥或恢复码明文）；安全审计日志最多保留 90 天\n   - 可选的人机验证：由所选站点配置 Cap（站点自托管）、Cloudflare Turnstile 或 hCaptcha 提供，用于防刷与防重放；第三方组件可能处理 IP、浏览器环境与交互数据\n   - 事务邮件（验证、重发验证、找回 / 重置密码、换绑邮箱确认与旧邮箱通知、登录提醒、归档解锁验证码、注销通知）经该实例配置的 SMTP 服务发送，邮箱地址与邮件内容会交由该 SMTP 服务商投递\n\n2. 设备绑定与状态快照（主动绑定并开启后）\n   - 绑定记录：设备地址码、备注名、角色、是否向账号显示状态、是否开启网页只读收信、绑定时间与来源；同一台设备同一时间只能绑定一个账号\n   - 设备状态快照（仅在开启「向账号显示状态」后按节奏上报）：电量与充电状态、电池温度、信号、网络状态、设备信息、存储与内存；关闭后不再上报新快照，解绑或注销时删除\n\n3. 网页只读收信归档（仅设备显式开启后）\n   - 仅当已绑定账号的设备主动开启「网页只读收信」后，才把通知标题、正文、应用、包名与时间加密上传到所选站点的账号库\n   - 归档载荷以服务端 ENCRYPTION_KEY 经 HKDF 派生的子钥做 AES-256-GCM 静态加密；这不是端到端加密，服务端持有解密子钥，可在你完成解锁验证后解密并只读展示\n   - 网页个人中心需邮箱验证码（10 分钟有效、60 秒重发冷却、连错 5 次锁定 15 分钟）或 TOTP / 恢复码解锁；解锁仅对当前会话生效（有效期 5 分钟至 24 小时可调，默认 15 分钟，解锁后可查看剩余有效期与到期时间并立即刷新）；网页只读，不能发送通知或执行远程控制\n   - 归档默认保留 7 天、每账号最多 200 条；部署实例可配置保留 1–90 天、每账号 1–1000 条，到期自动删除；你也可在网页逐条删除或随时重新锁定\n\n4. 同账号快捷请求与可信设备确认\n   - 网页发起的同账号快捷消息 / L1 快捷请求会保存目标设备、请求内容、执行结果与状态，待执行请求 10 分钟过期，终态记录在 24 小时后清理；实际发送仍由目标设备签名后走幻念数据面\n   - 改密、换绑邮箱、关闭 TOTP、导出数据、注销账号等敏感操作可要求已有可信设备确认；确认摘要、状态与决定方保存至确认过期或终态清理（待确认 5 分钟过期，终态记录 24 小时后清理）\n\n5. 导出、解绑与注销\n   - 个人中心可导出账号数据（需当前密码；启用 TOTP 时还需动态码或恢复码；配置了可信设备时需可信设备确认）：导出账号基本信息、有效设备绑定、可选头像、解密后的归档记录与最近 100 条安全审计（不含 IP / User-Agent，也不含高频状态上报与归档上传事件），以 JSON 文件下载\n   - 个人中心可自助注销账号（需当前密码 + 启用时的 TOTP / 恢复码 + 输入当前用户名确认，必要时经可信设备确认）：事务内删除账号、会话、邮件令牌、二步验证密钥与恢复码、登录风控与挑战、设备绑定、状态快照、归档与解锁状态、可选头像、快捷请求与可信确认记录，并 best-effort 发送注销通知邮件；注销后仅保留最多 90 天的安全审计记录（含事件、时间、IP、User-Agent 与摘要）\n   - 可在个人中心解绑单台设备，解绑会清除该设备的状态快照与归档；注销账号或解绑设备不影响设备自身的通知转发、配对与授权\n   - 卸载应用只清除本机应用数据与本地保存的登录状态，不等于注销账号或删除服务端设备绑定、状态快照与归档；如需删除请先在个人中心解绑设备或注销账号'**
  String get privacyAccountContent;

  /// No description provided for @moreAccountGuestSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'可选功能 · 不登录也能正常推送'**
  String get moreAccountGuestSubtitle;

  /// No description provided for @moreAccountBoundBadge.
  ///
  /// In zh, this message translates to:
  /// **'已绑定'**
  String get moreAccountBoundBadge;

  /// No description provided for @accountAvatarChange.
  ///
  /// In zh, this message translates to:
  /// **'更换头像'**
  String get accountAvatarChange;

  /// No description provided for @accountAvatarReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get accountAvatarReset;

  /// No description provided for @accountAvatarResetConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认头像？'**
  String get accountAvatarResetConfirmTitle;

  /// No description provided for @accountAvatarResetConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'恢复后将删除自定义头像，所有端都显示用户名首字母默认头像；本机缓存也会一并清理。'**
  String get accountAvatarResetConfirmBody;

  /// No description provided for @accountAvatarHint.
  ///
  /// In zh, this message translates to:
  /// **'支持 JPG/PNG/WebP；选择后会在本机自动压缩到 256×256、64KB 以内再上传，服务端校验并重编码为 JPEG 保存。'**
  String get accountAvatarHint;

  /// No description provided for @accountAvatarBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在处理头像…'**
  String get accountAvatarBusy;

  /// No description provided for @accountAvatarUpdated.
  ///
  /// In zh, this message translates to:
  /// **'头像已更新'**
  String get accountAvatarUpdated;

  /// No description provided for @accountAvatarResetDone.
  ///
  /// In zh, this message translates to:
  /// **'已恢复默认头像'**
  String get accountAvatarResetDone;

  /// No description provided for @accountAvatarInvalid.
  ///
  /// In zh, this message translates to:
  /// **'头像图片格式无效或已损坏'**
  String get accountAvatarInvalid;

  /// No description provided for @accountAvatarTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'头像图片过大，无法压缩到 64KB 以内，请换一张更简单的图片'**
  String get accountAvatarTooLarge;

  /// No description provided for @accountAvatarNotSet.
  ///
  /// In zh, this message translates to:
  /// **'尚未设置头像'**
  String get accountAvatarNotSet;

  /// No description provided for @accountAvatarReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'读取图片失败，请重试'**
  String get accountAvatarReadFailed;

  /// No description provided for @accountReportIntervalTitle.
  ///
  /// In zh, this message translates to:
  /// **'上报频率'**
  String get accountReportIntervalTitle;

  /// No description provided for @accountReportIntervalDesc.
  ///
  /// In zh, this message translates to:
  /// **'App 存活且开启状态可见时按此间隔上报，可调 30 秒至 60 分钟'**
  String get accountReportIntervalDesc;

  /// No description provided for @accountReportIntervalUnitSecond.
  ///
  /// In zh, this message translates to:
  /// **'秒'**
  String get accountReportIntervalUnitSecond;

  /// No description provided for @accountReportIntervalUnitMinute.
  ///
  /// In zh, this message translates to:
  /// **'分钟'**
  String get accountReportIntervalUnitMinute;

  /// No description provided for @accountReportIntervalSave.
  ///
  /// In zh, this message translates to:
  /// **'保存频率'**
  String get accountReportIntervalSave;

  /// No description provided for @accountReportIntervalSaved.
  ///
  /// In zh, this message translates to:
  /// **'上报频率已保存并生效'**
  String get accountReportIntervalSaved;

  /// No description provided for @accountReportNowButton.
  ///
  /// In zh, this message translates to:
  /// **'立即上报'**
  String get accountReportNowButton;

  /// No description provided for @accountReportNowDone.
  ///
  /// In zh, this message translates to:
  /// **'已立即上报一次设备状态'**
  String get accountReportNowDone;

  /// No description provided for @accountReportNowSkipped.
  ///
  /// In zh, this message translates to:
  /// **'本次未上报：请开启「允许查看设备状态」或检查本机地址码'**
  String get accountReportNowSkipped;

  /// No description provided for @accountErrorInvalidReportInterval.
  ///
  /// In zh, this message translates to:
  /// **'上报间隔需为 30 到 3600 秒之间的整数'**
  String get accountErrorInvalidReportInterval;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
