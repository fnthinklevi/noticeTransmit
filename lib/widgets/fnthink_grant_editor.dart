import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:fnthink_push/fnthink_push.dart';

import '../l10n/app_localizations.dart';
import '../services/channel_display.dart';
import '../services/fnthink_grant_items.dart';
import '../services/fnthink_l2_actions.dart';
import '../services/fnthink_remote_action_labels.dart';
import '../services/fnthink_tier_catalog.dart';
import '../theme/app_colors.dart';
import 'app_input_style.dart';
import 'fnthink_card.dart';

/// 逐项授权编辑器（T174）：设备详情 → 权限那一页用的那一张表。
///
/// 与同意屏当初那张表是**同一份行集**（`pairItemRows` 从契约两张表现取），
/// 权限按**档位**分组展示（L1 消息基线说明 / L2 应用动作 / L3 系统设置），
/// 不再按主题把 L2/L3 混排在一起：用户要先看懂“这一档能做什么”，再决定勾不勾。
/// 行集、参数形状、拼串与判据都不在这里另写一份 —— 抄一份名单的下场是
/// "契约加了一项而某一页没加"，而那一格的缺席长得和"用户没兴趣"一模一样。
class FnthinkGrantEditor extends StatefulWidget {
  const FnthinkGrantEditor({
    super.key,
    required this.contract,
    required this.initialItems,
    required this.busy,
    required this.onChanged,
  });

  final FnthinkContract contract;

  /// 这一行现在已经勾上的整串（`<名>/<参数>`）。空 = 只到档位、一项都没给。
  final List<String> initialItems;

  /// 保存正在飞：这一期间所有开关与输入都锁住 —— 否则屏幕上会留下一张与刚签出去
  /// 那一份不一致的表。
  final bool busy;

  final ValueChanged<Set<String>> onChanged;

  @override
  State<FnthinkGrantEditor> createState() => _FnthinkGrantEditorState();
}

class _FnthinkGrantEditorState extends State<FnthinkGrantEditor> {
  late List<FnthinkGrantItemRow> _rows;
  late Set<String> _checked;
  final Map<String, _GrantArgumentDraft> _drafts = {};

  /// 展开的档位组。L2 与 L3 都默认展开：权限不再藏在“高级项”折叠里，
  /// 分组本身就是权限按档位收拢后的第一层结构。
  final Set<String> _expanded = {kFnthinkActionLevel, kFnthinkSettingLevel};

  @override
  void initState() {
    super.initState();
    _rows = pairItemRows(widget.contract);
    _checked = Set<String>.of(widget.initialItems);
    _prefillDrafts();
  }

  void _prefillDrafts() {
    for (final item in widget.initialItems) {
      final base = widget.contract.grantItemBase(item);
      FnthinkGrantItemRow? row;
      for (final candidate in _rows) {
        if (candidate.base == base) row = candidate;
      }
      if (row == null || !row.needsArgument) continue;
      final draft = _draftFor(base);
      final argument = widget.contract.grantItemArgument(item);
      switch (row.kind) {
        case FnthinkGrantArgumentKind.count:
        case FnthinkGrantArgumentKind.keyword:
          draft.text.text = argument;
        case FnthinkGrantArgumentKind.toggle:
          final words = widget.contract.l3ItemTargetWords;
          if (argument == words.first) {
            draft.want = true;
          } else if (argument == words[1]) {
            draft.want = false;
          }
        case FnthinkGrantArgumentKind.channelTarget:
          final parsed = parseChannelTarget(widget.contract, argument);
          if (parsed != null) {
            draft.family = parsed.family;
            draft.text.text = parsed.id;
            draft.want = parsed.enabled;
          }
        case FnthinkGrantArgumentKind.none:
          break;
      }
    }
  }

  @override
  void dispose() {
    for (final draft in _drafts.values) {
      draft.dispose();
    }
    _drafts.clear();
    super.dispose();
  }

  _GrantArgumentDraft _draftFor(String base) =>
      _drafts.putIfAbsent(base, _GrantArgumentDraft.new);

  String _itemFor(FnthinkGrantItemRow row) => widget.contract.grantItemWire(
    base: row.base,
    argument: _draftFor(row.base).argumentFor(widget.contract, row.kind),
  );

  void _emit() => widget.onChanged(Set<String>.of(_checked));

  void _setAllowed(FnthinkGrantItemRow row, String item, bool allowed) {
    setState(() {
      if (allowed) {
        _checked.add(item);
      } else {
        _checked.removeWhere(
          (i) => widget.contract.grantItemBase(i) == row.base,
        );
      }
    });
    _emit();
  }

