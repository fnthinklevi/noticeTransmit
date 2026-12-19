import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../l10n/app_localizations.dart';
import '../services/installed_apps_service.dart';
import '../theme/app_colors.dart';
import 'app_text_selection_menu.dart';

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

class _AppPickBodyState extends State<AppPickBody> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _apps = [];
  bool _showSystem = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_apps.isNotEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final svc = GetIt.instance<InstalledAppsService>();
      var list = await svc.loadCached();
      if (list.isEmpty) list = await svc.load();
      _apps = list;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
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

    return _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(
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
                child: ListView.builder(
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
          );
  }
}
