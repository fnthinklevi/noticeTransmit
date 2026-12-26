import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/fnthink_shortcut_registry.dart';
import '../services/module_guide.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_input_style.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/primary_action_button.dart';
import '../widgets/help_note_button.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/ios_form_dialog.dart';
import '../widgets/module_guide.dart';

/// 「可被远程打开的入口」这一页（T124 片B 的 `app:launch` 的本机那一半）。
///
/// ## 这一页存在的原因
/// 对面只能打开**你在这里登记过**的东西：Android 上没有第二条合法路 ——
/// 要么那枚 App 自己公开的 deeplink，要么你亲手写下"用这个组件名打开它"。
/// 所以这一页不是"高级设置"，它就是这条能力**本身**：不登记，对面那个动作对不上名字、
/// 什么都不会做（fail-closed，不猜一条最像的）。
///
/// ## 名字是给对面点的名
/// 本机的清单**不出门**：只有"请你打开 <名字>"这一句过线，名字到目标的映射留在本机。
/// 名字由你起（同一台设备上的两份"名字→目标"不许重名 —— 重名等于有一条永远点不到）。
class FnthinkShortcutsPage extends StatefulWidget {
  const FnthinkShortcutsPage({super.key, this.load, this.save});

  /// 读写口（测试注入；默认走注册表那一份）。⚠ 与其余几页同一条纪律：
  /// 不注入时就是生产那份，页面不自己 new 一份实现。
  final Future<List<FnthinkShortcut>> Function()? load;
  final Future<void> Function(List<FnthinkShortcut> rows)? save;

  @override
  State<FnthinkShortcutsPage> createState() => _FnthinkShortcutsPageState();
}

