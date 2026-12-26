import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/pages/fnthink_bypass_wake_page.dart';
import 'package:notice_transmit/pages/fnthink_receive_page.dart';
import 'package:notice_transmit/services/fnthink_bypass_wake_settings.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_presence_scheduler.dart';
import 'package:notice_transmit/services/fnthink_receive_coordinator.dart';
import 'package:notice_transmit/services/fnthink_receiver_service.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_setup.dart';

/// 幻念旁路唤醒（通知门铃）设置块：默认关、开关只写自己的键、关键词失焦/回车落盘、
/// 接收总开关关闭时只提示不联动禁用。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AppLocalizations> pumpReceivePage(
    WidgetTester tester, {
    Map<dynamic, dynamic>? presenceStatus,
  }) async {
    stubNativeChannels(
      onCall: (call) async =>
          call.method == 'fnthinkPresenceStatus' ? presenceStatus : null,
    );
    addTearDown(clearNativeChannelStubs);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final loader = FnthinkContractLoader(
      readAsset: (_) async =>
          File('server/protocol/fnthink-v1.json').readAsStringSync(),
    );
    final coordinator = FnthinkReceiveCoordinator(
      contracts: loader,
      signer: _StubSigner(),
      persist: (_) async => true,
    );
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: FnthinkReceivePage(
          deps: FnthinkReceiveDeps(
            contracts: loader,
            coordinator: coordinator,
            presence: FnthinkPresenceScheduler(contracts: loader),
            loadPeers: () async => const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(FnthinkReceivePage)));
  }

  Future<void> revealTo(WidgetTester tester, Finder target) async {
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
      );
    } else {
      await tester.ensureVisible(target);
    }
    await tester.pumpAndSettle();
  }

  /// 从接收页「锁屏持续接收」下方的入口点进独立旁路唤醒设置页。
  Future<AppLocalizations> pumpPage(
    WidgetTester tester, {
    Map<dynamic, dynamic>? presenceStatus,
  }) async {
    await pumpReceivePage(tester, presenceStatus: presenceStatus);
    final entry = find.byKey(const ValueKey('fnthink-bypass-wake-entry'));
    await revealTo(tester, entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(FnthinkBypassWakePage), findsOneWidget);
    return AppLocalizations.of(
      tester.element(find.byType(FnthinkBypassWakePage)),
    );
  }

  testWidgets('接收页锁屏开关下方只有设置入口，旧设置块不再堆在接收页', (tester) async {
    final l10n = await pumpReceivePage(tester);
    final entry = find.byKey(const ValueKey('fnthink-bypass-wake-entry'));
    await revealTo(tester, entry);

    expect(entry, findsOneWidget);
    expect(find.text(l10n.fnthinkBypassWakeEntryAction), findsOneWidget);
    // 旧块的四个核心控件均不再出现在接收页。
    expect(
      find.byKey(const ValueKey('fnthink-bypass-wake-switch')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('fnthink-bypass-wake-pick-app')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('fnthink-bypass-wake-keyword')),
      findsNothing,
    );
    expect(find.text(l10n.fnthinkBypassWakePrivacy), findsNothing);

    // 入口紧跟在锁屏持续接收开关之后。
    final keepalive = find.byKey(
      const ValueKey('fnthink-screen-keepalive-switch'),
    );
    expect(
      tester.getTopLeft(entry).dy,
      greaterThan(tester.getBottomLeft(keepalive).dy),
    );

    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(FnthinkBypassWakePage), findsOneWidget);
    // 进页先给新手引导条，再给可选项的应用类型说明与举例。
    expect(
      find.byKey(const ValueKey('module-guide-banner-bypass_wake')),
      findsOneWidget,
    );
    expect(find.text(l10n.fnthinkBypassWakeAppGuideTitle), findsOneWidget);
    expect(find.text(l10n.fnthinkBypassWakeAppTypeMessaging), findsOneWidget);
    expect(find.text(l10n.fnthinkBypassWakeAppTypeMail), findsOneWidget);
    expect(find.text(l10n.fnthinkBypassWakeAppTypePush), findsOneWidget);
    expect(find.text(l10n.fnthinkBypassWakeAppTypeAvoid), findsOneWidget);
    expect(find.text(l10n.fnthinkBypassWakeAppTypeCaveat), findsOneWidget);
  });

  testWidgets('默认关、应用未选择、关键词为空，三个控件都在', (tester) async {
    final l10n = await pumpPage(tester);
    final sw = find.byKey(const ValueKey('fnthink-bypass-wake-switch'));
    await revealTo(tester, sw);

    expect(tester.widget<CupertinoSwitch>(sw).value, isFalse);
    expect(l10n.fnthinkBypassWakeAppUnset, '未选择');
    expect(find.text(l10n.fnthinkBypassWakeAppUnset), findsOneWidget);
    expect(sw, findsOneWidget);
    expect(
      find.byKey(const ValueKey('fnthink-bypass-wake-pick-app')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('fnthink-bypass-wake-keyword')),
      findsOneWidget,
    );
    expect(find.text(l10n.fnthinkBypassWakePrivacy), findsOneWidget);
  });

  testWidgets('翻门铃开关只写 bypass_wake.enabled，不碰 receive_enabled', (tester) async {
    await pumpPage(tester);
    final sw = find.byKey(const ValueKey('fnthink-bypass-wake-switch'));
    await revealTo(tester, sw);
    await tester.tap(sw);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getBool(FnthinkBypassWakeSettings.keyBypassWakeEnabled),
      isTrue,
    );
    expect(prefs.getBool(FnthinkSettings.keyReceiveEnabled), isNull);
    expect(tester.widget<CupertinoSwitch>(sw).value, isTrue);
  });

  testWidgets('填关键词并回车 ⇒ 写入 bypass_wake.keyword', (tester) async {
    await pumpPage(tester);
    final field = find.byKey(const ValueKey('fnthink-bypass-wake-keyword'));
    await revealTo(tester, field);
    await tester.enterText(field, 'PING');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(FnthinkBypassWakeSettings.keyBypassWakeKeyword),
      'PING',
    );
  });

  testWidgets('接收总开关关着 ⇒ 出现不叫醒提示，但门铃开关仍可操作', (tester) async {
    final l10n = await pumpPage(tester);
    final sw = find.byKey(const ValueKey('fnthink-bypass-wake-switch'));
    await revealTo(tester, sw);

    expect(find.text(l10n.fnthinkBypassWakeReceiveOff), findsOneWidget);
    expect(tester.widget<CupertinoSwitch>(sw).onChanged, isNotNull);
  });

  testWidgets('未配置门铃 ⇒ 状态行显示「未配置」，不冒充无记录', (tester) async {
    final l10n = await pumpPage(
      tester,
      presenceStatus: {
        'diag': {
          'lastDoorbellAt': DateTime(
            2026,
            12,
            19,
            14,
            5,
            6,
          ).millisecondsSinceEpoch,
          'lastDoorbellResult': 'enqueued',
        },
      },
    );
    final status = find.byKey(const ValueKey('fnthink-bypass-wake-status'));
    await revealTo(tester, status);
    expect(find.text(l10n.fnthinkBypassWakeStatusUnconfigured), findsOneWidget);
  });

  testWidgets('已配置且无 diag ⇒ 状态行如实说读不到，门铃结果不入账', (tester) async {
    SharedPreferences.setMockInitialValues({
      FnthinkBypassWakeSettings.keyBypassWakeEnabled: true,
      FnthinkBypassWakeSettings.keyBypassWakePackage: 'com.example.doorbell',
    });
    final l10n = await pumpPage(tester);
    final status = find.byKey(const ValueKey('fnthink-bypass-wake-status'));
    await revealTo(tester, status);
    expect(find.text(l10n.fnthinkBypassWakeStatusUnavailable), findsOneWidget);
  });

  testWidgets('已配置但未收到过门铃 ⇒ 状态行显示「还没有记录」', (tester) async {
    SharedPreferences.setMockInitialValues({
      FnthinkBypassWakeSettings.keyBypassWakeEnabled: true,
      FnthinkBypassWakeSettings.keyBypassWakePackage: 'com.example.doorbell',
    });
    final l10n = await pumpPage(
      tester,
      presenceStatus: {
        'diag': {'lastDoorbellAt': 0, 'lastDoorbellResult': ''},
      },
    );
    final status = find.byKey(const ValueKey('fnthink-bypass-wake-status'));
    await revealTo(tester, status);
    expect(find.text(l10n.fnthinkBypassWakeStatusNever), findsOneWidget);
  });

  testWidgets('最近一次门铃叫醒显示时刻与四类结果之一', (tester) async {
    final at = DateTime(2026, 12, 19, 14, 5, 6).millisecondsSinceEpoch;
    final cases = <String, String Function(AppLocalizations)>{
      'enqueued': (l) => l.fnthinkBypassWakeResultEnqueued,
      'throttled': (l) => l.fnthinkBypassWakeResultThrottled,
      'receive_off': (l) => l.fnthinkBypassWakeResultReceiveOff,
      'enqueue_failed': (l) => l.fnthinkBypassWakeResultFailed,
    };
    for (final entry in cases.entries) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      SharedPreferences.setMockInitialValues({
        FnthinkBypassWakeSettings.keyBypassWakeEnabled: true,
        FnthinkBypassWakeSettings.keyBypassWakePackage: 'com.example.doorbell',
      });
      final l10n = await pumpPage(
        tester,
        presenceStatus: {
          'diag': {'lastDoorbellAt': at, 'lastDoorbellResult': entry.key},
        },
      );
      final expected = l10n.fnthinkBypassWakeStatusAt(
        '14:05:06',
        entry.value(l10n),
      );
      final status = find.byKey(const ValueKey('fnthink-bypass-wake-status'));
      await revealTo(tester, status);
      expect(find.text(expected), findsOneWidget, reason: entry.key);
    }
  });
}

class _StubSigner implements FnthinkIdentitySigner {
  @override
  Future<String> call(List<int> canonicalBytes) async => 'AAAAc2ln';

  @override
  Future<bool> probe() async => true;

  @override
  Future<String?> publicKey() async => 'cHVibGljLWtleQ==';
}
