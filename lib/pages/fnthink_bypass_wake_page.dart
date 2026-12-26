import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../services/fnthink_bypass_wake_display.dart';
import '../services/fnthink_bypass_wake_settings.dart';
import '../services/fnthink_presence_scheduler.dart';
import '../services/installed_apps_service.dart';
import '../services/module_guide.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_info_note_box.dart';
import '../widgets/app_pick_body.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/module_guide.dart';
import '../widgets/primary_action_button.dart';

/// 幻念旁路唤醒（通知门铃）独立设置页。
///
/// 从接收设置页「锁屏持续接收」下方的入口进入；三把键与接收总开关、转发应用名单
/// 互不派生：关转发不影响门铃；接收总开关关着时只提示，不禁用门铃开关，
/// 是否真的叫醒由原生 enqueueRound 的接收闸判。
class FnthinkBypassWakePage extends StatefulWidget {
  const FnthinkBypassWakePage({
    super.key,
    required this.receiveEnabled,
    this.diag,
    this.settings = const FnthinkBypassWakeSettings(),
  });

  /// 进入本页时幻念「接收推送」总开关的状态（只用于提示，不反向修改）。
  final bool receiveEnabled;

  /// 进入本页时带回的原生诊断快照；null = 读不到（按「读不到」提示）。
  final FnthinkDiagSnapshot? diag;

  /// 三把门铃键的读写入口；测试可注入替身或直接走 SharedPreferences。
  final FnthinkBypassWakeSettings settings;

  @override
  State<FnthinkBypassWakePage> createState() => _FnthinkBypassWakePageState();
}

class _FnthinkBypassWakePageState extends State<FnthinkBypassWakePage> {
  bool _enabled = false;
  String _package = '';
  String _appName = '';
  bool _busy = false;

  final TextEditingController _keywordController = TextEditingController();
  late final FocusNode _keywordFocus;

  @override
  void initState() {
    super.initState();
    _keywordFocus = FocusNode()..addListener(_onKeywordFocusChange);
    unawaited(_load());
  }

  @override
  void dispose() {
    _keywordFocus
      ..removeListener(_onKeywordFocusChange)
      ..dispose();
    _keywordController.dispose();
    super.dispose();
  }

  void _onKeywordFocusChange() {
    if (!_keywordFocus.hasFocus) unawaited(_saveKeyword());
  }

  Future<void> _load() async {
    final enabled = await widget.settings.enabled;
    final package = await widget.settings.package;
    final keyword = await widget.settings.keyword;
    if (!mounted) return;
    if (_keywordController.text != keyword) {
      _keywordController.text = keyword;
    }
    setState(() {
      _enabled = enabled;
      _package = package;
    });
    unawaited(_resolveAppName(package));
  }

  /// 门铃应用显示名：只读已缓存清单，查不到就退回包名；不主动扫应用。
  Future<void> _resolveAppName(String packageName) async {
    if (packageName.isEmpty) return;
    try {
      if (!GetIt.instance.isRegistered<InstalledAppsService>()) return;
      final apps = await GetIt.instance<InstalledAppsService>().loadCached();
      String? name;
      for (final app in apps) {
        if (app['packageName']?.toString() == packageName) {
          name = app['appName']?.toString();
          break;
        }
      }
      if (!mounted || name == null || name.isEmpty) return;
      setState(() => _appName = name!);
    } catch (_) {
      // 读不到列表不是错误：界面退回显示包名。
    }
  }

  /// 翻门铃开关：只写 `fnthink.bypass_wake.enabled`，不碰接收总开关、不调原生
  /// （原生每次通知到来现读 prefs）。
  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.settings.setEnabled(value);
      if (!mounted) return;
      setState(() => _enabled = value);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickApp() async {
    final l10n = AppLocalizations.of(context);
    final selected = await IosDialogActions.showExplainer<Map<String, dynamic>>(
      context,
      title: l10n.fnthinkBypassWakePickApp,
      gotItText: l10n.cancel,
      bodyHeight: 420,
      body: const AppPickBody(),
    );
    if (selected == null || !mounted) return;
    final packageName = selected['packageName'] as String? ?? '';
    if (packageName.isEmpty) return;
    await widget.settings.setPackage(packageName);
    if (!mounted) return;
    setState(() {
      _package = packageName;
      _appName = selected['appName'] as String? ?? packageName;
    });
  }

