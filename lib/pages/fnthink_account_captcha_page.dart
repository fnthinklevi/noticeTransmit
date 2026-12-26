import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';

/// 账号登录/找回密码用的人机验证页：在应用内 WebView 打开当前站点的 `captcha.html`，
/// 由页面按站点 `.env` 的 `CAPTCHA_PROVIDER` 挂载 Cap / Turnstile / HCaptcha，
/// 拿到 token 后通过 JS 通道 `AccountCaptcha` 回传并 `pop(token)`。
///
/// 只加载同源页面（`baseUrl`），不跳外站；WebView 不可用或脚本加载失败时落可重试错误页。
class FnthinkAccountCaptchaPage extends StatefulWidget {
  const FnthinkAccountCaptchaPage({super.key, required this.baseUrl});

  /// 例如 `https://notice.fnthink.com`。
  final String baseUrl;

  @override
  State<FnthinkAccountCaptchaPage> createState() =>
      _FnthinkAccountCaptchaPageState();
}

class _FnthinkAccountCaptchaPageState extends State<FnthinkAccountCaptchaPage> {
  WebViewController? _controller;
  bool _loading = true;
  bool _error = false;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _createController();
  }

  void _createController() {
    try {
      final origin = Uri.parse(widget.baseUrl);
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppColors.webViewBackground)
        ..addJavaScriptChannel('AccountCaptcha', onMessageReceived: _onMessage)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (!mounted) return;
              setState(() {
                _loading = true;
                _error = false;
              });
            },
            onPageFinished: (_) {
              if (!mounted) return;
              setState(() => _loading = false);
            },
            onWebResourceError: (error) {
              if (!mounted) return;
              if (error.isForMainFrame == false || error.errorCode == -999) {
                return;
              }
              setState(() {
                _loading = false;
                _error = true;
              });
            },
            onNavigationRequest: (request) {
              final uri = Uri.tryParse(request.url);
              if (uri != null &&
                  (uri.scheme == 'http' || uri.scheme == 'https') &&
                  uri.host == origin.host) {
                return NavigationDecision.navigate;
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadRequest(Uri.parse('${widget.baseUrl}/captcha.html'));
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _error = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _controller = null;
        _loading = false;
        _error = true;
      });
    }
  }

  void _onMessage(JavaScriptMessage message) {
    if (_handled || !mounted) return;
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map) return;
      final token = decoded['token'];
      if (token is String && token.trim().isNotEmpty) {
        _handled = true;
        Navigator.of(context).pop(token.trim());
        return;
      }
      if (decoded['error'] is String) {
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    } catch (_) {
      // 非预期消息忽略，等下一次 token 回传。
    }
  }

  void _retry() {
    final controller = _controller;
    if (controller == null) {
      _createController();
      return;
    }
    setState(() {
      _error = false;
      _loading = true;
    });
    controller.reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(title: Text(l10n.accountCaptchaTitle)),
      body: Column(
        children: [
          SizedBox(height: topInset),
          if (_loading && !_error) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildBody(l10n)),
        ],
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 48,
                color: AppColors.secondaryLabel(context),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.accountCaptchaFailed,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _retry, child: Text(l10n.retry)),
            ],
          ),
        ),
      );
    }
    final controller = _controller;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return WebViewWidget(controller: controller);
  }
}
