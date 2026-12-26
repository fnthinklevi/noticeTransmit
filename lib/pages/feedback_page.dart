import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';

/// 在线反馈页：把飞书表单放在应用内打开。
///
/// 为什么不用 `url_launcher` 甩到外部浏览器：
/// - 维护者要求「直接在软件内的在线反馈页打开」；
/// - 飞书表单提交后要回到 App，外部浏览器会留下一个断掉的返回栈；
/// - 表单里的文件选择、软键盘、返回键都需要留在同一个页面里处理。
///
/// 这里用官方 `webview_flutter`（Android 落到系统 WebView），不引入第三方
/// WebView 壳；页面只放一个表单，不需要 JS 桥、不需要注入脚本。
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  /// 飞书表单固定地址。公开分享链接，不含用户身份参数。
  static const String feedbackUrl =
      'https://axsiqa058tn.feishu.cn/share/base/form/shrcndwMxj0PEIpBmCyXYdoGQT5';

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

enum _FeedbackError { loadFailed, webViewUnavailable }

class _FeedbackPageState extends State<FeedbackPage> {
  WebViewController? _controller;
  _FeedbackError? _error;
  bool _loading = true;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _createController();
  }

  /// 创建 WebView。WebView 不可用（例如精简 ROM 删掉了系统 WebView）时
  /// 不把异常抛到 build，而是落到可重试的错误页。
  void _createController() {
    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppColors.webViewBackground)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (progress) {
              if (!mounted) return;
              setState(() {
                _progress = progress;
                if (progress >= 100) _loading = false;
              });
            },
            onPageStarted: (_) {
              if (!mounted) return;
              setState(() {
                _loading = true;
                _progress = 0;
                _error = null;
              });
            },
            onPageFinished: (_) {
              if (!mounted) return;
              setState(() {
                _loading = false;
                _progress = 100;
              });
            },
            onWebResourceError: (error) {
              if (!mounted) return;
              // 子资源（图片/埋点）失败不把整页判死；主文档失败才提示。
              if (error.isForMainFrame == false) return;
              // -999 是 WebView 主动取消（例如用户点了返回），不是网络错误。
              if (error.errorCode == -999) return;
              setState(() {
                _loading = false;
                _error = _FeedbackError.loadFailed;
              });
            },
            onNavigationRequest: (request) {
              final uri = Uri.tryParse(request.url);
              // 只放行 http(s)。飞书可能尝试拉起 lark:// 客户端，
              // 在应用内没有对应 handler，阻止它比让 WebView 报错干净。
              if (uri != null &&
                  (uri.scheme == 'http' || uri.scheme == 'https')) {
                return NavigationDecision.navigate;
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadRequest(Uri.parse(FeedbackPage.feedbackUrl));
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _error = null;
        _loading = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _controller = null;
        _loading = false;
        _error = _FeedbackError.webViewUnavailable;
      });
    }
  }

  void _retry() {
    final controller = _controller;
    if (controller == null) {
      _createController();
      return;
    }
    setState(() {
      _error = null;
      _loading = true;
      _progress = 0;
    });
    controller.reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return PopScope(
      // 有网页历史时先退网页；没有历史才退页面。
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final controller = _controller;
        if (controller != null && await controller.canGoBack()) {
          await controller.goBack();
          return;
        }
        if (mounted) Navigator.of(this.context).pop();
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: Colors.transparent,
        appBar: GlassAppBar(
          title: Text(l10n.onlineFeedback),
          actions: [
            IconButton(
              tooltip: l10n.retry,
              onPressed: _controller == null ? null : _retry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Column(
          children: [
            SizedBox(height: topInset),
            if (_loading && _error == null)
              LinearProgressIndicator(
                value: _progress > 0 && _progress < 100
                    ? _progress / 100
                    : null,
                minHeight: 2,
              ),
            Expanded(child: _buildBody(l10n)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_error != null) {
      return _buildError(l10n);
    }
    final controller = _controller;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return WebViewWidget(controller: controller);
  }

  Widget _buildError(AppLocalizations l10n) {
    final message = _error == _FeedbackError.webViewUnavailable
        ? l10n.feedbackWebViewUnavailable
        : l10n.feedbackLoadFailed;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: AppColors.secondaryLabel(context),
            ),
            const SizedBox(height: 16),
            Text(
              message,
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
}
