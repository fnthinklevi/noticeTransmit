import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Icons, IconButton, TickerMode;

import '../l10n/app_localizations.dart';
import '../services/module_guide.dart';
import '../theme/app_colors.dart';
import 'fnthink_card.dart';
import 'ios_dialog_actions.dart';

/// 一个模块引导的展示文案：做什么 / 关键步骤 / 注意与下一步。
class ModuleGuideCopy {
  const ModuleGuideCopy({
    required this.title,
    required this.what,
    required this.steps,
    required this.note,
  });

  final String title;
  final String what;
  final List<String> steps;
  final String note;
}

List<String> _splitSteps(String raw) => raw
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .toList(growable: false);

/// 逐模块的文案装配点（唯一作者）。
///
/// 规则与通道两模块复用已有长文词条，保证旧版说明一字未删、旧测试锚点不变；
/// 其余模块四段式统一从 `moduleGuide*` 词条读取。
ModuleGuideCopy moduleGuideCopyOf(
  AppLocalizations l10n,
  ModuleGuideTopic topic,
) {
  switch (topic) {
    case ModuleGuideTopic.home:
      return ModuleGuideCopy(
        title: l10n.moduleGuideHomeTitle,
        what: l10n.moduleGuideHomeWhat,
        steps: _splitSteps(l10n.moduleGuideHomeSteps),
        note: l10n.moduleGuideHomeNote,
      );
    case ModuleGuideTopic.history:
      return ModuleGuideCopy(
        title: l10n.moduleGuideHistoryTitle,
        what: l10n.moduleGuideHistoryWhat,
        steps: _splitSteps(l10n.moduleGuideHistorySteps),
        note: l10n.moduleGuideHistoryNote,
      );
    case ModuleGuideTopic.rules:
      return ModuleGuideCopy(
        title: l10n.ruleGuideTitle,
        what: l10n.moduleGuideRulesWhat,
        steps: [
          '${l10n.ruleGuideAdd} · ${l10n.ruleGuideAddDesc}',
          '${l10n.ruleGuideCondition} · ${l10n.ruleGuideConditionDesc}',
          '${l10n.ruleGuideAction} · ${l10n.ruleGuideActionDesc}',
          '${l10n.ruleGuideEnable} · ${l10n.ruleGuideEnableDesc}',
        ],
        note: l10n.ruleGuideTip,
      );
    case ModuleGuideTopic.channels:
      return ModuleGuideCopy(
        title: l10n.moduleGuideChannelsTitle,
        what: l10n.channelStatusShort,
        steps: _splitSteps(l10n.moduleGuideChannelsSteps),
        note: l10n.channelStatusGuide,
      );
    case ModuleGuideTopic.appFilter:
      return ModuleGuideCopy(
        title: l10n.moduleGuideAppFilterTitle,
        what: l10n.moduleGuideAppFilterWhat,
        steps: _splitSteps(l10n.moduleGuideAppFilterSteps),
        note: l10n.moduleGuideAppFilterNote,
      );
    case ModuleGuideTopic.keywords:
      return ModuleGuideCopy(
        title: l10n.moduleGuideKeywordsTitle,
        what: l10n.moduleGuideKeywordsWhat,
        steps: _splitSteps(l10n.moduleGuideKeywordsSteps),
        note: l10n.moduleGuideKeywordsNote,
      );
    case ModuleGuideTopic.permissions:
      return ModuleGuideCopy(
        title: l10n.moduleGuidePermissionsTitle,
        what: l10n.moduleGuidePermissionsWhat,
        steps: _splitSteps(l10n.moduleGuidePermissionsSteps),
        note: l10n.moduleGuidePermissionsNote,
      );
    case ModuleGuideTopic.engineHub:
      return ModuleGuideCopy(
        title: l10n.moduleGuideEngineHubTitle,
        what: l10n.moduleGuideEngineHubWhat,
        steps: _splitSteps(l10n.moduleGuideEngineHubSteps),
        note: l10n.moduleGuideEngineHubNote,
      );
    case ModuleGuideTopic.fnthinkPair:
      return ModuleGuideCopy(
        title: l10n.moduleGuideFnthinkPairTitle,
        what: l10n.moduleGuideFnthinkPairWhat,
        steps: _splitSteps(l10n.moduleGuideFnthinkPairSteps),
        note: l10n.moduleGuideFnthinkPairNote,
      );
    case ModuleGuideTopic.receiveSettings:
      return ModuleGuideCopy(
        title: l10n.moduleGuideReceiveSettingsTitle,
        what: l10n.moduleGuideReceiveSettingsWhat,
        steps: _splitSteps(l10n.moduleGuideReceiveSettingsSteps),
        note: l10n.moduleGuideReceiveSettingsNote,
      );
    case ModuleGuideTopic.remoteControl:
      return ModuleGuideCopy(
        title: l10n.moduleGuideRemoteControlTitle,
        what: l10n.moduleGuideRemoteControlWhat,
        steps: _splitSteps(l10n.moduleGuideRemoteControlSteps),
        note: l10n.moduleGuideRemoteControlNote,
      );
    case ModuleGuideTopic.endpoint:
      return ModuleGuideCopy(
        title: l10n.moduleGuideEndpointTitle,
        what: l10n.moduleGuideEndpointWhat,
        steps: _splitSteps(l10n.moduleGuideEndpointSteps),
        note: l10n.moduleGuideEndpointNote,
      );
    case ModuleGuideTopic.shortcuts:
      return ModuleGuideCopy(
        title: l10n.moduleGuideShortcutsTitle,
        what: l10n.moduleGuideShortcutsWhat,
        steps: _splitSteps(l10n.moduleGuideShortcutsSteps),
        note: l10n.moduleGuideShortcutsNote,
      );
    case ModuleGuideTopic.readCaps:
      return ModuleGuideCopy(
        title: l10n.moduleGuideReadCapsTitle,
        what: l10n.moduleGuideReadCapsWhat,
        steps: _splitSteps(l10n.moduleGuideReadCapsSteps),
        note: l10n.moduleGuideReadCapsNote,
      );
    case ModuleGuideTopic.backup:
      return ModuleGuideCopy(
        title: l10n.moduleGuideBackupTitle,
        what: l10n.moduleGuideBackupWhat,
        steps: _splitSteps(l10n.moduleGuideBackupSteps),
        note: l10n.moduleGuideBackupNote,
      );
    case ModuleGuideTopic.stats:
      return ModuleGuideCopy(
        title: l10n.moduleGuideStatsTitle,
        what: l10n.moduleGuideStatsWhat,
        steps: _splitSteps(l10n.moduleGuideStatsSteps),
        note: l10n.moduleGuideStatsNote,
      );
    case ModuleGuideTopic.temperature:
      return ModuleGuideCopy(
        title: l10n.moduleGuideTemperatureTitle,
        what: l10n.moduleGuideTemperatureWhat,
        steps: _splitSteps(l10n.moduleGuideTemperatureSteps),
        note: l10n.moduleGuideTemperatureNote,
      );
    case ModuleGuideTopic.battery:
      return ModuleGuideCopy(
        title: l10n.moduleGuideBatteryTitle,
        what: l10n.moduleGuideBatteryWhat,
        steps: _splitSteps(l10n.moduleGuideBatterySteps),
        note: l10n.moduleGuideBatteryNote,
      );
    case ModuleGuideTopic.deviceState:
      return ModuleGuideCopy(
        title: l10n.moduleGuideDeviceStateTitle,
        what: l10n.moduleGuideDeviceStateWhat,
        steps: _splitSteps(l10n.moduleGuideDeviceStateSteps),
        note: l10n.moduleGuideDeviceStateNote,
      );
    case ModuleGuideTopic.notificationForwarding:
      return ModuleGuideCopy(
        title: l10n.moduleGuideNotificationForwardingTitle,
        what: l10n.moduleGuideNotificationForwardingWhat,
        steps: _splitSteps(l10n.moduleGuideNotificationForwardingSteps),
        note: l10n.moduleGuideNotificationForwardingNote,
      );
    case ModuleGuideTopic.bypassWake:
      return ModuleGuideCopy(
        title: l10n.moduleGuideBypassWakeTitle,
        what: l10n.moduleGuideBypassWakeWhat,
        steps: _splitSteps(l10n.moduleGuideBypassWakeSteps),
        note: l10n.moduleGuideBypassWakeNote,
      );
  }
}

