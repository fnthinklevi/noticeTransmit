import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_shortcut_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「可被远程打开的入口」那张本机登记表（T124 片B 的 `app:launch` 的本机那一半）。
///
/// 钉四件：两种合法目标形态（组件 / deeplink）、名称与目标的校验（fail-closed）、
/// 读写往返（坏行跳过但不静默删）、以及"按名字精确匹配、不猜"。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('目标校验：只有那两条合法路', () {
    test('组件形态（包名/类名）与带 scheme 的链接都收', () {
      expect(
        validateFnthinkShortcutTarget('com.tencent.mm/.ui.LauncherUI'),
        isNull,
      );
      expect(validateFnthinkShortcutTarget('weixin://dl/scan'), isNull);
      expect(validateFnthinkShortcutTarget('https://example.com/x'), isNull);
    });

    test('分不清的一律拒（不猜、不补全）', () {
      expect(validateFnthinkShortcutTarget(''), 'empty');
      expect(validateFnthinkShortcutTarget('   '), 'empty');
      expect(validateFnthinkShortcutTarget('com.tencent.mm'), 'not-a-target');
      expect(validateFnthinkShortcutTarget('weixin/Scan'), 'bad-component');
      expect(validateFnthinkShortcutTarget('com.tencent.mm/'), 'bad-component');
      expect(validateFnthinkShortcutTarget('1abc://x'), 'bad-scheme');
      expect(validateFnthinkShortcutTarget('a\nb'), 'control-char');
    });

    /// R25/R26：原生 `AppLaunch.parseTarget` 逐字拒「内部空白 / C1 控制字符 / 超长」，
    /// 而这一层原先只拒 `rune < 0x20 || rune == 0x7F` ⇒ 页面存得下、原生永远打不开
    /// （远程那一发只回 `app-launch-refused`，用户看不出为什么）。
    test('原生逐字拒掉的字符与长度，这一层也必须拒（R26）', () {
      // 内部空格（0x20）：原生 `Char.isWhitespace()` 命中
      expect(
        validateFnthinkShortcutTarget('com.tencent.mm / .ui.LauncherUI'),
        'control-char',
      );
      expect(
        validateFnthinkShortcutTarget('weixin:// dl/scan'),
        'control-char',
      );
      // 全角空格（U+3000）与 U+2000–U+200A：同属 Character.isWhitespace
      expect(
        validateFnthinkShortcutTarget('com.tencent.mm\u3000/.ui.LauncherUI'),
        'control-char',
      );
      expect(
        validateFnthinkShortcutTarget('com.tencent.mm\u2003/.ui.LauncherUI'),
        'control-char',
      );
      // C1 控制字符（U+0080–U+009F）：Character.isISOControl 命中，Dart 的
      // `rune < 0x20 || rune == 0x7F` 判不到
      expect(
        validateFnthinkShortcutTarget('com.tencent.mm\u0085/.A'),
        'control-char',
      );
      expect(
        validateFnthinkShortcutTarget('weixin://dl/sca\u009Fn'),
        'control-char',
      );
      // 超长：原生 MAX_TARGET_CHARS = 512（Dart 的 String.length 与 Kotlin 同为 UTF-16 单元）
      final exact =
          'https://example.com/${'a' * (kFnthinkShortcutTargetCap - 20)}';
      expect(exact.length, kFnthinkShortcutTargetCap);
      expect(validateFnthinkShortcutTarget(exact), isNull);
      expect(
        validateFnthinkShortcutTarget(
          '$exact'
          'a',
        ),
        'too-long',
      );
    });

    test('名字校验：1–32 字、无控制字符', () {
      expect(validateFnthinkShortcutName('开门'), isNull);
      expect(validateFnthinkShortcutName(''), 'empty');
      expect(validateFnthinkShortcutName('x' * 33), 'too-long');
      expect(validateFnthinkShortcutName('a\nb'), 'control-char');
    });
  });

  group('读写往返', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('存了再读是同一张表（顺序也保持）', () async {
      await saveFnthinkShortcuts(const [
        FnthinkShortcut(name: '开门', target: 'home://gate/open'),
        FnthinkShortcut(name: '相机', target: 'com.android.camera/.Main'),
      ]);
      final rows = await loadFnthinkShortcuts();
      expect(rows.map((r) => r.name), ['开门', '相机']);
      expect(rows.first.target, 'home://gate/open');
    });

    test('坏行**保留并标出原因**（B24①：不该凭空消失）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kFnthinkShortcutsKey:
            '[{"name":"好的","target":"a://b"},{"name":"","target":"a://b"},'
            '{"name":"缺目标"},{"name":"怪目标","target":"不是目标"}, 42]',
      });
      final rows = await loadFnthinkShortcuts();
      // 两个字段都在的**内容坏行**必须留着（空名那条、怪目标那条）；
      // 缺字段的（`{"name":"缺目标"}`）与不是对象的（`42`）造不出这一行，只能丢。
      expect(rows.map((r) => r.name), ['好的', '', '怪目标']);
      expect(rows[0].isBroken, isFalse);
      expect(rows[0].nameProblem, isNull);
      expect(rows[0].targetProblem, isNull);
      expect(rows[1].isBroken, isTrue);
      expect(rows[1].nameProblem, 'empty');
      expect(rows[1].targetProblem, isNull);
      expect(rows[2].isBroken, isTrue);
      expect(rows[2].targetProblem, 'not-a-target');
      expect(rows[2].nameProblem, isNull);
    });

    test('结构坏（不是对象 / 缺字段）才跳过，且不是整表读不出来', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kFnthinkShortcutsKey:
            '[{"name":"好的","target":"a://b"},{"name":"缺目标"},'
            '{"target":"缺名称"},42,"字符串"]',
      });
      final rows = await loadFnthinkShortcuts();
      expect(rows.map((r) => r.name), ['好的']);
    });

    test('写前逐行校验：新增的坏行在这里就拒（B24②）', () async {
      await expectLater(
        saveFnthinkShortcuts([
          const FnthinkShortcut(name: '开门', target: 'home://gate/open'),
          // 超长名称：'x' * 33 不是常量表达式，这一行不能进 const 列表。
          FnthinkShortcut(name: 'x' * 33, target: 'a://b'),
        ]),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        saveFnthinkShortcuts(const [
          FnthinkShortcut(name: '开门', target: '不是目标'),
        ]),
        throwsA(isA<ArgumentError>()),
      );
      // 两条都拒 ⇒ 表里什么都没写进去（拒绝发生在写盘之前）。
      expect(await loadFnthinkShortcuts(), isEmpty);
    });

    test('存量坏行原样写回不拒（否则删一条合法行会连带弄丢坏行）', () async {
      await saveFnthinkShortcuts(const [
        FnthinkShortcut(name: '开门', target: 'home://gate/open'),
        FnthinkShortcut(
          name: '怪目标',
          target: '不是目标',
          targetProblem: 'not-a-target',
        ),
      ]);
      final rows = await loadFnthinkShortcuts();
      expect(rows.map((r) => r.name), ['开门', '怪目标']);
      expect(rows.last.isBroken, isTrue);
      expect(rows.last.targetProblem, 'not-a-target');
    });

    test('根本不是 JSON ⇒ 回空表（不抛）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kFnthinkShortcutsKey: 'not-json{',
      });
      expect(await loadFnthinkShortcuts(), isEmpty);
    });
  });

  test('按名字精确匹配、不猜', () {
    const rows = [
      FnthinkShortcut(name: '开门', target: 'home://gate'),
      FnthinkShortcut(name: '关门', target: 'home://gate/close'),
    ];
    expect(findFnthinkShortcut(rows, '开门')?.target, 'home://gate');
    expect(findFnthinkShortcut(rows, ' 开门 ')?.target, 'home://gate');
    expect(findFnthinkShortcut(rows, '开'), isNull);
    expect(findFnthinkShortcut(rows, '大门'), isNull);
  });

  test('坏行**也会命中**（远程点名它 ⇒ 原生拒 ⇒ app-launch-refused）', () {
    // B24①：跳过坏行时远程点名它得到「没这个登记」；保留后得到「已拒绝」——
    // 后者更接近真相：用户登记过它，只是打不开。
    const rows = [
      FnthinkShortcut(
        name: '怪目标',
        target: '不是目标',
        targetProblem: 'not-a-target',
      ),
    ];
    final hit = findFnthinkShortcut(rows, '怪目标');
    expect(hit, isNotNull);
    expect(hit!.isBroken, isTrue);
    expect(hit.target, '不是目标');
  });
}