  void _editArgument(FnthinkGrantItemRow row, void Function() change) {
    setState(() {
      change();
      // 参数一变，先前那个勾说的就不是屏幕上现在这个东西了：擦掉这一名字下的所有勾选，
      // 让用户重新按新的整串点一次。
      _checked.removeWhere((i) => widget.contract.grantItemBase(i) == row.base);
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final l2 = _rows.where((r) => r.level == kFnthinkActionLevel).toList();
    final l3 = _rows.where((r) => r.level == kFnthinkSettingLevel).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // L1 随配对即有、没有逐项开关：用一行基线说明固定在最上面，
        // 避免用户以为消息也需要逐条授权。
        FnthinkRowLabel(
          keyName: 'fnthink-grant-group-title-L1',
          label: l10n.fnthinkGrantLevelL1Title,
        ),
        FnthinkNote(
          keyName: 'fnthink-grant-group-L1',
          text: l10n.fnthinkGrantLevelL1Desc,
        ),
        Padding(
          key: const ValueKey('fnthink-grant-L1-items'),
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            l10n.fnthinkGrantLevelL1Items(
              widget.contract.l1Actions
                  .map((action) => fnthinkRemoteActionLabel(l10n, action))
                  .join(' · '),
            ),
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ..._levelGroup(
          l10n,
          kFnthinkActionLevel,
          title: l10n.fnthinkGrantLevelL2Title,
          desc: l10n.fnthinkGrantLevelL2Desc,
          items: l2,
        ),
        ..._levelGroup(
          l10n,
          kFnthinkSettingLevel,
          title: l10n.fnthinkGrantLevelL3Title,
          desc: l10n.fnthinkGrantLevelL3Desc,
          items: l3,
        ),
      ],
    );
  }

  List<Widget> _levelGroup(
    AppLocalizations l10n,
    String level, {
    required String title,
    required String desc,
    required List<FnthinkGrantItemRow> items,
  }) {
    final expanded = _expanded.contains(level);
    final allowed = items
        .where((row) => _checked.contains(_itemFor(row)))
        .length;
    return [
      CupertinoButton(
        key: ValueKey('fnthink-grant-group-$level'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        minimumSize: Size.zero,
        onPressed: widget.busy
            ? null
            : () => setState(() {
                if (!_expanded.remove(level)) _expanded.add(level);
              }),
        child: Row(
          children: [
            Icon(
              expanded
                  ? CupertinoIcons.chevron_down
                  : CupertinoIcons.chevron_right,
              size: 14,
              color: AppColors.secondaryLabel(context),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FnthinkRowLabel(
                keyName: 'fnthink-grant-group-title-$level',
                label: title,
              ),
            ),
            Text(
              '$allowed/${items.length}',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ),
      ),
      FnthinkNote(keyName: 'fnthink-grant-group-desc-$level', text: desc),
      if (expanded)
        for (final row in items) ..._row(l10n, row),
    ];
  }

  List<Widget> _row(AppLocalizations l10n, FnthinkGrantItemRow row) {
    final item = _itemFor(row);
    final problem = grantItemProblem(widget.contract, item);
    final allowed = _checked.contains(item);
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              fnthinkRemoteActionLabel(l10n, row.base),
              style: TextStyle(
                fontSize: 13,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
          CupertinoSwitch(
            key: ValueKey('fnthink-grant-item-${row.base}'),
            value: allowed,
            onChanged: widget.busy || problem != null
                ? null
                : (v) => _setAllowed(row, item, v),
          ),
        ],
      ),
      // 维护者要的「一句影响说明」：短、每行都同一句，不替每一项编一句听上去不同的翻译。
      Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text(
          l10n.fnthinkPeerGrantImpact,
          style: TextStyle(
            fontSize: 11,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      ),
      if (row.needsArgument)
        ..._argumentControls(context, l10n, row, item, problem),
    ];
  }

  List<Widget> _argumentControls(
    BuildContext context,
    AppLocalizations l10n,
    FnthinkGrantItemRow row,
    String item,
    String? problem,
  ) {
    final draft = _draftFor(row.base);
    void edit(void Function() change) => _editArgument(row, change);
    return [
      if (problem != null)
        Text(
          _grantProblemText(l10n, problem),
          key: ValueKey('fnthink-grant-problem-${row.base}'),
          style: const TextStyle(fontSize: 11, color: AppColors.orange),
        ),
      if (row.kind == FnthinkGrantArgumentKind.count ||
          row.kind == FnthinkGrantArgumentKind.keyword)
        SizedBox(
          height: 34,
          child: CupertinoTextField(
            key: ValueKey('fnthink-grant-arg-${row.base}'),
            controller: draft.text,
            keyboardType: row.kind == FnthinkGrantArgumentKind.count
                ? TextInputType.number
                : TextInputType.text,
            placeholder: _argumentHint(row),
            autocorrect: false,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: appCupertinoInputDecoration(context),
            onChanged: (_) => edit(() {}),
          ),
        ),
      if (row.kind == FnthinkGrantArgumentKind.toggle)
        _wantChips(
          l10n,
          'fnthink-grant-arg-${row.base}',
          widget.contract.l3ItemTargetWords,
          draft,
          edit,
        ),
      if (row.kind == FnthinkGrantArgumentKind.channelTarget) ...[
        FnthinkNote(
          keyName: 'fnthink-grant-arg-${row.base}-family-label',
          text: l10n.remoteSendFamilyLabel,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final family in widget.contract.l2ChannelTargetFamilies)
              FnthinkChoiceChip(
                keyName: 'fnthink-grant-arg-${row.base}-family-$family',
                label: channelFamilyName(family),
                selected: draft.family == family,
                onTap: widget.busy
                    ? null
                    : () => edit(() => draft.family = family),
              ),
          ],
        ),
        SizedBox(
          height: 34,
          child: CupertinoTextField(
            key: ValueKey('fnthink-grant-arg-${row.base}-id'),
            controller: draft.text,
            placeholder: l10n.fnthinkPairChannelIdLabel,
            autocorrect: false,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: appCupertinoInputDecoration(context),
            onChanged: (_) => edit(() {}),
          ),
        ),
        _wantChips(
          l10n,
          'fnthink-grant-arg-${row.base}',
          widget.contract.l2ChannelTargetWords,
          draft,
          edit,
        ),
      ],
    ];
  }

  Widget _wantChips(
    AppLocalizations l10n,
    String keyNamePrefix,
    List<String> words,
    _GrantArgumentDraft draft,
    void Function(void Function()) edit,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < words.length; i++)
          FnthinkChoiceChip(
            keyName: '$keyNamePrefix-${words[i]}',
            label: i == 0 ? l10n.remoteSendWantOn : l10n.remoteSendWantOff,
            selected: draft.want == (i == 0),
            onTap: widget.busy ? null : () => edit(() => draft.want = i == 0),
          ),
      ],
    );
  }

  String _argumentHint(FnthinkGrantItemRow row) {
    if (row.kind == FnthinkGrantArgumentKind.count) {
      return '${widget.contract.l2ReportMinItems(row.base) ?? 1}–'
          '${widget.contract.l2ReportMaxItems(row.base) ?? 1}';
    }
    return '${widget.contract.l2ReportMinChars(row.base) ?? 1}–'
        '${widget.contract.l2ReportMaxChars(row.base) ?? 1}';
  }
}

