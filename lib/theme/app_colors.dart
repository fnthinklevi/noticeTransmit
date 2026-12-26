import 'package:material_ui/material_ui.dart';

class AppThemeColors extends ThemeExtension<AppThemeColors> {
  final Color bgColor;
  final Color cardBg;
  final Color separator;
  final Color primaryLabel;
  final Color secondaryLabel;
  final Color tertiaryLabel;
  final Color inputBg;
  final Color systemBlue;
  final Color systemGreen;
  final Color systemOrange;
  final Color systemRed;
  final Color systemPurple;
  final Color systemCyan;
  final Color systemYellow;
  final Color systemGray;
  final Color cardShadow;
  final Color dialogSurface;

  const AppThemeColors({
    required this.bgColor,
    required this.cardBg,
    required this.separator,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.inputBg,
    required this.systemBlue,
    required this.systemGreen,
    required this.systemOrange,
    required this.systemRed,
    required this.systemPurple,
    required this.systemCyan,
    required this.systemYellow,
    required this.systemGray,
    required this.cardShadow,
    required this.dialogSurface,
  });

  factory AppThemeColors.light() {
    return const AppThemeColors(
      bgColor: Color(0xFFF2F2F7),
      cardBg: Color(0xFFFFFFFF),
      separator: Color(0xFFE5E5EA),
      primaryLabel: Color(0xFF000000),
      secondaryLabel: Color(0xFF8E8E93),
      tertiaryLabel: Color(0xFFC7C7CC),
      inputBg: Color(0xFFF2F2F7),
      systemBlue: AppColors.blue,
      systemGreen: AppColors.green,
      systemOrange: Color(0xFFFF9500),
      systemRed: AppColors.red,
      systemPurple: Color(0xFFAF52DE),
      systemCyan: Color(0xFF5AC8FA),
      systemYellow: Color(0xFFFFCC00),
      systemGray: Color(0xFFF2F2F7),
      cardShadow: Color(0x0F000000),
      dialogSurface: Color(0xFFDDDDDD),
    );
  }

  factory AppThemeColors.dark() {
    return const AppThemeColors(
      bgColor: Color(0xFF000000),
      cardBg: Color(0xFF1C1C1E),
      separator: Color(0xFF38383A),
      primaryLabel: Color(0xFFFFFFFF),
      secondaryLabel: Color(0xFF8E8E93),
      tertiaryLabel: Color(0xFF48484A),
      inputBg: Color(0xFF2C2C2E),
      systemBlue: Color(0xFF0A84FF),
      systemGreen: Color(0xFF30D158),
      systemOrange: Color(0xFFFF9F0A),
      systemRed: Color(0xFFFF453A),
      systemPurple: Color(0xFFBF5AF2),
      systemCyan: Color(0xFF64D2FF),
      systemYellow: Color(0xFFFFD60A),
      systemGray: Color(0xFF2C2C2E),
      cardShadow: Color(0x3D000000),
      dialogSurface: Color(0xFF2A2A2A),
    );
  }

  @override
  ThemeExtension<AppThemeColors> copyWith({
    Color? bgColor,
    Color? cardBg,
    Color? separator,
    Color? primaryLabel,
    Color? secondaryLabel,
    Color? tertiaryLabel,
    Color? inputBg,
    Color? systemBlue,
    Color? systemGreen,
    Color? systemOrange,
    Color? systemRed,
    Color? systemPurple,
    Color? systemCyan,
    Color? systemYellow,
    Color? systemGray,
    Color? cardShadow,
    Color? dialogSurface,
  }) {
    return AppThemeColors(
      bgColor: bgColor ?? this.bgColor,
      cardBg: cardBg ?? this.cardBg,
      separator: separator ?? this.separator,
      primaryLabel: primaryLabel ?? this.primaryLabel,
      secondaryLabel: secondaryLabel ?? this.secondaryLabel,
      tertiaryLabel: tertiaryLabel ?? this.tertiaryLabel,
      inputBg: inputBg ?? this.inputBg,
      systemBlue: systemBlue ?? this.systemBlue,
      systemGreen: systemGreen ?? this.systemGreen,
      systemOrange: systemOrange ?? this.systemOrange,
      systemRed: systemRed ?? this.systemRed,
      systemPurple: systemPurple ?? this.systemPurple,
      systemCyan: systemCyan ?? this.systemCyan,
      systemYellow: systemYellow ?? this.systemYellow,
      systemGray: systemGray ?? this.systemGray,
      cardShadow: cardShadow ?? this.cardShadow,
      dialogSurface: dialogSurface ?? this.dialogSurface,
    );
  }