  Future<void> _saveKeyword() async {
    await widget.settings.setKeyword(_keywordController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: Text(l10n.fnthinkBypassWakeTitle),
        actions: const [ModuleGuideAction(topic: ModuleGuideTopic.bypassWake)],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 24),
        children: [
          const ModuleGuideBanner(topic: ModuleGuideTopic.bypassWake),
          _buildWakeCard(l10n),
          const SizedBox(height: 12),
          _buildAppCard(l10n),
          const SizedBox(height: 12),
          _buildAppGuideCard(l10n),
          const SizedBox(height: 12),
          _buildKeywordCard(l10n),
        ],
      ),
    );
  }

  Widget _buildWakeCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.fnthinkBypassWakeTitle,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInfoNoteBox(
                text: l10n.fnthinkBypassWakeDesc,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(width: 10),
            CupertinoSwitch(
              key: const ValueKey('fnthink-bypass-wake-switch'),
              value: _enabled,
              onChanged: _busy ? null : _toggle,
            ),
          ],
        ),
        if (!widget.receiveEnabled) ...[
          const SizedBox(height: 4),
          FnthinkNote(
            keyName: 'fnthink-bypass-wake-receive-off',
            text: l10n.fnthinkBypassWakeReceiveOff,
          ),
        ],
        const SizedBox(height: 4),
        FnthinkNote(
          keyName: 'fnthink-bypass-wake-status',
          text: fnthinkBypassWakeStatusText(
            l10n,
            enabled: _enabled,
            packageName: _package,
            diag: widget.diag,
          ),
        ),
      ],
    );
  }

  Widget _buildAppCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.fnthinkBypassWakeAppTitle,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.inputBg(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.separator(context)),
          ),
          child: Row(
            children: [
              const Icon(Icons.android, color: AppColors.blue, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _package.isEmpty
                          ? l10n.fnthinkBypassWakeAppUnset
                          : (_appName.isNotEmpty ? _appName : _package),
                      style: TextStyle(
                        fontSize: 14,
                        color: _package.isEmpty
                            ? AppColors.secondaryLabel(context)
                            : AppColors.primaryLabel(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (_package.isNotEmpty)
                      Text(
                        _package,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryLabel(context),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SecondaryActionButton(
          keyName: 'fnthink-bypass-wake-pick-app',
          label: l10n.fnthinkBypassWakePickApp,
          onPressed: _busy ? null : _pickApp,
        ),
      ],
    );
  }

  Widget _buildAppGuideCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.fnthinkBypassWakeAppGuideTitle,
      children: [
        Text(
          l10n.fnthinkBypassWakeAppGuideDesc,
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 10),
        _guideTypeRow(
          icon: Icons.chat_bubble_outline,
          color: AppColors.green,
          text: l10n.fnthinkBypassWakeAppTypeMessaging,
        ),
        _guideTypeRow(
          icon: Icons.mail_outline,
          color: AppColors.blue,
          text: l10n.fnthinkBypassWakeAppTypeMail,
        ),
        _guideTypeRow(
          icon: Icons.notifications_active_outlined,
          color: AppColors.indigo,
          text: l10n.fnthinkBypassWakeAppTypePush,
        ),
        _guideTypeRow(
          icon: Icons.block_outlined,
          color: AppColors.orange,
          text: l10n.fnthinkBypassWakeAppTypeAvoid,
        ),
        const SizedBox(height: 6),
        AppInfoNoteBox(
          tone: AppInfoNoteTone.warning,
          text: l10n.fnthinkBypassWakeAppTypeCaveat,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ],
    );
  }

  Widget _guideTypeRow({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.primaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeywordCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.fnthinkBypassWakeKeywordTitle,
      children: [
        FnthinkNote(
          keyName: 'fnthink-bypass-wake-keyword-desc',
          text: l10n.fnthinkBypassWakeKeywordDesc,
        ),
        const SizedBox(height: 4),
        TextField(
          key: const ValueKey('fnthink-bypass-wake-keyword'),
          controller: _keywordController,
          focusNode: _keywordFocus,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_saveKeyword()),
          onTapOutside: (_) => _keywordFocus.unfocus(),
          style: TextStyle(
            fontSize: 14,
            color: AppColors.primaryLabel(context),
          ),
          decoration: InputDecoration(
            hintText: l10n.fnthinkBypassWakeKeywordTitle,
            hintStyle: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryLabel(context),
            ),
            filled: true,
            fillColor: AppColors.inputBg(context),
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: AppColors.separator(context)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.blue),
            ),
          ),
        ),
        const SizedBox(height: 10),
        AppInfoNoteBox(
          text: l10n.fnthinkBypassWakePrivacy,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ],
    );
  }
}
