import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/services/module_guide.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/module_guide.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const expectedIds = <String>[
    'home',
    'history',
    'rules',
    'channels',
    'app_filter',
    'keywords',
    'permissions',
    'engine_hub',
    'fnthink_pair',
    'receive_settings',
    'remote_control',
    'endpoint',
    'shortcuts',
    'read_caps',
    'backup',
    'stats',
    'temperature',
    'battery',
    'device_state',
    'notification_forwarding',
  ];

  group('主题与版本契约', () {
    test('20 个模块主题 id 唯一、键名带前缀、版本非空', () {
      expect(
        ModuleGuideTopic.values.map((t) => t.id).toSet(),
        expectedIds.toSet(),
      );
      expect(ModuleGuideTopic.values.length, expectedIds.length);
      final seenKeys = <String>{};
      for (final topic in ModuleGuideTopic.values) {
        expect(topic.id, isNotEmpty);
        expect(topic.seenKey, 'module_guide_seen_${topic.id}');
        expect(seenKeys.add(topic.seenKey), isTrue, reason: '键名不得重复');
        expect(topic.contentVersion, isNotEmpty);
      }
    });

    test('纯判定：未见 / 同版 / 内容升级 / 旧布尔键迁移', () {
      expect(
        moduleGuideShouldAutoShow(seenVersion: null, currentVersion: '1'),
        isTrue,
      );
      expect(
        moduleGuideShouldAutoShow(seenVersion: '1', currentVersion: '1'),
        isFalse,
      );
      expect(
        moduleGuideShouldAutoShow(seenVersion: '0', currentVersion: '1'),
        isTrue,
      );
      expect(
        moduleGuideShouldAutoShow(
          seenVersion: null,
          currentVersion: '1',
          legacySeen: true,
        ),
        isFalse,
        reason: '统一机制之前已看过旧引导的老用户不补弹一次',
      );
      expect(
        moduleGuideShouldAutoShow(
          seenVersion: '0',
          currentVersion: '1',
          legacySeen: true,
        ),
        isTrue,
        reason: '新键存在时以新键版本为准，内容升级仍只重弹一次',
      );
    });
  });

  group('ModuleGuideStore 记账', () {
    test('首次进入自动展示一次并写版本，第二次同版不再展示', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const topic = ModuleGuideTopic.backup;
      final prefs = await SharedPreferences.getInstance();

      expect(await ModuleGuideStore.consumeAutoShow(topic), isTrue);
      expect(prefs.getString(topic.seenKey), topic.contentVersion);
      expect(await ModuleGuideStore.consumeAutoShow(topic), isFalse);
      expect(await ModuleGuideStore.isSeen(topic), isTrue);
    });

    test('内容版本升级时只重弹一次并更新为当前版本', () async {
      const topic = ModuleGuideTopic.keywords;
      SharedPreferences.setMockInitialValues(<String, Object>{
        topic.seenKey: '0',
      });
      final prefs = await SharedPreferences.getInstance();

      expect(await ModuleGuideStore.consumeAutoShow(topic), isTrue);
      expect(prefs.getString(topic.seenKey), topic.contentVersion);
      expect(await ModuleGuideStore.consumeAutoShow(topic), isFalse);
      expect(prefs.getString(topic.seenKey), topic.contentVersion);
    });

    test('旧布尔键迁移：rules / channels 老用户不重弹且补写新键', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rule_engine_guide_seen': true,
        'channel_status_guide_seen': true,
      });
      final prefs = await SharedPreferences.getInstance();

      expect(
        await ModuleGuideStore.consumeAutoShow(ModuleGuideTopic.rules),
        isFalse,
      );
      expect(
        await ModuleGuideStore.consumeAutoShow(ModuleGuideTopic.channels),
        isFalse,
      );
      expect(
        prefs.getString(ModuleGuideTopic.rules.seenKey),
        ModuleGuideTopic.rules.contentVersion,
      );
      expect(
        prefs.getString(ModuleGuideTopic.channels.seenKey),
        ModuleGuideTopic.channels.contentVersion,
      );
      expect(prefs.getBool('rule_engine_guide_seen'), isTrue);
      expect(prefs.getBool('channel_status_guide_seen'), isTrue);
    });
  });

  group('逐模块文案完整性', () {
    test('中英双语每个主题都有标题 / 做什么 / 至少 3 步 / 注意事项', () {
      for (final locale in const [Locale('zh'), Locale('en')]) {
        final l10n = lookupAppLocalizations(locale);
        for (final topic in ModuleGuideTopic.values) {
          final copy = moduleGuideCopyOf(l10n, topic);
          expect(
            copy.title.trim(),
            isNotEmpty,
            reason: '${locale.languageCode}/${topic.id} title 不能为空',
          );
          expect(
            copy.what.trim(),
            isNotEmpty,
            reason: '${locale.languageCode}/${topic.id} what 不能为空',
          );
          expect(
            copy.steps.length,
            greaterThanOrEqualTo(3),
            reason: '${locale.languageCode}/${topic.id} 至少 3 条关键步骤',
          );
          for (final step in copy.steps) {
            expect(
              step.trim(),
              isNotEmpty,
              reason: '${locale.languageCode}/${topic.id} 步骤不得为空行',
            );
          }
          expect(
            copy.note.trim(),
            isNotEmpty,
            reason: '${locale.languageCode}/${topic.id} note 不能为空',
          );
        }
      }
    });
  });

  group('页面接入覆盖守卫', () {
    test('每个主题在页面层都同时接入自动引导条与常驻手动入口', () {
      final sources = Directory('lib/pages')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.readAsStringSync())
          .toList()
          .join('\n');
      for (final topic in ModuleGuideTopic.values) {
        final manual = RegExp(
          'ModuleGuideAction\\s*\\(\\s*topic:\\s*ModuleGuideTopic\\.${topic.name}\\b',
        );
        final banner = RegExp(
          'ModuleGuideBanner\\s*\\(\\s*topic:\\s*ModuleGuideTopic\\.${topic.name}\\b',
        );
        expect(
          manual.hasMatch(sources),
          isTrue,
          reason: '${topic.id} 缺少 AppBar 常驻手动重看入口 ModuleGuideAction',
        );
        expect(
          banner.hasMatch(sources),
          isTrue,
          reason: '${topic.id} 缺少首次进入自动引导条 ModuleGuideBanner',
        );
      }
    });
  });

  group('ModuleGuideBanner 首次进入行为', () {
    Widget wrap(Widget child) => AppRoot(
      locale: const Locale('zh'),
      dark: false,
      home: Scaffold(body: child),
    );

    testWidgets('首次进入显示并落版本，退出重进同版不再出现', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const topic = ModuleGuideTopic.backup;

      await tester.pumpWidget(wrap(const ModuleGuideBanner(topic: topic)));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('module-guide-banner-${topic.id}')), findsOne);
      expect(find.byKey(ValueKey('module-guide-title-${topic.id}')), findsOne);
      expect(find.byKey(ValueKey('module-guide-what-${topic.id}')), findsOne);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(topic.seenKey), topic.contentVersion);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(wrap(const ModuleGuideBanner(topic: topic)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('module-guide-banner-${topic.id}')),
        findsNothing,
      );
    });

    testWidgets('关闭按钮只收起本页提示，不抹掉已读状态', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const topic = ModuleGuideTopic.keywords;

      await tester.pumpWidget(wrap(const ModuleGuideBanner(topic: topic)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('module-guide-close-${topic.id}')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('module-guide-banner-${topic.id}')),
        findsNothing,
      );
      expect(await ModuleGuideStore.isSeen(topic), isTrue);
    });

    testWidgets('旧布尔键已看过的老用户进入通道页不补弹', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'channel_status_guide_seen': true,
      });
      const topic = ModuleGuideTopic.channels;

      await tester.pumpWidget(wrap(const ModuleGuideBanner(topic: topic)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('module-guide-banner-${topic.id}')),
        findsNothing,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(topic.seenKey), topic.contentVersion);
    });
  });

  group('ModuleGuideAction 手动重看', () {
    Widget wrapAction({Widget? extraBody, String? keyName}) => AppRoot(
      locale: const Locale('zh'),
      dark: false,
      home: Scaffold(
        appBar: AppBar(
          actions: [
            ModuleGuideAction(
              topic: ModuleGuideTopic.endpoint,
              keyName: keyName,
              extraBody: extraBody,
            ),
          ],
        ),
        body: const SizedBox.shrink(),
      ),
    );

    testWidgets('手动重看展示四段正文且不写 seen、不改变自动展示状态', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const topic = ModuleGuideTopic.endpoint;
      final l10n = lookupAppLocalizations(const Locale('zh'));
      final copy = moduleGuideCopyOf(l10n, topic);

      await tester.pumpWidget(wrapAction(extraBody: const Text('旧版长教程补充内容')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('module-guide-endpoint')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('module-guide-content-endpoint')),
        findsOne,
      );
      expect(find.text(copy.title), findsOne);
      expect(find.text(copy.what), findsOne);
      final firstStep = copy.steps.first.replaceFirst(RegExp(r'^\d+\.\s*'), '');
      expect(find.text(firstStep), findsOne);
      expect(find.text(copy.note), findsOne);
      expect(find.text('旧版长教程补充内容'), findsOne);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(topic.seenKey), isNull);
      expect(await ModuleGuideStore.isSeen(topic), isFalse);

      await tester.tap(find.text(l10n.moduleGuideDismiss));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('module-guide-content-endpoint')),
        findsNothing,
      );
    });

    testWidgets('手动入口支持覆盖 key（兼容旧测试锚点）', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.pumpWidget(wrapAction(keyName: 'custom-guide-entry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('custom-guide-entry')), findsOne);
    });
  });
}
