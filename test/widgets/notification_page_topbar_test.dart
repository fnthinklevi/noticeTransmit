import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/pages/notification_page.dart';
import 'package:notice_transmit/services/module_guide.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/module_guide.dart';

/// 首页顶栏**除统一的模块使用引导问号外，不许有别的按钮**。
///
/// 来历：T43（`fd4fce7`，2026-10-06）曾在这里加过三格（设置／推送历史／添加设备），
/// 维护者当天判为多此一举并全部删除 —— 三格的目标都另有路：设置＝底部「更多」tab，
/// 历史＝本页那张入口卡，配对名单＝幻念推送页与通知引擎页各有一处。
///
/// 1.7（各模块初次使用引导）要求每个模块都保留 `? / 引导` 手动重看入口，
/// 因此首页顶栏只放这一枚 `ModuleGuideAction`；原先那三格仍然不许回来。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget page() {
    return AppRoot(
      locale: const Locale('zh'),
      dark: false,
      home: NotificationPage(
        notificationPermissionGranted: true,
        foregroundServiceRunning: true,
        pushActive: true,
        notificationCount: 3,
        onStartService: () {},
        onStopService: () {},
        onResumePush: () {},
        onOpenNotificationForwardingSettings: () {},
        onRefresh: () async {},
        onOpenHistory: () {},
        onOpenPermissionSettings: () {},
        onOpenChannelStatus: () {},
      ),
    );
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
  }

  testWidgets('顶栏只保留首页使用引导问号（旧三格已被判为多余并删除）', (tester) async {
    await pump(tester);

    final bar = tester.widget<AppBar>(find.byType(AppBar).first);
    final actions = bar.actions ?? const <Widget>[];
    expect(actions.length, 1, reason: '首页顶栏只允许 1.7 统一引导入口这一枚按钮，别默认"顶栏空着浪费"。');
    expect(actions.single, isA<ModuleGuideAction>());
    expect(
      (actions.single as ModuleGuideAction).topic,
      ModuleGuideTopic.home,
      reason: '首页顶栏那一枚必须是首页自己的使用引导入口',
    );
    for (final key in [
      'home-bar-settings',
      'home-bar-history',
      'home-bar-add-device',
    ]) {
      expect(
        find.byKey(ValueKey<String>(key)),
        findsNothing,
        reason: '顶栏那一格的 key「$key」又回来了',
      );
    }
  });

  testWidgets('标题仍在，且首页那张历史卡还是唯一的「历史记录」入口', (tester) async {
    await pump(tester);

    final bar = tester.widget<AppBar>(find.byType(AppBar).first);
    expect((bar.title as Text).data, '通知推送助手');
    // 删顶栏不该顺手把入口删掉：历史这件事仍然有一格能进。
    // 标签与历史页标题同一份词（T207），这里读 l10n，不写死那个值。
    final l10n = AppLocalizations.of(
      tester.element(find.byType(NotificationPage)),
    );
    expect(find.text(l10n.pushHistory), findsWidgets);
  });
}
