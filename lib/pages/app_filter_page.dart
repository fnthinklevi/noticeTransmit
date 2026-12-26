import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../services/app_quick_select.dart';
import '../services/installed_apps_service.dart';
import '../services/module_guide.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_card_style.dart';
import '../theme/app_colors.dart';
import '../widgets/app_permission_prompt.dart';
import '../widgets/app_quick_select_bar.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/module_guide.dart';
import '../widgets/app_text_selection_menu.dart';

import 'package:notice_transmit/widgets/ios_dialog_actions.dart';

/// 应用列表条目：组头（已选/未选分组标题）或应用行
class _AppListItem {
  final String? header;
  final Map<String, dynamic>? app;
  final bool isFirstInGroup;
  final bool isLastInGroup;

  const _AppListItem.header(this.header)
    : app = null,
      isFirstInGroup = false,
      isLastInGroup = false;

  const _AppListItem.app(
    this.app, {
    required this.isFirstInGroup,
    required this.isLastInGroup,
  }) : header = null;
}

class AppFilterPage extends StatefulWidget {
  final List<Map<String, dynamic>> installedApps;
  final List<String> enabledPackages;
  final String initialMode; // 'allow' = 通知应用；'block' = 不通知应用

  const AppFilterPage({
    super.key,
    required this.installedApps,
    required this.enabledPackages,
    this.initialMode = 'allow',
  });

  @override
  State<AppFilterPage> createState() => _AppFilterPageState();
}