/// 把 `grantItemProblem` 的机器码翻成给用户看的话。
///
/// 那些 `item-argument-required:*` / `bad-channel-argument:*` 等是内部契约拒绝码，
/// 不是文案；空参数时每个要参数的行都会命中，直接画出来就是屏幕上的一串英文机器词
/// （2026-12-19 生产设备 L2 权限页复现）。
String _grantProblemText(AppLocalizations l10n, String problem) {
  if (problem.startsWith('item-argument-required:') ||
      problem.startsWith('bad-channel-argument:') ||
      problem.startsWith('unknown-target-word:')) {
    return l10n.fnthinkPeerGrantArgumentRequired;
  }
  return l10n.fnthinkPeerGrantArgumentInvalid;
}

/// 一个「要参数」的项填到哪儿了（编辑器私有草稿，不是协议类型）。
///
/// 不拼带分隔符的整串：拼串的作者只有 `grantItemWire`（以及两种形状自己的
/// `buildChannelArgument` / L3 目标词）。界面只交出"选了哪一族、填了什么、要哪一档"。
class _GrantArgumentDraft {
  final TextEditingController text = TextEditingController();
  String? family;
  bool? want;

  String argumentFor(FnthinkContract contract, FnthinkGrantArgumentKind kind) =>
      switch (kind) {
        FnthinkGrantArgumentKind.none => '',
        FnthinkGrantArgumentKind.count ||
        FnthinkGrantArgumentKind.keyword => text.text.trim(),
        FnthinkGrantArgumentKind.toggle =>
          want == null ? '' : _targetWord(contract, want!),
        FnthinkGrantArgumentKind.channelTarget =>
          want == null
              ? ''
              : buildChannelArgument(
                  contract,
                  family: family ?? contract.l2ChannelTargetFamilies.first,
                  id: text.text.trim(),
                  enabled: want!,
                ),
      };

  static String _targetWord(FnthinkContract contract, bool wanted) {
    final words = contract.l3ItemTargetWords;
    return wanted ? words.first : words[1];
  }

  void dispose() => text.dispose();
}
