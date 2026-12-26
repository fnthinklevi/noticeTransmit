import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/theme/app_colors.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/card_action_sheet.dart';

/// T05 共用组件的契约。
///
/// 这个组件被六个页面共用（三族通道卡 + 两类规则卡 + 历史记录），所以它自己的
/// 每条行为都必须钉住 —— 一处漂移会同时影响所有入口。
/// 纯 UI 组件：不碰 MethodChannel，因此无需 `stubNativeChannels()`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const zh = Locale('zh');

  Future<void> open(
    WidgetTester tester, {
    required List<CardAction> actions,
    String? title,
  }) async {
    await tester.pumpWidget(
      // harness 用**真根 `AppRoot`**：这枚组件被六个页面共用，而它们在真机上跑的不是
      // `MaterialApp` 那套文字尺寸 —— 用假根 pump 出来的"刚好矮一点、不溢出"是测试
      // 环境的形状，不是用户看到的形状（本仓第一次换真根就撞出 18px 溢出）。
      AppRoot(
        locale: zh,
        dark: false,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => CardActionSheet.show(
                  context,
                  actions: actions,
                  title: title,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('CardActionSheet', () {
    testWidgets('动作由 show() 在弹层 popped 之后统一执行，执行完树上不留弹层与屏障', (tester) async {
      final order = <String>[];
      await open(
        tester,
        title: '值班邮箱',
        actions: [
          CardAction(
            icon: Icons.copy,
            label: '复制它',
            onTap: () => order.add('copy'),
          ),
          CardAction(
            icon: Icons.delete_outline,
            label: '删了它',
            danger: true,
            onTap: () => order.add('delete'),
          ),
        ],
      );

      expect(find.text('值班邮箱'), findsOneWidget);
      expect(find.text('复制它'), findsOneWidget);
      expect(find.text('删了它'), findsOneWidget);

      await tester.tap(find.text('复制它'));
      await tester.pumpAndSettle();

      // ⚠ 这条钉的是 T07-B 真机教训的**可观测面**：动作必须等弹层路由 popped 之后再执行
      // （以前是 ListTile 的 onTap 里"先 pop 再立刻执行"，动作里紧接着 push 的确认框会与
      // 退场中的弹层交叉，真机上留下一片 ModalBarrier ⇒ 整页再也收不到手势）。
      // 交叉本身只在模拟器闸门里看得见（见 `release_walkthrough_test.dart` 5.1 的长按删除
      // 之后还要再长按），这里钉"执行完不留任何模态层"。
      expect(order, ['copy'], reason: '选中的那一项必须被执行，且只执行它');
      expect(find.text('open'), findsOneWidget);
      expect(find.text('删了它'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      // 用户视角的不变量（比"数屏障个数"准）：这套流程走完，页面必须**还能继续操作**。
      // T07-B 的真机缺陷正是"删完一条通道后整页再也收不到手势"，而一片 ignoring 的
      // ModalBarrier 留在树上本身是合法的（路由下场比组件摘除晚一帧），所以这里不数屏障，
      // 直接再开一次弹层 —— 开不出来就是那个缺陷的形状。
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.text('复制它'),
        findsOneWidget,
        reason: '上一轮弹层没退干净 ⇒ 页面再也点不动（真机上表现为长按与点击全部失效）',
      );
    });

    testWidgets('onTap 为 null ⇒ 置灰且点不动（不藏起来，用户要看得见功能存在）', (tester) async {
      var ran = false;
      await open(
        tester,
        actions: [
          CardAction(icon: Icons.copy, label: '可以点', onTap: () => ran = true),
          const CardAction(
            icon: Icons.delete_outline,
            label: '不能删',
            onTap: null,
          ),
        ],
      );
      // 找"不能删"那一项：ListTile 顺序与 actions 顺序一致
      final disabledTile = tester.widget<ListTile>(
        find.ancestor(of: find.text('不能删'), matching: find.byType(ListTile)),
      );
      expect(
        disabledTile.onTap,
        isNull,
        reason: '没有回调时必须整项禁用（置灰靠的是 ListTile.enabled）',
      );
      expect(
        disabledTile.enabled,
        isFalse,
        reason: '藏起来会让用户以为功能不存在；置灰才说明"存在但当前不许"',
      );

      await tester.tap(find.text('不能删'));
      await tester.pumpAndSettle();
      expect(ran, isFalse);
      expect(
        find.text('不能删'),
        findsOneWidget,
        reason: '点禁用项不该把弹层关掉（否则看起来像"点了没反应却丢了上下文"）',
      );
    });

    testWidgets('破坏性动作转红；普通动作不抢色', (tester) async {
      await open(
        tester,
        actions: [
          CardAction(icon: Icons.copy, label: '复制', onTap: () {}),
          CardAction(
            icon: Icons.delete_outline,
            label: '删除',
            danger: true,
            onTap: () {},
          ),
        ],
      );
      Text textOf(String s) => tester.widget<Text>(find.text(s));
      expect(
        textOf('删除').style?.color,
        AppColors.red,
        reason: '危险动作不显红 = 与"复制"看起来一样，误删的机会',
      );
      expect(textOf('复制').style?.color, isNot(AppColors.red));
    });

    testWidgets('弹层不吞水波纹（Material 透明层是必须的）', (tester) async {
      // Flutter 会在 widget test 里直接断言 "ListTile background color or ink
      // splashes may be invisible" —— 本仓库已经撞到过一次，所以这条不是洁癖。
      await open(
        tester,
        actions: [CardAction(icon: Icons.copy, label: '复制', onTap: () {})],
      );
      await tester.longPress(find.text('复制'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('空动作列表不崩（调用方条件构造时可能一条都不给）', (tester) async {
      await open(tester, actions: const []);
      expect(tester.takeException(), isNull);
      expect(find.byType(CardActionSheet), findsOneWidget);
    });

    testWidgets('屏矮到弹层放不下所有动作 ⇒ 动作段自己滚，最后一项滚得到也点得到', (tester) async {
      // 弹层高度上限是屏高的 9/16 ⇒ surface 越矮，动作段越容易超出它。
      // 超出之后的现场是黄黑条纹 + 最后几条动作**永远点不到**。
      await tester.binding.setSurfaceSize(const Size(360, 300));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final order = <String>[];
      await open(
        tester,
        title: '值班邮箱',
        actions: [
          for (var i = 0; i < 5; i++)
            CardAction(
              icon: Icons.copy,
              label: '第${i + 1}项',
              description: '每一项都带一行说明，高度就是这样一条条累上去的',
              onTap: () => order.add('a$i'),
            ),
        ],
      );

      const surfaceHeight = 300.0;
      final last = find.text('第5项');
      expect(find.text('第1项'), findsOneWidget);
      // 先确认"最后一项本来就在视口外"，否则这条用例什么都没验（全都看得见时，
      // 没有滚动兜底也不会红 ⇒ 那是假绿）。
      expect(
        tester.getRect(last).bottom,
        greaterThan(surfaceHeight),
        reason: '最后一项本该在视口外 —— 这一格没成立就说明 surface 造得不够矮',
      );

      await tester.ensureVisible(last);
      await tester.pumpAndSettle();

      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(surfaceHeight),
        reason: '滚完之后最后一项要整条进入视口',
      );
      // 滚到底之后"这是谁的菜单"还得在屏幕上：标题与拖拽条在滚动区**之外**。
      expect(
        tester.getRect(find.text('值班邮箱')).bottom,
        lessThanOrEqualTo(surfaceHeight),
        reason: '标题跟着滚出视口 ⇒ 滚到一半用户不知道自己在改哪一条',
      );
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(order, ['a4'], reason: '点到的必须是滚到眼前的那一条');
    });
  });
}