/// 统一「长文说明型」引导弹层：标题 + 做什么 / 关键步骤 / 注意与下一步。
Future<void> showModuleGuideDialog(
  BuildContext context,
  ModuleGuideTopic topic, {
  Widget? extraBody,
}) {
  final l10n = AppLocalizations.of(context);
  final copy = moduleGuideCopyOf(l10n, topic);
  return IosDialogActions.showExplainer<void>(
    context,
    title: copy.title,
    gotItText: topic == ModuleGuideTopic.rules
        ? l10n.ruleGuideGotIt
        : l10n.moduleGuideDismiss,
    body: ModuleGuideBody(topic: topic, copy: copy, extraBody: extraBody),
  );
}

class ModuleGuideBody extends StatelessWidget {
  const ModuleGuideBody({
    super.key,
    required this.topic,
    required this.copy,
    this.extraBody,
  });

  final ModuleGuideTopic topic;
  final ModuleGuideCopy copy;
  final Widget? extraBody;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final secondary = AppColors.secondaryLabel(context);
    final cleanedSteps = [
      for (final step in copy.steps)
        step.replaceFirst(RegExp(r'^\d+\.\s*'), ''),
    ];
    return SingleChildScrollView(
      key: ValueKey('module-guide-content-${topic.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section(
            context,
            l10n.moduleGuideWhat,
            Text(
              copy.what,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.primaryLabel(context),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _section(
            context,
            l10n.moduleGuideSteps,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < cleanedSteps.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == cleanedSteps.length - 1 ? 0 : 6,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 18,
                          child: Text(
                            '${i + 1}.',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.blue,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            cleanedSteps[i],
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: AppColors.primaryLabel(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _section(
            context,
            l10n.moduleGuideNote,
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.blue.withAlpha(16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                copy.note,
                style: TextStyle(fontSize: 12.5, height: 1.4, color: secondary),
              ),
            ),
          ),
          if (extraBody != null) ...[
            const SizedBox(height: 16),
            Container(height: 1, color: AppColors.separator(context)),
            const SizedBox(height: 12),
            extraBody!,
          ],
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String label, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// 页面顶部的首次进入引导条：首次进入该模块自动出现一次，可点开详情或关闭。
class ModuleGuideBanner extends StatefulWidget {
  const ModuleGuideBanner({
    super.key,
    required this.topic,
    this.active = true,
    this.margin = const EdgeInsets.only(bottom: 12),
    this.helpKeyName,
  });

  final ModuleGuideTopic topic;

  /// 所在页当前是否可见。IndexedStack 的预构建子页不是可见页（Flutter 的
  /// IndexedStack 不切 TickerMode），必须由外层按当前 tab 传入 false，
  /// 否则应用一启动就会在后台把没打开过的模块记成已读。
  final bool active;

  final EdgeInsetsGeometry margin;

  /// 兼容既有测试/页面锚点：点开引导的按钮 key 可覆盖。
  final String? helpKeyName;

  @override
  State<ModuleGuideBanner> createState() => _ModuleGuideBannerState();
}

class _ModuleGuideBannerState extends State<ModuleGuideBanner> {
  bool _show = false;
  bool _requested = false;
  bool _tickerActive = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 被其它路由盖住时 TickerMode 会置 false；不可见时不消费 seen。
    _tickerActive = TickerMode.valuesOf(context).enabled;
    _tryRequest();
  }

  @override
  void didUpdateWidget(covariant ModuleGuideBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic != widget.topic) {
      _show = false;
      _requested = false;
    }
    _tryRequest();
  }

  void _tryRequest() {
    if (_requested || !widget.active || !_tickerActive) return;
    _requested = true;
    unawaited(_decide());
  }

  Future<void> _decide() async {
    final show = await ModuleGuideStore.consumeAutoShow(widget.topic);
    if (!mounted || !show) return;
    setState(() => _show = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final copy = moduleGuideCopyOf(l10n, widget.topic);
    final openKey =
        widget.helpKeyName ?? 'module-guide-open-${widget.topic.id}';
    return Container(
      key: ValueKey('module-guide-banner-${widget.topic.id}'),
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.menu_book_outlined,
              size: 16,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l10n.moduleGuideLabel} · ${copy.title}',
                  key: ValueKey('module-guide-title-${widget.topic.id}'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  copy.what,
                  key: ValueKey('module-guide-what-${widget.topic.id}'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: AppColors.primaryLabel(context),
                  ),
                ),
                const SizedBox(height: 2),
                FnthinkInlineAction(
                  key: ValueKey(openKey),
                  label: l10n.moduleGuideOpen,
                  onPressed: () => showModuleGuideDialog(context, widget.topic),
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('module-guide-close-${widget.topic.id}'),
            icon: const Icon(Icons.close_rounded, size: 16),
            tooltip: l10n.moduleGuideNoMore,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () => setState(() => _show = false),
          ),
        ],
      ),
    );
  }
}

/// AppBar 里的常驻「? / 引导」入口：任何时候都可手动重看本模块引导。
class ModuleGuideAction extends StatelessWidget {
  const ModuleGuideAction({
    super.key,
    required this.topic,
    this.keyName,
    this.tooltipOverride,
    this.extraBody,
  });

  final ModuleGuideTopic topic;
  final String? keyName;
  final String? tooltipOverride;

  /// 某些模块带原有的长教程（如接入端点），追加在标准引导之后，不丢旧说明。
  final Widget? extraBody;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      key: ValueKey(keyName ?? 'module-guide-${topic.id}'),
      icon: const Icon(Icons.help_outline),
      tooltip: tooltipOverride ?? l10n.moduleGuideButtonTooltip,
      onPressed: () =>
          showModuleGuideDialog(context, topic, extraBody: extraBody),
    );
  }
}
