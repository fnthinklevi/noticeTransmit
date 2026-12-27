import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../pages/account_page.dart';
import '../services/fnthink_account_service.dart';
import '../theme/app_colors.dart';
import 'account_avatar.dart';
import 'app_card_style.dart';
import 'app_page_route.dart';

/// 更多页顶部账号主卡：头像在上、账号名在下（或未登录引导），整卡进入账号页。
///
/// 只局部监听 [FnthinkAccountService]；未注册服务（如部分单页测试）时按未登录态渲染。
class MoreAccountCard extends StatefulWidget {
  const MoreAccountCard({
    super.key,
    this.accountService,
    this.onOpenAccount,
    this.tabActive = true,
  });

  /// 测试注入；生产从 GetIt 解析（可缺省）。
  final FnthinkAccountService? accountService;

  /// 打开账号页的动作；返回后主卡会刷新一次账号与头像。
  final Future<void> Function()? onOpenAccount;

  /// 当前「更多」tab 是否处于选中可见态。主页 PageView 开了 KeepAlive，
  /// 切到其他 tab 再切回来时组件不会重建，靠 `false → true` 补一次账号与头像刷新。
  final bool tabActive;

  @override
  State<MoreAccountCard> createState() => _MoreAccountCardState();
}

class _MoreAccountCardState extends State<MoreAccountCard> {
  FnthinkAccountService? _service;

  @override
  void initState() {
    super.initState();
    _attachService();
    unawaited(_bootstrap());
  }

  @override
  void didUpdateWidget(covariant MoreAccountCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountService != widget.accountService) {
      _service?.removeListener(_onServiceChanged);
      _attachService();
      unawaited(_bootstrap());
    } else if (!oldWidget.tabActive && widget.tabActive) {
      unawaited(_bootstrap());
    }
  }

  @override
  void dispose() {
    _service?.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _attachService() {
    final injected = widget.accountService;
    if (injected != null) {
      _service = injected;
    } else if (GetIt.instance.isRegistered<FnthinkAccountService>()) {
      _service = GetIt.instance<FnthinkAccountService>();
    } else {
      _service = null;
    }
    _service?.addListener(_onServiceChanged);
  }

  void _onServiceChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _bootstrap() async {
    final service = _service;
    if (service == null) return;
    try {
      await service.init();
      if (service.isLoggedIn) {
        await service.refreshAccountAndAvatar();
      }
    } catch (_) {
      // 会话读取/弱网刷新失败不影响卡片展示，保留旧缓存或未登录态。
    }
  }

  Future<void> _openAccount() async {
    final callback = widget.onOpenAccount;
    if (callback != null) {
      await callback();
    } else if (mounted) {
      await Navigator.of(context)
          .push(AppPageRoute(builder: (_) => const AccountPage()));
    }
    if (!mounted) return;
    final service = _service;
    if (service != null && service.isLoggedIn) {
      unawaited(service.refreshAccountAndAvatar());
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    if (service == null) {
      return _buildShell(context, _buildGuest(context));
    }
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final account = service.account;
        if (account == null) return _buildShell(context, _buildGuest(context));
        return _buildShell(context, _buildLoggedIn(context, service, account));
      },
    );
  }

  Widget _buildShell(BuildContext context, Widget child) {
    return Container(
      key: const ValueKey('more-account-hero'),
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        borderRadius: BorderRadius.circular(12),
        boxShadow: appCardShadows(context),
        border: Border.all(color: AppColors.separator(context)),
      ),
      child: InkWell(
        key: const ValueKey('more-account-hero-tap'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_openAccount()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: child,
        ),
      ),
    );
  }

  Widget _buildLoggedIn(
    BuildContext context,
    FnthinkAccountService service,
    FnthinkAccountInfo account,
  ) {
    final l10n = AppLocalizations.of(context);
    final bound = service.binding != null;
    return Stack(
      children: [
        SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AccountAvatar(
                key: const ValueKey('more-account-avatar'),
                service: service,
                username: account.username,
                size: 88,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      account.username,
                      key: const ValueKey('more-account-username'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryLabel(context),
                      ),
                    ),
                  ),
                  if (bound) ...[
                    const SizedBox(width: 8),
                    _buildBoundPill(context, l10n),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                account.email,
                key: const ValueKey('more-account-email'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: Icon(
            Icons.chevron_right,
            key: const ValueKey('more-account-chevron'),
            size: 20,
            color: AppColors.tertiaryLabel(context),
          ),
        ),
      ],
    );
  }

  Widget _buildBoundPill(BuildContext context, AppLocalizations l10n) {
    final green = AppColors.systemGreen(context);
    return Container(
      key: const ValueKey('more-account-bound-pill'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: green.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: green),
          ),
          const SizedBox(width: 4),
          Text(
            l10n.moreAccountBoundBadge,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: green,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuest(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            key: const ValueKey('more-account-guest-icon'),
            width: 88,
            height: 88,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.systemGray(context).withValues(alpha: 0.18),
            ),
            child: Icon(
              Icons.person_outline,
              size: 40,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.accountLoginTitle,
            key: const ValueKey('more-account-guest-title'),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AppColors.primaryLabel(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.moreAccountGuestSubtitle,
            key: const ValueKey('more-account-guest-subtitle'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}
