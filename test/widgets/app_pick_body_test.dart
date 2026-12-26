import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/services/installed_apps_service.dart';
import 'package:notice_transmit/widgets/app_pick_body.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/ios_dialog_actions.dart';

const _channel = MethodChannel('com.fnthink.notice/notification');

final _apps = [
  {'packageName': 'com.tencent.mm', 'appName': '微信', 'isSystemApp': false},
  {'packageName': 'com.android.settings', 'appName': '设置', 'isSystemApp': true},
];

void _ensureService() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (!GetIt.instance.isRegistered<InstalledAppsService>()) {
    GetIt.instance.registerLazySingleton<InstalledAppsService>(
      () => InstalledAppsService(),
    );
  }
}

void _mockChannel(List<Map<String, dynamic>> apps) {
  _ensureService();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        switch (call.method) {
          case 'canQueryAllPackages':
            return true;
          case 'getCachedInstalledApps':
          case 'getInstalledApps':
            return apps;
          default:
            return null;
        }
      });
}

Future<void> _pumpPicker(
  WidgetTester tester, {
  ValueChanged<Map<String, dynamic>?>? onSelected,
}) async {
  await tester.pumpWidget(
    AppRoot(
      locale: const Locale('zh'),
      dark: false,
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: TextButton(
              key: const ValueKey('open-picker'),
              onPressed: () async {
                final selected =
                    await IosDialogActions.showExplainer<Map<String, dynamic>>(
                      ctx,
                      title: AppLocalizations.of(ctx).fnthinkBypassWakePickApp,
                      gotItText: AppLocalizations.of(ctx).cancel,
                      bodyHeight: 420,
                      body: const AppPickBody(),
                    );
                onSelected?.call(selected);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  testWidgets('Cupertino 弹层里正常渲染应用列表、可切系统应用并选中回传', (tester) async {
    _mockChannel(_apps);
    Map<String, dynamic>? selected;
    await _pumpPicker(tester, onSelected: (v) => selected = v);
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();

    // 修复前这里会抛 No Material widget found，release 里表现为整块灰色空列表。
    expect(tester.takeException(), isNull);
    expect(find.text('微信'), findsOneWidget);
    expect(find.text('com.tencent.mm'), findsOneWidget);
    expect(find.text('设置'), findsNothing);

    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);

    await tester.tap(find.text('微信'));
    await tester.pumpAndSettle();
    expect(selected?['packageName'], 'com.tencent.mm');
  });

  testWidgets('空结果按权限未放行处理，显示授权提示而不是灰块', (tester) async {
    _mockChannel(const []);
    await _pumpPicker(tester);
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // 一条都读不到按权限未放行处理（与筛选页同口径），不再误报“未找到应用”。
    expect(find.textContaining('无应用列表读取权限'), findsOneWidget);
  });

  testWidgets('权限被拒时显示授权提示，不展示空列表', (tester) async {
    _ensureService();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          switch (call.method) {
            case 'canQueryAllPackages':
              return false;
            case 'getCachedInstalledApps':
            case 'getInstalledApps':
              fail('无权限时不应请求应用列表: ${call.method}');
            default:
              return null;
          }
        });
    await _pumpPicker(tester);
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('无应用列表读取权限'), findsOneWidget);
    expect(find.text('微信'), findsNothing);
  });

  testWidgets('点权限提示确认后跳系统设置，返回前台自动重载应用列表', (tester) async {
    _ensureService();
    var allowed = false;
    var requestedSettings = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          switch (call.method) {
            case 'canQueryAllPackages':
              return allowed;
            case 'requestQueryAllPackagesPermission':
              requestedSettings = true;
              allowed = true;
              return null;
            case 'getCachedInstalledApps':
              return const [];
            case 'getInstalledApps':
              return allowed ? _apps : const [];
            default:
              return null;
          }
        });
    await _pumpPicker(tester);
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('无应用列表读取权限'));
    await tester.pumpAndSettle();
    expect(find.text('需要应用列表权限'), findsOneWidget);
    await tester.tap(find.text('允许'));
    await tester.pumpAndSettle();
    expect(requestedSettings, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('微信'), findsOneWidget);
  });
}
