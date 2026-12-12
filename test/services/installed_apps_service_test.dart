import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/installed_apps_service.dart';
import 'package:notice_transmit/services/platform_channel.dart';

/// InstalledAppsService 契约测试（mock 通道，不出网、不起原生）。
///
/// 锁三件事：
/// 1. **原生方法名与参数形状**（`getInstalledApps` / `getCachedInstalledApps` /
///    `{'force': true}`）——方法名是字符串契约，改错一端只有运行时才会炸；
/// 2. **返回类型归一化**：通道解码后是 `List<dynamic>`，直接当
///    `List<Map<String, dynamic>>` 用会隐式 downcast 抛异常（表现为列表恒为空）；
/// 3. **错误语义分工**：读缓存失败必须吞掉（首帧不该报错），
///    `load` 失败必须上抛（调用方要弹「刷新失败」）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InstalledAppsService service;
  late List<MethodCall> calls;
  late Object? Function(MethodCall call) respond;

  final rows = [
    {'appName': '微信', 'packageName': 'com.tencent.mm', 'isSystemApp': false},
    {'appName': '系统桌面', 'packageName': 'and', 'isSystemApp': true},
  ];

  setUp(() {
    service = InstalledAppsService();
    calls = [];
    respond = (_) => rows;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppChannels.notification, (call) async {
          calls.add(call);
          return respond(call);
        });
  });

  group('方法名与参数契约', () {
    test('loadCached 调 getCachedInstalledApps 且不带参数', () async {
      await service.loadCached();
      expect(calls.single.method, 'getCachedInstalledApps');
      expect(calls.single.arguments, isNull);
    });

    test('load 调 getInstalledApps；force 才带 {"force": true}', () async {
      await service.load();
      expect(calls.single.method, 'getInstalledApps');
      expect(calls.single.arguments, isNull);

      calls.clear();
      await service.load(force: true);
      expect(calls.single.method, 'getInstalledApps');
      expect(calls.single.arguments, {'force': true});
    });
  });

  group('返回类型归一化', () {
    test('解码得到的 List<dynamic> 必须归一化为强类型列表', () async {
      final List<Map<String, dynamic>> apps = await service.load();
      expect(apps, hasLength(2));
      expect(apps.first['appName'], '微信');
      expect(apps.last['isSystemApp'], isTrue);
    });
  });

  group('错误语义分工', () {
    test('读缓存失败被吞掉并返回空列表（页面据此再走全量）', () async {
      respond = (_) => throw PlatformException(code: 'unavailable');
      expect(await service.loadCached(), isEmpty);
    });

    test('全量读取失败向上抛出（调用方需要它弹「刷新失败」）', () async {
      respond = (_) => throw PlatformException(code: 'unavailable');
      expect(service.load(), throwsA(isA<PlatformException>()));
    });
  });

  /// R25：`canQueryPackages` 的原生语义是「允许去枚举」（只有明确拒绝才 false），
  /// 但**取不到读数时必须按不允许处理**——旧写法 `?? true` / `catch → true` 是
  /// `InstalledAppsService` 类注释点名的「第二个 fail-open」，而规则「适用应用」页
  /// （`rule_edit_page` 的 `_AppScopePickerPage`）正是漏网的那一份。
  group('应用列表权限：fail-closed（R25）', () {
    test('原生回 true / false 原样透传', () async {
      respond = (_) => true;
      expect(await service.canQueryPackages(), isTrue);
      expect(calls.single.method, 'canQueryAllPackages');

      calls.clear();
      respond = (_) => false;
      expect(await service.canQueryPackages(), isFalse);
    });

    test('原生不回值（null）⇒ 按不允许处理，不得当已授予', () async {
      respond = (_) => null;
      expect(await service.canQueryPackages(), isFalse);
    });

    test('通道本身抛异常（引擎 detach / Activity 被回收）⇒ 按不允许处理', () async {
      respond = (_) => throw PlatformException(code: 'unavailable');
      expect(await service.canQueryPackages(), isFalse);
    });

    test('申请那一发只负责跳转，且吞掉异常（页面不因跳转失败而崩）', () async {
      respond = (_) => true;
      await service.requestQueryAllPackages();
      expect(calls.single.method, 'requestQueryAllPackagesPermission');

      calls.clear();
      respond = (_) => throw PlatformException(code: 'unavailable');
      await service.requestQueryAllPackages(); // 不抛
      expect(calls.single.method, 'requestQueryAllPackagesPermission');
    });
  });
}
