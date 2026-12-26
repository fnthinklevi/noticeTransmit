import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoAlertDialog, CupertinoSwitch;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/pages/app_filter_page.dart';
import 'package:notice_transmit/services/installed_apps_service.dart';
import 'package:notice_transmit/widgets/app_permission_prompt.dart';
import 'package:notice_transmit/widgets/app_root.dart';

const _channel = MethodChannel('com.fnthink.notice/notification');

/// T90 片29：换真根 `AppRoot`。这一份此前留在假根账上，理由写着"这两页自己还长着
/// AlertDialog"——**那个理由已经过期**（片11 把本页那枚权限引导收进
/// `IosDialogActions.showPermissionGuide`），而留在假根的真实代价是：本页的真形态
/// （Cupertino 那套尺寸与弹层）在这里看不见，换壳时没人被它喊。
Widget _buildApp(Widget home) =>
    AppRoot(locale: const Locale('zh'), dark: false, home: home);

final _installedApps = [
  {'packageName': 'com.alpha.app', 'appName': 'Alpha', 'isSystemApp': false},
  {'packageName': 'com.beta.app', 'appName': 'Beta', 'isSystemApp': false},
  {'packageName': 'com.gamma.app', 'appName': 'Gamma', 'isSystemApp': false},
];

/// Mock 原生通道：有权限 + 返回固定应用列表
///
/// [apps] 缺省用上面那三条「目录外」的假包；T209 那两条要喂目录里的真包名。
void _mockChannel([List<Map<String, dynamic>>? apps]) {
  TestWidgetsFlutterBinding.ensureInitialized();
  // 页面改经 InstalledAppsService 读清单，DI 需先注册（测试不跑 setupLocator）
  if (!GetIt.instance.isRegistered<InstalledAppsService>()) {
    GetIt.instance.registerLazySingleton<InstalledAppsService>(
      () => InstalledAppsService(),
    );
  }
  TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        switch (call.method) {
          case 'canQueryAllPackages':
            return true;
          case 'getCachedInstalledApps':
          case 'getInstalledApps':
            return apps ?? _installedApps;
          default:
            return null;
        }
      });
}

