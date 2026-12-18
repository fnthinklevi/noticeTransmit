import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 玻璃材质的三种用途。tint 的实度按"内容卡 < chrome < 弹层"递增：
/// 越靠近可交互/可读的部件，越不能让背景透进来。
enum GlassSurfaceVariant { card, chrome, dialog }

/// 全站唯一的玻璃表面实现（`BackdropFilter` 只允许出现在本文件）。
///
/// 结构：外阴影 → 圆角裁剪 → 背景模糊 → tint 渐变 + 1px rim + 顶部高光。
/// 对比度不足（系统"增强对比度"开启）时退化为不透明卡片，保证文字可读。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding,
    this.margin,
    this.variant = GlassSurfaceVariant.card,
    this.blurSigma,
    this.showShadow = true,
    this.flushWithTop = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final GlassSurfaceVariant variant;
  final double? blurSigma;
  final bool showShadow;

  /// 这块玻璃是不是「贴着屏幕最顶边的一整条 chrome」（玻璃顶栏）。
  ///
  /// 开 true 会连带三件事，都是「贴到物理屏幕边缘」的直接后果：
  /// 1. **不画顶边**的 1px 高光与顶部 rim —— 高光本来是给悬空的玻璃边受光用的，
  ///    贴到屏幕边缘就变成一道 1px 白缝（2026-12-18 模拟器截图里肉眼可见，维护者当场点出）；
  /// 2. **只留底边一条 rim** 当分隔线，左右两边贴在屏幕侧边、画了也看不见；
  /// 3. **底色取单一 tint、不铺渐变、不叠斜向高光** —— 顶栏横跨整个屏宽、又紧贴屏幕顶边，
  ///    渐变在这么长一条上会被读成「状态栏那一格和下面不是一个色」（维护者原话：
  ///    「这一块的色差明显不协调……底色一致不是更美观吗」）；单色之后整条一个底色，
  ///    材质靠模糊与底边 rim 表达，不靠明暗过渡。
  ///
  /// 只给贴边整条用，因此调用方必须传 `BorderRadius.zero`（圆角 + 非均匀边会自相矛盾）。
  final bool flushWithTop;

  @override
  Widget build(BuildContext context) {
    final tokens = AppGlassTokens.of(context);
    final solid = MediaQuery.of(context).highContrast;

    if (solid) {
      return Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.cardBg(context),
          borderRadius: borderRadius,
          border: flushWithTop
              // 贴边条只留底边：顶边画了就是屏幕顶端的一道白缝。
              ? Border(
                  bottom: BorderSide(
                    color: AppColors.separator(context),
                    width: 0.5,
                  ),
                )
              : Border.all(color: AppColors.separator(context), width: 0.5),
        ),
        child: child,
      );
    }

    final (Color tintTop, Color tintBottom, double sigma) = switch (variant) {
      GlassSurfaceVariant.card => (
        tokens.tintTop,
        tokens.tintBottom,
        tokens.blurSigma,
      ),
      GlassSurfaceVariant.chrome => (
        tokens.chromeTintTop,
        tokens.chromeTintBottom,
        tokens.chromeBlurSigma,
      ),
      GlassSurfaceVariant.dialog => (
        tokens.dialogTintTop,
        tokens.dialogTintBottom,
        tokens.dialogBlurSigma,
      ),
    };

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: showShadow
            ? <BoxShadow>[
                BoxShadow(
                  color: tokens.shadow,
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: blurSigma ?? sigma,
            sigmaY: blurSigma ?? sigma,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              // 贴边条只要一个底色（见 flushWithTop 第 3 条）；其余玻璃走斜向渐变。
              color: flushWithTop ? tintTop : null,
              gradient: flushWithTop
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[tintTop, tintBottom],
                    ),
              border: flushWithTop
                  // 贴边条只留底边一条 rim：顶边那条会变成屏幕顶端的一道白缝
                  // （实测顶行 #7A，第 3 行就回落到 #20，肉眼就是一根亮线）。
                  ? Border(bottom: BorderSide(color: tokens.rim, width: 0.5))
                  : Border.all(color: tokens.rim, width: 0.5),
            ),
            child: Stack(
              children: <Widget>[
                if (!flushWithTop)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: IgnorePointer(
                      child: ColoredBox(color: tokens.highlight),
                    ),
                  ),
                Padding(padding: padding ?? EdgeInsets.zero, child: child),
                // 斜向高光：只在左上角起一层很淡的反射，给玻璃一条「受光面」。
                // 铺满全层而不是只画 1px 顶边，否则深色主题下看不出材质。
                // 贴边条不叠这层：它同样是「一半亮一半暗」的来源。
                if (!flushWithTop)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: borderRadius,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              tokens.highlight.withValues(alpha: 0.12),
                              tokens.highlight.withValues(alpha: 0.0),
                              tokens.highlight.withValues(alpha: 0.04),
                            ],
                            stops: const <double>[0.0, 0.42, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 玻璃顶栏（三个主 tab 用）。贴边、无外阴影，只留底部一条 rim 当分隔线。
///
/// ⚠ 调用页必须同时开 `Scaffold(extendBodyBehindAppBar: true)` 并给 body 补
/// `kToolbarHeight + MediaQuery.paddingOf(context).top` 的顶部 inset：
/// - 不开 extendBodyBehindAppBar，`flexibleSpace` 只能糊到页面底色（一层均匀渐变），
///   观感是一块灰条，内容永远不会从玻璃下面经过 —— 那就不叫玻璃；
/// - 不补 inset，首行内容会被顶栏盖住（`extendBodyBehindAppBar` 之后 body 从 y=0 起）。
///
/// 为什么不用 `GlassSurface` 直接包 `AppBar`：`AppBar` 自己就是 Material，把它塞进
/// 裁剪层会丢掉 `Scaffold` 给它算好的工具栏高度与状态栏内边距；`flexibleSpace`
/// 是官方给的「贴在工具栏背后」的槽位，正好给玻璃用。
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.bottom,
    this.centerTitle = true,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool centerTitle;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle,
      title: title,
      leading: leading,
      actions: actions,
      bottom: bottom,
      // 顶栏是「固定 chrome」：用 chrome 那一档更实的 tint，滚动内容经过时
      // 图标与标题仍然可读；弹层那一档留给 dialog。
      // flushWithTop：贴着屏幕顶边，所以不画顶边高光/rim，tint 走竖向渐变。
      flexibleSpace: const GlassSurface(
        variant: GlassSurfaceVariant.chrome,
        borderRadius: BorderRadius.zero,
        showShadow: false,
        flushWithTop: true,
        child: SizedBox.expand(),
      ),
    );
  }
}