class _AppFilterPageState extends State<AppFilterPage>
    with WidgetsBindingObserver {
  /// 应用清单读取走服务层（原生方法名不下沉到 widget 层）
  InstalledAppsService get _apps => GetIt.instance<InstalledAppsService>();

  List<Map<String, dynamic>> _allApps = [];
  List<Map<String, dynamic>> _filteredApps = [];
  Set<String> _selectedPackages = {};
  String _selectedMode = 'allow';
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _refreshing = false;
  bool _showSystemApps = false;
  bool _hasPermission = true;
  // 权限提醒弹窗每次进入页面只弹一次：从系统设置返回（resumed 重查）不再弹
  bool _permissionDialogShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedMode = widget.initialMode == 'block' ? 'block' : 'allow';
    _selectedPackages = Set<String>.from(widget.enabledPackages);
    _initLoad();
    _searchController.addListener(_filterApps);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _initLoad();
    }
  }

  Future<void> _initLoad() async {
    setState(() => _loading = true);

    final hasPermission = await _checkPermission();
    if (!mounted) return;
    setState(() {
      _hasPermission = hasPermission;
    });

    if (hasPermission) {
      // 先立刻展示之前缓存的应用列表，再后台静默刷新一次（动态更新差异部分）
      await _loadCachedApps();
      _refreshAppsSilently();
    } else if (!_permissionDialogShown) {
      // 无权限：先弹窗提醒，用户拒绝则仅在列表区域显示提示文案
      _permissionDialogShown = true;
      _showPermissionDialog();
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// `canQueryAllPackages` 的原生语义是「允许去枚举」，不是「已授予」：
  /// 只有拿到明确拒绝信号才返回 false。取不到结果时**按不允许处理**——
  /// 旧写法是 `?? true` / catch 也 return true，等于第二个 fail-open：
  /// 用户在系统里拒了权限，页面照样去扫描并展示结果。
  Future<bool> _checkPermission() => _apps.canQueryPackages();

  /// 无权限进入页面时的提醒弹窗：允许 → 跳系统设置申请；拒绝 → 仅显示提示文案
  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final allowed = await IosDialogActions.showPermissionGuide(
      context,
      icon: Icons.apps,
      title: l10n.appListPermTitle,
      message: l10n.appListPermMsg,
      rejectText: l10n.reject,
      allowText: l10n.allow,
    );
    if (allowed) {
      _apps.requestQueryAllPackages();
    }
  }

  Future<void> _loadCachedApps() async {
    final cached = await _apps.loadCached();
    if (!mounted) return;
    if (cached.isNotEmpty) {
      setState(() {
        _allApps = cached;
        _filterApps();
      });
    }
  }

  /// 后台静默刷新：进入页面（已授权）时自动执行一次，读取全量应用列表并
  /// 动态更新与缓存的差异部分（原生端同时更新缓存）。失败时保留已展示的缓存。
  /// 不传 force：原生端在缓存新鲜时会直接复用缓存，避免每次进页面都全量扫描。
  Future<void> _refreshAppsSilently() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final newApps = await _apps.load();
      if (!mounted) return;
      setState(() {
        _allApps = newApps;
        // 空结果 = 原生判定不可读（明确拒绝，或枚举被 ROM 过滤成 0 条）。
        // 此时必须退回引导态，而不是显示"没有找到应用"——后者会让用户以为设备真的没装应用，
        // 也掩盖了"权限被拒"这件需要用户去系统设置里改的事。
        _hasPermission = newApps.isNotEmpty;
        _filterApps();
      });
    } catch (e) {
      debugPrint('后台刷新应用列表失败: $e');
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _manualRefreshApps() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);

    try {
      // 用户主动下拉刷新 → force=true 绕过缓存，强制重新扫描已安装应用
      final newApps = await _apps.load(force: true);
      if (!mounted) return;

      setState(() {
        _allApps = newApps;
        // 与 _refreshAppsSilently 同一条判据：空结果按"不可读"退回引导态
        _hasPermission = newApps.isNotEmpty;
        _filterApps();
      });
    } catch (e) {
      debugPrint('刷新应用列表失败: $e');
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.refreshFailed(e.toString()))),
        );
      }
    } finally {
      setState(() => _refreshing = false);
    }
  }

  void _filterApps() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredApps = _allApps.where((app) {
        if (!_showSystemApps && (app['isSystemApp'] as bool? ?? false)) {
          return false;
        }
        if (query.isEmpty) return true;
        final name = (app['appName'] as String? ?? '').toLowerCase();
        final pkg = (app['packageName'] as String? ?? '').toLowerCase();
        return name.contains(query) || pkg.contains(query);
      }).toList();
    });
  }

  void _togglePackage(String packageName, bool selected) {
    setState(() {
      if (selected) {
        _selectedPackages.add(packageName);
      } else {
        _selectedPackages.remove(packageName);
      }
    });
  }

  void _selectAll(bool selected) {
    setState(() {
      if (selected) {
        for (final app in _filteredApps) {
          _selectedPackages.add(app['packageName'] as String);
        }
      } else {
        for (final app in _filteredApps) {
          _selectedPackages.remove(app['packageName'] as String);
        }
      }
    });
  }

  void _clearAll() {
    setState(() {
      _selectedPackages.clear();
    });
  }

  void _invertSelection() {
    setState(() {
      for (final app in _filteredApps) {
        final packageName = app['packageName'] as String;
        if (_selectedPackages.contains(packageName)) {
          _selectedPackages.remove(packageName);
        } else {
          _selectedPackages.add(packageName);
        }
      }
    });
  }

  void _saveAndBack() {
    Navigator.pop(context, {
      'mode': _selectedMode,
      'packages': _selectedPackages.toList(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: Text(
          l10n.appFilter,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: [
          const ModuleGuideAction(topic: ModuleGuideTopic.appFilter),
          IconButton(
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.blue,
                    ),
                  )
                : const Icon(Icons.refresh, color: AppColors.blue),
            onPressed: _refreshing ? null : _manualRefreshApps,
            tooltip: l10n.refreshAppList,
          ),
          // T153 片6：与派生页（`remote_trigger_filter_page`）同一枚形状 ——
          // 两页的「完成」是同一个人在同一位置的同一个动作，不该一页裸文字、一页公共件。
          FnthinkInlineAction(
            key: const ValueKey('app-filter-done'),
            label: l10n.done,
            onPressed: _saveAndBack,
          ),
        ],
      ),
      body: _buildAppListView(l10n),
    );
  }

  String _infoText(AppLocalizations l10n) {
    if (_selectedMode == 'block') {
      return _selectedPackages.isEmpty
          ? l10n.appFilterBlockModeInfo
          : l10n.appFilterBlockModeSelected(_selectedPackages.length);
    }
    return _selectedPackages.isEmpty
        ? l10n.appFilterAllowModeInfo
        : l10n.appFilterAllowModeSelected(_selectedPackages.length);
  }

  Widget _buildModeToggle(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.inputBg(context),
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            _buildModeChip(
              icon: Icons.notifications_active,
              label: l10n.filterNotifyApps,
              mode: 'allow',
            ),
            const SizedBox(width: 4),
            _buildModeChip(
              icon: Icons.notifications_off,
              label: l10n.filterBlockApps,
              mode: 'block',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeChip({
    required IconData icon,
    required String label,
    required String mode,
  }) {
    final selected = _selectedMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedMode = mode),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.cardBg(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: AppColors.shadowSoft,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? AppColors.blue
                    : AppColors.secondaryLabel(context),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  color: selected
                      ? AppColors.blue
                      : AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// T209：这一页装着的应用里，快速选择目录各组的命中（值用设备原始包名）。
  ///
  /// 跟着**当前筛选结果**走（与全选/清空/反选同一个集合）：搜「微信」时只剩「通讯」
  /// 那一枚，点了也只作用于屏上那几条 —— 与按目录整组撒网是两种动作，别混。
  Map<AppQuickGroup, List<String>> _quickGroups() => appQuickGroupsOfInstalled(
    _filteredApps.map((a) => a['packageName']?.toString() ?? '').toList(),
  );

  bool _quickGroupApplied(List<String> packages) =>
      packages.isNotEmpty && packages.every(_selectedPackages.contains);

  /// 点一下整组：已全选 ⇒ 整组取消；否则整组加入选中。
  ///
  /// ⚠ 两种模式（允许/阻止）都只是"往选中集里加"：选中集在各模式下的**含义**由本页
  /// 自己的 `mode` 决定，这里不按 mode 分支 —— 在公共件里分支就会把 allow 变成反向选择。
  void _toggleQuickGroup(AppQuickGroup group, List<String> packages) {
    final applied = _quickGroupApplied(packages);
    setState(() {
      if (applied) {
        _selectedPackages.removeAll(packages);
      } else {
        _selectedPackages.addAll(packages);
      }
    });
  }

  Widget _buildAppListView(AppLocalizations l10n) {
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    final quickGroups = _quickGroups();
    return Column(
      children: [
        SizedBox(height: topInset),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: ModuleGuideBanner(topic: ModuleGuideTopic.appFilter),
        ),
        _buildModeToggle(l10n),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.inputBg(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.search,
                  color: AppColors.secondaryLabel(context),
                  size: 20,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    contextMenuBuilder: AppTextSelectionMenu.editableText,
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: l10n.searchAppHint,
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
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.cardBg(context),
              boxShadow: appCardShadows(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Text(
                        l10n.showSystemApps,
                        style: TextStyle(
                          fontSize: 15,
                          color: AppColors.primaryLabel(context),
                        ),
                      ),
                      const Spacer(),
                      CupertinoSwitch(
                        value: _showSystemApps,
                        onChanged: (v) {
                          setState(() {
                            _showSystemApps = v;
                            _filterApps();
                          });
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Divider(
                    height: 0.5,
                    thickness: 0.5,
                    color: AppColors.separator(context),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _selectAll(true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.blue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            l10n.selectAll,
                            style: const TextStyle(
                              color: AppColors.blue,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _clearAll,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryLabel(context)
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            l10n.deselectAll,
                            style: TextStyle(
                              color: AppColors.secondaryLabel(context),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _invertSelection,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryLabel(context)
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            l10n.invertSelection,
                            style: TextStyle(
                              color: AppColors.secondaryLabel(context),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        l10n.selectedCount(_selectedPackages.length),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (quickGroups.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AppQuickSelectBar(
                        keyPrefix: 'app-filter-quick',
                        groups: quickGroups,
                        isApplied: (group) =>
                            _quickGroupApplied(quickGroups[group] ?? const []),
                        onToggle: _toggleQuickGroup,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: AppColors.blue, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _infoText(l10n),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.blue,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: !_hasPermission
              ? AppPermissionPrompt(onTap: _apps.requestQueryAllPackages)
              : _loading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.blue),
                )
              : _filteredApps.isEmpty
              ? Center(
                  child: Text(
                    l10n.noAppsFound,
                    style: TextStyle(color: AppColors.secondaryLabel(context)),
                  ),
                )
              : _buildAppList(l10n),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// 应用列表：有选中应用时按「已选（置顶）/未选」分组，未做选择时保持平铺
  Widget _buildAppList(AppLocalizations l10n) {
    final items = _buildAppListItems(l10n);
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final header = item.header;
        if (header != null) {
          return Padding(
            padding: const EdgeInsets.only(left: 4, top: 8, bottom: 6),
            child: Text(
              header,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          );
        }
        final app = item.app!;
        final packageName = app['packageName'] as String;
        final appName = app['appName'] as String;
        final isSelected = _selectedPackages.contains(packageName);
        // 分割线只出现在同组相邻应用行之间
        final showDivider = index > 0 && items[index - 1].app != null;
        return Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.only(
              topLeft: item.isFirstInGroup
                  ? const Radius.circular(12)
                  : Radius.zero,
              topRight: item.isFirstInGroup
                  ? const Radius.circular(12)
                  : Radius.zero,
              bottomLeft: item.isLastInGroup
                  ? const Radius.circular(12)
                  : Radius.zero,
              bottomRight: item.isLastInGroup
                  ? const Radius.circular(12)
                  : Radius.zero,
            ),
          ),
          child: Column(
            children: [
              if (showDivider)
                Padding(
                  padding: const EdgeInsets.only(left: 60),
                  child: Divider(
                    height: 0.5,
                    thickness: 0.5,
                    color: AppColors.separator(context),
                  ),
                ),
              // 透明 Material：让 ListTile 的水波纹绘制在背景色之上（调试断言要求）
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.android,
                      color: AppColors.blue,
                      size: 22,
                    ),
                  ),
                  title: Text(
                    appName,
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.primaryLabel(context),
                    ),
                  ),
                  subtitle: Text(
                    packageName,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                  trailing: Icon(
                    isSelected ? Icons.check_circle : Icons.circle_outlined,
                    color: isSelected
                        ? AppColors.green
                        : AppColors.tertiaryLabel(context),
                    size: 24,
                  ),
                  onTap: () => _togglePackage(packageName, !isSelected),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建列表条目：已选应用置顶为「已选」组，其余为「未选」组；
  /// 组内保持 _filteredApps 的字母序；某组在当前过滤结果中为空则不显示其组头
  List<_AppListItem> _buildAppListItems(AppLocalizations l10n) {
    final items = <_AppListItem>[];
    void addApps(List<Map<String, dynamic>> apps) {
      for (var i = 0; i < apps.length; i++) {
        items.add(
          _AppListItem.app(
            apps[i],
            isFirstInGroup: i == 0,
            isLastInGroup: i == apps.length - 1,
          ),
        );
      }
    }

    // 未做任何选择时不显示已选/未选分组
    if (_selectedPackages.isEmpty) {
      addApps(_filteredApps);
      return items;
    }
    final selectedApps = _filteredApps
        .where((a) => _selectedPackages.contains(a['packageName'] as String))
        .toList();
    final unselectedApps = _filteredApps
        .where((a) => !_selectedPackages.contains(a['packageName'] as String))
        .toList();
    // B68：分组标题与顶部 chip 必须是同一件事的两个视图 —— chip 报的是真实选中集合
    // （`_selectedPackages.length`），标题却只数得到「经系统应用开关 / 搜索过滤后可见的行」。
    // 两数不等时（选中项里有被隐藏的，如「网络共享服务」「计步器」这两个系统应用）标题写成
    // 「已选择 3 / 共 5」，让读的人知道下面少的那两行去哪了，而不是对着一屏两句话自己猜。
    if (_selectedPackages.isNotEmpty) {
      final selectedHeader = selectedApps.length == _selectedPackages.length
          ? l10n.selectedCount(selectedApps.length)
          : l10n.selectedCountTotal(
              selectedApps.length,
              _selectedPackages.length,
            );
      items.add(_AppListItem.header(selectedHeader));
      addApps(selectedApps);
    }
    if (unselectedApps.isNotEmpty) {
      items.add(
        _AppListItem.header(l10n.unselectedCount(unselectedApps.length)),
      );
      addApps(unselectedApps);
    }
    return items;
  }
}
