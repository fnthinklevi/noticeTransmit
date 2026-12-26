import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/update_manager.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/update_dialog_body.dart';

/// T169：发现新版本弹层的内容。
///
/// 首屏是**摘要**，不是整篇日志；展开与收起都必须真的换内容，而不是把全文塞在屏幕外
/// （那就等于没改：用户看到的仍是一堵字墙）。
void main() {
  VersionCheckResult result(String changelog) => VersionCheckResult(
    hasUpdate: true,
    latestVersion: '2.0.0',
    latestBuild: 200,
    forceUpdate: false,
    changelog: changelog,
    downloadUrl: 'https://example.com/app.apk',
    fileSize: 123456,
    minSupportedVersion: '1.0.0',
  );

  Future<void> pumpBody(
    WidgetTester tester, {
    required String changelog,
  }) async {
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: CupertinoPageScaffold(
          child: SingleChildScrollView(
            child: UpdateDialogBody(
              result: result(changelog),
              currentVersion: '1.0.0',
              changelog: changelog,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('首屏只画前 4 行摘要，全文不出现', (tester) async {
    await pumpBody(tester, changelog: '第一行\n第二行\n第三行\n第四行\n第五行\n第六行');

    expect(
      find.byKey(const ValueKey('update-changelog-summary')),
      findsOneWidget,
    );
    expect(find.text('第一行'), findsOneWidget);
    expect(find.text('第四行'), findsOneWidget);
    expect(find.textContaining('第五行'), findsNothing);
    expect(find.byKey(const ValueKey('update-changelog-full')), findsNothing);
  });

  testWidgets('展开后显示全文，收起后回到摘要', (tester) async {
    await pumpBody(tester, changelog: '第一行\n第二行\n第三行\n第四行\n第五行\n第六行');

    await tester.tap(find.byKey(const ValueKey('update-changelog-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('update-changelog-full')), findsOneWidget);
    expect(find.textContaining('第六行'), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('update-changelog-summary')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('update-changelog-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('update-changelog-summary')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('update-changelog-full')), findsNothing);
  });

  testWidgets('展开后全文框固定 260 高，内容在框内滚动', (tester) async {
    final longLog = List.generate(80, (i) => '第${i + 1}条更新内容').join('\n');
    await pumpBody(tester, changelog: longLog);

    await tester.tap(find.byKey(const ValueKey('update-changelog-toggle')));
    await tester.pumpAndSettle();

    final viewport = find.byKey(const ValueKey('update-changelog-viewport'));
    expect(tester.getSize(viewport).height, closeTo(260, 0.1));
    expect(find.textContaining('第80条更新内容'), findsOneWidget);

    final scrollFinder = find.byKey(const ValueKey('update-changelog-scroll'));
    final scrollView = tester.widget<SingleChildScrollView>(scrollFinder);
    expect(scrollView.controller!.offset, 0);
    await tester.drag(scrollFinder, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(
      scrollView.controller!.offset,
      greaterThan(0),
      reason: '长日志必须能在固定高度的内容框内滚动，而不是把弹层撑成整屏',
    );

    await tester.tap(find.byKey(const ValueKey('update-changelog-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('update-changelog-toggle')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SingleChildScrollView>(scrollFinder).controller!.offset,
      0,
      reason: '再次展开应从顶部开始，不能停在收起前的旧滚动位置',
    );
  });

  testWidgets('四行以内不画展开入口（没有更多内容可看）', (tester) async {
    await pumpBody(tester, changelog: '第一行\n第二行');
    expect(find.byKey(const ValueKey('update-changelog-toggle')), findsNothing);
    expect(find.text('第一行'), findsOneWidget);
    expect(find.text('第二行'), findsOneWidget);
  });

  // ── T203：首启那枚弹层单独用这一半（弹层自己的标题已经说了同一件事）──────
  Future<void> pumpBlock(
    WidgetTester tester, {
    required String changelog,
    String? heading,
  }) async {
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: CupertinoPageScaffold(
          child: SingleChildScrollView(
            child: UpdateChangelogBlock(changelog: changelog, heading: heading),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('给了小标题就画（「发现新版本」那一枚的形状没退化）', (tester) async {
    final zh = lookupAppLocalizations(const Locale('zh'));
    await pumpBlock(
      tester,
      changelog: '第一行\n第二行\n第三行\n第四行\n第五行',
      heading: zh.updateChangelogTitle,
    );
    expect(find.text(zh.updateChangelogTitle), findsOneWidget);
    expect(
      find.byKey(const ValueKey('update-changelog-toggle')),
      findsOneWidget,
    );
  });

  testWidgets('不给小标题就不画，但摘要与折叠照常（T203 首启那一枚）', (tester) async {
    final zh = lookupAppLocalizations(const Locale('zh'));
    await pumpBlock(tester, changelog: '第一行\n第二行\n第三行\n第四行\n第五行');
    expect(
      find.text(zh.updateChangelogTitle),
      findsNothing,
      reason: '弹层标题已经说了同一件事，正文再画一行就是同一格两个作者',
    );
    expect(find.text('第一行'), findsOneWidget);
    expect(find.textContaining('第五行'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('update-changelog-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('update-changelog-full')),
      findsOneWidget,
      reason: '不画标题不等于不画折叠 —— 全文照样要点开才铺开',
    );
    expect(find.textContaining('第五行'), findsOneWidget);
  });
}