/// 玻璃弹层里的一个动作。形状对齐 `CupertinoDialogAction`，但由本仓画，
/// 这样背景、分隔线、禁用态才能和玻璃面同属一套材质。
class GlassDialogAction {
  const GlassDialogAction({
    required this.label,
    this.onPressed,
    this.key,
    this.isDefaultAction = false,
    this.isDestructiveAction = false,
    this.textStyle,
  });

  final String label;
  final VoidCallback? onPressed;
  final Key? key;
  final bool isDefaultAction;
  final bool isDestructiveAction;
  final TextStyle? textStyle;

  bool get enabled => onPressed != null;
}

/// 玻璃弹层（表单 / 输入 / 进度 / 选择共用）。
///
/// 只负责形状：标题、内容、动作由调用方给；滚动、宽度上限、动作行分隔线在这里收口。
/// 内容区套一层透明 `Material`：调用方会塞 Material `TextField` / `InkWell`，
/// 少了它就抛 "No Material widget found"（`IosFormDialog` 旧注释里那条坑）。
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    this.title,
    required this.content,
    this.actions = const <GlassDialogAction>[],
  });

  final String? title;
  final Widget content;
  final List<GlassDialogAction> actions;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.74;
    final horizontalInset = media.size.width < 360 ? 20.0 : 32.0;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalInset,
          vertical: 24,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 320, maxHeight: maxHeight),
          child: GlassSurface(
            variant: GlassSurfaceVariant.dialog,
            borderRadius: const BorderRadius.all(Radius.circular(26)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Text(
                      title!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryLabel(context),
                      ),
                    ),
                  ),
                Flexible(
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      title == null ? 16 : 10,
                      16,
                      16,
                    ),
                    child: DefaultTextStyle(
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: AppColors.primaryLabel(context),
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: content,
                      ),
                    ),
                  ),
                ),
                if (actions.isNotEmpty) _buildActions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    final dividerColor = AppColors.separator(context);
    final verticalDivider = Container(width: 0.5, color: dividerColor);
    final horizontalDivider = Container(height: 0.5, color: dividerColor);

    if (actions.length <= 2) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          horizontalDivider,
          IntrinsicHeight(
            child: Row(
              children: <Widget>[
                for (int i = 0; i < actions.length; i++) ...<Widget>[
                  if (i > 0) verticalDivider,
                  Expanded(child: _GlassDialogButton(action: actions[i])),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        horizontalDivider,
        for (int i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) horizontalDivider,
          _GlassDialogButton(action: actions[i]),
        ],
      ],
    );
  }
}

class _GlassDialogButton extends StatelessWidget {
  const _GlassDialogButton({required this.action});

  final GlassDialogAction action;

  @override
  Widget build(BuildContext context) {
    final Color color;
    if (!action.enabled) {
      color = AppColors.tertiaryLabel(context);
    } else if (action.isDestructiveAction) {
      color = AppColors.systemRed(context);
    } else {
      color = action.textStyle?.color ?? AppColors.systemBlue(context);
    }

    return Semantics(
      button: true,
      enabled: action.enabled,
      label: action.label,
      child: GestureDetector(
        key: action.key,
        behavior: HitTestBehavior.opaque,
        onTap: action.onPressed,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Text(
              action.label,
              // 调用点给了字族/字号就照抄（取消那枚 16pt、保存 17pt 是两套既有口径），
              // 颜色只在「没给 / 被禁用」时才由外壳接管 —— 禁用必须一眼看出点不动。
              style:
                  (action.textStyle ??
                          const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w400,
                          ))
                      .copyWith(color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部弹层的玻璃外壳。`showModalBottomSheet` 的 surface 必须是透明的，
/// 否则 Material 的底色会盖在模糊层上，玻璃就只剩一圈阴影。
class GlassSheetSurface extends StatelessWidget {
  const GlassSheetSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: GlassSurface(
        variant: GlassSurfaceVariant.chrome,
        borderRadius: const BorderRadius.all(Radius.circular(26)),
        padding: const EdgeInsets.only(bottom: 6),
        child: child,
      ),
    );
  }
}