class _FnthinkShortcutsPageState extends State<FnthinkShortcutsPage> {
  List<FnthinkShortcut>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final rows = await (widget.load ?? loadFnthinkShortcuts)();
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _persist(List<FnthinkShortcut> rows) async {
    await (widget.save ?? saveFnthinkShortcuts)(rows);
    if (mounted) setState(() => _rows = rows);
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final name = TextEditingController();
    final target = TextEditingController();
    String? problem;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            String? check() {
              final nameProblem = validateFnthinkShortcutName(name.text);
              if (nameProblem != null) return l10n.fnthinkShortcutsNameInvalid;
              final targetProblem = validateFnthinkShortcutTarget(target.text);
              if (targetProblem != null) {
                return l10n.fnthinkShortcutsTargetInvalid;
              }
              final rows = _rows ?? const <FnthinkShortcut>[];
              if (findFnthinkShortcut(rows, name.text) != null) {
                return l10n.fnthinkShortcutsDuplicate;
              }
              return null;
            }

            return IosFormDialog(
              title: l10n.fnthinkShortcutsAdd,
              cancelText: l10n.cancel,
              submitText: l10n.add,
              submitKey: const ValueKey('fnthink-shortcut-submit'),
              submitEnabled: check() == null,
              onSubmit: () {
                final bad = check();
                if (bad != null) {
                  setDialogState(() => problem = bad);
                  return;
                }
                final rows = [
                  ...(_rows ?? const <FnthinkShortcut>[]),
                  FnthinkShortcut(
                    name: name.text.trim(),
                    target: target.text.trim(),
                  ),
                ];
                _persist(rows);
                Navigator.pop(dialogContext);
              },
              fields: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l10n.fnthinkShortcutsNameLabel,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(dialogContext),
                    ),
                  ),
                ),
                CupertinoTextField(
                  key: const ValueKey('fnthink-shortcut-name'),
                  controller: name,
                  autocorrect: false,
                  decoration: appCupertinoInputDecoration(dialogContext),
                  onChanged: (_) => setDialogState(() => problem = check()),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l10n.fnthinkShortcutsTargetLabel,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel(dialogContext),
                    ),
                  ),
                ),
                CupertinoTextField(
                  key: const ValueKey('fnthink-shortcut-target'),
                  controller: target,
                  autocorrect: false,
                  decoration: appCupertinoInputDecoration(dialogContext),
                  onChanged: (_) => setDialogState(() => problem = check()),
                ),
                if (problem != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    problem!,
                    style: const TextStyle(fontSize: 12, color: AppColors.red),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
    name.dispose();
    target.dispose();
  }

  Future<void> _delete(FnthinkShortcut row) async {
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.delete,
      message: l10n.fnthinkShortcutsDeleteAsk(row.name),
      confirmText: l10n.delete,
    );
    if (!ok) return;
    final rows = [
      for (final r in _rows ?? const <FnthinkShortcut>[])
        if (r != row) r,
    ];
    await _persist(rows);
  }

  /// 坏行点进去才说为什么（B24①）。
  ///
  /// 这类行是 R26 之前存进去的存量 —— 读表时标出了原因码，页面上只标红 +「打不开」，
  /// 整句解释留在这里：摊在每一行上就是小字论文，而它只需要在用户点它时说一次。
  Future<void> _explainBroken(FnthinkShortcut row) async {
    final l10n = AppLocalizations.of(context);
    final rule = row.nameProblem != null
        ? l10n.fnthinkShortcutsNameInvalid
        : l10n.fnthinkShortcutsTargetInvalid;
    await IosDialogActions.showInfo(
      context,
      title: l10n.fnthinkShortcutsBrokenTag,
      message: '${l10n.fnthinkShortcutsBrokenExplain(row.name)}\n$rule',
    );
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
          l10n.fnthinkShortcutsTitle,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: const [ModuleGuideAction(topic: ModuleGuideTopic.shortcuts)],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 24),
        children: [
          const ModuleGuideBanner(topic: ModuleGuideTopic.shortcuts),
          FnthinkCard(
            title: l10n.fnthinkShortcutsTitle,
            children: [
              HelpNoteRow(
                noteKey: 'fnthink-shortcuts-why',
                helpKey: 'fnthink-shortcuts-why-help',
                text: l10n.fnthinkShortcutsWhyShort,
                helpTitle: l10n.fnthinkShortcutsTitle,
                // T149 片4：怎么填（名字 + 目标：App 公开的链接 / 包名·类名）那半句
                // 是**教人做事**的说明，摊在卡片顶上读不动 ⇒ 整段进问号，正文没删。
                helpBody: l10n.fnthinkShortcutsWhy,
              ),
              if (_error != null)
                HelpNoteRow(
                  noteKey: 'fnthink-shortcuts-error',
                  helpKey: 'fnthink-shortcuts-error-help',
                  text: l10n.remotePeersReadFailedShort,
                  helpTitle: l10n.fnthinkShortcutsTitle,
                  // 「读不出来」≠「没有」这句要紧的区分留在问号里；页面上那行说的是状态。
                  helpBody: l10n.remotePeersReadFailed,
                )
              else if ((_rows ?? const <FnthinkShortcut>[]).isEmpty)
                HelpNoteRow(
                  noteKey: 'fnthink-shortcuts-empty',
                  helpKey: 'fnthink-shortcuts-empty-help',
                  text: l10n.fnthinkShortcutsEmptyShort,
                  helpTitle: l10n.fnthinkShortcutsTitle,
                  helpBody: l10n.fnthinkShortcutsEmpty,
                )
              else
                for (final row in _rows!)
                  ListTile(
                    key: ValueKey('fnthink-shortcut-${row.name}'),
                    contentPadding: EdgeInsets.zero,
                    // 坏行标红（B24①）。只靠颜色在深色模式/色觉差异下等于没标，
                    // 所以 trailing 还挂一枚「打不开」—— 它同时是「为什么」的入口。
                    title: Text(
                      row.name,
                      style: row.isBroken
                          ? TextStyle(color: AppColors.systemRed(context))
                          : null,
                    ),
                    subtitle: Text(
                      row.target,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: row.isBroken
                          ? TextStyle(color: AppColors.systemRed(context))
                          : null,
                    ),
                    // ⚠ 坏行**不用 `onTap`**：`FnthinkCard` 用带背景色的 `DecoratedBox` 包着，
                    // 可点 ListTile 的水波纹会画在更外层的 Material 上、被它盖住（点了没反馈，
                    // 且 Flutter 会直接断言）。所以「为什么」走 trailing 这一枚。
                    //
                    // 「行内次要动作」走公共件（T90/T108 的形状规矩）：删一条会让对面
                    // 从此打不开它 ⇒ tone 是 destructive（颜色由 colorOf 那一处定）。
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (row.isBroken)
                          FnthinkInlineAction(
                            key: ValueKey(
                              'fnthink-shortcut-broken-${row.name}',
                            ),
                            label: l10n.fnthinkShortcutsBrokenTag,
                            tone: FnthinkActionTone.neutral,
                            onPressed: () => _explainBroken(row),
                          ),
                        FnthinkInlineAction(
                          key: ValueKey('fnthink-shortcut-delete-${row.name}'),
                          label: l10n.delete,
                          tone: FnthinkActionTone.destructive,
                          onPressed: () => _delete(row),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 4),
            ],
          ),
          // T153 片3：这一枚原先是卡内左对齐的 `FnthinkInlineAction`（纯文字）——
          // 而它是**这一页唯一的创建动作**（按一下多一条快捷方式），与端点页
          // 「创建端点」、配对页「发一条」是同一档：做掉一件事，不是"跟在某个值旁边的小动作"。
          // ⇒ 换成 `PrimaryActionButton`（全宽填充，一页最多一枚），并**移出卡片**：
          //   卡内是"读/改已有那些"，卡外是"动手做一件新事"——摆法本身在说这件事。
          // ⚠ key 逐字搬（`fnthink-shortcuts-add`）：页面级用例认的就是那一枚。
          PrimaryActionButton(
            key: const ValueKey('fnthink-shortcuts-add'),
            label: l10n.fnthinkShortcutsAdd,
            onPressed: _add,
          ),
        ],
      ),
    );
  }
}
