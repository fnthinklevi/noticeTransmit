import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../services/installed_apps_service.dart';
import '../theme/app_colors.dart';
import 'app_permission_prompt.dart';
import 'app_text_selection_menu.dart';
import 'ios_dialog_actions.dart';

/// 应用选择器正文：搜索框 + 「显示系统应用」开关 + 已安装应用列表。
///
/// 规则测试器（选应用）与幻念接收页（选门铃应用）共用这一份，避免两处各画一遍。
/// 打开方式统一用 `IosDialogActions.showExplainer<Map<String, dynamic>>`
/// （标题 / 取消 / 高度 420 由外壳负责）；选中一行 `Navigator.pop(context, a)`。
class AppPickBody extends StatefulWidget {
  const AppPickBody({super.key});

  @override
  State<AppPickBody> createState() => _AppPickBodyState();
}

class _AppPickBodyState extends State<AppPickBody> with WidgetsBindingObserver {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _apps = [];
  bool _showSystem = false;
  bool _loading = true;
  bool _hasPermission = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 用户点「授予权限」跳系统设置后返回，重新问一次权限并加载。
    if (state == AppLifecycleState.resumed && !_hasPermission) _load();
  }

  Future<void> _load() async {
    if (_apps.isNotEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final svc = GetIt.instance<InstalledAppsService>();
      final allowed = await svc.canQueryPackages();
      if (!allowed) {
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _loading = false;
          });
        }
        return;
      }
      var list = await svc.loadCached();
      if (list.isEmpty) list = await svc.load();
      if (!mounted) return;
      setState(() {
        _apps = list;
        // 与筛选页同一判据：一条都读不到按"权限未放行"处理，而不是说设备没装应用。
        _hasPermission = list.isNotEmpty;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _apps = [];
          _hasPermission = true; // 异常另有空态，不误报权限问题
          _loading = false;
        });
      }
    }
  }

  Future<void> _requestPermission() async {
    final l10n = AppLocalizations.of(context);
    final allowed = await IosDialogActions.showPermissionGuide(
      context,
      icon: Icons.apps,
      title: l10n.appListPermTitle,
      message: l10n.appListPermMsg,
      rejectText: l10n.reject,
      allowText: l10n.allow,
    );
    if (!allowed) return;
    try {
      await GetIt.instance<InstalledAppsService>().requestQueryAllPackages();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final q = _search.text.trim().toLowerCase();
    final filtered = _apps.where((a) {
      if (!_showSystem && (a['isSystemApp'] as bool? ?? false)) return false;
      if (q.isEmpty) return true;
      final name = (a['appName'] as String? ?? '').toLowerCase();
      final pkg = (a['packageName'] as String? ?? '').toLowerCase();
      return name.contains(q) || pkg.contains(q);
    }).toList();

    if (_loading) return const Center(child: CircularProgressIndicator());
    if (!_hasPermission) {
      return Material(
        type: MaterialType.transparency,
        child: AppPermissionPrompt(
          onTap: _requestPermission,
          message: '${l10n.ruleAppNoPermission}\n${l10n.appListPermGuideTitle}',
        ),
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          TextField(
            contextMenuBuilder: AppTextSelectionMenu.editableText,
            controller: _search,
            style: TextStyle(
              fontSize: 14,
              color: AppColors.primaryLabel(context),
            ),
            decoration: InputDecoration(
              hintText: l10n.searchAppHint,
              hintStyle: TextStyle(
                fontSize: 13,
                color: AppColors.secondaryLabel(context),
              ),
              prefixIcon: const Icon(Icons.search, size: 20),
              filled: true,
              fillColor: AppColors.inputBg(context),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: AppColors.separator(context)),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.showSystemApps,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ),
              CupertinoSwitch(
                value: _showSystem,
                activeTrackColor: AppColors.systemGreen(context),
                onChanged: (v) => setState(() => _showSystem = v),
              ),
            ],
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      l10n.noAppsFound,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final a = filtered[i];
                      return ListTile(
                        dense: true,
                        title: Text(
                          a['appName'] as String? ?? '',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.primaryLabel(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          a['packageName'] as String? ?? '',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.secondaryLabel(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.pop(context, a),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
