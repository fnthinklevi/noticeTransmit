import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/fnthink_card.dart';
import '../services/module_guide.dart';
import '../widgets/module_guide.dart';
import '../widgets/ios_dialog_actions.dart';
import '../widgets/app_text_selection_menu.dart';

class KeywordsPage extends StatefulWidget {
  final List<String> blacklistKeywords;
  final List<String> whitelistKeywords;

  const KeywordsPage({
    super.key,
    required this.blacklistKeywords,
    required this.whitelistKeywords,
  });

  @override
  State<KeywordsPage> createState() => _KeywordsPageState();
}

class _KeywordsPageState extends State<KeywordsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<String> _blacklist;
  late List<String> _whitelist;
  final _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _blacklist = List<String>.from(widget.blacklistKeywords);
    _whitelist = List<String>.from(widget.whitelistKeywords);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _addKeyword() {
    final keyword = _textController.text.trim();
    if (keyword.isEmpty) return;
    setState(() {
      if (_tabController.index == 0) {
        if (!_whitelist.contains(keyword)) {
          _whitelist.add(keyword);
        }
      } else {
        if (!_blacklist.contains(keyword)) {
          _blacklist.add(keyword);
        }
      }
      _textController.clear();
    });
  }

  /// 删除一个关键词。**以前点一下红叉就没了** —— 关键词是过滤规则的实体，
  /// 静默删掉一条黑名单词的表现是"那个应用的通知又开始吵我了"，而用户已经想不起
  /// 自己删过什么（T06：删除一律二次确认）。
  /// 确认框是模态的 ⇒ 期间列表不会被别的手势改动，下标仍然安全。
  Future<void> _removeKeyword(int index) async {
    final l10n = AppLocalizations.of(context);
    final whitelist = _tabController.index == 0;
    final keyword = (whitelist ? _whitelist : _blacklist)[index];
    final confirmed = await IosDialogActions.askConfirm(
      context,
      title: l10n.confirmDelete,
      message: l10n.deleteKeywordConfirm(keyword),
      confirmText: l10n.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      if (_tabController.index == 0) {
        _whitelist.remove(keyword);
      } else {
        _blacklist.remove(keyword);
      }
    });
  }

  void _saveAndBack() {
    Navigator.pop(context, {'whitelist': _whitelist, 'blacklist': _blacklist});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final currentList = _tabController.index == 0 ? _whitelist : _blacklist;
    final isWhitelist = _tabController.index == 0;

    final topInset =
        kToolbarHeight + kTextTabBarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: Text(
          l10n.keywordTitle,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        bottom: TabBar(
          controller: _tabController,
          onTap: (_) => setState(() {}),
          labelColor: AppColors.blue,
          unselectedLabelColor: AppColors.secondaryLabel(context),
          indicatorColor: AppColors.blue,
          labelStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          tabs: [
            Tab(text: l10n.keywordWhitelist),
            Tab(text: l10n.keywordBlacklist),
          ],
        ),
        actions: [
          const ModuleGuideAction(topic: ModuleGuideTopic.keywords),
          FnthinkInlineAction(label: l10n.save, onPressed: _saveAndBack),
        ],
      ),
      // 整页走 CustomScrollView：软键盘弹出后小屏（如 1080×1920 的 API 36 AVD）
      // 只剩 ~400dp 高，固定头部 + 输入框 + 说明会顶满并 RenderFlex overflow；
      // 头部与列表一起滚动，键盘开着也能滚到列表/输入框，不再挤压溢出。
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                SizedBox(height: topInset),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: ModuleGuideBanner(topic: ModuleGuideTopic.keywords),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.separator(context),
                            ),
                          ),
                          child: TextField(
                            contextMenuBuilder:
                                AppTextSelectionMenu.editableText,
                            controller: _textController,
                            decoration: InputDecoration(
                              hintText: isWhitelist
                                  ? l10n.keywordWhitelistHint
                                  : l10n.keywordBlacklistHint,
                              hintStyle: TextStyle(
                                color: AppColors.secondaryLabel(context),
                                fontSize: 15,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            style: TextStyle(
                              color: AppColors.primaryLabel(context),
                              fontSize: 15,
                            ),
                            onSubmitted: (_) => _addKeyword(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          onPressed: _addKeyword,
                          icon: const Icon(Icons.add, size: 18),
                          label: Text(
                            l10n.add,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.blue,
                            foregroundColor: AppColors.onAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isWhitelist
                          ? AppColors.green.withValues(alpha: 0.1)
                          : AppColors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            (isWhitelist ? AppColors.green : AppColors.orange)
                                .withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          isWhitelist ? Icons.check_circle : Icons.info_outline,
                          color: isWhitelist
                              ? AppColors.green
                              : AppColors.orange,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isWhitelist
                                ? l10n.keywordWhitelistDesc
                                : l10n.keywordBlacklistDesc,
                            style: TextStyle(
                              fontSize: 13,
                              color: isWhitelist
                                  ? AppColors.green
                                  : AppColors.orange,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          if (currentList.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  isWhitelist
                      ? l10n.keywordWhitelistEmpty
                      : l10n.keywordBlacklistEmpty,
                  style: TextStyle(
                    color: AppColors.secondaryLabel(context),
                    fontSize: 15,
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: currentList.length,
                separatorBuilder: (_, _) => Padding(
                  padding: const EdgeInsets.only(left: 56),
                  child: Divider(
                    height: 0.5,
                    thickness: 0.5,
                    color: AppColors.separator(context),
                  ),
                ),
                itemBuilder: (context, index) {
                  return Container(
                    decoration: BoxDecoration(
                      color: AppColors.cardBg(context),
                      borderRadius: BorderRadius.only(
                        topLeft: index == 0
                            ? const Radius.circular(12)
                            : Radius.zero,
                        topRight: index == 0
                            ? const Radius.circular(12)
                            : Radius.zero,
                        bottomLeft: index == currentList.length - 1
                            ? const Radius.circular(12)
                            : Radius.zero,
                        bottomRight: index == currentList.length - 1
                            ? const Radius.circular(12)
                            : Radius.zero,
                      ),
                    ),
                    child: ListTile(
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isWhitelist
                              ? AppColors.green.withValues(alpha: 0.12)
                              : AppColors.orange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isWhitelist ? Icons.check : Icons.block,
                          color: isWhitelist
                              ? AppColors.green
                              : AppColors.orange,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        currentList[index],
                        style: TextStyle(
                          fontSize: 15,
                          color: AppColors.primaryLabel(context),
                        ),
                      ),
                      trailing: GestureDetector(
                        onTap: () => _removeKeyword(index),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppColors.red.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: const Icon(
                            Icons.close,
                            color: AppColors.red,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
      ),
    );
  }
}
