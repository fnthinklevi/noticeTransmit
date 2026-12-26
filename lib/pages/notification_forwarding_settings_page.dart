import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/module_guide.dart';
import '../services/sms_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_card_style.dart';
import '../widgets/app_glass.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/module_guide.dart';

/// 1.9「通知转发设置」统一设置页：
/// 亮屏时不转发通知、仅转发电话与短信、短信监听（总开关 / 监听卡 / 验证码监听）。
///
/// 入口固定在首页「当前推送通道」卡下方；首页不再重复放这些开关
/// （首页只保留服务状态里的「仅电话短信」状态提示）。
class NotificationForwardingSettingsPage extends StatefulWidget {
  final SmsService smsService;

  const NotificationForwardingSettingsPage({
    super.key,
    required this.smsService,
  });

  @override
  State<NotificationForwardingSettingsPage> createState() =>
      _NotificationForwardingSettingsPageState();
}

class _NotificationForwardingSettingsPageState
    extends State<NotificationForwardingSettingsPage> {
  late bool _unlockedScreenNoForward;
  late bool _callSmsForwarding;
  late bool _smsMonitorEnabled;
  late String _simFilter;
  late bool _codeMonitorEnabled;

  @override
  void initState() {
    super.initState();
    _unlockedScreenNoForward = widget.smsService.unlockedScreenNoForward;
    _callSmsForwarding = widget.smsService.callSmsForwarding;
    _smsMonitorEnabled = widget.smsService.smsMonitorEnabled;
    _simFilter = widget.smsService.simFilter;
    _codeMonitorEnabled = widget.smsService.codeMonitorEnabled;
  }

  Future<void> _toggleUnlockedScreenNoForward(bool value) async {
    await widget.smsService.saveUnlockedScreenNoForward(value);
    if (!mounted) return;
    setState(() => _unlockedScreenNoForward = value);
  }

  Future<void> _toggleCallSmsForwarding(bool value) async {
    await widget.smsService.saveCallSmsForwarding(value);
    if (!mounted) return;
    setState(() => _callSmsForwarding = value);
  }

  Future<void> _toggleSmsMonitor(bool value) async {
    await widget.smsService.saveSmsMonitorEnabled(value);
    if (!mounted) return;
    setState(() => _smsMonitorEnabled = value);
  }

  Future<void> _toggleCodeMonitor(bool value) async {
    await widget.smsService.saveCodeMonitorEnabled(value);
    if (!mounted) return;
    setState(() => _codeMonitorEnabled = value);
  }

  Future<void> _selectSimFilter(String value) async {
    await widget.smsService.saveSimFilter(value);
    if (!mounted) return;
    setState(() => _simFilter = value);
    // 选择指定卡时提醒：部分短信（通知兜底链路）无法识别所属卡，设置对其无效
    if (value != 'all' && mounted) {
      final l10n = AppLocalizations.of(context);
      await IosDialogActions.showInfo(
        context,
        title: l10n.simFilterRemindTitle,
        message: l10n.simFilterRemindMsg,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: Text(
          l10n.notificationForwardingSettings,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: const [
          ModuleGuideAction(topic: ModuleGuideTopic.notificationForwarding),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 24),
        children: [
          const ModuleGuideBanner(
            topic: ModuleGuideTopic.notificationForwarding,
          ),
          const SizedBox(height: 4),
          _buildSectionLabel(
            l10n.forwardScopeSection,
            'forwarding-scope-label',
          ),
          _buildSwitchCard(
            icon: Icons.visibility_off_outlined,
            iconColor: AppColors.indigo,
            title: l10n.unlockedScreenNoForward,
            subtitle: l10n.unlockedScreenNoForwardDesc,
            value: _unlockedScreenNoForward,
            onChanged: _toggleUnlockedScreenNoForward,
            switchKey: const ValueKey('unlocked-screen-no-forward-switch'),
          ),
          const SizedBox(height: 12),
          _buildSwitchCard(
            icon: Icons.phone_in_talk_outlined,
            iconColor: AppColors.blue,
            title: l10n.callSmsForwarding,
            subtitle: l10n.callSmsForwardingDesc,
            value: _callSmsForwarding,
            onChanged: _toggleCallSmsForwarding,
            switchKey: const ValueKey('call-sms-forwarding-switch'),
          ),
          const SizedBox(height: 20),
          _buildSectionLabel(
            l10n.phoneSmsSection,
            'forwarding-phone-sms-label',
          ),
          _buildSwitchCard(
            icon: Icons.sms_outlined,
            iconColor: AppColors.green,
            title: l10n.smsMonitor,
            subtitle: l10n.smsMonitorTotalDesc,
            value: _smsMonitorEnabled,
            onChanged: _toggleSmsMonitor,
            switchKey: const ValueKey('sms-monitor-switch'),
          ),
          const SizedBox(height: 12),
          _buildSimFilterCard(l10n),
          const SizedBox(height: 20),
          _buildSectionLabel(
            l10n.smsRecognitionSection,
            'forwarding-sms-recognition-label',
          ),
          _buildSwitchCard(
            icon: Icons.password,
            iconColor: AppColors.orange,
            title: l10n.codeMonitor,
            subtitle: l10n.codeMonitorDesc,
            value: _codeMonitorEnabled,
            onChanged: _toggleCodeMonitor,
            switchKey: const ValueKey('code-monitor-switch'),
          ),
        ],
      ),
    );
  }

  /// 页内三段的小标题：与「更多」页的分组标题共用 `FnthinkRowLabel`
  /// （同一角色不另造字号/字重）。组内卡片仍等权，分组只交代它们管的事不同：
  /// 转发门控 / 电话短信来源 / 短信识别。
  Widget _buildSectionLabel(String label, String keyName) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: FnthinkRowLabel(keyName: keyName, label: label),
    );
  }

  Widget _buildSwitchCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Key switchKey,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        boxShadow: appCardShadows(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: iconColor),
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
                    fontWeight: FontWeight.w600,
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
          CupertinoSwitch(key: switchKey, value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  /// 监听卡选择：全部 / 仅卡1 / 仅卡2（分段按钮），同时作用于短信和电话。
  /// 单卡设备（simCardCount <= 1）时整体置灰，不可选择。
  Widget _buildSimFilterCard(AppLocalizations l10n) {
    final singleSim = widget.smsService.simCardCount <= 1;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        boxShadow: appCardShadows(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sim_card, size: 20, color: AppColors.blue),
              const SizedBox(width: 8),
              Text(
                l10n.simFilterTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryLabel(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            singleSim ? l10n.simFilterSingleSim : l10n.simFilterDesc,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 12),
          Opacity(
            opacity: singleSim ? 0.4 : 1.0,
            child: AbsorbPointer(
              absorbing: singleSim,
              child: Row(
                children: [
                  _buildSimChip(l10n.simFilterAll, 'all'),
                  const SizedBox(width: 8),
                  _buildSimChip(l10n.simFilterSim1, '1'),
                  const SizedBox(width: 8),
                  _buildSimChip(l10n.simFilterSim2, '2'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimChip(String label, String value) {
    final selected = _simFilter == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => _selectSimFilter(value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.blue.withValues(alpha: 0.12)
                : AppColors.inputBg(context),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.blue : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              color: selected
                  ? AppColors.blue
                  : AppColors.secondaryLabel(context),
            ),
          ),
        ),
      ),
    );
  }
}
