import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// 公开文档与仓库真实值的一致性守卫。
///
/// 公开文档不再写死用例数 / 文件数 / LOC 等易漂移统计数字（原 `gen_readings.py`
/// 读数表与 CI 自动校平已移除）；这里只保留两类稳定事实：
/// SECURITY 的受支持版本与 `pubspec.yaml` 同源、NOTICE 引用的协议文件真实存在。
void main() {
  final root = projectRoot();

  String read(String rel) => File('$root/$rel').readAsStringSync();

  test('SECURITY 中英双语的受支持版本等于 pubspec 版本', () {
    final pubspec = read('pubspec.yaml');
    final m = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(m, isNotNull, reason: 'pubspec.yaml 读不出版本号 ⇒ 守卫无从比对');
    final version = m!.group(1)!;
    final build = m.group(2)!;
    expect(
      read('SECURITY.md'),
      contains('v$version（build $build）'),
      reason: 'SECURITY.md 的支持版本与 pubspec 漂移（安全政策写了一个错误的受支持版本）',
    );
    expect(
      read('SECURITY-en.md'),
      contains('v$version (build $build)'),
      reason: 'SECURITY-en.md 的支持版本与 pubspec 漂移（security policy names a wrong supported version）',
    );
  });

  test('NOTICE 引用的每一个 protocol 文件都真实存在', () {
    final refs = RegExp(r'(?:server/)?protocol/[A-Za-z0-9._-]+')
        .allMatches(read('NOTICE'))
        .map((m) => m.group(0)!)
        .toSet();
    expect(refs, isNotEmpty, reason: 'NOTICE 里一个 protocol 文件都没引用 ⇒ 守卫空转');
    for (final ref in refs) {
      expect(
        File('$root/$ref').existsSync(),
        isTrue,
        reason: 'NOTICE 引用了不存在的 $ref —— 法律文件里的断链可被审计',
      );
    }
  });
}
