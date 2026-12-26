import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/pages/notification_forwarding_settings_page.dart';
import 'package:notice_transmit/services/sms_service.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('com.fnthink.notice/notification');

Widget _buildApp(Widget home) {
  return AppRoot(locale: const Locale('zh'), dark: false, home: home);
}

Future<void> _pumpPage(WidgetTester tester, Widget page) async {
  // 页面加了三个段标题后默认 800x600 视口装不下最后一段，ListView 懒构建会让
  // 末尾的「短信识别 / 监听验证码」找不到；用更高的视口让整页一次在场。
  tester.view.physicalSize = const Size(1080, 3600);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_buildApp(page));
  await tester.pumpAndSettle();
}

void main() {
  final List<Map<String, dynamic>> synced = [];

  void expectSynced(String key, Object? value) {
    expect(
      synced.any((e) => e['key'] == key && e['value'] == value),
      isTrue,
      reason: '原生 setSmsSetting 未收到 $key=$value，实际：$synced',
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    synced.clear();
    TestWidgetsFlutterBinding.ensureInitialized();
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'setSmsSetting') {
            final args = call.arguments as Map;
            synced.add({'key': args['key'], 'value': args['value']});
            return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  group('NotificationForwardingSettingsPage – widget 测试', () {
    testWidgets('渲染五个设置区块（亮屏不转发 / 仅电话短信 / 短信监听 / 监听卡 / 验证码）', (tester) async {
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: SmsService()),
      );

      expect(find.text('通知转发设置'), findsOneWidget);
      expect(find.text('转发范围'), findsOneWidget);
      expect(find.text('电话与短信'), findsOneWidget);
      expect(find.text('短信识别'), findsOneWidget);
      expect(find.text('亮屏时不转发通知'), findsOneWidget);
      expect(find.text('仅转发电话与短信'), findsOneWidget);
      expect(find.text('短信监听'), findsOneWidget);
      expect(find.text('监听卡'), findsOneWidget);
      expect(find.text('监听验证码'), findsOneWidget);
      expect(find.byType(CupertinoSwitch), findsNWidgets(4));
    });

    testWidgets('亮屏不转发默认关；点一下开，内存/prefs/原生同步一起生效', (tester) async {
      final service = SmsService();
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      final sw = find.byKey(
        const ValueKey('unlocked-screen-no-forward-switch'),
      );
      expect(tester.widget<CupertinoSwitch>(sw).value, isFalse);
      expect(service.unlockedScreenNoForward, isFalse);

      await tester.tap(sw);
      await tester.pumpAndSettle();

      expect(service.unlockedScreenNoForward, isTrue);
      expect(tester.widget<CupertinoSwitch>(sw).value, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('unlocked_screen_no_forward'), isTrue);
      expectSynced('unlocked_screen_no_forward', true);
    });

    testWidgets('仅转发电话与短信开关沿用原 key，切换后落盘并同步', (tester) async {
      final service = SmsService();
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      final sw = find.byKey(const ValueKey('call-sms-forwarding-switch'));
      expect(tester.widget<CupertinoSwitch>(sw).value, isFalse);
      await tester.tap(sw);
      await tester.pumpAndSettle();

      expect(service.callSmsForwarding, isTrue);
      expect(tester.widget<CupertinoSwitch>(sw).value, isTrue);
      expectSynced('call_sms_forwarding', true);
    });

    testWidgets('短信监听总开关默认关；点一下才开，内存与 prefs 一起生效', (tester) async {
      final service = SmsService();
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      // 这一句钉的是新默认值：进页时那一格必须显示"关"。旧写法是"默认开→点一下→断关"，
      // 那等于把默认值当前提，默认一改这条就红在反方向上。
      expect(service.smsMonitorEnabled, isFalse);
      final sw = find.byKey(const ValueKey('sms-monitor-switch'));
      expect(
        tester.widget<CupertinoSwitch>(sw).value,
        isFalse,
        reason: '服务里是关、画面上却是开 ⇒ 设置页会给用户"已经授权"的错觉',
      );

      await tester.tap(sw);
      await tester.pumpAndSettle();

      expect(service.smsMonitorEnabled, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('sms_monitor_enabled'), isTrue);
      expectSynced('sms_monitor_enabled', true);
    });

    testWidgets('监听验证码开关回写 sms_code_monitor_enabled', (tester) async {
      final service = SmsService();
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      await tester.tap(find.byKey(const ValueKey('code-monitor-switch')));
      await tester.pumpAndSettle();
      expect(service.codeMonitorEnabled, isTrue);
      expectSynced('sms_code_monitor_enabled', true);
    });

    testWidgets('选择仅卡1时弹出系统限制提醒弹窗', (tester) async {
      final service = SmsService();
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      await tester.tap(find.text('仅卡1'));
      await tester.pumpAndSettle();

      expect(find.text('部分短信可能无法识别所属卡'), findsOneWidget);
      expect(service.simFilter, '1');

      // 关闭弹窗后选择回到"全部"不再弹窗
      await tester.tap(find.text('好的'));
      await tester.pumpAndSettle();
      expect(find.text('部分短信可能无法识别所属卡'), findsNothing);
    });

    testWidgets('选择全部卡不弹提醒弹窗', (tester) async {
      final service = SmsService();
      await service.saveSimFilter('1');
      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();

      expect(find.text('部分短信可能无法识别所属卡'), findsNothing);
      expect(service.simFilter, 'all');
    });

    testWidgets('单卡设备：监听卡选项置灰不可选', (tester) async {
      // 覆盖 setUp 的通用 mock：单卡设备返回 1
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            switch (call.method) {
              case 'setSmsSetting':
                return true;
              case 'getSimCardCount':
                return 1;
              default:
                return null;
            }
          });

      final service = SmsService();
      await service.loadSettings();
      expect(service.simCardCount, 1);

      await _pumpPage(
        tester,
        NotificationForwardingSettingsPage(smsService: service),
      );

      // 副标题切换为单卡提示
      expect(find.text('当前设备仅检测到一张 SIM 卡，无需选择'), findsOneWidget);

      // 点击"仅卡1"不生效（置灰禁用）：无提醒弹窗、配置不变
      await tester.tap(find.text('仅卡1'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('部分短信可能无法识别所属卡'), findsNothing);
      expect(service.simFilter, 'all');
    });
  });
}
