import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// sqflite_sqlcipher 3.4.1 的 vendored 补丁（2026-12-19 真机启动日志的修复）。
///
/// 真机现象：魅族 21 / 小米 HyperOS 启动日志反复出现
/// `SQLiteConnection: Could not change the database journal mode ... from 'wal'
/// to 'delete' ... database is locked`；魅族另有
/// `[fnthink] 配对账没落下去：DatabaseException(database is locked (code 5))
/// ... fnthink_pair_requests`。
///
/// 病根：Dart 侧已把库持久设为 WAL，但插件 `Database.open()` 没带
/// `ENABLE_WRITE_AHEAD_LOGGING`，SQLCipher 的 `SQLiteConnection.open()` 每次都以
/// 默认 rollback journal（DELETE）模式打开并执行 `setJournalMode("DELETE")`：
/// 撞上另一条连接就刷上面那条日志；另一条空闲时还可能真切回 DELETE，随后 Dart
/// `onConfigure` 再切 WAL，切换窗口里其它连接的写吃 `SQLITE_BUSY`。
///
/// 这里钉住三件事：
/// 1) override 指向 vendored 目录（补丁真的会被用上）；
/// 2) 可写 `open()` 带 `ENABLE_WRITE_AHEAD_LOGGING`，只读路径仍是 `OPEN_READONLY`；
/// 3) 插件 Android 源码里不再有无 WAL flag 的可写打开。
void main() {
  final root = projectRoot();
  final javaPath =
      '$root/third_party/sqflite_sqlcipher/android/src/main/java/'
      'com/davidmartos96/sqflite_sqlcipher/Database.java';

  String read(String path) => File(path).readAsStringSync();
  String code(String path) => stripComments(read(path));

  test('pubspec 把 sqflite_sqlcipher 指到 vendored 目录（补丁才生效）', () {
    final pubspec = read('$root/pubspec.yaml');
    expect(pubspec, contains('dependency_overrides:'));
    expect(pubspec, contains('sqflite_sqlcipher:'));
    expect(pubspec, contains('path: third_party/sqflite_sqlcipher'));

    final vendored = read('$root/third_party/sqflite_sqlcipher/pubspec.yaml');
    expect(vendored, contains('name: sqflite_sqlcipher'));
    expect(vendored, contains('version: 3.4.1'));
    expect(
      File('$root/third_party/sqflite_sqlcipher/LICENSE').existsSync(),
      isTrue,
      reason: 'vendored 包必须带许可证',
    );
  });

  test('可写 open() 带 ENABLE_WRITE_AHEAD_LOGGING，不再先切 DELETE', () {
    final open = blockAfter(code(javaPath), 'public void open()');
    expect(
      open,
      contains('SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING'),
      reason:
          '不带 WAL flag ⇒ SQLCipher open 时 setJournalMode("DELETE") 会切 WAL→DELETE，'
          '刷 database is locked 日志并给其它连接制造 SQLITE_BUSY',
    );
    expect(
      open,
      contains('SQLiteDatabase.CREATE_IF_NECESSARY'),
      reason: '仍然要保留 CREATE_IF_NECESSARY，否则首次开库不会建文件',
    );
    expect(
      open,
      isNot(contains('openWithFlags(SQLiteDatabase.CREATE_IF_NECESSARY);')),
    );
  });

  test('只读路径保持 OPEN_READONLY（只读连接不参与 WAL 切换）', () {
    final readOnly = blockAfter(code(javaPath), 'public void openReadOnly()');
    expect(readOnly, contains('SQLiteDatabase.OPEN_READONLY'));
    expect(
      readOnly,
      isNot(contains('ENABLE_WRITE_AHEAD_LOGGING')),
      reason: '只读连接带 WAL 写 flag 会被 SQLCipher 拒绝 / 语义错误',
    );
  });

  test('整个插件 Android 源码不再出现无 WAL flag 的可写 CREATE_IF_NECESSARY 打开', () {
    final androidDir = Directory('$root/third_party/sqflite_sqlcipher/android');
    final offenders = <String>[];
    for (final entity in androidDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.java')) continue;
      final stripped = stripComments(entity.readAsStringSync());
      if (RegExp(r'openWithFlags\(\s*SQLiteDatabase\.CREATE_IF_NECESSARY\s*\)')
          .hasMatch(stripped)) {
        offenders.add(entity.path);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: '有可写开库路径没带 ENABLE_WRITE_AHEAD_LOGGING ⇒ WAL→DELETE 切换会回来',
    );
  });
}
