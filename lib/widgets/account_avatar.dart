import 'dart:async';
import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';

import '../services/fnthink_account_service.dart';
import '../theme/app_colors.dart';

/// 用户名首字母（按 Unicode 码点取第一枚并大写）；空用户名回退 `?`。
String accountAvatarInitial(String username) {
  final trimmed = username.trim();
  if (trimmed.isEmpty) return '?';
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

/// 按用户名稳定哈希到 [AppColors.avatarPalette] 的某一格。
int accountAvatarPaletteIndex(String username) {
  var hash = 0;
  for (final code in username.trim().codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return hash % AppColors.avatarPalette.length;
}

/// 账号头像展示件（更多页账号主卡与账号页共用）：
/// 本地缓存文件存在时显示图片；否则显示用户名首字母圆底（按用户名稳定取色）。
/// 只读本地缓存，不直接发网络请求；缺失时向服务层要一次异步补齐。
class AccountAvatar extends StatefulWidget {
  const AccountAvatar({
    super.key,
    required this.service,
    required this.username,
    this.size = 64,
  });

  final FnthinkAccountService? service;
  final String username;
  final double size;

  @override
  State<AccountAvatar> createState() => _AccountAvatarState();
}

class _AccountAvatarState extends State<AccountAvatar> {
  File? _file;
  String? _attemptedKey;

  @override
  void initState() {
    super.initState();
    widget.service?.addListener(_onServiceChanged);
    _syncFromService();
  }

  @override
  void didUpdateWidget(covariant AccountAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service) {
      oldWidget.service?.removeListener(_onServiceChanged);
      widget.service?.addListener(_onServiceChanged);
      _attemptedKey = null;
    }
    _syncFromService();
  }

  @override
  void dispose() {
    widget.service?.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (!mounted) return;
    _syncFromService();
    setState(() {});
  }

  void _syncFromService() {
    final service = widget.service;
    final account = service?.account;
    if (service == null || account == null || !account.hasAvatar) {
      _file = null;
      _attemptedKey = null;
      return;
    }
    final key = _avatarKey(service, account);
    final cached = service.cachedAvatarFile;
    if (cached != null) {
      _file = cached;
      _attemptedKey = key;
      return;
    }
    if (_file != null && _attemptedKey != key) _file = null;
    if (_attemptedKey != key) {
      _attemptedKey = key;
      unawaited(_loadFor(service, key));
    }
  }

  String _avatarKey(
    FnthinkAccountService service,
    FnthinkAccountInfo account,
  ) => '${service.site.name}|${account.id}|${account.avatarVersion}';

  Future<void> _loadFor(FnthinkAccountService service, String key) async {
    File? file;
    try {
      file = await service.loadCachedAvatarFile();
    } catch (_) {
      file = null;
    }
    if (!mounted || widget.service != service) return;
    final account = service.account;
    if (account == null || _avatarKey(service, account) != key) return;
    setState(() {
      _file = file;
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file != null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: ClipOval(
          child: Image.file(
            file,
            key: ValueKey('account-avatar-image-${file.path}'),
            width: widget.size,
            height: widget.size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) =>
                _buildFallback(context),
          ),
        ),
      );
    }
    return _buildFallback(context);
  }

  Widget _buildFallback(BuildContext context) {
    final index = accountAvatarPaletteIndex(widget.username);
    return Container(
      key: const ValueKey('account-avatar-fallback'),
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.avatarPalette[index],
      ),
      child: Text(
        accountAvatarInitial(widget.username),
        style: TextStyle(
          fontSize: widget.size * 0.4,
          fontWeight: FontWeight.w600,
          color: AppColors.onAccent,
        ),
      ),
    );
  }
}
