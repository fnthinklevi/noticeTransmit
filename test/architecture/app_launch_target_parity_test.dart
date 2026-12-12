import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_shortcut_registry.dart';

import '../support/source_guards.dart';

/// 「可被远程打开的入口」目标校验的**跨语言对齐**守卫（R26）。
///
/// 这一条能力有两把尺子，而且**只有原生那把说了算**：
///   * Dart `validateFnthinkShortcutTarget`（页面能不能存、读表时坏行跳不跳过）；
///   * 原生 `AppLaunch.parseTarget`（真去打开时认不认）。
///
/// 两把尺子一旦漂移，后果是确定的：页面里存得下、原生永远打不开，而远程那一发
/// 只会收到 `app-launch-refused` —— 用户既看不到原因，也没有地方可查。
///
/// R26 之前就漂着：Dart 只拒 `rune < 0x20 || rune == 0x7F`，原生拒的是
/// `Char.isWhitespace() || Char.isISOControl()` 且带 512 的长度上限。
/// 这个守卫钉住「原生那一侧的三条判据仍然长成 Dart 镜像假设的那个形状」：
/// 原生一旦改了长度上限或字符判据，这里先红，逼着人回头看 Dart 那一半。
void main() {
  final root = projectRoot();
  final kt = File(
    '$root/android/app/src/main/kotlin/com/fnthink/notice/AppLaunch.kt',
  );
  final src = kt.existsSync() ? stripComments(kt.readAsStringSync()) : '';

  test('原生 AppLaunch.kt 在场（守卫本身没失效）', () {
    expect(kt.existsSync(), isTrue, reason: '路径变了：${kt.path}');
    expect(src, contains('fun parseTarget'));
  });

  test('长度上限两边同值（原生 MAX_TARGET_CHARS == Dart kFnthinkShortcutTargetCap）', () {
    final m = RegExp(r'const\s+val\s+MAX_TARGET_CHARS\s*=\s*(\d+)')
        .firstMatch(src);
    expect(m, isNotNull, reason: '原生长度上限的写法变了，Dart 镜像要跟着改');
    expect(
      int.parse(m!.group(1)!),
      kFnthinkShortcutTargetCap,
      reason:
          '两边的长度上限必须同值：原生认 512 以上的串 / 或 Dart 比原生更严，'
          '都会变成「一边存得下、另一边打不开」。',
    );
  });

  test('原生仍按 isWhitespace + isISOControl 逐字拒（镜像的字符判据前提）', () {
    expect(
      src,
      contains('isWhitespace()'),
      reason: '原生不再拒空白 ⇒ Dart 侧收紧内部空白就是多余的，得一起改',
    );
    expect(
      src,
      contains('isISOControl()'),
      reason: '原生不再拒控制字符 ⇒ Dart 侧收紧 C1 段就是多余的，得一起改',
    );
  });

  test('原生的两种形态切分与 Dart 一致（斜杠在冒号之前算组件）', () {
    // 两边都是：斜杠在冒号之前且不在头 ⇒ 组件；否则冒号之前是 scheme ⇒ URI。
    expect(
      src,
      contains('slash > 0 && (colon < 0 || slash < colon)'),
      reason: '形态切分变了 ⇒ 两边对同一个串的认/不认会分叉',
    );
    expect(
      src,
      // Kotlin 源码里的字面量是 `Regex("^[A-Za-z][A-Za-z0-9+.\\-]*$")`（反斜杠转义过一次）。
      contains(r'^[A-Za-z][A-Za-z0-9+.\\-]*$'),
      reason: 'scheme 正则变了 ⇒ 两边会分叉',
    );
  });
}
