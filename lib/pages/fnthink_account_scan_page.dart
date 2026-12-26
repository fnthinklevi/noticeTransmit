import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';

/// 扫码取景区的测试口：`null` = 画真 `BarcodeScanner`（zxing-cpp + camera）。
typedef FnthinkAccountScannerBuilder = Widget Function(
  BuildContext context,
  ValueChanged<String> onRaw,
);

/// 「扫描设备地址码」页：只认 18 位地址码（或已归一化的二维码原文），
/// 判过就原样把归一化后的地址码 `pop` 回去；判不过留在本页提示重试。
///
/// 相机不可用（无相机/未授权/模拟器没配摄像头）时显示降级说明，用户可返回手动输入。
class FnthinkAccountScanPage extends StatefulWidget {
  const FnthinkAccountScanPage({
    super.key,
    required this.normalize,
    this.scannerBuilder,
  });

  /// 契约同一份地址码校验/归一化（生产走 `FnthinkAccountService.normalizeAddressCode`）。
  final Future<String?> Function(String raw) normalize;

  final FnthinkAccountScannerBuilder? scannerBuilder;

  @override
  State<FnthinkAccountScanPage> createState() => _FnthinkAccountScanPageState();
}

class _FnthinkAccountScanPageState extends State<FnthinkAccountScanPage> {
  bool _handled = false;
  bool _rejected = false;
  bool _unavailable = false;
  ScannerController? _controller;

  @override
  void initState() {
    super.initState();
    if (widget.scannerBuilder == null) {
      _controller = ScannerController(
        formats: const {BarcodeFormat.qrCode},
        options: const ReaderOptions.camera(),
        scanWindow: const ScanWindow.full(),
        maxBarcodes: 1,
      );
      _checkCameraAvailable();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _checkCameraAvailable() async {
    try {
      final cameras = await availableCameras();
      if (!mounted || cameras.isNotEmpty) return;
      setState(() => _unavailable = true);
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  Widget _buildCameraError(BuildContext context, ScannerException error) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_unavailable) setState(() => _unavailable = true);
    });
    return const SizedBox.shrink();
  }

  Future<void> _handleRaw(String raw) async {
    if (_handled || !mounted) return;
    final normalized = await widget.normalize(raw);
    if (!mounted || _handled) return;
    if (normalized == null) {
      if (!_rejected) setState(() => _rejected = true);
      return;
    }
    _handled = true;
    Navigator.of(context).pop(normalized);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(title: Text(l10n.accountScanTitle)),
      body: _buildBody(context, l10n, topInset),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
    double topInset,
  ) {
    final seam = widget.scannerBuilder;
    if (seam != null) {
      return _withOverlays(
        context,
        l10n,
        topInset,
        seam(context, (raw) => unawaited(_handleRaw(raw))),
      );
    }
    if (_unavailable) return _buildUnavailable(context, l10n, topInset);
    return _withOverlays(
      context,
      l10n,
      topInset,
      BarcodeScanner(
        controller: _controller,
        onDetect: (capture) => unawaited(_handleRaw(capture.barcode.text)),
        overlayBuilder: (context, layout) => const SizedBox.shrink(),
        placeholderBuilder: (context) =>
            const ColoredBox(color: AppColors.cameraScrim),
        errorBuilder: _buildCameraError,
      ),
    );
  }

  Widget _withOverlays(
    BuildContext context,
    AppLocalizations l10n,
    double topInset,
    Widget camera,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        camera,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topInset + 24,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.cameraScrim,
                    AppColors.cameraScrim.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context).withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _rejected ? l10n.accountScanRejected : l10n.accountScanHint,
                key: ValueKey(
                  _rejected ? 'account-scan-rejected' : 'account-scan-hint',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AppColors.primaryLabel(context),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnavailable(
    BuildContext context,
    AppLocalizations l10n,
    double topInset,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, topInset + 24, 24, 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.no_photography_outlined,
              size: 40,
              color: AppColors.secondaryLabel(context),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.accountScanUnavailable,
              key: const ValueKey('account-scan-unavailable'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
