// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'NoticeTransmit';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get duplicate => 'Duplicate';

  @override
  String copyOfName(String name) {
    return '$name copy';
  }

  @override
  String get add => 'Add';

  @override
  String get test => 'Test';

  @override
  String get send => 'Send';

  @override
  String get close => 'Close';

  @override
  String get ok => 'OK';

  @override
  String get goSettings => 'Settings';

  @override
  String get unknown => 'Unknown';

  @override
  String get notSet => 'Not Set';

  @override
  String get enabled => 'Enabled';

  @override
  String get disabled => 'Disabled';

  @override
  String get tabHome => 'Home';

  @override
  String get tabNotificationEngine => 'Alerts';

  @override
  String get tabMore => 'More';

  @override
  String get notificationEngineTitle => 'Notification Engine';

  @override
  String get notificationEngineShort =>
      'Alerts when the device itself reaches a state: battery, temperature. Whether to forward a notification is set under More -> Filters & rules.';

  @override
  String get notificationEngineScopeTitle =>
      'What this page covers, and what it does not';

  @override
  String get notificationEngineDesc =>
      'Alerts the device raises about itself: battery and temperature. Whether an incoming notification gets forwarded is set under More → Filter & Rules.';

  @override
  String get engineBatteryEntry => 'Battery Alerts';

  @override
  String get engineTemperatureEntry => 'Temperature Alerts';

  @override
  String get serviceRunning =>
      'Notification service is running; tap to stop it';

  @override
  String get serviceStopped =>
      'Notification service is stopped; tap to start it';

  @override
  String get serviceStoppedCallSmsOnly =>
      'Notifications are off; only calls and SMS are forwarded';

  @override
  String get callSmsForwarding => 'Forward calls and SMS only';

  @override
  String get callSmsForwardingDesc =>
      'Keep forwarding calls and SMS while listening is off';

  @override
  String get unlockedScreenNoForward => 'Don\'t forward while screen is on';

  @override
  String get unlockedScreenNoForwardDesc =>
      'Skip regular notifications only while the screen is on and unlocked; a lit lock screen does not count, and calls and SMS are unaffected';

  @override
  String get notificationForwardingSettings =>
      'Notification Forwarding Settings';

  @override
  String get notificationForwardingSettingsDesc =>
      'Manage unlocked-screen skipping, call/SMS-only forwarding and SMS monitoring';

  @override
  String get forwardScopeSection => 'Forwarding scope';

  @override
  String get phoneSmsSection => 'Calls & SMS';

  @override
  String get smsRecognitionSection => 'SMS recognition';

  @override
  String get callSmsOnlyShort => 'Calls & SMS';

  @override
  String get pushPausedShort => 'Paused';

  @override
  String get servicePausedWhileListening =>
      'Still reading this device\'s notifications, but pushing is paused. Tap to resume.';

  @override
  String get running => 'Running';

  @override
  String get stopped => 'Stopped';

  @override
  String get listenerRevokedShort => 'No access';

  @override
  String get serviceListenerRevoked =>
      'Notification access is not granted, so listening is paused. Tap to grant it.';

  @override
  String get currentChannels => 'Push Channels';

  @override
  String homeOnlyPrimaryShown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more',
      one: '1 more',
    );
    return 'Primary channel only; $_temp0 in Channel status';
  }

  @override
  String homeNoPrimaryChannel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more',
      one: '1 more',
    );
    return 'No primary channel set; $_temp0 enabled — see Channel status';
  }

  @override
  String get noChannels => 'No channels configured';

  @override
  String get lockscreenDiagTitle => 'Push failing after screen lock?';

  @override
  String get lockscreenDiagExemptOk =>
      'Battery optimization whitelist: exempt (network available in Doze)';

  @override
  String get lockscreenDiagExemptMissing =>
      'Battery optimization whitelist: not exempt';

  @override
  String get lockscreenDiagGoSettings => 'Open settings';

  @override
  String lockscreenDiagFailCount(int n) {
    return 'Delivery failures in last 24h: $n';
  }

  @override
  String lockscreenDiagFailCountWithTime(
    int n,
    String month,
    String day,
    String hour,
    String minute,
  ) {
    return 'Delivery failures in last 24h: $n (latest $month-$day $hour:$minute)';
  }

  @override
  String get lockscreenDiagFailNone => 'Delivery failures in last 24h: none';

  @override
  String get lockscreenDiagExplain =>
      'With the screen off, stationary and unplugged, Android enters Doze and suspends app network access (official docs: \"Suspends network access\"); apps on the battery-optimization whitelist may keep using the network and hold wake locks in Doze. Pushes that failed while locked are queued automatically and resent after unlock or network recovery.';

  @override
  String get statusOk => 'Normal';

  @override
  String get statusError => 'Abnormal';

  @override
  String get statusUnknown => 'Unknown';

  @override
  String get channelStatusTitle => 'Channel Status';

  @override
  String get channelStatusShort =>
      'Every enabled channel with its latest probe result and address.';

  @override
  String get channelStatusGuide =>
      'Every enabled channel with its latest probe result and address. Tap any row to open that channel\'s settings.';

  @override
  String get channelStatusNeverProbed => 'Never probed';

  @override
  String channelFailureLastLine(String ago, String kind, int count) {
    return 'Last failure: $ago · $kind · $count in a row';
  }

  @override
  String get channelFailureKindNetwork => 'couldn\'t reach the network';

  @override
  String get channelFailureKindHttpClient => 'request rejected by the server';

  @override
  String get channelFailureKindHttpServer => 'the server had an error';

  @override
  String get channelFailureKindRateLimited => 'rate limited by the platform';

  @override
  String get channelFailureKindBusiness => 'rejected by the platform';

  @override
  String get channelFailureKindInterrupted => 'stopped on this device';

  @override
  String get channelFailureKindUnknown => 'unclassified';

  @override
  String get channelFailureHelpTitle => 'How to read the last failure';

  @override
  String get channelFailureHelpBody =>
      'This line is evidence only, not a current verdict: it remains even after the channel recovers.\n\nNetwork unreachable — the request never reached the other side (no connection, DNS failure, or timeout).\nServer returned an error — the other side returned 4xx or 5xx; the exact status code is in the delivery log.\nRate limited — the platform requested a lower sending rate (429); the system waits and retries automatically.\nRejected by the platform — HTTP succeeded, but the platform judged the content non-compliant (non-zero errcode); retrying will not help.\nStopped on this device — the message was stopped here before sending (push paused or engine not running).\nUnclassified — an HTTP status code exists, but it is 2xx or 3xx with no sign of a business rejection; the system does not guess.\n\nN in a row — the number of consecutive failures ending at this one; a success in between resets the count.';

  @override
  String get channelSelfCheck => 'Run full-chain check';

  @override
  String get channelSelfCheckConfirmTitle =>
      'Send a test message to every enabled channel?';

  @override
  String get channelSelfCheckConfirmBody =>
      'Each enabled channel will actually send a minimal test message. Fnthink device and endpoint channels only run a non-invasive probe: nothing is delivered and no quota is used. The check writes no push history and does not change primary/backup state.';

  @override
  String get channelSelfCheckRunning => 'Checking…';

  @override
  String get channelSelfCheckResultTitle => 'Full-chain check result';

  @override
  String get channelSelfCheckOk => 'passed';

  @override
  String get channelSelfCheckFailed => 'failed';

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
    return '$family · $channel — $state ($message)';
  }

  @override
  String channelSelfCheckNoChannelLine(String family) {
    return '$family — no enabled channel in this family';
  }

  @override
  String get mainBackupSettings => 'Primary & Backup';

  @override
  String get mainBackupHint =>
      'Primary channels always receive the notification. Backup channels are used only when every primary channel is unavailable — a notification is never sent to both.';

  @override
  String get mainBackupRecommend =>
      'Keep primary channels at 5 or fewer. More are allowed, but fan-out and failure detection get slower as channels increase.';

  @override
  String get rolePrimary => 'Primary';

  @override
  String get roleBackup => 'Backup';

  @override
  String get roleNone => 'Excluded';

  @override
  String get mainBackupExcluded =>
      'Excluded channels keep their configuration but receive nothing until re-enabled.';

  @override
  String get roleUnset => 'Unset';

  @override
  String get mainBackupUnsetNotice =>
      '\"Unset\" is the initial state of a newly added channel: it never duplicates a primary send and is used only when no channel is marked Primary. Marking your everyday channel as \"Primary\" is more precise.';

  @override
  String get roleGuideTitle => 'Split channels into primary and backup';

  @override
  String roleGuideBody(Object n) {
    return '$n channels need a primary/backup role. If all remain Primary, one notification is sent $n times; mark less critical channels as Backup and they take over only when every Primary channel is unavailable.';
  }

  @override
  String get roleGuideAction => 'Set up';

  @override
  String get roleGuideLater => 'Later';

  @override
  String get mainBackupChannelGone =>
      'That channel no longer exists; the change was not saved.';

  @override
  String backupModeBanner(int n) {
    return 'Pushing via backup channels: the app falls back automatically when primary channels stay unavailable, and returns to primary after $n consecutive successful probes. You can also switch back at any time.';
  }

  @override
  String get backupModeSwitchBack => 'Switch to primary';

  @override
  String backupModeReturnedAuto(String ago, int n) {
    return 'Back on primary $ago (after $n consecutive successful probes).';
  }

  @override
  String backupModeReturnedManual(String ago) {
    return 'Switched back to primary $ago.';
  }

  @override
  String get backupAutoSwitchLabel =>
      'Switch to backup when primary is unavailable';

  @override
  String get backupAutoSwitchOffNote =>
      'When off, only primary channels are used: they are still attempted even when judged unavailable, failures are retried automatically, and backup channels are never used.';

  @override
  String get permSettings => 'Permissions';

  @override
  String get permSettingsDesc =>
      'Configure notification, battery, background permissions';

  @override
  String get pushHistory => 'History';

  @override
  String recordCount(int n) {
    return '$n records';
  }

  @override
  String get appearance => 'Appearance';

  @override
  String get pushChannels => 'Push Channels';

  @override
  String get filterRules => 'Filtering & Forwarding';

  @override
  String get webhookChannel => 'Webhook Channels';

  @override
  String get channelNotConfigured => 'Not configured';

  @override
  String channelConfigured(int n, int m) {
    return '$n configured · $m enabled';
  }

  @override
  String get emailChannel => 'Email Forwarding';

  @override
  String get appFilter => 'App Filter';

  @override
  String appFilterBlocked(int n) {
    return '$n apps blocked';
  }

  @override
  String appFilterSelected(int n) {
    return '$n apps selected';
  }

  @override
  String get appFilterAll => 'All apps push';

  @override
  String get keywordFilter => 'Keyword Filter';

  @override
  String keywordWhitelistBlacklist(int n, int m) {
    return 'Whitelist $n · Blacklist $m';
  }

  @override
  String get ruleEngine => 'Rule Constraints';

  @override
  String ruleCount(int n) {
    return '$n rules';
  }

  @override
  String get ruleEmpty => 'Tap to add a rule';

  @override
  String get device => 'Device';

  @override
  String get deviceName => 'Device Name';

  @override
  String get widgetGuide => 'Push Toggle';

  @override
  String get widgetGuideDesc =>
      'Start or pause push from the home screen with one tap';

  @override
  String get widgetGuideIntro =>
      'After adding the \"Push Toggle\" widget to your home screen, you can start or pause push with one tap without opening the app.';

  @override
  String get widgetGuideStep1 =>
      '1. Long-press an empty area of the home screen';

  @override
  String get widgetGuideStep2 => '2. Tap \"Widgets\" (or \"Plugins\")';

  @override
  String get widgetGuideStep3 =>
      '3. Find \"NoticeTransmit\" and drag \"Push Toggle\" to the home screen';

  @override
  String get widgetGuideBrand => 'Add widget by brand';

  @override
  String get widgetBrandXiaomi =>
      'Xiaomi / Redmi: long-press home screen → Add widgets → NoticeTransmit';

  @override
  String get widgetBrandHuawei =>
      'Huawei / Honor: pinch or long-press home screen → Widgets → NoticeTransmit';

  @override
  String get widgetBrandOppo =>
      'OPPO / realme / OnePlus: long-press home screen → Add widgets → NoticeTransmit';

  @override
  String get widgetBrandVivo =>
      'vivo / iQOO: long-press home screen → Widgets → NoticeTransmit';

  @override
  String get widgetBrandSamsung =>
      'Samsung: long-press home screen → Widgets → NoticeTransmit';

  @override
  String get widgetBrandOthers =>
      'Other brands (Stock / Pixel / Motorola / Sony, etc.): long-press home screen → Widgets → NoticeTransmit';

  @override
  String get widgetTipsTitle => 'Tips';

  @override
  String get widgetTip1 => 'Tap the widget to toggle push (Active ⇄ Paused)';

  @override
  String get widgetTip2 =>
      'While paused, monitoring continues; only push messages stop';

  @override
  String get widgetTip3 =>
      'Some brands require autostart permission for the widget to refresh in real time';

  @override
  String get widgetTip4 =>
      'If the widget is not listed, open the app once or restart the launcher';

  @override
  String get widgetPinTitle => 'Quick Add (Recommended)';

  @override
  String get widgetPinDesc =>
      'Tap below and confirm in the system dialog to place the 2×2 push toggle widget on your home screen, no dragging needed.';

  @override
  String get widgetPinAction => 'Add 2×2 widget';

  @override
  String get widgetPinWideAction => 'Add 4×2 wide widget';

  @override
  String get widgetPinSuccess =>
      'Request sent; place the widget on the home screen';

  @override
  String get widgetPinUnsupported =>
      'This launcher does not support quick-add. Long-press an empty area of the home screen to add manually';

  @override
  String get widgetPinLowApi =>
      'Quick-add requires Android 8.0+. Long-press an empty area of the home screen to add manually';

  @override
  String get widgetPin2x2 =>
      '2×2 round toggle: title + status circle + tap hint';

  @override
  String get widgetPin4x2 =>
      '4×2 wide bar: title + status circle + daily pushed count';

  @override
  String get pushStats => 'Push Statistics';

  @override
  String get pushStatsDesc => 'View push data statistics';

  @override
  String get aboutUpdate => 'About & Update';

  @override
  String get checkUpdate => 'Check Update';

  @override
  String get checking => 'Checking...';

  @override
  String get clickToCheck => 'Tap to check for updates';

  @override
  String get privacyPolicyTitle => 'Privacy Policy';

  @override
  String get privacyPolicyDesc => 'Data collection and privacy';

  @override
  String get onlineFeedback => 'Online Feedback';

  @override
  String get onlineFeedbackDesc =>
      'Open the Feishu form to report issues or suggestions';

  @override
  String get feedbackLoadFailed =>
      'Failed to load the feedback page. Check your network and try again.';

  @override
  String get feedbackWebViewUnavailable =>
      'WebView is unavailable on this device. Please try again later.';

  @override
  String get crashReport => 'Crash Reporting';

  @override
  String get crashReportDesc =>
      'Off by default; when enabled, crash logs are uploaded to Tencent Bugly for diagnostics';

  @override
  String get crashReportOffHint =>
      'Disabled; takes full effect after next launch';

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutDesc => 'Version information and author';

  @override
  String get followSystem => 'Follow System';

  @override
  String get lightMode => 'Light Mode';

  @override
  String get darkMode => 'Dark Mode';

  @override
  String get language => 'Language';

  @override
  String get langDefault => 'Default';

  @override
  String get langChinese => '中文';

  @override
  String get langEnglish => 'English';

  @override
  String get switchLangTitle => 'Switch Language';

  @override
  String switchLangMsg(String lang) {
    return 'System language changed to $lang. Switch app language?';
  }

  @override
  String get switchBtn => 'Switch';

  @override
  String get notNow => 'Not Now';

  @override
  String get privacyTitle => 'Privacy Policy';

  @override
  String get privacyWelcome => 'Welcome to NoticeTransmit!';

  @override
  String get privacyBody =>
      'Welcome to NoticeTransmit. Before you start, please confirm you understand the following key points:\n\n• Notification content is matched and filtered on-device and forwarded only to the Webhook, email address, or Fnthink device you configure; Bypass wake (off by default) only compares the notification\'s source app and keyword on-device, does not forward that notification, and does not write it to message history\n• Fnthink Push and remote-control messages between paired devices are relayed through the server you choose; if you never use Fnthink Push and do not enable the read-only web inbox archive, notification content never leaves this device\n• Remote control (between paired Fnthink devices): L1 basic status queries (battery, battery temperature, signal, network, device info, storage and memory) are available once paired; L2 app actions and L3 system settings are off by default and granted item by item, with on-device confirmation before every L3 execution; call logs, location, camera, contacts, SMS, recent notification text and similar data are read through the relay only after you enable that item and grant permission, and replies/receipts are stored in both sides\' message history\n• Push history is encrypted with AES-256 and stored in the local database\n• Channel credentials (Webhook/email) are stored encrypted with AndroidKeyStore\n• Crash reporting (Tencent Bugly) is off by default; only after you explicitly enable it in settings are necessary crash logs collected to fix app issues, without collecting personal identifiers\n• Photo capture (off by default): after you turn on \"Photo capture\" on this device and grant camera permission, a paired device may take one photo here; the photo file stays on this device, and the image is relayed with the reply message through the server you choose to the peer and stored in both sides\' message history\n• Optional account (off by default; not needed for notification forwarding, Fnthink Push or remote control): only after you register / sign in and bind a device are your username, email, password hash, session cookie, device bindings and status snapshots stored on the site you choose; when \"Read-only web inbox\" is on, notification title / body / app / package name / time are encrypted and uploaded to that site\'s account database (AES-256-GCM, decryptable by the server, not end-to-end encrypted), kept for 7 days by default with at most 200 per account; you can export your data or delete your account in the personal center; avatars are optional, default to a locally generated initial-letter avatar with no data uploaded, and only when you actively choose an image to change your avatar is the image first compressed on-device (at most 256×256 and 64 KB) and then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64 KB, with EXIF and trailing data stripped) before storing it statically in the chosen site\'s account database (not end-to-end encrypted) for display across devices on that site, with no sharing between sites; changing the avatar, resetting to the default avatar, signing out (local cache cleared) or deleting the account removes the server-side image and local cache under the respective rules, and data exports include the avatar; uninstalling the app does not delete your account';

  @override
  String get privacyGateLinkAfter =>
      ' (the full text is available before you agree). Tapping \"Agree\" confirms you have read and accepted it.';

  @override
  String get privacyPolicyLink => 'Privacy Policy';

  @override
  String get privacyGateLinkBefore => 'Please read the ';

  @override
  String get disagree => 'Disagree';

  @override
  String get agree => 'Agree';

  @override
  String get privacyWarnTitle => 'Notice';

  @override
  String get privacyWarnBody =>
      'You must agree to the privacy policy to use this app.\n\nIf you disagree, the app will exit.\n\nAre you sure you want to exit?';

  @override
  String get returnAgree => 'Go Back';

  @override
  String get confirmExit => 'Exit';

  @override
  String get latestVersion => 'You are on the latest version';

  @override
  String get fileSize => 'File size: ';

  @override
  String get updateNow => 'Update now';

  @override
  String get ignore => 'Ignore';

  @override
  String get update => 'Update';

  @override
  String get enable => 'Enable';

  @override
  String get confirmExport => 'Confirm Export';

  @override
  String get exportBtn => 'Export';

  @override
  String get exportCancelled => 'Cancelled';

  @override
  String get exportError => 'Export error';

  @override
  String historyTitle(int n) {
    return 'History ($n)';
  }

  @override
  String get historyGroupMerge => 'Merged push';

  @override
  String get historyGroupDelay => 'Delayed push';

  @override
  String get historyGroupBadge => 'Group';

  @override
  String get historyGroupMembersTitle => 'Members of this group';

  @override
  String get historyGroupMembersEmpty => 'No displayable records in this group';

  @override
  String get historyGroupMembersNote =>
      'A group is not a record and cannot be repushed as a whole; open a member to resend it.';

  @override
  String historyGroupTally(int n, int failed) {
    return 'Fan-out $n · failed $failed';
  }

  @override
  String get exportJson => 'Export JSON';

  @override
  String get clearRecords => 'Clear Records';

  @override
  String get clearToday => 'Clear Today';

  @override
  String get clearLast10 => 'Clear Last 10';

  @override
  String get clearLast50 => 'Clear Last 50';

  @override
  String get clearAll => 'Clear All';

  @override
  String get confirmClear => 'Confirm Clear';

  @override
  String clearConfirmMsg(int n) {
    return 'Clear all $n records?';
  }

  @override
  String clearedN(int n) {
    return '$n records cleared';
  }

  @override
  String get searchHint => 'Search title/content/app';

  @override
  String searchResultCount(int n) {
    return 'Results ($n)';
  }

  @override
  String get clearSearchFilter => 'Clear Filters';

  @override
  String get filterTitle => 'Filters';

  @override
  String get filterTimeAll => 'All Time';

  @override
  String get filterToday => 'Today';

  @override
  String get filterYesterday => 'Yesterday';

  @override
  String get filterLast7Days => 'Last 7 Days';

  @override
  String get filterLast30Days => 'Last 30 Days';

  @override
  String get filterCustomRange => 'Custom';

  @override
  String get filterDateRange => 'Date Range';

  @override
  String get filterAppName => 'App Name (contains)';

  @override
  String get filterPackageName => 'Package Name (contains)';

  @override
  String get filterDeliveryStatus => 'Delivery Status';

  @override
  String get deliveryAll => 'All';

  @override
  String get deliveryDeliveredOnly => 'Delivered';

  @override
  String get deliveryNotDeliveredOnly => 'Not delivered';

  @override
  String get filterApply => 'Apply Filters';

  @override
  String get filterReset => 'Reset';

  @override
  String get loadMoreHint => 'Pull up to load more';

  @override
  String get noRecords => 'No records yet';

  @override
  String get noMatchRecords => 'No matching records';

  @override
  String get notificationDetail => 'Notification Detail';

  @override
  String get detailInfo => 'Details';

  @override
  String get noTitle => '(No title)';

  @override
  String get emailSettingsTitle => 'Email Forwarding';

  @override
  String get noEmailChannels => 'No email channels';

  @override
  String get clickToAdd => 'Tap the button below to add a channel';

  @override
  String get addEmailChannel => 'Add Email Channel';

  @override
  String get editEmailChannel => 'Edit Email Channel';

  @override
  String get testAndSave => 'Test & Save';

  @override
  String get testOnly => 'Test only';

  @override
  String get turnOn => 'Turn On';

  @override
  String get turnOff => 'Turn Off';

  @override
  String get fieldRequired => 'Required';

  @override
  String fillRequiredFieldsNamed(String fields) {
    return 'Save failed: please fill in the following fields: $fields';
  }

  @override
  String get channelName => 'Channel Name';

  @override
  String get confirmDelete => 'Confirm delete';

  @override
  String deleteChannelConfirm(String name) {
    return 'Delete channel \"$name\"? Its credentials and health record will be removed; records already pushed are unaffected.';
  }

  @override
  String deleteKeywordConfirm(String keyword) {
    return 'Delete keyword \"$keyword\"? It will stop taking part in filtering.';
  }

  @override
  String get autoSavePath => 'Auto-save Path';

  @override
  String get autoSavePathDesc =>
      'Where daily archived notification history JSON files are saved';

  @override
  String get archivePathDefault => 'Default (app-private directory)';

  @override
  String get chooseFolder => 'Choose Custom Folder';

  @override
  String get resetToDefault => 'Reset to Default';

  @override
  String get archivePathUpdated => 'Auto-save path updated';

  @override
  String get archivePathReset => 'Auto-save path reset to default';

  @override
  String get testPassed => '✅ Verified';

  @override
  String get testFailed => '❌ Verification Failed';

  @override
  String get testPassedSaved => 'Test passed, config saved';

  @override
  String verifyFailed(String msg) {
    return 'Verification failed: $msg';
  }

  @override
  String get testing => 'Testing…';

  @override
  String get channelNameHint => 'e.g. QQ Mail';

  @override
  String get smtpHost => 'SMTP Server';

  @override
  String get smtpPort => 'Port';

  @override
  String get smtpAccount => 'SMTP Account';

  @override
  String get smtpPassword => 'Password / Auth Code';

  @override
  String get fromEmail => 'From';

  @override
  String get toEmail => 'To';

  @override
  String get useSSL => 'SSL';

  @override
  String get subjectTemplate => 'Subject Template (optional)';

  @override
  String get bodyTemplate => 'Body Template (optional)';

  @override
  String get presetDefault => 'Default';

  @override
  String get presetSimple => 'Simple';

  @override
  String get presetDetailed => 'Detailed';

  @override
  String get presetTime => 'Time';

  @override
  String get presetCode => 'Code';

  @override
  String get presetDevice => 'Device';

  @override
  String get presetStandard => 'Standard';

  @override
  String get presetComplete => 'Complete';

  @override
  String get presetMinimal => 'Minimal';

  @override
  String availableVars(String vars) {
    return 'Variables: $vars';
  }

  @override
  String get webhookSettingsTitle => 'Webhook Channels';

  @override
  String get webhookUrlRequired => 'Please enter a Webhook URL first';

  @override
  String get webhookChannelNewTitle => 'New webhook channel';

  @override
  String get noWebhookChannels => 'No webhook channels yet';

  @override
  String get channelUntitled => 'Untitled channel';

  @override
  String get saveFailedPrefix => 'Save failed: ';

  @override
  String get webhookErrUrlRequired => 'Save failed: a Webhook URL is required';

  @override
  String get webhookErrUrlInvalid =>
      'Save failed: the Webhook URL must start with http(s)://';

  @override
  String get webhookCleartextWarning =>
      'Cleartext HTTP is blocked by the system: this app forbids cleartext traffic, so pushes and probes on this channel will fail. Use an https:// address instead.';

  @override
  String get webhookErrSecretRequired =>
      'Save failed: this platform requires a credential (signing secret or token); requests without it are rejected';

  @override
  String get addChannel => 'Add Channel';

  @override
  String get webhookDesc1 =>
      'Multiple Webhook channels can be configured at once, each with its own switch';

  @override
  String get webhookDesc2 => 'Auto-detect WeCom, DingTalk, Feishu formats';

  @override
  String get webhookDesc3 => 'Newly added channels are enabled by default';

  @override
  String get webhookChannelNameHint => 'Optional, e.g. WeCom · Notifications';

  @override
  String get webhookUrlLabel => 'Webhook URL';

  @override
  String get webhookUrlPlaceholder => 'https://example.com/webhook';

  @override
  String get webhookSecretLabel => 'Signing Secret (optional)';

  @override
  String get webhookSigned => 'Signed';

  @override
  String get webhookTemplateLabel => 'Push Template (optional)';

  @override
  String get webhookFormatLabel => 'Message Format';

  @override
  String get webhookHttpMethodLabel => 'Request Method';

  @override
  String get webhookHeadersLabel => 'Custom Headers (optional)';

  @override
  String get webhookHeadersHint =>
      'One per line as Name: Value, e.g. X-Api-Key: xxx';

  @override
  String get feishuMarkdownDowngradeHint =>
      'Feishu custom bots do not support markdown. Messages are sent as plain text (markdown symbols shown as-is). Consider using text format.';

  @override
  String get webhookTemplateHint =>
      'Leave empty to use the preset; supported variables:';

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
  String get platformGeneric => 'Generic JSON';

  @override
  String get platformWechatDesc => 'Text format push';

  @override
  String get platformFnthinkDesc =>
      'Your own Fnthink endpoint: the URL carries the endpoint secret; POST JSON, 2xx means accepted';

  @override
  String get platformGenericDesc => 'Custom JSON format';

  @override
  String get channelTypeLabel => 'Channel Type';

  @override
  String get channelTypeAuto => 'Auto Detect';

  @override
  String channelTypeAutoWith(String type) {
    return 'Auto Detect ($type)';
  }

  @override
  String get selectChannelType => 'Select Channel Type';

  @override
  String get channelTypeWechat => 'WeCom Bot';

  @override
  String get channelTypeDingtalk => 'DingTalk Bot';

  @override
  String get channelTypeFeishu => 'Feishu Bot';

  @override
  String get channelTypeTelegram => 'Telegram';

  @override
  String get channelTypeBark => 'Bark';

  @override
  String get channelTypeServerChan => 'ServerChan';

  @override
  String get channelTypePushPlus => 'PushPlus';

  @override
  String get channelTypeGeneric => 'Generic Webhook';

  @override
  String get signingHintWechat =>
      'Secret generated after enabling signature verification for WeCom bot';

  @override
  String get signingHintDingtalk =>
      'Secret generated after enabling sign verification for DingTalk bot (starts with SEC)';

  @override
  String get signingHintFeishu =>
      'Secret generated after enabling signature verification for Feishu custom bot';

  @override
  String get signingHintTelegram =>
      'Telegram uses Bot Token auth, no signing secret needed';

  @override
  String get signingHintBark =>
      'Bark uses device Key auth, no signing secret needed';

  @override
  String get signingHintServerChan =>
      'ServerChan uses SendKey auth, no signing secret needed';

  @override
  String get signingHintPushPlus =>
      'PushPlus uses Token auth, no signing secret needed';

  @override
  String get signingHintGeneric =>
      'Secret for your server to verify the signature (sent via X-Signature header)';

  @override
  String get msgFormatDefault => 'Default Format';

  @override
  String get msgFormatText => 'Plain Text';

  @override
  String get urlEmpty => 'Empty';

  @override
  String get urlPlaceholder => 'Enter Webhook URL';

  @override
  String get permSettingsTitle => 'Permissions';

  @override
  String get essentialPerms => 'Essential Permissions';

  @override
  String get notifAccessPerm => 'Notification Access';

  @override
  String get allowNotifications => 'Allow Notifications';

  @override
  String get ignoreBatteryOpt => 'Ignore Battery Optimization';

  @override
  String get vendorBgSettings => 'Vendor Background Settings';

  @override
  String get xiaomiAutoStart => 'Xiaomi Auto-start';

  @override
  String get meizuBgRun => 'Meizu Background';

  @override
  String get huaweiProtected => 'Huawei Protected Apps';

  @override
  String get oppoAutoStart => 'OPPO Auto-start';

  @override
  String get vivoBgStart => 'vivo Background Start';

  @override
  String get samsungSettings => 'Samsung Settings';

  @override
  String get nativeAndroid => 'Native Android Settings';

  @override
  String get optionalPerms => 'Optional Permissions';

  @override
  String get smsPerm => 'SMS Permission';

  @override
  String get smsPermDesc => 'Read SMS sender and content';

  @override
  String get phonePerm => 'Phone Permission';

  @override
  String get phonePermDesc => 'Get call number and status';

  @override
  String get appListPerm => 'App List Permission';

  @override
  String get appListPermDesc => 'Improves accuracy of specific features';

  @override
  String get appListPermTitle => 'App List Permission Required';

  @override
  String get appListPermMsg =>
      'This permission is used to read the installed app list, which enables notification filtering by app.\n\nTap \"Allow\" to open system settings and grant it manually.';

  @override
  String get appListPermGuideTitle =>
      'App-List Access Must Be Granted by the System';

  @override
  String get appListPermGuideMsg =>
      'The system calls this “Read installed apps” (some ROMs place it under Permissions, others under Other permissions or App permissions).\n\n“Open settings” takes you to this app’s system page: find that item and allow it; it takes effect when you return to the app.';

  @override
  String get autostartGuideTitle =>
      'Auto-start Is Enabled in Your Vendor Settings';

  @override
  String get autostartGuideMsg =>
      'Auto-start is not a standard Android permission: each vendor keeps it in its own manager app. There is no unified switch, and apps cannot request it.\n\n“Open settings” jumps to the page your device provides: set this app to “allow auto-start”; it takes effect when you return to the app.';

  @override
  String get appListPermExtra =>
      'Used to get installed apps list for app-based notification filtering';

  @override
  String get appListPermUnknown =>
      'This system version reports no explicit state; access is determined by whether the app list can actually be read';

  @override
  String get clickToSettings => 'Tap to open settings';

  @override
  String get samsungSmartManagerDesc =>
      'Add this app to auto-start whitelist in Smart Manager';

  @override
  String get nativeBatteryOptDesc =>
      'Confirm battery optimization is disabled in system settings';

  @override
  String get exactAlarmTitle => 'Exact Alarm (On-time Push)';

  @override
  String get exactAlarmDesc =>
      'Delayed/scheduled pushes fire on time; requires a system grant on Android 12 and above';

  @override
  String get exactAlarmGranted => 'Granted';

  @override
  String get exactAlarmNeedGrant => 'Tap to grant';

  @override
  String get keepAliveGuideTitle => 'Keep-alive Guide';

  @override
  String get keepAliveGuideDesc =>
      'Some systems restrict background services, which may prevent notifications from arriving. The following steps improve reliability:';

  @override
  String get keepAliveStep1 => 'Set battery optimization to Unrestricted';

  @override
  String get keepAliveStep2 => 'Allow auto-start';

  @override
  String get keepAliveStepAssoc =>
      'Allow associated start (required on Honor/Huawei)';

  @override
  String get keepAliveStep3 => 'Keep running in background (task lock)';

  @override
  String get keepAliveStep4 => 'Confirm notification access is enabled';

  @override
  String get keepAliveXiaomiTitle =>
      'Xiaomi / Redmi / POCO: these system switches still matter';

  @override
  String get keepAliveXiaomiSteps =>
      'Battery saver → No restrictions (App info → Battery saver)\nBattery optimization → Not optimized (Settings → Apps → Special access)\nAutostart, related startup → Allow (Security app → App management → Permissions)\nLock the app → pull down on its card in Recents\nDisconnect data when locked → Never (Battery & performance → gear)\nSleep mode / overnight saver → Off\nWLAN assistant → Sleep WLAN when locked → Off\nNotification management → Lock screen notifications and banners → Allow';

  @override
  String get keepAliveXiaomiNote =>
      'Names come from Xiaomi\'s official documentation; HyperOS and MIUI builds may word them differently and the paths may differ - use the parent menu in brackets. The app cannot read these switches, so only you can check them.';

  @override
  String get fnthinkSelfCheckDesc =>
      'Runs one receive round and turns this screen\'s readings into copyable text (no message bodies, device codes or signatures).';

  @override
  String fnthinkSelfCheckAt(String at) {
    return 'Collected at: $at';
  }

  @override
  String get fnthinkSelfCheckCopied =>
      'Self-check result copied to the clipboard';

  @override
  String get notes => 'Notes';

  @override
  String get allow => 'Allow';

  @override
  String get reject => 'Reject';

  @override
  String get batteryTitle => 'Battery';

  @override
  String get addRule => 'Add Rule';

  @override
  String get charging => 'Charging';

  @override
  String get notCharging => 'Not Charging';

  @override
  String get reminderSettings => 'Reminder Settings';

  @override
  String get batteryNotifToggle => 'Battery Notification Master Switch';

  @override
  String get notifToggleDesc =>
      'Reminders below only work when this is enabled';

  @override
  String get notifRules => 'Notification Rules';

  @override
  String get batteryNotes1 =>
      'Low battery alerts only trigger when not charging';

  @override
  String get batteryNotes2 => 'Alert resets when battery rises above threshold';

  @override
  String get batteryNotes3 =>
      'Battery notifications run together with the notification listener service';

  @override
  String get batteryNotes4 =>
      'Tap a rule to edit it; swipe or long-press to delete';

  @override
  String get closeBatteryOpt => 'Disable Battery Optimization';

  @override
  String get batteryOptDesc =>
      'After the screen turns off, the system may restrict background activity and interrupt the notification listener service';

  @override
  String get ruleStartCharging => 'Push when the charger is connected';

  @override
  String get ruleStopCharging => 'Push when the charger is disconnected';

  @override
  String ruleAboveThreshold(int n) {
    return 'Push when battery reaches $n%';
  }

  @override
  String ruleBelowThreshold(int n) {
    return 'Push when battery below $n%';
  }

  @override
  String ruleEqualThreshold(int n) {
    return 'Push when battery equals $n%';
  }

  @override
  String get ruleUnknown => 'Unknown rule type';

  @override
  String get confirmDeleteRule => 'Confirm Delete';

  @override
  String confirmDeleteRuleMsg(String title) {
    return 'Delete rule \"$title\"?';
  }

  @override
  String get editRule => 'Edit Rule';

  @override
  String get ruleType => 'Rule Type';

  @override
  String get startCharging => 'Start Charging';

  @override
  String get stopCharging => 'Stop Charging';

  @override
  String get belowValue => 'Below Value';

  @override
  String get aboveValue => 'Above Value';

  @override
  String get equalValue => 'Equal Value';

  @override
  String get threshold => 'Threshold (%)';

  @override
  String get customTitle => 'Custom Title (optional)';

  @override
  String get customTitleHint => 'Leave empty to use the default title';

  @override
  String get batteryReminder => 'Battery Reminder';

  @override
  String get setDeviceName => 'Set Device Name';

  @override
  String get deviceNameLabel => 'Device Name';

  @override
  String get author => 'Author: fnthinklevi';

  @override
  String get ruleListTitle => 'Rule Management';

  @override
  String get ruleNew => 'New Rule';

  @override
  String get ruleNoCondition => 'No conditions';

  @override
  String get ruleNoAction => 'No actions';

  @override
  String get ruleListEmpty => 'No rules yet';

  @override
  String get ruleAddFirst => 'Add Your First Rule';

  @override
  String rulePriorityBadge(int n) {
    return 'Priority $n';
  }

  @override
  String get ruleGuideTitle => 'Rule Constraints Intro';

  @override
  String get ruleGuideAdd => 'Add Rule';

  @override
  String get ruleGuideAddDesc =>
      'Tap \"+\" in the top bar or the floating button to create a new rule';

  @override
  String get ruleGuideCondition => 'Set Conditions';

  @override
  String get ruleGuideConditionDesc =>
      'Configure the IF conditions (app package, keyword, time, etc.)';

  @override
  String get ruleGuideAction => 'Add Actions';

  @override
  String get ruleGuideActionDesc =>
      'Configure the THEN actions (push notification, silent ignore, etc.)';

  @override
  String get ruleGuideEnable => 'Enable Rule';

  @override
  String get ruleGuideEnableDesc =>
      'Toggle to control whether the rule takes effect; disabled rules won\'t run';

  @override
  String get ruleGuideTip =>
      'Tip: rules run by priority; execution stops after the first match. Edit a rule to adjust priority.';

  @override
  String get ruleGuideGotIt => 'Got It';

  @override
  String get ruleHelp => 'Help';

  @override
  String get ruleAddTooltip => 'Add Rule';

  @override
  String ruleDeleteMsg(String name) {
    return 'Delete rule \"$name\"?';
  }

  @override
  String get ruleEditTitle => 'Edit Rule';

  @override
  String get ruleName => 'Rule Name';

  @override
  String get ruleNameHint => 'Enter rule name';

  @override
  String get ruleDescription => 'Description';

  @override
  String get ruleDescriptionHint => 'Optional: describe what this rule does';

  @override
  String get ruleConditions => 'Conditions (IF)';

  @override
  String get ruleActions => 'Actions (THEN)';

  @override
  String get ruleAddCondition => 'Add Condition';

  @override
  String get ruleAddAction => 'Add Action';

  @override
  String get rulePriority => 'Rule Priority';

  @override
  String get rulePriorityNote =>
      'Higher priority runs first; equal priority runs in add order';

  @override
  String get rulePDefault => 'Default (0)';

  @override
  String get rulePLow => 'Low (50)';

  @override
  String get rulePMedium => 'Medium (100)';

  @override
  String get rulePHigh => 'High (200)';

  @override
  String get rulePHighest => 'Highest (500)';

  @override
  String get rulePriorityCustom => 'Custom…';

  @override
  String rulePriorityCustomValue(int value) {
    return 'Custom… ($value)';
  }

  @override
  String get rulePriorityCustomTitle => 'Custom Priority';

  @override
  String get rulePriorityCustomHint => 'Integer from 0 to 500';

  @override
  String get rulePriorityCustomInvalid => 'Enter an integer between 0 and 500';

  @override
  String get ruleAppScope => 'Applicable Apps';

  @override
  String get ruleAppScopeAll => 'All apps';

  @override
  String ruleAppScopeExcluded(int n) {
    return '$n apps excluded';
  }

  @override
  String get ruleAppScopeDesc => 'Excluded apps do not match this rule';

  @override
  String get ruleAppPickTitle => 'Select Applicable Apps';

  @override
  String get ruleAppNoPermission => 'No permission to read the app list';

  @override
  String get ruleMergeWindowRow => 'Merge wait duration';

  @override
  String ruleMergeWindowSummary(int n) {
    return 'Wait ${n}s';
  }

  @override
  String get ruleMergeWindowPresets => 'Presets (tap to fill in):';

  @override
  String get ruleMergeWindowInvalid =>
      'Enter an integer between 5 and 86400 (minimum 5s)';

  @override
  String get historyActionBlockAppShort => 'Block app';

  @override
  String get historyActionBlockContentShort => 'Block text';

  @override
  String get historyBlockContentDialogTitle => 'Add blacklist keyword';

  @override
  String get historyBlockContentEditHint =>
      'Editable; notifications containing this text will be blocked';

  @override
  String get historyBlockContentSuccess => 'Keyword added to blacklist';

  @override
  String get historyBlockContentDuplicate => 'Keyword already in the blacklist';

  @override
  String historyBlockAppRemoved(String app) {
    return 'Removed \"$app\" from the push allowlist';
  }

  @override
  String historyBlockAppAdded(String app) {
    return 'Added \"$app\" to the blocked list';
  }

  @override
  String historyBlockAppAlreadyBlocked(String app) {
    return '\"$app\" is already in the blocked list';
  }

  @override
  String get historyBlockNoAppName =>
      'This record has no app info; cannot block';

  @override
  String get historyBlockNoText => 'This record has no text to block';

  @override
  String get ruleSelect => 'Please select';

  @override
  String get ruleEditCondition => 'Edit Condition';

  @override
  String get ruleAddConditionTitle => 'Add Condition';

  @override
  String get ruleConditionType => 'Condition Type';

  @override
  String get ruleConditionValue => 'Value';

  @override
  String get ruleLogic => 'Logic Operator';

  @override
  String get ruleEditAction => 'Edit Action';

  @override
  String get ruleAddActionTitle => 'Add Action';

  @override
  String get ruleActionType => 'Action Type';

  @override
  String get ruleDelayTitle => 'Delayed Push Params (fill at least one)';

  @override
  String get ruleDelaySeconds => 'Delay (seconds)';

  @override
  String get ruleDelaySecondsHint => 'e.g. 60 means a 1-minute delay';

  @override
  String get ruleScheduleTime => 'Schedule Time';

  @override
  String get ruleScheduleTimeHint => 'e.g. 22:00 (push when due)';

  @override
  String get ruleBasicInfo => 'Basic Info';

  @override
  String get ruleEnableRule => 'Enable Rule';

  @override
  String get ruleEmptyConditions => 'No conditions yet. Tap to add one';

  @override
  String get ruleEmptyActions => 'No actions yet. Tap to add one';

  @override
  String ruleDelayMinute(int n) {
    return 'Delay $n min';
  }

  @override
  String ruleDelaySecond(int n) {
    return 'Delay $n s';
  }

  @override
  String ruleScheduleAt(String t) {
    return 'Scheduled $t';
  }

  @override
  String get condPackage => 'App Package';

  @override
  String get condTitleContains => 'Title Contains';

  @override
  String get condTitleNotContains => 'Title Not Contains';

  @override
  String get condContentContains => 'Content Contains';

  @override
  String get condContentNotContains => 'Content Not Contains';

  @override
  String get condPriority => 'Priority';

  @override
  String get mergeWindowSeconds => 'Merge Window (seconds)';

  @override
  String get mergeWindowHint =>
      'Default 5 s; notifications from the same app within this window are merged into one push';

  @override
  String get condTimeRange => 'Time Range';

  @override
  String get condRegex => 'Regex';

  @override
  String get condChargingState => 'Charging state';

  @override
  String get condNetworkType => 'Network type';

  @override
  String get condUnknown => 'Unrecognized condition type';

  @override
  String get hintPackage => 'e.g. com.example.app';

  @override
  String get hintKeyword => 'Enter keyword';

  @override
  String get hintPriority => 'High/Medium/Low';

  @override
  String get hintTimeRange => '09:00-18:00';

  @override
  String get hintRegex => 'Regex';

  @override
  String get hintUnknown =>
      'This app does not know that condition type, so it never matches (it is not compared against the title). The raw type is kept as written when saving.';

  @override
  String hintAllowedValues(String values) {
    return 'One of: $values (case-insensitive). Never matches when this device cannot read that value.';
  }

  @override
  String get actionPush => 'Push Notification';

  @override
  String get actionSilent => 'Silent Ignore';

  @override
  String get actionDelay => 'Delayed Push';

  @override
  String get actionMerge => 'Merge Push';

  @override
  String get actionRecord => 'Record Only';

  @override
  String get actionPushDesc => 'Push to configured channels';

  @override
  String get actionSilentDesc => 'Don\'t push, process silently';

  @override
  String get actionDelayDesc => 'Push after a delay';

  @override
  String get actionMergeDesc => 'Merge notifications from the same app';

  @override
  String get actionRecordDesc => 'Record to history only, no push';

  @override
  String get logicAnd => 'And';

  @override
  String get logicOr => 'Or';

  @override
  String get keywordTitle => 'Keyword Filter';

  @override
  String get keywordWhitelist => 'Whitelist';

  @override
  String get keywordBlacklist => 'Blacklist';

  @override
  String get keywordWhitelistHint => 'Enter whitelist keyword';

  @override
  String get keywordBlacklistHint => 'Enter blacklist keyword';

  @override
  String get keywordWhitelistDesc =>
      'Whitelist: a notification containing any keyword is pushed even if the app is not selected (highest priority)';

  @override
  String get keywordBlacklistDesc =>
      'Blacklist: a notification containing any keyword will not be pushed even if the app is selected';

  @override
  String get keywordWhitelistEmpty => 'No whitelist keywords';

  @override
  String get keywordBlacklistEmpty => 'No blacklist keywords';

  @override
  String get initializing => 'Initializing…';

  @override
  String get loadWebhook => 'Loading Webhook config…';

  @override
  String get loadBattery => 'Loading battery config…';

  @override
  String get loadRecords => 'Loading notification records…';

  @override
  String get loadFilter => 'Loading filter config…';

  @override
  String get initUpdate => 'Initializing update service…';

  @override
  String get initComplete => 'Initialization complete';

  @override
  String get initFailed => 'App startup failed';

  @override
  String get initFailedMsg =>
      'DI initialization failed, please restart the app';

  @override
  String initTimeout(int seconds) {
    return 'Initialization did not complete within $seconds seconds';
  }

  @override
  String get retry => 'Retry';

  @override
  String get startupDbStalled =>
      'The database is held by a leftover background connection, so startup cannot continue. Tap \"Restart app\" to recover (saved data is not affected).';

  @override
  String get restartApp => 'Restart app';

  @override
  String get databaseUnavailableTitle => 'Database unavailable';

  @override
  String get databaseUnavailableBody =>
      'The encrypted database could not be opened. Your data was kept; tap Retry to try again.';

  @override
  String get secureStorageUnavailableTitle => 'Secure storage unavailable';

  @override
  String get secureStorageUnavailableBody =>
      'The encryption key can no longer be decrypted (the Android Keystore master key failed), and Retry cannot fix it. Go to system settings → Apps → Notification Push Assistant → Storage → Clear data, then reopen. History and pairings will be erased; the app will not do that for you.';

  @override
  String get databaseRecoveryTitle => 'Old database backup found';

  @override
  String databaseRecoveryBody(String time, String size) {
    return 'A backup from before the rebuild was found: $time, $size. Restoring replaces the current database with this backup; the current database is saved aside first, not deleted.';
  }

  @override
  String get databaseRecoveryConfirm => 'Restore';

  @override
  String get databaseRecoveryDone =>
      'Restored from the old backup. Refreshing page data.';

  @override
  String databaseRecoveryFailed(String reason) {
    return 'The old backup failed the integrity check; nothing was overwritten: $reason';
  }

  @override
  String get databaseMigrationBackupTitle => 'Database upgrade did not finish';

  @override
  String databaseMigrationBackupBody(String time, String size) {
    return 'A pre-upgrade copy was saved automatically: $time, $size. You can restore it (the current database is saved aside first) or retry the upgrade.';
  }

  @override
  String get databaseMigrationRestore => 'Restore backup';

  @override
  String get databaseMigrationRestoreDone =>
      'The pre-upgrade backup was restored and the database reopened. Reopen the app to finish loading.';

  @override
  String databaseMigrationRestoreFailed(String reason) {
    return 'Restoring the pre-upgrade backup failed; the current database was not overwritten: $reason. The pre-upgrade backup is still in place.';
  }

  @override
  String pageInitFailed(String e) {
    return 'Page init failed: $e';
  }

  @override
  String get unknownError => 'Unknown error';

  @override
  String testFailedMsg(String e) {
    return 'Test failed: $e';
  }

  @override
  String get iconDefault => 'Default';

  @override
  String get iconBlue => 'Blue';

  @override
  String get iconCyan => 'Cyan';

  @override
  String get iconTeal => 'Teal';

  @override
  String get iconMint => 'Mint';

  @override
  String get iconGreen => 'Green';

  @override
  String get iconYellow => 'Yellow';

  @override
  String get iconOrange => 'Orange';

  @override
  String get iconRed => 'Red';

  @override
  String get iconPink => 'Pink';

  @override
  String get iconRose => 'Rose';

  @override
  String get iconPurple => 'Purple';

  @override
  String get iconIndigo => 'Indigo';

  @override
  String get iconBrown => 'Brown';

  @override
  String get iconGray => 'Gray';

  @override
  String get iconGraphite => 'Graphite';

  @override
  String get iconBlack => 'Black';

  @override
  String get appIconTitle => 'App Icon';

  @override
  String currentIcon(String label) {
    return 'Current: $label';
  }

  @override
  String iconSwitched(String label) {
    return 'Switched to \"$label\", home screen will refresh soon';
  }

  @override
  String get iconSwitchFailed => 'Switch failed';

  @override
  String get done => 'Done';

  @override
  String get refreshAppList => 'Refresh App List';

  @override
  String get appFilterBlockModeInfo =>
      'Mode: Block; with none selected, all app notifications are pushed';

  @override
  String appFilterBlockModeSelected(int n) {
    return '$n app(s) selected — notifications from these apps will NOT be pushed';
  }

  @override
  String get appFilterAllowModeInfo =>
      'Mode: Allow; with none selected, all app notifications are pushed (default)';

  @override
  String appFilterAllowModeSelected(int n) {
    return '$n app(s) selected — only notifications from these apps will be pushed';
  }

  @override
  String get filterNotifyApps => 'Notify Apps';

  @override
  String get filterBlockApps => 'Block Apps';

  @override
  String get searchAppHint => 'Search app name or package';

  @override
  String get showSystemApps => 'Show System Apps';

  @override
  String get selectAll => 'Select All';

  @override
  String get deselectAll => 'Clear All';

  @override
  String get invertSelection => 'Invert';

  @override
  String selectedCount(int n) {
    return 'Selected $n';
  }

  @override
  String selectedCountTotal(int visible, int total) {
    return 'Selected $visible / $total total';
  }

  @override
  String unselectedCount(int n) {
    return 'Unselected $n';
  }

  @override
  String get noAppsFound => 'No apps found';

  @override
  String refreshFailed(String e) {
    return 'Refresh failed: $e';
  }

  @override
  String get appFilterNoPermPrompt =>
      'No permission to read the app list, app filtering is unavailable.\nTap here to grant the \"read app list\" permission';

  @override
  String get smsMonitor => 'SMS Monitoring';

  @override
  String get smsMonitorTotalDesc =>
      'When off, no SMS will be monitored or pushed';

  @override
  String get simFilterTitle => 'SIM to Monitor';

  @override
  String get simFilterDesc => 'Applies to both SMS and calls';

  @override
  String get simFilterSingleSim =>
      'Only one SIM detected on this device; no selection needed';

  @override
  String get simFilterAll => 'All';

  @override
  String get simFilterSim1 => 'SIM 1 only';

  @override
  String get simFilterSim2 => 'SIM 2 only';

  @override
  String get simFilterRemindTitle => 'Some SMS may not be identifiable by SIM';

  @override
  String get simFilterRemindMsg =>
      'Due to system limitations (e.g. Xiaomi/HyperOS), some SMS cannot be attributed to a SIM card (notification fallback path). Such SMS are unaffected by this setting and will still be pushed.';

  @override
  String get codeMonitor => 'Monitor Verification Codes';

  @override
  String get codeMonitorDesc =>
      'When off, SMS containing verification codes will not be pushed';

  @override
  String get widgetBrandCurrentDevice => 'Your device';

  @override
  String get statsToday => 'Today';

  @override
  String get statsTotal => 'Total';

  @override
  String get statsApps => 'Apps';

  @override
  String get statsTrend => 'Last 7 Days Trend';

  @override
  String get statsNoData => 'No data';

  @override
  String get statsRank => 'App Push Ranking';

  @override
  String get deliverySuccess => 'Sent';

  @override
  String get deliveryPeerDelivered => 'Delivered';

  @override
  String get deliveryPeerDisplayed => 'Shown on the other device';

  @override
  String get deliveryFailed => 'Failed';

  @override
  String get deliveryPending => 'Sending';

  @override
  String get deliveryQueued =>
      'Queued on server · waiting for the target to come online';

  @override
  String get deliveryNotAccounted => 'Not accounted';

  @override
  String get deliveryUnknown => 'Status unknown';

  @override
  String get deliveryPausedNotSent => 'Paused · not sent';

  @override
  String get deliveryBackupDisabled => 'Backup channel not enabled';

  @override
  String get deliveryNotRouted => 'Not sent this round';

  @override
  String get pushPausedByUser => 'Paused by user';

  @override
  String get deliveryNotPushed => 'Not sent';

  @override
  String get deliveryBlacklistNotPushed => 'Not sent · blacklist';

  @override
  String get deliveryViaBackupTag => 'Backup';

  @override
  String get pushNow => 'Push Now';

  @override
  String get pushAgain => 'Send Again';

  @override
  String historyTallyTotal(int n) {
    return 'across $n channels';
  }

  @override
  String historyTallyDone(int n) {
    return '$n ok';
  }

  @override
  String historyTallyFailed(int n) {
    return '$n failed';
  }

  @override
  String historyTallyBlacklisted(int n) {
    return '$n not sent · blacklist';
  }

  @override
  String historyTallyNotPushed(int n) {
    return '$n not sent';
  }

  @override
  String historyTallyInFlight(int n) {
    return '$n in flight';
  }

  @override
  String historyTallyBackupDisabled(int n) {
    return '$n not enabled';
  }

  @override
  String get historyDeliveryDetail => 'View details';

  @override
  String get historyDeliveryDetailTitle => 'Where this went';

  @override
  String get historyChannelRepush => 'Resend this one';

  @override
  String get historyChannelRepushAll => 'Resend all';

  @override
  String historyChannelRepushGone(Object n) {
    return '$n of these were removed and can\'t be resent';
  }

  @override
  String get deliveryRetryHelpShort =>
      'About automatic retries and “no receipt”';

  @override
  String get deliveryRetryHelpTitle => 'Automatic retries and receipts';

  @override
  String get deliveryRetryHelpBody =>
      '· Will retry: network errors, HTTP failures, and rate limits. It retries 3 times on the spot (starting at about 2 s, growing each time); if it still fails, the request enters the cross-process replay queue (up to 3 times, about 15 minutes apart, within 24 hours).\n· Won\'t retry: business-level rejections (for example a WeCom errcode other than 0, a bad signature, or a keyword mismatch). Retrying cannot succeed and may keep flooding the peer\'s chat.\n· Email channels have no outbound queue: a failure is final and is not retried automatically.\n· “No receipt” means this device still has no conclusion 30 minutes after sending, and the sweep runs only when the app opens or returns to the foreground (there is no background timer). It does not mean the channel failed, and it does not mean the peer did not receive it.';

  @override
  String get privacyOverviewTitle => 'Privacy Policy Overview';

  @override
  String get privacyOverviewContent =>
      'NoticeTransmit (hereinafter referred to as \"this App\") is developed and operated by the Fnthink team. This App takes your privacy seriously. Please read this Privacy Policy carefully before using this App to understand how we collect, use, store, and protect your information.\n\nThis Policy also explains the optional account system (off by default), including account data, the read-only web inbox archive, data export and account deletion; not registering an account does not affect core notification forwarding.\n\nThis Policy applies to all services provided by this App. By installing and using this App, you acknowledge that you have read, understood, and agreed to this Policy.';

  @override
  String get privacyInfoTitle => 'Information We Collect';

  @override
  String get privacyInfoContent =>
      'This App follows the principle of \"minimum necessary\" and only collects information required for core functionality:\n\n1. Notification Content (Local Processing)\n   - The app reads notification content through the system notification listener service\n   - Notification content is matched against rules and filtered by keywords on-device, then forwarded only to the targets you configure: a Webhook, an email address, or an Fnthink device\n   - Apart from those targets you specify, and any read-only web inbox archive you explicitly enable after binding an optional account, notification content is never uploaded to any other server; the Fnthink device route is delivered through a relay server you choose - see sections 7 and 8; for the read-only web inbox archive see item 9 and the Optional Account System section\n   - Bypass wake (notification doorbell, off by default): compares only the notification\'s source app and keyword on-device to trigger a fetch; on a match it silently dismisses that notification, does not forward it, does not write it to message history, and does not store its content\n\n2. Crash Statistics (Tencent Bugly, off by default)\n   - Collected only after you explicitly enable \"Crash Reporting\" under More → settings\n   - The SDK is not initialized and no data leaves the device until enabled; used solely to locate and fix crash issues and improve app stability\n\n3. Push Statistics & History (Local Storage)\n   - Notification records, delivery status, and daily statistics are AES-256 encrypted and stored in a local database\n   - These data stay on your device and are never transmitted externally\n\n4. Delayed Push Queue (Local Storage)\n   - Delay/scheduled push tasks from the rule constraints are persisted locally and survive reboots\n\n5. Basic Status (local display and L1 read-only queries)\n   - Battery level and charging status are used for the home page display; paired devices may use L1 basic status queries through the Fnthink relay to read this device\'s battery, battery temperature, cellular/Wi-Fi signal, network state, device info, storage and memory on a read-only basis, returning only the single requested item and never reading notifications, SMS, contacts, location, photos or other private content\n\n6. Installed App List (Local Use)\n   - Used for rule constraint condition configuration, app filtering, remote-trigger app filtering, and selecting the doorbell app for Bypass wake; used on-device only and the app list is never uploaded\n   - Some systems require you to allow access to installed apps in system settings; until granted, the affected picker shows a permission prompt and guides you to system settings\n\n7. Fnthink Push (device-to-device, or a third party pushing to your phone via an endpoint — requires your explicit consent)\n   - Only after you use Fnthink Push and give a one-time, explicit in-app consent are messages relayed through the server you choose to reach the target device; if you do not use it or do not consent (and do not enable the read-only web inbox archive), notification content never leaves this device\n   - While undelivered, the message body is encrypted and stored on the server for at most 7 days, then deleted immediately upon delivery or expiry\n   - Pairing codes and the identity private key are never uploaded; the server and audit logs keep only the metadata needed for delivery (no message bodies)\n   - If you self-host the Fnthink Push server, the above relay and retention rules are enforced by your own server, and the data stays within infrastructure you control\n   - Remote reading (off by default, one item at a time): only after you turn on a switch under \"Readable remotely\" for that item and grant the system permission can a paired device read that item back through the same relay (e.g. the call-log entries matching a keyword, the current location (latitude, longitude, altitude, accuracy and address) fetched immediately on request, a photo taken on this device, or the contacts matching a name or number); turning the switch off takes effect immediately\n   - Photo capture: the photo file stays on the device that took it (the gallery on Android 10+, the app\'s pictures directory on 9 and below); the image is relayed with the reply message through the server you choose to the device that asked for it, and is stored in both sides\' message history. Like the other remote reads, it is off by default and enabled one item at a time; turning it off stops it immediately\n   - Searching SMS may also include the retention this device already holds (off by default): that store holds the bodies the SMS listener put into the local database, and this switch only decides whether a peer may search it; off, only the system SMS database is queried\n   - ⚠ If the instance is run by someone else: that server encrypts stored bodies with its own key, so \'no plaintext body on the server\' describes the storage form, not what its operator can read — delivery metadata and operations logs are in their hands too. This is the same kind of decision as configuring a webhook target: only connect to instances you trust\n\n8. Remote Control (between paired Fnthink devices)\n   - L1 messages and read-only basic status queries: available once paired, limited to plain-text messages and the six basic status queries listed in section 5; no arguments are accepted, and notifications, SMS, contacts, location, photos or other private content are never read\n   - L2 app actions (off by default, granted item by item): within the permissions you grant, a paired device may make this device ring/vibrate, launch a registered shortcut, toggle a delivery channel, push device status, return recent notification text, search SMS by keyword, fetch current location, take a photo, or search call logs/contacts by keyword; actions involving sensitive content or system permissions additionally require the matching on-device switch (such as \"Readable remotely\" or the SMS listener switch) and the system permission\n   - L3 system settings (all off by default, granted item by item, on-device confirmation required before every execution): may request changes to notification access, exact alarms, battery optimization, autostart, notification listener/receiving switches, or reply to a notification\n   - Replies and receipts from the above remote reads and actions are relayed through the server you choose and stored in both sides\' message history; turning the corresponding switch off or revoking the grant takes effect immediately\n\n9. Optional Account System (Off by Default)\n   - Only after you register, sign in and bind a device on the site you choose are a username, email address, password hash (scrypt), session cookie, optional TOTP ciphertext and recovery-code hashes, device bindings and (when enabled) device status snapshots submitted to that site\'s account database; skipping registration does not affect notification forwarding, Fnthink Push or remote control\n   - Optional avatar: this is an optional feature; by default a locally generated initial-letter avatar is used and no data is uploaded; only when you actively choose an image to change your avatar is the image first compressed locally on the device or in the current browser (at most 256×256 and 64 KB), then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64 KB, with EXIF and trailing data stripped) before storing it statically in the server-side account database of the currently selected site (not end-to-end encrypted) for display across devices under your account on that site; different sites do not share avatars; when you change the avatar, reset to the default avatar, sign out (local cache is cleared) or delete the account, the server-side image and local cache are deleted according to the respective rules, and data exports include the avatar\n   - A device that turns on \"Read-only web inbox\" uploads encrypted notification title, body, app, package name and time to that site\'s account database; the server holds the decryption subkey (not end-to-end encrypted) and can decrypt records for read-only display after unlock; records are kept for 7 days by default with at most 200 per account (a deployment may configure 1–90 days / 1–1000 records), and expired records are deleted automatically\n   - The personal center can export account data or delete the account; uninstalling the app removes only local data and is not the same as deleting the account, server-side bindings, status snapshots or archives; see the Optional Account System (Off by Default) section for the full details';

  @override
  String get privacyNoCollectTitle => 'Information Not Collected by Default';

  @override
  String get privacyNoCollectContent =>
      'Apart from forwarding notification content to the channels you configure, relaying messages between paired devices through the Fnthink server you choose, and data you submit by registering / signing in to the optional account or by enabling the read-only web inbox archive, this App does not collect or upload your personal privacy information on its own. The following data is read and returned on a paired device\'s request only after you enable the corresponding feature item by item and grant the system permission, or is used only for local features:\n\n• Contacts and SMS content (SMS notification recognition/forwarding requires READ_SMS/RECEIVE_SMS; remote SMS search and the locally retained SMS under \"Readable remotely\" require the SMS listener to be on and are granted item by item)\n• Location (only after the Location switch is on and location permission is granted: fetched immediately on request and returned with current latitude, longitude, altitude, accuracy and address)\n• Call logs (only after the Call Log switch is on and permission granted: searched by keyword and returned)\n• Recent notification text (returned through the relay only after the L2 action is granted item by item)\n• Photos and file contents (the gallery and arbitrary files are never scanned or uploaded; written only to a location you choose when you export history or save an update APK, or when a remote photo is saved to the gallery or app pictures directory)\n• Camera frames (used only for QR pairing and remote photo capture you authorize; this App never collects microphone data)\n• This App does not ask you to provide your name, ID number, phone number or other personal identifiers (the optional account needs only a username, email and password, plus a TOTP secret and recovery codes if you enable two-step verification); names and numbers in contacts, SMS and call logs are read and returned by keyword only after the item-by-item grants above\n\nIf you decline authorization, the related optional features will be unavailable, but core notification forwarding remains unaffected.';

  @override
  String get privacyShareTitle => 'Information Sharing & Disclosure';

  @override
  String get privacyShareContent =>
      'This App never sells, rents, or trades your personal information. Information is only shared in the following circumstances:\n\n1. Forwarding Targets You Configure\n   - Once you configure Webhook (WeCom, DingTalk, Feishu, Telegram, Bark, ServerChan, PushPlus) or SMTP email, the notification content you choose to forward is sent to these third-party platforms you specified\n   - No data is transmitted externally until you explicitly configure a target address\n\n2. Third-Party Crash Statistics (Tencent Bugly, off by default)\n   - Crash stack traces and basic device environment info are shared only after you opt in, for issue fixing\n\n3. Fnthink Push and Remote Control (requires your explicit consent and item-by-item grants)\n   - When you use Fnthink Push or remote control, messages, returned content and receipts are relayed through the Fnthink relay server you choose to the target or paired device; that server may be self-hosted or a third-party instance you trust, and its data rules are described in section 7\n   - Remote reads and L2/L3 actions are provided only to paired devices you authorize and are never shared with other third parties\n\n4. Optional Account Services (only after you register, sign in, bind a device or enable archiving)\n   - Account data, device bindings, status snapshots, optional avatars and web archives are stored only on the account site you choose and are not shared with other sites or third parties; official instances are operated by the project, while self-hosted or third-party instances are operated by their deployers\n   - Avatars are optional: a locally generated initial-letter avatar is used by default and nothing is uploaded; only when you actively change it is the image first compressed locally on the device or in the browser (at most 256×256 and 64 KB) and then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64 KB, with EXIF and trailing data stripped) before storing it in the chosen site\'s account database (not end-to-end encrypted), with no sharing between sites\n   - Transactional emails are delivered through the SMTP provider configured for that instance; human verification is provided by the site\'s configured Cap (self-hosted), Cloudflare Turnstile or hCaptcha, which may process IP address, browser environment and interaction data\n   - Web archives are shown read-only to the verified account owner only after unlock via email code or TOTP / recovery code; the server operator can decrypt archives — see the Optional Account System (Off by Default) section\n\n5. Legal Requirements\n   - Information may be disclosed as required by laws, regulations, or competent authorities';

  @override
  String get privacyStorageTitle => 'Data Storage & Security';

  @override
  String get privacyStorageContent =>
      'This App uses multi-layer security mechanisms to protect your data:\n\n1. Local Database Encryption\n   - Notification history and push statistics are AES-256 encrypted (sqflite_sqlcipher)\n   - Encryption keys are stored in the Android system KeyStore (AndroidKeyStore)\n   - Even if the device is obtained by others, the database content cannot be read directly\n\n2. Sensitive Configuration and Account Sessions\n   - Webhook URLs, SMTP credentials, and TOTP secrets are encrypted with AndroidKeyStore / AES-256-GCM\n   - Optional account session credentials are stored in Android secure storage, isolated per site; the server stores only session token hashes\n   - Custom avatars are cached in the app private directory on this device (isolated per site and account) and are cleared on sign-out, reset to the default avatar or account deletion\n   - Never stored in plain text in SharedPreferences\n\n3. Network Transport Security\n   - HTTPS is enforced site-wide; plain HTTP transmission is prohibited\n   - Admin backend tokens are only passed via HTTP headers, never in URLs\n\n4. Other Security Measures\n   - Two-step verification (TOTP) for the admin backend and the optional account system (accounts also support one-time recovery codes)\n   - App backup is disabled (allowBackup=false) to prevent data leakage via cloud backup\n   - In-app broadcast receivers are hardened against forged notification data\n\n5. Data Retention\n   - You may clear all or part of the push history at any time in the app\n   - Uninstalling the app removes all local data and locally stored account sign-in state, but does not delete a registered optional account, server-side device bindings, status snapshots or web archives; to delete them, unbind devices or delete the account in the personal center\n   - Optional account and web archive data live in an independent account database on the chosen account site: sessions are valid for 7 days, archives are kept for 7 days by default (1–90 days configurable per instance), and security audit logs are kept for at most 90 days; see the Optional Account System (Off by Default) section\n   - Avatars are optional: the default local initial-letter avatar uploads no data; when you actively change it, the image is first compressed on this device (at most 256×256 and 64 KB) and then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64 KB, with EXIF and trailing data stripped) before storing it statically in the chosen site\'s account database (not end-to-end encrypted); changing or resetting the avatar deletes the old server image and old local cache, signing out clears the local cache, deleting the account removes the server-side image, and data exports include the avatar';

  @override
  String get privacyThirdPartyTitle => 'Third-Party Services';

  @override
  String get privacyThirdPartyContent =>
      'This App uses the following third-party services:\n\nTencent Bugly (Crash Statistics, off by default)\n• Provider: Shenzhen Tencent Computer Systems Co., Ltd.\n• Purpose: Collects app crash information for issue diagnosis and fixing only after you explicitly enable \"Crash Reporting\" under More → settings; the SDK stays uninitialized while disabled\n• Privacy Policy: https://privacy.qq.com/\n• Data Collected: Crash stack traces, device model, system version, app version, CPU architecture\n\nForwarding Targets You Configure (Not SDKs)\n• WeCom, DingTalk, Feishu, Telegram, Bark, ServerChan, PushPlus, SMTP email servers\n• This App only sends the notification content you choose to forward to addresses you configured and is not responsible for how third parties process data\n• Refer to the official documentation of the corresponding platform for its privacy policy\n• Fnthink relay server (not an SDK; self-hosted or an instance you trust): only relays paired-device messages and remote-control replies, and does not share them with other third parties; only connect to instances you trust\n\nOptional Account Site and Related Services (Not SDKs; only after you register / sign in / bind a device or enable archiving)\n• Account site (official instance, self-hosted, or a third-party instance): stores account data, sessions, device bindings, status snapshots and (when enabled) encrypted archives; for operator rules see the Optional Account System (Off by Default) section\n• SMTP email provider (configured by the site deployer): delivers address verification, password reset, email-change notices, sign-in alerts, archive unlock codes and deletion notices\n• Human verification service: Cap (self-hosted on the site), Cloudflare Turnstile (https://www.cloudflare.com/privacypolicy/) or hCaptcha (https://www.hcaptcha.com/privacy), depending on site configuration; loaded only when registration, sign-in or risk checks require it, and the third-party widget may process IP address, browser environment and interaction data';

  @override
  String get privacyPermTitle => 'Permission Notes';

  @override
  String get privacyPermContent =>
      'This App follows the principle of least privilege. The complete permission list and purposes are as follows:\n\nCore Permissions (Required):\n• Notification Listener: Read notification content for forwarding and the rule constraints, local Bypass wake (notification doorbell) matching, and returning recent notification text only after the L2 action is granted item by item\n• Internet (INTERNET): Webhook/email push, update checks, and — only when you enable the optional account — sign-in, device binding and status / archive sync (the account feature requires no extra system permissions)\n• Foreground Service (FOREGROUND_SERVICE, etc.): Keeps the notification listener alive for timely delivery\n• Boot Completed (RECEIVE_BOOT_COMPLETED): Automatically restores the listener after reboot\n• Post Notifications (POST_NOTIFICATIONS): Sends local notification prompts\n• Promoted Notifications (POST_PROMOTED_NOTIFICATIONS, Android 16+): Raises the display priority of local Fnthink inbox/remote-execution notifications; silently falls back to normal notifications when not granted\n• Wake Lock (WAKE_LOCK): Wakes the device for delayed/scheduled pushes\n• Exact Alarm (SCHEDULE_EXACT_ALARM): Fires delayed/scheduled pushes and retries on time; falls back to inexact alarms when not granted\n\nAuxiliary Permissions (Optional):\n• L1 basic status queries (available after pairing): a paired device may read this device\'s battery, temperature, signal, network, device info, storage and memory; it never reads notifications, SMS, contacts, location, photos or other private content\n• Battery Optimization Whitelist (REQUEST_IGNORE_BATTERY_OPTIMIZATIONS): Prevents the system from restricting background services\n• SMS (RECEIVE_SMS/READ_SMS): Optional, for SMS notification recognition and forwarding; only after the SMS listener is on and the L2 action \"Search SMS by keyword\" is granted item by item may a paired device search the system SMS database\n• SMS retained on this device (the copy the notification listener stored): needs no extra system permission; only after you turn this switch on under \"Readable remotely\" may a paired device search that store by keyword (off means that store is never queried)\n• Phone State (READ_PHONE_STATE): Optional, for incoming call notification recognition; a paired device may also read cellular signal strength for L1 basic status queries\n• Call Log (READ_CALL_LOG): Optional; only after you enable it under \"Readable remotely\" and grant it may paired devices search this device\'s call log by keyword\n• Location (ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION / ACCESS_BACKGROUND_LOCATION): Optional; only after you enable it under \"Readable remotely\" and grant it (including setting Location to \"Allow all the time\" in system settings) may a paired device get and report this device\'s current location immediately on request (latitude, longitude, altitude, accuracy and address)\n• Camera (CAMERA): Optional, used for QR pairing; only after you enable it under \"Readable remotely\" and grant it may a paired device take one photo on this device (the photo file stays on this device, and the image is relayed with the reply message through the server to the device that asked for it, stored in both sides\' message history; the app must be open on screen)\n• Contacts (READ_CONTACTS): Optional; only after you enable it under \"Readable remotely\" and grant it may a paired device search this device’s contacts by name or number (read-only)\n• Storage (READ/WRITE_EXTERNAL_STORAGE): Export push history JSON and save update APKs\n• Install Unknown Apps (REQUEST_INSTALL_PACKAGES): Installs APKs for in-app updates\n• Query All Packages (QUERY_ALL_PACKAGES): Used for rule constraint condition configuration, app filtering, remote-trigger app filtering, and selecting the doorbell app for Bypass wake; read on-device only and never uploaded. Some systems also require you to allow access to installed apps in system settings; until granted, the affected picker prompts and guides you to grant it\n• Vibrate (VIBRATE): Vibration for push prompts\n• Network State (ACCESS_NETWORK_STATE): Detects network connectivity\n• Wi-Fi State (ACCESS_WIFI_STATE): Reads the current Wi-Fi signal strength for L1 basic status queries\n\nAuxiliary permissions are only used after your explicit authorization and can be revoked anytime in system settings.';

  @override
  String get privacyChildTitle => 'Children\'s Privacy';

  @override
  String get privacyChildContent =>
      'This App is designed for the general public, is not intended for children under 14, and does not knowingly collect children\'s personal information. If you are a minor, please read this Policy with a guardian and use this App only with their consent.';

  @override
  String get privacyRightsTitle => 'Your Rights';

  @override
  String get privacyRightsContent =>
      'You have the following rights regarding the local data and optional account data processed by this App:\n\n• Access: View push history, statistics and the optional avatar in the app; sign in to the web personal center to view bound devices, status snapshots, the optional avatar and (after unlock) web archives\n• Deletion: Clear all or part of the push history at any time; change or reset your avatar (resetting, signing out and account deletion clear the local avatar cache under the respective rules); unbind devices or delete your account in the personal center to remove account data, bindings, status snapshots, the optional avatar and archives; uninstalling the app deletes all local data and locally stored sign-in state (including the local avatar cache), but is not the same as deleting your account\n• Data Portability: Export account data in the personal center (JSON with account profile, active device bindings, optional avatar, decrypted archive records and up to 100 recent security audit events)\n• Withdraw Consent: Disable any authorized permission in system settings at any time; sign out or revoke sessions in the app or on the website, and unbind devices or delete your account in the personal center\n• Right to Know: This Policy is updated as features change and is published in the app';

  @override
  String get privacyUpdateTitle => 'Policy Updates';

  @override
  String get privacyUpdateContent =>
      'This Privacy Policy may be updated from time to time. When changes occur, the updated policy will be published in the app and the \"Last updated\" date at the bottom of this page will be refreshed. Your continued use of this App signifies your agreement to the updated policy.';

  @override
  String get privacyContactTitle => 'Contact Us';

  @override
  String get privacyContactContent =>
      'If you have any questions, comments, or suggestions about this Privacy Policy or data processing, you can reach us through:\n\n• Check the latest version and release notes on the \"More\" page in the app\n• Submit an Issue on GitHub: https://github.com/fnthinklevi/noticeTransmit\n\nWe will respond to your feedback as soon as possible.';

  @override
  String get lastUpdate => 'Last updated: December 27, 2026';

  @override
  String get deliveryLogTitle => 'Delivery Log';

  @override
  String get deliveryLogEmpty =>
      'No delivery log yet (older than the 30-day retention, or this notification predates the feature)';

  @override
  String get backupRestoreTitle => 'Backup & Restore';

  @override
  String get backupSectionTitle => 'Backup Configuration';

  @override
  String get backupSectionShort =>
      'Pack all settings into a single file so they can be restored in one step after switching phones or reinstalling.';

  @override
  String get backupSectionDesc =>
      'Pack all settings into a single file so they can be restored in one step after switching phones or reinstalling.\n\nIncludes: Webhook and email channels (with credentials), notification rules, notification forwarding settings, app filters and keyword lists.\nExcludes: notification history that has already been pushed.\n\nThe file is password-protected; the same password is required to restore, so keep it safe.';

  @override
  String get restoreSectionTitle => 'Restore Configuration';

  @override
  String get restoreSectionDesc =>
      'Choose a backup file and enter its password to restore. When existing configuration is detected, you can choose to overwrite or fill gaps only.';

  @override
  String get backupCreate => 'Create Backup File';

  @override
  String get restorePick => 'Choose a Backup File to Restore';

  @override
  String get backupPasswordTitle => 'Set Backup Password';

  @override
  String get backupPasswordHint =>
      'Password (at least 8 characters; unrecoverable if lost)';

  @override
  String get restorePasswordTitle => 'Enter Backup Password';

  @override
  String get backupTooShort => 'Password must be at least 8 characters';

  @override
  String get backupOk => 'Backup created and saved';

  @override
  String get backupFailed => 'Backup failed: ';

  @override
  String get restoreWrongPassword => 'Wrong password or corrupted file';

  @override
  String get restoreInvalidFile => 'Not a valid backup file';

  @override
  String get restoreConfirmTitle => 'Existing Configuration Detected';

  @override
  String get restoreConflictMsg =>
      'Some configuration already exists. Overwrite replaces all content in the matching categories; Fill gaps leaves existing configuration unchanged.';

  @override
  String get restoreOverwriteAll => 'Overwrite All';

  @override
  String get restoreFillGaps => 'Fill Gaps Only';

  @override
  String get restoreDoneReTest =>
      'Restore completed. Re-run Test for channels with credentials (Webhook/email) to verify them.';

  @override
  String get restoreFailed => 'Restore failed: ';

  @override
  String restoreSkippedInvalid(int n) {
    return 'Skipped $n webhook channels with invalid URLs';
  }

  @override
  String get restorePartialFailed =>
      'Some settings could not be restored; check each settings page';

  @override
  String get backupRestoreSubtitle =>
      'Encrypted backup of channels, rules and settings, restorable on a new device';

  @override
  String get developerDiagEnabled =>
      'Developer diagnostics enabled (rule/merge logs in logcat)';

  @override
  String get developerDiagDisabled => 'Developer diagnostics disabled';

  @override
  String get ruleTesterTitle => 'Rule Tester';

  @override
  String get ruleTesterTooltip =>
      'Rule tester (trace a simulated notification)';

  @override
  String get testerHint =>
      'Enter a simulated notification to see the full trace (filter → rules → action, aligned with the native engine)';

  @override
  String get testerInputSection => 'Simulated notification';

  @override
  String get testerAppPackage => 'App package';

  @override
  String get testerPickApp => 'Pick app';

  @override
  String get testerTitleField => 'Notification title';

  @override
  String get testerContentField => 'Notification content';

  @override
  String get testerPriorityLabel => 'Notify priority';

  @override
  String get testerPriorityHigh => 'High';

  @override
  String get testerPriorityMid => 'Medium';

  @override
  String get testerPriorityLow => 'Low';

  @override
  String testerDeviceStateLine(String charging, String network) {
    return 'Current device state: charging $charging · network $network';
  }

  @override
  String get testerDeviceStateUnavailable => 'unavailable';

  @override
  String get testerStageFilter => '① Filter stage';

  @override
  String get testerStageRules => '② Rule matching';

  @override
  String get testerStageAction => '③ Final action';

  @override
  String get testerAllowed => 'Allowed';

  @override
  String get testerBlocked => 'Blocked';

  @override
  String get testerSrcAppFilter =>
      'Blocked by app filter (app not in or in the current mode\'s selection)';

  @override
  String get testerSrcDefault => 'Default pass (no keyword or app-filter hit)';

  @override
  String get testerNoRules => 'No rule matched → push immediately by default';

  @override
  String get testerRuleHit => 'hit';

  @override
  String get testerRuleMissed => 'miss';

  @override
  String get testerRuleDisabled => 'disabled';

  @override
  String get testerRuleExcluded => 'excluded (app excluded)';

  @override
  String get testerActionPush => 'Push immediately';

  @override
  String get testerActionSilent => 'Silently ignore';

  @override
  String get testerActionRecord => 'Record only (no push)';

  @override
  String get testerFilteredNote =>
      'This notification is filtered out before rule constraints and push';

  @override
  String get engineConstraintEntry =>
      'Apply keyword constraints to device alerts';

  @override
  String get engineConstraintTitle =>
      'Which constraints apply to device-state alerts, and what happens when one is blocked';

  @override
  String get engineConstraintShort =>
      'When on, battery and temperature alerts also pass the keyword allow/block lists before being pushed.';

  @override
  String get engineConstraintDesc =>
      'When on, battery/temperature alerts also pass the keyword allow/block lists before sending; app filtering does not apply (these alerts originate on this device). Suppressed alerts are recorded in push history with the reason.';

  @override
  String get tempTestEntry => 'Test run';

  @override
  String get tempTestTitle => 'Temperature alert test run';

  @override
  String get tempTestReadings => 'Current readings: ';

  @override
  String get tempTestSteps => 'Walkthrough: ';

  @override
  String get tempTestFired => 'Would fire: ';

  @override
  String get tempTestSilent => 'Would not fire: ';

  @override
  String get tempTestFailed =>
      'Test run failed (not measured, which does not mean it would not fire)';

  @override
  String get tempTestNoDims =>
      'No temperature dimension can be read on this device';

  @override
  String get tempOutcomeFire => 'fire';

  @override
  String get tempSilenceNoRules => 'no enabled temperature rules';

  @override
  String get tempSilenceNoReading =>
      'this dimension cannot be read on this device';

  @override
  String get tempSilenceNotTriggered => 'threshold not reached';

  @override
  String get tempSilenceNotCrossing =>
      'no crossing (previous sample was already above the threshold)';

  @override
  String get tempSilenceBaseline => 'first sample only records the baseline';

  @override
  String get tempSilenceInCooldown => 'in cooldown';

  @override
  String get tempSilenceDisabled => 'temperature alerts are off';

  @override
  String get deviceStateEntry => 'Device state alerts';

  @override
  String get deviceStateDesc =>
      'Changes in screen brightness and network state can also trigger alerts. Only the moment a threshold is crossed counts as an event (staying below it does not re-alert); the same category will not alert again within 30 minutes.';

  @override
  String brightnessPercentOnly(int percent) {
    return '$percent%';
  }

  @override
  String networkCaption(Object network) {
    return 'Network: $network';
  }

  @override
  String get temperatureNotes1 =>
      'Thresholds run 30-90C: only the moment a threshold is crossed counts as an event; staying above it does not re-alert.';

  @override
  String get temperatureNotes2 =>
      'After an alert fires, the same dimension stays silent for 30 minutes.';

  @override
  String get temperatureNotes3 =>
      'Battery, device and screen temperature are judged independently; a dimension this device cannot read is stated explicitly in the test run.';

  @override
  String get deviceStateNotes2 =>
      'Brightness is judged by percentage; network rules only react to \"disconnected\" and \"reconnected\" and need no threshold.';

  @override
  String get deviceStateNotifyEnabled => 'Device state alert push';

  @override
  String get brightnessBelow => 'Brightness below';

  @override
  String get brightnessAbove => 'Brightness above';

  @override
  String get networkConnected => 'When back online';

  @override
  String get networkDisconnected => 'When offline';

  @override
  String get deviceStateValueLabel => 'Brightness threshold (%)';

  @override
  String get deviceStateNoValue => 'Network triggers need no threshold';

  @override
  String get noDeviceStateRules =>
      'No device state rules yet. Tap + to add one';

  @override
  String get deviceStatusEntry => 'Device status snapshot';

  @override
  String deviceStatusBrief(String model, int level) {
    return '$model · battery $level%';
  }

  @override
  String deviceStatusBriefCharging(String model, int level) {
    return '$model · battery $level% · charging';
  }

  @override
  String deviceStatusBriefNoReading(String model) {
    return '$model · no battery reading yet';
  }

  @override
  String get deviceStatusShort =>
      'Every line below comes from the same reading.';

  @override
  String get deviceStatusDesc =>
      'Every line below comes from the same reading. \"Not readable on this device\" means the system API is unavailable here; it is not a value of 0.';

  @override
  String get deviceStatusSnapshotFailed =>
      'No device snapshot (the native channel did not respond)';

  @override
  String get deviceStatusRefresh => 'Read again';

  @override
  String snapshotCapturedAt(String time) {
    return 'Read at $time';
  }

  @override
  String get snapshotModel => 'Model';

  @override
  String get snapshotManufacturer => 'Manufacturer';

  @override
  String get snapshotBrand => 'Brand';

  @override
  String get snapshotSystemVersion => 'System version';

  @override
  String snapshotSystemVersionValue(String version, int sdk) {
    return 'Android $version (API $sdk)';
  }

  @override
  String get snapshotNetwork => 'Network';

  @override
  String get netWifi => 'Wi-Fi';

  @override
  String get netCellular => 'Cellular';

  @override
  String get netVpn => 'VPN';

  @override
  String get netEthernet => 'Ethernet';

  @override
  String get netNone => 'Offline';

  @override
  String get netOther => 'Other network';

  @override
  String get snapshotBattery => 'Battery';

  @override
  String snapshotBatteryValue(int level, String state) {
    return '$level% ($state)';
  }

  @override
  String get batteryChargingState => 'charging';

  @override
  String get batteryDischargingState => 'not charging';

  @override
  String get snapshotBatteryTemp => 'Battery temperature';

  @override
  String snapshotBatteryTempValue(String value) {
    return '$value°C';
  }

  @override
  String get snapshotStorage => 'Storage';

  @override
  String snapshotStorageValue(String used, String total) {
    return '$used GB used of $total GB';
  }

  @override
  String get snapshotMemory => 'Memory';

  @override
  String snapshotMemoryValue(String available, String total) {
    return '$available GB free of $total GB';
  }

  @override
  String get snapshotBrightness => 'Screen brightness';

  @override
  String snapshotBrightnessValue(int percent, String mode) {
    return '$percent% ($mode)';
  }

  @override
  String get brightnessModeAuto => 'auto';

  @override
  String get brightnessModeManual => 'manual';

  @override
  String get snapshotUptime => 'Uptime';

  @override
  String snapshotUptimeValue(int days, int hours, int minutes) {
    return '$days d $hours h $minutes m';
  }

  @override
  String get unreadableField => 'Not readable on this device';

  @override
  String get pushDeviceInfo => 'Push device info';

  @override
  String get pushDeviceInfoShort =>
      'Sends this snapshot to your enabled channels as one notification.';

  @override
  String get pushDeviceInfoDesc =>
      'Sends this snapshot to your enabled channels as one notification. It uses the same delivery chain as alerts, so delivery results appear in push history.';

  @override
  String get pushDeviceInfoSent => 'Handed to your channels; see push history';

  @override
  String get pushDeviceInfoBusy => 'Pushing…';

  @override
  String testerSrcBlacklist(String kw) {
    return 'Blacklist keyword hit: $kw';
  }

  @override
  String testerSrcWhitelist(String kw) {
    return 'Whitelist keyword hit: $kw';
  }

  @override
  String testerActionDelay(String when) {
    return 'Delayed push ($when)';
  }

  @override
  String testerActionMerge(int n) {
    return 'Merged push (window ${n}s)';
  }

  @override
  String get batchPushEntry => 'Batch re-push';

  @override
  String get batchPushNothingToResend => 'No records here can be sent again';

  @override
  String batchSelectedCount(int n) {
    return '$n selected';
  }

  @override
  String get batchSelectAll => 'Select all that can be sent again';

  @override
  String get batchSelectNone => 'Clear selection';

  @override
  String batchPushAction(int n) {
    return 'Re-push $n';
  }

  @override
  String get batchPushConfirmTitle => 'Confirm re-push';

  @override
  String batchPushConfirmMsg(int n) {
    return 'Will re-push $n records whose channels did not all go out; the actual delivery result is reflected by record status.';
  }

  @override
  String batchPushRunning(int done, int total) {
    return 'Re-pushing $done/$total';
  }

  @override
  String batchPushDone(int n) {
    return 'Submitted $n re-pushes';
  }

  @override
  String get batchPushUnsupported => 'Re-push is unavailable on this page';

  @override
  String get mergeMaxItemsLabel => 'Flush early at N items';

  @override
  String get mergeMaxItemsHint =>
      'Push as soon as this many items arrive; 0 or blank waits for the window (optional)';

  @override
  String get mergeGroupByTitleLabel => 'Group by conversation';

  @override
  String get mergeGroupByTitleDesc =>
      'Aggregate by conversation title (contact or group) within the same app; app-level grouping is the default';

  @override
  String ruleMergeMaxItemsSummary(int n) {
    return 'flush early at $n items';
  }

  @override
  String get ruleMergeGroupByTitleSummary => 'by conversation';

  @override
  String get historyBlockAppSelfToast =>
      'This app\'s own notifications are governed by battery rules — adjust them in battery settings';

  @override
  String get exportConfirmDesc =>
      'Records will be exported as a JSON file containing notification content and device information. Choose a save location; keep the file safe or delete it promptly after export.';

  @override
  String fnthinkExportInboxDesc(Object count) {
    return 'Fnthink inbox messages ($count) will be exported as a JSON file with message content and device info.';
  }

  @override
  String fnthinkExportSentDesc(Object count) {
    return 'Fnthink sent messages ($count) will be exported as a JSON file with message content and device info.';
  }

  @override
  String get exportDone => 'Export complete';

  @override
  String get historyMoreActions => 'More actions';

  @override
  String get updateAlreadyLatest => 'You\'re on the latest version';

  @override
  String get updateCheckFailed =>
      'Update check failed. Check your network connection.';

  @override
  String updateCheckFailedWithError(String error) {
    return 'Update check failed: $error';
  }

  @override
  String updateDownloadFailed(String error) {
    return 'Download failed: $error';
  }

  @override
  String get updateForceBadge => 'Important update';

  @override
  String get updateForceRequired => 'Update required to continue';

  @override
  String get updateFoundNew => 'New version available';

  @override
  String get updateLatestVersionLabel => 'Latest version: ';

  @override
  String get updateCurrentVersionLabel => 'Current version: ';

  @override
  String get updateFileSizeLabel => 'File size: ';

  @override
  String get updateChangelogTitle => 'What\'s new';

  @override
  String get updateChangelogShowAll => 'Show full changelog';

  @override
  String get updateChangelogCollapse => 'Collapse';

  @override
  String get updateIgnore => 'Ignore';

  @override
  String get updateLater => 'Later';

  @override
  String get updateButton => 'Update';

  @override
  String get updateDownloading => 'Downloading update';

  @override
  String get webhookConfigSaved => 'Webhook config saved';

  @override
  String get emailConfigSaved => 'Email channel config saved';

  @override
  String get emailPasswordSecureUnavailable =>
      'The email password could not be written to the system encrypted storage, so background delivery cannot use it. Plaintext storage was refused — please retry later.';

  @override
  String get notificationPermOffMsg =>
      'Notification access is off, so the app cannot read device notifications.\n\nEnable it in \"Permission settings\" first, then start the service.';

  @override
  String get historyBlockAppWhitelistNote =>
      'Blocked as requested. Note: whitelist keyword hits will still push this app — consider removing related whitelist keywords.';

  @override
  String get channelTypeNtfy => 'ntfy Push';

  @override
  String get channelTypeGotify => 'Gotify Push';

  @override
  String get channelTypeSlack => 'Slack Notification';

  @override
  String get channelTypeDiscord => 'Discord Notification';

  @override
  String get channelTypeFnthink => 'Fnthink Push';

  @override
  String get channelTypeRedetect => 'Re-detect';

  @override
  String get channelTypeRedetectUnknown =>
      'Endpoint not recognized; kept as Generic Webhook';

  @override
  String get platformNtfyDesc =>
      'Push to an ntfy topic; official or self-hosted servers supported (optional access token)';

  @override
  String get platformGotifyDesc =>
      'Push to a self-hosted Gotify server, authenticated with an application token (in the secret field)';

  @override
  String get platformSlackDesc => 'Send messages via a Slack Incoming Webhook';

  @override
  String get platformDiscordDesc =>
      'Send messages via a Discord Webhook; content limited to 2000 chars';

  @override
  String get platformDingtalkDesc =>
      'Signed URL (timestamp + sign); Markdown supported';

  @override
  String get platformFeishuDesc =>
      'Signature goes in the request body; content is sent as plain text (Markdown downgrades)';

  @override
  String get platformTelegramDesc =>
      'Bot token and chat_id come from the URL; plain text, 4096-character limit';

  @override
  String get platformBarkDesc =>
      'Device key comes from the URL path; title and body sent as JSON, no signing secret';

  @override
  String get platformServerChanDesc =>
      'SendKey comes from the URL path; content posted as form fields (title/desp), no signing';

  @override
  String get platformPushPlusDesc =>
      'Token taken from the URL is written into the body; plain-text template, no signing secret';

  @override
  String get signingHintNtfy =>
      'Optional: ntfy access token (Bearer), required if your server has auth enabled';

  @override
  String get signingHintGotify =>
      'Required: Gotify application token (client tokens cannot push)';

  @override
  String get signingHintSlack =>
      'Slack authenticates via the Incoming Webhook URL; no signing key needed';

  @override
  String get signingHintDiscord =>
      'Discord authenticates via the Webhook URL; no signing key needed';

  @override
  String historyBlockAppSwitchedToBlock(String app) {
    return 'Blocked \"$app\"; filter mode switched to blocklist (other apps unaffected)';
  }

  @override
  String ruleAppGroupApplied(int n) {
    return 'Applied · $n';
  }

  @override
  String ruleAppGroupExcludedN(int n) {
    return 'Excluded · $n';
  }

  @override
  String get ruleAppQuickSelect => 'Quick Select';

  @override
  String get ruleAppQuickComm => 'Messaging';

  @override
  String get ruleAppQuickMail => 'Email';

  @override
  String get ruleAppQuickSms => 'SMS';

  @override
  String get ruleAppQuickPhone => 'Phone';

  @override
  String get ruleAppQuickSmsSub => 'System messaging apps';

  @override
  String get ruleAppQuickPhoneSub => 'System phone & call apps';

  @override
  String ruleAppGroupOthersN(int n) {
    return 'Other Apps · $n';
  }

  @override
  String get channelTypeWecomApp => 'WeCom App (self-built)';

  @override
  String get ruleTemplateTitle => 'Rule Templates';

  @override
  String get ruleTemplatePreset => 'Preset Templates';

  @override
  String get ruleTemplateMine => 'My Templates';

  @override
  String get ruleTemplateMineEmpty =>
      'No custom templates yet; tap \"Save as Template\" on a rule card to create one';

  @override
  String get ruleTemplateSaveAs => 'Save as Template';

  @override
  String ruleTemplateSavedToast(String app) {
    return '\"$app\" saved as template';
  }

  @override
  String get ruleTemplateImport => 'Import File';

  @override
  String get ruleTemplateExport => 'Export & Share';

  @override
  String get ruleTemplateImportPasswordTitle => 'Template File Password';

  @override
  String get ruleTemplateImportPasswordHint =>
      'This file is encrypted; enter the password set at export time';

  @override
  String get ruleTemplateExportPasswordTitle => 'Export Password (optional)';

  @override
  String get ruleTemplateExportPasswordHint =>
      'Leave empty for plain export; with a password the file is password-protected';

  @override
  String get ruleTemplateImportEmpty => 'No templates in the file';

  @override
  String get ruleTemplateInvalidFile => 'Not a valid template file';

  @override
  String get ruleTemplateExportOk => 'Templates exported';

  @override
  String get statsDeliveryHealth => 'Delivery Health';

  @override
  String get statsChannelSuccess => 'Channel Success Rate';

  @override
  String get statsFailureTop => 'Top Failure Reasons';

  @override
  String get statsHourly => 'Peak Hours';

  @override
  String get statsRange7 => '7 days';

  @override
  String get statsRange30 => '30 days';

  @override
  String get statsNoDeliveryData => 'No delivery records in this range';

  @override
  String get statsFailNetwork => 'Network / connection failure';

  @override
  String statsFailCount(int n) {
    return '$n times';
  }

  @override
  String healthReachable(int n) {
    return 'Reachable · $n ms';
  }

  @override
  String get healthUnreachable => 'Connection failed';

  @override
  String get healthFailureCleartextBlocked => 'Cleartext HTTP blocked';

  @override
  String get healthFailureTimeout => 'Connection timed out';

  @override
  String get healthFailureDns => 'DNS lookup failed';

  @override
  String get healthFailureConnectRefused => 'Connection refused';

  @override
  String get healthFailureTls => 'Certificate check failed';

  @override
  String get healthFailureInvalidUrl => 'Invalid address';

  @override
  String healthProbedMinutes(int n) {
    return 'probed $n min ago';
  }

  @override
  String healthProbedHours(int n) {
    return 'probed $n h ago';
  }

  @override
  String get appChannelTitle => 'App Channels';

  @override
  String get appChannelNewTitle => 'New app channel';

  @override
  String get noAppChannels => 'No app channels yet';

  @override
  String get appChannelPageTitle => 'How a custom-app channel sends messages';

  @override
  String get appChannelPageShort =>
      'WeCom and Feishu custom apps: exchange credentials for a token, then send to the message endpoint. Secrets are stored encrypted.';

  @override
  String get appChannelPageDesc =>
      'App channels use a two-phase API (credential → token → message endpoint), distinct from webhooks. Supports WeCom self-built apps and Feishu self-built apps; secrets are encrypted; delivery results and failure retries match webhook channels.';

  @override
  String get appChannelNameLabel => 'Channel name';

  @override
  String get appChannelBaseUrlHint =>
      'API base URL (leave empty for the official endpoint; self-hosted deployments supported — must be HTTPS with a system-trusted certificate)';

  @override
  String get appChannelSecretWecomHint =>
      'corpsecret (exchanges for access_token)';

  @override
  String get appChannelSecretFeishuHint =>
      'app_secret (exchanges for tenant_access_token)';

  @override
  String get appChannelCorpidLabel => 'Corp ID (corpid)';

  @override
  String get appChannelAgentidLabel => 'App agentid (numeric)';

  @override
  String get appChannelTouserLabel =>
      'Receiver touser (optional, @all; | separated)';

  @override
  String get appChannelAppidLabel => 'App app_id';

  @override
  String get appChannelReceiveIdTypeLabel =>
      'Receive ID type (chat_id or open_id)';

  @override
  String get appChannelReceiveIdLabel => 'Receiver receive_id';

  @override
  String get appChannelDeleteHint =>
      'Deletions take effect after clicking Save in the top-right.';

  @override
  String get appChannelTestFailed => 'Test failed: ';

  @override
  String get appChannelSaveOk => 'App channels saved and synced';

  @override
  String get appChannelErrNameRequired =>
      'Save failed: channel name is required';

  @override
  String get appChannelErrBaseUrlRequired =>
      'Save failed: API address is required';

  @override
  String appChannelErrFieldsRequired(String fields) {
    return 'Save failed: required fields are not filled in ($fields)';
  }

  @override
  String get priorityBadgeHigh => 'High';

  @override
  String get priorityBadgeLow => 'Low';

  @override
  String get channelBadgeFallback => 'C';

  @override
  String storageRootPath(String path) {
    return 'Storage root $path';
  }

  @override
  String get recordTypeSms => 'SMS';

  @override
  String get recordTypeCallIncoming => 'Incoming call';

  @override
  String get recordTypeCallAnswered => 'Answered';

  @override
  String get recordTypeCallEnded => 'Call ended';

  @override
  String get recordTypeWechat => 'WeChat';

  @override
  String get recordTypeQq => 'QQ';

  @override
  String get recordTypeAlipay => 'Alipay';

  @override
  String get recordTypeSystem => 'System';

  @override
  String get recordTypeTest => 'Test';

  @override
  String get recordTypeCharging => 'Charging';

  @override
  String get recordTypeFull => 'Fully charged';

  @override
  String get recordTypeLow30 => 'Low battery 30%';

  @override
  String get recordTypeLow20 => 'Low battery 20%';

  @override
  String get recordTypeNotification => 'Notification';

  @override
  String get emailHintPort => '465 (SSL) or 587 (STARTTLS)';

  @override
  String get emailHintPassword =>
      'SMTP authorization code (not your mailbox password)';

  @override
  String get emailHintRecipients => 'Separate multiple addresses with commas';

  @override
  String get emailHintHostExample => 'smtp.qq.com';

  @override
  String get emailHintAddressExample => 'your@email.com';

  @override
  String get emailMetaUnavailable =>
      'Channel metadata is not ready yet; try again later (no configuration was changed)';

  @override
  String get testUnknownResult => 'Unknown result';

  @override
  String get emailHintSubject =>
      'Leave empty for the default subject (app name + title)';

  @override
  String get emailHintBody =>
      'Leave empty for the default body (app / title / content / package / time / device)';

  @override
  String get emailPresetSubjectDefault => '🔔 %appName% — %title%';

  @override
  String get emailPresetSubjectSimple => '%appName% — %title%';

  @override
  String get emailPresetSubjectDetailed =>
      '%appName% — %title%\nContent: %content%';

  @override
  String get emailPresetSubjectTime => '%time% %appName% — %title%';

  @override
  String get emailPresetSubjectCode =>
      '[%appName%] verification code — %title%';

  @override
  String get emailPresetSubjectDevice => '[%deviceName%] %appName% — %title%';

  @override
  String get emailPresetBodyStandard =>
      'App: %appName%\nTitle: %title%\nContent: %content%\nTime: %time%\nDevice: %deviceName%';

  @override
  String get emailPresetBodyComplete =>
      'App: %appName%\nTitle: %title%\nContent: %content%\nSub-text: %subText%\nPackage: %packageName%\nTime: %time%\nDevice: %deviceName%';

  @override
  String get emailPresetBodyCode =>
      'Code: %content%\nFrom: %appName% (%packageName%)\nTime: %time%';

  @override
  String get emailPresetBodyMinimal => '%appName%: %title%\n%content%';

  @override
  String get channelTypeFeishuApp => 'Feishu App (self-built)';

  @override
  String get appChannelGuideEntry =>
      'First time? Click the \"?\" at the top-right of a card to view the parameter setup steps';

  @override
  String get appChannelGuideOpen => 'Setup steps';

  @override
  String get appChannelGuideTitleWecom => 'WeCom Self-built App · Setup Steps';

  @override
  String get appChannelGuideTitleFeishu =>
      'Feishu Self-built App · Setup Steps';

  @override
  String get appChannelGuidePrepWecom =>
      'Prerequisite: WeCom admin (or app admin) access, and a self-built app created in the admin console.';

  @override
  String get appChannelGuidePrepFeishu =>
      'Prerequisite: Feishu Open Platform developer access. Publishing a version requires admin approval.';

  @override
  String get appChannelGuideWecomS1 => 'Get the Corp ID (corpid)';

  @override
  String get appChannelGuideWecomS1Desc =>
      'Admin console (work.weixin.qq.com) → \"My Enterprise\" → \"Enterprise Info\" → scroll to the bottom and copy the Enterprise ID.';

  @override
  String get appChannelGuideWecomS2 => 'Create a self-built app';

  @override
  String get appChannelGuideWecomS2Desc =>
      '\"App Management\" → \"Apps\" → \"Self-built\" → \"Create App\"; fill in the name and icon.';

  @override
  String get appChannelGuideWecomS3 => 'Get AgentId and Secret';

  @override
  String get appChannelGuideWecomS3Desc =>
      'Open the app you just created: the AgentId (digits only) is shown at the top; click \"View\" next to Secret, send the prompt to WeCom, then copy the secret (this is the corpsecret / Secret field in this app).';

  @override
  String get appChannelGuideWecomS4 => 'Set visible range (recipients)';

  @override
  String get appChannelGuideWecomS4Desc =>
      'App details → \"Visible Range\": add the members/departments that should receive pushes. Leave the Recipient field empty in this app to push to all visible members (@all); multiple user IDs can be separated by |.';

  @override
  String get appChannelGuideWecomS5 => '(Optional) Configure trusted IP';

  @override
  String get appChannelGuideWecomS5Desc =>
      'If the enterprise enforces \"Trusted IP\": app details → \"Developer Interface\" → \"Trusted IP\" and add the phone\'s egress IP; otherwise skip.';

  @override
  String get appChannelGuideWecomS6 => 'Fill in and test';

  @override
  String get appChannelGuideWecomS6Desc =>
      'Enter the Corp ID / AgentId / Secret, click the card\'s \"Test\" button to confirm delivery, then save.';

  @override
  String get appChannelGuideFeishuS1 => 'Create an enterprise self-built app';

  @override
  String get appChannelGuideFeishuS1Desc =>
      'Open the Feishu Developer Console (open.feishu.cn) → \"Create Enterprise Self-built App\"; fill in name, description and icon.';

  @override
  String get appChannelGuideFeishuS2 => 'Get App ID and App Secret';

  @override
  String get appChannelGuideFeishuS2Desc =>
      'App details → \"Credentials & Basic Info\" → copy the App ID and App Secret.';

  @override
  String get appChannelGuideFeishuS3 => 'Enable message permissions';

  @override
  String get appChannelGuideFeishuS3Desc =>
      'In \"Permissions\", search for and enable im:message (send single chat messages) and im:message:send_as_bot (send as the app).';

  @override
  String get appChannelGuideFeishuS4 => 'Create a version and publish';

  @override
  String get appChannelGuideFeishuS4Desc =>
      '\"Version Management & Release\" → \"Create Version\" → request release. Permissions take effect only after admin approval (pushes fail before that).';

  @override
  String get appChannelGuideFeishuS5 => 'Get the recipient ID';

  @override
  String get appChannelGuideFeishuS5Desc =>
      'Set receive_id_type to chat_id (group) or open_id (user). Use the API Explorer with im/v1/chats to get a chat_id; open_id can be found in contact details or via the explorer.';

  @override
  String get appChannelGuideFeishuS6 => 'Fill in and test';

  @override
  String get appChannelGuideFeishuS6Desc =>
      'Enter App ID / App Secret / recipient type / recipient ID, click the card\'s \"Test\" button to confirm delivery, then save.';

  @override
  String get appChannelGuideNoteTitle => 'Notes';

  @override
  String get appChannelGuideNote1 =>
      'The secret is usually only visible at creation time — keep it safe; it is stored encrypted in this app.';

  @override
  String get appChannelGuideNote2 =>
      'Self-hosted deployment: replace the API base URL with your own (leave empty to use the official one).';

  @override
  String get appChannelGuideNote3 =>
      'Common causes of push failure: permissions not granted / app version not published / recipient not in the visible range / wrong Secret or recipient ID.';

  @override
  String get appChannelGuideNote4 =>
      'App channels and Webhook channels are independent and can be enabled together; delivery results and retries behave the same as Webhook channels.';

  @override
  String get appChannelGuideClose => 'Understood';

  @override
  String get appChannelGuideNote5 =>
      'A custom API base URL must use HTTPS (plain http is rejected by the system); self-signed certificates are not trusted and will fail to connect — use a proper certificate, or leave it empty to use the official endpoint.';

  @override
  String get textMenuCopy => 'Copy';

  @override
  String get textMenuPaste => 'Paste';

  @override
  String get textMenuCut => 'Cut';

  @override
  String get textMenuSelectAll => 'Select all';

  @override
  String get batteryTempAbove => 'Battery temp';

  @override
  String get deviceTempAbove => 'Device temp';

  @override
  String get screenTempAbove => 'Screen temp';

  @override
  String ruleBatteryTempAbove(int value) {
    return 'Battery temperature reached $value°C';
  }

  @override
  String ruleDeviceTempAbove(int value) {
    return 'Device temperature reached $value°C';
  }

  @override
  String ruleScreenTempAbove(int value) {
    return 'Screen temperature reached $value°C';
  }

  @override
  String get tempThreshold => 'Temperature threshold (°C)';

  @override
  String get temperatureTitle => 'Temperature Push';

  @override
  String get noRules => 'No temperature rules yet. Tap + to add one';

  @override
  String get disable => 'Disable';

  @override
  String get temperatureNotifyEnabled => 'Temperature push notification';

  @override
  String get textMenuShare => 'Share';

  @override
  String offlineCacheDropped(int n) {
    return 'Offline cache was full — $n oldest notifications never reached history';
  }

  @override
  String get fnthinkPush => 'Fnthink Push';

  @override
  String get fnthinkSettingsTitle => 'Fnthink push settings';

  @override
  String get fnthinkReceive => 'Receive pushes';

  @override
  String get fnthinkReceiveDesc =>
      'Messages are fetched from the server only while this is on; when it is off, neither sending nor receiving occurs.';

  @override
  String get fnthinkChannelDisclosure =>
      'Whether an incoming push sounds, vibrates, or displays a banner is determined by the \"Fnthink Push · Inbox\" notification channel in system notification settings. This device creates the channel at the top tier: importance = urgent (heads-up banner), sound = system default notification tone, vibration = on. Some vendor systems (e.g. Xiaomi) provide additional per-app floating-window and lock-screen switches above this layer; these must be checked in system settings.';

  @override
  String get fnthinkOpenChannelSettings => 'Open system channel settings';

  @override
  String get fnthinkConsentTitle =>
      'Allow notification content to be relayed through the server?';

  @override
  String get fnthinkConsentMsg =>
      '① Not using push: everything runs on this device; notification content never touches a server.\n② Only forwarding notifications locally: same — the server collects no notification content at all.\n③ Using push: messages must be relayed through the server to reach this phone. Until delivered, the body is encrypted and stored on the server for at most 7 days and is deleted immediately on delivery or expiry; pairing codes and the identity private key are never uploaded, and audits keep metadata only (no bodies).';

  @override
  String get fnthinkConsentAgree => 'I understand and agree';

  @override
  String get fnthinkConsentGranted =>
      'Content relay through the server is allowed';

  @override
  String get fnthinkConsentPending =>
      'Relay consent has not been granted; all server-relayed sending and receiving are stopped.';

  @override
  String get fnthinkConsentNotGranted =>
      'This device has not consented to relaying content through the server; this action was not performed.';

  @override
  String get fnthinkRelayConsentSection => 'Relay through the server';

  @override
  String get fnthinkConsentRevoke => 'Revoke consent';

  @override
  String get fnthinkConsentRevokeTitle =>
      'Revoke consent to relaying through the server?';

  @override
  String get fnthinkConsentRevokeMsg =>
      'After revoking, the following stop working immediately: server-relayed messaging (the next poll cycle of the receive loop will stop), remote control, endpoint create/update/delete, pair initiation and approval, fnthink channel create/enable/send, and text-bearing tests. Non-intrusive probes are unaffected (they only read capability levels, never trigger delivery). Pair lists, endpoints, channel configs, message history and pair records will not be deleted. Re-enabling requires going through the consent flow again';

  @override
  String get fnthinkConsentRevokeDone =>
      'Revoked: server-relayed sending and receiving, and remote control, are unavailable. No configuration or history was deleted.';

  @override
  String get fnthinkConsentGateTitle =>
      'This operation requires routing content through the server first';

  @override
  String fnthinkConsentGateMsg(Object action) {
    return '\"$action\" requires the \"content relayed through the server\" consent first: fnthink messaging, endpoint management, pairing and channel delivery all route through the relay server. Please review and consent on the \"Fnthink → Receive Push\" page first (full text is available before consent). Return here after consenting and tap again to continue.';
  }

  @override
  String get fnthinkConsentGateGo => 'Open that page';

  @override
  String get fnthinkConsentGateThisStep => 'This operation';

  @override
  String get fnthinkSendTargetGoPair => 'Go to pairing';

  @override
  String get fnthinkSendTargetTitle => 'Target';

  @override
  String get fnthinkSendTargetDevices => 'Paired devices';

  @override
  String get fnthinkSendTargetNoPeer =>
      'No device is paired yet. Pair one on the \"Device pairing\" page, or select a Webhook channel below.';

  @override
  String get fnthinkSendTargetWebhooks => 'Webhook channels';

  @override
  String get fnthinkSendTargetWebhookEmpty =>
      'No enabled Webhook channel. Create one on the \"Fnthink channels\" page (enter the endpoint push URL and keep it enabled).';

  @override
  String get fnthinkSendTargetWebhookOnlyForNotice =>
      'Remote commands can only be sent to paired devices; a Webhook channel has no pairing relationship and no level grant. To send to a channel, switch back to \"A notice\".';

  @override
  String get fnthinkSendNoticeVsCommand =>
      '\"A notice\" lets the other device see some content (no grant is required and no action is performed); \"a remote command\" asks it to perform an action (it requires the pairing and a level grant, and the top level also passes the delayed-confirm window).';

  @override
  String get fnthinkHubSendDesc =>
      'Send to a paired device, or to a Webhook channel; not the same tier as a remote command';

  @override
  String get fnthinkHealthNever =>
      'Protocol plane unknown: no protocol request readings yet';

  @override
  String get fnthinkHealthReachable =>
      'Protocol plane ready: the last Fnthink request succeeded';

  @override
  String get fnthinkHealthUnreachable =>
      'Protocol plane unavailable: the last Fnthink request failed';

  @override
  String get fnthinkPollGatewayTimeout =>
      'Gateway timeout (origin did not respond within 25s)';

  @override
  String get fnthinkPollRoundInProgress =>
      'Previous round still running — skipped';

  @override
  String fnthinkPollGatewayUnavailable(String code) {
    return 'Gateway temporarily unavailable (HTTP $code)';
  }

  @override
  String get fnthinkReachabilityLabel => 'Service reachable';

  @override
  String get fnthinkProtocolLabel => 'Protocol plane';

  @override
  String get fnthinkServerVersionLabel => 'Server version';

  @override
  String fnthinkServerVersionMatch(String version, int files) {
    return '$version · $files files verified';
  }

  @override
  String fnthinkServerVersionDrift(String version, int count) {
    return '$version · $count files differ from the manifest';
  }

  @override
  String get fnthinkServerVersionUnknown =>
      'Unknown (older server or missing manifest)';

  @override
  String fnthinkReachabilityOk(int n, String ago) {
    return 'Reachable · $n ms ($ago)';
  }

  @override
  String fnthinkReachabilityFailed(String ago) {
    return 'Unreachable ($ago)';
  }

  @override
  String fnthinkReachabilityStale(String ago) {
    return 'Last probe $ago; current state unknown';
  }

  @override
  String get fnthinkReachabilityNever => 'Not probed yet';

  @override
  String fnthinkProtocolReadyShort(String ago) {
    return 'Ready · last Fnthink request succeeded ($ago)';
  }

  @override
  String fnthinkProtocolFailedShort(String ago) {
    return 'Unavailable · last Fnthink request failed ($ago)';
  }

  @override
  String fnthinkProtocolStale(String ago) {
    return 'Last success $ago; current state unknown';
  }

  @override
  String get fnthinkProtocolNever =>
      'Unknown · no protocol request reading available yet';

  @override
  String get fnthinkProtocolUnverified =>
      'Unverified · the service responds, but no protocol request has succeeded';

  @override
  String get fnthinkStatusRunning => 'Receiving';

  @override
  String get fnthinkStatusIdle => 'Not running';

  @override
  String get fnthinkReceiveNow => 'Receive now';

  @override
  String get fnthinkReceiveDisabled =>
      'Receiving is disabled; this action was not performed.';

  @override
  String get fnthinkReceiveSkipped =>
      'The previous round is still in progress; this round\'s result will appear after it finishes.';

  @override
  String get fnthinkIdentitySection => 'This device';

  @override
  String get fnthinkAddressCode => 'Address code';

  @override
  String get fnthinkAddressCodeNone =>
      'Not created yet (created on first pairing code or when receiving starts)';

  @override
  String get fnthinkCopy => 'Copy';

  @override
  String get fnthinkCopied => 'Copied to clipboard';

  @override
  String get fnthinkResetCode => 'Reset address code';

  @override
  String get fnthinkResetCodeTitle => 'Change the address code?';

  @override
  String get fnthinkResetCodeMsg =>
      'This device\'s address code will stop working in every peer\'s allowlist immediately. All existing pairings become invalid and must be redone.';

  @override
  String get fnthinkResetIdentity => 'Reset identity';

  @override
  String get fnthinkResetIdentityTitle => 'Reset this device\'s identity?';

  @override
  String get fnthinkResetIdentityMsg =>
      'The identity key will be deleted from the system keystore and recreated. The address code and pairing code are invalidated too; every paired peer must pair again.';

  @override
  String get fnthinkResetIdentityFailed =>
      'The identity key could not be fully deleted, so the address code was left unchanged. Try again.';

  @override
  String get fnthinkPairingCode => 'Pairing code';

  @override
  String get fnthinkPairingNone => 'No pairing code is issued';

  @override
  String get fnthinkRevokePairing => 'Revoke code';

  @override
  String get fnthinkArmPairing => 'Issue a new code';

  @override
  String fnthinkPairingHeld(String n) {
    return 'Issued $n ago';
  }

  @override
  String get fnthinkPairingExpireNote =>
      'The server decides expiry and whether it was used; this phone only puts it out there';

  @override
  String get fnthinkPairingPeersHint =>
      'The other device needs these two items: this device\'s address code and this one-time pairing code.';

  @override
  String get fnthinkPairingLifecycleActive =>
      'This code still looks valid: the other device can pair with it now';

  @override
  String get fnthinkPairingLifecycleConsumed =>
      'This code has been used: it paired successfully once and will not be accepted again';

  @override
  String get fnthinkPairingLifecycleExpired =>
      'This code looks expired: generate a new one';

  @override
  String get fnthinkPairingLifecycleNotPublished =>
      'This code is invalid: the server never received it, so pairing will fail';

  @override
  String get fnthinkPairingLifecycleUnknown =>
      'Lifecycle readings are incomplete (age or server acknowledgement is unknown)';

  @override
  String get fnthinkPairingRegenerate => 'Generate new';

  @override
  String get fnthinkIdentityKey => 'Identity key';

  @override
  String get fnthinkKeystoreOn => 'Held by the system keystore';

  @override
  String get fnthinkKeystoreOff =>
      'Stored in app files only (no keystore on this device)';

  @override
  String get fnthinkKeystoreUnknown =>
      'Identity unavailable - an identity problem, not the network';

  @override
  String get fnthinkServerSection => 'Server';

  @override
  String get fnthinkHost => 'Server address';

  @override
  String get fnthinkHostEditTitle => 'Edit server address';

  @override
  String get fnthinkHostDesc =>
      'Host name only (port allowed); the scheme is determined by the protocol, so https:// is not needed';

  @override
  String get fnthinkHostReset => 'Restore default';

  @override
  String get fnthinkHostSwitch => 'Switch service';

  @override
  String get fnthinkHostProbeNow => 'Measure latency';

  @override
  String get fnthinkHostProbing => 'Measuring latency…';

  @override
  String get fnthinkHostRegionInternational => 'Global (Los Angeles)';

  @override
  String get fnthinkHostRegionMainland => 'China (Chengdu)';

  @override
  String get fnthinkHostNoCandidates =>
      'The protocol contract declares no selectable server address';

  @override
  String get fnthinkHostUpdateNote =>
      'Update checks use a separate route and do not follow this setting.';

  @override
  String get fnthinkContractVersionMismatch =>
      'The server runs an older protocol version; some messages cannot be sent';

  @override
  String get fnthinkContractVersionUnreadable =>
      'Cannot determine whether the server\'s protocol version is current';

  @override
  String get fnthinkBoundary =>
      'With receiving on, message content passes through the server, which can then read the body and metadata.';

  @override
  String fnthinkContractUnavailable(String reason) {
    return 'The bundled protocol contract cannot be read, so nothing on this page can be changed yet: $reason';
  }

  @override
  String get fnthinkDirForwarded => 'Forwarded';

  @override
  String get fnthinkDirInbox => 'Received (Fnthink)';

  @override
  String get fnthinkInboxEmpty => 'No messages received yet';

  @override
  String get fnthinkMessageGoneFromHistory =>
      'This message is no longer in this device\'s inbox history (it may have been pruned)';

  @override
  String get fnthinkInboxEntry => 'Fnthink inbox';

  @override
  String fnthinkInboxUnread(int n) {
    return '$n unread';
  }

  @override
  String get fnthinkPairingAcked =>
      'The server took this code — a peer can pair with it now';

  @override
  String fnthinkPairingLocalOnly(String reason) {
    return 'Only this device stored the code; the server has not taken it ($reason). A peer pairing now will fail';
  }

  @override
  String get fnthinkPairingAckUnknown =>
      'This device never asked the server — re-arm the code to confirm';

  @override
  String get fnthinkOutcomeDone => 'This step went through';

  @override
  String get fnthinkOutcomeFailed => 'This step didn\'t go through';

  @override
  String get fnthinkPairRequests => 'Pairing requests awaiting your approval';

  @override
  String fnthinkPairRequestLine(String peer, String level, String at) {
    return '$peer requests pairing with this device, requesting $level · $at';
  }

  @override
  String get fnthinkPairRefresh =>
      'Check the server for the other device\'s response';

  @override
  String get fnthinkPairRefreshQuiet =>
      'The server has been queried; the other device has no new response yet.';

  @override
  String get fnthinkPairRequestsSent => 'Pairing requests sent by this device';

  @override
  String fnthinkPairSentLine(
    String peer,
    String level,
    String status,
    String at,
  ) {
    return 'sent to $peer · requesting $level · $status · $at';
  }

  @override
  String get fnthinkPairStatePending => 'Waiting for the other device';

  @override
  String get fnthinkPairStateApproved => 'Approved by the other device';

  @override
  String get fnthinkPairStateDenied => 'Declined by the other device';

  @override
  String get fnthinkPairStateExpired => 'The pairing code has expired';

  @override
  String fnthinkPairStateUnknown(String status) {
    return 'Unknown status: $status';
  }

  @override
  String get fnthinkPairHistoryTitle => 'Pairing history';

  @override
  String fnthinkPairHistoryWants(String level) {
    return 'requesting $level';
  }

  @override
  String get fnthinkPairHistoryOutgoing => 'Sent by this device';

  @override
  String get fnthinkPairHistoryIncoming => 'Requested by the other device';

  @override
  String get fnthinkPairHistoryManage => 'Select';

  @override
  String get fnthinkPairHistorySelectAll => 'Select all';

  @override
  String get fnthinkPairHistoryDeselectAll => 'Deselect all';

  @override
  String get fnthinkPairHistorySelectByOutcome => 'Select by result';

  @override
  String get fnthinkPairHistoryDeleteSelected => 'Delete selected';

  @override
  String get fnthinkPairHistoryClearAll => 'Clear all';

  @override
  String get fnthinkPairHistoryDeleteOneTitle =>
      'Delete this pairing history entry?';

  @override
  String get fnthinkPairHistoryDeleteOneMsg =>
      'This entry will be removed from this device. Paired devices and pending requests are not affected.';

  @override
  String get fnthinkPairHistoryDeleteSelectedTitle =>
      'Delete the selected pairing history entries?';

  @override
  String fnthinkPairHistoryDeleteSelectedMsg(int n) {
    return 'The $n selected entries will be removed from this device. Paired devices and pending requests are not affected.';
  }

  @override
  String get fnthinkPairHistoryClearAllTitle => 'Clear all pairing history?';

  @override
  String fnthinkPairHistoryClearAllMsg(int n) {
    return 'All $n pairing history entries will be removed from this device. Paired devices and pending requests are not affected.';
  }

  @override
  String get fnthinkPairHistoryDeleteFailed =>
      'Could not delete the pairing history. Try again.';

  @override
  String agoMinutes(int n) {
    return '$n min ago';
  }

  @override
  String agoHours(int n) {
    return '$n h ago';
  }

  @override
  String agoSeconds(int n) {
    return '${n}s ago';
  }

  @override
  String fnthinkHubPeersWaiting(int n) {
    return '$n waiting for your answer';
  }

  @override
  String fnthinkHubPeersOutgoing(int n) {
    return '$n still waiting for the other device';
  }

  @override
  String fnthinkPairWillGrant(String level) {
    return 'This device can grant at most $level this time; any higher level must be confirmed on this device.';
  }

  @override
  String fnthinkPairUnknownLevel(String level) {
    return 'The level \"$level\" reported by the other device is not in this device\'s level table; it cannot be approved and can only be denied.';
  }

  @override
  String get fnthinkPairApprove => 'Approve';

  @override
  String get fnthinkPairDeny => 'Deny';

  @override
  String get fnthinkPairApproveOutbound =>
      'Also set it as an outbound target when approving';

  @override
  String get fnthinkPairApproveOutboundDesc =>
      'When checked, this device completes both local steps immediately: the roster entry is selected and a channel targeting it is created.';

  @override
  String get fnthinkPairChannelIdLabel => 'Which channel on this device (id)';

  @override
  String get fnthinkPairApprovedOneWay =>
      'The two devices can now send notifications to each other. This confirmation wrote two grants, each stored on the receiving device\'s list. What remains is the per-item permission set: L2 actions and L3 settings must be selected by the other device on its own consent screen; this device cannot do so on its behalf.';

  @override
  String get fnthinkPairAskTitle => 'Approve this pairing?';

  @override
  String fnthinkPairAskMsg(String peer, String level) {
    return 'Adds $peer to this device\'s list and grants $level. After approval, that device can push notifications to this device.';
  }

  @override
  String fnthinkPairApproved(String peer, String level) {
    return 'Approved $peer; the server recorded level $level.';
  }

  @override
  String fnthinkPairDenied(String peer) {
    return 'Denied $peer';
  }

  @override
  String fnthinkPairKeySwapped(String peer) {
    return '$peer presented a different public key for this address code; nothing was changed. The device may have rebuilt its identity, or someone may be spoofing the code.';
  }

  @override
  String fnthinkPairFailed(String reason) {
    return 'Not approved: $reason';
  }

  @override
  String get fnthinkPairNoGrantedLevel =>
      'The server accepted it but did not return the recorded level; nothing was written to the local list.';

  @override
  String get fnthinkPeerStoreUnavailable =>
      'The server accepted it but no peer store is connected on this device; nothing was written.';

  @override
  String get fnthinkPeerWriteFailed =>
      'The server accepted it but writing the local list failed; nothing was written.';

  @override
  String get fnthinkPeersTitle => 'Device pairing';

  @override
  String get fnthinkSenderDisplayLabel =>
      'How the sender is shown in the inbox';

  @override
  String get fnthinkSenderDisplayAliasFirst => 'Alias first';

  @override
  String get fnthinkSenderDisplayDeviceName => 'Device name';

  @override
  String get fnthinkSenderDisplayBoth => 'Show both';

  @override
  String get fnthinkHubTitle => 'Fnthink Push';

  @override
  String get fnthinkHubDesc =>
      'Where to send: paired devices, sending a notice and receiving settings live here.';

  @override
  String get fnthinkHubPeersDesc =>
      'Which devices are paired, send one to them, or revoke one of them.';

  @override
  String get fnthinkHubReceiveDesc =>
      'Receiving, the polling interval, and what the sender may make this device do (remote execution) live here.';

  @override
  String get fnthinkHubSettingsDesc =>
      'Who this device is (address code, pairing passphrase, identity key) and which server it talks to.';

  @override
  String get fnthinkChannelTitle => 'Fnthink channels';

  @override
  String get fnthinkChannelDesc =>
      'Where this device forwards to as a sender: notifications it receives go out through these.';

  @override
  String get fnthinkPushChannel => 'Fnthink Push Channels';

  @override
  String get fnthinkChannelNote =>
      'The badge records the last \"probe only\" or \"probe and save\" result, not an automatic probe: a Fnthink channel cannot check reachability without disturbing the other end.';

  @override
  String get fnthinkHubChannelsDesc =>
      'Where this device forwards to as a sender.';

  @override
  String get fnthinkChannelEmpty =>
      'No Fnthink channel yet. Add one and this device will forward the notifications it receives.';

  @override
  String get fnthinkChannelDeleteAskTitle => 'Delete this channel?';

  @override
  String fnthinkChannelDeleteAskMsg(Object name) {
    return 'After deletion, this device will no longer forward to \"$name\".';
  }

  @override
  String get fnthinkChannelDeleted => 'Channel deleted';

  @override
  String get fnthinkChannelName => 'Name';

  @override
  String get fnthinkChannelNameHint => 'Name this channel';

  @override
  String get fnthinkChannelNameEmpty => 'The name cannot be empty';

  @override
  String get fnthinkChannelTargetKind => 'Forwarding target';

  @override
  String get fnthinkChannelTargetKindDevice => 'A checked device';

  @override
  String get fnthinkChannelTargetKindWebhook => 'A webhook URL';

  @override
  String get fnthinkChannelTarget => 'Target';

  @override
  String get fnthinkChannelTargetEmpty => 'The target cannot be empty';

  @override
  String get fnthinkChannelTargetBadScheme =>
      'A webhook target must start with https://';

  @override
  String get fnthinkChannelNoTargetPicked =>
      'No device is checked yet; check one under Device pairing first.';

  @override
  String get fnthinkChannelTargetNotChecked =>
      'This device is not checked as a forwarding target';

  @override
  String get fnthinkChannelTargetPick => 'Pick a device from the list';

  @override
  String get fnthinkChannelEnabled => 'Enable this channel';

  @override
  String get fnthinkChannelRole => 'Primary or backup';

  @override
  String get fnthinkChannelProbeOnly => 'Probe only';

  @override
  String get fnthinkChannelProbeAndSave => 'Probe & save';

  @override
  String get fnthinkChannelProbeUnavailable =>
      'A webhook target cannot be probed from this page (its sender lives on the native side), so this only saves.';

  @override
  String get fnthinkChannelProbeWhy =>
      'This really sends one to it (the family has no non-intrusive probe); the other side will receive it.';

  @override
  String get fnthinkChannelProbeTitle => 'Channel test';

  @override
  String get fnthinkChannelProbeBody =>
      'A test message sent from the channel settings on the other device.';

  @override
  String fnthinkChannelProbeOk(Object ms) {
    return 'Sent ($ms ms); this is what the badge records.';
  }

  @override
  String get fnthinkChannelProbeRejected =>
      'The other side did not accept it (no error, but the status is not accepted).';

  @override
  String fnthinkChannelProbeFail(Object reason) {
    return 'Not sent: $reason';
  }

  @override
  String get fnthinkChannelSave => 'Save';

  @override
  String get fnthinkChannelSaved => 'Saved';

  @override
  String get fnthinkChannelNewTitle => 'New Fnthink channel';

  @override
  String fnthinkChannelSaveFailed(Object reason) {
    return 'Not saved: $reason';
  }

  @override
  String get fnthinkPeerForwardToggle =>
      'This device → peer · may receive notifications forwarded by this device';

  @override
  String get fnthinkPeerForwardChannelMade =>
      'Created a channel to the peer; all three conditions are now in place.';

  @override
  String get fnthinkPeerForwardChannelKept =>
      'A channel to the peer already exists; no duplicate was created.';

  @override
  String fnthinkPeerPresenceOnline(String ago) {
    return 'Online · last fetch $ago';
  }

  @override
  String fnthinkPeerPresenceOffline(String ago) {
    return 'Offline · last fetch $ago';
  }

  @override
  String get fnthinkPeerPresenceOfflineQueued =>
      'Offline only delays delivery: messages to it wait on the server until it comes online.';

  @override
  String get fnthinkPeerPresenceUnknown => 'Unknown · never seen online';

  @override
  String get fnthinkPeerPresenceNotShared => 'Peer does not share presence';

  @override
  String get fnthinkPeerPresenceLoading => 'Reading peer presence…';

  @override
  String fnthinkPeerPresenceFailed(String reason) {
    return 'Could not read peer presence ($reason)';
  }

  @override
  String get fnthinkPeerPresenceMissingRoute =>
      'The server has no peer-presence route (older server build); deploy the new server/ and contract.';

  @override
  String get fnthinkSelfCheck => 'Self-check';

  @override
  String get fnthinkSelfChecking => 'Checking…';

  @override
  String get fnthinkSelfCheckPresenceOk =>
      'Peer status read endpoint is healthy';

  @override
  String fnthinkSelfCheckHealth(Object verdict) {
    return 'Server reachable; contract version: $verdict';
  }

  @override
  String get fnthinkSelfCheckHealthUnknown =>
      'Server reachable; contract version unavailable';

  @override
  String get fnthinkPeerForwardHint =>
      'Check this so notifications received by this device are forwarded to the peer.';

  @override
  String fnthinkPeerLine(String level, String at) {
    return 'peer → this device · granted $level · $at';
  }

  @override
  String get fnthinkPeersEmpty => 'No devices have been paired yet';

  @override
  String fnthinkPeersError(String reason) {
    return 'The list could not be read ($reason); an unreadable view does not mean there are no paired devices.';
  }

  @override
  String get fnthinkPeersBoundary =>
      'This section records devices this device has approved. Revoking first has the server withdraw the grant; the corresponding row here then disappears, and notifications already received are not deleted. The grant the other device gave this device must be revoked by that device.';

  @override
  String get fnthinkPeerRevoke => 'Revoke';

  @override
  String get fnthinkPeerSend => 'Send';

  @override
  String get fnthinkPeerRename => 'Rename';

  @override
  String get fnthinkPeerRenameTitle =>
      'Name this peer (visible only on this device)';

  @override
  String fnthinkPeerRenameSaved(String alias) {
    return 'Renamed to $alias';
  }

  @override
  String get fnthinkPeerRenameCleared => 'Name cleared';

  @override
  String get fnthinkPeerRenameGone => 'This peer is no longer in the list';

  @override
  String get fnthinkPeerDetailTitle => 'Device details';

  @override
  String get fnthinkPeerPermissions => 'Permissions';

  @override
  String get fnthinkPeerPermissionsShort =>
      'What this peer may do on this device. Click Save to apply.';

  @override
  String get fnthinkPeerPermissionsHelp =>
      'This page changes only the peer → this device direction. After saving, the server enforces the new list immediately and this device allows or rejects by the same list. What you may do on the other device must be changed there. An older server will state that no permission editing entry exists.';

  @override
  String get fnthinkPeerGrantImpact =>
      'If allowed, this peer may perform this item on this device.';

  @override
  String get fnthinkPeerGrantArgumentRequired =>
      'Fill in the argument below before turning this item on.';

  @override
  String get fnthinkPeerGrantArgumentInvalid =>
      'The argument format or range is not valid; fix it as prompted before turning this item on.';

  @override
  String fnthinkPeerGrantLevelNote(String level) {
    return 'The level remains $level; this page only changes individual items.';
  }

  @override
  String get fnthinkPeerGrantSave => 'Save permissions';

  @override
  String get fnthinkPeerGrantNoChange => 'No changes';

  @override
  String get fnthinkPeerGrantSaved =>
      'Permissions saved; both the server and this device now use the new list.';

  @override
  String fnthinkPeerGrantFailed(String reason) {
    return 'Not saved: $reason';
  }

  @override
  String get fnthinkPeerGrantMissingRoute =>
      'This server is too old to change permissions. Upgrade the server first, or pair again.';

  @override
  String get fnthinkPeerGrantNoRelationship =>
      'That pairing relationship no longer exists on the server. Pair again.';

  @override
  String get fnthinkPeerGrantLocalNotWritten =>
      'The server now uses the new list, but this device could not write its local copy. Reopen this page to confirm.';

  @override
  String get fnthinkPairPeer => 'Pair with another device';

  @override
  String get fnthinkPairPeerTitle => 'Start pairing with that device';

  @override
  String get fnthinkPairPeerTargetHint =>
      'Counterpart address code (the one shown on that device)';

  @override
  String get fnthinkPairPeerCodeHint =>
      'The one-time pairing code it just armed';

  @override
  String get fnthinkPairPeerCodeNote =>
      'That code lives only inside this one input: this device keeps no copy, writes no log, stores nothing. Close this sheet and the other device has to arm a new one.';

  @override
  String fnthinkPairPeerLevelNote(String level) {
    return 'Only up to $level is listed here: anything higher must be confirmed locally on that device (lock screen or biometrics), and requesting it remotely is rejected outright.';
  }

  @override
  String get fnthinkPairPeerSubmit => 'Send it';

  @override
  String get fnthinkPairPeerIncomplete =>
      'Fill in both the address code and the code first';

  @override
  String get fnthinkPairPeerPendingNote =>
      'Submitting only adds a pending request on the other device: it decides whether to approve, and the corresponding row in this device\'s list appears after the next receive round.';

  @override
  String fnthinkPairPeerSubmitted(String id, String status) {
    return 'Sent to the server — waiting for the other device to approve (request $id, status $status). This one holds no grant yet.';
  }

  @override
  String get fnthinkPairPeerNotConsented =>
      'This device never consented to \"notification content relayed through the server\", so not a byte left it — flip the consent cell above first';

  @override
  String get fnthinkPairPeerNoSignature =>
      'This one cannot be signed (no identity key on this device), not a byte left it — reset the three credentials above';

  @override
  String get fnthinkPairPeerTransportError =>
      'No server response within the expected window. This request may not have arrived, or its reply may have been lost in transit. Please check the peer\'s pending confirmation list before retrying; each pairing token is single-use';

  @override
  String get fnthinkPairPeerUnsigned =>
      'The server did not accept this signature: this device is not registered, or its public key is no longer the one on record';

  @override
  String get fnthinkPairPeerRateLimited =>
      'Asked too often, this attempt was pushed back — try once more later, tapping again will not make it faster';

  @override
  String get fnthinkPairPeerReplayed =>
      'This attempt looked like a duplicate (nonce collision) — have the other device arm a new code';

  @override
  String get fnthinkPairPeerNeedsCalibration =>
      'This device\'s clock is too far from the server\'s — press \"receive now\" once to calibrate, then send';

  @override
  String fnthinkPairPeerFailed(String reason) {
    return 'Not submitted: $reason';
  }

  @override
  String get fnthinkPairPeerPrefilled =>
      'These two fields came from the link you just opened, not from your typing — check that is the device you mean to pair with';

  @override
  String get fnthinkPairPeerScan => 'Open camera to scan';

  @override
  String get fnthinkPairModeManual => 'Enter manually';

  @override
  String get fnthinkPairModeScan => 'Scan to pair';

  @override
  String get fnthinkPairShowOwnQr => 'Show my QR code';

  @override
  String get fnthinkPairOwnQrTitle => 'This device\'s pairing QR';

  @override
  String get fnthinkPairPeerScanned =>
      'These two fields were read from the peer\'s QR code just now, not typed by you — check that it is the device you mean to pair with';

  @override
  String get fnthinkScanTitle => 'Scan the peer\'s pairing QR';

  @override
  String get fnthinkScanHint =>
      'Point the camera at the pairing QR shown on the other device';

  @override
  String get fnthinkScanRejected =>
      'This code is not a pairing QR for this device, or its protocol version does not match — stay here and scan another one';

  @override
  String get fnthinkScanUnavailable =>
      'The camera cannot be opened (no camera, or permission denied) — go back and fill the form by hand';

  @override
  String get fnthinkPairingQrHint =>
      'Have the other device scan this code: it carries this device\'s address code and this one-time code; after the peer submits, you still confirm here';

  @override
  String get fnthinkPairLinkRejected =>
      'This device cannot use this link: it is not a Fnthink pairing link, or the protocol version does not match. Return to that device, generate a new pairing code, and try again.';

  @override
  String fnthinkSendSheetTitle(String peer) {
    return 'Send to $peer';
  }

  @override
  String get fnthinkSendTitleHint => 'Title (optional)';

  @override
  String get fnthinkSendBodyHint => 'Message';

  @override
  String get fnthinkSendTierLabel => 'What this send carries';

  @override
  String get fnthinkSendTierNotice => 'A notice';

  @override
  String get fnthinkSendTierCommand => 'A remote command';

  @override
  String get fnthinkSendTierNote =>
      'Both tiers are two payload forms of the same outbound request; whether it runs is decided by the other device.';

  @override
  String get fnthinkSendNeedsPeer => 'No target device selected yet';

  @override
  String get fnthinkSendEnvelopeHelpTitle =>
      'The title travels inside the body envelope';

  @override
  String get fnthinkSendEnvelopeNote =>
      'On the device path, the title travels inside the body envelope: the signed bytes have no separate title field, only the two endpoint forms do. The title the recipient sees comes from this body.';

  @override
  String get fnthinkSendEmptyBody =>
      'No body, no send — the other device would only receive an empty message';

  @override
  String get fnthinkSendSubmit => 'Send';

  @override
  String fnthinkSendSent(String id) {
    return 'Queued on the server ($id). Delivery is proven only by that device\'s ack.';
  }

  @override
  String fnthinkSendEvicted(int count) {
    return '$count older message(s) were dropped to stay under the per-device cap.';
  }

  @override
  String get fnthinkSendRejectedUnsigned =>
      'Signature not recognized: this device\'s identity does not match on the server (re-pairing may be required)';

  @override
  String get fnthinkSendRejectedCapability =>
      'The other device rejected this step (the receipt does not say which check failed)';

  @override
  String get fnthinkSendReplayed =>
      'De-duplication window hit: wait a moment before sending again to avoid duplicate dispatch';

  @override
  String get fnthinkSendNeedsCalibration =>
      'Clock not calibrated: run Receive now once, then send';

  @override
  String fnthinkSendRateLimited(int seconds) {
    return 'Too many sends this minute; try again in $seconds seconds';
  }

  @override
  String get fnthinkSendTransportError =>
      'The server could not be reached; this message was not sent';

  @override
  String get fnthinkSendSigningUnavailable =>
      'This device cannot sign: reset the credential triple above, or pair again';

  @override
  String fnthinkSendPrecondition(String reason) {
    return 'This device is not ready: $reason';
  }

  @override
  String get fnthinkSendBadInput =>
      'The body contains a character that cannot be sent; this message was not sent';

  @override
  String get fnthinkSendUnparseable =>
      'The server accepted it but returned no id, so this message cannot be tracked';

  @override
  String get fnthinkSendBoundary =>
      'Send goes through the signed device path and can only go to a device on the list; a successful send is not proof of delivery — only when that device displays it and returns an ack is it delivered.';

  @override
  String get fnthinkRevokeAskTitle => 'Revoke this device\'s push permission?';

  @override
  String fnthinkRevokeAskMsg(String peer) {
    return 'After revoking, $peer can no longer push to this device; notifications already received are kept. This only ends that direction; this device\'s grant to push to it is unaffected (it must be revoked on the other device). The server must withdraw the grant, so this cannot be completed offline.';
  }

  @override
  String fnthinkRevoked(String peer) {
    return 'Revoked $peer: that device can no longer push to this device.';
  }

  @override
  String fnthinkRevokeAlreadyGone(String peer) {
    return 'The server no longer holds a grant for $peer (revocation is idempotent; the goal is already met).';
  }

  @override
  String get fnthinkRevokeStoreUnavailable =>
      'The server revoked it, but row deletion is not connected on this device; the row remains.';

  @override
  String get fnthinkRevokeRowRemains =>
      'The server revoked it, but deleting this row failed; the row remains.';

  @override
  String fnthinkRevokeFailed(String reason) {
    return 'Revoking failed ($reason); the row remains in the list, reflecting the current state.';
  }

  @override
  String get fnthinkEndpointTitle => 'Ingress endpoints (for NAS / scripts)';

  @override
  String get fnthinkEndpointWhy =>
      'Long-lived tokens that third-party platforms use to push notifications to this device. The server stores only a digest; the token below is shown only this time and cannot be seen again after leaving the page.';

  @override
  String get fnthinkEndpointEntryDesc =>
      'A long-lived token that lets external services — a NAS, scripts, monitoring — push in. Most people never need to touch this.';

  @override
  String fnthinkEndpointCap(int max) {
    return 'This device can create up to $max endpoints; at the cap, new endpoints are refused and endpoints in use are not displaced.';
  }

  @override
  String fnthinkEndpointCountOf(int n, int max) {
    return 'This device already has $n endpoints (limit $max).';
  }

  @override
  String get fnthinkEndpointNeverUsed => 'Never received a message';

  @override
  String fnthinkEndpointLastUsed(String ago) {
    return 'Last received $ago';
  }

  @override
  String get fnthinkEndpointLastUsedUnknown =>
      'Not reported (the other device\'s build is older)';

  @override
  String get fnthinkEndpointCreate => 'Create endpoint';

  @override
  String get fnthinkEndpointDefaultName => 'Created in the app';

  @override
  String fnthinkEndpointId(String id) {
    return 'Endpoint ID: $id';
  }

  @override
  String fnthinkEndpointSecret(String secret) {
    return 'Token: $secret';
  }

  @override
  String get fnthinkEndpointOnce =>
      'This token is shown only once; copy it now. Afterwards you can only create a new endpoint (the old token cannot be recovered).';

  @override
  String get fnthinkEndpointTutorial => 'Calling this endpoint';

  @override
  String get fnthinkEndpointPostWhy =>
      'The token is placed in the request header, not the URL, so it will not appear in reverse-proxy access logs. You can copy the full request example as-is';

  @override
  String get fnthinkEndpointGetWarning =>
      'The GET form is shown as a shape only: it puts the token in the URL path, so it does land in the reverse proxy\'s access log. Until log redaction is configured on this server, this branch gives no copyable real token — use the POST above if you need it working now.';

  @override
  String get fnthinkEndpointCopyPushUrl => 'Copy push URL';

  @override
  String get fnthinkEndpointPushUrlWhy =>
      'When you only need to paste into another app\'s single Webhook field, this form carries the token in the last path segment, so a plain POST is enough — no request headers required. ⚠ A token in the URL does land in the reverse proxy\'s access log. Until log redaction is configured on this server, prefer the Bearer form above whenever your client can send headers.';

  @override
  String fnthinkEndpointFieldAlias(String title, String body) {
    return 'Field names differ across platforms; the first non-empty value wins. Title candidates: $title. Body candidates: $body. Extra fields such as type／level／item are ignored; all payloads are treated as regular notifications (this token only posts notifications; requests carrying action／setting will be rejected). The delivery target cannot be specified in the request — it always targets this device only';
  }

  @override
  String get fnthinkEndpointCopyId => 'Copy endpoint ID';

  @override
  String get fnthinkEndpointCopySecret => 'Copy token';

  @override
  String get fnthinkEndpointCopyCommand => 'Copy the whole command';

  @override
  String get fnthinkEndpointCopyHint =>
      'One-tap copy works only for a while right after you create (or rotate) one: the token lives just in this page\'s memory, and once you leave the page it can no longer be filled in — rotate to copy again.';

  @override
  String fnthinkEndpointFailed(String reason) {
    return 'Endpoint creation failed ($reason); no token was returned, so there is no \"created but uncopiable\" state.';
  }

  @override
  String get fnthinkEndpointListPending =>
      'The number of endpoints on this device has not been queried. \"None\" and \"not yet queried\" are different statements, so nothing is listed here and no claim of none is made.';

  @override
  String get fnthinkEndpointListRead =>
      'Query endpoints created on this device';

  @override
  String fnthinkEndpointRowNamed(String name, String id) {
    return '\"$name\" · $id';
  }

  @override
  String fnthinkEndpointRowUnnamed(String id) {
    return 'Unnamed · $id';
  }

  @override
  String get fnthinkEndpointUsable => 'Accepting pushes';

  @override
  String fnthinkEndpointNotUsable(String status) {
    return 'No longer accepting pushes (the server records the status as \"$status\")';
  }

  @override
  String get fnthinkEndpointNone =>
      'Query completed: this device has no ingress endpoints. Use the button above to create one if needed.';

  @override
  String fnthinkEndpointListFailed(String reason) {
    return 'This query failed ($reason); \"query failed\" is not \"none\", so nothing is listed here and no claim of none is made.';
  }

  @override
  String fnthinkEndpointListCount(int n) {
    return '$n endpoint(s) on this device';
  }

  @override
  String get fnthinkEndpointRevoke => 'Close this endpoint';

  @override
  String get fnthinkEndpointRevokeAskTitle => 'Close this endpoint?';

  @override
  String fnthinkEndpointRevokeAskMsg(String id) {
    return 'After $id is closed, callers holding that token are refused immediately. The token cannot be recovered: the server stores only a digest, so continuing to use it requires creating a new endpoint.';
  }

  @override
  String fnthinkEndpointRevoked(String id) {
    return 'Closed $id: that endpoint no longer accepts pushes. The record remains, and the list shows it stopped.';
  }

  @override
  String fnthinkEndpointRevokeAlreadyGone(String id) {
    return '$id had already stopped accepting pushes; this operation met the goal and is not a failure.';
  }

  @override
  String fnthinkEndpointRevokeFailed(String reason) {
    return 'This endpoint was not closed ($reason); it still accepts pushes, and the list shows the server\'s copy.';
  }

  @override
  String get fnthinkEndpointRotate => 'Rotate token';

  @override
  String get fnthinkEndpointRotateAskTitle => 'Rotate this endpoint\'s token?';

  @override
  String get fnthinkEndpointRotateAskMsg =>
      'Rotating generates a new token, shown only once. The old token remains valid until the grace period ends (the time is shown below); after that, callers holding the old token are refused.';

  @override
  String fnthinkEndpointRotated(String id) {
    return 'Rotated the token for $id; the new token is shown above only once.';
  }

  @override
  String fnthinkEndpointRotateGrace(String until) {
    return 'The old token remains valid until $until.';
  }

  @override
  String fnthinkEndpointRotateNotRotated(String id) {
    return '$id has stopped accepting pushes, so its token was not rotated; rotation does not restore the endpoint. Create a new one to continue using it.';
  }

  @override
  String fnthinkEndpointRotateFailed(String reason) {
    return 'Token rotation failed ($reason)';
  }

  @override
  String get fnthinkPresenceLive =>
      'Persistent background fetching (long polling; returns immediately when a message is available).';

  @override
  String get fnthinkPresenceLiveNoLock =>
      'Persistent background fetching (long polling, but the system did not grant a wake lock).';

  @override
  String fnthinkPresenceNext(String time, int seconds) {
    return 'Next automatic wake-up: $time (every ${seconds}s).';
  }

  @override
  String fnthinkPresenceStreamHealthy(int seconds) {
    return 'Real-time wake-up connected · fallback interval ${seconds}s';
  }

  @override
  String fnthinkPresenceNextNoCadence(String time) {
    return 'Next automatic wake-up: $time (interval unknown).';
  }

  @override
  String fnthinkPresenceBackoff(int minutes, int seconds) {
    return 'Rate-limit backoff: automatic retry in about $minutes min $seconds s (a one-off backoff, not the regular interval).';
  }

  @override
  String get fnthinkPresenceAsleep =>
      'Not running automatically right now (the switch is off, or relay consent has not been granted).';

  @override
  String get fnthinkPresenceDead =>
      'The automatic recovery chain is broken: this device will no longer wake on its own (the switch and consent are still enabled).';

  @override
  String get fnthinkPresencePendingFirstRound =>
      'The first round has not been scheduled yet (just started; later rounds are scheduled automatically after the first round completes).';

  @override
  String get fnthinkPresenceRecover => 'Recover';

  @override
  String fnthinkLastRoundAt(Object time) {
    return 'Last successful fetch: $time';
  }

  @override
  String get fnthinkLastRoundNever =>
      'Last successful fetch: none recorded yet';

  @override
  String fnthinkPersistFailedWarning(int count) {
    return '$count Fnthink message(s) in the last round could not be written to the local inbox and may be lost. Check free storage and retry.';
  }

  @override
  String fnthinkPersistQueuedWarning(int count) {
    return '$count Fnthink message(s) are still held locally and have not been written to the inbox; they will be retried before each fetch round starts.';
  }

  @override
  String fnthinkPersistAbandonedWarning(int count) {
    return '$count Fnthink message(s) have stopped being retried (held for over 24 hours or attempted 20 times) and will no longer be written to the inbox automatically.';
  }

  @override
  String get fnthinkPersistAbandonedClear => 'Clear this count';

  @override
  String fnthinkWorkChain(
    Object fanoutWork,
    Object presenceWork,
    Object queue,
  ) {
    return 'Background tasks: fetch $presenceWork · fanout $fanoutWork · $queue queued';
  }

  @override
  String fnthinkDiagAlarmAt(String time) {
    return 'Last alarm fired: $time';
  }

  @override
  String get fnthinkDiagAlarmNever => 'Last alarm fired: none recorded yet';

  @override
  String fnthinkDiagWorkerAt(String result, String time) {
    return 'Last background round: $result · $time';
  }

  @override
  String get fnthinkDiagWorkerNever =>
      'Last background round: none recorded yet';

  @override
  String fnthinkDiagPollAt(String time, String status) {
    return 'Last poll: $time · $status';
  }

  @override
  String get fnthinkDiagPollNever => 'Last poll: none recorded yet';

  @override
  String fnthinkDiagStreamAt(String time) {
    return 'Last SSE byte: $time';
  }

  @override
  String get fnthinkDiagStreamNever => 'Last SSE byte: none recorded yet';

  @override
  String fnthinkDiagSystem(
    String doze,
    String battery,
    String powerSave,
    String exact,
  ) {
    return 'System: Doze $doze · battery optimization ignored $battery · power save $powerSave · exact alarm $exact';
  }

  @override
  String get fnthinkDiagYes => 'Yes';

  @override
  String get fnthinkDiagNo => 'No';

  @override
  String get fnthinkScreenKeepalive =>
      'Keep receiving while locked (increases battery use)';

  @override
  String get fnthinkScreenKeepaliveDesc =>
      'Keeps the CPU awake while the screen is off so messages arrive sooner; battery use increases noticeably.';

  @override
  String get fnthinkBypassWakeTitle => 'Bypass wake (notification doorbell)';

  @override
  String get fnthinkBypassWakeEntryAction => 'Bypass wake settings';

  @override
  String get fnthinkBypassWakeDesc =>
      'Pick a reliable app as a \"doorbell\": a matching new notification only wakes Fnthink to fetch real messages; it is not forwarded or logged. Matched notifications are dismissed silently.';

  @override
  String get fnthinkBypassWakeAppTitle => 'Doorbell app';

  @override
  String get fnthinkBypassWakeAppUnset => 'Not selected';

  @override
  String get fnthinkBypassWakePickApp => 'Choose app';

  @override
  String get fnthinkBypassWakeAppGuideTitle =>
      'Doorbell app types and examples';

  @override
  String get fnthinkBypassWakeAppGuideDesc =>
      'Choose an app whose notifications arrive reliably and are not bundled or muted by the system. Common options:';

  @override
  String get fnthinkBypassWakeAppTypeMessaging =>
      'Messaging / group bots: WeCom, DingTalk, Feishu, Telegram; use a dedicated group or bot.';

  @override
  String get fnthinkBypassWakeAppTypeMail =>
      'Email: QQ Mail, NetEase Mail Master, Gmail; new-mail notifications are reliable and work well with forwarding rules.';

  @override
  String get fnthinkBypassWakeAppTypePush =>
      'Dedicated push tools: Bark, ntfy; receive only doorbell messages with minimal noise.';

  @override
  String get fnthinkBypassWakeAppTypeAvoid =>
      'Avoid: personal chats, system SMS or Phone, and apps that bundle multiple messages into one notification; they may not alert or match the keyword reliably.';

  @override
  String get fnthinkBypassWakeAppTypeCaveat =>
      'Some messaging apps do not put message text in standard notification fields. If the keyword never matches, leave it empty (match by package name) or switch to email or a group bot notification.';

  @override
  String get fnthinkBypassWakeKeywordTitle => 'Doorbell keyword (optional)';

  @override
  String get fnthinkBypassWakeKeywordDesc =>
      'Only notifications whose title or text contains this keyword wake Fnthink; leave empty to treat any notification from the app as a doorbell';

  @override
  String get fnthinkBypassWakeReceiveOff =>
      'Fnthink receiving is off, so the doorbell will not trigger a wake.';

  @override
  String get fnthinkBypassWakePrivacy =>
      'Only package name and keyword are compared; doorbell notification content is not stored. The ping itself passes through the doorbell app and its servers (it carries no Fnthink content).';

  @override
  String get fnthinkBypassWakeStatusUnconfigured =>
      'Doorbell status: not configured (turn it on and pick a doorbell app to start recording)';

  @override
  String get fnthinkBypassWakeStatusUnavailable =>
      'Doorbell status: wake records unavailable in this build';

  @override
  String get fnthinkBypassWakeStatusNever =>
      'Last doorbell wake: no record yet';

  @override
  String fnthinkBypassWakeStatusAt(String time, String result) {
    return 'Last doorbell wake: $time · $result';
  }

  @override
  String get fnthinkBypassWakeResultEnqueued => 'Wake queued';

  @override
  String get fnthinkBypassWakeResultThrottled =>
      'Duplicate within 5s, skipped by throttle';

  @override
  String get fnthinkBypassWakeResultReceiveOff => 'Fnthink receiving is off';

  @override
  String get fnthinkBypassWakeResultFailed => 'Failed to queue wake';

  @override
  String fnthinkDiagScreenLock(String enabled, String held) {
    return 'Keep receiving while locked: switch $enabled · wake lock $held';
  }

  @override
  String get fnthinkExactAlarmMissing =>
      'Exact alarms not granted: background fetches may be delayed.';

  @override
  String get fnthinkBatteryOptMissing =>
      'Battery optimization not ignored: the system may limit background fetches.';

  @override
  String get fnthinkGrantNow => 'Grant access';

  @override
  String get fnthinkInboxSelfCheckTitle => 'Notification channel self-check';

  @override
  String get fnthinkInboxSelfCheckOk => 'Inbox channel is configured correctly';

  @override
  String get fnthinkInboxIssueNotificationsOff =>
      'System notification permission is disabled.';

  @override
  String get fnthinkInboxIssueChannelMissing =>
      'Inbox channel not created yet (it will be created automatically on the first message).';

  @override
  String get fnthinkInboxIssueNotHigh =>
      'The channel has been downgraded by the system (heads-up banners are no longer shown).';

  @override
  String get fnthinkInboxIssueNoSound =>
      'No sound is configured for the channel.';

  @override
  String get fnthinkInboxIssueNoVibration =>
      'Channel vibration is not enabled.';

  @override
  String get fnthinkInboxIssueLockscreen => 'Not shown on the lock screen';

  @override
  String get fnthinkInboxSelfCheckSettings => 'System settings';

  @override
  String get fnthinkInboxSelfCheckRebuild => 'Rebuild channel';

  @override
  String get fnthinkInboxSelfCheckTest => 'Send test notification';

  @override
  String get fnthinkInboxSelfCheckRefresh => 'Re-check';

  @override
  String fnthinkInboxSelfCheckRebuilt(Object id) {
    return 'Switched to a new high-priority channel: $id';
  }

  @override
  String get fnthinkInboxSelfCheckTestSent =>
      'Test notification sent. Check the lock screen to confirm sound and vibration.';

  @override
  String get fnthinkInboxSelfCheckTestFailed =>
      'The test notification could not be sent (check the system notification permission first).';

  @override
  String fnthinkRegisterRateLimited(int minutes, int seconds) {
    return 'Registration is rate-limited; retrying automatically in $minutes min $seconds s';
  }

  @override
  String get fnthinkRegisterDayQuota =>
      'Today\'s registration quota is used up; it resets tomorrow. This device retries automatically.';

  @override
  String get fnthinkReply => 'Reply';

  @override
  String get fnthinkResend => 'Resend';

  @override
  String get fnthinkReplySource => 'Reply to source notification';

  @override
  String fnthinkReplySourceHint(String peer) {
    return 'This text goes back to $peer as one L3 command; its notification shade types it into that notification\'s quick-reply box. If the notification was dismissed, or never had a reply box, the other side answers with a failure.';
  }

  @override
  String get fnthinkReplySourceText => 'Reply text';

  @override
  String get fnthinkReplySourceNeedsText => 'Write the reply text first';

  @override
  String fnthinkReplyTitle(String title) {
    return 'Reply: $title';
  }

  @override
  String get fnthinkDirSent => 'Sent (fnthink)';

  @override
  String get fnthinkSentEmpty =>
      'Nothing sent yet. This tab only lists what this device sent.';

  @override
  String get fnthinkSender => 'Sender';

  @override
  String get fnthinkSentAt => 'Sent';

  @override
  String get fnthinkPeerAckedAt => 'Received by peer';

  @override
  String get fnthinkReceivedAt => 'Received';

  @override
  String get fnthinkRecipient => 'Recipient';

  @override
  String get l3SettingsSectionTitle => 'System settings a peer can request';

  @override
  String get l3SettingsSectionDesc =>
      'Each item in this tier requires manual confirmation on this device. Items not granted remain listed, greyed out with the reason.';

  @override
  String get l3StateMissing => 'Not granted on this device yet';

  @override
  String get l3StateUnreadable => 'This device does not report a state';

  @override
  String get l3StateUnsupported => 'Not available on this device';

  @override
  String get l3ItemAutostart => 'Auto-start (per vendor)';

  @override
  String get l3ItemMonitoring => 'Notification forwarding listener';

  @override
  String get l3ItemCollectInbox => 'Fnthink inbox switch';

  @override
  String get l3ItemNotificationReply => 'Reply to notification';

  @override
  String get l3NoteAutostart =>
      'Android exposes per-vendor entry points only; there is no unified reading';

  @override
  String get l3NoteLivesInFnthinkPage =>
      'This switch is on the Fnthink Push page';

  @override
  String get updateBlockIntegrityFailed =>
      'Update package verification failed. Installation blocked.';

  @override
  String get updateBlockChecksumMismatch =>
      'Update package integrity check failed (checksum mismatch). Installation blocked.';

  @override
  String get updateBlockUnverifiable =>
      'Cannot verify the update package. Installation blocked.';

  @override
  String get updateFailAllUrls => 'All download addresses failed.';

  @override
  String get updateFailDownloaderStart => 'Cannot start the system downloader.';

  @override
  String get updateFailProgressQuery => 'Failed to read the download progress.';

  @override
  String updateFailDownloader(String detail) {
    return 'System downloader failed$detail.';
  }

  @override
  String updateFailHttpStatus(int code) {
    return 'Download failed: HTTP $code.';
  }

  @override
  String get updateSizeUnknown => 'Unknown';

  @override
  String get updateNotificationTitle => 'Notification Forwarder Update';

  @override
  String get updateServerTitle => 'Update server';

  @override
  String get updateServerEntryDesc =>
      'Choose which server update checks use (China or Global)';

  @override
  String get updateServerShort =>
      'This page decides which server checks and downloads updates. It does not change the Fnthink Push service address.';

  @override
  String get updateServerHelpTitle =>
      'What the two options mean and how to choose';

  @override
  String get updateServerHelpBody =>
      'Updates are published on two servers: notice.fnthink.com for China and notice.fnthink.top for global users. Except for the domain suffix and CDN host name, the links are identical. On first entry, one server is selected based on measured network latency; afterwards, both are probed each time this page is opened. You may also switch to manual mode to pin one server, which then remains fixed. “Automatic” means following the most recent measurement: if this page is not opened, the previously measured server remains in use. The actual installer download address is issued by the selected server; version information is maintained separately on each server and may be briefly inconsistent. In that case this page lists the latest version reported by each server so you can decide which one to switch to.';

  @override
  String get updateServerModeSection => 'Choice';

  @override
  String get updateServerModeAuto => 'Automatic (by measured latency)';

  @override
  String get updateServerModeManual => 'Manual (pin one)';

  @override
  String get updateServerListSection => 'Servers';

  @override
  String get updateRegionMainland => 'China';

  @override
  String get updateRegionInternational => 'Global';

  @override
  String get updateServerInUse => 'In use';

  @override
  String get updateServerProbeNow => 'Probe now';

  @override
  String get updateServerProbing => 'Probing...';

  @override
  String get updateServerAutoUnprobed =>
      'Automatic mode has no measurement yet: the default server is in use.';

  @override
  String get updateServerBothDown =>
      'Neither server answered: the default server is in use for now. Probe again later, or pin one manually.';

  @override
  String get updateServerUnprobed => 'Not probed yet';

  @override
  String get updateServerNoAnswer => 'No response (network or DNS failure)';

  @override
  String updateServerHttpStatus(int code) {
    return 'This server returned HTTP $code';
  }

  @override
  String updateServerLatestLine(String version, String build) {
    return 'Latest version reported: $version+$build';
  }

  @override
  String updateServerCdnLine(String host) {
    return 'Package download host: $host';
  }

  @override
  String updateServerCdnMismatch(Object actual, Object expected) {
    return 'Note: the installer actually comes from $actual, not the expected $expected for this region';
  }

  @override
  String get updateServerAnswerEmpty =>
      'Connected, but the server returned no version information';

  @override
  String get remoteExecSection => 'Remote execution';

  @override
  String get remoteExecWhyTitle =>
      'What decides the safety boundary of remote execution';

  @override
  String get remoteExecShort =>
      'Others can make this device act. Off by default — an upgrade will not turn it on for you.';

  @override
  String get remoteExecWhy =>
      'Others can make this device act. Safety depends on two things: the channel the command arrives on, and whether a credential comes with it. The switch is off by default — an upgrade never makes that decision for you.';

  @override
  String get remoteExecEnabledOn => 'On';

  @override
  String get remoteExecEnabledOff => 'Off';

  @override
  String get remoteExecNeedsCredential =>
      'On but no credential is set; no high-risk (L3) command can get in.';

  @override
  String get remoteExecLocalTriggerSection => 'Local notification trigger';

  @override
  String get remoteExecLocalTriggerShort =>
      'Run commands contained in notifications from selected apps on this device';

  @override
  String get remoteExecLocalTriggerWhyTitle =>
      'How the local notification trigger works';

  @override
  String get remoteExecLocalTriggerWhy =>
      'This path carries no credential: it reads the body of a notification, so any app that can write text into its own notification is a potential command source. While enabled, a notification from one of the selected apps below that matches a whitelist keyword and starts with the command envelope will run on this device (L2 app actions only; L3 system settings cannot run this way). Off by default; disabling it does not affect commands from paired devices over Fnthink Push. Note that the trigger app list and the forwarding list are separate: one decides whose notifications may act on this device, the other decides whose notifications are forwarded.';

  @override
  String get remoteExecLocalTriggerOn =>
      'On: only notifications from selected apps with a keyword hit can trigger';

  @override
  String get remoteExecLocalTriggerOff =>
      'Off: no notification body will be executed';

  @override
  String get remoteExecLocalTriggerApps => 'Apps that may trigger';

  @override
  String get remoteTriggerFilterTitle => 'Triggerable Apps';

  @override
  String get remoteTriggerAllow => 'Allow';

  @override
  String get remoteTriggerBlock => 'Block';

  @override
  String get remoteTriggerAllowModeInfo =>
      'Mode: Allow; only the notification content of selected apps can trigger remote commands on this device';

  @override
  String remoteTriggerAllowModeSelected(int n) {
    return '$n apps selected; only their notifications can trigger remote commands';
  }

  @override
  String get remoteTriggerBlockModeInfo =>
      'Mode: Block; except for selected apps, notifications from other apps can trigger';

  @override
  String remoteTriggerBlockModeSelected(int n) {
    return '$n apps selected; their notifications will not trigger remote commands';
  }

  @override
  String get remoteExecLocalTriggerAllowNone =>
      '0 apps allowed; no notification can trigger anything';

  @override
  String remoteExecLocalTriggerAllowCount(int count) {
    return '$count app(s) allowed';
  }

  @override
  String remoteExecLocalTriggerBlockCount(int count) {
    return 'Every app except $count can trigger';
  }

  @override
  String get remoteExecOpenSettings => 'Remote execution settings';

  @override
  String get remoteExecSendPage => 'Send a remote command';

  @override
  String get remoteExecHistory => 'Remote execution history';

  @override
  String get remoteExecDelayTitle => 'Cancel window';

  @override
  String remoteExecDelayUsingDefault(int seconds) {
    return 'This runs automatically ${seconds}s later (the protocol default)';
  }

  @override
  String remoteExecDelayChosen(int seconds) {
    return 'This runs automatically ${seconds}s later (custom value)';
  }

  @override
  String remoteExecDelayRange(int min, int max) {
    return 'Allowed range $min–${max}s, set by the protocol, not a local preference';
  }

  @override
  String get remoteExecDelayReset => 'Restore protocol default';

  @override
  String remoteExecDelayInvalid(String reason) {
    return 'The delay setting is not in effect: $reason';
  }

  @override
  String remoteExecPendingBanner(String item, int seconds) {
    return 'Remote command \"$item\" runs in ${seconds}s unless you cancel';
  }

  @override
  String get remoteExecCancel => 'Cancel';

  @override
  String get remoteExecCancelled => 'Cancelled — that command will not run';

  @override
  String get remoteExecCancelTooLate =>
      'It already started, so it cannot be undone (the action may be half done)';

  @override
  String get remoteCredWhyTitle =>
      'Why the credential and the device identity are two different keys';

  @override
  String get remoteCredShort =>
      'This key authorizes others to make this device act; it is not the key that proves this device\'s identity.';

  @override
  String get remoteCredWhy =>
      'A credential authorizes a remote command and is different from the device identity key: one proves this device\'s identity, the other authorizes someone to make it act.';

  @override
  String get remoteCredKeySection => 'Advanced key';

  @override
  String get remoteCredKeyNone => 'Not set yet';

  @override
  String get remoteCredKeySetNoFingerprint =>
      'Set (this device has no fingerprint for it and cannot identify which key it is)';

  @override
  String remoteCredKeySet(String fingerprint) {
    return 'Set, fingerprint $fingerprint';
  }

  @override
  String remoteCredKeyMin(int min) {
    return 'At least $min characters, set by the protocol';
  }

  @override
  String get remoteCredKeyGenerate => 'Generate key';

  @override
  String get remoteCredKeyCustom => 'Set your own key';

  @override
  String get remoteCredKeyOnce =>
      'This key string is shown only once: save it now somewhere only you can access, or hand it to the other device in person. After this page is closed, only the hash remains on this device; nobody, including you, can read the string again.';

  @override
  String get remoteCredKeyReset => 'Remove this key';

  @override
  String get remoteCredKeyResetAsk =>
      'Once removed, the other side\'s copy stops working immediately; generate a new one and hand it over in person.';

  @override
  String get remoteCredTotpSection => 'Two-step code (TOTP)';

  @override
  String get remoteCredTotpNone => 'Not set yet';

  @override
  String get remoteCredTotpSet => 'Set';

  @override
  String get remoteCredTotpGenerate => 'Generate seed';

  @override
  String get remoteCredTotpLink => 'Link to add to the authenticator app';

  @override
  String get remoteCredTotpSecret =>
      'Secret string (can also be entered manually in the authenticator app)';

  @override
  String get remoteCredTotpOnce =>
      'This code seed is shown only once and exists only on the receiving device: enter it into the other device\'s authenticator app now, or hand it over in person to be entered there. Afterwards the authenticator holds it and no server sees it; once this page is closed, only the seed remains on this device.';

  @override
  String get remoteCredTotpClear => 'Remove this seed';

  @override
  String remoteCredProblem(String reason) {
    return 'The credential stored on this device is unusable: $reason';
  }

  @override
  String get remoteCredResetAll => 'Reset everything';

  @override
  String get remoteCredResetAllAsk =>
      'After a full reset, both the advanced key and the code seed held by the other side stop working immediately. To continue remote execution, generate new ones and hand them over in person.';

  @override
  String get remotePeersReadFailed =>
      'The peer list could not be read (the table was not returned). This does not mean \"no paired devices\"; check the Device pairing page first.';

  @override
  String get remoteActionListenerStart =>
      'Make the other device start listening to notifications';

  @override
  String get remoteActionListenerStop =>
      'Make the other device stop listening to notifications';

  @override
  String get remoteActionChannelToggle =>
      'Enable or disable one push channel over there';

  @override
  String get remoteActionBatteryGet => 'Check the other device\'s battery';

  @override
  String get remoteActionTemperatureGet =>
      'Check the other device\'s temperature';

  @override
  String get remoteActionSignalGet => 'Check the other device\'s signal status';

  @override
  String get remoteActionNetworkGet =>
      'Check the other device\'s network status';

  @override
  String get remoteActionDeviceInfo => 'Check the other device\'s device info';

  @override
  String get remoteActionStorageGet =>
      'Check the other device\'s storage and memory';

  @override
  String get remoteActionDeviceStatePush =>
      'Have the other device report its device state now';

  @override
  String get remoteActionNotificationsReport =>
      'Have the other device send back its recent notifications';

  @override
  String get remoteActionNotificationReply =>
      'Have the other device reply to a notification';

  @override
  String get remoteActionAlertRing => 'Make the other device ring and vibrate';

  @override
  String get remoteActionSmsSearch =>
      'Search the other device’s SMS by keyword';

  @override
  String get remoteActionAppLaunch =>
      'Have the other device open a registered entry';

  @override
  String get remoteActionCallsSearch =>
      'Search the other device\'s call log by keyword';

  @override
  String get remoteActionLocationGet =>
      'Have the other device get and report its current location now';

  @override
  String get remoteActionCameraSnap => 'Have the other device take a photo';

  @override
  String get remoteActionContactsSearch =>
      'Search the other device’s contacts by keyword';

  @override
  String get fnthinkReadContactsTitle => 'Contacts';

  @override
  String get fnthinkReadContactsSubtitle =>
      'Let paired devices search this device\'s contacts by name or number';

  @override
  String get fnthinkReadContactsDenied =>
      'Contacts permission not granted; this remains off. Toggle again to retry, or grant it in system settings.';

  @override
  String get fnthinkReadSmsRetentionTitle => 'SMS retained on this device';

  @override
  String get fnthinkReadSmsRetentionSubtitle =>
      'Let paired devices search the SMS this device has already captured';

  @override
  String get fnthinkReadSmsRetentionDenied =>
      'No system permission is needed here; this searches the local store';

  @override
  String get fnthinkReadCameraTitle => 'Camera';

  @override
  String get fnthinkReadCameraSubtitle =>
      'Let paired devices take a photo on this device (the photo file stays on this device and the image is sent back with the reply through the relay; the app must be open on screen)';

  @override
  String get fnthinkReadCameraDenied =>
      'Camera permission not granted; this remains off. Toggle again to retry, or grant it in system settings.';

  @override
  String get fnthinkPhotoLabel => 'Photo';

  @override
  String get fnthinkPhotoBroken => 'This photo could not be displayed';

  @override
  String get fnthinkPhotoOmitted => 'Photo not included';

  @override
  String get fnthinkReadLocationTitle => 'Location';

  @override
  String get fnthinkReadLocationSubtitle =>
      'Let paired devices get this device\'s current location on demand (latitude, longitude, altitude, accuracy and address) and report it back';

  @override
  String get fnthinkReadLocationDenied =>
      'Location permission not granted (remote read requires setting Location to \"Allow all the time\" in system settings); this remains off. Toggle again to retry, or grant it in system settings.';

  @override
  String get fnthinkReadPageTitle => 'Readable remotely';

  @override
  String get fnthinkReadEntryShort =>
      'What the other side can read from this device; each item is off by default and enabled separately.';

  @override
  String get fnthinkReadWhy =>
      'Off by default: turn one on and paired devices can read it remotely (turning it on asks the system for that permission).';

  @override
  String get fnthinkReadWhyTitle => 'How remote reading is gated';

  @override
  String get fnthinkReadWhyBody =>
      'Two switches must both be on: (1) the toggle on this page — the device owner\'s explicit decision, off by default, changeable anytime, takes effect immediately when turned off; (2) Android runtime permission — requested on first use, changeable anytime in system settings. Only reads initiated by paired devices through the remote command surface take effect; the content is returned as a regular message (with receipt, delivered to the inbox), not as arbitrary device access.';

  @override
  String get fnthinkReadCallsTitle => 'Call log';

  @override
  String get fnthinkReadCallsSubtitle =>
      'Let paired devices search this device\'s call log by keyword (numbers and names)';

  @override
  String get fnthinkReadCallsDenied =>
      'Call-log permission not granted; this remains off. Toggle again to retry, or grant it in system settings.';

  @override
  String get remoteSendCallsKeywordLabel => 'Keyword or number to search';

  @override
  String get remoteSendCallsKeywordWhy =>
      'Only matching entries are returned (time / direction / party / duration). If that item is disabled under the other device\'s \"Readable remotely\", this command will not run.';

  @override
  String remoteSendNeedsCallsKeyword(int min, int max) {
    return 'The keyword must be $min–$max characters and contain no control characters.';
  }

  @override
  String get fnthinkShortcutsTitle => 'Entries openable from another device';

  @override
  String get fnthinkShortcutsWhy =>
      'The other side can only open entries you register here: give a name, then the target that opens it - a link the app itself publishes, or this device\'s \"package/class\".';

  @override
  String get fnthinkShortcutsEmpty =>
      'No entries registered yet - without one, the other side\'s \"open an entry\" action has no name to match and does nothing.';

  @override
  String get fnthinkShortcutsAdd => 'Add one';

  @override
  String get fnthinkShortcutsNameLabel =>
      'Name (the other side calls it by this)';

  @override
  String get fnthinkShortcutsTargetLabel => 'Target (a link, or package/class)';

  @override
  String get fnthinkShortcutsNameInvalid =>
      'The name must be 1-32 characters with no control characters.';

  @override
  String get fnthinkShortcutsTargetInvalid =>
      'The target must be a link with a scheme, or \"package/class\".';

  @override
  String get fnthinkShortcutsDuplicate => 'That name is already registered.';

  @override
  String fnthinkShortcutsDeleteAsk(String name) {
    return 'After deleting \"$name\", the other side can no longer open it by that name. Continue?';
  }

  @override
  String get fnthinkShortcutsBrokenTag => 'Won\'t open';

  @override
  String fnthinkShortcutsBrokenExplain(String name) {
    return '\"$name\" was registered by an older version and the system cannot open it; the other side calling it by that name gets \"refused\". Delete it and register it again.';
  }

  @override
  String get remoteSettingNotification =>
      'Ask the other device to open its notification-listener page';

  @override
  String get remoteSettingExactAlarm =>
      'Ask the other device to open its exact-alarm page';

  @override
  String get remoteSettingBatteryOptimization =>
      'Ask the other device to turn off battery optimization';

  @override
  String get remoteSettingAutostart =>
      'Ask the other device to enable autostart (per vendor)';

  @override
  String get remoteSettingMonitoring =>
      'Turn the other device\'s notification forwarding master switch on/off';

  @override
  String get remoteSettingCollectInbox =>
      'Turn the other device\'s Fnthink inbox collection on/off';

  @override
  String get remoteCategoryListening => 'Listening & relay';

  @override
  String get remoteCategoryChannels => 'Channels & status';

  @override
  String get remoteCategorySearch => 'Content lookup';

  @override
  String get remoteCategoryDevice => 'Device actions';

  @override
  String get remoteCategorySystem => 'System & permissions';

  @override
  String get remoteCategoryUncategorized =>
      'Uncategorized (this table lags the contract)';

  @override
  String get remoteOutcomePerformed => 'Done on this device';

  @override
  String get remoteOutcomeReported =>
      'What was found was sent back to the requester';

  @override
  String get remoteOutcomeSet =>
      'That setting now holds the value the peer asked for';

  @override
  String get remoteSendFamilyLabel => 'Channel family';

  @override
  String get remoteSendChannelIdWhy =>
      'This is the only field you enter manually: this device cannot see which channels the other device has configured (listing them requires protocol support). The family and on/off target are selected below and assembled into a format the other device recognizes.';

  @override
  String get remoteSendWantOn => 'Set to on';

  @override
  String get remoteSendWantOff => 'Set to off';

  @override
  String get remoteSendNeedsFamily => 'No channel family selected yet.';

  @override
  String get remoteSendNeedsWant =>
      'No target state selected. Specifying only \"toggle\" without the desired state means a redelivery will revert it.';

  @override
  String get remoteSendLevel => 'Sending level';

  @override
  String get remoteSendLevelL1 =>
      'Basic status: read-only queries for the other device\'s battery, temperature, signal, network, device info, storage and memory; available after pairing without per-item grants, and cannot run actions or change settings';

  @override
  String get remoteSendLevelL2 =>
      'App actions: relayed through Fnthink only; credential optional. L2 app actions only, each requires its own grant';

  @override
  String get remoteSendLevelL3 =>
      'System settings: relayed through Fnthink only, and must carry a key or two-step code; off by default and each run needs local confirmation';

  @override
  String get remoteSendAction => 'Action to run';

  @override
  String get remoteSendArgument => 'Argument (target channel id)';

  @override
  String get remoteSendKeyRequired => 'Advanced key (required at this level)';

  @override
  String get remoteSendTotpRequired => 'Two-step code (required at this level)';

  @override
  String get remoteSendSubmit => 'Send';

  @override
  String get remoteSendCancelNote =>
      'Cancel sends no data; the credential entered here will not leave this device.';

  @override
  String get remoteSendNeedsCredential =>
      'This level must carry either an advanced key or a two-step code; with both empty, nothing can be sent.';

  @override
  String get remoteSendNeedsArgument =>
      'This item requires an argument (the target channel id); it cannot be sent empty.';

  @override
  String get remoteSendReportCountLabel => 'Number of items to return';

  @override
  String get remoteSendReportCountWhy =>
      'Only this text is returned: time, app, title and body. The other device receives a message, not read access to a device.';

  @override
  String remoteSendNeedsReportCount(int min, int max) {
    return 'The number to return must be a whole number between $min and $max.';
  }

  @override
  String get remoteSendSmsKeywordLabel => 'Keyword to search';

  @override
  String get remoteSendSmsKeywordWhy =>
      'Only matching messages are returned (time / number / body). If SMS monitoring is disabled on the other device, this command will not run.';

  @override
  String remoteSendNeedsSmsKeyword(int min, int max) {
    return 'The keyword must be $min–$max characters and contain no control characters.';
  }

  @override
  String get remoteSendShortcutNameLabel => 'Which entry to open';

  @override
  String get remoteSendShortcutNameWhy =>
      'Enter a name registered on the other device (this device cannot see that list). If the name does not match, this command will not run.';

  @override
  String remoteSendNeedsShortcutName(int min, int max) {
    return 'The name must be $min–$max characters and contain no control characters.';
  }

  @override
  String get remoteSendContactsKeywordLabel => 'Name or number to search';

  @override
  String get remoteSendContactsKeywordWhy =>
      'Only matching entries are returned (name / number). If that item is disabled under the other device\'s \"Readable remotely\", this command will not run.';

  @override
  String remoteSendNeedsContactsKeyword(int min, int max) {
    return 'The name or number must be $min–$max characters and contain no control characters.';
  }

  @override
  String get remoteSendStartedNote =>
      'Sent. Wait for the other device to return two receipts, \"executing\" and \"execution_done\"; they will appear in the remote execution history.';

  @override
  String remoteSendFailed(String reason) {
    return 'This send did not go out: $reason';
  }

  @override
  String remoteSendLevelUnknown(String level) {
    return 'This level ($level) is not in the protocol vocabulary; nothing will be sent.';
  }

  @override
  String get remoteHistoryIn => 'Commands received';

  @override
  String get remoteHistoryOut => 'Commands sent';

  @override
  String get remoteHistoryAll => 'All';

  @override
  String get remoteHistoryEmpty => 'No remote execution records yet.';

  @override
  String get fnthinkRemoteCommandRowTitle => 'A remote command';

  @override
  String get fnthinkRetentionLabel => 'Inbox retention';

  @override
  String get fnthinkRetentionDaysUnit => ' days';

  @override
  String get fnthinkRetentionDefault => 'Default';

  @override
  String get fnthinkRetentionPick => 'Change';

  @override
  String get remoteHistoryPending => 'Waiting';

  @override
  String get remoteHistoryNoReceipt => 'No receipt this round; outcome unknown';

  @override
  String get remoteHistoryExecuting => 'Executing';

  @override
  String get remoteHistoryDone => 'Done';

  @override
  String get remoteHistoryFailed => 'Failed';

  @override
  String get remoteHistoryCancelled => 'Cancelled';

  @override
  String remoteHistoryStateUnknown(String state) {
    return 'Unrecognised execution state ($state)';
  }

  @override
  String remoteHistoryResult(String result) {
    return 'Result: $result';
  }

  @override
  String remoteHistoryReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String remoteHistoryArgument(String argument) {
    return 'Argument: $argument';
  }

  @override
  String remoteHistoryFromPeer(String peer) {
    return 'From $peer';
  }

  @override
  String remoteHistoryToPeer(String peer) {
    return 'To $peer';
  }

  @override
  String get remoteHistoryLocalTrigger =>
      'Triggered by this device\'s own app notification (no remote sender)';

  @override
  String get remoteReasonSwitchOff =>
      'The remote-execution master switch is off';

  @override
  String get remoteReasonLocalTriggerOff =>
      'Local notification triggering is switched off';

  @override
  String get remoteReasonAppNotAllowed =>
      'This notification came from an app not allowed to trigger';

  @override
  String get remoteReasonMissingItem => 'The command carried no item';

  @override
  String get remoteReasonConfirmRequired =>
      'This item must be confirmed on the device itself';

  @override
  String remoteReasonNotGranted(String x) {
    return 'The peer is not granted this item: $x';
  }

  @override
  String remoteReasonMissingGrant(String x) {
    return 'This must already be on locally first: $x';
  }

  @override
  String remoteReasonUnknownAction(String x) {
    return 'Unknown action: $x';
  }

  @override
  String remoteReasonUnknownSetting(String x) {
    return 'Unknown setting: $x';
  }

  @override
  String remoteReasonUnknownItem(String x) {
    return 'The grant list holds an item we cannot match: $x';
  }

  @override
  String remoteReasonUnknownCeiling(String x) {
    return 'The peer\'s level ceiling cannot be matched: $x';
  }

  @override
  String remoteReasonLevel(String x) {
    return 'This level is above what the peer was granted: $x';
  }

  @override
  String remoteReasonSourceNotAllowed(String x) {
    return 'This level may not arrive from this source: $x';
  }

  @override
  String get remoteReasonAuthWrong => 'The credential did not match';

  @override
  String get remoteReasonAuthMissing =>
      'This level requires a credential and none was carried';

  @override
  String get remoteReasonAuthMode =>
      'The credential mode is not in the protocol';

  @override
  String get remoteReasonTerminalState =>
      'This one already reached a terminal state';

  @override
  String get remoteReasonIllegalMove =>
      'The state machine was asked to take a forbidden step';

  @override
  String get remoteReasonInterrupted =>
      'This round was interrupted (the app restarted)';

  @override
  String get remoteReasonNoReceipt => 'No receipt this round; outcome unknown';

  @override
  String get remoteReasonCancelledByUser =>
      'You cancelled it inside the undo window';

  @override
  String get remoteReasonCancelledStatusBar =>
      'You cancelled it from the status bar';

  @override
  String get remoteReasonReportNotSent => 'The result report was not sent';

  @override
  String get remoteReasonReportFailed => 'That report attempt failed';

  @override
  String get remoteReasonSmsDisabled =>
      'SMS search is switched off on that device';

  @override
  String get remoteReasonSmsRefused =>
      'SMS access was refused (no SMS permission on that device)';

  @override
  String get remoteReasonSmsFailed => 'The SMS search did not go through';

  @override
  String get remoteReasonCallsDisabled =>
      'Call-log access is switched off on that device';

  @override
  String get remoteReasonCallsRefused =>
      'Call-log access was refused (no call-log permission on that device)';

  @override
  String get remoteReasonCallsFailed =>
      'The call-log search did not go through';

  @override
  String get remoteReasonLocationDisabled =>
      'Location access is switched off on that device';

  @override
  String get remoteReasonLocationRefused =>
      'Location access was refused (no location permission on that device)';

  @override
  String get remoteReasonLocationUnavailable =>
      'The other device cannot get a location right now (permission missing, location services off, or no fix available)';

  @override
  String get remoteReasonLocationFailed => 'No location came back';

  @override
  String get remoteReasonCameraDisabled =>
      'Camera access is switched off on that device';

  @override
  String get remoteReasonCameraRefused =>
      'Camera access was refused (no camera permission on that device)';

  @override
  String get remoteReasonCameraNoForeground =>
      'That device has no visible UI right now, so the system blocks background photos';

  @override
  String get remoteReasonCameraFailed => 'The camera did not produce a shot';

  @override
  String get remoteReasonContactsDisabled =>
      'Contacts access is switched off on that device';

  @override
  String get remoteReasonContactsRefused =>
      'Contacts access was refused (no contacts permission on that device)';

  @override
  String get remoteReasonContactsFailed =>
      'The contact search did not go through';

  @override
  String get remoteReasonAppLaunchUnknownName =>
      'That app name is not registered on the other device';

  @override
  String get remoteReasonAppLaunchRefused =>
      'The other device\'s system refused to open that app';

  @override
  String get remoteReasonAppLaunchFailed =>
      'The other device failed to open that app';

  @override
  String get remoteReasonDeviceStateRefused =>
      'The device-state push was refused';

  @override
  String get remoteReasonAlertRefused => 'The alert ring was refused';

  @override
  String remoteReasonUnmappedAction(String x) {
    return 'This action has no executor yet: $x';
  }

  @override
  String get remoteReasonListenerStart => 'The listener did not start';

  @override
  String get remoteReasonListenerStop => 'The listener did not stop';

  @override
  String remoteReasonNotApplied(String x) {
    return 'This setting did not actually change: $x';
  }

  @override
  String remoteReasonThrew(String x) {
    return 'Executing threw: $x';
  }

  @override
  String remoteReasonBadArgumentKind(String x) {
    return 'This action takes no argument of that kind: $x';
  }

  @override
  String remoteReasonBadArgumentFormat(String x) {
    return 'Arguments are not a JSON object ($x)';
  }

  @override
  String remoteReasonBadArgumentJson(String x) {
    return 'Arguments JSON could not be parsed ($x)';
  }

  @override
  String remoteReasonBadChannelArgument(String x) {
    return 'The channel argument is malformed: $x';
  }

  @override
  String remoteReasonBadKeyword(String x) {
    return 'The keyword argument is malformed: $x';
  }

  @override
  String remoteReasonBadReportCount(String x) {
    return 'The report count is malformed: $x';
  }

  @override
  String remoteReasonMissingArgument(String x) {
    return 'This item needs an argument: $x';
  }

  @override
  String remoteReasonNoSuchChannel(String x) {
    return 'No such channel: $x';
  }

  @override
  String remoteReasonUnexpectedArgument(String x) {
    return 'This action takes no argument: $x';
  }

  @override
  String remoteReasonUnknownTargetWord(String x) {
    return 'The target cannot be matched: $x';
  }

  @override
  String remoteReasonUnknown(String x) {
    return '(no further reason available: $x)';
  }

  @override
  String get remoteHistoryCancel => 'Cancel this one';

  @override
  String get remoteHistoryCancelNote =>
      'Cancelling only applies before execution starts; a record already running is past this window.';

  @override
  String get remoteHistoryBoundary =>
      'This history records only this device\'s own copy: both received and sent commands. Credentials and command text never enter this layer; they travel inside that message\'s encrypted body, while receipts and audit rows each keep their own copy.';

  @override
  String get remoteHistoryBoundaryShort =>
      'This page records only this device\'s own copy';

  @override
  String get fnthinkPeersBoundaryShort =>
      'This section records devices this device has approved';

  @override
  String get fnthinkPairPeerPendingNoteShort =>
      'Submitting only adds a pending request on the other device';

  @override
  String get fnthinkPairApprovedOneWayShort =>
      'Both directions can send now; per-item permissions still require the other device to select them.';

  @override
  String get fnthinkPairLinkRejectedShort => 'This device cannot use this link';

  @override
  String get fnthinkSendNoticeVsCommandShort =>
      'Notice: show content on the other device; command: make it perform an action';

  @override
  String get fnthinkSendTargetWebhookOnlyForNoticeShort =>
      'Commands go only to paired devices';

  @override
  String get fnthinkSendTargetWebhookEmptyShort => 'No enabled Webhook channel';

  @override
  String get remoteSendReportCountWhyShort =>
      'Only this text is returned; no read access';

  @override
  String get remoteSendChannelIdWhyShort =>
      'Enter this field manually: this device cannot list the other device\'s channels';

  @override
  String get fnthinkEndpointWhyShort =>
      'Ingress endpoints: how third parties push notifications to this device';

  @override
  String get fnthinkEndpointListPendingShort =>
      'Endpoint count on this device has not been queried yet';

  @override
  String fnthinkEndpointListFailedShort(String reason) {
    return 'This query failed ($reason)';
  }

  @override
  String get fnthinkShortcutsWhyShort =>
      'The other side can only open entries you registered here';

  @override
  String get fnthinkShortcutsEmptyShort => 'No entries registered yet';

  @override
  String get remotePeersReadFailedShort =>
      'The peer list could not be read; this does not mean no devices are paired';

  @override
  String get remoteCredKeyOnceShort => 'Shown once only; save it now';

  @override
  String get remoteCredTotpOnceShort =>
      'This code seed is shown only once; enroll it in the other device\'s authenticator now';

  @override
  String get fnthinkChannelDisclosureShort =>
      'Whether a push sounds, vibrates, or shows a banner is determined by the system-side notification channel.';

  @override
  String get fnthinkRemoteTitle => 'Remote control';

  @override
  String get fnthinkRemoteNeedsReceive =>
      'Please enable Receive first: the features on this page require the device to have fnthink receive enabled';

  @override
  String get fnthinkRemoteNeedsConsent =>
      'Not consented yet - read the note on the Receive page and agree';

  @override
  String get fnthinkRemoteNeedsSwitch =>
      'Remote execution is off by default - open it here';

  @override
  String get testerSampleAppName => 'WeChat';

  @override
  String get testerSampleTitle => 'Alex';

  @override
  String get testerSampleContent => 'Are you there?';

  @override
  String errorWithDetail(String e) {
    return 'Something went wrong: $e';
  }

  @override
  String webhookTestTimeout(int seconds) {
    return 'The native side did not return a test result within $seconds s';
  }

  @override
  String testerRuleHitSummary(String name, int priority) {
    return '$name (P$priority)';
  }

  @override
  String deviceStateThresholdSummary(int value) {
    return 'Threshold $value%';
  }

  @override
  String updateCheckCdnBlocked(int code) {
    return 'Update check blocked by the CDN (HTTP $code). Try again later, or download the latest build from GitHub Releases.';
  }

  @override
  String updateCheckHttpStatus(int code) {
    return 'Update check failed: the server returned HTTP $code';
  }

  @override
  String get inboxMarkAllRead => 'Mark all read';

  @override
  String get inboxMarkReadAction => 'Mark read';

  @override
  String inboxMarkAllConfirmMsg(int n) {
    return 'This will mark $n unread inbox messages as read.';
  }

  @override
  String inboxMarkReadDone(int n) {
    return 'Marked $n as read';
  }

  @override
  String get fnthinkAppLabel => 'App';

  @override
  String get remoteReasonSendAccepted =>
      'Accepted by the server (not yet delivered)';

  @override
  String get remoteReasonSendRejectedUnsigned =>
      'The server did not accept this device\'s signature (register or pair again)';

  @override
  String get remoteReasonSendRejectedCapability =>
      'Identity proven, but the other device rejected this step (the receipt does not say which check failed)';

  @override
  String get remoteReasonSendReplayed =>
      'This nonce was already used (resend with a new nonce)';

  @override
  String get remoteReasonSendNeedsCalibration =>
      'The local clock differs too much from the server (calibrate before retrying)';

  @override
  String get remoteReasonSendRateLimited =>
      'Rate-limited by the server (wait as instructed, then retry)';

  @override
  String get remoteReasonSendTransportError =>
      'Could not reach the server (network, proxy, or certificate); nothing was sent';

  @override
  String get remoteReasonSendSigningUnavailable =>
      'This device could not sign (Keystore refused or the private key is missing)';

  @override
  String get remoteReasonSendPreconditionFailed =>
      'This device is not ready (address, contract, or switches incomplete)';

  @override
  String get remoteReasonSendBadInput =>
      'This item cannot be sent (it contains the signature separator, or its type is not in the vocabulary)';

  @override
  String get remoteReasonSendUnparseable =>
      'The server replied, but the payload was unreadable (for example, accepted without a message id)';

  @override
  String get remoteReasonTsExpired =>
      'The signed timestamp is outside the server\'s tolerance (learn the server time, then sign again)';

  @override
  String get remoteReasonNonceReplayed =>
      'The nonce hit the server\'s dedupe window (sign again with a new nonce)';

  @override
  String get remoteReasonUnsignedOrUnknown =>
      'The signature was not accepted, or the server does not know this device';

  @override
  String get remoteReasonAcceptedWithoutId =>
      'The server said accepted but returned no message id (this item cannot be tracked)';

  @override
  String remoteReasonSigningFailed(String x) {
    return 'This device could not sign (underlying error: $x)';
  }

  @override
  String remoteReasonTransportFailed(String x) {
    return 'Could not reach the server (underlying error: $x); nothing was sent';
  }

  @override
  String remoteReasonRateLimitFamily(String x) {
    return 'Rate-limited by the server (suggested wait: $x s)';
  }

  @override
  String remoteReasonCapabilityFamily(String x) {
    return 'Identity proven, but the action is not allowed (server receipt: $x)';
  }

  @override
  String remoteReasonUnexpectedStatus(String x) {
    return 'The server returned a status code this build does not recognize ($x)';
  }

  @override
  String get remoteReasonBizFail =>
      'Business-level rejection by the channel (retrying cannot succeed; for example a WeCom errcode other than 0)';

  @override
  String get remoteReasonHttpFail =>
      'The channel returned an HTTP failure (retried on the spot; if it still fails it enters the replay queue)';

  @override
  String get remoteReasonNetworkFail =>
      'Could not reach the channel (retried on the spot; if it still fails it enters the replay queue)';

  @override
  String get remoteReasonRateLimitedNative =>
      'Channel rate limit (retried after the Retry-After delay)';

  @override
  String remoteReasonUnknownCode(String code) {
    return 'We have not written an explanation for this one yet (raw: $code)';
  }

  @override
  String get remoteReasonHelpTitle => 'About this error';

  @override
  String get remoteReasonHelpShort => 'Error explanations and common causes';

  @override
  String get remoteReasonHelpIntro =>
      'This explains only the current error code. A code not in the list is shown together with its raw text and a prompt to report it.';

  @override
  String remoteReasonMissSeen(int n) {
    return 'This page has $n reason(s) with no explanation yet (raw codes are shown on each row).';
  }

  @override
  String get whatsNewTitle => 'What\'s new in this update';

  @override
  String get whatsNewEntry => 'What\'s new';

  @override
  String get whatsNewEntryDesc => 'See what this update changed';

  @override
  String get whatsNewEntryEmpty =>
      'No update notes are recorded for this version (side-loaded installs, or upgrades not done through the in-app updater, have none).';

  @override
  String get remoteReasonStageSend => 'Sending';

  @override
  String get remoteReasonStageReceive => 'Local receive checks';

  @override
  String get remoteReasonStageDecision => 'Pairing and permission checks';

  @override
  String get remoteReasonStageAuth => 'Credential verification';

  @override
  String get remoteReasonStageExecute => 'Execution on the other device';

  @override
  String get remoteReasonStageReport => 'Result reporting';

  @override
  String get remoteReasonStageDelivery => 'Delivery and receipts';

  @override
  String get remoteReasonStageState => 'State machine and history';

  @override
  String get remoteReasonStageUnknown => 'Unknown stage';

  @override
  String get remoteReasonAdviceRemoteSettings =>
      'On this device, open Remote control > Remote execution settings and check the remote execution switch, local notification trigger, and allowed apps.';

  @override
  String get remoteReasonAdvicePairing =>
      'On Device pairing, check that this device is still listed, then verify the level and per-item grants on the other device; pair again if needed.';

  @override
  String get remoteReasonAdviceArgument =>
      'Return to the send page, reselect the action or fill in its argument as required, then send again.';

  @override
  String get remoteReasonAdviceCredential =>
      'On this device, open Remote control > Remote execution settings, check or regenerate the advanced key or TOTP secret, then send again with the new value.';

  @override
  String get remoteReasonAdviceCredentialMode =>
      'Use a credential method listed by the protocol; if the two app versions differ, update both before retrying.';

  @override
  String get remoteReasonAdviceVersion =>
      'The protocol version or action vocabulary differs between the two devices; update both apps and retry.';

  @override
  String get remoteReasonAdviceState =>
      'This record is already terminal or cannot move further; check it in Remote history and do not repeat the action.';

  @override
  String get remoteReasonAdviceRetry =>
      'Wait a moment and send again; if it still fails, check this device network and service address.';

  @override
  String get remoteReasonAdviceConnection =>
      'Check this device network and the service address under Fnthink push, confirm the server is reachable, then retry.';

  @override
  String get remoteReasonAdviceCalibration =>
      'Calibrate this device clock, or run Receive now once under Fnthink push, then retry.';

  @override
  String get remoteReasonAdviceSigning =>
      'Check this device identity and credentials under Fnthink push; after an identity reset or credential corruption, pair again.';

  @override
  String get remoteReasonAdviceReceipt =>
      'Check later receipts for this row in Remote history; while the state is unknown, do not resend repeatedly, check again later.';

  @override
  String get remoteReasonAdviceCancelled =>
      'This command was cancelled and needs no further action; send a new one if it is still needed.';

  @override
  String get remoteReasonAdviceExecution =>
      'On the other device, confirm the system permissions, feature switches, and foreground state this action depends on (location or camera can be blocked in the background), then resend.';

  @override
  String get remoteReasonAdviceLocalData =>
      'On the other device, confirm the matching feature/read switch is on and the required permission is granted (location, camera, call log, and contacts are under Remote control > Content readable remotely), then resend.';

  @override
  String get remoteReasonAdviceChannel =>
      'On the other device, confirm this channel exists and is enabled, verify the channel id, then resend.';

  @override
  String get remoteReasonAdviceConfirm =>
      'Confirm this command on the other device, then check the later receipts.';

  @override
  String get remoteReasonAdviceDelivery =>
      'Check later receipts for this row in Remote history; if result reporting failed, confirm permissions on the other device and run it again.';

  @override
  String get remoteReasonAdviceEndpoint =>
      'On this device, open Fnthink push > Inbound endpoints, check the webhook address and secret, confirm it is an endpoint accepted by this service, then resend.';

  @override
  String get remoteReasonAdvicePrecondition =>
      'Check that this device service address, inbound endpoints, and protocol resources are ready, then retry.';

  @override
  String get remoteReasonAdviceFeedback =>
      'Report the raw code to the developer; meanwhile you can check the other device state and network and retry once.';

  @override
  String get remoteReasonSendUnpaired =>
      'This device has no pairing record for that peer (pairing may have been revoked on either side)';

  @override
  String get remoteReasonSendRejectedOther =>
      'The other device rejected this step, and this device cannot see a more specific reason';

  @override
  String remoteReasonSendLevelInsufficient(String x) {
    return 'The level recorded locally for the other device is lower than the requested $x';
  }

  @override
  String remoteReasonSendItemNotGranted(String x) {
    return 'The other device did not grant this item, or pairing was revoked: $x';
  }

  @override
  String remoteReasonSendUnknownItem(String x) {
    return 'The action is not in this device protocol vocabulary: $x';
  }

  @override
  String get remoteReasonNotEndpointTarget =>
      'This webhook address is not an inbound endpoint accepted by this device service';

  @override
  String get remoteReasonContractUnavailable =>
      'The protocol contract could not be read, so this step cannot be verified';

  @override
  String remoteReasonEndpointHttp(String x) {
    return 'The inbound endpoint returned HTTP $x';
  }

  @override
  String get remoteReasonEndpointRejected =>
      'The inbound endpoint rejected this message (wrong secret or no permission)';

  @override
  String remoteReasonHelpStageLine(String stage) {
    return 'Stage: $stage';
  }

  @override
  String remoteReasonHelpCauseLine(String cause) {
    return 'Cause: $cause';
  }

  @override
  String remoteReasonHelpNextLine(String next) {
    return 'Next step: $next';
  }

  @override
  String remoteReasonHelpCodeLine(String code) {
    return 'Raw code: $code';
  }

  @override
  String get remoteSelfCheckTitle => 'Pre-send self-check';

  @override
  String get remoteSelfCheckShort =>
      'Checks the preconditions visible on this device; each issue says where to fix it, with a button where possible.';

  @override
  String get remoteSelfCheckRun => 'Run self-check';

  @override
  String get remoteSelfCheckRerun => 'Run again';

  @override
  String get remoteSelfCheckRunning => 'Checking...';

  @override
  String get remoteSelfCheckReceiveTitle => 'Local receive switch';

  @override
  String get remoteSelfCheckReceiveOn => 'The local receive switch is on.';

  @override
  String get remoteSelfCheckReceiveOff =>
      'The local receive switch is off: this send is still allowed, but later receipts from the other device will not arrive.';

  @override
  String get remoteSelfCheckConsentTitle => 'Relay consent';

  @override
  String get remoteSelfCheckConsentOn =>
      'Relay consent for routing notification content through the server is granted.';

  @override
  String get remoteSelfCheckConsentOff =>
      'Relay consent has not been granted; nothing can be sent until it is.';

  @override
  String get remoteSelfCheckRemoteSwitchTitle => 'Remote execution switch';

  @override
  String get remoteSelfCheckRemoteSwitchOn =>
      'The local remote execution switch is on.';

  @override
  String get remoteSelfCheckRemoteSwitchOff =>
      'The local remote execution switch is off: this device can still send commands, but others cannot direct this device.';

  @override
  String get remoteSelfCheckLocalTriggerTitle =>
      'Local notification trigger and app allowlist';

  @override
  String get remoteSelfCheckLocalTriggerOff =>
      'The local notification trigger is off: app notifications will not become command sources (this does not affect sending here).';

  @override
  String get remoteSelfCheckLocalTriggerEmpty =>
      'The local notification trigger is on, but the allowlist is empty, so no app can trigger it.';

  @override
  String remoteSelfCheckLocalTriggerOn(int count) {
    return 'The local notification trigger is configured ($count item(s) in the list).';
  }

  @override
  String get remoteSelfCheckPairingTitle => 'Pairing and level';

  @override
  String get remoteSelfCheckNoPeer =>
      'No target device is selected; choose one or pair a device under Device pairing first.';

  @override
  String get remoteSelfCheckPeerMissing =>
      'That device is not in this device pairing list; pairing may have been revoked on either side.';

  @override
  String get remoteSelfCheckLevelUnknown =>
      'The selected level is not in the protocol vocabulary; choose another level.';

  @override
  String remoteSelfCheckLevelTooHigh(String peerLevel, String level) {
    return 'The locally recorded level for the other device is $peerLevel, lower than the requested $level; confirm or raise the grant on that device.';
  }

  @override
  String remoteSelfCheckPairingOk(String peer, String level) {
    return 'Selected $peer; the requested level $level is within the locally recorded range.';
  }

  @override
  String get remoteSelfCheckItemTitle => 'Action selection';

  @override
  String remoteSelfCheckItemUnknown(String item) {
    return 'The action is not in this device protocol vocabulary: $item';
  }

  @override
  String get remoteSelfCheckCredentialTitle => 'Credential requirement';

  @override
  String get remoteSelfCheckCredentialNeededMissing =>
      'This level requires an advanced key or a two-step code; both fields are empty.';

  @override
  String get remoteSelfCheckCredentialNeededOk =>
      'This level requires a credential and one is filled in; the other device must also have the matching key or TOTP secret configured.';

  @override
  String get remoteSelfCheckCredentialOptionalEmpty =>
      'This level does not require a credential; if the other device has one configured, fill it in as that device requires.';

  @override
  String get remoteSelfCheckCredentialOptionalOk =>
      'A credential is filled in; this level does not require one.';

  @override
  String get remoteSelfCheckPresenceTitle => 'Peer online state';

  @override
  String get remoteSelfCheckPresenceOnline => 'The peer is online.';

  @override
  String get remoteSelfCheckPresenceOffline => 'The peer is offline.';

  @override
  String get remoteSelfCheckPresenceUnknown =>
      'The peer does not share its online state.';

  @override
  String get remoteSelfCheckPresenceUnread =>
      'The peer online state could not be read this time.';

  @override
  String get remoteSelfCheckStillSendable =>
      'You can still send; undelivered parts wait in the server queue or for receipt confirmation.';

  @override
  String get remoteSelfCheckTargetPermTitle =>
      'Permissions required on the target device';

  @override
  String get remoteSelfCheckTargetPermUnknown =>
      'The protocol exposes no remote permission readout: confirm on the other device the system permissions, feature switches, and credential requirements this action depends on.';

  @override
  String get remoteSelfCheckFixReceive => 'Open receive settings';

  @override
  String get remoteSelfCheckFixConsent => 'Open consent';

  @override
  String get remoteSelfCheckFixRemote => 'Open remote control settings';

  @override
  String get remoteSelfCheckFixLocalTrigger =>
      'Open notification trigger settings';

  @override
  String get remoteSelfCheckFixWhitelist => 'Configure allowlist';

  @override
  String get remoteSelfCheckFixPeers => 'Open device pairing';

  @override
  String get remoteSelfCheckFixPeerDetail => 'View peer details';

  @override
  String get fnthinkGrantLevelL1Title => 'L1 · Messages & basic status';

  @override
  String get fnthinkGrantLevelL1Desc =>
      'Included with pairing: plain-text notices plus read-only queries for battery, temperature, signal, network, device info, storage and memory; no actions or setting changes.';

  @override
  String fnthinkGrantLevelL1Items(String items) {
    return 'Includes: $items';
  }

  @override
  String get fnthinkGrantLevelL2Title => 'L2 · App actions';

  @override
  String get fnthinkGrantLevelL2Desc =>
      'Enable each action individually; only checked and saved items are allowed.';

  @override
  String get fnthinkGrantLevelL3Title => 'L3 · System settings';

  @override
  String get fnthinkGrantLevelL3Desc =>
      'Off by default and enabled per item; each run needs local confirmation and a credential.';

  @override
  String get fnthinkReportTitleDeviceState => 'Device info';

  @override
  String get fnthinkReportTitleBattery => 'Battery report';

  @override
  String get fnthinkReportTitleTemperature => 'Temperature report';

  @override
  String get fnthinkReportTitleSignal => 'Signal report';

  @override
  String get fnthinkReportTitleNetwork => 'Network report';

  @override
  String get fnthinkReportTitleStorage => 'Storage & memory report';

  @override
  String get fnthinkReportSignalCellular => 'Cellular signal';

  @override
  String get fnthinkReportSignalWifi => 'Wi-Fi signal';

  @override
  String fnthinkReportSignalValue(int dbm, int level) {
    return '$dbm dBm ($level bars)';
  }

  @override
  String get fnthinkReportNetworkValidated => 'Internet validation';

  @override
  String get fnthinkReportNetworkYes => 'Passed';

  @override
  String get fnthinkReportNetworkNo => 'Not passed';

  @override
  String get fnthinkReportNetworkMetered => 'Metered network';

  @override
  String get fnthinkReportNetworkMeteredYes => 'Yes';

  @override
  String get fnthinkReportNetworkMeteredNo => 'No';

  @override
  String get fnthinkReportNetworkDown => 'Downlink bandwidth';

  @override
  String get fnthinkReportNetworkUp => 'Uplink bandwidth';

  @override
  String fnthinkReportKbps(int kbps) {
    return '$kbps kbps';
  }

  @override
  String get fnthinkReportTitleNotifications => 'Notification report';

  @override
  String get fnthinkReportTitleSms => 'SMS search report';

  @override
  String get fnthinkReportTitleCalls => 'Call log report';

  @override
  String get fnthinkReportTitleContacts => 'Contacts search report';

  @override
  String get fnthinkReportTitleLocation => 'Current location';

  @override
  String get fnthinkReportTitleCamera => 'Photo';

  @override
  String fnthinkReportLine(String label, String value) {
    return '$label: $value';
  }

  @override
  String get fnthinkReportLocationLat => 'Latitude';

  @override
  String get fnthinkReportLocationLon => 'Longitude';

  @override
  String get fnthinkReportLocationAltitude => 'Altitude';

  @override
  String fnthinkReportLocationAltitudeValue(String value) {
    return '$value m';
  }

  @override
  String get fnthinkReportLocationAccuracy => 'Accuracy';

  @override
  String fnthinkReportLocationAccuracyValue(String value) {
    return '±$value m';
  }

  @override
  String get fnthinkReportLocationAddress => 'Address';

  @override
  String get fnthinkReportLocationProvider => 'Location source';

  @override
  String get fnthinkReportLocationProviderNetwork => 'Network';

  @override
  String get fnthinkReportLocationProviderPassive => 'Passive';

  @override
  String get fnthinkReportLocationProviderFused => 'Fused';

  @override
  String get fnthinkReportLocationTime => 'Fix time';

  @override
  String get fnthinkReportLocationLive => 'Fix type';

  @override
  String get fnthinkReportLocationLiveCurrent => 'Live fix on request';

  @override
  String get fnthinkReportLocationLiveLastKnown =>
      'Last known location (live fix unavailable)';

  @override
  String get fnthinkReportLocationUnavailableValue => 'Not available';

  @override
  String get moduleGuideLabel => 'Quick guide';

  @override
  String get moduleGuideWhat => 'What it does';

  @override
  String get moduleGuideSteps => 'Key steps';

  @override
  String get moduleGuideNote => 'Notes & next step';

  @override
  String get moduleGuideOpen => 'View guide';

  @override
  String get moduleGuideDismiss => 'Got it';

  @override
  String get moduleGuideNoMore => 'Don\'t show again';

  @override
  String get moduleGuideButtonTooltip => 'Open this page\'s guide';

  @override
  String get moduleGuideRulesWhat =>
      'Rule constraints decide which notifications are forwarded and what action runs when conditions match.';

  @override
  String get moduleGuideChannelsTitle => 'Channels & Status Guide';

  @override
  String get moduleGuideChannelsSteps =>
      '1. Add and enable webhook, self-hosted app, email or Fnthink channels under More > Channels or Notification Engine.\n2. On Channel Status, tap Primary/Backup Settings to set each channel as primary, backup or excluded.\n3. Pull to refresh health probes, or run End-to-End Check to send a real test on each channel; a successful manual check resets that channel\'s consecutive failure count.';

  @override
  String get moduleGuideHomeTitle => 'Home Guide';

  @override
  String get moduleGuideHomeWhat =>
      'This page shows listening and pushing status: the large circle starts or stops service, with active channels and status summaries below.';

  @override
  String get moduleGuideHomeSteps =>
      '1. Confirm notification access, then tap the large circle to start listening and pushing.\n2. Check Active Channels for enabled channels and health.\n3. Tap the channel card to open Channel Status for probe results and primary/backup settings.';

  @override
  String get moduleGuideHomeNote =>
      'Stopping listening keeps your settings. If nothing is forwarded, check Channel Status, permissions and keep-alive, then run End-to-End Check on the Channel Status page.';

  @override
  String get moduleGuideHistoryTitle => 'Notification History Guide';

  @override
  String get moduleGuideHistoryWhat =>
      'Browse records by received, sent or all directions, with search, filters and batch actions.';

  @override
  String get moduleGuideHistorySteps =>
      '1. Enter keywords in the search box, or use the filter button in the top-right to filter by time and app.\n2. Swipe sideways or tap the direction chips to switch between Received, Sent and All.\n3. Open a record for details and delivery results; long-press or enter multi-select to retry, mark or delete in batches.';

  @override
  String get moduleGuideHistoryNote =>
      'Deleting or clearing history does not change channel settings; retry resends only saved records.';

  @override
  String get moduleGuideAppFilterTitle => 'App Filter Guide';

  @override
  String get moduleGuideAppFilterWhat =>
      'Choose which apps participate in forwarding: allow only selected apps, or block selected apps.';

  @override
  String get moduleGuideAppFilterSteps =>
      '1. Choose Allow selected apps or Block selected apps at the top.\n2. Search apps, or use quick groups, Select All and Invert to build the list.\n3. Tap Done in the top-right to save and return; tap refresh to reload apps after installing or removing them.';

  @override
  String get moduleGuideAppFilterNote =>
      'In allow mode, unselected apps are skipped; system apps are hidden by default and can be shown before selecting.';

  @override
  String get moduleGuideKeywordsTitle => 'Keyword Filter Guide';

  @override
  String get moduleGuideKeywordsWhat =>
      'Manage keyword allowlists and blocklists to keep or exclude notification text.';

  @override
  String get moduleGuideKeywordsSteps =>
      '1. Open the Allowlist or Blocklist tab and enter keywords; multiple entries are supported.\n2. Tap Add and review the list; remove unwanted entries.\n3. Tap Save in the top-right to apply and return.';

  @override
  String get moduleGuideKeywordsNote =>
      'Keywords only match text and do not replace app filters or rule constraints; new settings apply to notifications arriving after saving.';

  @override
  String get moduleGuidePermissionsTitle => 'Permissions & Keep-alive Guide';

  @override
  String get moduleGuidePermissionsWhat =>
      'Check and grant notification access, notification display, battery optimization exemption and vendor background keep-alive permissions here.';

  @override
  String get moduleGuidePermissionsSteps =>
      '1. First fix any disabled item under Essential Permissions and follow the prompt to system settings.\n2. Review the keep-alive guide for your device model and enable auto-start, background running and battery allowlist options.\n3. Pull down to refresh and confirm each item shows Enabled.';

  @override
  String get moduleGuidePermissionsNote =>
      'If the system revokes a permission, listening may stop; recheck after system upgrades or device restarts.';

  @override
  String get moduleGuideEngineHubTitle => 'Notification Engine Guide';

  @override
  String get moduleGuideEngineHubWhat =>
      'This hub gathers device-state alerts and Fnthink push: battery, temperature, device state and Fnthink pages.';

  @override
  String get moduleGuideEngineHubSteps =>
      '1. Set reminder switches and threshold rules in the Battery, Temperature and Device State cards.\n2. Open Receive Settings, Device Pairing, Channels, Remote Control and Endpoints under the Fnthink group.\n3. Use the constraint switch at the top to decide whether device alerts respect keyword filters.';

  @override
  String get moduleGuideEngineHubNote =>
      'The preview button on Temperature and Device State only test-runs rules without sending alerts; enable the reminder switch for real alerts.';

  @override
  String get moduleGuideFnthinkPairTitle =>
      'Fnthink Pairing & Peer Details Guide';

  @override
  String get moduleGuideFnthinkPairWhat =>
      'Manage paired devices, pending pairing requests and this device\'s identity; open a peer to review and adjust its permission level.';

  @override
  String get moduleGuideFnthinkPairSteps =>
      '1. View the address code and QR code in the local identity card and share it with the peer to start pairing.\n2. Approve or reject incoming requests in the pending section; track outgoing requests in the list.\n3. Open a paired device to adjust permissions by L1 / L2 / L3 level and save.';

  @override
  String get moduleGuideFnthinkPairNote =>
      'Pairing grants a default level only; before raising a level or running remote actions, confirm the peer identity and required level.';

  @override
  String get moduleGuideReceiveSettingsTitle => 'Receive Settings Guide';

  @override
  String get moduleGuideReceiveSettingsWhat =>
      'Control whether this device receives Fnthink pushes, and review polling status, relay consent and bypass wake settings.';

  @override
  String get moduleGuideReceiveSettingsSteps =>
      '1. Turn on Receive Push; complete the relay consent gate first if this is your first use.\n2. Review the polling loop and diagnostics lines to confirm the latest fetch or poll is healthy.\n3. For lock-screen delivery, check background permissions and configure the bypass wake app and keywords.';

  @override
  String get moduleGuideReceiveSettingsNote =>
      'Turning off Receive Push stops Fnthink delivery on this device; existing remote-control settings remain, but the remote path cannot connect.';

  @override
  String get moduleGuideRemoteControlTitle => 'Remote Control Guide';

  @override
  String get moduleGuideRemoteControlWhat =>
      'Manage remote execution credentials and windows, send notices or commands to peers, and review history.';

  @override
  String get moduleGuideRemoteControlSteps =>
      '1. Make sure receive is on and the remote prerequisites pass, then open Remote Execution Settings to enable the switch, adjust delay windows and generate or reset the advanced key and TOTP.\n2. Tap Send to pick a target and Notice or Command tier, fill in title and body and submit; Command requires the pre-send self-check.\n3. Open History and filter Incoming, Outgoing or All to review receipts, failure reasons and cancellable states.';

  @override
  String get moduleGuideRemoteControlNote =>
      'Remote execution is off by default and upgrades never enable it; credentials are shown once and cannot be viewed again after leaving, so regenerate if lost.';

  @override
  String get moduleGuideEndpointTitle => 'Endpoint Guide';

  @override
  String get moduleGuideEndpointWhat =>
      'Create and manage endpoints that let external services push content to this device; the secret is shown only once after creation or rotation.';

  @override
  String get moduleGuideEndpointSteps =>
      '1. Tap Create Endpoint to generate an entry, then copy the push URL and secret immediately and store them safely.\n2. Tap Read My Endpoints to see which endpoints are still active and when each was last used; close unused ones promptly.\n3. If a secret may be exposed, rotate it, copy the new secret and note the grace-period deadline for the old one.';

  @override
  String get moduleGuideEndpointNote =>
      'Endpoint secrets are never stored on this device or in backups; if lost, create a new endpoint or rotate it.';

  @override
  String get moduleGuideShortcutsTitle => 'Shortcuts Guide';

  @override
  String get moduleGuideShortcutsWhat =>
      'Register app screens or links that remote commands may open; only entries registered here are available.';

  @override
  String get moduleGuideShortcutsSteps =>
      '1. Tap Add Shortcut, enter a name and choose or paste the target screen or link.\n2. After saving, review the list; broken rows are marked in red with a reason to fix or delete.\n3. When a remote peer asks to open something, only valid entries here can be chosen.';

  @override
  String get moduleGuideShortcutsNote =>
      'New or edited shortcuts affect only future remote-open commands and do not rewrite existing history.';

  @override
  String get moduleGuideReadCapsTitle => 'Read Access Guide';

  @override
  String get moduleGuideReadCapsWhat =>
      'Decide item by item which local data a remote peer may read: SMS, calls, contacts, location, camera and more are all off by default.';

  @override
  String get moduleGuideReadCapsSteps =>
      '1. Review each capability\'s description, required system permission and retention policy.\n2. Turn on only the items you truly need and grant the matching permission in the system prompt.\n3. Recheck periodically and turn off anything no longer needed.';

  @override
  String get moduleGuideReadCapsNote =>
      'If the system permission is not granted or the switch is off, remote reads fail with a reason; enabling a switch does not grant the system permission by itself.';

  @override
  String get moduleGuideBackupTitle => 'Backup & Restore Guide';

  @override
  String get moduleGuideBackupWhat =>
      'Create encrypted backups of local settings and data, or restore from a backup file; useful for device migration and periodic archives.';

  @override
  String get moduleGuideBackupSteps =>
      '1. Tap Create Backup, set a password meeting the minimum length and choose where to save the file.\n2. To restore, tap Choose Backup File, enter the same password and pick how to resolve conflicts.\n3. After restoring, follow the page prompt to recheck channel connectivity and permissions before continuing.';

  @override
  String get moduleGuideBackupNote =>
      'The backup password cannot be recovered; Overwrite All replaces current data while Fill Gaps leaves existing settings untouched.';

  @override
  String get moduleGuideStatsTitle => 'Push Statistics Guide';

  @override
  String get moduleGuideStatsWhat =>
      'Review today and total pushes, daily trends, delivery health and per-app rankings.';

  @override
  String get moduleGuideStatsSteps =>
      '1. Check today and total counts plus failure counts in the summary cards.\n2. Scroll down for daily trends, delivery health and top failure reasons.\n3. Tap refresh in the top-right to recalculate; use Channel Status to investigate persistent failures.';

  @override
  String get moduleGuideStatsNote =>
      'Statistics come from local delivery records, so clearing history reduces the numbers; when no data exists an empty state is shown instead of guessing zeros.';

  @override
  String get moduleGuideTemperatureTitle => 'Temperature Alerts Guide';

  @override
  String get moduleGuideTemperatureWhat =>
      'Monitors battery temperature and fires local alert notifications based on battery, device or screen temperature rules.';

  @override
  String get moduleGuideTemperatureSteps =>
      '1. Turn on the master switch under Reminder Settings.\n2. Tap + in the top-right to add a threshold rule, choose the temperature type and direction and save.\n3. After adjusting rules, use the preview button to test-run them, then pull down to refresh the current reading.';

  @override
  String get moduleGuideTemperatureNote =>
      'The top reading shows battery temperature only; preview validates rules without sending notifications, and real alerts require both the master switch and a rule.';

  @override
  String get moduleGuideBatteryTitle => 'Battery Alerts Guide';

  @override
  String get moduleGuideBatteryWhat =>
      'Check current battery level and charging state, and set rules for high, low or specific battery states.';

  @override
  String get moduleGuideBatterySteps =>
      '1. Turn on the master switch under Reminder Settings.\n2. Tap + in the top-right, choose the trigger condition and threshold and name the rule.\n3. Save and review the rule list; edit, duplicate or delete rules as needed.';

  @override
  String get moduleGuideBatteryNote =>
      'Battery alerts are generated locally and ignore app and keyword filters by default; turn on Device alerts respect constraints on the Notification Engine page to apply keyword filters.';

  @override
  String get moduleGuideDeviceStateTitle => 'Device State Guide';

  @override
  String get moduleGuideDeviceStateWhat =>
      'Monitors screen brightness and network connectivity changes, alerting when thresholds are crossed or connection changes.';

  @override
  String get moduleGuideDeviceStateSteps =>
      '1. Turn on the master switch and confirm the top reading and network state are readable.\n2. Tap + to add a brightness or network rule, set the threshold or direction and save.\n3. Pull down to refresh; tap a rule to edit, swipe or long-press to delete.';

  @override
  String get moduleGuideDeviceStateNote =>
      'An event counts only when a threshold is crossed, not while remaining below it; the same category is muted for 30 minutes after firing.';

  @override
  String get moduleGuideNotificationForwardingTitle =>
      'Notification Forwarding Guide';

  @override
  String get moduleGuideNotificationForwardingWhat =>
      'Control whether notifications are forwarded while the screen is unlocked, call/SMS forwarding, and SMS monitoring.';

  @override
  String get moduleGuideNotificationForwardingSteps =>
      '1. With Skip While Unlocked on, regular notifications are forwarded only on the lock screen; locked with screen on still counts as locked.\n2. Turn on Call & SMS Forwarding as needed and choose the SIM filter scope.\n3. Enable SMS monitoring to forward SMS and grant the required permissions when prompted.';

  @override
  String get moduleGuideNotificationForwardingNote =>
      'Calls and SMS use a separate path and ignore the unlocked-screen switch; dual-SIM users can restrict sources with the SIM filter.';

  @override
  String get moduleGuideBypassWakeTitle => 'Bypass Wake Guide';

  @override
  String get moduleGuideBypassWakeWhat =>
      'Use notifications from a chosen app as a doorbell: a matching notification wakes Fnthink to fetch real messages from the server; the doorbell notification is not forwarded or logged and is dismissed silently when matched.';

  @override
  String get moduleGuideBypassWakeSteps =>
      '1. Turn on Bypass wake and make sure the Receive master switch is on.\n2. Pick an app whose notifications arrive reliably, preferably a dedicated group bot, mailbox or push tool.\n3. Enter a fixed keyword if needed, send a test message to the doorbell app and check the last doorbell wake record.\n4. If the keyword never matches, leave it empty to match by package name or switch to email or a group bot.';

  @override
  String get moduleGuideBypassWakeNote =>
      'Only package name and keyword are compared; notification text is not stored. Use a dedicated bot or mailbox, and avoid personal chats, system SMS or Phone as the doorbell app.';

  @override
  String get accountTitle => 'Account & devices';

  @override
  String get accountSiteTitle => 'Account site';

  @override
  String get accountSiteCn => 'China site';

  @override
  String get accountSiteGlobal => 'Global site';

  @override
  String get accountSiteCustom => 'Custom site';

  @override
  String get accountSiteCustomCompact => 'Custom';

  @override
  String get accountSiteHint =>
      'Accounts and bindings are separate per site. Push, pairing and remote control keep working without signing in.';

  @override
  String get accountCustomSiteManage => 'Custom site settings';

  @override
  String get accountCustomSiteTitle => 'Custom site';

  @override
  String get accountCustomSiteDesc =>
      'Connect another deployment of the same NoticeTransmit account server. Once enabled, it appears first as a separate site; accounts, bindings and sessions are isolated from all other sites.';

  @override
  String get accountCustomSiteUrlLabel => 'Site address';

  @override
  String get accountCustomSiteUrlHint =>
      'e.g. account.example.com or https://account.example.com';

  @override
  String get accountCustomSiteUrlNote =>
      'HTTPS only; enter the site domain without a path or query. Changing the address or disabling the site clears its sign-in session and local binding.';

  @override
  String get accountCustomSiteEnable => 'Save and enable';

  @override
  String get accountCustomSiteUpdate => 'Save changes';

  @override
  String get accountCustomSiteDisable => 'Disable custom site';

  @override
  String get accountCustomSiteDisableConfirmTitle => 'Disable custom site?';

  @override
  String get accountCustomSiteDisableConfirmBody =>
      'Disabling signs out this site and clears its local binding while keeping the saved address. China and Global sites are unaffected.';

  @override
  String get accountCustomSiteErrorInvalid =>
      'Enter a valid HTTPS site address such as account.example.com (no path, query or credentials)';

  @override
  String get accountNotLoggedIn => 'Not signed in';

  @override
  String accountLoggedInAs(String username) {
    return 'Signed in as $username';
  }

  @override
  String get accountLoginTitle => 'Sign in';

  @override
  String get accountIdentifierLabel => 'Username or email';

  @override
  String get accountPasswordLabel => 'Password';

  @override
  String get accountLoginButton => 'Sign in';

  @override
  String get accountLoggingIn => 'Signing in…';

  @override
  String get accountForgotPassword => 'Forgot password';

  @override
  String get accountNoAccountHint =>
      'No account yet? Register on this site’s website and verify your email, then sign in here.';

  @override
  String get accountCaptchaTitle => 'Human verification';

  @override
  String get accountCaptchaRequired =>
      'After failed attempts, complete human verification before signing in again.';

  @override
  String get accountCaptchaButton => 'Verify now';

  @override
  String get accountCaptchaDone => 'Verification complete. You can continue.';

  @override
  String get accountCaptchaFailed =>
      'Verification was not completed. Try again.';

  @override
  String get accountTwoFactorTitle => 'Two-factor verification';

  @override
  String get accountTwoFactorHint =>
      'Enter the 6-digit code from your authenticator app, or a recovery code.';

  @override
  String get accountTwoFactorLabel => 'Code or recovery code';

  @override
  String get accountTwoFactorButton => 'Verify and sign in';

  @override
  String get accountResendVerification => 'Resend verification email';

  @override
  String get accountVerificationSent =>
      'If a pending account exists for that email, the verification email was resent.';

  @override
  String get accountForgotHint =>
      'Enter your registered email and we will send a reset link. Open the link on the website to finish.';

  @override
  String get accountEmailLabel => 'Email';

  @override
  String get accountSendReset => 'Send reset email';

  @override
  String get accountResetSent =>
      'If that email is registered, a reset email has been sent.';

  @override
  String get accountBackToLogin => 'Back to sign in';

  @override
  String get accountMeTitle => 'My account';

  @override
  String accountEmail(String email) {
    return 'Email: $email';
  }

  @override
  String get accountTotpOn => 'Two-factor: on';

  @override
  String get accountTotpOff => 'Two-factor: off';

  @override
  String get accountRefresh => 'Refresh';

  @override
  String get accountLogout => 'Sign out';

  @override
  String get accountLogoutConfirmTitle => 'Sign out?';

  @override
  String get accountLogoutConfirmBody =>
      'Signing out clears the saved account session on this device. The server binding stays and is restored on your next sign-in. Push, pairing and grants are unchanged.';

  @override
  String get accountBindingTitle => 'This device';

  @override
  String get accountBindingDesc =>
      'After binding, view this device status snapshot in the website dashboard. Device identity, pairing and push grants stay unchanged.';

  @override
  String accountLocalAddressCode(String code) {
    return 'Device address code: $code';
  }

  @override
  String get accountLocalAddressNone =>
      'Device address code not generated yet (created when you tap Fill local address code or bind)';

  @override
  String get accountBindAddressLabel => '18-character device address code';

  @override
  String get accountBindScan => 'Scan QR';

  @override
  String get accountBindFillLocal => 'Fill local address code';

  @override
  String get accountBindAliasLabel => 'Alias (optional)';

  @override
  String get accountBindStatusVisible =>
      'Share device status with this account';

  @override
  String get accountBindStatusVisibleDesc =>
      'Reports battery, network, storage and other snapshots on a schedule. Turn off to stop reporting.';

  @override
  String get accountBindButton => 'Bind this device';

  @override
  String get accountRebindButton => 'Update binding';

  @override
  String get accountBindingBusy => 'Working…';

  @override
  String accountBoundTo(String username, String site) {
    return 'Bound to $username ($site)';
  }

  @override
  String accountBoundAlias(String alias) {
    return 'Alias: $alias';
  }

  @override
  String get accountUnbind => 'Unbind';

  @override
  String get accountUnbindConfirmTitle => 'Unbind?';

  @override
  String get accountUnbindConfirmBody =>
      'The dashboard will stop showing this device. Device identity, pairing and push grants are unchanged.';

  @override
  String accountStatusLastReport(String time) {
    return 'Last reported: $time';
  }

  @override
  String get accountStatusNotReported => 'No status reported yet';

  @override
  String get accountStatusHiddenHint =>
      'Status sharing is off; snapshots are not reported.';

  @override
  String accountStatusError(String error) {
    return 'Last report failed: $error';
  }

  @override
  String get accountBindingHintNeedRegister =>
      'Binding signs with this device’s Ed25519 key. The device must already be registered with the Fnthink push service.';

  @override
  String get accountBindMismatchHint =>
      'Only this device can be bound; the code must match this device’s own address code.';

  @override
  String get accountBindSuccess => 'Device bound; status sync started';

  @override
  String get accountUnbindSuccess => 'Device unbound';

  @override
  String get accountScanTitle => 'Scan device address code';

  @override
  String get accountScanHint =>
      'Place this device’s address code QR in the frame';

  @override
  String get accountScanRejected =>
      'Not a valid 18-character device address code. Try again.';

  @override
  String get accountScanUnavailable =>
      'Camera unavailable. Go back and enter the 18-character code manually.';

  @override
  String get accountErrorNetwork =>
      'Network unavailable or timed out. Try again later.';

  @override
  String get accountErrorInvalidCredentials =>
      'Incorrect username, email or password';

  @override
  String get accountErrorCaptchaFailed =>
      'Verification invalid or expired; verify again';

  @override
  String get accountErrorCaptchaUnavailable =>
      'Human verification is unavailable on this site. Try again later.';

  @override
  String get accountErrorTooManyAttempts =>
      'Too many attempts. Try again later.';

  @override
  String get accountErrorEmailNotVerified =>
      'Email not verified; check your inbox';

  @override
  String get accountErrorInvalid2fa => 'Invalid code or recovery code';

  @override
  String get accountErrorChallengeExpired =>
      'Verification expired; sign in again';

  @override
  String get accountErrorMailNotConfigured =>
      'Email is not configured on this site';

  @override
  String get accountErrorInvalidEmail => 'Invalid email address';

  @override
  String get accountErrorInvalidAddress => 'Invalid device address code';

  @override
  String get accountErrorLocalMismatch =>
      'Only this device can be bound (the code does not match this device)';

  @override
  String get accountErrorInvalidAlias =>
      'Alias is too long or contains invalid characters';

  @override
  String get accountErrorSigning =>
      'Signing is unavailable; check this device’s identity';

  @override
  String get accountErrorBoundElsewhere =>
      'This device is already bound to another account';

  @override
  String get accountErrorNotBound => 'The device is not bound';

  @override
  String get accountErrorInvalidSignature =>
      'Signature verification failed; make sure this device is registered with the Fnthink push service';

  @override
  String get accountErrorNonceReused => 'Duplicate request. Try again.';

  @override
  String get accountErrorUnauthorized => 'Session expired; sign in again';

  @override
  String get accountErrorEncryption =>
      'This site is missing an encryption key; two-factor verification is unavailable';

  @override
  String get accountBindSameAccountL1 => 'Same-account quick L1';

  @override
  String get accountBindSameAccountL1Desc =>
      'Only allows same-account quick L1 read-only status requests from the website to this device when the sender is already authorized in Fnthink pairing (L2/L3 never allowed); it never bypasses pairing.';

  @override
  String get accountBindArchiveEnabled => 'Read-only web inbox';

  @override
  String get accountBindArchiveEnabledDesc =>
      'When enabled, notifications are signed and encrypted to this site’s account database for read-only viewing in the personal center after email code or TOTP verification. The server holds the decryption subkey (not end-to-end encrypted); retained 7 days and up to 200 records per account by default, configurable per instance.';

  @override
  String get accountArchiveQueueIdle =>
      'Web archive is on; new notifications sync automatically after being saved.';

  @override
  String accountArchiveQueuePending(int count) {
    return '$count archived items waiting to upload.';
  }

  @override
  String accountArchiveQueuePendingError(int count, String code) {
    return '$count archived items waiting to retry ($code).';
  }

  @override
  String get accountTrustedSwitchTitle => 'Mark as a trusted device';

  @override
  String get accountTrustedSwitchDesc =>
      'Once trusted, this device can approve or reject sensitive dashboard actions (password change, email change, disabling TOTP, data export, account deletion) and new trusted-device requests.';

  @override
  String get accountTrustedHint => 'Only mark a device you own and control.';

  @override
  String get accountTrustedEnable => 'Make trusted';

  @override
  String get accountTrustedDisable => 'Remove trust';

  @override
  String get accountTrustedConfirmTitle => 'Mark as trusted device?';

  @override
  String get accountTrustedConfirmBody =>
      'The first trusted device must be enabled on the website dashboard with your password (and TOTP). If another trusted device already exists, this request is sent to that phone for approval first. Trusted devices can approve password, email, TOTP, export and account deletion actions from the dashboard.';

  @override
  String get accountTrustedDisableConfirmTitle => 'Remove trusted device?';

  @override
  String get accountTrustedDisableConfirmBody =>
      'This device will stop receiving and approving sensitive dashboard actions. The last trusted device must be removed on the website dashboard with password verification.';

  @override
  String get accountTrustedEnabledInfo => 'This device is now trusted';

  @override
  String get accountTrustedDisabledInfo => 'Trusted status removed';

  @override
  String get accountTrustApprovalPending =>
      'An approval request was sent to another trusted device on your account. Approve it in that phone\'s trusted-device pending list, then tap \"Finish trust setup\" below.';

  @override
  String get accountTrustRetryButton => 'Finish trust setup';

  @override
  String get accountErrorTrustGrantNeedsPassword =>
      'The first trusted device must be enabled on the website dashboard with your account password (and TOTP); it cannot be self-enabled by this device\'s signature.';

  @override
  String get accountErrorTrustRevokeNeedsPassword =>
      'This is the last trusted device; removing it turns off device confirmation for sensitive website actions. Remove it on the website dashboard after verifying your password (and TOTP).';

  @override
  String get accountConfirmRefresh => 'Refresh pending confirmations';

  @override
  String get accountConfirmEmpty =>
      'No sensitive actions are waiting for confirmation.';

  @override
  String get accountConfirmApproveTitle => 'Approve this action?';

  @override
  String get accountConfirmRejectTitle => 'Reject this action?';

  @override
  String get accountConfirmApprove => 'Approve';

  @override
  String get accountConfirmReject => 'Reject';

  @override
  String get accountConfirmApprovedInfo =>
      'Approved; the dashboard action can proceed';

  @override
  String get accountConfirmRejectedInfo => 'Action rejected';

  @override
  String get accountErrorRelayConsent =>
      'Fnthink relay has not been consented on this device; cannot send';

  @override
  String get accountErrorTrustedRequired =>
      'Only a trusted device can handle this confirmation';

  @override
  String get accountErrorConfirmNotPending =>
      'This confirmation was already handled or has expired';

  @override
  String get accountErrorTargetNotAuthorized =>
      'Target has not authorized the sender in Fnthink pairing (quick L1 also needs quick L1 enabled on target)';

  @override
  String accountErrorGeneric(String code) {
    return 'Operation failed ($code)';
  }

  @override
  String get privacyAccountTitle => 'Optional Account System (Off by Default)';

  @override
  String get privacyAccountContent =>
      'The optional account system is off by default; not registering does not affect notification forwarding, Fnthink Push or remote control. Devices still use the device address code and Ed25519 device identity as the primary key between them; the account is only a control plane, and an account web session cannot replace a device signature for Fnthink data-plane APIs.\n\nEach site / deployment instance keeps its own account database, keys, sessions and device bindings; data is not shared or interoperable across instances. Official instances are operated by the project; a self-hosted or third-party instance is operated by its deployer, who controls its account database, email and operations logs. Only use instances you trust.\n\n1. Account Data Submitted When You Register / Sign In\n   - Username, email address and password; the password is stored only as a scrypt hash, never in plaintext\n   - Hashes and validity of one-time email tokens for address verification, password reset and email change (30 minutes)\n   - Optional two-step verification (TOTP) secret (encrypted with AES-256-GCM using a subkey derived from the server\'s ENCRYPTION_KEY) and scrypt hashes of one-time recovery codes\n   - Optional avatar (an optional feature): by default a locally generated initial-letter avatar is used and no data is uploaded; only when you actively choose an image to change your avatar is the image first compressed locally on the device or in the current browser (at most 256×256 and 64 KB), then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64 KB, with EXIF and trailing data stripped) before storing it statically in the server-side account database of the currently selected site (not end-to-end encrypted) for display across devices under your account on that site; different sites do not share avatars; when you change the avatar, reset to the default avatar, sign out (local cache is cleared) or delete the account, the server-side image and local cache are deleted according to the respective rules, and data exports include the avatar\n   - Login session: the cookie is named fn_account_sid (HttpOnly, SameSite=Lax, Path=/, Secure when served through an HTTPS reverse proxy, valid for 7 days without sliding renewal); the server stores only the token hash, expiry and revocation time, last-seen time, IP address and User-Agent. This cookie is used only to keep you signed in and for security checks, never for advertising or cross-site tracking\n   - Login risk-control data (failure counts and lock state) and security audit records (event, time, IP address, User-Agent and necessary summaries, with no plaintext password, session token, TOTP secret or recovery code); security audit logs are kept for at most 90 days\n   - Optional human verification, provided by the site\'s configured Cap (self-hosted on the site), Cloudflare Turnstile or hCaptcha, to stop abuse and replay; third-party widgets may process IP address, browser environment and interaction data\n   - Transactional emails (verification, resend verification, password reset, email-change confirmation and old-address notice, sign-in alerts, archive unlock codes and deletion notices) are sent through the SMTP service configured for that instance, so your email address and the message content are delivered via that SMTP provider\n\n2. Device Binding and Status Snapshots (after you bind a device and enable sharing)\n   - Binding record: device address code, alias, role, whether status is shared with the account, whether the read-only web inbox is enabled, binding time and source; a device can be bound to only one account at a time\n   - Device status snapshots (reported on a schedule only while \"Share device status with this account\" is on): battery level and charging state, battery temperature, signal, network state, device info, storage and memory; turning the switch off stops new snapshots, and unbinding or deleting the account removes them\n\n3. Read-Only Web Inbox Archive (only when explicitly enabled on the device)\n   - Only after a bound device turns on \"Read-only web inbox\" does the app encrypt and upload notification title, body, app, package name and time to the chosen site\'s account database\n   - Archive payloads are encrypted at rest with AES-256-GCM using an HKDF-derived subkey of the server\'s ENCRYPTION_KEY; this is not end-to-end encryption — the server holds the decryption subkey and can decrypt them for read-only display after you unlock\n   - The web personal center requires an email code (valid for 10 minutes, 60-second resend cooldown, locked for 15 minutes after 5 consecutive failures) or TOTP / recovery code to unlock; unlocking lasts a chosen 5 minutes to 24 hours for the current session (default 15 minutes; remaining validity and expiry time are shown after unlocking, with a refresh action); it is read-only — the web page cannot send notifications or perform remote control\n   - Archives are kept for 7 days by default with at most 200 records per account; a deployment may configure 1–90 days and 1–1000 records, and expired records are deleted automatically; you may also delete individual records or lock again on the web page at any time\n\n4. Same-Account Quick Requests and Trusted-Device Confirmation\n   - Same-account quick message / L1 requests created from the web page store the target device, request payload, execution result and status; pending requests expire after 10 minutes and terminal records are cleaned up after 24 hours; actual sending still goes through the Fnthink data plane signed by the target device\n   - Sensitive actions such as password change, email change, disabling TOTP, data export and account deletion may require confirmation from an existing trusted device; the confirmation summary, state and decider are kept until the confirmation expires or is cleaned up (pending confirmations expire after 5 minutes; terminal records are cleaned up after 24 hours)\n\n5. Export, Unbinding and Deletion\n   - The personal center can export account data (requires your current password; plus a TOTP or recovery code when 2FA is enabled; plus trusted-device confirmation when a trusted device is configured): account profile, active device bindings, optional avatar, decrypted archive records and up to 100 recent security audit events (excluding IP / User-Agent and excluding high-frequency status-report and archive-upload events) are downloaded as a JSON file\n   - You can delete your account in the personal center (requires your current password, plus TOTP / recovery code when enabled, typing your current username to confirm, and trusted-device confirmation when applicable): a transaction removes the account, sessions, email tokens, TOTP secret and recovery codes, login risk and challenge records, device bindings, status snapshots, archives and unlock state, optional avatar, quick requests and trusted confirmations, and a deletion notice email is sent best-effort; after deletion only security audit records (event, time, IP address, User-Agent and summary) are kept for at most 90 days\n   - You can unbind a single device in the personal center, which removes that device\'s status snapshot and archives; deleting your account or unbinding a device does not affect the device\'s own notification forwarding, pairing or grants\n   - Uninstalling the app removes only local app data and locally stored sign-in state; it does not delete your account, server-side device bindings, status snapshots or archives. To remove them, unbind the device or delete the account in the personal center first';

  @override
  String get moreAccountGuestSubtitle =>
      'Optional · push works without signing in';

  @override
  String get moreAccountBoundBadge => 'Bound';

  @override
  String get accountAvatarChange => 'Change avatar';

  @override
  String get accountAvatarReset => 'Reset to default';

  @override
  String get accountAvatarResetConfirmTitle => 'Reset to default avatar?';

  @override
  String get accountAvatarResetConfirmBody =>
      'This removes your custom avatar and shows the default initial-letter avatar everywhere; the local cache is cleared too.';

  @override
  String get accountAvatarHint =>
      'JPG/PNG/WebP supported. Images are compressed on this device to 256×256 and under 64 KB before upload; the server validates and re-encodes them to JPEG.';

  @override
  String get accountAvatarBusy => 'Processing avatar…';

  @override
  String get accountAvatarUpdated => 'Avatar updated';

  @override
  String get accountAvatarResetDone => 'Default avatar restored';

  @override
  String get accountAvatarInvalid => 'Invalid or corrupted avatar image';

  @override
  String get accountAvatarTooLarge =>
      'Avatar image is too large to compress under 64 KB. Try a simpler image.';

  @override
  String get accountAvatarNotSet => 'No avatar has been set';

  @override
  String get accountAvatarReadFailed => 'Could not read the image. Try again.';

  @override
  String get accountReportIntervalTitle => 'Report interval';

  @override
  String get accountReportIntervalDesc =>
      'Reported while the app is alive and status visibility is on; adjustable from 30 seconds to 60 minutes';

  @override
  String get accountReportIntervalUnitSecond => 'sec';

  @override
  String get accountReportIntervalUnitMinute => 'min';

  @override
  String get accountReportIntervalSave => 'Save interval';

  @override
  String get accountReportIntervalSaved => 'Report interval saved and applied';

  @override
  String get accountReportNowButton => 'Report now';

  @override
  String get accountReportNowDone => 'Device status reported now';

  @override
  String get accountReportNowSkipped =>
      'Not reported: enable status visibility and check this device\'s address code';

  @override
  String get accountErrorInvalidReportInterval =>
      'Report interval must be an integer between 30 and 3600 seconds';
}
