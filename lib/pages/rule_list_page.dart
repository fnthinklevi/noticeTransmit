import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_enum_helpers.dart';
import '../models/notification_rule.dart';
import '../services/module_guide.dart';
import '../services/rule_template_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_card_style.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/module_guide.dart';
import '../widgets/primary_action_button.dart';
import '../widgets/rule_template_sheet.dart';
import 'rule_edit_page.dart';
import 'rule_tester_page.dart';
import '../widgets/ios_dialog_actions.dart';

import 'package:notice_transmit/widgets/app_page_route.dart';

class RuleListPage extends StatefulWidget {
  final List<NotificationRule> rules;
  final Function(List<NotificationRule>) onSave;

  const RuleListPage({super.key, required this.rules, required this.onSave});

  @override
  State<RuleListPage> createState() => _RuleListPageState();
}

class _RuleListPageState extends State<RuleListPage> {
  late List<NotificationRule> _rules;

  @override
  void initState() {
    super.initState();
    _rules = List<NotificationRule>.from(widget.rules);
  }

  /// F1：打开规则测试器（模拟通知查看命中链路）
  Future<void> _openTester() async {
    await Navigator.push(
      context,
      AppPageRoute(builder: (_) => const RuleTesterPage()),
    );
  }

  void _addRule() async {
    final l10n = AppLocalizations.of(context);
    final newRule = NotificationRule(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: l10n.ruleNew,
      description: '',
      enabled: true,
      priority: _rules.length,
      conditions: [],
      actions: [RuleAction(id: 'a1', type: ActionType.push)],
    );

    final result = await Navigator.push<NotificationRule>(
      context,
      AppPageRoute(builder: (context) => RuleEditPage(rule: newRule)),
    );
    if (!mounted) return;

    if (result != null) {
      setState(() {
        _rules.add(result);
      });
      _saveRules();
    }
  }

  void _editRule(NotificationRule rule) async {
    final result = await Navigator.push<NotificationRule>(
      context,
      AppPageRoute(builder: (context) => RuleEditPage(rule: rule)),
    );
    if (!mounted) return;

    if (result != null) {
      setState(() {
        final index = _rules.indexWhere((r) => r.id == rule.id);
        if (index != -1) {
          _rules[index] = result;
        }
      });
      _saveRules();
    }
  }

  void _toggleRule(NotificationRule rule) {
    setState(() {
      final index = _rules.indexWhere((r) => r.id == rule.id);
      if (index != -1) {
        _rules[index] = rule.copyWith(enabled: !rule.enabled);
      }
    });
    _saveRules();
  }

