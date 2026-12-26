import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'app_colors.dart';

class AppTheme {
  static ThemeData _buildTheme({
    required Brightness brightness,
    required AppThemeColors colors,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.systemBlue,
        brightness: brightness,
        // v1.59：文本选择工具栏容器色取自 colorScheme.surface（Flutter
        // `_TextSelectionToolbarContainer._getColor` 实测），改 surface 才能让
        // 工具栏底色 = 应用卡片色（否则深色模式偏黑 #111318，与卡片 #1C1C1E 不一致）。
        // 影响面：M3 的 Card/Dialog/BottomSheet/Menu 默认取 surfaceContainer* 系列，
        // 项目 83 处容器又显式设了 AppColors.cardBg —— 因此本改动实际只作用于
        // 文本选择工具栏等直接消费 surface 的少数组件。
        surface: colors.cardBg,
        // 其余 M3 浮层（菜单/日期选择器等）同样统一为卡片色
        surfaceContainerHighest: colors.cardBg,
      ),
      // v1.59：文本选择高亮 / 光标 / 手柄统一为应用蓝（各机型渲染一致，
      // Flutter 自绘、不走厂商系统样式）。工具栏容器为 44px 胶囊（圆角 22），
      // 底色见上方 colorScheme.surface。
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: colors.systemBlue.withValues(alpha: 0.25),
        cursorColor: colors.systemBlue,
        selectionHandleColor: colors.systemBlue,
      ),
      scaffoldBackgroundColor: Colors.transparent,
      extensions: <ThemeExtension<dynamic>>[colors],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.primaryLabel,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        // 状态栏图标必须按主题亮暗显式指定，不能让它自己推：
        // `AppBar` 的兜底是 `ThemeData.estimateBrightnessForColor(effectiveBackgroundColor)`，
        // 而顶栏底色是 `Colors.transparent`（通道 0,0,0）⇒ `computeLuminance()` ≈ 0
        // ⇒ 判成深色 ⇒ 在浅色玻璃（tint 白 85%）上画**白色**时钟与信号格，肉眼几乎看不见。
        // 这里只给状态栏亮度 + 透明底色，导航栏字段留 null（= 不改动），
        // 免得把底栏刷成一块黑条。
        // 为什么要显式写 `statusBarColor: transparent`：窗口级的状态栏色来自 Android
        // 主题（`android:statusBarColor`），而 `Theme.*.NoTitleBar` 跨 API 档位继承到的
        // 默认色并不都是透明 —— 一旦那个值不是透明，系统会在状态栏那一格铺一层半透明纱
        // （≈30% 黑），表现就是「状态栏比玻璃顶栏暗一截、中间一道硬边」。Flutter 这边
        // 每帧重新声明一次，就不再依赖主题解析结果。
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: brightness, // iOS 侧：亮色主题写 light
        ),
        titleTextStyle: TextStyle(
          color: colors.primaryLabel,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        color: colors.cardBg,
        shadowColor: colors.cardShadow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        minLeadingWidth: 32,
        minTileHeight: 44,
        iconColor: colors.systemBlue,
      ),
      dividerTheme: DividerThemeData(
        color: colors.separator,
        space: 1,
        thickness: 0.5,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          foregroundColor: colors.systemBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        height: 50,
        // iOS tab bar 没有 M3 那颗大号 pill；选中态只靠图标/文字变蓝。
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: colors.systemBlue,
            );
          }
          return TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: colors.secondaryLabel,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colors.systemBlue);
          }
          return IconThemeData(color: colors.secondaryLabel);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.inputBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.separator),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.separator),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.systemBlue),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.systemRed),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.systemRed),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        isDense: true,
        hintStyle: TextStyle(color: colors.tertiaryLabel),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.cardBg,
        contentTextStyle: TextStyle(color: colors.primaryLabel, fontSize: 14),
        actionTextColor: colors.systemBlue,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 17),
        bodyMedium: TextStyle(fontSize: 15),
        bodySmall: TextStyle(fontSize: 13),
        titleLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }

  static ThemeData lightTheme() {
    final colors = AppThemeColors.light();
    return _buildTheme(brightness: Brightness.light, colors: colors);
  }

  static ThemeData darkTheme() {
    final colors = AppThemeColors.dark();
    return _buildTheme(brightness: Brightness.dark, colors: colors);
  }
}
