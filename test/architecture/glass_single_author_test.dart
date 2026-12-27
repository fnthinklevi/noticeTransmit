import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// 液态玻璃的「只有一个作者」守卫（方案 §10.2）。
///
/// 为什么要它：玻璃的三件事都必须**全站同一份**，任何一处长出第二份实现都会立刻分叉 ——
/// - 模糊：`BackdropFilter` 每多一处，就多一层全屏 `saveLayer`，且 tint/σ 会各调各的；
/// - 令牌：`AppGlassTokens` 第二份定义 ⇒ 深浅两套里有一半页面吃旧值；
/// - 降级：增强对比度下必须走实心，否则「看不清字」没有任何兜底。
///
/// 另外两枚闸门钉的是**结构性事实**（谁配谁才能生效），不是某版行的形状：
/// ① `GlassAppBar` 必须进 `extendBodyBehindAppBar: true` 的 Scaffold 并自带顶部 inset，
///    否则玻璃后面永远是页面底色（看起来一块灰条）、或首行被顶栏盖住；
/// ② Android 启动图/窗口底色必须与 Dart 的 `pageTop/pageBottom` 同值 ——
///    这两边一旦漂移，冷启动就会先闪一帧不一样的颜色。
void main() {
  final root = projectRoot();
  final byPath = libEntrySourcesByRel(root);

  test('BackdropFilter 只允许出现在 app_glass.dart（全站唯一模糊作者）', () {
    final blocker = RegExp(r'BackdropFilter(\.grouped)?\(');
    final hits = <String>[
      for (final entry in byPath.entries)
        if (blocker.hasMatch(entry.value)) entry.key,
    ];
    expect(hits, <String>[
      'widgets/app_glass.dart',
    ], reason: '玻璃模糊只许有一份实现；第二处出现即视为分叉（改这里前先读方案 §4.1）');
  });

  test('AppGlassTokens 只在 app_colors.dart 定义', () {
    final hits = <String>[
      for (final entry in byPath.entries)
        if (RegExp(r'\bclass AppGlassTokens\b').hasMatch(entry.value))
          entry.key,
    ];
    expect(hits, <String>['theme/app_colors.dart']);
  });

  test('GlassSurface 在增强对比度下走实心分支（实心分支里不许有模糊）', () {
    final src = byPath['widgets/app_glass.dart']!;
    expect(
      src,
      contains('MediaQuery.of(context).highContrast'),
      reason: '降级判据只认系统「增强对比度」，不要自己发明开关',
    );
    final solidBranch = blockAfter(src, 'if (solid) {');
    expect(solidBranch, contains('AppColors.cardBg('));
    expect(
      solidBranch,
      isNot(contains('BackdropFilter(')),
      reason: '实心分支里再套模糊，等于降级没生效（用户开了增强对比度还是糊的）',
    );
  });

  test('GlassAppBar 是贴边 chrome 玻璃，且仍然渲染真的 AppBar', () {
    final src = byPath['widgets/app_glass.dart']!;
    final block = blockAfter(
      src,
      'class GlassAppBar extends StatelessWidget implements PreferredSizeWidget',
    );
    // 必须还是 Material 的 AppBar：`notification_page_topbar_test` 按类型取它、
    // 且全站依赖它算好的工具栏高度与状态栏内边距。
    expect(block, contains('AppBar('));
    expect(block, contains('flexibleSpace:'));
    expect(block, contains('GlassSurfaceVariant.chrome'));
    expect(block, contains('BorderRadius.zero'));
    expect(block, contains('showShadow: false'));
    expect(block, contains('backgroundColor: Colors.transparent'));
  });

  test('三个主 tab 页：玻璃顶栏 + extendBodyBehindAppBar + 顶部 inset 三件套齐全', () {
    const pages = <String>[
      'pages/notification_page.dart',
      'pages/notification_engine_page.dart',
      'pages/more_page.dart',
    ];
    for (final path in pages) {
      final src = byPath[path];
      expect(src, isNotNull, reason: '$path 不存在（改名了？同步改本守卫）');
      expect(src, contains('GlassAppBar('), reason: '$path 未接玻璃顶栏');
      expect(
        src,
        contains('extendBodyBehindAppBar: true'),
        reason: '$path 没开 extendBodyBehindAppBar ⇒ 玻璃后面没有内容可糊，等于灰条',
      );
      expect(
        src,
        contains('kToolbarHeight + MediaQuery.paddingOf(context).top'),
        reason: '$path 没补顶部 inset ⇒ 首行被玻璃顶栏盖住',
      );
    }
  });

  test('全 lib 只有 app_glass.dart 能直接写 AppBar(（页面一律 GlassAppBar）', () {
    final hits = <String>[
      for (final entry in byPath.entries)
        if (RegExp(r'(?<!Glass)AppBar\(').hasMatch(entry.value)) entry.key,
    ];
    expect(hits, <String>[
      'widgets/app_glass.dart',
    ], reason: '第二处裸 AppBar( 就是第二条顶栏口径（不透明 / 不统一）；子页收口后不许再长出来');
  });

  test('47 个顶栏页三件套齐全：GlassAppBar + extendBodyBehindAppBar + 顶部 inset', () {
    final pages = byPath.entries
        .where(
          (e) => e.key.startsWith('pages/') && e.value.contains('GlassAppBar('),
        )
        .toList();
    expect(
      pages.length,
      47,
      reason: '顶栏页数变了（现为 3 主 tab + 44 子页，含账号页/人机验证页/账号扫码页/自定义站点页、扫码页与旁路唤醒页）：新页面接 GlassAppBar 后同步改这条读数',
    );
    for (final e in pages) {
      expect(
        e.value,
        contains('extendBodyBehindAppBar: true'),
        reason: '${e.key} 没开 extendBodyBehindAppBar ⇒ 玻璃后面只有页面底色',
      );
      expect(
        e.value,
        contains('kToolbarHeight'),
        reason: '${e.key} 没补顶部 inset（kToolbarHeight…）⇒ 首行被顶栏盖住',
      );
      expect(
        e.value,
        contains('MediaQuery.paddingOf(context).top'),
        reason: '${e.key} 没补顶部 inset（状态栏高度）⇒ 首行被状态栏盖住',
      );
    }
  });

  test('PullToRefreshList 的 topInset 必须垫在刷新控件之上', () {
    final src = byPath['widgets/pull_to_refresh_list.dart']!;
    final spacer = src.indexOf('if (topInset > 0)');
    final refresh = src.indexOf('CupertinoSliverRefreshControl(');
    expect(spacer, greaterThanOrEqualTo(0), reason: 'topInset 的占位块不见了');
    expect(refresh, greaterThanOrEqualTo(0));
    expect(
      spacer,
      lessThan(refresh),
      reason: '占位块必须在刷新控件之前：放到后面，下拉转圈会生在 85% 不透明的顶栏里看不见',
    );
  });

  group('Android 启动图与 Dart 页面底色同值', () {
    String xml(String relative) =>
        stripXmlComments(File('$root/$relative').readAsStringSync());

    /// 从 `AppGlassTokens.light/dark` 的构造体里取两个字段的色值（形如 0xFFF4F7FD）。
    String dartPageColor(String field, {required bool dark}) {
      final src = stripComments(
        File('$root/lib/theme/app_colors.dart').readAsStringSync(),
      );
      final block = blockAfter(
        src,
        'static const AppGlassTokens ${dark ? 'dark' : 'light'} = '
        'AppGlassTokens(',
      );
      final m = RegExp('$field: Color\\((0x[0-9A-Fa-f]{8})\\)')
          .firstMatch(block);
      expect(m, isNotNull, reason: '没在 ${dark ? 'dark' : 'light'} 里找到 $field');
      // 0xFFF4F7FD → #F4F7FD：XML 侧只能写 6 位，#FF 不透明前缀要丢掉再比。
      final argb = m!.group(1)!.substring(2).toUpperCase();
      return '#${argb.substring(argb.length - 6)}';
    }

    String androidColor(String relative, String name) {
      final m = RegExp('<color name="$name">(#[0-9A-Fa-f]{6})</color>')
          .firstMatch(xml(relative));
      expect(m, isNotNull, reason: '$relative 缺少颜色 $name');
      return '#${m!.group(1)!.substring(1).toUpperCase()}';
    }

    test('light：values/colors.xml 的 launch_bg_* == pageTop/pageBottom', () {
      expect(
        androidColor(
          'android/app/src/main/res/values/colors.xml',
          'launch_bg_top',
        ),
        dartPageColor('pageTop', dark: false),
      );
      expect(
        androidColor(
          'android/app/src/main/res/values/colors.xml',
          'launch_bg_bottom',
        ),
        dartPageColor('pageBottom', dark: false),
      );
    });

    test(
      'dark：values-night/colors.xml 的 launch_bg_* == dark pageTop/pageBottom',
      () {
        expect(
          androidColor(
            'android/app/src/main/res/values-night/colors.xml',
            'launch_bg_top',
          ),
          dartPageColor('pageTop', dark: true),
        );
        expect(
          androidColor(
            'android/app/src/main/res/values-night/colors.xml',
            'launch_bg_bottom',
          ),
          dartPageColor('pageBottom', dark: true),
        );
      },
    );

    test('三份 launch_background 都是同一张「上→下」渐变，且不再用系统色', () {
      const files = <String>[
        // ⚠ minSdk 24 ⇒ 真正生效的是 -v21 那份；三份都要改，漏一份就有一档设备闪纯色。
        'android/app/src/main/res/drawable/launch_background.xml',
        'android/app/src/main/res/drawable-v21/launch_background.xml',
        'android/app/src/main/res/drawable-night/launch_background.xml',
      ];
      for (final f in files) {
        final body = xml(f);
        expect(body, contains('@color/launch_bg_top'), reason: f);
        expect(body, contains('@color/launch_bg_bottom'), reason: f);
        expect(body, contains('android:angle="270"'), reason: '$f 不是上→下渐变');
        expect(body, isNot(contains('@android:color/white')), reason: f);
        expect(body, isNot(contains('@android:color/black')), reason: f);
        expect(body, isNot(contains('?android:colorBackground')), reason: f);
      }
    });

    test('NormalTheme 不再用 ?android:colorBackground（首帧前不许闪纯色）', () {
      for (final f in const <String>[
        'android/app/src/main/res/values/styles.xml',
        'android/app/src/main/res/values-night/styles.xml',
      ]) {
        final body = xml(f);
        expect(body, contains('@drawable/launch_background'), reason: f);
        expect(body, isNot(contains('?android:colorBackground')), reason: f);
      }
    });

    test('API 31+ 的系统启动屏给了同色背景（否则那一档退回系统默认色）', () {
      final body = xml('android/app/src/main/res/values-v31/styles.xml');
      expect(body, contains('android:windowSplashScreenBackground'));
      expect(body, contains('@color/launch_bg_top'));
      expect(body, contains('name="LaunchTheme"'));
    });

    test('API 27+ 档位：导航栏底色 = launch_bg_bottom（= pageBottom），图标亮度跟主题同向', () {
      // 浅色/深色 × v27/v31 四份：都必须是整条 style 覆盖，缺哪份哪档就掉回黑条。
      const wantLight = <String, String>{
        'values-v27': 'true',
        'values-v31': 'true',
        'values-night-v27': 'false',
        'values-night-v31': 'false',
      };
      for (final e in wantLight.entries) {
        final body = xml('android/app/src/main/res/${e.key}/styles.xml');
        final launch = RegExp(
          r'<style name="LaunchTheme"[^>]*>([\s\S]*?)</style>',
        ).firstMatch(body);
        expect(launch, isNotNull, reason: '${e.key} 缺 LaunchTheme');
        final items = launch!.group(1)!;
        expect(
          items,
          contains(
            '<item name="android:navigationBarColor">'
            '@color/launch_bg_bottom</item>',
          ),
          reason: '${e.key} 没给导航栏染色 ⇒ 浅色主题屏幕底部留一条纯黑带',
        );
        expect(
          items,
          contains(
            '<item name="android:windowLightNavigationBar">'
            '${e.value}</item>',
          ),
          reason: '${e.key} 的导航栏图标亮度与主题不同向（白底白按钮 / 黑底黑按钮）',
        );
      }
      // v27 两份是 API 27–30 的运行期主题来源，NormalTheme 必须一起重定义 ——
      // 少了它运行期回落到 values/（没带 windowLightNavigationBar）⇒ 又变回黑条。
      for (final dir in const <String>['values-v27', 'values-night-v27']) {
        final body = xml('android/app/src/main/res/$dir/styles.xml');
        expect(
          body,
          contains('<style name="NormalTheme"'),
          reason: '$dir 没重定义 NormalTheme（整条覆盖，不继承 values/）',
        );
      }
    });

    test('每个 values* 档位的 LaunchTheme / NormalTheme 都写全了系统栏四件', () {
      // 为什么钉这一条：资源覆盖是**整条 style**，不是逐 item 打补丁 ——
      // 新增一个 `values-vNN/styles.xml` 只写「本档多出来的那条」，其余 item 不会继承
      // `values/styles.xml`，而是掉回父主题默认值。2026-12-18 就是这样踩的：
      // `values-v31` 只写了启动屏背景，`android:statusBarColor` 掉回默认色，
      // 系统给状态栏铺了一层 ~30% 黑纱 ⇒ 「状态栏比玻璃顶栏暗一截，中间一道硬边」。
      // 四个档位（含 night）必须逐条一致，只许 v31 多一条 windowSplashScreenBackground。
      const required = <String>[
        'android:windowBackground',
        'android:windowDrawsSystemBarBackgrounds',
        'android:statusBarColor',
        'android:windowLightStatusBar',
      ];
      final files = Directory('$root/android/app/src/main/res')
          .listSync()
          .whereType<Directory>()
          .map((d) => d.path.split(Platform.pathSeparator).last)
          .where((name) => name == 'values' || name.startsWith('values-'))
          .toList();
      expect(files, isNotEmpty);
      for (final dir in files) {
        final path = '$root/android/app/src/main/res/$dir/styles.xml';
        if (!File(path).existsSync()) continue;
        final body = xml('android/app/src/main/res/$dir/styles.xml');
        for (final style in const <String>['LaunchTheme', 'NormalTheme']) {
          final block = RegExp('<style name="$style"[^>]*>([\\s\\S]*?)</style>')
              .firstMatch(body);
          // LaunchTheme 在每个档位都必须有；NormalTheme 允许某档不重定义（继承 values）。
          if (block == null && style == 'NormalTheme') continue;
          expect(block, isNotNull, reason: '$dir/styles.xml 缺 $style');
          for (final item in required) {
            expect(
              block!.group(1),
              contains(item),
              reason: '$dir/styles.xml 的 $style 漏了 $item（覆盖是整条，不会继承）',
            );
          }
        }
      }
    });
  });
}
