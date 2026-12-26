import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/widgets/app_glass.dart';
import 'package:notice_transmit/widgets/app_root.dart';

/// `GlassAppBar` 与 `GlassSurface` 降级路径的组件级断言。
///
/// 为什么单列一份：纯源码守卫只能钉住「写了什么字」，钉不住**布局与树** ——
/// 顶栏高度算错会把首行挤下去；降级分支写对了但 `if` 放错位置，
/// 增强对比度下照样套一层 `BackdropFilter`（用户看到的是「还是糊的」，而源码断言全绿）。
///
/// ⚠ 必须用真根 `AppRoot` pump（`ui_style_guards_test` 禁止 test/ 里另起 `MaterialApp`）：
/// 假根下拿不到真实的 Cupertino 文字尺寸与主题扩展，量出来的顶栏高度不代表装机结果。
Widget _host(Widget child, {bool highContrast = false, double topPadding = 0}) {
  return AppRoot(
    locale: const Locale('zh'),
    dark: false,
    home: highContrast
        ? MediaQuery(
            data: MediaQueryData(
              size: const Size(400, 800),
              highContrast: true,
              padding: EdgeInsets.only(top: topPadding),
            ),
            child: child,
          )
        : MediaQuery(
            data: MediaQueryData(
              size: const Size(400, 800),
              padding: EdgeInsets.only(top: topPadding),
            ),
            child: child,
          ),
  );
}

const Widget _page = Scaffold(
  extendBodyBehindAppBar: true,
  appBar: GlassAppBar(title: Text('通知推送助手')),
  body: SizedBox.expand(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('preferredSize = 工具栏高度（有 bottom 时再加它的高度）', (tester) async {
    const bar = GlassAppBar(title: Text('通知推送助手'));
    expect(bar.preferredSize.height, kToolbarHeight);

    const withBottom = GlassAppBar(
      title: Text('通知推送助手'),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(44),
        child: SizedBox(height: 44),
      ),
    );
    expect(withBottom.preferredSize.height, kToolbarHeight + 44);
  });

  testWidgets('渲染的是真 AppBar：透明底 + flexibleSpace 里一片贴边玻璃', (tester) async {
    await tester.pumpWidget(_host(_page));
    await tester.pumpAndSettle();

    final bar = tester.widget<AppBar>(find.byType(AppBar));
    expect(bar.backgroundColor, Colors.transparent);
    expect(bar.elevation, 0);
    expect(bar.scrolledUnderElevation, 0);
    expect(bar.flexibleSpace, isNotNull);
    // 标题仍以 Text 原样透传（首页顶栏测试按 `title as Text` 取值）。
    expect((bar.title! as Text).data, '通知推送助手');

    final glass = tester.widget<GlassSurface>(find.byType(GlassSurface).first);
    expect(glass.variant, GlassSurfaceVariant.chrome);
    expect(glass.borderRadius, BorderRadius.zero);
    expect(glass.showShadow, isFalse);
    expect(glass.flushWithTop, isTrue);

    // 正常对比度下确实有一层模糊（否则滚动内容会直接压在标题上）。
    expect(find.byType(BackdropFilter), findsWidgets);
  });

  testWidgets('贴边顶栏不染色、不画边框：颜色完全交给页面背景（一个底色）', (tester) async {
    // 这一条钉的是维护者第二次点出的要求：「从通知推送助手标题到底部都是一个底色」。
    // 只要顶层还叠一层 tint、或底边还留一条 rim，顶栏就与页面是两种颜色/多一道线 ——
    // 截图里表现为「状态栏那一格比下面亮」「顶栏下沿一条线」。
    await tester.pumpWidget(_host(_page));
    await tester.pumpAndSettle();

    final decorations = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(GlassSurface),
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .toList();
    expect(decorations, isNotEmpty, reason: '没找到玻璃自己的装饰层');
    for (final decoration in decorations) {
      expect(
        decoration.color,
        anyOf(isNull, Colors.transparent),
        reason: '贴边顶栏不许染色：任何底色都会让它与页面分成两截',
      );
      expect(decoration.gradient, isNull, reason: '贴边顶栏不许铺渐变：整屏宽的渐变会被读成左右色差');
      expect(
        decoration.border,
        isNull,
        reason: '贴边顶栏不许画 rim：底边那条 0.5px 就是「为什么会有一条线」',
      );
    }
  });

  testWidgets('增强对比度 ⇒ 实心降级：玻璃里不再有 BackdropFilter，标题照样画得出', (tester) async {
    await tester.pumpWidget(_host(_page, highContrast: true));
    await tester.pumpAndSettle();

    expect(find.byType(GlassSurface), findsOneWidget);
    // 只数**这片玻璃里**的模糊：`AppRoot` 自己（三方底栏壳）可能带别的模糊，
    // 那不是 `GlassSurface` 的责任。
    expect(
      find.descendant(
        of: find.byType(GlassSurface),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
      reason: '开了增强对比度还套模糊 = 降级没生效',
    );
    expect(find.text('通知推送助手'), findsOneWidget);
  });

  testWidgets('玻璃盖住整条顶栏（含状态栏）：高度 = kToolbarHeight + 状态栏', (tester) async {
    // 这一条钉的是「内容能从状态栏下面穿过去」：玻璃若只盖住工具栏那 56dp，
    // 状态栏那一条就永远只是一块背景色 —— 真机上表现为顶栏上下两种色，很扎眼。
    await tester.pumpWidget(_host(_page, topPadding: 24));
    await tester.pumpAndSettle();

    final barRect = tester.getRect(find.byType(AppBar));
    final glassRect = tester.getRect(find.byType(GlassSurface).first);
    expect(barRect.height, kToolbarHeight + 24);
    expect(glassRect.top, barRect.top);
    expect(glassRect.height, barRect.height);
    expect(glassRect.left, barRect.left);
    expect(glassRect.width, barRect.width);
  });

  testWidgets('GlassSurface 的模糊参数真的落在 ImageFilter 上（不是 identity）', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const Center(
          child: GlassSurface(child: SizedBox(width: 100, height: 100)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final filter = tester.widget<BackdropFilter>(
      find.descendant(
        of: find.byType(GlassSurface),
        matching: find.byType(BackdropFilter),
      ),
    );
    expect(filter.filter, isA<ImageFilter>());
    // 不逐位比对 σ：那是 `AppGlassTokens` 的事，这里只确认它没退成 identity。
    expect(filter.filter, isNot(ImageFilter.blur(sigmaX: 0, sigmaY: 0)));
  });
}
