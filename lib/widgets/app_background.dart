import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// 全站背景层：一层极浅的纵向渐变 + 两枚品牌色光斑。
///
/// 只画一次、包在 [RepaintBoundary] 里，页面滚动不会让它重绘。页面自己的
/// Scaffold 底色必须透明，才能看见这层（见 `app_theme.dart`）。
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppGlassTokens.of(context);
    return RepaintBoundary(
      child: CustomPaint(painter: _AppBackgroundPainter(tokens), child: child),
    );
  }
}

class _AppBackgroundPainter extends CustomPainter {
  const _AppBackgroundPainter(this.tokens);

  final AppGlassTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[tokens.pageTop, tokens.pageBottom],
        ).createShader(rect),
    );

    _paintGlow(
      canvas,
      center: Offset(size.width * 0.92, -size.width * 0.08),
      radius: size.width * 0.9,
      color: tokens.glowBlue,
    );
    _paintGlow(
      canvas,
      center: Offset(size.width * 0.02, size.height * 1.02),
      radius: size.width * 0.95,
      color: tokens.glowPurple,
    );
    // 底栏正后方再放一枚冷色光斑：玻璃条没有色差就只是「半透明白板」，
    // 这一枚让 tint / blur 在浅色主题里也读得出来。
    _paintGlow(
      canvas,
      center: Offset(size.width * 0.78, size.height * 0.94),
      radius: size.width * 0.55,
      color: tokens.glowBlue,
    );
  }

  void _paintGlow(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[color, color.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _AppBackgroundPainter oldDelegate) {
    return oldDelegate.tokens != tokens;
  }
}
