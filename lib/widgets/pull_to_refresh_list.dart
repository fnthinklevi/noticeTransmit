import 'package:cupertino_ui/cupertino_ui.dart';

/// 列表/内容页的 **Cupertino 下拉刷新壳** —— 全站唯一构造
/// `CupertinoSliverRefreshControl(` 的地方（守卫③见
/// `test/architecture/ui_style_guards_test.dart`）。
///
/// 为什么收成组件而不是每页各写一遍 `CustomScrollView`：base.md ③ 要求下拉刷新用
/// `CustomScrollView` + `CupertinoSliverRefreshControl`，而 `RefreshIndicator` 依赖
/// `MaterialLocalizations`（纯 Cupertino 树里红屏）。各页自己搭 sliver 的话，
/// "哪一页用的是哪一件"就会重新散落 —— 与 T05 长按菜单、T06 确认框同一条理由。
class PullToRefreshList extends StatelessWidget {
  const PullToRefreshList({
    super.key,
    required this.onRefresh,
    required this.children,
    this.header,
    this.emptyChild,
    this.padding = EdgeInsets.zero,
    this.topInset = 0,
  });

  /// 拉下来那一发。返回的 Future 结束之前转圈不退 ⇒ 这一发要把"重探"真的做完，
  /// 而不是起了个头就交回（否则徽标在圈退了之后才变，用户以为没刷新）。
  final Future<void> Function() onRefresh;

  /// 空态与列表态共用的顶部内容（如模块引导条）。
  ///
  /// 必须放在 sliver 壳的固定位置，不能分别塞进 `emptyChild` 和 `children`：
  /// 异步加载从空态切到列表态时，两处是不同元素树位置，引导条会被销毁重建，
  /// 已读标记已经在首次挂载时消费掉，重建后的新实例就再也不显示了。
  final Widget? header;

  /// 有内容时的每一格（顺序即屏幕顺序）。
  final List<Widget> children;

  /// 传了就画它、且**不滚动**（占满视口）—— 空态没有"上面还有内容"这回事，
  /// 但下拉仍然要能触发重探，所以它同样在这个壳里、而不是另开一条分支。
  final Widget? emptyChild;

  final EdgeInsets padding;

  /// 顶栏后方要空出的高度（`kToolbarHeight + 状态栏`），**放在刷新控件之上**。
  ///
  /// 干什么用：页面开 `extendBodyBehindAppBar: true` 让内容从玻璃顶栏下面经过后，
  /// 滚动视口从 y=0 起，`CupertinoSliverRefreshControl` 的转圈会正好生在顶栏里 ——
  /// 玻璃 chrome 那一档 tint 不透明到 85%，用户拉起下拉却看不到圈，以为没反应。
  /// 先把这段高度垫在刷新控件前面，转圈就落在顶栏下沿。
  ///
  /// 为什么不并进 [padding]：padding 在刷新控件**之后**，那样圈仍在顶栏里。
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final empty = emptyChild;
    return CustomScrollView(
      slivers: [
        if (topInset > 0) SliverToBoxAdapter(child: SizedBox(height: topInset)),
        CupertinoSliverRefreshControl(onRefresh: onRefresh),
        if (header != null) SliverToBoxAdapter(child: header),
        if (empty != null)
          SliverFillRemaining(hasScrollBody: false, child: empty)
        else
          SliverPadding(
            padding: padding,
            sliver: SliverList(delegate: SliverChildListDelegate(children)),
          ),
      ],
    );
  }
}
