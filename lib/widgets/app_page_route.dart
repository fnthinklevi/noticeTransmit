import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'app_background.dart';

/// 全站子页的统一转场：`GlassPageRoute` 的圆角视差 + 自带一层不透明背景。
///
/// 背景层现在是挂在 `CupertinoApp` 外面的，页面自己的 `Scaffold` 又是透明的；
/// 如果子页直接 push，上一页会从透明页面里透出来（进「温度推送」时能看到
/// 「通知引擎」的卡片和底栏同时压在下面）。这里给每条子页路由再铺一层同一张
/// 渐变背景：它随页面一起滑动，既保留全站背景，又把上一页真正盖住。
class AppPageRoute<T> extends GlassPageRoute<T> {
  AppPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
  });

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return AppBackground(
      child: super.buildPage(context, animation, secondaryAnimation),
    );
  }
}
