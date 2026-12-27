import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/fnthink_account_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_info_note_box.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/ios_dialog_actions.dart';

/// 「自定义站点」设置页：填写自部署账号站点地址，保存并启用 / 修改 / 停用。
///
/// 保存成功后 `pop(true)`，由 [AccountPage] 重新同步站点卡片与登录态。
class AccountCustomSitePage extends StatefulWidget {
  const AccountCustomSitePage({super.key, required this.service});

  final FnthinkAccountService service;

  @override
  State<AccountCustomSitePage> createState() => _AccountCustomSitePageState();
}

class _AccountCustomSitePageState extends State<AccountCustomSitePage> {
  late final TextEditingController _urlController;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: widget.service.customSiteUrl ?? '',
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final normalized = FnthinkAccountService.normalizeCustomSiteUrl(
      _urlController.text,
    );
    if (normalized == null) {
      setState(() => _error = l10n.accountCustomSiteErrorInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.configureCustomSite(normalized);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            e is FnthinkAccountException && e.code == 'invalid_custom_site_url'
            ? l10n.accountCustomSiteErrorInvalid
            : l10n.accountErrorGeneric(
                e is FnthinkAccountException ? e.code : 'unknown',
              );
      });
    }
  }

  Future<void> _confirmDisable() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.accountCustomSiteDisableConfirmTitle,
      message: l10n.accountCustomSiteDisableConfirmBody,
      confirmText: l10n.accountCustomSiteDisable,
      cancelText: l10n.cancel,
    );
    if (!mounted || !ok) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.disableCustomSite();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.accountErrorGeneric(
          e is FnthinkAccountException ? e.code : 'unknown',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    final enabled = widget.service.customSiteEnabled;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(title: Text(l10n.accountCustomSiteTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 40),
        children: [
          FnthinkCard(
            title: l10n.accountCustomSiteUrlLabel,
            children: [
              AppInfoNoteBox(
                key: const ValueKey('account-custom-site-desc'),
                text: l10n.accountCustomSiteDesc,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('account-custom-site-url'),
                controller: _urlController,
                enabled: !_busy,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => unawaited(_submit()),
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.primaryLabel(context),
                ),
                decoration: InputDecoration(
                  hintText: l10n.accountCustomSiteUrlHint,
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: AppColors.secondaryLabel(context),
                  ),
                  filled: true,
                  fillColor: AppColors.inputBg(context),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: AppColors.separator(context)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.blue),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: AppInfoNoteBox(
                    key: const ValueKey('account-custom-site-error'),
                    text: _error!,
                    tone: AppInfoNoteTone.warning,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FnthinkFilledAction(
                  key: const ValueKey('account-custom-site-save'),
                  label: enabled
                      ? l10n.accountCustomSiteUpdate
                      : l10n.accountCustomSiteEnable,
                  onPressed: _busy ? null : () => unawaited(_submit()),
                ),
              ),
              if (enabled) ...[
                const SizedBox(height: 4),
                FnthinkInlineAction(
                  key: const ValueKey('account-custom-site-disable'),
                  label: l10n.accountCustomSiteDisable,
                  tone: FnthinkActionTone.destructive,
                  onPressed: _busy ? null : () => unawaited(_confirmDisable()),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          AppInfoNoteBox(
            key: const ValueKey('account-custom-site-url-note'),
            text: l10n.accountCustomSiteUrlNote,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ],
      ),
    );
  }
}