  @override
  ThemeExtension<AppThemeColors> lerp(
    ThemeExtension<AppThemeColors>? other,
    double t,
  ) {
    if (other is! AppThemeColors) return this;
    return AppThemeColors(
      bgColor: Color.lerp(bgColor, other.bgColor, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      separator: Color.lerp(separator, other.separator, t)!,
      primaryLabel: Color.lerp(primaryLabel, other.primaryLabel, t)!,
      secondaryLabel: Color.lerp(secondaryLabel, other.secondaryLabel, t)!,
      tertiaryLabel: Color.lerp(tertiaryLabel, other.tertiaryLabel, t)!,
      inputBg: Color.lerp(inputBg, other.inputBg, t)!,
      systemBlue: Color.lerp(systemBlue, other.systemBlue, t)!,
      systemGreen: Color.lerp(systemGreen, other.systemGreen, t)!,
      systemOrange: Color.lerp(systemOrange, other.systemOrange, t)!,
      systemRed: Color.lerp(systemRed, other.systemRed, t)!,
      systemPurple: Color.lerp(systemPurple, other.systemPurple, t)!,
      systemCyan: Color.lerp(systemCyan, other.systemCyan, t)!,
      systemYellow: Color.lerp(systemYellow, other.systemYellow, t)!,
      systemGray: Color.lerp(systemGray, other.systemGray, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      dialogSurface: Color.lerp(dialogSurface, other.dialogSurface, t)!,
    );
  }
}

/// 液态玻璃（Liquid Glass）的材质令牌。
///
/// 只放在色板里，页面与组件不得再写 `Color(0x…)`：玻璃的 tint / rim / 高光
/// 是同一套材质事实，散落到各页就会在明暗两套里各漂一版。
class AppGlassTokens {
  const AppGlassTokens({
    required this.pageTop,
    required this.pageBottom,
    required this.glowBlue,
    required this.glowPurple,
    required this.tintTop,
    required this.tintBottom,
    required this.chromeTintTop,
    required this.chromeTintBottom,
    required this.dialogTintTop,
    required this.dialogTintBottom,
    required this.rim,
    required this.highlight,
    required this.shadow,
    required this.blurSigma,
    required this.chromeBlurSigma,
    required this.dialogBlurSigma,
  });

  final Color pageTop;
  final Color pageBottom;
  final Color glowBlue;
  final Color glowPurple;

  /// 普通玻璃卡（背景层之上的内容块）。
  final Color tintTop;
  final Color tintBottom;

  /// 导航栏 / 悬浮 chrome：比内容卡更实一档，保证图标文字在滚动内容上可读。
  final Color chromeTintTop;
  final Color chromeTintBottom;

  /// 弹层：再实一档，避免表单字段在复杂背景上对比度不足。
  final Color dialogTintTop;
  final Color dialogTintBottom;

  final Color rim;
  final Color highlight;
  final Color shadow;

  final double blurSigma;
  final double chromeBlurSigma;
  final double dialogBlurSigma;

  static AppGlassTokens of(BuildContext context) =>
      AppColors.isDark(context) ? dark : light;

  static const AppGlassTokens light = AppGlassTokens(
    pageTop: Color(0xFFF4F7FD),
    pageBottom: Color(0xFFDDE4F2),
    glowBlue: Color(0x33007AFF),
    glowPurple: Color(0x2EAF52DE),
    tintTop: Color(0x99FFFFFF),
    tintBottom: Color(0x66FFFFFF),
    chromeTintTop: Color(0xD9FFFFFF),
    chromeTintBottom: Color(0xB3FFFFFF),
    dialogTintTop: Color(0xE6FFFFFF),
    dialogTintBottom: Color(0xCCFFFFFF),
    rim: Color(0x99FFFFFF),
    highlight: Color(0x80FFFFFF),
    shadow: Color(0x1F000000),
    blurSigma: 18,
    chromeBlurSigma: 20,
    dialogBlurSigma: 22,
  );

  static const AppGlassTokens dark = AppGlassTokens(
    pageTop: Color(0xFF050506),
    pageBottom: Color(0xFF0C0D11),
    glowBlue: Color(0x330A84FF),
    glowPurple: Color(0x2EBF5AF2),
    tintTop: Color(0x991C1C1E),
    tintBottom: Color(0x661C1C1E),
    chromeTintTop: Color(0xCC1C1C1E),
    chromeTintBottom: Color(0x991C1C1E),
    dialogTintTop: Color(0xE61C1C1E),
    dialogTintBottom: Color(0xCC1C1C1E),
    rim: Color(0x40FFFFFF),
    highlight: Color(0x33FFFFFF),
    shadow: Color(0x66000000),
    blurSigma: 18,
    chromeBlurSigma: 20,
    dialogBlurSigma: 22,
  );
}

class AppColors {
  static AppThemeColors of(BuildContext context) {
    return Theme.of(context).extension<AppThemeColors>() ??
        AppThemeColors.light();
  }

  static bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  static Color bgColor(BuildContext context) => of(context).bgColor;
  static Color cardBg(BuildContext context) => of(context).cardBg;
  static Color separator(BuildContext context) => of(context).separator;
  static Color primaryLabel(BuildContext context) => of(context).primaryLabel;
  static Color secondaryLabel(BuildContext context) =>
      of(context).secondaryLabel;
  static Color tertiaryLabel(BuildContext context) => of(context).tertiaryLabel;
  static Color inputBg(BuildContext context) => of(context).inputBg;
  static Color systemBlue(BuildContext context) => of(context).systemBlue;
  static Color systemGreen(BuildContext context) => of(context).systemGreen;
  static Color systemOrange(BuildContext context) => of(context).systemOrange;
  static Color systemRed(BuildContext context) => of(context).systemRed;
  static Color systemPurple(BuildContext context) => of(context).systemPurple;
  static Color systemCyan(BuildContext context) => of(context).systemCyan;
  static Color systemYellow(BuildContext context) => of(context).systemYellow;
  static Color systemGray(BuildContext context) => of(context).systemGray;
  static Color cardShadow(BuildContext context) => of(context).cardShadow;
  static Color dialogSurface(BuildContext context) => of(context).dialogSurface;

  static const Color blue = Color(0xFF007AFF);
  static const Color green = Color(0xFF34C759);
  static const Color red = Color(0xFFFF3B30);
  static const Color orange = Color(0xFFFF9500);
  static const Color purple = Color(0xFFAF52DE);
  static const Color cyan = Color(0xFF5AC8FA);
  static const Color yellow = Color(0xFFFFCC00);
  static const Color indigo = Color(0xFF5856D6);
  static const Color teal = Color(0xFF00C7BE);
  static const Color pink = Color(0xFFFF2D55);

  /// 模态遮罩。默认 Cupertino barrier 浅色只有 20% 黑，首页红色状态圆的光晕会
  /// 透进半透明弹窗正文；44% 黑把背景压暗一档，同时保留“点外面关掉”的语义。
  static const Color dialogBarrier = Color(0x70000000);

  /// 铺在品牌色/系统色实底上的前景色。白色不是主题色，单独收在这里，
  /// 页面里不写 `Colors.white`。
  static const Color onAccent = Color(0xFFFFFFFF);

  /// WebView 的默认底色。飞书表单本身是白底，首帧/透明时也铺同色，
  /// 避免暗色主题下先闪一块深色再跳白。
  static const Color webViewBackground = Color(0xFFFFFFFF);

  /// 二维码静区白底。`pretty_qr_code` 的默认模块色是黑（`0xFF000000`）：深色主题下
  /// 不垫白底就是黑压黑、扫不出来。对比度是扫码器的物理判据、不跟主题走，所以恒白。
  static const Color qrPlate = Color(0xFFFFFFFF);

  /// 相机取景页顶栏下的渐隐遮罩（由上往下淡出）。只给「顶栏底下是相机画面」那一页：
  /// 白墙 / 纸面 / 模拟器的虚拟场景会把白色标题与返回箭头吃掉（2026-12-18 模拟器实测）。
  static const Color cameraScrim = Color(0xB3000000);

  /// 实底上的次级前景（副标题/辅助说明）。
  static const Color onAccentSecondary = Color(0xB3FFFFFF);

  /// 分组卡/浮层的柔和阴影（8%）。偏移与模糊仍在调用点，按 base §9.1 取 (0,2)/4。
  static const Color shadowSoft = Color(0x14000000);

  /// 通知来源应用的品牌色（与通道品牌表分开：这里说的是「哪类应用发的通知」）。
  static const Color brandWeChat = Color(0xFF07C160);
  static const Color brandQQ = Color(0xFF12B7F5);
  static const Color brandAlipay = Color(0xFF1677FF);

  /// 应用头像/渠道标识的固定色板（按名称哈希取色，不随明暗模式变化）。
  /// 集中在此而非散落在页面里：满足「颜色一律取自 AppColors」的规范，
  /// 且顺序即取色结果，改动会让既有记录的颜色跳变。
  static const List<Color> avatarPalette = <Color>[
    blue,
    orange,
    green,
    red,
    purple,
    indigo,
    teal,
    pink,
    yellow,
  ];
}
