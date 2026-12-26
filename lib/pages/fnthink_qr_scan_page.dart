import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:fnthink_push/fnthink_push.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../widgets/app_glass.dart';

/// 取景区的测试口：`null` = 画真的 `BarcodeScanner`（zxing-cpp + camera）。
///
/// widget 测试里没有相机平台通道（一碰就是 MissingPluginException），所以用例交出
/// 「一块假取景框 + 一个能把原始文本喂进来的回调」；页面只走同一条解析路径。
typedef FnthinkQrScannerBuilder = Widget Function(
  BuildContext context,
  ValueChanged<String> onRaw,
);

/// 「扫对端的配对二维码」那一页（`docs/todo/roadmap.md`）。
///
/// 只干一件事：把扫到的文本交给包层的 [FnthinkPairingRequest.parse]。判据只有那一份：
/// 这里不自己拆 query、不自己比版本、不自己数档位。判过 ⇒ 原样把那份请求 `pop` 回去
/// （由配对弹层填进「地址码 / 口令 / 档位」）；判不过 ⇒ 留在这一页说同一句、继续扫。
///
/// 三条红线：
///  ① **扫到的原文里带着一次性口令**：不打印、不落盘、不进 state，只在这一次回调里过一遍；
///  ② **原因不进界面**：对着一份抄来的码，能分辨"前缀不对 / 版本不对 / 口令形状不对"
///     就是一台枚举器 —— 判不过只有那一句通用话；
///  ③ **相机打不开不是崩溃**：没有相机 / 没给权限 / 模拟器没配摄像头时画一句降级说明，
///     用户可以退回上一页手动输入。
class FnthinkQrScanPage extends StatefulWidget {
  const FnthinkQrScanPage({
    super.key,
    required this.contract,
    this.scannerBuilder,
  });

  final FnthinkContract contract;

  /// 见 [FnthinkQrScannerBuilder]。生产调用方不传。
  final FnthinkQrScannerBuilder? scannerBuilder;

  @override
  State<FnthinkQrScanPage> createState() => _FnthinkQrScanPageState();
}

class _FnthinkQrScanPageState extends State<FnthinkQrScanPage> {
  /// 已经交出去一次了：同一帧里进来两三张码也只 `pop` 一次。
  bool _handled = false;

  /// 读到过一张判不过的码（说的是"刚才那张不行"，不是"相机坏了"）。
  bool _rejected = false;

  /// 没有可用相机 / 权限被拒 / 相机初始化失败：走降级屏，不把英文异常糊在屏幕上。
  bool _unavailable = false;

  /// `BarcodeScanner` 的控制器：由本页持有并 dispose（外部传入 controller 时组件不负责释放）。
  ScannerController? _controller;

  @override
  void initState() {
    super.initState();
    // 走测试口时不碰任何相机平台通道；真画相机时先查一次相机列表，
    // 空列表直接落到降级屏，不让扫描器去碰没有摄像头的环境。
    if (widget.scannerBuilder == null) {
      _controller = ScannerController(
        // 只认二维码：配对载荷只会印成 QR，认其它 symbology 只会多出误判面。
        formats: const {BarcodeFormat.qrCode},
        // camera 档保留 tryHarder=true、tryRotate=true，与旧 ReaderWidget 的
        // tryHarder/cropPercent:0 等价；扫整个画面，不缩中间取景框。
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

  /// BarcodeScanner 在构建期回调错误界面；真正切到整页降级屏要等这一帧结束。
  Widget _buildCameraError(BuildContext context, ScannerException error) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_unavailable) setState(() => _unavailable = true);
    });
    return const SizedBox.shrink();
  }

  /// 一段扫到的原文 → 能填表的那份请求（或一句「这张不行」）。
  ///
  /// 现行二维码印的是封套（[FnthinkPairingQrEnvelope.open] 解出来才是明文载荷）；
  /// 不是封套的文本（旧版明文二维码、粘贴来的配对链接）原样交给同一个
  /// [FnthinkPairingRequest.parse] 判据 —— 判据仍只有包层那一份，这里只多一层拆信封。
  void _handleRaw(String raw) {
    if (_handled || !mounted) return;
    final parsed = FnthinkPairingRequest.parse(
      widget.contract,
      FnthinkPairingQrEnvelope.open(raw) ?? raw,
    );
    final request = parsed.request;
    if (!parsed.ok || request == null) {
      if (!_rejected) setState(() => _rejected = true);
      return;
    }
    _handled = true;
    Navigator.of(context).pop(request);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(title: Text(l10n.fnthinkScanTitle)),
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
      return _withTopScrim(context, l10n, topInset, seam(context, _handleRaw));
    }
    if (_unavailable) return const FnthinkQrScanUnavailable();
    return _withTopScrim(
      context,
      l10n,
      topInset,
      BarcodeScanner(
        controller: _controller,
        onDetect: (capture) => _handleRaw(capture.barcode.text),
        // 这一页只保留自己的顶栏遮罩和底部提示，不要扫描器自带的取景框、
        // 遮罩、手电筒、切镜头、相册按钮。
        overlayBuilder: (context, layout) => const SizedBox.shrink(),
        placeholderBuilder: (context) =>
            const ColoredBox(color: AppColors.cameraScrim),
        errorBuilder: _buildCameraError,
      ),
    );
  }

  /// 取景框 + 顶栏下沿的渐隐遮罩 + 底部那一句。
  ///
  /// 遮罩只给这一页：别的页顶栏底下是页面自己的渐变底，而这里是**相机画面** ——
  /// 白墙 / 纸面 / 模拟器的虚拟场景会把白色标题与返回箭头吃掉（2026-12-18 模拟器实测：
  /// 屏幕顶上整条发白，标题只剩个轮廓）。遮罩由上往下淡出，只托底可读性、不拦触摸。
  Widget _withTopScrim(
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
        _buildNoteOverlay(context, l10n),
      ],
    );
  }

  /// 压在取景框下沿的一句短说：正常是「对准哪里」，判过一张废码之后换成「换一张再扫」。
  Widget _buildNoteOverlay(BuildContext context, AppLocalizations l10n) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 24 + MediaQuery.paddingOf(context).bottom,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context).withValues(alpha: 0.92),
            // 10 不是卡片的 12：这是压在取景画面上的一条提示条、不是一张卡片，不要卡片的阴影。
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            _rejected ? l10n.fnthinkScanRejected : l10n.fnthinkScanHint,
            key: ValueKey(
              _rejected ? 'fnthink-scan-rejected' : 'fnthink-scan-hint',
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
    );
  }
}

/// 相机打不开时的降级那一屏（没有相机 / 没给相机权限 / 模拟器没配摄像头）。
///
/// 公开成独立件是为了让 widget 用例直接泵它：真机上只有平台通道报错才走得到这里。
class FnthinkQrScanUnavailable extends StatelessWidget {
  const FnthinkQrScanUnavailable({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final topInset = kToolbarHeight + MediaQuery.paddingOf(context).top;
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
              l10n.fnthinkScanUnavailable,
              key: const ValueKey('fnthink-scan-unavailable'),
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
