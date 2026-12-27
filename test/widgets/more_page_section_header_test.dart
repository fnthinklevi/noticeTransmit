import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/models/email_channel.dart';
import 'package:notice_transmit/models/fnthink_channel.dart';
import 'package:notice_transmit/pages/more_page.dart';
import 'package:notice_transmit/services/battery_service.dart';
import 'package:notice_transmit/services/device_info_service.dart';
import 'package:notice_transmit/services/locale_service.dart';
import 'package:notice_transmit/services/update_service.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/fnthink_card.dart';
import 'package:notice_transmit/widgets/more_account_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// T146 片4 的页面级证据：「更多」页那五张组标题由公共件画出来。
///
/// 这一页以前自己搭了一枚 13px/**w500** 的组标题壳（与权限设置页那枚逐字相同），
/// 而幻念那三张清单页走的是 13px/w600 的公共件 `FnthinkRowLabel` ——
/// 同一个角色两把尺，谁都不会发现自己漂了（T146 片3 结尾登记的那笔欠账）。
///
/// ⚠ 整页是 `ListView`（懒布局）：默认 800×600 视口下第五张组标题压根没被建出来，
///   finder 会报"找不到"而让人误以为行为没了 ⇒ 给一个足够高的视口，让五段都在场。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await GetIt.instance.reset();
    // 这一页的语言格与设备格直接 `GetIt<LocaleService>()`／`DeviceInfoService()`／`BatteryService()`，
    // 没装配就是整页构建期抛异常 —— 表现是"那一格找不到"，真原因是装配缺件。
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GetIt.instance.registerSingleton<LocaleService>(LocaleService());
    GetIt.instance.registerSingleton<UpdateService>(UpdateService());
    GetIt.instance.registerSingleton<DeviceInfoService>(DeviceInfoService());
    GetIt.instance.registerSingleton<BatteryService>(BatteryService());
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  Future<void> pumpMore(WidgetTester tester, {bool tabActive = true}) async {
    tester.view.physicalSize = const Size(1080, 7200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: MorePage(
          tabActive: tabActive,
          webhookChannels: const [],
          appChannels: const [],
          emailChannels: const <EmailChannel>[],
          fnthinkChannels: const <FnthinkChannel>[],
          deviceName: '测试机',
          enabledPackagesCount: 0,
          blacklistCount: 0,
          whitelistCount: 0,
          ruleCount: 0,
          isCheckingUpdate: false,
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) {},
          onOpenWebhookSettings: () {},
          onOpenEmailSettings: () {},
          onOpenAppChannels: () {},
          onOpenFnthinkChannels: () {},
          onShowDeviceNameDialog: () {},
          onShowAboutDialog: () {},
          onShowWhatsNewDialog: () {},
          onOpenAppFilter: () {},
          onOpenKeywords: () {},
          onOpenRules: () {},
          onOpenNotificationForwardingSettings: () {},
          onCheckUpdate: () {},
          onOpenUpdateServer: () {},
          onOpenPrivacyPolicy: () {},
          onChangeLanguage: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('五张组标题都在，且每一枚都由 `FnthinkRowLabel` 画出来', (tester) async {
    await pumpMore(tester);
    for (final key in [
      'more-section-appearance',
      'more-section-push-channels',
      'more-section-filter-rules',
      'more-section-device',
      'more-section-about-update',
    ]) {
      final cell = find.byKey(ValueKey(key));
      expect(
        cell,
        findsOneWidget,
        reason: '组标题那一格的 key 读不到 ⇒ 页面又自己搭了一份壳，key 会跟着措辞漂',
      );
      expect(
        find.ancestor(of: cell, matching: find.byType(FnthinkRowLabel)),
        findsOneWidget,
        reason:
            'key 还在、画的却不是 `FnthinkRowLabel` ⇒ 这一族又长出第二个作者，'
            '字号与字重会各漂各的（w500 对 w600 就是这么活下来的）',
      );
    }
  });

  testWidgets('组标题的文字仍是那五句（换件不许改口径）', (tester) async {
    await pumpMore(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(MorePage)));
    for (final title in [
      l10n.appearance,
      l10n.pushChannels,
      l10n.filterRules,
      l10n.device,
      l10n.aboutUpdate,
    ]) {
      expect(
        find.text(title),
        findsWidgets,
        reason: '那张组标题的文字不见了 ⇒ 换件时把内容也换掉了（这一片只许动画法）',
      );
    }
  });

  testWidgets('更多页分组顺序：账号主卡 → 推送通道 → 过滤转发 → 外观 → 设备 → 关于更新', (tester) async {
    await pumpMore(tester);
    final orderedKeys = <String>[
      'more-account-hero',
      'more-section-push-channels',
      'more-section-filter-rules',
      'more-section-appearance',
      'more-section-device',
      'more-section-about-update',
    ];
    var previousTop = double.negativeInfinity;
    for (final key in orderedKeys) {
      final finder = find.byKey(ValueKey(key));
      expect(finder, findsOneWidget, reason: '缺少 $key');
      final top = tester.getTopLeft(finder).dy;
      expect(
        top,
        greaterThan(previousTop),
        reason: '$key 应排在上一项下方，实际 top=$top，上一项 top=$previousTop',
      );
      previousTop = top;
    }
  });

  testWidgets('设备分组已移除旧账号行，账号入口只在顶部主卡', (tester) async {
    await pumpMore(tester);
    expect(find.byIcon(Icons.account_circle_outlined), findsNothing);
    expect(find.text('账号与设备'), findsNothing);
    expect(find.text('可选 · 登录账号、绑定本机并查看设备状态'), findsNothing);
    expect(find.byKey(const ValueKey('more-account-hero')), findsOneWidget);
    expect(find.byKey(const ValueKey('more-section-device')), findsOneWidget);
  });
  testWidgets('MorePage 把 tabActive 透传给顶部账号主卡，且 MainPage 传入当前 tab 下标', (
    tester,
  ) async {
    await pumpMore(tester, tabActive: false);
    expect(
      tester.widget<MoreAccountCard>(find.byType(MoreAccountCard)).tabActive,
      isFalse,
    );

    await pumpMore(tester, tabActive: true);
    expect(
      tester.widget<MoreAccountCard>(find.byType(MoreAccountCard)).tabActive,
      isTrue,
    );

    final mainSource = File('lib/pages/main_page.dart').readAsStringSync();
    final moreStart = mainSource.indexOf('      MorePage(\n');
    expect(moreStart, greaterThanOrEqualTo(0));
    final moreBlock = mainSource.substring(
      moreStart,
      mainSource.indexOf('\n      ),', moreStart),
    );
    expect(moreBlock, contains('tabActive: _currentIndex == 2'));
  });
}