void main() {
  tearDown(() {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  group('AppFilterPage – 已选/未选分组', () {
    testWidgets('未做选择时不显示已选/未选分组，列表平铺', (tester) async {
      _mockChannel();
      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();

      // 三个应用全部平铺展示
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      expect(find.text('Gamma'), findsOneWidget);
      // 无任何分组头（注意：模式提示横幅文案里含"未选"，必须用精确匹配）
      expect(find.text('未选择 0'), findsNothing);
      expect(find.text('未选择 3'), findsNothing);
      expect(find.text('已选择 3'), findsNothing);
    });

    testWidgets('有选择时已选应用置顶，显示已选/未选分组头', (tester) async {
      _mockChannel();
      await tester.pumpWidget(
        _buildApp(
          const AppFilterPage(
            installedApps: [],
            enabledPackages: ['com.alpha.app', 'com.gamma.app'],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 分组头：已选择 2 / 未选择 1（工具栏计数也是"已选择 2"，共 2 处）
      expect(find.text('已选择 2'), findsNWidgets(2));
      expect(find.text('未选择 1'), findsOneWidget);

      // 三个应用都在列表中
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      expect(find.text('Gamma'), findsOneWidget);

      // 已选应用置顶：Alpha/Gamma 排在未选的 Beta 之上
      final alphaTop = tester.getTopLeft(find.text('Alpha')).dy;
      final gammaTop = tester.getTopLeft(find.text('Gamma')).dy;
      final betaTop = tester.getTopLeft(find.text('Beta')).dy;
      expect(alphaTop, lessThan(betaTop));
      expect(gammaTop, lessThan(betaTop));
    });

    testWidgets('B68：选中项被「系统应用」开关隐藏时，分组标题写「已选择 1 / 共 2」', (tester) async {
      // 真机现场（魅族）：chip 写「已选择 5」，分组只有 3 行 —— 差的正是两个系统应用
      // （网络共享服务 / 计步器）。两个数测的不是同一个集合：chip 取真实选中集合，
      // 分组标题取「过滤后可见的行」。两数不等时标题必须把总数也写出来。
      final apps = [
        {
          'packageName': 'com.alpha.app',
          'appName': 'Alpha',
          'isSystemApp': false,
        },
        {
          'packageName': 'com.sys.pedometer',
          'appName': '计步器',
          'isSystemApp': true,
        },
      ];
      _mockChannel(apps);
      await tester.pumpWidget(
        _buildApp(
          const AppFilterPage(
            installedApps: [],
            enabledPackages: ['com.alpha.app', 'com.sys.pedometer'],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 顶部 chip 报真实选中集合（2），分组里只看得见 Alpha 这一行
      expect(find.text('已选择 2'), findsOneWidget);
      expect(find.text('已选择 1 / 共 2'), findsOneWidget);
      expect(find.text('计步器'), findsNothing);

      // 打开「显示系统应用」⇒ 两行都在，标题回到单数（不再出现「/ 共」）
      await tester.tap(find.byType(CupertinoSwitch));
      await tester.pumpAndSettle();
      expect(find.text('已选择 1 / 共 2'), findsNothing);
      expect(find.text('已选择 2'), findsNWidgets(2));
      expect(find.text('计步器'), findsOneWidget);
    });

    testWidgets('取消全部选择后恢复平铺（分组头消失）', (tester) async {
      _mockChannel();
      await tester.pumpWidget(
        _buildApp(
          const AppFilterPage(
            installedApps: [],
            enabledPackages: ['com.alpha.app'],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('已选择 1'), findsWidgets);

      // 点击已选中的 Alpha 取消选择
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();

      expect(find.text('未选择 3'), findsNothing); // 无分组头
      expect(find.text('已选择 1'), findsNothing);
      expect(find.text('已选择 0'), findsOneWidget); // 工具栏计数归零
    });

    testWidgets('无权限：进入弹窗提醒，拒绝后显示提示文案，点击文案发起申请', (tester) async {
      var requestCalls = 0;
      TestWidgetsFlutterBinding.ensureInitialized();
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            switch (call.method) {
              case 'canQueryAllPackages':
                return false;
              case 'requestQueryAllPackagesPermission':
                requestCalls++;
                return true;
              default:
                return null;
            }
          });

      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();

      // 进入页面先弹权限提醒弹窗
      expect(find.text('需要应用列表权限'), findsOneWidget);

      // 选择"拒绝"：不申请权限，列表区域显示提示文案
      await tester.tap(find.text('拒绝'));
      await tester.pumpAndSettle();
      expect(requestCalls, 0);
      expect(find.byType(AppPermissionPrompt), findsOneWidget);
      final promptFinder = find.textContaining('当前无应用列表读取权限');
      expect(promptFinder, findsOneWidget);

      // 点击提示文案：直接发起权限申请
      await tester.tap(promptFinder);
      await tester.pumpAndSettle();
      expect(requestCalls, 1);
    });

    testWidgets('授权后从系统设置返回：提示消失、清单出现', (tester) async {
      var allowed = false;
      TestWidgetsFlutterBinding.ensureInitialized();
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            switch (call.method) {
              case 'canQueryAllPackages':
                return allowed;
              case 'requestQueryAllPackagesPermission':
                allowed = true;
                return true;
              case 'getCachedInstalledApps':
              case 'getInstalledApps':
                return _installedApps;
              default:
                return null;
            }
          });

      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('拒绝'));
      await tester.pumpAndSettle();
      expect(find.byType(AppPermissionPrompt), findsOneWidget);

      await tester.tap(find.textContaining('当前无应用列表读取权限'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.byType(AppPermissionPrompt), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
    });
  });

  group('AppFilterPage – 读不到就退回引导（㊸ 的修复点）', () {
    testWidgets('枚举被 ROM 过滤成 0 条：显示引导文案，而不是"没有找到应用"', (tester) async {
      // 真机形态：canQueryAllPackages 允许扫描（系统不给明确状态），但 getInstalledApplications
      // 返回 0 条 ⇒ 原生判定不可读并返回空。旧代码在这里会把桌面查询的 121 条 merge 回来，
      // 于是"系统已拒绝、页面照样列出应用"。
      TestWidgetsFlutterBinding.ensureInitialized();
      if (!GetIt.instance.isRegistered<InstalledAppsService>()) {
        GetIt.instance.registerLazySingleton<InstalledAppsService>(
          () => InstalledAppsService(),
        );
      }
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            switch (call.method) {
              case 'canQueryAllPackages':
                return true;
              case 'getCachedInstalledApps':
              case 'getInstalledApps':
                return <Map<String, dynamic>>[];
              default:
                return null;
            }
          });

      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('当前无应用列表读取权限'), findsOneWidget);
      expect(find.text('没有找到应用'), findsNothing);
    });

    testWidgets('权限检查取不到结果：fail-closed 走引导（旧写法是默认有权限）', (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            // 连 canQueryAllPackages 都不回值（模拟通道异常/旧版原生）
            return null;
          });

      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要应用列表权限'), findsOneWidget);
      // 不得去扫描应用列表
      expect(find.text('Alpha'), findsNothing);
    });
  });

  group('应用列表权限引导框（片11：点了才请求，且"点外面"那条出路要留着）', () {
    late List<String> methods;

    void mockDenied() {
      TestWidgetsFlutterBinding.ensureInitialized();
      if (!GetIt.instance.isRegistered<InstalledAppsService>()) {
        GetIt.instance.registerLazySingleton<InstalledAppsService>(
          () => InstalledAppsService(),
        );
      }
      methods = <String>[];
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            methods.add(call.method);
            switch (call.method) {
              case 'canQueryAllPackages':
                return false;
              case 'getCachedInstalledApps':
              case 'getInstalledApps':
                return <Map<String, dynamic>>[];
              default:
                return null;
            }
          });
    }

    Future<void> open(WidgetTester tester) async {
      mockDenied();
      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();
    }

    Finder btn(String label) => find.descendant(
      of: find.byType(CupertinoAlertDialog),
      matching: find.text(label),
    );

    testWidgets('无权限进页 ⇒ 框出现，但那一次权限请求**还没**发出去', (tester) async {
      await open(tester);

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(
        methods.where((m) => m == 'requestQueryAllPackagesPermission').toList(),
        isEmpty,
        reason: '框刚画出来就发请求 ⇒ 用户一个字都没答，系统权限就已经被替他要了',
      );
    });

    testWidgets('点「允许」才发那一次，且只发一次', (tester) async {
      await open(tester);
      await tester.tap(btn('允许'));
      await tester.pumpAndSettle();

      expect(
        methods.where((m) => m == 'requestQueryAllPackagesPermission').toList(),
        hasLength(1),
        reason: '这一发是用户答完之后才该走的（换件之前是在按钮回调里发的）',
      );
    });

    testWidgets('点「拒绝」一次都不发', (tester) async {
      await open(tester);
      await tester.tap(btn('拒绝'));
      await tester.pumpAndSettle();

      expect(
        methods.where((m) => m == 'requestQueryAllPackagesPermission').toList(),
        isEmpty,
      );
    });

    testWidgets('点外面收回去 ⇒ 也不发（旧的 Material 框点得穿外面，这条出路不能换成"必须答"）', (
      tester,
    ) async {
      await open(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoAlertDialog), findsNothing);
      expect(
        methods.where((m) => m == 'requestQueryAllPackagesPermission').toList(),
        isEmpty,
      );
    });
  });

  // T209：快速选择那一排。别把"点一下整组"写成按 mode 反向选择 ——
  // 两种模式下它都只是"把这一组加进选中集"，含义由页面自己的 mode 决定。
  group('AppFilterPage – 快速选择（T209）', () {
    const catalogApps = [
      {'packageName': 'com.tencent.mm', 'appName': '微信', 'isSystemApp': false},
      {
        'packageName': 'com.google.android.gm',
        'appName': 'Gmail',
        'isSystemApp': false,
      },
      {
        'packageName': 'com.alpha.app',
        'appName': 'Alpha',
        'isSystemApp': false,
      },
    ];

    testWidgets('允许模式：点「通讯」把这一组加进选中，再点取消', (tester) async {
      _mockChannel(catalogApps);
      await tester.pumpWidget(
        _buildApp(const AppFilterPage(installedApps: [], enabledPackages: [])),
      );
      await tester.pumpAndSettle();

      // 只出现真装了的组：通讯与邮箱；短信/电话没装 ⇒ 不画（点了也是空操作）。
      expect(
        find.byKey(const ValueKey('app-filter-quick-comm')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('app-filter-quick-mail')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('app-filter-quick-sms')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('app-filter-quick-comm')));
      await tester.pumpAndSettle();
      expect(find.text('已选择 1'), findsWidgets, reason: '微信应被整组选中');

      await tester.tap(find.byKey(const ValueKey('app-filter-quick-comm')));
      await tester.pumpAndSettle();
      expect(find.text('已选择 0'), findsWidgets, reason: '同一枚再点应整组取消');
    });

    testWidgets('阻止模式：点整组是"加进阻止集"，不是反选', (tester) async {
      _mockChannel(catalogApps);
      await tester.pumpWidget(
        _buildApp(
          const AppFilterPage(
            installedApps: [],
            enabledPackages: [],
            initialMode: 'block',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('app-filter-quick-mail')));
      await tester.pumpAndSettle();
      // 阻止模式下选中集 = 被阻止的；点「邮箱」应加进去（1 条），而不是把别的反选掉。
      expect(find.text('已选择 1'), findsWidgets);
      expect(
        find.text('未选择 2'),
        findsOneWidget,
        reason: '另外两条仍是"未选"——反选的形状会变成"未选择 2"以外的东西',
      );
    });
  });
}