  Future<void> _deleteRule(NotificationRule rule) async {
    final l10n = AppLocalizations.of(context);
    // T06：确认写在执行删除的函数里（见 [IosDialogActions.askConfirm]）。
    final confirmed = await IosDialogActions.askConfirm(
      context,
      title: l10n.confirmDeleteRule,
      message: l10n.ruleDeleteMsg(rule.name),
      confirmText: l10n.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _rules.removeWhere((r) => r.id == rule.id);
    });
    _saveRules();
  }

  void _saveRules() {
    _rules.sort((a, b) => b.priority.compareTo(a.priority));
    widget.onSave(_rules);
  }

  String _getConditionSummary(BuildContext context, NotificationRule rule) {
    final l10n = AppLocalizations.of(context);
    if (rule.conditions.isEmpty) {
      return l10n.ruleNoCondition;
    }
    return rule.conditions
        .map((c) => l10n.conditionTypeLabel(c.type))
        .join(' ${l10n.logicAnd} ');
  }

  String _getActionSummary(BuildContext context, NotificationRule rule) {
    final l10n = AppLocalizations.of(context);
    if (rule.actions.isEmpty) {
      return l10n.ruleNoAction;
    }
    return rule.actions.map((a) => l10n.actionTypeLabel(a.type)).join(' → ');
  }

  Widget _buildRuleList() {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    if (_rules.isEmpty) {
      return Column(
        children: [
          SizedBox(height: topInset),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ModuleGuideBanner(
              topic: ModuleGuideTopic.rules,
              margin: EdgeInsets.zero,
            ),
          ),
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.systemGray(context),
                      borderRadius: BorderRadius.circular(40),
                    ),
                    child: Icon(
                      Icons.filter_list_off,
                      size: 40,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.ruleListEmpty,
                    style: TextStyle(
                      fontSize: 17,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // T153 片6：空态里那枚「先加一条」是**这一页唯一的创建动作**，
                  // 与端点页「创建端点」、快捷方式页「添加快捷方式」同一档
                  // ⇒ 走 `PrimaryActionButton`（全宽填充），不再是裸文字。
                  PrimaryActionButton(
                    key: const ValueKey('rule-list-add-first'),
                    label: l10n.ruleAddFirst,
                    onPressed: _addRule,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 16 + topInset, 16, 24),
      itemCount: _rules.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return const ModuleGuideBanner(topic: ModuleGuideTopic.rules);
        }
        final rule = _rules[index - 1];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(12),
            boxShadow: appCardShadows(context),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      CupertinoSwitch(
                        value: rule.enabled,
                        onChanged: (_) => _toggleRule(rule),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rule.name,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: rule.enabled
                                    ? AppColors.primaryLabel(context)
                                    : AppColors.secondaryLabel(context),
                              ),
                            ),
                            if (rule.description.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  rule.description,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.secondaryLabel(context),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.systemBlue(context).withAlpha(20),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _getConditionSummary(context, rule),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.systemBlue(context),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.systemGreen(context).withAlpha(20),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _getActionSummary(context, rule),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.systemGreen(context),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.systemGray(context),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          l10n.rulePriorityBadge(rule.priority),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(color: AppColors.separator(context), height: 0.5),
                Row(
                  children: [
                    Expanded(
                      child: FnthinkInlineAction(
                        key: ValueKey('rule-card-edit-${rule.id}'),
                        label: l10n.edit,
                        onPressed: () => _editRule(rule),
                      ),
                    ),
                    Container(
                      color: AppColors.separator(context),
                      width: 0.5,
                      height: 24,
                    ),
                    Expanded(
                      child: FnthinkInlineAction(
                        key: ValueKey('rule-card-save-template-${rule.id}'),
                        label: l10n.ruleTemplateSaveAs,
                        // 语义色归一到那一张表：原来这里自己挑了橙色，
                        // 而「存为模板」是"往前走一步"（可逆、非破坏）⇒ action 档。
                        onPressed: () => _saveRuleAsTemplate(rule),
                      ),
                    ),
                    Container(
                      color: AppColors.separator(context),
                      width: 0.5,
                      height: 24,
                    ),
                    Expanded(
                      child: FnthinkInlineAction(
                        key: ValueKey('rule-card-delete-${rule.id}'),
                        label: l10n.delete,
                        // 删一条规则不可逆 ⇒ 红（与端点页「关掉」同一条判据）。
                        tone: FnthinkActionTone.destructive,
                        onPressed: () => _deleteRule(rule),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  final RuleTemplateService _templateService = RuleTemplateService();

  /// 模板库入口：导入预设/用户模板（追加并持久化）
  Future<void> _openTemplateSheet() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => RuleTemplateSheet(
        currentRules: _rules,
        onImport: (imported) {
          setState(() {
            _rules.addAll(imported);
          });
          _saveRules();
        },
      ),
    );
  }

  /// 存为模板：把当前规则保存到用户模板（同名覆盖）
  Future<void> _saveRuleAsTemplate(NotificationRule rule) async {
    final l10n = AppLocalizations.of(context);
    await _templateService.saveUserTemplate(rule);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.ruleTemplateSavedToast(rule.name)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: Text(l10n.ruleListTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.playlist_add_check_outlined),
            onPressed: _openTemplateSheet,
            tooltip: l10n.ruleTemplateTitle,
          ),
          IconButton(
            icon: const Icon(Icons.science_outlined),
            onPressed: _openTester,
            tooltip: l10n.ruleTesterTooltip,
          ),
          ModuleGuideAction(
            topic: ModuleGuideTopic.rules,
            keyName: 'rule-list-guide-help',
            tooltipOverride: l10n.ruleHelp,
          ),
        ],
      ),
      body: _buildRuleList(),
      floatingActionButton: FloatingActionButton(
        onPressed: _addRule,
        tooltip: l10n.ruleAddTooltip,
        shape: const CircleBorder(),
        backgroundColor: AppColors.blue,
        child: const Icon(Icons.add, color: AppColors.onAccent),
      ),
    );
  }
}
