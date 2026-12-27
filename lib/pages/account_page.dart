import 'dart:async';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/avatar_image_processor.dart';
import '../services/fnthink_account_phase3.dart';
import '../services/fnthink_account_service.dart';
import '../theme/app_colors.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_glass.dart';
import '../widgets/app_info_note_box.dart';
import '../widgets/app_page_route.dart';
import '../widgets/fnthink_card.dart';
import '../widgets/ios_dialog_actions.dart';
import 'account_custom_site_page.dart';
import 'fnthink_account_captcha_page.dart';
import 'fnthink_account_scan_page.dart';

enum _AccountView { login, twoFactor, forgot }

/// 「账号与设备」页：按站点（.com / .top）登录、2FA、找回密码、本机绑定与状态上报。
///
/// 账号是可选能力：没登录时这一页只展示登录表单；不登录不影响推送、配对与远程控制。
class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    this.service,
    this.captchaOpener,
    this.scanOpener,
    this.avatarPicker,
  });

  final FnthinkAccountService? service;

  /// 测试注入：返回用户选择的头像原图字节；生产走系统文件选择器。
  final Future<Uint8List?> Function()? avatarPicker;

  /// 测试注入：打开人机验证并返回 token；生产走 [FnthinkAccountCaptchaPage]。
  final Future<String?> Function(BuildContext context, String baseUrl)?
  captchaOpener;

  /// 测试注入：扫码并返回归一化后的地址码；生产走 [FnthinkAccountScanPage]。
  final Future<String?> Function(
    BuildContext context,
    FnthinkAccountService service,
  )?
  scanOpener;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final FnthinkAccountService _service;
  late final TextEditingController _identifierController;
  late final TextEditingController _passwordController;
  late final TextEditingController _twoFactorController;
  late final TextEditingController _forgotEmailController;
  late final TextEditingController _bindAddressController;
  late final TextEditingController _aliasController;

  bool _bootstrapped = false;
  bool _busy = false;
  bool _avatarBusy = false;
  _AccountView _view = _AccountView.login;
  String? _error;
  String? _info;
  String? _accountError;
  String? _avatarInfo;
  String? _bindError;
  String? _bindInfo;
  String? _captchaToken;
  bool _captchaRequired = false;
  String? _pendingChallenge;
  String? _pendingEmail;
  bool _bindStatusVisible = true;
  bool _bindSameAccountL1 = false;
  bool _bindArchiveEnabled = false;
  final TextEditingController _reportIntervalController =
      TextEditingController();
  final FocusNode _reportIntervalFocusNode = FocusNode();
  bool _reportIntervalInMinutes = true;
  bool _intervalBusy = false;
  bool _showConfirmations = false;
  String? _localAddressLabel;
  String? _loadedBindingAddress;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? GetIt.instance<FnthinkAccountService>();
    _identifierController = TextEditingController();
    _passwordController = TextEditingController();
    _twoFactorController = TextEditingController();
    _forgotEmailController = TextEditingController();
    _bindAddressController = TextEditingController();
    _aliasController = TextEditingController();
    _service.addListener(_onServiceChanged);
    _bindStatusVisible = _service.binding?.statusVisible ?? true;
    _bindSameAccountL1 = _service.binding?.sameAccountL1 ?? false;
    _bindArchiveEnabled = _service.binding?.archiveEnabled ?? false;
    _aliasController.text = _service.binding?.alias ?? '';
    _loadedBindingAddress = _service.binding?.addressCode;
    _setReportIntervalField(
      _service.binding?.reportIntervalSec ?? defaultStatusReportIntervalSec,
    );
    unawaited(_bootstrap());
  }

  void _setReportIntervalField(int seconds) {
    final inMinutes = seconds % 60 == 0;
    _reportIntervalInMinutes = inMinutes;
    _reportIntervalController.text = inMinutes
        ? '${seconds ~/ 60}'
        : '$seconds';
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    _identifierController.dispose();
    _passwordController.dispose();
    _twoFactorController.dispose();
    _forgotEmailController.dispose();
    _bindAddressController.dispose();
    _aliasController.dispose();
    _reportIntervalFocusNode.dispose();
    _reportIntervalController.dispose();
    super.dispose();
  }

  void _onServiceChanged() {
    if (!mounted) return;
    final current = _service.binding;
    if (current != null && current.addressCode != _loadedBindingAddress) {
      _loadedBindingAddress = current.addressCode;
      _aliasController.text = current.alias;
      _bindStatusVisible = current.statusVisible;
      _bindSameAccountL1 = current.sameAccountL1;
      _bindArchiveEnabled = current.archiveEnabled;
      _setReportIntervalField(current.reportIntervalSec);
      unawaited(_loadLocalAddress());
    } else if (current == null && _loadedBindingAddress != null) {
      _loadedBindingAddress = null;
      _bindStatusVisible = true;
      _bindSameAccountL1 = false;
      _bindArchiveEnabled = false;
      _showConfirmations = false;
    }
    if (current != null && !_reportIntervalFocusNode.hasFocus) {
      _setReportIntervalField(current.reportIntervalSec);
    }
    setState(() {});
  }

  Future<void> _bootstrap() async {
    try {
      await _service.init();
      if (_service.isLoggedIn) {
        await _refreshAccountAndDevices();
      }
      await _loadLocalAddress();
      if (!mounted) return;
      final b = _service.binding;
      setState(() {
        _bootstrapped = true;
        if (b != null) {
          _loadedBindingAddress = b.addressCode;
          _aliasController.text = b.alias;
          _bindStatusVisible = b.statusVisible;
          _bindSameAccountL1 = b.sameAccountL1;
          _bindArchiveEnabled = b.archiveEnabled;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bootstrapped = true;
        _accountError = _errorText(AppLocalizations.of(context), e);
        if (e is FnthinkAccountException && e.code == 'unauthorized') {
          _view = _AccountView.login;
        }
      });
    }
  }

  Future<void> _refreshAccountAndDevices() async {
    try {
      await _service.refreshAccount();
      // 头像版本未变但本地缓存缺失（如首轮弱网拉取失败）时也补拉一次；已落盘则零网络开销。
      unawaited(_service.fetchAvatarIfNeeded());
      await _service.refreshDevices();
      if (mounted) setState(() => _accountError = null);
    } on FnthinkAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _accountError = _errorText(AppLocalizations.of(context), e);
        if (e.code == 'unauthorized') {
          _view = _AccountView.login;
          _loadedBindingAddress = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accountError = _errorText(AppLocalizations.of(context), e);
      });
    }
  }

  Future<void> _loadLocalAddress() async {
    final label = await _service.localAddressCodeLabel();
    if (mounted) setState(() => _localAddressLabel = label);
  }

  Future<String?> _openCaptcha() async {
    final opener = widget.captchaOpener;
    if (opener != null) {
      return opener(context, _service.baseUrlFor(_service.site));
    }
    return Navigator.of(context).push<String>(
      AppPageRoute<String>(
        builder: (_) => FnthinkAccountCaptchaPage(
          baseUrl: _service.baseUrlFor(_service.site),
        ),
      ),
    );
  }

  Future<void> _verifyCaptcha() async {
    if (_busy) return;
    final token = await _openCaptcha();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      setState(() {
        _captchaRequired = true;
        _error = AppLocalizations.of(context).accountCaptchaFailed;
      });
      return;
    }
    setState(() {
      _captchaToken = token;
      _captchaRequired = false;
      _error = null;
      _info = AppLocalizations.of(context).accountCaptchaDone;
    });
  }

  Future<void> _submitLogin() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;
    if (identifier.isEmpty || password.isEmpty) {
      setState(() => _error = l10n.accountErrorInvalidCredentials);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
      _pendingEmail = null;
    });
    try {
      final result = await _service.login(
        identifier: identifier,
        password: password,
        captchaToken: _captchaToken,
      );
      if (!mounted) return;
      if (result.twoFactorRequired) {
        setState(() {
          _busy = false;
          _pendingChallenge = result.challengeToken;
          _twoFactorController.clear();
          _view = _AccountView.twoFactor;
          _captchaToken = null;
          _captchaRequired = false;
          _error = null;
          _info = null;
        });
        return;
      }
      await _syncAfterAuth(l10n);
    } on FnthinkAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
        if (e.captchaRequired || e.code.contains('captcha')) {
          _captchaRequired = true;
          _captchaToken = null;
        }
        if (e.code == 'email_not_verified') {
          _pendingEmail = e.email ?? identifier;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
      });
    }
  }

  Future<void> _submitTwoFactor() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final challenge = _pendingChallenge;
    final code = _twoFactorController.text.trim();
    if (challenge == null || code.isEmpty) {
      setState(() => _error = l10n.accountErrorInvalid2fa);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await _service.verifyTwoFactor(challengeToken: challenge, code: code);
      if (!mounted) return;
      _pendingChallenge = null;
      _twoFactorController.clear();
      await _syncAfterAuth(l10n);
    } on FnthinkAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
        if (e.code == 'challenge_expired') {
          _pendingChallenge = null;
          _view = _AccountView.login;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
      });
    }
  }

  Future<void> _syncAfterAuth(AppLocalizations l10n) async {
    await _loadLocalAddress();
    if (!mounted) return;
    final b = _service.binding;
    setState(() {
      _busy = false;
      _view = _AccountView.login;
      _passwordController.clear();
      _twoFactorController.clear();
      _captchaToken = null;
      _captchaRequired = false;
      _pendingEmail = null;
      _error = null;
      _info = null;
      _accountError = null;
      _bindError = null;
      _bindInfo = null;
      if (b != null) {
        _loadedBindingAddress = b.addressCode;
        _aliasController.text = b.alias;
        _bindStatusVisible = b.statusVisible;
      }
    });
  }

  Future<void> _resendVerification() async {
    if (_busy) return;
    final email = _pendingEmail;
    if (email == null || email.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await _service.resendVerification(email);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _info = l10n.accountVerificationSent;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
      });
    }
  }

  Future<void> _sendReset() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final email = _forgotEmailController.text.trim();
    if (email.isEmpty) {
      setState(() => _error = l10n.accountErrorInvalidEmail);
      return;
    }
    final token = await _openCaptcha();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      setState(() => _error = l10n.accountCaptchaFailed);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await _service.forgotPassword(email: email, captchaToken: token);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _info = l10n.accountResetSent;
      });
    } on FnthinkAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(l10n, e);
      });
    }
  }

  Future<Uint8List?> _pickAvatarBytes() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return null;
    return file.readAsBytes();
  }

  Future<void> _changeAvatar() async {
    if (_busy || _avatarBusy) return;
    final l10n = AppLocalizations.of(context);
    Uint8List? raw;
    try {
      raw = await (widget.avatarPicker ?? _pickAvatarBytes)();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _accountError = l10n.accountAvatarReadFailed;
        _avatarInfo = null;
      });
      return;
    }
    if (!mounted || raw == null) return;
    setState(() {
      _avatarBusy = true;
      _accountError = null;
      _avatarInfo = null;
    });
    try {
      final processed = await processAvatarImage(raw);
      await _service.uploadAvatar(processed.bytes, processed.mime);
      if (!mounted) return;
      setState(() {
        _avatarBusy = false;
        _avatarInfo = l10n.accountAvatarUpdated;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _avatarBusy = false;
        _accountError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _resetAvatar() async {
    if (_busy || _avatarBusy) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.accountAvatarResetConfirmTitle,
      message: l10n.accountAvatarResetConfirmBody,
      confirmText: l10n.accountAvatarReset,
      cancelText: l10n.cancel,
    );
    if (!ok || !mounted) return;
    setState(() {
      _avatarBusy = true;
      _accountError = null;
      _avatarInfo = null;
    });
    try {
      await _service.resetAvatar();
      if (!mounted) return;
      setState(() {
        _avatarBusy = false;
        _avatarInfo = l10n.accountAvatarResetDone;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _avatarBusy = false;
        _accountError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _logout() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.accountLogoutConfirmTitle,
      message: l10n.accountLogoutConfirmBody,
      confirmText: l10n.accountLogout,
      cancelText: l10n.cancel,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _accountError = null;
    });
    await _service.logout();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _avatarBusy = false;
      _avatarInfo = null;
      _view = _AccountView.login;
      _error = null;
      _info = null;
      _bindError = null;
      _bindInfo = null;
      _loadedBindingAddress = null;
      _bindStatusVisible = true;
      _aliasController.clear();
      _bindAddressController.clear();
      _passwordController.clear();
    });
  }

  void _resetSessionViewForSiteChange() {
    _pendingChallenge = null;
    _pendingEmail = null;
    _captchaToken = null;
    _captchaRequired = false;
    _passwordController.clear();
    _twoFactorController.clear();
    _view = _AccountView.login;
    _loadedBindingAddress = null;
    final b = _service.binding;
    if (b != null) {
      _loadedBindingAddress = b.addressCode;
      _aliasController.text = b.alias;
      _bindStatusVisible = b.statusVisible;
      _bindSameAccountL1 = b.sameAccountL1;
      _bindArchiveEnabled = b.archiveEnabled;
      _setReportIntervalField(b.reportIntervalSec);
    } else {
      _aliasController.clear();
      _bindAddressController.clear();
      _bindStatusVisible = true;
      _bindSameAccountL1 = false;
      _bindArchiveEnabled = false;
      _setReportIntervalField(defaultStatusReportIntervalSec);
    }
  }

  Future<void> _switchSite(FnthinkAccountSite site) async {
    if (_busy || _service.site == site) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
      _accountError = null;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      await _service.switchSite(site);
      if (!mounted) return;
      setState(_resetSessionViewForSiteChange);
      if (_service.isLoggedIn) {
        await _refreshAccountAndDevices();
      }
      await _loadLocalAddress();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _errorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCustomSiteSettings() async {
    if (_busy) return;
    final changed = await Navigator.of(context).push<bool>(
      AppPageRoute<bool>(
        builder: (_) => AccountCustomSitePage(service: _service),
      ),
    );
    if (!mounted || changed != true) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _error = null;
      _info = null;
      _accountError = null;
      _bindError = null;
      _bindInfo = null;
      _resetSessionViewForSiteChange();
    });
    try {
      if (_service.isLoggedIn) {
        await _refreshAccountAndDevices();
      }
      await _loadLocalAddress();
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _errorText(l10n, e));
    }
  }

  Future<void> _scanBindAddress() async {
    if (_busy) return;
    final opener = widget.scanOpener;
    final code = opener != null
        ? await opener(context, _service)
        : await Navigator.of(context).push<String>(
            AppPageRoute<String>(
              builder: (_) => FnthinkAccountScanPage(
                normalize: _service.normalizeAddressCode,
              ),
            ),
          );
    if (!mounted || code == null || code.isEmpty) return;
    setState(() {
      _bindAddressController.text = _formatAddressCode(code);
      _bindError = null;
    });
  }

  /// 把本机地址码直接填进绑定输入框：已生成读存量，未生成按这次显式点按生成一枚，
  /// 免去用户扫码或手抄 18 位地址码；输入框展示分组形式，提交时仍走契约解析。
  Future<void> _fillLocalAddressCode() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    var label = _localAddressLabel ?? await _service.localAddressCodeLabel();
    label ??= await _service.ensureLocalAddressCodeLabel();
    if (!mounted) return;
    if (label == null || label.isEmpty) {
      setState(() {
        _bindError = l10n.accountErrorInvalidAddress;
      });
      return;
    }
    setState(() {
      _localAddressLabel = label;
      _bindAddressController.text = label!;
      _bindError = null;
    });
  }

  Future<void> _submitBind() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final existing = _service.binding;
    final input = existing?.addressCode ?? _bindAddressController.text;
    if (input.trim().isEmpty) {
      setState(() => _bindError = l10n.accountErrorInvalidAddress);
      return;
    }
    setState(() {
      _busy = true;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      final binding = await _service.bindDevice(
        addressCodeInput: input,
        alias: _aliasController.text,
        statusVisible: _bindStatusVisible,
        sameAccountL1: _bindSameAccountL1,
        archiveEnabled: _bindArchiveEnabled,
      );
      await _loadLocalAddress();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _loadedBindingAddress = binding.addressCode;
        _aliasController.text = binding.alias;
        _bindStatusVisible = binding.statusVisible;
        _bindSameAccountL1 = binding.sameAccountL1;
        _bindArchiveEnabled = binding.archiveEnabled;
        _bindInfo = l10n.accountBindSuccess;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _unbind() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: l10n.accountUnbindConfirmTitle,
      message: l10n.accountUnbindConfirmBody,
      confirmText: l10n.accountUnbind,
      cancelText: l10n.cancel,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      await _service.unbindDevice();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _loadedBindingAddress = null;
        _bindAddressController.clear();
        _aliasController.clear();
        _bindStatusVisible = true;
        _bindSameAccountL1 = false;
        _bindArchiveEnabled = false;
        _showConfirmations = false;
        _bindInfo = l10n.accountUnbindSuccess;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _toggleTrusted(bool trusted, {bool skipConfirm = false}) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    if (!skipConfirm) {
      final ok = await IosDialogActions.askConfirm(
        context,
        title: trusted
            ? l10n.accountTrustedConfirmTitle
            : l10n.accountTrustedDisableConfirmTitle,
        message: trusted
            ? l10n.accountTrustedConfirmBody
            : l10n.accountTrustedDisableConfirmBody,
        confirmText: trusted
            ? l10n.accountTrustedEnable
            : l10n.accountTrustedDisable,
        cancelText: l10n.cancel,
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      final binding = await _service.setTrustedDevice(trusted);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _showConfirmations = binding.trusted;
        _bindInfo = binding.trusted
            ? l10n.accountTrustedEnabledInfo
            : l10n.accountTrustedDisabledInfo;
      });
    } catch (e) {
      if (!mounted) return;
      if (trusted &&
          e is FnthinkAccountException &&
          e.code == 'trusted_confirmation_required') {
        setState(() {
          _busy = false;
          _bindInfo = l10n.accountTrustApprovalPending;
        });
        return;
      }
      setState(() {
        _busy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _refreshConfirmations() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _bindError = null;
      _showConfirmations = true;
    });
    try {
      await _service.refreshConfirmations();
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _decideConfirmation(
    FnthinkTrustedConfirmation confirmation, {
    required bool approve,
  }) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final ok = await IosDialogActions.askConfirm(
      context,
      title: approve
          ? l10n.accountConfirmApproveTitle
          : l10n.accountConfirmRejectTitle,
      message: confirmation.summary,
      confirmText: approve
          ? l10n.accountConfirmApprove
          : l10n.accountConfirmReject,
      cancelText: l10n.cancel,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      await _service.decideConfirmation(confirmation.id, approve: approve);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _bindInfo = approve
            ? l10n.accountConfirmApprovedInfo
            : l10n.accountConfirmRejectedInfo;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  String _errorText(AppLocalizations l10n, Object error) {
    if (error is! FnthinkAccountException) {
      return l10n.accountErrorNetwork;
    }
    final code = error.code;
    if (code == 'network_error' || code == 'network_timeout') {
      return l10n.accountErrorNetwork;
    }
    if (code.contains('captcha')) {
      return code.contains('misconfigured') || code.contains('unconfigured')
          ? l10n.accountErrorCaptchaUnavailable
          : l10n.accountErrorCaptchaFailed;
    }
    return switch (code) {
      'invalid_credentials' => l10n.accountErrorInvalidCredentials,
      'too_many_attempts' => l10n.accountErrorTooManyAttempts,
      'email_not_verified' => l10n.accountErrorEmailNotVerified,
      'invalid_2fa_code' => l10n.accountErrorInvalid2fa,
      'challenge_expired' => l10n.accountErrorChallengeExpired,
      'mail_not_configured' => l10n.accountErrorMailNotConfigured,
      'invalid_email' => l10n.accountErrorInvalidEmail,
      'invalid_address_code' => l10n.accountErrorInvalidAddress,
      'local_address_mismatch' => l10n.accountErrorLocalMismatch,
      'invalid_alias' => l10n.accountErrorInvalidAlias,
      'invalid_report_interval' => l10n.accountErrorInvalidReportInterval,
      'signing_unavailable' => l10n.accountErrorSigning,
      'device_bound_elsewhere' => l10n.accountErrorBoundElsewhere,
      'device_not_bound' => l10n.accountErrorNotBound,
      'invalid_signature' => l10n.accountErrorInvalidSignature,
      'nonce_reused' => l10n.accountErrorNonceReused,
      'unauthorized' => l10n.accountErrorUnauthorized,
      'encryption_key_missing' => l10n.accountErrorEncryption,
      'relay_consent_required' => l10n.accountErrorRelayConsent,
      'trusted_device_required' => l10n.accountErrorTrustedRequired,
      'confirmation_not_pending' => l10n.accountErrorConfirmNotPending,
      'trusted_confirmation_expired' => l10n.accountErrorConfirmNotPending,
      'target_not_authorized' => l10n.accountErrorTargetNotAuthorized,
      'trust_grant_requires_password' =>
        l10n.accountErrorTrustGrantNeedsPassword,
      'trust_revoke_requires_password' =>
        l10n.accountErrorTrustRevokeNeedsPassword,
      'invalid_avatar' => l10n.accountAvatarInvalid,
      'avatar_too_large' => l10n.accountAvatarTooLarge,
      'avatar_not_set' => l10n.accountAvatarNotSet,
      _ => l10n.accountErrorGeneric(code),
    };
  }

  String _siteName(AppLocalizations l10n, FnthinkAccountSite site) =>
      switch (site) {
        FnthinkAccountSite.cn => l10n.accountSiteCn,
        FnthinkAccountSite.global => l10n.accountSiteGlobal,
        FnthinkAccountSite.custom => l10n.accountSiteCustom,
      };

  String _siteFullLabel(AppLocalizations l10n, FnthinkAccountSite site) {
    final host = _service.siteDisplayHost(site);
    final name = _siteName(l10n, site);
    return host.isEmpty ? name : '$name $host';
  }

  String _formatAddressCode(String value) {
    final out = StringBuffer();
    for (var i = 0; i < value.length; i += 6) {
      if (i > 0) out.write(' ');
      out.write(
        value.substring(i, i + 6 > value.length ? value.length : i + 6),
      );
    }
    return out.toString();
  }

  String _formatTime(DateTime time) {
    final local = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(title: Text(l10n.accountTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 40),
        children: [
          _buildSiteCard(l10n),
          const SizedBox(height: 16),
          if (!_bootstrapped)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_service.isLoggedIn)
            ..._buildLoggedIn(l10n)
          else
            ..._buildLoggedOut(l10n),
        ],
      ),
    );
  }

  Widget _buildSiteCard(AppLocalizations l10n) {
    final customEnabled = _service.customSiteEnabled;
    return FnthinkCard(
      title: l10n.accountSiteTitle,
      children: [
        _AccountSiteSelector(
          selectedSite: _service.site,
          customEnabled: customEnabled,
          customHost: _service.customSiteHost,
          l10n: l10n,
          enableActions: !_busy,
          onSelect: (site) => unawaited(_switchSite(site)),
          onOpenCustomSettings: () => unawaited(_openCustomSiteSettings()),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: FnthinkNote(
                keyName: 'account-site-hint',
                text: l10n.accountSiteHint,
              ),
            ),
            if (customEnabled) ...[
              const SizedBox(width: 6),
              FnthinkInlineAction(
                key: const ValueKey('account-site-custom-manage'),
                label: l10n.accountCustomSiteManage,
                onPressed: _busy
                    ? null
                    : () => unawaited(_openCustomSiteSettings()),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        FnthinkNote(
          keyName: 'account-login-state',
          text: _service.isLoggedIn && _service.account != null
              ? l10n.accountLoggedInAs(_service.account!.username)
              : l10n.accountNotLoggedIn,
        ),
      ],
    );
  }

  Widget _feedback({required String keyPrefix, String? error, String? info}) {
    if (error == null && info == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            AppInfoNoteBox(
              key: ValueKey('$keyPrefix-error'),
              text: error,
              tone: AppInfoNoteTone.warning,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          if (error != null && info != null) const SizedBox(height: 8),
          if (info != null)
            AppInfoNoteBox(
              key: ValueKey('$keyPrefix-info'),
              text: info,
              tone: AppInfoNoteTone.success,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
        ],
      ),
    );
  }

  Widget _textField({
    required String keyName,
    required TextEditingController controller,
    required String hint,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
    bool enabled = true,
    int? maxLength,
  }) {
    return TextField(
      key: ValueKey(keyName),
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      maxLength: maxLength,
      onSubmitted: onSubmitted,
      style: TextStyle(fontSize: 14, color: AppColors.primaryLabel(context)),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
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
    );
  }

  void _toggleReportUnit(bool inMinutes) {
    final current = num.tryParse(_reportIntervalController.text.trim());
    setState(() {
      _reportIntervalInMinutes = inMinutes;
      if (current != null && current.isFinite) {
        if (inMinutes) {
          final sec = current.round();
          _reportIntervalController.text = sec % 60 == 0
              ? '${sec ~/ 60}'
              : (sec / 60).toStringAsFixed(2);
        } else {
          _reportIntervalController.text = (current * 60).round().toString();
        }
      }
    });
  }

  Future<void> _saveReportInterval() async {
    if (_intervalBusy) return;
    final l10n = AppLocalizations.of(context);
    final raw = _reportIntervalController.text.trim();
    final numVal = num.tryParse(raw);
    final secDouble = numVal == null
        ? null
        : numVal * (_reportIntervalInMinutes ? 60 : 1);
    if (secDouble == null ||
        !secDouble.isFinite ||
        secDouble != secDouble.roundToDouble() ||
        validStatusReportIntervalSec(secDouble.toInt()) == null) {
      setState(() {
        _bindError = l10n.accountErrorInvalidReportInterval;
        _bindInfo = null;
      });
      return;
    }
    final sec = secDouble.toInt();
    setState(() {
      _intervalBusy = true;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      await _service.setStatusReportInterval(sec);
      if (!mounted) return;
      setState(() {
        _intervalBusy = false;
        _setReportIntervalField(sec);
        _bindInfo = l10n.accountReportIntervalSaved;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _intervalBusy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  Future<void> _reportStatusOnce() async {
    if (_intervalBusy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _intervalBusy = true;
      _bindError = null;
      _bindInfo = null;
    });
    try {
      final result = await _service.reportStatusNow();
      if (!mounted) return;
      setState(() {
        _intervalBusy = false;
        if (result.sent) {
          _bindInfo = l10n.accountReportNowDone;
        } else {
          _bindInfo = null;
          _bindError = _service.lastStatusError != null
              ? l10n.accountStatusError(_service.lastStatusError!)
              : l10n.accountReportNowSkipped;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _intervalBusy = false;
        _bindError = _errorText(l10n, e);
      });
    }
  }

  Widget _buildReportIntervalSettings(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.accountReportIntervalTitle,
            style: TextStyle(
              fontSize: 14,
              color: AppColors.primaryLabel(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.accountReportIntervalDesc,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _textField(
                  keyName: 'account-report-interval-input',
                  controller: _reportIntervalController,
                  hint: _reportIntervalInMinutes
                      ? l10n.accountReportIntervalUnitMinute
                      : l10n.accountReportIntervalUnitSecond,
                  keyboardType: TextInputType.number,
                  enabled: !_intervalBusy,
                  onSubmitted: (_) => unawaited(_saveReportInterval()),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 132,
                child: CupertinoSegmentedControl<bool>(
                  key: const ValueKey('account-report-interval-unit'),
                  groupValue: _reportIntervalInMinutes,
                  onValueChanged: _intervalBusy
                      ? (_) {}
                      : (bool v) => _toggleReportUnit(v),
                  children: <bool, Widget>{
                    false: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        l10n.accountReportIntervalUnitSecond,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    true: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        l10n.accountReportIntervalUnitMinute,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FnthinkFilledAction(
                key: const ValueKey('account-report-interval-save'),
                label: l10n.accountReportIntervalSave,
                onPressed: _intervalBusy
                    ? null
                    : () => unawaited(_saveReportInterval()),
              ),
              FnthinkInlineAction(
                key: const ValueKey('account-report-now-button'),
                label: l10n.accountReportNowButton,
                onPressed: _intervalBusy
                    ? null
                    : () => unawaited(_reportStatusOnce()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required String keyName,
    required String title,
    required String desc,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.primaryLabel(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CupertinoSwitch(
            key: ValueKey(keyName),
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildLoggedOut(AppLocalizations l10n) {
    if (_view == _AccountView.twoFactor) {
      return [_buildTwoFactorCard(l10n)];
    }
    if (_view == _AccountView.forgot) {
      return [_buildForgotCard(l10n)];
    }
    return [_buildLoginCard(l10n)];
  }

  Widget _buildLoginCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.accountLoginTitle,
      children: [
        _textField(
          keyName: 'account-identifier',
          controller: _identifierController,
          hint: l10n.accountIdentifierLabel,
          enabled: !_busy,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 10),
        _textField(
          keyName: 'account-password',
          controller: _passwordController,
          hint: l10n.accountPasswordLabel,
          obscure: true,
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_submitLogin()),
        ),
        if (_captchaRequired) ...[
          const SizedBox(height: 10),
          AppInfoNoteBox(
            text: l10n.accountCaptchaRequired,
            tone: AppInfoNoteTone.warning,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FnthinkInlineAction(
              key: const ValueKey('account-captcha-button'),
              label: l10n.accountCaptchaButton,
              onPressed: _busy ? null : () => unawaited(_verifyCaptcha()),
            ),
          ),
        ],
        if (_captchaToken != null && _info != null) ...[
          const SizedBox(height: 8),
          AppInfoNoteBox(
            key: const ValueKey('account-captcha-ok'),
            text: _info!,
            tone: AppInfoNoteTone.success,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ],
        if (_error != null || (_info != null && _captchaToken == null)) ...[
          const SizedBox(height: 10),
          _feedback(
            keyPrefix: 'account-login',
            error: _error,
            info: _captchaToken == null ? _info : null,
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            FnthinkFilledAction(
              key: const ValueKey('account-login-button'),
              label: _busy ? l10n.accountLoggingIn : l10n.accountLoginButton,
              onPressed: _busy ? null : () => unawaited(_submitLogin()),
            ),
            if (_pendingEmail != null) ...[
              const SizedBox(width: 8),
              FnthinkInlineAction(
                key: const ValueKey('account-resend-button'),
                label: l10n.accountResendVerification,
                onPressed: _busy
                    ? null
                    : () => unawaited(_resendVerification()),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: FnthinkInlineAction(
            key: const ValueKey('account-forgot-button'),
            label: l10n.accountForgotPassword,
            onPressed: _busy
                ? null
                : () {
                    setState(() {
                      _view = _AccountView.forgot;
                      _error = null;
                      _info = null;
                      _forgotEmailController.text = _identifierController.text
                          .trim();
                    });
                  },
          ),
        ),
        const SizedBox(height: 4),
        FnthinkNote(
          keyName: 'account-no-account-hint',
          text: l10n.accountNoAccountHint,
        ),
      ],
    );
  }

  Widget _buildTwoFactorCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.accountTwoFactorTitle,
      children: [
        FnthinkNote(
          keyName: 'account-two-factor-hint',
          text: l10n.accountTwoFactorHint,
        ),
        const SizedBox(height: 6),
        _textField(
          keyName: 'account-2fa-code',
          controller: _twoFactorController,
          hint: l10n.accountTwoFactorLabel,
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_submitTwoFactor()),
        ),
        const SizedBox(height: 10),
        _feedback(keyPrefix: 'account-2fa', error: _error, info: _info),
        Row(
          children: [
            FnthinkFilledAction(
              key: const ValueKey('account-2fa-button'),
              label: l10n.accountTwoFactorButton,
              onPressed: _busy ? null : () => unawaited(_submitTwoFactor()),
            ),
            const SizedBox(width: 8),
            FnthinkInlineAction(
              key: const ValueKey('account-2fa-back'),
              label: l10n.accountBackToLogin,
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        _view = _AccountView.login;
                        _pendingChallenge = null;
                        _twoFactorController.clear();
                        _error = null;
                        _info = null;
                      });
                    },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildForgotCard(AppLocalizations l10n) {
    return FnthinkCard(
      title: l10n.accountForgotPassword,
      children: [
        FnthinkNote(
          keyName: 'account-forgot-hint',
          text: l10n.accountForgotHint,
        ),
        const SizedBox(height: 6),
        _textField(
          keyName: 'account-forgot-email',
          controller: _forgotEmailController,
          hint: l10n.accountEmailLabel,
          keyboardType: TextInputType.emailAddress,
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_sendReset()),
        ),
        const SizedBox(height: 10),
        _feedback(keyPrefix: 'account-forgot', error: _error, info: _info),
        Row(
          children: [
            FnthinkFilledAction(
              key: const ValueKey('account-forgot-submit'),
              label: l10n.accountSendReset,
              onPressed: _busy ? null : () => unawaited(_sendReset()),
            ),
            const SizedBox(width: 8),
            FnthinkInlineAction(
              key: const ValueKey('account-back-login'),
              label: l10n.accountBackToLogin,
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        _view = _AccountView.login;
                        _error = null;
                        _info = null;
                      });
                    },
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildLoggedIn(AppLocalizations l10n) {
    return [
      _buildMeCard(l10n),
      const SizedBox(height: 16),
      _buildBindingCard(l10n),
    ];
  }

  Widget _buildMeCard(AppLocalizations l10n) {
    final account = _service.account!;
    return FnthinkCard(
      title: l10n.accountMeTitle,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AccountAvatar(
              key: const ValueKey('account-avatar'),
              service: _service,
              username: account.username,
              size: 72,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FnthinkStatusRow(
                    keyName: 'account-me-status',
                    dot: true,
                    text: l10n.accountLoggedInAs(account.username),
                  ),
                  const SizedBox(height: 4),
                  FnthinkNote(
                    keyName: 'account-me-email',
                    text: l10n.accountEmail(account.email),
                  ),
                ],
              ),
            ),
          ],
        ),
        FnthinkNote(
          keyName: 'account-me-totp',
          text: account.totpEnabled ? l10n.accountTotpOn : l10n.accountTotpOff,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: FnthinkNote(
            keyName: 'account-avatar-hint',
            text: l10n.accountAvatarHint,
          ),
        ),
        if (_accountError != null || _avatarInfo != null) ...[
          const SizedBox(height: 8),
          _feedback(
            keyPrefix: 'account-me',
            error: _accountError,
            info: _avatarInfo,
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FnthinkInlineAction(
              key: const ValueKey('account-avatar-change'),
              label: _avatarBusy
                  ? l10n.accountAvatarBusy
                  : l10n.accountAvatarChange,
              onPressed: _busy || _avatarBusy
                  ? null
                  : () => unawaited(_changeAvatar()),
            ),
            if (account.hasAvatar)
              FnthinkInlineAction(
                key: const ValueKey('account-avatar-reset'),
                label: l10n.accountAvatarReset,
                tone: FnthinkActionTone.destructive,
                onPressed: _busy || _avatarBusy
                    ? null
                    : () => unawaited(_resetAvatar()),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            FnthinkInlineAction(
              key: const ValueKey('account-refresh-button'),
              label: l10n.accountRefresh,
              onPressed: _busy || _avatarBusy
                  ? null
                  : () => unawaited(_refreshAccountAndDevices()),
            ),
            const SizedBox(width: 8),
            FnthinkInlineAction(
              key: const ValueKey('account-logout-button'),
              label: l10n.accountLogout,
              tone: FnthinkActionTone.destructive,
              onPressed: _busy || _avatarBusy
                  ? null
                  : () => unawaited(_logout()),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBindingCard(AppLocalizations l10n) {
    final binding = _service.binding;
    final localCode = binding != null
        ? _formatAddressCode(binding.addressCode)
        : _localAddressLabel;
    return FnthinkCard(
      title: l10n.accountBindingTitle,
      children: [
        FnthinkNote(
          keyName: 'account-binding-desc',
          text: l10n.accountBindingDesc,
        ),
        FnthinkNote(
          keyName: 'account-local-address',
          text: localCode != null
              ? l10n.accountLocalAddressCode(localCode)
              : l10n.accountLocalAddressNone,
        ),
        const SizedBox(height: 4),
        _feedback(
          keyPrefix: 'account-bind',
          error: _bindError,
          info: _bindInfo,
        ),
        if (binding != null)
          ..._buildBoundControls(l10n, binding)
        else
          ..._buildUnboundControls(l10n),
      ],
    );
  }

  List<Widget> _buildBoundControls(
    AppLocalizations l10n,
    FnthinkAccountBinding binding,
  ) {
    final siteLabel = _siteFullLabel(l10n, binding.site);
    final lastReport = _service.lastStatusReportAt;
    final reportText = lastReport == null
        ? l10n.accountStatusNotReported
        : l10n.accountStatusLastReport(_formatTime(lastReport));
    return [
      FnthinkStatusRow(
        keyName: 'account-bound-status',
        dot: true,
        text: l10n.accountBoundTo(binding.accountUsername, siteLabel),
      ),
      if (binding.alias.isNotEmpty)
        FnthinkNote(
          keyName: 'account-bound-alias',
          text: l10n.accountBoundAlias(binding.alias),
        ),
      FnthinkNote(keyName: 'account-status-report', text: reportText),
      if (!binding.statusVisible)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: FnthinkNote(
            keyName: 'account-status-hidden-hint',
            text: l10n.accountStatusHiddenHint,
          ),
        ),
      if (_service.lastStatusError != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: FnthinkNote(
            keyName: 'account-status-error',
            text: l10n.accountStatusError(_service.lastStatusError!),
          ),
        ),
      const SizedBox(height: 10),
      _textField(
        keyName: 'account-bind-alias',
        controller: _aliasController,
        hint: l10n.accountBindAliasLabel,
        enabled: !_busy,
        maxLength: 40,
        textInputAction: TextInputAction.done,
      ),
      _switchRow(
        keyName: 'account-bind-status-visible',
        title: l10n.accountBindStatusVisible,
        desc: l10n.accountBindStatusVisibleDesc,
        value: _bindStatusVisible,
        onChanged: _busy
            ? null
            : (value) => setState(() => _bindStatusVisible = value),
      ),
      _switchRow(
        keyName: 'account-bind-same-account-l1',
        title: l10n.accountBindSameAccountL1,
        desc: l10n.accountBindSameAccountL1Desc,
        value: _bindSameAccountL1,
        onChanged: _busy
            ? null
            : (value) => setState(() => _bindSameAccountL1 = value),
      ),
      _buildReportIntervalSettings(l10n),
      _switchRow(
        keyName: 'account-bind-archive-enabled',
        title: l10n.accountBindArchiveEnabled,
        desc: l10n.accountBindArchiveEnabledDesc,
        value: _bindArchiveEnabled,
        onChanged: _busy
            ? null
            : (value) => setState(() => _bindArchiveEnabled = value),
      ),
      if (binding.archiveEnabled)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: FnthinkNote(
            keyName: 'account-archive-queue-status',
            text: _service.archiveQueueLength > 0
                ? (_service.lastArchiveError == null
                      ? l10n.accountArchiveQueuePending(
                          _service.archiveQueueLength,
                        )
                      : l10n.accountArchiveQueuePendingError(
                          _service.archiveQueueLength,
                          _service.lastArchiveError!,
                        ))
                : l10n.accountArchiveQueueIdle,
          ),
        ),
      const SizedBox(height: 10),
      Row(
        children: [
          FnthinkFilledAction(
            key: const ValueKey('account-rebind-button'),
            label: _busy ? l10n.accountBindingBusy : l10n.accountRebindButton,
            onPressed: _busy ? null : () => unawaited(_submitBind()),
          ),
          const SizedBox(width: 8),
          FnthinkInlineAction(
            key: const ValueKey('account-unbind-button'),
            label: l10n.accountUnbind,
            tone: FnthinkActionTone.destructive,
            onPressed: _busy ? null : () => unawaited(_unbind()),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _switchRow(
        keyName: 'account-trusted-switch',
        title: l10n.accountTrustedSwitchTitle,
        desc: l10n.accountTrustedSwitchDesc,
        value: binding.trusted,
        onChanged: _busy ? null : (value) => unawaited(_toggleTrusted(value)),
      ),
      if (!binding.trusted && _service.pendingTrustConfirmationId != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: FnthinkInlineAction(
            key: const ValueKey('account-trust-grant-retry'),
            label: l10n.accountTrustRetryButton,
            onPressed: _busy
                ? null
                : () => unawaited(_toggleTrusted(true, skipConfirm: true)),
          ),
        ),
      if (binding.trusted)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FnthinkNote(
                keyName: 'account-trusted-hint',
                text: l10n.accountTrustedHint,
              ),
              const SizedBox(height: 8),
              FnthinkInlineAction(
                key: const ValueKey('account-confirmations-refresh'),
                label: l10n.accountConfirmRefresh,
                onPressed: _busy
                    ? null
                    : () => unawaited(_refreshConfirmations()),
              ),
              if (_showConfirmations && _service.pendingConfirmations.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: FnthinkNote(
                    keyName: 'account-confirmations-empty',
                    text: l10n.accountConfirmEmpty,
                  ),
                ),
              for (final c in _service.pendingConfirmations)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FnthinkNote(
                        keyName: 'account-confirmation-${c.id}',
                        text: '${c.action}: ${c.summary}',
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          FnthinkInlineAction(
                            key: ValueKey('account-confirm-approve-${c.id}'),
                            label: l10n.accountConfirmApprove,
                            onPressed: _busy
                                ? null
                                : () => unawaited(
                                    _decideConfirmation(c, approve: true),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          FnthinkInlineAction(
                            key: ValueKey('account-confirm-reject-${c.id}'),
                            label: l10n.accountConfirmReject,
                            tone: FnthinkActionTone.destructive,
                            onPressed: _busy
                                ? null
                                : () => unawaited(
                                    _decideConfirmation(c, approve: false),
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _buildUnboundControls(AppLocalizations l10n) {
    return [
      FnthinkNote(
        keyName: 'account-bind-need-register',
        text: l10n.accountBindingHintNeedRegister,
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _textField(
              keyName: 'account-bind-address',
              controller: _bindAddressController,
              hint: l10n.accountBindAddressLabel,
              enabled: !_busy,
              textInputAction: TextInputAction.next,
            ),
          ),
          const SizedBox(width: 8),
          FnthinkInlineAction(
            key: const ValueKey('account-bind-scan'),
            label: l10n.accountBindScan,
            onPressed: _busy ? null : () => unawaited(_scanBindAddress()),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: FnthinkInlineAction(
          key: const ValueKey('account-bind-fill-local'),
          label: l10n.accountBindFillLocal,
          onPressed: _busy ? null : () => unawaited(_fillLocalAddressCode()),
        ),
      ),
      const SizedBox(height: 4),
      FnthinkNote(
        keyName: 'account-bind-mismatch-hint',
        text: l10n.accountBindMismatchHint,
      ),
      const SizedBox(height: 6),
      _textField(
        keyName: 'account-bind-alias',
        controller: _aliasController,
        hint: l10n.accountBindAliasLabel,
        enabled: !_busy,
        maxLength: 40,
        textInputAction: TextInputAction.done,
      ),
      _switchRow(
        keyName: 'account-bind-status-visible',
        title: l10n.accountBindStatusVisible,
        desc: l10n.accountBindStatusVisibleDesc,
        value: _bindStatusVisible,
        onChanged: _busy
            ? null
            : (value) => setState(() => _bindStatusVisible = value),
      ),
      _switchRow(
        keyName: 'account-bind-same-account-l1',
        title: l10n.accountBindSameAccountL1,
        desc: l10n.accountBindSameAccountL1Desc,
        value: _bindSameAccountL1,
        onChanged: _busy
            ? null
            : (value) => setState(() => _bindSameAccountL1 = value),
      ),
      _switchRow(
        keyName: 'account-bind-archive-enabled',
        title: l10n.accountBindArchiveEnabled,
        desc: l10n.accountBindArchiveEnabledDesc,
        value: _bindArchiveEnabled,
        onChanged: _busy
            ? null
            : (value) => setState(() => _bindArchiveEnabled = value),
      ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: FnthinkFilledAction(
          key: const ValueKey('account-bind-button'),
          label: _busy ? l10n.accountBindingBusy : l10n.accountBindButton,
          onPressed: _busy ? null : () => unawaited(_submitBind()),
        ),
      ),
    ];
  }
}

/// 顶部账号站点卡片行：未启用自定义站时右侧探出半个窄入口；启用后按
/// 「自定义站 → 中国站 → 全球站」横排，第三张只露出约 43%，整行可横向滑动。
class _AccountSiteSelector extends StatefulWidget {
  const _AccountSiteSelector({
    required this.selectedSite,
    required this.customEnabled,
    required this.customHost,
    required this.l10n,
    required this.enableActions,
    required this.onSelect,
    required this.onOpenCustomSettings,
  });

  final FnthinkAccountSite selectedSite;
  final bool customEnabled;
  final String customHost;
  final AppLocalizations l10n;
  final bool enableActions;
  final ValueChanged<FnthinkAccountSite> onSelect;
  final VoidCallback onOpenCustomSettings;

  @override
  State<_AccountSiteSelector> createState() => _AccountSiteSelectorState();
}

class _AccountSiteSelectorState extends State<_AccountSiteSelector> {
  static const double _gap = 8;
  static const double _height = 64;
  static const double _compactWidth = 76;
  static const double _thirdPeekFactor = 0.43;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _customKey = GlobalKey();
  final GlobalKey _cnKey = GlobalKey();
  final GlobalKey _globalKey = GlobalKey();

  @override
  void didUpdateWidget(covariant _AccountSiteSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedSite != widget.selectedSite ||
        oldWidget.customEnabled != widget.customEnabled) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _ensureSelectedVisible(),
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureSelectedVisible() {
    if (!mounted) return;
    final key = switch (widget.selectedSite) {
      FnthinkAccountSite.cn => _cnKey,
      FnthinkAccountSite.global => _globalKey,
      FnthinkAccountSite.custom => _customKey,
    };
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final cnHost = FnthinkAccountSite.cn.domain;
    final globalHost = FnthinkAccountSite.global.domain;
    return LayoutBuilder(
      builder: (context, constraints) {
        final total = constraints.maxWidth;
        final enabledWidth = ((total - _gap * 2) / (2 + _thirdPeekFactor))
            .clamp(104.0, 210.0)
            .toDouble();
        final disabledWidth = ((total - _gap * 2 - _compactWidth * 0.5) / 2)
            .clamp(104.0, 320.0)
            .toDouble();
        final children = <Widget>[];
        if (widget.customEnabled) {
          children.addAll([
            SizedBox(
              key: _customKey,
              width: enabledWidth,
              height: _height,
              child: _AccountSiteCard(
                cardKeyName: 'account-site-custom',
                titleKeyName: 'account-site-custom-title',
                title: l10n.accountSiteCustom,
                domain: widget.customHost,
                selected: widget.selectedSite == FnthinkAccountSite.custom,
                onTap: widget.enableActions
                    ? () => widget.onSelect(FnthinkAccountSite.custom)
                    : null,
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              key: _cnKey,
              width: enabledWidth,
              height: _height,
              child: _AccountSiteCard(
                cardKeyName: 'account-site-cn',
                titleKeyName: 'account-site-cn-title',
                title: l10n.accountSiteCn,
                domain: cnHost,
                selected: widget.selectedSite == FnthinkAccountSite.cn,
                onTap: widget.enableActions
                    ? () => widget.onSelect(FnthinkAccountSite.cn)
                    : null,
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              key: _globalKey,
              width: enabledWidth,
              height: _height,
              child: _AccountSiteCard(
                cardKeyName: 'account-site-global',
                titleKeyName: 'account-site-global-title',
                title: l10n.accountSiteGlobal,
                domain: globalHost,
                selected: widget.selectedSite == FnthinkAccountSite.global,
                onTap: widget.enableActions
                    ? () => widget.onSelect(FnthinkAccountSite.global)
                    : null,
              ),
            ),
          ]);
        } else {
          children.addAll([
            SizedBox(
              key: _cnKey,
              width: disabledWidth,
              height: _height,
              child: _AccountSiteCard(
                cardKeyName: 'account-site-cn',
                titleKeyName: 'account-site-cn-title',
                title: l10n.accountSiteCn,
                domain: cnHost,
                selected: widget.selectedSite == FnthinkAccountSite.cn,
                onTap: widget.enableActions
                    ? () => widget.onSelect(FnthinkAccountSite.cn)
                    : null,
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              key: _globalKey,
              width: disabledWidth,
              height: _height,
              child: _AccountSiteCard(
                cardKeyName: 'account-site-global',
                titleKeyName: 'account-site-global-title',
                title: l10n.accountSiteGlobal,
                domain: globalHost,
                selected: widget.selectedSite == FnthinkAccountSite.global,
                onTap: widget.enableActions
                    ? () => widget.onSelect(FnthinkAccountSite.global)
                    : null,
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              width: _compactWidth,
              height: _height,
              child: _CustomSiteEntryCard(
                label: l10n.accountSiteCustomCompact,
                onTap: widget.enableActions
                    ? widget.onOpenCustomSettings
                    : null,
              ),
            ),
          ]);
        }
        return SizedBox(
          height: _height,
          child: SingleChildScrollView(
            key: const ValueKey('account-site-scroll'),
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.hardEdge,
            child: Row(children: children),
          ),
        );
      },
    );
  }
}

class _AccountSiteCard extends StatelessWidget {
  const _AccountSiteCard({
    required this.cardKeyName,
    required this.titleKeyName,
    required this.title,
    required this.domain,
    required this.selected,
    required this.onTap,
  });

  final String cardKeyName;
  final String titleKeyName;
  final String title;
  final String domain;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final blue = AppColors.systemBlue(context);
    final dim = onTap == null;
    final titleColor = dim
        ? AppColors.tertiaryLabel(context)
        : selected
        ? blue
        : AppColors.primaryLabel(context);
    final domainColor = dim
        ? AppColors.tertiaryLabel(context)
        : selected
        ? blue
        : AppColors.secondaryLabel(context);
    return CupertinoButton(
      key: ValueKey(cardKeyName),
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? blue.withValues(alpha: 0.10) : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? blue : AppColors.separator(context),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              key: ValueKey(titleKeyName),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              domain,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: domainColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomSiteEntryCard extends StatelessWidget {
  const _CustomSiteEntryCard({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dim = onTap == null;
    final color = dim
        ? AppColors.tertiaryLabel(context)
        : AppColors.secondaryLabel(context);
    return CupertinoButton(
      key: const ValueKey('account-site-custom-add'),
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: CustomPaint(
        painter: _DashedRoundedRectPainter(
          color: AppColors.secondaryLabel(context).withValues(alpha: 0.55),
          radius: 10,
        ),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.add, size: 18, color: color),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  const _DashedRoundedRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    const dash = 5.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
