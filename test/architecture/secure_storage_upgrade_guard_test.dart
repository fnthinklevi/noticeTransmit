import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// flutter_secure_storage 的两步迁移闸。
///
/// 官方明确：v11 删掉了 v10 的旧 EncryptedSharedPreferences 迁移路径与后端，
/// 从 v9 直跳 v11 会让旧数据不可用；正确路径是 v9 → v10（首次访问自动迁移）→
/// 设备验证 → 再抬 v11。本仓已在生产设备上验证 v10 自定义 cipher 数据可读，
/// 现停在 11.x；这里钉住「不再回退到 10.x/9.x」与「不再传 v11 已删除的参数」。
void main() {
  final root = projectRoot();

  test('flutter_secure_storage 已抬到 11.x（10.x 仅为迁移前置档）', () {
    final pubspec = File('$root/pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('flutter_secure_storage: ^11.'));
    expect(pubspec, isNot(contains('flutter_secure_storage: ^10.')));
    expect(pubspec, isNot(contains('flutter_secure_storage: ^9.')));
  });

  test('不再传 v11 已删除的参数，跨算法迁移开关仍显式打开', () {
    final src = stripComments(
      File('$root/lib/services/secure_storage_service.dart').readAsStringSync(),
    );
    expect(
      src,
      isNot(contains('encryptedSharedPreferences')),
      reason: 'v10 起该参数被废弃、v11 已删除；传它会让 analyze --fatal-infos 红',
    );
    expect(
      src,
      isNot(contains('sharedPreferencesName')),
      reason: 'v11 已删除 sharedPreferencesName，命名空间隔离改用 storageNamespace',
    );
    expect(
      src,
      contains('migrateOnAlgorithmChange: true'),
      reason: '保留自定义 cipher 跨算法变更时的自动迁移能力',
    );
  });
}
