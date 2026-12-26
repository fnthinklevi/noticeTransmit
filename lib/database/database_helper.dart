import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../models/email_channel.dart';
import '../models/delivery_status.dart';
import '../models/webhook_channel.dart';
import '../models/fnthink_channel.dart';
import '../models/fnthink_inbox_message.dart';
import '../models/fnthink_peer.dart';
import '../models/fnthink_pair_request_record.dart';
import '../models/fnthink_remote_execution_record.dart';

import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database_open_triage.dart';
import 'database_recovery.dart';
import '../services/channel_display.dart';
import '../services/engine_rule_codec.dart';
import '../services/fnthink_remote_execution.dart';
import '../services/fnthink_sms_retention.dart';
import '../services/native_channel_invalidator.dart';
import '../services/secure_storage_service.dart';

/// 数据库加密密钥丢失/损坏异常。
/// 由 [_initDatabase] 捕获后走「备份原库 + 重建」路径，禁止静默删库。
class DatabaseKeyLostException implements Exception {}

/// 安全存储本身不可用（T222）：Keystore 主密钥失效 / 读写超时。
///
/// 与 [DatabaseKeyLostException] 的区别是**下一步不一样**：密钥"丢了"还能写一把新的；
/// 安全存储"读不出来"时连新钥匙都存不进去，所以只能 fail-closed —— **不动原库、不重建**，
/// 把一句能照做的错误交到界面（重试无效时由用户清应用数据，Keystore 键随 `pm clear` 一起消失）。
class DatabaseSecureStorageException implements Exception {
  const DatabaseSecureStorageException(this.cause);

  final Object cause;

  @override
  String toString() => '数据库密钥读不出来（安全存储不可用）：$cause';
}

/// Webhook 通道存取抽象。
/// 默认实现为 SQLCipher 加密库 [DatabaseHelper]；测试可注入伪实现，
/// 以覆盖「UI 通道 → DB 行 → 原生同步」的完整保存链路而不依赖原生加密库。
abstract class WebhookChannelStore {
  Future<List<Map<String, dynamic>>> getWebhookChannels();
  Future<void> saveWebhookChannels(List<Map<String, dynamic>> channels);
}

/// 自建应用通道存储抽象（可注入 fake 供测试）
abstract class AppChannelStore {
  Future<List<Map<String, dynamic>>> getAppChannels();
  Future<void> saveAppChannels(List<Map<String, dynamic>> channels);
}

/// 邮件通道存储抽象（可注入 fake 供测试）。
/// 有了它，备份恢复的 12 个类别才能在纯 Dart 测试里整体跑通 ——
/// 此前 EmailService 硬连 SQLCipher 单例，restorePayload 一律测不到邮件分支。
abstract class EmailChannelStore {
  Future<List<Map<String, dynamic>>> getEmailChannels();
  Future<void> saveEmailChannels(List<Map<String, dynamic>> channels);
}

/// 通知引擎规则存储抽象（T20）。可按族注入 fake，供服务层与 widget 测试使用。
/// 传/收的都是**归一后的 UI map**（id/type/value/enabled/title/content），
/// 列名只在本文件内部出现 —— 形状的契约在 `EngineRuleCodec`。
abstract class EngineRuleStore {
  Future<List<Map<String, dynamic>>> getEngineRules(String family);
  Future<void> saveEngineRules(String family, List<Map<String, dynamic>> rules);
}

/// 「这台已监听的短信留存」那一路的读口（T124 ①，**只读**）。
///
/// 为什么只开一个读口：这一格今天由监听那一族写（`type='sms'` 那些行），本片不新增写入者 ——
/// 多一个写的人就等于多一条正文进库的路，而那不是这一片要回答的问题。
abstract class SmsRetentionStore {
  Future<List<Map<String, Object?>>> searchSmsRetention(
    String keyword, {
    int limit,
  });
}

class DatabaseHelper
    implements
        WebhookChannelStore,
        AppChannelStore,
        EmailChannelStore,
        EngineRuleStore,
        SmsRetentionStore {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;
  static const _encryptedDbName = 'notice_transmit_encrypted.db';
  static const _oldDbName = 'notice_transmit.db';
  static const _encryptionKeyStoreKey = 'db_encryption_key';

  /// P1-1：上一次**成功打开**后写入的 schema 版本。
  ///
  /// 判据只回答一件事：下次开库前要不要先拍一份「迁移前快照」。标记缺失（存量用户第一次
  /// 升到带本机制的版本）按「不知道版本」处理 —— 仍拍一份，宁可多复制一次也不裸迁移。
  static const _lastOpenedVersionKey = 'db_last_opened_version';

  /// 当前 schema 版本。**任何** openDatabase 调用（含迁移期新建的加密库）都必须用它，
  /// 否则库会被贴上旧版本号（历史缺陷：迁移期用 version:3 建库，而 _onCreate 已是全量
  /// schema）→ 下次启动触发 onUpgrade(3→N)，对已存在的列重复 ALTER 抛 duplicate column，
  /// 打开失败即备份重建空库，用户历史与库内通道配置全丢。
  static const int dbVersion = 32;

  /// 开库后给每条连接的锁等待上界（毫秒）。机制说明见 [_tuneOpen]。
  ///
  /// 1 秒而不是 5 秒：残留连接持锁时，启动链上任何一次写都不该把「等锁」累加到超过
  /// 启动页的 8 秒步（每步两次写库就是 10 秒）。锁冲突要**尽快变成可捕获的错误**，
  /// 由调用方决定是停手（留在原生队列下次再交）还是跳过。
  static const int busyTimeoutMs = 1000;

  /// T199 ③（第一刀）：这一颗 isolate 允不允许做**破坏性**的开库动作。
  ///
  /// 破坏性＝备份改名（`.corrupt-*`）／丢密钥重建／清理旧明文库的迁移／让原生通道镜像失效。
  /// 这些动作一旦做错就是整库历史清零，而"做错"最容易发生在**没有界面的那颗引擎**里
  /// （T219 真机：后台轮留下的悬挂事务让前台永久打不开）。
  ///
  /// 判据收在这一处：前台（有用户、有重试、有恢复入口）为 true；后台那一轮在开库前置
  /// false —— 它遇到打不开就跳过这一轮（消息留在服务端，下一轮再取），
  /// 把"要不要备份/重建"这件事留给看得到界面的人。
  static bool allowDestructiveOpen = true;

  /// 仅供测试：把本类的读写指到调用方自备的 ffi 库上。
  ///
  /// 为什么开这个口子：`EngineRuleStore` 那几个方法里真正会咬人的是**SQL 本身**
  /// （整族替换写成了整表 `delete` 就会"存电量丢温度"），而注入 fake 存储测不出来 ——
  /// fake 里没有"删掉另一族"这回事。有了它，用例跑的是真 SQLite，又不必去碰
  /// SQLCipher 单例那个跨测试文件共享的库文件。⚠ 用完必须在 tearDown 里置回 null。
  @visibleForTesting
  Database? debugDatabase;

  Future<Database> get database async {
    final override = debugDatabase;
    if (override != null) return override;
    if (_database != null && _database!.isOpen) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// 获取数据库加密密钥（AES-256，存储在 Android Keystore 中）。
  ///
  /// 仅在加密数据库尚不存在时允许生成新密钥（首次启动）。若加密库已存在而密钥
  /// 缺失/长度不符，说明是密钥丢失而非首次启动——此时禁止用新密钥覆盖存储，
  /// 抛出 [DatabaseKeyLostException] 交由上层备份原库，避免旧库永久无法打开、
  /// 数据被静默清空。
  Future<String> _getEncryptionKey() async {
    final secureStorage = SecureStorageService();
    String? key;
    try {
      key = await secureStorage.read(_encryptionKeyStoreKey);
    } catch (e) {
      // T222：Keystore 主密钥失效时 read 抛（SecurityException / 5 秒超时）。
      // 先回读一次 —— 插件初始化失败后有时第二次能自愈；仍失败就 fail-closed 交给上层：
      // 既不生成一把"存不进去"的新钥匙，也不动原库（重建留给看得到界面的人）。
      try {
        key = await secureStorage.read(_encryptionKeyStoreKey);
      } catch (retryError) {
        throw DatabaseSecureStorageException('$e / $retryError');
      }
    }
    if (key == null || key.length != 64) {
      final databasesPath = await getDatabasesPath();
      final encryptedExists = await File(join(databasesPath, _encryptedDbName))
          .exists();
      if (!encryptedExists) {
        // 首次启动（无库无钥）：生成 256 位随机十六进制密钥
        key = _generateRandomHexKey();
        await secureStorage.write(_encryptionKeyStoreKey, key);
      } else {
        throw DatabaseKeyLostException();
      }
    }
    return key;
  }

  String _generateRandomHexKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<Database> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final encryptedPath = join(databasesPath, _encryptedDbName);
    final oldPath = join(databasesPath, _oldDbName);
    final destructive = allowDestructiveOpen;
    final encryptedExists = await File(encryptedPath).exists();

    // T199 ③：后台那一轮不许"顺手建一个空库"。它建出来的库会让前台那次迁移被跳过
    // （迁移只在"新库不存在"时执行），旧明文库的历史就永远进不来。
    // ⚠ 这一支必须在取密钥与迁移之前：取密钥失败会生成一把新钥匙，同样是破坏性的。
    if (!destructive && !encryptedExists) {
      final e = StateError('encrypted-db-not-created-yet');
      DatabaseHealth.recordOpenFailure(e);
      throw DatabaseUnavailableException(e);
    }

    // 密钥丢失时先备份原库（保留恢复路径），再为新库生成新密钥；
    // 绝不静默覆盖密钥 → 旧库彻底无法打开、数据被悄悄清空。
    String password;
    try {
      password = await _getEncryptionKey();
    } on DatabaseKeyLostException catch (e) {
      if (!destructive) {
        // 后台这一轮：不备份、不换钥、不重建 —— 换个空钥匙等于把旧库变成永远打不开的
        // 一堆字节，而这件事必须由看得到界面的人决定。
        DatabaseHealth.recordOpenFailure(e);
        throw DatabaseUnavailableException(e);
      }
      await _invalidateNativeChannels();
      await _backupDatabaseFile(encryptedPath);
      await _backupDatabaseFile(oldPath);
      password = _generateRandomHexKey();
      try {
        await SecureStorageService().write(_encryptionKeyStoreKey, password);
      } catch (writeError) {
        // 钥匙生成出来了却存不进去 ⇒ 这与"密钥丢了"不是同一条：原库已备份、当前库已改名，
        // 但新库没有可用的钥匙就不许建（建了下次也打不开）。交回显式出口。
        final wrapped = DatabaseSecureStorageException(writeError);
        DatabaseHealth.recordOpenFailure(wrapped);
        throw DatabaseUnavailableException(wrapped);
      }
    } on DatabaseSecureStorageException catch (e) {
      // T222：安全存储读不出来 ⇒ fail-closed。**不动原库、不生成新钥匙**，
      // 由界面显示「安全存储不可用」并给出唯一的恢复路径（清应用数据让 Keystore 键一起消失）。
      DatabaseHealth.recordOpenFailure(e);
      throw DatabaseUnavailableException(e);
    }

    // 从旧明文数据库迁移数据到新加密数据库
    await _migrateOldDatabaseIfNeeded(oldPath, encryptedPath, password);

    // P1-1：真正会跑 onUpgrade 的那次打开之前，先把旧库整份留一份。
    // 只对「本次调用之前就已存在的加密库」拍快照：首次启动/刚从旧明文库迁建出来的库
    // 没有更早的历史可回滚，复制它只会多占一份磁盘。
    final migrationSnapshotPath = encryptedExists
        ? await _snapshotBeforeMigrationIfNeeded(encryptedPath)
        : null;

    try {
      final opened = await _tuneOpen(
        await openDatabase(
          encryptedPath,
          password: password,
          version: dbVersion,
          onConfigure: _configureConnection,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
          // T253：不复用别的 isolate 留下的连接（病根与两条约束见 [_tuneOpen]）。
          singleInstance: false,
        ),
      );
      return await _recordOpenSuccess(opened, encryptedPath);
    } catch (e) {
      // T199：只有“文件本身坏了”才允许改名重建。旧写法把任何异常（含一次
      // SqfliteSqlCipherOpenDatabaseOptions 类型转换错误）都当成库损坏，
      // 健康库被改成 .corrupt-*、再重建空库，整库历史就此清零。
      DatabaseHealth.recordOpenFailure(e);
      if (!DatabaseOpenTriage.isCorruption(e)) {
        throw DatabaseUnavailableException(
          e,
          migrationSnapshotPath: migrationSnapshotPath,
        );
      }
      if (!destructive) {
        // 后台这一轮：只记一次失败就走 —— 改名重建是前台看得到界面的人决定的事。
        throw DatabaseUnavailableException(
          e,
          migrationSnapshotPath: migrationSnapshotPath,
        );
      }
      await _invalidateNativeChannels();
      // 打开失败（确认为密钥不符 / 库文件损坏）：先备份原文件再重建，避免数据被静默清空。
      // 备份文件保留在磁盘上，作为人工恢复路径。
      await _backupDatabaseFile(encryptedPath);
      await _backupDatabaseFile(oldPath);
      try {
        final opened = await _tuneOpen(
          await openDatabase(
            encryptedPath,
            password: password,
            version: dbVersion,
            onConfigure: _configureConnection,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
            singleInstance: false,
          ),
        );
        return await _recordOpenSuccess(opened, encryptedPath);
      } catch (retryError) {
        // 备份之后仍打不开：原库已保留，不许再改名第二次；交给页面显式报错/重试。
        DatabaseHealth.recordOpenFailure(retryError);
        throw DatabaseUnavailableException(
          retryError,
          migrationSnapshotPath: migrationSnapshotPath,
        );
      }
    }
  }

  /// 连接级配置：**在版本检查/迁移之前**执行（`onConfigure` 的语义）。
  ///
  /// 两件事都必须抢在迁移前面：
  ///  - `busy_timeout`：迁移本身是一次写事务，被残留连接占住时同样要有上界；
  ///  - `journal_mode=WAL`：本项目的库此前从未启用 WAL（插件里的
  ///    `enableWriteAheadLogging()` 没有任何调用点）。rollback journal 下
  ///    `db.transaction()` 发出的 `BEGIN EXCLUSIVE` 连读都会挡住，任何一个引擎
  ///    死在事务中途留下的连接都会让整个库不可用。WAL 让读不再被写事务挡住，
  ///    也把 UI 与常驻服务引擎之间的日常写冲突降下来。
  ///
  /// WAL 设置失败不改变开库结论（可能正被残留连接占着）：这一次按原 journal 模式跑，
  /// 下次启动再试。备份/恢复链路会同时搬运 `-wal`/`-shm` 旁车文件（见 `_moveBundle`）。
  Future<void> _configureConnection(Database db) async {
    // ⚠ 必须走 rawQuery：`PRAGMA busy_timeout = N` 会返回一行（新的超时值），
    // 插件把它交给 `execSQL` 时会抛 "Queries can be performed using SQLiteDatabase
    // query or rawQuery methods only" —— 那正是 T253 的 busy_timeout 在真机上
    // **从未生效**的原因（2026-11-21 覆盖安装后的日志实测）。
    try {
      await db.rawQuery('PRAGMA busy_timeout = $busyTimeoutMs');
    } catch (e) {
      debugPrint('设置 busy_timeout 失败（不影响开库）: $e');
    }
    try {
      final rows = await db.rawQuery('PRAGMA journal_mode=WAL');
      final mode = rows.isEmpty ? null : rows.first.values.first;
      if ('$mode'.toLowerCase() != 'wal') {
        debugPrint('启用 WAL 未生效（当前 journal_mode=$mode）');
      }
    } catch (e) {
      debugPrint('启用 WAL 失败（本次按原 journal 模式运行）: $e');
    }
  }

  /// T253：开库之后的连接级兜底（`onConfigure` 已设过一遍；这里是老调用点与
  /// 直接 `openDatabase` 的路径的同一道保险）。
  ///
  /// 病根在插件的连接复用：`singleInstance` 缺省 true ⇒ 跨 isolate 复用**同一个**
  /// Database 对象；后台引擎死在事务中途时，那条连接与它持有的事务不会被 detach 关掉，
  /// 前台再写就排在它后面等框架连接池，而那个等待**没有超时**。
  ///  - 调用点传 `singleInstance: false` ⇒ 每个引擎各持一条连接，锁冲突退化成
  ///    SQLite 层的 BUSY，不再有"排在别人的悬挂事务后面"这条无界等待；
  ///  - `busy_timeout` 让 BUSY 在 [busyTimeoutMs] 内变成可捕获的错误 ⇒
  ///    界面能显式报错并给出恢复入口（启动页那一步见 `runBoundedStartupStep`）。
  ///  - WAL（见 [_configureConnection]）让残留的**读**事务不再挡写。
  Future<Database> _tuneOpen(Database db) async {
    try {
      // 同 `_configureConnection`：这条 PRAGMA 返回一行，必须 rawQuery。
      await db.rawQuery('PRAGMA busy_timeout = $busyTimeoutMs');
    } catch (e) {
      // 设不上不改变开库结论：连接已经是本 isolate 独占的，最坏是锁冲突回到框架默认档。
      debugPrint('设置 busy_timeout 失败（不影响开库）: $e');
    }
    return db;
  }

  /// 计划内停止（后台那一轮跑完）时把连接还回去。**不是**给界面用的。
  ///
  /// 为什么必须显式关：插件 3.4.1 的 `onDetachedFromEngine` **不关库**（只清 channel），
  /// 而调用点已改成 `singleInstance: false` —— 每条连接都是独占的一份，不关就只会在
  /// 插件的静态表里越积越多；死在中途的那几条还攥着 WAL 写锁。
  /// 关不掉不改变"下一次懒打开"的结论：_database 已先清空。
  Future<void> close() async {
    final old = _database;
    _database = null;
    if (old == null || !old.isOpen) return;
    try {
      await old.close();
    } catch (e) {
      debugPrint('关闭数据库连接失败（下次懒打开会重试）: $e');
    }
  }

  Future<void> _invalidateNativeChannels() async {
    try {
      await invalidateNativeChannelMirrors();
    } catch (e) {
      DatabaseHealth.recordOpenFailure(e);
      throw DatabaseUnavailableException(e);
    }
  }

  /// T199 ④：写库失败的诊断计数只有这一处作者。
  ///
  /// 不改调用方的语义（异常原样上抛），只把“写失败了几次、最后一次是什么”记下来，
  /// 供页面/日志与 T196 那批自检同屏读。包在**已拿到句柄之后**的写动作上，
  /// 不把“打不开”重复记成一次写失败。
  Future<T> _write<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      DatabaseHealth.recordWriteFailure(e);
      rethrow;
    }
  }

  /// T199 ④：清掉坏句柄并重开一次（页面「重试」按钮的唯一入口）。
  ///
  /// 只在**打开失败**路径用：先把可能半开的句柄 close 掉、把静态缓存清空，
  /// 再走同一套 `_initDatabase`。打开成功与否仍由同一个作者回答，不另写判据。
  Future<Database> retryOpen() async {
    final old = _database;
    _database = null;
    if (old != null && old.isOpen) {
      try {
        await old.close();
      } catch (_) {
        // 半坏句柄关不掉不改变重试结论；_database 已清空。
      }
    }
    DatabaseHealth.clearOpenFailure();
    return database;
  }

  /// T199 ②：用重建前留下的旧库备份替换当前库。
  ///
  /// 顺序是判据：**先校验、再动当前库**。校验用只读句柄跑 `PRAGMA integrity_check`，
  /// 不通过就抛 [DatabaseRestoreException]，此时当前库与原备份都未被改动。
  /// 覆盖前把当前库改名为 `.before-restore-*`；覆盖后若重开失败，删掉半成品并把
  /// 回滚副本改回来，再走同一套 `_initDatabase` —— 恢复失败不许把用户留在空库上。
  ///
  /// 旧备份本身保留在磁盘上（成功恢复也不删），这样再来一次仍有原件。
  Future<void> restoreFromBackup(String backupPath) async {
    final String password;
    try {
      password = await _getEncryptionKey();
    } catch (e) {
      throw DatabaseRestoreException('读不到当前库密钥：$e');
    }
    await DatabaseRecovery.verifyReadable(backupPath, password);

    final dbPath = join(await getDatabasesPath(), _encryptedDbName);
    final previous = _database;
    _database = null;
    if (previous != null && previous.isOpen) {
      try {
        await previous.close();
      } catch (_) {
        // 半坏句柄关不掉不改变恢复结论：_database 已清空，后面会重新开。
      }
    }

    final rollbackPath =
        '$dbPath.before-restore-${DateTime.now().millisecondsSinceEpoch}';
    var movedCurrent = false;
    try {
      // 当前库与它的 WAL 旁车一起挪走：只挪主文件会把旧 WAL 留给刚恢复的库。
      if (await File(dbPath).exists()) {
        await _moveBundle(dbPath, rollbackPath);
        movedCurrent = true;
      }
      await _copyBundle(backupPath, dbPath);
      _database = await _initDatabase();
    } catch (e) {
      await _deleteBundle(dbPath);
      if (movedCurrent) {
        try {
          await _moveBundle(rollbackPath, dbPath);
        } catch (_) {}
      }
      try {
        _database = await _initDatabase();
      } catch (_) {
        // 回滚也打不开时保留第一次的失败原因；页面会显式报错并可重试。
      }
      throw DatabaseRestoreException('$e');
    }
  }

  /// 把指定数据库文件（连同 WAL 旁车）重命名为带时间戳的备份文件（保留原数据供恢复）。
  /// 返回备份路径；主文件不存在或重命名失败时返回 null。
  ///
  /// ⚠ WAL 模式下**最近提交的数据可能还在 `-wal` 里**：只搬主文件等于把最近那段历史
  /// 留在原地（新库一建，旧 WAL 会被当成新库的旁车读，最坏是"库坏了"）。
  /// 三个文件必须一起走、一起回来（见 [_moveBundle] / [_copyBundle]）。
  Future<String?> _backupDatabaseFile(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final backupPath =
          '$path.corrupt-${DateTime.now().millisecondsSinceEpoch}';
      await _moveBundle(path, backupPath);
      return backupPath;
    } catch (_) {
      return null;
    }
  }

  static const _dbSidecars = <String>['-wal', '-shm'];

  /// 移动一整份库（主文件 + 旁车）。主文件不在 ⇒ 什么都不做（旁车没有意义）。
  Future<void> _moveBundle(String from, String to) async {
    if (!await File(from).exists()) return;
    await File(from).rename(to);
    for (final suffix in _dbSidecars) {
      final sidecar = File('$from$suffix');
      if (await sidecar.exists()) {
        final target = File('$to$suffix');
        if (await target.exists()) await target.delete();
        await sidecar.rename('$to$suffix');
      }
    }
  }

  /// 复制一整份库（主文件 + 旁车）。备份/恢复只认这一对动作，避免只搬一半。
  Future<void> _copyBundle(String from, String to) async {
    await File(from).copy(to);
    for (final suffix in _dbSidecars) {
      final sidecar = File('$from$suffix');
      if (await sidecar.exists()) {
        await sidecar.copy('$to$suffix');
      }
    }
  }

  /// 删掉一整份库（主文件 + 旁车）。
  Future<void> _deleteBundle(String path) async {
    for (final suffix in const ['', ..._dbSidecars]) {
      try {
        final file = File('$path$suffix');
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  /// P1-1：迁移前自动快照 —— 在**真正会跑 onUpgrade 的那次打开之前**，把旧库整份复制一份。
  ///
  /// 为什么不能复用 [_backupDatabaseFile]：那条路径是「打开失败后把库改名成 `.corrupt-*`」，
  /// 属破坏性动作；而快照必须发生在打开**之前**，且不能动当前库。复制（不是移动）让
  /// 迁移失败时磁盘上同时留有原库与快照，页面才有东西可恢复。
  ///
  /// 只在版本确实要变时拍（标记 == [dbVersion] 直接跳过）。同一版本的重试复用上一份快照，
  /// 不给每次「重试」都堆一份整库副本。任何异常都不上抛 —— 没有快照最多回到旧行为，
  /// 挡在这里等于让用户连试都试不了。
  Future<String?> _snapshotBeforeMigrationIfNeeded(String encryptedPath) async {
    try {
      if (!await File(encryptedPath).exists()) return null;
      final lastOpened = await _readLastOpenedVersion();
      if (lastOpened == dbVersion) return null;
      final from = lastOpened?.toString() ?? 'unknown';
      final prefix =
          '$encryptedPath${DatabaseRecovery.migrationSnapshotSuffix}${from}_';
      final existing = await _findSnapshot(prefix);
      if (existing != null) {
        debugPrint('[db] 复用迁移前快照：$existing');
        return existing;
      }
      final snapshotPath = '$prefix${DateTime.now().millisecondsSinceEpoch}';
      await _copyBundle(encryptedPath, snapshotPath);
      debugPrint('[db] 迁移前快照：$snapshotPath');
      return snapshotPath;
    } catch (e) {
      debugPrint('[db] 迁移前快照失败（不影响开库）：$e');
      return null;
    }
  }

  Future<int?> _readLastOpenedVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_lastOpenedVersionKey);
    } catch (e) {
      // 读不到标记就按「不知道版本」处理 —— 保守地拍一份，而不是跳过迁移备份。
      debugPrint('[db] 读取上次版本标记失败（按未知版本拍快照）：$e');
      return null;
    }
  }

  Future<String?> _findSnapshot(String prefix) async {
    final dir = Directory(dirname(prefix));
    if (!await dir.exists()) return null;
    String? latest;
    DateTime? latestAt;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (!entity.path.startsWith(prefix) ||
          !DatabaseRecovery.isMigrationSnapshotFileName(
            basename(entity.path),
          )) {
        continue;
      }
      final stat = await entity.stat();
      if (latest == null || stat.modified.isAfter(latestAt!)) {
        latest = entity.path;
        latestAt = stat.modified;
      }
    }
    return latest;
  }

  /// 开库成功后写入「上次成功版本」，并把更早的迁移前快照清到只剩最新一份。
  ///
  /// 只留一份：快照是升级当口的救生圈，不是无限归档。更早的那份已经被这次成功迁移
  /// 跨过去，留着只会随版本数线性占盘；而最新的那份仍能覆盖「下一次升级失败」。
  Future<Database> _recordOpenSuccess(Database db, String encryptedPath) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastOpenedVersionKey, dbVersion);
    } catch (e) {
      // 标记写不进去只会让下次多拍一份快照，不改变本次打开的结论。
      debugPrint('[db] 记录版本标记失败（不影响本次打开）：$e');
    }
    await _pruneMigrationSnapshots(encryptedPath);
    return db;
  }

  Future<void> _pruneMigrationSnapshots(String encryptedPath) async {
    try {
      final dir = Directory(dirname(encryptedPath));
      if (!await dir.exists()) return;
      final snapshots = <MapEntry<File, DateTime>>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        if (!DatabaseRecovery.isMigrationSnapshotFileName(
          basename(entity.path),
        )) {
          continue;
        }
        snapshots.add(MapEntry(entity, (await entity.stat()).modified));
      }
      if (snapshots.length <= 1) return;
      snapshots.sort((a, b) => b.value.compareTo(a.value));
      for (final old in snapshots.skip(1)) {
        await _deleteBundle(old.key.path);
        debugPrint('[db] 清理旧的迁移前快照：${old.key.path}');
      }
    } catch (e) {
      debugPrint('[db] 清理迁移前快照失败（不影响开库）：$e');
    }
  }

  /// 从旧明文数据库迁移数据到新加密数据库。
  ///
  /// 仅在旧数据库存在且新加密数据库不存在时执行。
  /// 迁移完成后删除旧数据库文件。
  Future<void> _migrateOldDatabaseIfNeeded(
    String oldPath,
    String encryptedPath,
    String password,
  ) async {
    final oldExists = await File(oldPath).exists();
    final encryptedExists = await File(encryptedPath).exists();

    // 只有旧库存在且新库不存在时才迁移
    if (!oldExists || encryptedExists) return;

    List<Map<String, dynamic>> oldNotifications = [];
    List<Map<String, dynamic>> oldPending = [];

    // 1. 打开旧明文数据库（不传 password，SQLCipher 可读取明文库）
    try {
      final oldDb = await openDatabase(oldPath, version: 3);
      try {
        oldNotifications = await oldDb.query('notifications');
      } catch (_) {}
      try {
        oldPending = await oldDb.query('pending_notifications');
      } catch (_) {}
      await oldDb.close();
    } catch (_) {
      // 旧库无法打开 — 删除后跳过迁移
      try {
        await File(oldPath).delete();
      } catch (_) {}
      return;
    }

    // 没有数据可迁移 — 直接删除旧库
    if (oldNotifications.isEmpty && oldPending.isEmpty) {
      try {
        await File(oldPath).delete();
      } catch (_) {}
      return;
    }

    // 2. 创建新加密数据库并导入数据
    Database? newDb;
    try {
      newDb = await openDatabase(
        encryptedPath,
        password: password,
        // 与生产打开路径同版本号：迁移期建的是「当前全量 schema」的库，贴旧号会让
        // 下次启动跑 onUpgrade 并对已存在的列重复 ALTER（曾整库被备份重建）。
        version: dbVersion,
        onConfigure: _configureConnection,
        onCreate: _onCreate,
      );

      if (oldNotifications.isNotEmpty) {
        await newDb.transaction((txn) async {
          for (final record in oldNotifications) {
            try {
              await txn.insert(
                'notifications',
                record,
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            } catch (_) {}
          }
        });
      }

      if (oldPending.isNotEmpty) {
        await newDb.transaction((txn) async {
          for (final record in oldPending) {
            try {
              await txn.insert(
                'pending_notifications',
                record,
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            } catch (_) {}
          }
        });
      }

      await newDb.close();
      newDb = null;
    } catch (_) {
      // 迁移失败 — 删除残损的加密库，下次启动重试
      if (newDb != null) {
        try {
          await newDb.close();
        } catch (_) {}
      }
      try {
        await File(encryptedPath).delete();
      } catch (_) {}
      return;
    }

    // 3. 迁移成功 — 删除旧明文数据库
    try {
      await File(oldPath).delete();
    } catch (_) {}
  }

  // ── T184 片2：每表 builder 收敛唯一入口 ────────────────────────────────
  // 老表（非 fnthink 那几张）原本在 _onCreate 和 _onUpgrade 里各写一份 CREATE TABLE，
  // schema 演进时经常漏改一处造成漂移。每张表一个独立 builder 函数，两处都调同一枚。
  // builder 里一律 `CREATE TABLE IF NOT EXISTS`（_onUpgrade 幂等要求）。

  Future<void> _createPendingNotificationsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_notifications (
        id TEXT PRIMARY KEY,
        notification_data TEXT NOT NULL,
        webhook_url TEXT NOT NULL,
        retry_count INTEGER DEFAULT 0,
        last_retry_time INTEGER DEFAULT 0,
        added_time INTEGER NOT NULL,
        status_code INTEGER,
        error_message TEXT
      )
    ''');
  }

  Future<void> _createEmailChannelsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS email_channels (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        smtp_host TEXT NOT NULL,
        smtp_port INTEGER NOT NULL DEFAULT 465,
        username TEXT NOT NULL,
        password TEXT NOT NULL DEFAULT '',
        from_email TEXT NOT NULL,
        to_email TEXT NOT NULL,
        use_ssl INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'primary',
        subject_template TEXT,
        body_template TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createWebhookChannelsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS webhook_channels (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        url TEXT NOT NULL,
        channel_type TEXT NOT NULL DEFAULT 'generic',
        enabled INTEGER NOT NULL DEFAULT 1,
        secret TEXT,
        message_format TEXT NOT NULL DEFAULT 'default',
        http_method TEXT NOT NULL DEFAULT 'POST',
        headers TEXT,
        role TEXT NOT NULL DEFAULT 'primary',
        message_template TEXT,
        extra_config TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createWebhookDeliveryLogTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS webhook_delivery_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        channel_url TEXT NOT NULL,
        channel_id TEXT NOT NULL DEFAULT '',
        notification_id TEXT,
        tag TEXT,
        status TEXT NOT NULL,
        http_code INTEGER,
        message TEXT,
        retryable INTEGER NOT NULL DEFAULT 0,
        timestamp INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_delivery_log_timestamp
      ON webhook_delivery_log(timestamp)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_delivery_log_status
      ON webhook_delivery_log(status)
    ''');
  }

  Future<void> _createAppChannelsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_channels (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL DEFAULT '',
        app_type TEXT NOT NULL,
        base_url TEXT NOT NULL DEFAULT '',
        secret TEXT,
        config TEXT,
        message_format TEXT NOT NULL DEFAULT 'default',
        enabled INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'primary',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE notifications (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        sub_text TEXT,
        package_name TEXT NOT NULL,
        app_name TEXT NOT NULL,
        post_time INTEGER NOT NULL,
        time TEXT NOT NULL,
        type TEXT NOT NULL,
        device_name TEXT,
        priority INTEGER NOT NULL DEFAULT 1,
        delivery_info TEXT,
        delivery_bucket TEXT NOT NULL DEFAULT '',
        timestamp INTEGER NOT NULL,
        created_at INTEGER NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_notifications_post_time ON notifications(post_time)
    ''');

    // v25 / T133 走 (c)：历史页那一档筛选筛的是这一列（等值，不再对 JSON 文本 LIKE）。
    // 复合索引 (delivery_bucket, post_time) 是这一改动的全部理由 —— 筛完还要按时间倒序翻页，
    // 只给 bucket 建单列索引的话，SQLite 仍要为每一档回表排序。
    await db.execute('''
      CREATE INDEX idx_notifications_bucket_post
        ON notifications(delivery_bucket, post_time)
    ''');

    await db.execute('''
      CREATE INDEX idx_notifications_type ON notifications(type)
    ''');

    await db.execute('''
      CREATE INDEX idx_notifications_package ON notifications(package_name)
    ''');

    await _createPendingNotificationsTable(db);

    await _createEmailChannelsTable(db);

    await _createWebhookChannelsTable(db);

    // v5: Webhook 送达日志表（用于送达校验失败/成功记录归档）
    await _createWebhookDeliveryLogTable(db);

    await _createAppChannelsTable(db);

    await _createEngineRules(db);
    await _createFnthinkInbox(db);
    await _createFnthinkPeers(db);
    await _createFnthinkRemoteExecutions(db);
    await _createFnthinkChannels(db);
    await _createFnthinkPairRequests(db);
  }

  /// v13 / T20：通知引擎规则表（电量族 + 温度族）。
  ///
  /// 两处建表（本方法被 `_onCreate` 与 `oldVersion < 13` 同时调用）列必须一致，
  /// 由 `test/database/engine_rules_schema_test.dart` 实测比对。
  /// `PRIMARY KEY (family, position)` 把"顺序即引擎判定优先级"写进结构：
  /// position 由列表下标生成，同族内不可能重复，而**规则 id 允许重复**
  /// （页面用毫秒时间戳生成 id，历史上就是"同 id 一起删"的列表语义，不能改成主键）。
  Future<void> _createEngineRules(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS engine_rules (
        family TEXT NOT NULL,
        position INTEGER NOT NULL,
        id TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL,
        threshold INTEGER NOT NULL,
        title TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL DEFAULT '',
        enabled INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (family, position)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_engine_rules_family
      ON engine_rules(family, position)
    ''');
    await _importLegacyEngineRules(db);
  }

  /// 一次性把 prefs 里的旧规则搬进表。
  ///
  /// 建库（含"旧明文库 → 加密库"那条路径）与 v12→v13 升级都走这里，所以**每条能建出
  /// 本表的路径都灌过一次数据** —— 只在 onUpgrade 里迁会把"从没建过加密库的老设备"
  /// 漏掉（那些设备prefs 里有规则，库里却是空表，界面看起来就像规则被删了）。
  ///
  /// 失败不抛：旧键仍在，`EngineRuleRepository.load` 还能只读回退到它们；
  /// 而这里的异常若向上抛，`_initDatabase` 会走"备份原库 + 重建空库"，
  /// 等于为了搬规则把用户历史整库清掉。
  Future<void> _importLegacyEngineRules(Database db) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final entry in const {
        EngineRuleCodec.familyBattery: 'battery_rules',
        EngineRuleCodec.familyTemperature: 'temperature_rules',
      }.entries) {
        final legacy = EngineRuleCodec.parseLegacyJson(
          prefs.getString(entry.value),
          entry.key,
        );
        if (legacy == null || legacy.isEmpty) continue;
        final now = DateTime.now().millisecondsSinceEpoch;
        for (var i = 0; i < legacy.length; i++) {
          await db.insert(
            'engine_rules',
            EngineRuleCodec.toDbRow(legacy[i], entry.key, i, now),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }
    } catch (e) {
      debugPrint('引擎规则入 DB 迁移失败（旧键仍在，读取侧可回退）: $e');
    }
  }

  /// v14 / T47：幻念推送的收件表（别人推给本机的消息）。
  ///
  /// 两处建表（`_onCreate` 与 `oldVersion < 14`）共用本方法，列必须一致 ——
  /// 由 `test/database/fnthink_inbox_test.dart` 用 PRAGMA 实测比对（engine_rules 同一条纪律）。
  ///
  /// ⚠ 这张表**故意**没有的列，每一条都是因为此刻没有数据可灌，而不是没想到：
  /// - `sender_name`（对端自报的展示名）：poll 的回信里没有这一项，要它得先协议层带上；
  /// - `dedupe_id`：服务端只存它的**摘要**（落盘闸门要求任何 `*Digest` 都是 64 位十六进制），
  ///   原值不回传给设备；"刷新覆盖"那套语义现在靠 `message_id` 主键已够（同一条来两次就是它）；
  /// - `on_island`（有没有上过岛）：生产者是 T59/T60 的上岛链路，没做之前它永远是 0。
  /// 等有出处时加列（`_addColumnIfMissing`），别建一列空着让界面去猜"没上岛"。
  Future<void> _createFnthinkInbox(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${FnthinkInboxMessage.table} (
        message_id TEXT PRIMARY KEY,
        sender TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL DEFAULT '',
        item TEXT NOT NULL DEFAULT '',
        title TEXT NOT NULL DEFAULT '',
        body TEXT NOT NULL DEFAULT '',
        received_at INTEGER NOT NULL,
        read INTEGER NOT NULL DEFAULT 0,
        ack_result TEXT NOT NULL DEFAULT '',
        acked_at INTEGER NOT NULL DEFAULT 0,
        -- T43：收件（in）与「我发过的」（out）同表不同档。老行由 DEFAULT 补成 in。
        direction TEXT NOT NULL DEFAULT 'in',
        -- T94 片4d：这一条是不是降级后走备用通道发出去的。DEFAULT 0 的方向是
        -- 「升级之后把历史里每一条都说成走了备用」—— 那是静默改写既有行的含义。
        via_backup INTEGER NOT NULL DEFAULT 0,
        -- T105 片②：服务端受理这一刻（0＝不知道：旧行与旧服务端都是这个值）
        sent_at INTEGER NOT NULL DEFAULT 0,
        -- T172：来源应用名（转发通知才有）。旧行/手动发送一律空串。
        app_name TEXT NOT NULL DEFAULT '',
        -- T189：转发通知背后那条系统通知的 sbnKey（回复源通知时对端拿它定位）。
        -- 旧行/手动发送/端点来源一律空串 —— 空串＝这一条没有可回复的源通知。
        sbn_key TEXT NOT NULL DEFAULT '',
        -- B70：这一条向用户呈现过的时刻（毫秒），0 = 从没呈现过。
        -- B55 之后「服务端重发的那条只再 ack、不再弹」，而"表里有"不等于"弹过" ——
        -- P1-1 重试队列补库的、进程在落库与显示之间被杀的，都靠这一列才不会被当成
        -- "早就弹过"而永远不弹。见 `FnthinkInboxMessage.displayedAt`。
        displayed_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    // 收件列表按时间倒序翻页；未读数是首页那张入口卡每次都要算的。
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_fnthink_messages_received
      ON ${FnthinkInboxMessage.table}(received_at DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_fnthink_messages_read
      ON ${FnthinkInboxMessage.table}(read)
    ''');
  }

  /// v15 / T42 前置：本机配对名单（我允许了谁、给到哪一档）。
  ///
  /// 授权本体在服务端的 `grantsBy` 里，这张表是**本机那一份"我记得我同意过什么"**：
  /// 没有它，T42 那页要显示的"可信发送方列表"没有数据源，而"撤掉一个授权"在界面上也无从点起。
  /// ⚠ 故意没有 `revoked_at`：吊销是服务端那一步（T31），本机这份跟着删除走，
  /// 留一个"已撤销但还在表里"的状态位会让两端各判一次"这个人还算不算数"。
  ///
  /// 两个名字列各有作者（T128）：`alias`（片1）是**这台自己给对面起的**，只有改名那一发写它；
  /// `peer_name`（片3）是**对面自报的**，只有名单写入咽喉按 poll 带来的读数写它。
  /// 两列都要存而不是合成一列：合成一列的话"对面改了名"会把本机起的名字冲掉，
  /// 而"我给它起了名"会让本机再也读不到对面说什么 —— 两个方向都是替用户做决定。
  Future<void> _createFnthinkPeers(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${FnthinkPeer.table} (
        peer_address TEXT PRIMARY KEY,
        public_key TEXT NOT NULL,
        level TEXT NOT NULL,
        granted_at INTEGER NOT NULL,
        request_id TEXT NOT NULL DEFAULT '',
        items TEXT NOT NULL DEFAULT '',
        revision INTEGER NOT NULL DEFAULT 0,
        forwards INTEGER NOT NULL DEFAULT 0,
        alias TEXT NOT NULL DEFAULT '',
        peer_name TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_fnthink_peers_granted
      ON ${FnthinkPeer.table}(granted_at DESC)
    ''');
  }

  /// v18 / 远程执行 片3b：远程执行历史（**区分收指令与发指令**，维护者 2026-10-03 定）。
  ///
  /// 两处建表（`_onCreate` 与 `oldVersion < 18`）共用本方法，列必须一致 ——
  /// 与 `_createFnthinkInbox` 同一条纪律（PRAGMA 实测比对在
  /// `test/database/fnthink_remote_executions_test.dart`）。
  ///
  /// ⚠ 这张表**故意**没有的列，每一条都有理由：
  /// - **凭据列（key / totp / secret）**：契约 `execution.forbiddenFields` 的同一份黑名单。
  ///   进这张表就等于给每个能读本机数据库的人发一把钥匙，而它们对"后来怎么了"这个问题
  ///   没有任何用处。
  /// - `body` / `title`：指令正文已经在那条消息自己的收件行里；这里再存一份就是
  ///   同一段内容两个留存点，而两者的删除策略不同。
  /// - `receipt`：两段回执是**发给对面**的消息，不是本机的状态。回执发没发出去这件事
  ///   要问对面那台（它才有那一份），本机存一份就成了两处各说各话的第二份。
  /// - `peer_name`：对端自报的名字从没流到本机（同 `FnthinkPeer` 的注释）。
  Future<void> _createFnthinkRemoteExecutions(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${FnthinkRemoteExecutionRecord.table} (
        exec_id TEXT PRIMARY KEY,
        direction TEXT NOT NULL DEFAULT 'in',
        peer_address TEXT NOT NULL DEFAULT '',
        level TEXT NOT NULL DEFAULT '',
        item TEXT NOT NULL DEFAULT '',
        argument TEXT NOT NULL DEFAULT '',
        state TEXT NOT NULL DEFAULT '',
        -- 白名单触发的那一路没有远端发送方 ⇒ peer_address 是空的，source 是唯一线索。
        source TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        result TEXT NOT NULL DEFAULT '',
        reason TEXT NOT NULL DEFAULT '',
        -- 产生这行的收件消息主键（T141①）。空 = 白名单触发那一路（不进收件表）
        -- 或 v26 之前的存量行。它只住本机、从不出门，与 exec_id 同类；
        -- 收件历史页靠它把那行指令原文换成「一条远程指令（状态/原因）」。
        message_id TEXT NOT NULL DEFAULT ''
      )
    ''');
    // 历史页按方向 + 时间倒序翻；"还没到终态的那几条"是状态栏撤销那一格要读的面。
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_fnthink_remote_exec_created
      ON ${FnthinkRemoteExecutionRecord.table}(created_at DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_fnthink_remote_exec_direction
      ON ${FnthinkRemoteExecutionRecord.table}(direction, created_at DESC)
    ''');
  }

  /// 仅供测试：在 sqflite_common_ffi 下直接跑建表 / 升级逻辑，验证迁移幂等。
  @visibleForTesting
  Future<void> createSchemaForTest(Database db) => _onCreate(db, dbVersion);

  @visibleForTesting
  Future<void> upgradeSchemaForTest(Database db, int oldV, int newV) =>
      _onUpgrade(db, oldV, newV);

  /// 仅供测试：验证迁移前快照的命名、复用与「版本已是最新则跳过」。
  /// 版本标记仍走真实的 SharedPreferences（测试用 setMockInitialValues 注入）。
  @visibleForTesting
  Future<String?> snapshotBeforeMigrationForTest(String encryptedPath) =>
      _snapshotBeforeMigrationIfNeeded(encryptedPath);

  /// 幂等加列：列已存在时直接跳过。
  ///
  /// 迁移路径曾把「当前全量 schema」的库贴上旧版本号，onUpgrade 于是对已存在的列重复
  /// ALTER 并抛 duplicate column —— 打开失败会被 _initDatabase 的 catch 备份成
  /// `.corrupt-*` 再重建空库，历史与库内通道配置就此丢失。版本号已统一为 [dbVersion]，
  /// 这层存在性判定兜住**已被错号标记的存量库**（它们每次启动都会重演该路径）。
  /// 这张表在不在**这台库**上。迁移里凡是碰某张表的语句（加列、建索引、回填）都先问这一句。
  ///
  /// 为什么值得单独一枚：三条既有升级用例（inbox / pair_requests / engine_rules 的**局部老库
  /// fixture**）只建自己那一张表，任何"顺手扫全库"的迁移语句都会在那里抛
  /// `no such table` —— 而抛出会被 `_initDatabase` 当成库损坏，走"备份 + 重建空库"，
  /// 把用户历史连库内配置一起清掉（T128 片1 那轮就是这么红的）。
  Future<bool> _tableExists(Database db, String table) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      [table],
    );
    return rows.isNotEmpty;
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    // ⚠ 这张表还不在这台库上时**直接跳过**：没有这张表就没有要补的列，
    // 而"把它建出来"是它自己那条 `oldVersion < 建表版本` 分支的事 —— 在这里顺手 CREATE
    // 会造出一张列集合按当下形状、却少了后续数据迁移的半张表（那种表最难查）。
    if (!await _tableExists(db, table)) return;
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.any((r) => r['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 1) {
      await _onCreate(db, 1);
    }
    if (oldVersion < 2) {
      await _createPendingNotificationsTable(db);
    }
    if (oldVersion < 3) {
      await _addColumnIfMissing(db, 'notifications', 'sub_text', 'TEXT');
    }
    if (oldVersion < 4) {
      await _createEmailChannelsTable(db);
      await _createWebhookChannelsTable(db);
    }
    if (oldVersion < 5) {
      // v5: Webhook 送达日志表（用于送达校验失败/成功记录归档）
      await _createWebhookDeliveryLogTable(db);
    }
    if (oldVersion < 6) {
      // v6: Webhook 推送模板系统
      // - message_format: default/text/markdown/json/xml
      // - message_template: 用户自定义模板（含 %appName% 等变量占位符，空则用预置模板）
      await _addColumnIfMissing(
        db,
        'webhook_channels',
        'message_format',
        "TEXT NOT NULL DEFAULT 'default'",
      );
      await _addColumnIfMissing(
        db,
        'webhook_channels',
        'message_template',
        'TEXT',
      );
    }
    if (oldVersion < 7) {
      // v7: 通知记录逐条送达状态（JSON：{"chan:wechat_work": {"status":"success","message":"..."}}）
      // 键在 v11 前存的是本地化显示名，见 v11 分支
      await _addColumnIfMissing(db, 'notifications', 'delivery_info', 'TEXT');
    }
    if (oldVersion < 8) {
      // v8: 通知优先级分级（0=低 / 1=中 / 2=高），旧数据默认中优先级
      await _addColumnIfMissing(
        db,
        'notifications',
        'priority',
        'INTEGER NOT NULL DEFAULT 1',
      );
    }
    if (oldVersion < 9) {
      // v9: 通道扩展配置（企业微信自建应用 corpid/agentid/touser 等，JSON 键值）
      await _addColumnIfMissing(db, 'webhook_channels', 'extra_config', 'TEXT');
    }
    if (oldVersion < 10) {
      // v10: 自建应用通道独立表（应用通道体系，与 webhook 分离）；
      // 迁移 webhook_channels 中的 wecom_app 行，并在迁移后从 webhook 表清除
      await _createAppChannelsTable(db);
      await db.execute('''
        INSERT INTO app_channels
          (id, name, app_type, base_url, secret, config, message_format, enabled, created_at, updated_at)
        SELECT id, name, 'wecom_app', url, secret, COALESCE(extra_config, '{}'),
               COALESCE(message_format, 'default'), enabled, created_at, updated_at
        FROM webhook_channels WHERE channel_type = 'wecom_app'
      ''');
      await db.execute(
        "DELETE FROM webhook_channels WHERE channel_type = 'wecom_app'",
      );
    }
    if (oldVersion < 11) {
      // v11: 送达键去本地化（不改表结构，只改写值）
      await _migrateDeliveryKeysToCanonical(db);
    }
    if (oldVersion < 12) {
      // v12: 主备通道（T11）。三张通道表各加一列，**存量一律按"主"**：
      // 老库里所有通道本来都是全量推，默认 primary 才等于不改变既有语义。
      // 非法/缺失值在 Dart 侧统一按 primary 解释（宁可多推一条，也不静默不推）。
      for (final table in const [
        'webhook_channels',
        'app_channels',
        'email_channels',
      ]) {
        await _addColumnIfMissing(
          db,
          table,
          'role',
          "TEXT NOT NULL DEFAULT 'primary'",
        );
      }
    }
    if (oldVersion < 13) {
      // v13: 通知引擎规则入 DB（T20）。建表 + 把 prefs 里的旧规则灌进来。
      await _createEngineRules(db);
    }
    if (oldVersion < 14) {
      // v14: 幻念推送收件表（T47）。只建表，不动任何既有行 —— 收件是新增的一面，
      // 与 `notifications`（本机转发出去的历史）互不改写。
      await _createFnthinkInbox(db);
    }
    if (oldVersion < 15) {
      // v15: 本机配对名单（T42 前置）。同样是"只建表、不碰既有行"。
      await _createFnthinkPeers(db);
    }
    if (oldVersion < 16) {
      // v16: 收件表加方向列（T43）。**只加列、不动任何既有行**：已有的一律是收件（in），由
      // DEFAULT 补上；`_addColumnIfMissing` 先查 PRAGMA，所以重复跑到这一档也不会二次 ALTER。
      await _addColumnIfMissing(
        db,
        FnthinkInboxMessage.table,
        'direction',
        "TEXT NOT NULL DEFAULT 'in'",
      );
    }
    if (oldVersion < 17) {
      // v17: 配对名单加逐条清单与版本号（T49）。同样**只加列、不动任何既有行**，
      // 而"不动"在这里正是要的那个行为：存量授权的清单一律空 = 一条都没逐条给过。
      // 看着像"倒退"（那些行写着 L2/L3），但按 fail-closed 判，存量那些行从这一刻起
      // 只够发 L1 —— 与升级前它们实际能做的事相比是收紧的，方向对。
      // 补上"这些行以前按档位放行"才是危险的那一半：那会让升级变成一次静默的权限扩张。
      await _addColumnIfMissing(
        db,
        FnthinkPeer.table,
        'items',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        FnthinkPeer.table,
        'revision',
        'INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 18) {
      // v18: 远程执行历史表（远程执行 片3b）。**只建表、不碰任何既有行** ——
      // 这是本机第一次有远程执行功能，历史里不可能有它的行，而"造几行占位"会让
      // 界面上显示出没发生过的执行。
      await _createFnthinkRemoteExecutions(db);
    }
    if (oldVersion < 19) {
      // v19: 幻念通道表（T94 片3）+ 名单的转发勾选列。两条并行的动作：
      // **只建表、碰既有行** —— 本机一条幻念通道都还没有，造几行占位会让界面上
      // 显示出没配过的通道；而勾选那一列的 DEFAULT 是 **0**：升级之后没有一台设备
      // 会自动开始接收本机的转发。默认 1 的方向是「升级之后就开始往别人那里发」，
      // 那是静默扩张。
      await _createFnthinkChannels(db);
      await _addColumnIfMissing(
        db,
        FnthinkPeer.table,
        'forwards',
        'INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 20) {
      // v20 / T94 片4d：收件表的「这一条走了备用通道」那一列。**只加列、碰既有行**
      // —— DEFAULT 0 意味着升级后既有那几条一律仍读成"没走备用"，而那本来就是事实
      // （那一列此前压根不存在，谁也没记过）。反过来若把既有行补成 1，等于替用户
      // 伪造一段没发生过的降级历史。
      await _addColumnIfMissing(
        db,
        FnthinkInboxMessage.table,
        'via_backup',
        'INTEGER NOT NULL DEFAULT 0',
      );
    }

    if (oldVersion < 21) {
      // v21 / T105 片②：收件表的「服务端受理这一刻」。**只加列** ——
      // DEFAULT 0 意味着升级后既有那几条一律仍读成「不知道对方什么时候发的」，
      // 而那本来就是事实；把它们补成收到时刻等于替用户伪造一段
      // 从来没记过的历史。
      await _addColumnIfMissing(
        db,
        FnthinkInboxMessage.table,
        'sent_at',
        'INTEGER NOT NULL DEFAULT 0',
      );
    }

    if (oldVersion < 22) {
      // v22 / T116：配对请求那一份账。**只建表、一个既有字都不碰** ——
      // 这是新的一面，本机过去没记过任何一条配对请求的终态；给存量补一行
      // 等于替用户造一段"我发起过 / 我拒绝过"的假历史。
      await _createFnthinkPairRequests(db);
    }

    if (oldVersion < 23) {
      // v23 / T128 片1：名单那一行的**本机别名**。只加列、DEFAULT 空串 ——
      // 存量那几台过去没有名字可读（对端报来的名字从没流到本机，见模型注释），
      // 替它们编一个"客厅那台"就是界面上多出一台并不存在的设备。
      await _addColumnIfMissing(
        db,
        FnthinkPeer.table,
        'alias',
        "TEXT NOT NULL DEFAULT ''",
      );
    }

    if (oldVersion < 24) {
      // v24 / T128 片3：名单那一行的**对面自报名**（`peer_name`）。同样只加列、DEFAULT 空串：
      // 存量那些行的名字**没有历史出处** —— 那台设备什么时候改过设备名、改名之前叫什么，
      // 服务端只留最后一次读数，本机更早的 poll 也没带过这一格。
      // ⚠ 不许在这里替它们猜一个：空串在界面上的表现就是"只剩那 18 位地址码"，
      // 而地址码恰好是唯一能被核对的东西。下一次 poll 到这一台时，写入咽喉会把读数填进来。
      await _addColumnIfMissing(
        db,
        FnthinkPeer.table,
        'peer_name',
        "TEXT NOT NULL DEFAULT ''",
      );
    }

    if (oldVersion < 30) {
      // v30 / T189：转发通知带来源 sbnKey（回复源通知用）。只加列、DEFAULT '' ——
      // 存量行本来就不知道源通知是谁，补一个非空值等于替用户编一条可回复的路。
      await _addColumnIfMissing(
        db,
        FnthinkInboxMessage.table,
        'sbn_key',
        "TEXT NOT NULL DEFAULT ''",
      );
    }

    if (oldVersion < 31) {
      // v31 / B70：这一条向用户呈现过的时刻（毫秒）。
      // 整段必须挂在「收件表真的存在」上：升级链会从**任意旧版本**起跑，
      // 而迁移矩阵/单表用例会拿只建了目标表的空库来跑同一段链路；此时收件表
      // 还不存在，`ALTER` 会静默跳过，后面那句 `UPDATE` 却会直接报
      // `no such table: fnthink_messages`，把整条升级链打断。
      if (await _tableExists(db, FnthinkInboxMessage.table)) {
        await _addColumnIfMissing(
          db,
          FnthinkInboxMessage.table,
          'displayed_at',
          'INTEGER NOT NULL DEFAULT 0',
        );
        // 存量行**按已呈现**回填：升级前一行都没有这一列，分不清「弹过」与「补库没弹」；
        // 沿用 B55 的旧行为（已知行不重弹）最安全 —— 若写 0，升级前已执行过、只是 ack
        // 丢了的远程指令会在下一次重投时**再执行一遍**。B70 真正要修的
        // 「drain 补库 / 落库后显示前被杀」只发生在升级之后：那些新行从 DEFAULT 0 起算。
        // 用 received_at 而不是字面 1：保留「什么时候算呈现过」的可读痕迹；
        // received_at 异常为 0 的行补 1，保证非 0（0 是「没呈现过」的唯一值）。
        await db.execute(
          'UPDATE ${FnthinkInboxMessage.table} '
          'SET displayed_at = CASE WHEN received_at > 0 THEN received_at ELSE 1 END '
          'WHERE displayed_at = 0',
        );
      }
    }

    if (oldVersion < 32) {
      // v32：送达日志补通道行 id（同类型多条通道时，通道状态页的「最近一次失败」
      // 才能归到真正失败的那一条，不被同族其它通道的血缘连坐）。
      // 只加列、DEFAULT '' —— 存量行不知道属于哪条通道，不猜；读侧只在同类型
      // 仅一条活跃通道时兼容回退，多条时宁可不显示也不张冠李戴。
      await _addColumnIfMissing(
        db,
        'webhook_delivery_log',
        'channel_id',
        "TEXT NOT NULL DEFAULT ''",
      );
    }

    if (oldVersion < 29) {
      // v29 / T188 片1 第②刀：通用 webhook 的自定义请求头（JSON 对象）。
      // 只加列、不写缺省 —— 存量行没有头可读（它们本来就是"不加头"发的），
      // 补一个 NULL 与补 '{}' 语义相同，但 NULL 更诚实：这一列之前根本不存在。
      await _addColumnIfMissing(db, 'webhook_channels', 'headers', 'TEXT');
    }

    if (oldVersion < 28) {
      // v28 / T188 片1：通用 webhook 的请求方法可配（GET/POST/PUT/PATCH/DELETE）。
      // 只加列、DEFAULT 'POST' —— 存量通道本来就一律 POST 发，缺省写成别的值等于替用户改了
      // 实发形状（"PUT 建档 / POST 追加"这类网关会做出另一件事）。
      await _addColumnIfMissing(
        db,
        'webhook_channels',
        'http_method',
        "TEXT NOT NULL DEFAULT 'POST'",
      );
    }

    if (oldVersion < 27) {
      // v27 / T172：收件表补「来源应用名」。只加列、DEFAULT 空串 ——
      // 存量行没有应用名可读（发送端当时根本没把这一格放进信封），
      // 替它们猜一个应用名就是把一条旧消息挂到某个应用名下。
      if (await _tableExists(db, FnthinkInboxMessage.table)) {
        await _addColumnIfMissing(
          db,
          FnthinkInboxMessage.table,
          'app_name',
          "TEXT NOT NULL DEFAULT ''",
        );
      }
    }

    if (oldVersion < 26) {
      // v26 / T141①：执行记录补一列「产生它的那条收件消息」。只加列、DEFAULT 空串 ——
      // 存量行的关联没有历史出处（判定那一刻手里有消息号，但当时没有地方存它），
      // 替它们猜一个（按时间/对端去碰）就是让显示层把 A 指令的状态画到 B 消息上。
      // 空串在界面上的表现：那行仍显示「一条远程指令」但状态那格不画 —— 与升级前逐字相同。
      if (await _tableExists(db, FnthinkRemoteExecutionRecord.table)) {
        await _addColumnIfMissing(
          db,
          FnthinkRemoteExecutionRecord.table,
          'message_id',
          "TEXT NOT NULL DEFAULT ''",
        );
      }
    }

    if (oldVersion < 25) {
      // v25 / T133 走 (c)：把"这条送达了吗"那一档判定**存成一列**，让 SQL 能等值筛。
      //
      // 为什么到这一版才动：历史页那一档过去是两层筛 —— SQL 拿 `delivery_info` 文本 LIKE 粗筛、
      // Dart 再 jsonDecode 精筛。粗筛必然宽于精筛，于是每页实际条数在跳、而"还有没有下一页"
      // 按粗筛行数回答（用户翻到的第 3 页没有定义）。引 JSON1 又不行：Android 各版本带的
      // SQLite 有没有编进 JSON1 不是本机可假设的事（见 `buildSearchSql` 旧注释那句"不引 JSON1 依赖"）。
      //
      // 只加列 + 回填，**不改任何一行的 delivery_info**：这一列是派生值，读侧随时能重算，
      // 回填失败最多是那一行两个档都筛不到（与旧行为一致），不会把历史读坏。
      await _addColumnIfMissing(
        db,
        'notifications',
        'delivery_bucket',
        "TEXT NOT NULL DEFAULT ''",
      );
      // ⚠ 索引与回填都要先问"这张表在这台库上吗"：三条既有升级用例用的是**局部老库 fixture**
      //   （只建自己那一张表），在这里裸跑 CREATE INDEX 会抛 no such table ——
      //   而抛出等于让 _initDatabase 把整库当损坏库重建，历史就此清空（v25 的第一版就红了这三条）。
      if (await _tableExists(db, 'notifications')) {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_notifications_bucket_post '
          'ON notifications(delivery_bucket, post_time)',
        );
        await backfillDeliveryBucket(db);
      }
    }
  }

  /// 把 `notifications` 里每一行的 `delivery_info` 现算成桶值写回 `delivery_bucket`。
  ///
  /// ⚠ 这一位是**迁移与读侧修复**唯一的回填口，而它算桶调的就是 [deliveryBucketOf] ——
  /// 不在这里重抄状态词表，否则"运行写入时算的那一份"与"迁移回填的那一份"就是两个作者
  /// （片1 那轮漂开的正是这种形状）。
  ///
  /// 三条纪律，都不是保险丝：
  ///  - **异常不外抛**：`onUpgrade` 抛错会走 `_initDatabase` 的"备份原库 + 重建空库"分支，
  ///    等于把用户历史连库内配置一起清掉（v11 那轮踩过，见 `_migrateDeliveryKeysToCanonical`）。
  ///  - **不在这里再开 transaction()**：onUpgrade 已跑在 sqflite 的事务里，嵌套 BEGIN 在 SQLite 层是错。
  ///    所以走 `db.batch()`（sqflite 的 batch 自己包一层事务，且这里不是嵌套 BEGIN）。
  ///  - **单行坏 JSON 只跳过本行**：那一行留在 `''`（没人算过），两个档都筛不到 —— 与它今天
  ///    在精筛里的表现逐字相同，不是新缺陷。
  Future<void> backfillDeliveryBucket(Database db) async {
    try {
      final rows = await db.query(
        'notifications',
        columns: ['id', 'delivery_info'],
      );
      var batch = db.batch();
      var pending = 0;
      for (final row in rows) {
        final id = row['id'];
        if (id is! String || id.isEmpty) continue;
        final raw = row['delivery_info'];
        Map<String, dynamic> status = const {};
        if (raw is String && raw.isNotEmpty) {
          dynamic decoded;
          try {
            decoded = jsonDecode(raw);
          } catch (_) {
            // 坏 JSON：这一行保持"没人算过"以外唯一的命运 —— 跳过，不拖整批
            continue;
          }
          if (decoded is Map) {
            status = Map<String, dynamic>.from(decoded);
          }
        }
        batch.update(
          'notifications',
          {'delivery_bucket': deliveryBucketOf(status)},
          where: 'id = ?',
          whereArgs: [id],
        );
        if (++pending >= 500) {
          await batch.commit(noResult: true);
          batch = db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit(noResult: true);
    } catch (e) {
      debugPrint('送达桶值回填失败（那一行最多筛不到，不改任何原文）: $e');
    }
  }

  /// v19 / T94 片3：**幻念通道**（这一台作为发送方的那些转发目标）。
  ///
  /// 维护者 2026-10-05 定：幻念推送是第四个转发族，可建多条；每条的目标要么是
  /// **一台勾选过的设备**（名单里 `forwards=1` 的那一行），要么是**一个 webhook 地址**。
  ///
  /// 两条要写在这里的理由：
  /// - **为什么不是 webhook_channels 里加两列**：目标种类不同（一个是 18 位地址码，
  ///   一个是 https 地址），而"这一列装不下时会怎样"在同一个表里没有答案 —— 分表才诚实。
  /// - **为什么没有 secret / token 列**：幻念那一份走的是配对设备的私钥（不在本机这张表里），
  ///   webhook 目标的口令属于 webhook 族自己的表 —— 在这里加一列等于给凭证多一个去处。
  ///
  /// 两处建表（`_onCreate` 与 `oldVersion < 19`）共用本方法，列必须一致 ——
  /// 与 `fnthink_peers`、远程执行表同一条纪律（PRAGMA 实测比对在测试里）。
  Future<void> _createFnthinkChannels(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${FnthinkChannel.table} (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        target_kind TEXT NOT NULL DEFAULT 'device',
        target TEXT NOT NULL DEFAULT '',
        enabled INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'primary',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  /// v22 / T116：本机关于**配对请求**的那一份账（「已发起 / 待处理 / 配对历史」三面共用的出处）。
  ///
  /// 为什么到 v22 才建这张表：T110 那两片把两份名单都留在协调者的内存账里，于是"我发出去的那条
  /// 后来怎么样了"只在那台设备这一次进程里存在。服务端对**已终态**那条的保留期就是它自己的 TTL
  /// （契约 `pairRequest.ttlSecondsFrom` 引用口令那一个 TTL），下一次建新请求时被剪掉 ——
  /// 而维护者 2026-10-09 要的是「同意／拒绝之后转到双方的配对历史，显示已同意、已拒绝」，
  /// 那句话的留存期不可能只有 5 分钟。
  ///
  /// ⚠ 两处建表（`_onCreate` 与 `oldVersion < 22`）共用本方法，列必须一致 ——
  /// 与 `fnthink_peers`、远程执行表同一条纪律（PRAGMA 实测比对在
  /// `test/database/fnthink_pair_requests_test.dart`）。
  /// ⚠ **没有口令列、也没有摘要列**（契约 `pairRequest.neverStored` 同一份名单）：这张表是本机
  /// 留存最久的一份记录，而口令是可能被抄过、印在二维码里、拍过照的东西；界面上那一行要的
  /// 只是「谁 · 哪一档 · 什么结论 · 什么时候」，口令一个字都不贡献。
  Future<void> _createFnthinkPairRequests(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${FnthinkPairRequestRecord.table} (
        request_id TEXT PRIMARY KEY,
        direction TEXT NOT NULL DEFAULT 'in',
        peer_address TEXT NOT NULL DEFAULT '',
        level TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL DEFAULT 0,
        changed_at INTEGER NOT NULL DEFAULT 0,
        expires_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    // 三面各按方向读、都要"最近的在前"；少了这个索引就是每次进页面全表扫。
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_fnthink_pair_req_dir
      ON ${FnthinkPairRequestRecord.table}(direction, created_at DESC)
    ''');
  }

  /// 把逐条送达状态与送达日志里的「通道标识」改写为稳定键 `chan:<slug>`。
  ///
  /// v11 之前存的是**显示名**（`webhook:企业微信` / `邮件`，英文环境是
  /// `webhook:WeCom` / `Email`），于是切换语言或改一次文案就会让同一通道的
  /// 键分裂（表现为某些通道永远「发送中」、送达健康统计按语言拆成两行）。
  /// 幂等：已归一的键写回同值，重复执行结果不变。
  Future<void> _migrateDeliveryKeysToCanonical(Database db) async {
    // 迁移异常**不向上抛**：onUpgrade 抛错会让 _initDatabase 走「备份原库 +
    // 重建空库」分支，等于把用户历史连库里已配置的通道一起清掉。
    // 读取侧（NotificationRecord.fromMap → normalizeDeliveryKeys）本就兼容旧键，
    // 所以此处失败最多是旧键留在库里、记录下次写回时自愈，不会显示错状态。
    try {
      // 不在这里再开 transaction()：onUpgrade 本身已跑在 sqflite 打开库的事务里，
      // 嵌套 BEGIN 在 SQLite 层是错误，逐条 db.update 已被外层事务批量吞掉。
      final rows = await db.query(
        'notifications',
        columns: ['id', 'delivery_info'],
        where: 'delivery_info IS NOT NULL AND delivery_info != \'\'',
      );
      for (final row in rows) {
        final raw = row['delivery_info'];
        if (raw is! String || raw.isEmpty) continue;
        dynamic decoded;
        try {
          decoded = jsonDecode(raw);
        } catch (_) {
          // 单行坏 JSON 只跳过本行：整批抛出会让下面的 catch 吞掉全部迁移
          continue;
        }
        if (decoded is! Map) continue;
        final normalized = normalizeDeliveryKeys(
          Map<String, dynamic>.from(decoded),
        );
        final encoded = jsonEncode(normalized);
        if (encoded == raw) continue;
        await db.update(
          'notifications',
          {'delivery_info': encoded},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }

      // 送达日志的 tag 同理：GROUP BY tag 的送达健康统计、按 (tag,status,code,msg)
      // 折叠的展示层去重，都要求同一通道只有一个拼写。
      final tags = await db.rawQuery(
        'SELECT DISTINCT tag FROM webhook_delivery_log '
        'WHERE tag IS NOT NULL AND tag NOT LIKE ?',
        ['$kDeliveryKeyPrefix%'],
      );
      for (final row in tags) {
        final old = row['tag'];
        if (old is! String || old.isEmpty) continue;
        await db.update(
          'webhook_delivery_log',
          {'tag': channelDeliveryKey(old)},
          where: 'tag = ?',
          whereArgs: [old],
        );
      }
    } catch (e) {
      debugPrint('送达键归一迁移失败（读取侧兼容旧键，不影响数据）: $e');
    }
  }

  Future<void> migrateFromSharedPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final recordsJson = prefs.getString('notification_records');
    if (recordsJson == null || recordsJson == '[]') return;

    try {
      final List<dynamic> records = json.decode(recordsJson);
      if (records.isEmpty) return;

      final db = await database;
      await db.transaction((txn) async {
        for (final record in records) {
          if (record is Map<String, dynamic>) {
            try {
              await txn.insert('notifications', {
                'id': record['id'] ?? '',
                'title': record['title'] ?? '',
                'content': record['content'] ?? '',
                'sub_text': record['subText'] ?? '',
                'package_name':
                    record['packageName'] ?? record['package_name'] ?? '',
                'app_name': record['appName'] ?? record['app_name'] ?? '',
                'post_time': record['postTime'] ?? record['post_time'] ?? 0,
                'time': record['time'] ?? '',
                'type': record['type'] ?? 'other',
                'device_name':
                    record['deviceName'] ?? record['device_name'] ?? '',
                'priority': record['priority'] ?? 1,
                // 这一族的 prefs 时代没有送达状态可言（那一格那时还不存在），
                // 桶值如实写"两个档都不落"，而不是留 `''`（`''` 的含义是"没人算过"）。
                'delivery_bucket': deliveryBucketNone,
                'timestamp': record['timestamp'] ?? 0,
                'created_at': DateTime.now().millisecondsSinceEpoch,
              }, conflictAlgorithm: ConflictAlgorithm.ignore);
            } catch (_) {}
          }
        }
      });

      await prefs.remove('notification_records');
    } catch (_) {}
  }

  Future<void> insertNotification(Map<String, dynamic> record) async {
    final db = await database;
    // 送达状态在这一族只有一份读法：先取成 Map，再让**同一份**既写 JSON 文本又算桶值。
    // ⚠ 不许把 `delivery_bucket` 这一行删成"只写 delivery_info"：历史页那一档筛的是桶列，
    //   漏写的行会停在 `''`（没人算过），两档都筛不到 —— 看起来像"这条被筛掉了"，
    //   而真相是写入咽喉漏了一列。钉这一条的是 `delivery_bucket_in_sql_test.dart` ②。
    final delivery = record['deliveryStatus'] is Map
        ? Map<String, dynamic>.from(record['deliveryStatus'] as Map)
        : const <String, dynamic>{};
    final dbMap = <String, dynamic>{
      'id': record['id'] ?? '',
      'title': record['title'] ?? '',
      'content': record['content'] ?? '',
      'sub_text': record['subText'] ?? record['sub_text'] ?? '',
      'package_name': record['packageName'] ?? record['package_name'] ?? '',
      'app_name': record['appName'] ?? record['app_name'] ?? '',
      'post_time': record['postTime'] ?? record['post_time'] ?? 0,
      'time': record['time'] ?? '',
      'type': record['type'] ?? 'other',
      'device_name': record['deviceName'] ?? record['device_name'] ?? '',
      'priority': record['priority'] ?? 1,
      'delivery_info': delivery.isEmpty ? null : jsonEncode(delivery),
      'delivery_bucket': deliveryBucketOf(delivery),
      'timestamp': record['timestamp'] ?? 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    };
    await _write(
      () => db.insert(
        'notifications',
        dbMap,
        conflictAlgorithm: ConflictAlgorithm.replace,
      ),
    );
  }

  Future<List<Map<String, dynamic>>> getNotifications({
    int limit = 100,
    String? type,
    String? packageName,
  }) async {
    final db = await database;
    var sql = 'SELECT * FROM notifications ORDER BY post_time DESC LIMIT ?';
    final args = <dynamic>[limit];

    if (type != null) {
      sql = 'SELECT * FROM notifications WHERE type = ? ORDER BY post_time DESC LIMIT ?';
      args.insert(0, type);
    } else if (packageName != null) {
      sql = 'SELECT * FROM notifications WHERE package_name = ? ORDER BY post_time DESC LIMIT ?';
      args.insert(0, packageName);
    }

    return await db.rawQuery(sql, args);
  }

  /// 全量通知记录（导出用），按 post_time 倒序，不受分页上限约束
  Future<List<Map<String, dynamic>>> getAllNotifications() async {
    final db = await database;
    return await db.rawQuery(
      'SELECT * FROM notifications ORDER BY post_time DESC',
    );
  }

  /// 全量幻念消息（导出用），按 received_at 倒序，不受分页上限约束。
  /// [direction] 决定查收件档（`kFnthinkDirectionIn`）还是发件档（`kFnthinkDirectionOut`），
  /// 两者都走同一张表，但导出时不能混——用户导出"我收过的"时不该看到"我发过的"。
  Future<List<Map<String, dynamic>>> getAllFnthinkInboxByDirection(
    String direction,
  ) async {
    final db = await database;
    return await db.query(
      FnthinkInboxMessage.table,
      where: 'direction = ?',
      whereArgs: [direction],
      orderBy: 'received_at DESC',
    );
  }

  /// LIKE 通配符转义（配合 ESCAPE '\'，避免用户输入 % _ 引起意外匹配）
  static String escapeLike(String v) => v
      .trim()
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');

  /// 构建推送历史搜索的 WHERE 子句（纯函数，单测锁定行为）。
  ///
  /// T133 走 (c) 之后只有**一层**：keyword / 时间范围 / 应用名 / 包名走 SQL 文本条件，
  /// 送达状态走 `delivery_bucket` 等值（那一列是 `deliveryBucketOf` 在写入与回填时算好的派生值）。
  /// 以前这里是"SQL LIKE 粗筛 + Dart jsonDecode 精筛"两层，粗筛必然宽于精筛 ⇒ 分页条数与
  /// "还有没有下一页"都在说谎。现在给档名就等值筛，不再需要调用方补第二刀。
  static (String where, List<dynamic> args) buildSearchSql({
    String? keyword,
    int? startTime,
    int? endTime,
    String? appName,
    String? packageName,
    String? deliveryFilter,
  }) {
    final conds = <String>[];
    final args = <dynamic>[];
    if (keyword != null && keyword.trim().isNotEmpty) {
      final like = '%${escapeLike(keyword)}%';
      conds.add(
        "(title LIKE ? ESCAPE '\\' OR content LIKE ? ESCAPE '\\' "
        "OR app_name LIKE ? ESCAPE '\\' OR package_name LIKE ? ESCAPE '\\')",
      );
      args.addAll([like, like, like, like]);
    }
    if (startTime != null) {
      conds.add('post_time >= ?');
      args.add(startTime);
    }
    if (endTime != null) {
      conds.add('post_time < ?');
      args.add(endTime);
    }
    if (appName != null && appName.trim().isNotEmpty) {
      conds.add("app_name LIKE ? ESCAPE '\\'");
      args.add('%${escapeLike(appName)}%');
    }
    if (packageName != null && packageName.trim().isNotEmpty) {
      conds.add("package_name LIKE ? ESCAPE '\\'");
      args.add('%${escapeLike(packageName)}%');
    }
    if (deliveryFilter != null && deliveryFilter != deliveryFilterAll) {
      // T133 走 (c)：这一档筛的是**存好的桶值**，不再对 `delivery_info` 文本 LIKE。
      // 旧形状（两层筛）的代价不是慢，而是**页数与"有没有下一页"都对不上**：粗筛宽、精筛窄，
      // 一页取回 200 行精筛后剩 6 行，而 hasMore 按那 200 行算 ⇒ 用户翻到的"第 3 页"没有定义。
      //
      // 档名直接当桶值用：`deliveryBucketDelivered`/`deliveryBucketNotDelivered` 在
      // `delivery_status.dart` 里就**等于**那两颗档名常量 ⇒ 这两个词不可能各自漂开一次。
      // ⚠ 认不出的档名（例如界面还留着旧 id `'failed'`）保持 **fail-closed**：
      //   等值筛一个不在值域里的串 ⇒ 一行都不匹配。这与旧那句精筛对陌生档名返回 false 逐字同形，
      //   宁可看不见，也不要"看起来筛过了其实没筛"。
      conds.add('delivery_bucket = ?');
      args.add(deliveryFilter);
    }
    final where = conds.isEmpty ? '' : 'WHERE ${conds.join(' AND ')}';
    return (where, args);
  }

  /// 全量历史搜索（P1）：按关键字/时间范围/应用名/包名/送达状态筛选，
  /// post_time DESC 排序，LIMIT/OFFSET 分页。post_time 已有索引。
  Future<List<Map<String, dynamic>>> searchNotifications({
    String? keyword,
    int? startTime,
    int? endTime,
    String? appName,
    String? packageName,
    String? deliveryFilter,
    int limit = 200,
    int offset = 0,
  }) async {
    final (where, args) = buildSearchSql(
      keyword: keyword,
      startTime: startTime,
      endTime: endTime,
      appName: appName,
      packageName: packageName,
      deliveryFilter: deliveryFilter,
    );
    final db = await database;
    return await db.rawQuery(
      'SELECT * FROM notifications $where '
      'ORDER BY post_time DESC LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
  }

  /// 写入一条 Webhook 送达日志（webhook_delivery_log，DB v5 落地）。
  /// 写入时顺带清理 30 天前的旧记录，防止表无限膨胀。
  Future<void> insertDeliveryLog({
    required String channelUrl,
    required String notificationId,
    required String tag,
    required String status,
    int? httpCode,
    String? message,
    int retryable = 0,
    String channelId = '',
  }) async {
    final db = await database;
    await db.insert('webhook_delivery_log', {
      'channel_url': channelUrl,
      'channel_id': channelId,
      'notification_id': notificationId,
      'tag': tag,
      'status': status,
      'http_code': httpCode,
      'message': message,
      'retryable': retryable,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    final cutoff = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    await db.delete(
      'webhook_delivery_log',
      where: 'timestamp < ?',
      whereArgs: [cutoff],
    );
  }

  /// 查询送达日志（调试/对账用），按时间倒序，limit 默认 200
  Future<List<Map<String, dynamic>>> getDeliveryLogs({int limit = 200}) async {
    final db = await database;
    return await db.rawQuery(
      'SELECT * FROM webhook_delivery_log ORDER BY timestamp DESC LIMIT ?',
      [limit],
    );
  }

  /// T246：近 [window] 的推送失败计数与最近一次失败时间（送达日志，status='failed'）。
  ///
  /// 口径是**全部真失败**——BIZ_FAIL 与网络类在日志里同为 `failed`（原始枚举名不落库），
  /// 所以返回值只说「推送失败」；排查卡的文案不得冒充"网络类"区分。
  /// 排除 `chan:blocked` 拦截伪通道的旧 failed 行（黑名单/应用过滤/仅记录从没尝试发送，
  /// 不算通道失败；新写入也不再落日志）。
  /// 返回 (计数, 最近一次失败时间)；无失败返回 (0, null)。
  Future<(int, DateTime?)> recentDeliveryFailureStats({
    Duration window = const Duration(hours: 24),
  }) async {
    final db = await database;
    final cutoff = DateTime.now().subtract(window).millisecondsSinceEpoch;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c, MAX(timestamp) AS latest '
      'FROM webhook_delivery_log '
      'WHERE status = ? AND tag != ? AND timestamp >= ?',
      ['failed', deliveryKeyBlocked, cutoff],
    );
    final row = rows.isEmpty ? null : rows.first;
    final c = row?['c'];
    final count = c is int ? c : int.tryParse('$c') ?? 0;
    final latestMs = row?['latest'] as int?;
    return (
      count,
      latestMs == null ? null : DateTime.fromMillisecondsSinceEpoch(latestMs),
    );
  }

  // ── 自建应用通道（app_channels，DB v10）──

  /// 「这台已监听的短信留存」那一路（T124 ①）：只读 `type='sms'` 那些行，按时间倒序。
  ///
  /// SQL 的形状（`type = ? AND content LIKE ? ESCAPE '\'`）由 `fnthink_sms_retention.dart`
  /// 说一次，这里只把它发给真库 —— 关键词**一律走绑定**，那一格装的是别人发来的原文。
  /// 取三件就够：发件人那一格（`title`）、正文、时间；`_id`/会话线程都不带 ——
  /// 回给对面的每一条都是一次对外披露面，多一列就多一处。
  @override
  Future<List<Map<String, Object?>>> searchSmsRetention(
    String keyword, {
    int limit = kFnthinkSmsSearchTotalLimit,
  }) async {
    final db = await database;
    final query = smsRetentionQueryFor(keyword);
    return db.query(
      'notifications',
      columns: const ['title', 'content', 'post_time'],
      where: query.where,
      whereArgs: query.args,
      orderBy: 'post_time DESC',
      limit: limit,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getAppChannels() async {
    final db = await database;
    return await db.query('app_channels', orderBy: 'updated_at DESC');
  }

  @override
  Future<void> saveAppChannels(List<Map<String, dynamic>> channels) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete('app_channels');
      var i = 0;
      for (final c in channels) {
        final rawId = c['id'] as String?;
        final row = <String, dynamic>{
          'id': (rawId != null && rawId.isNotEmpty)
              ? rawId
              : 'app_${now}_${i++}',
          'name': c['name'] ?? '',
          'app_type':
              c['appType']?.toString() ??
              c['app_type']?.toString() ??
              'wecom_app',
          'base_url':
              c['baseUrl']?.toString() ?? c['base_url']?.toString() ?? '',
          'secret': c['secret'],
          // config 为 Map → JSON 字符串落库
          'config': c['config'] is Map
              ? jsonEncode(c['config'])
              : (c['config'] ?? '{}'),
          'message_format': c['message_format']?.toString() ?? 'default',
          'enabled': (c['enabled'] == true || c['enabled'] == 1) ? 1 : 0,
          // T11 主备角色：调用方（ChannelConfigCodec）已归一化，这里只兜缺省。
          // 缺省 **primary** = 老库/老备份的既有语义（本来就全量推给每条通道）。
          'role': c['role']?.toString() ?? 'primary',
          'created_at': c['created_at'] ?? now,
          'updated_at': now,
        };
        await txn.insert('app_channels', row);
      }
    });
  }

  /// 通知引擎规则（T20）：按族读，顺序 = 引擎的判定优先级 = position。
  ///
  /// ⚠ 只读**本族**：电量页与温度页各持一族，两族规则类型不同（`level_below` 与
  /// `battery_temp_above`），混读会让一条电量规则被当成温度规则去判。
  @override
  Future<List<Map<String, dynamic>>> getEngineRules(String family) async {
    final db = await database;
    final rows = await db.query(
      'engine_rules',
      where: 'family = ?',
      whereArgs: [family],
      orderBy: 'position ASC',
    );
    return rows.map(EngineRuleCodec.fromDbRow).toList();
  }

  /// 整族替换（与三张通道表同规则：删该族 + 按下标逐行写）。
  /// 事务内完成 ⇒ 中途出错回滚成旧内容，不会留下"删了没写回"的空族。
  @override
  Future<void> saveEngineRules(
    String family,
    List<Map<String, dynamic>> rules,
  ) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete(
        'engine_rules',
        where: 'family = ?',
        whereArgs: [family],
      );
      for (var i = 0; i < rules.length; i++) {
        await txn.insert(
          'engine_rules',
          EngineRuleCodec.toDbRow(rules[i], family, i, now),
        );
      }
    });
  }

  // ── 幻念推送收件（T47，表 `fnthink_messages`）──────────────────────────────
  //
  // 这一族方法的返回值**不是**装饰：`insert` 回"是不是新的一条"、`markRead`/`recordAck`
  // 回"有没有命中"、`prune` 回"删了几条"。理由是投递语义 —— 服务端 at-least-once
  // （收到 ack 之前不删正文），所以同一条会来第二次；而"收件计入推送统计 + 首页未读卡"
  // 都要能区分**新到**与**重发**。把这些计数咽掉，表现就是未读数把同一条数两遍、
  // 或者裁掉的上限没人知道（#94 那条纪律）。

  /// 收件入库。**幂等且不覆盖**：同一 `message_id` 再来 ⇒ 返回 false，原行一个字节都不动。
  ///
  /// 为什么不是 replace：重发是常态，replace 会把用户已经「已读 / 已处理」的那一行洗回
  /// 未读（表现是看过的消息又跳红点），还会把 `ack_result` 抹空 —— 设备对自己报过什么
  /// 失去记忆，于是同一条结果报第二遍，服务端的回执计数跟着翻倍。
  Future<bool> insertFnthinkInbox(FnthinkInboxMessage message) async {
    final db = await database;
    return _write(
      () => db.transaction((txn) async {
        await txn.insert(
          FnthinkInboxMessage.table,
          message.toDbRow(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        // "被忽略"时 insert 的返回值在不同后端不可信（0 或上一次的 rowid），
        // 所以问 changes() —— 它数的是本连接上刚跑完那条语句真改了几行。
        final changed = Sqflite.firstIntValue(
          await txn.rawQuery('SELECT changes()'),
        );
        return (changed ?? 0) > 0;
      }),
    );
  }

  /// 收件列表，新到的在前。
  ///
  /// ⚠ 排序带 `message_id` 当 tie-breaker：同一毫秒到的两条若没有次序保证，
  /// 翻页会出现"第一页末尾那条在第二页再来一遍"。
  Future<List<FnthinkInboxMessage>> loadFnthinkInbox({
    int limit = 50,
    int offset = 0,
    bool unreadOnly = false,
    String direction = kFnthinkDirectionIn,
  }) async {
    final db = await database;
    final rows = await db.query(
      FnthinkInboxMessage.table,
      // 方向**永远是 WHERE 的第一项**（不是可选筛）：这一列区分的是"两条不同的账"，
      // 少了它，收件档会把"我发过的"也列出来 —— 而用户会以为自己收到过。
      where: unreadOnly ? 'read = 0 AND direction = ?' : 'direction = ?',
      whereArgs: [direction],
      orderBy: 'received_at DESC, message_id ASC',
      limit: limit,
      offset: offset,
    );
    return rows.map(FnthinkInboxMessage.fromDbRow).toList();
  }

  /// 未读数（首页「幻念收件」入口卡每次都要算的那个数）。
  Future<int> countFnthinkInboxUnread() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM ${FnthinkInboxMessage.table} '
            "WHERE read = 0 AND direction = '$kFnthinkDirectionIn'",
          ),
        ) ??
        0;
  }

  /// 标已读。返回**有没有命中**那一行 —— false 表示这个 id 不在收件表里。
  /// 调用方是"点开一条 ⇒ 未读数减一"，不告诉它没命中就会把未读数减成负的。
  Future<bool> markFnthinkInboxRead(String messageId) async {
    final db = await database;
    final affected = await db.update(
      FnthinkInboxMessage.table,
      {'read': 1},
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
    return affected > 0;
  }

  /// 批量标已读的两个唯一作者（T208）。**都回受影响行数**，页面据此如实报"标了几条"：
  /// 调用方拿列表长度当成功数，被保留策略裁掉的那几条就会变成"显示已读、其实没这行"。
  ///
  /// `read = 0` 写进 WHERE 是判据的一半：已经读过的行**不算受影响**（否则"选了 5 条、
  /// 其实 2 条本来就已读"会报成 5），且方向条件与 [countFnthinkInboxUnread] 逐字同源
  /// （发出的一条没有"未读"这回事，批量也不许把它翻成已读）。
  Future<int> markFnthinkInboxReadAll() async {
    final db = await database;
    return db.update(FnthinkInboxMessage.table, {
      'read': 1,
    }, where: "read = 0 AND direction = '$kFnthinkDirectionIn'");
  }

  /// 多选那一路：id 全进 `IN (…)`（**一次 update**，不在这里循环调单条 ——
  /// 循环版一条失败就是半截，且"哪些算一条"会长出第二份判据）。
  Future<int> markFnthinkInboxReadMany(List<String> messageIds) async {
    if (messageIds.isEmpty) return 0;
    final db = await database;
    final marks = List.filled(messageIds.length, '?').join(',');
    return db.update(
      FnthinkInboxMessage.table,
      {'read': 1},
      where:
          "read = 0 AND direction = '$kFnthinkDirectionIn' "
          'AND message_id IN ($marks)',
      whereArgs: messageIds,
    );
  }

  /// 记下本机对这一条报过的结果（T45 状态视图与"我报过没有"都读它）。
  Future<bool> recordFnthinkInboxAck({
    required String messageId,
    required String result,
    required int at,
  }) async {
    final db = await database;
    final affected = await db.update(
      FnthinkInboxMessage.table,
      {'ack_result': result, 'acked_at': at},
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
    return affected > 0;
  }

  /// 记下「这一条已经向用户呈现过」（B70）。
  ///
  /// 写的是**呈现**，不是 ack：通知栏弹出成功、或作为远程指令被处理，都在这里落一笔。
  /// B55 之后服务端重发的那条只再 ack、不再弹，而「表里有」并不等于「弹过」——
  /// 没有这一笔，P1-1 重试队列补库的那条与「落库后、显示前被杀」的那条会被当成
  /// 早就弹过，只 ack 成 `delivered`，用户一辈子收不到那条通知。
  ///
  /// 返回"有没有命中这一行"：行已被保留策略裁掉时是 false（调用方只记日志）。
  Future<bool> markFnthinkInboxDisplayed({
    required String messageId,
    required int at,
  }) async {
    final db = await database;
    final affected = await db.update(
      FnthinkInboxMessage.table,
      {'displayed_at': at},
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
    return affected > 0;
  }

  /// 读「这一条呈现过没有」：返回毫秒时刻，0 = 没呈现过，行不存在也回 0（调用方
  /// 只有在 `insert` 回 false 之后才会问它，行不存在说明那条路本身没成立）。
  Future<int> fnthinkInboxDisplayedAt(String messageId) async {
    final db = await database;
    final rows = await db.query(
      FnthinkInboxMessage.table,
      columns: const ['displayed_at'],
      where: 'message_id = ?',
      whereArgs: [messageId],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return (rows.first['displayed_at'] as num?)?.toInt() ?? 0;
  }

  /// 发出档里还有没有「交出去了、但对面还没回执」的行（P2-7）。
  ///
  /// 这是发件回执看守的**第二个判据**：手动发送 / 远程回传 / 远程回执都没有
  /// `notifications` 那一行，看守此前只看通知历史时会判「本机没有在等的」⇒
  /// 从不发 `/receipts` ⇒ 那一条永远停在「排队中」，而对面其实早已收下。
  ///
  /// [sentAfterMs] 是下限：超过契约 `retention.maxRetentionDays` 的消息在服务端
  /// 已经过期，永远不会再有回执 —— 让看守为这种死行一直跑，等于把"在等"说成永恒。
  Future<bool> hasFnthinkOutboxAwaitingAck({required int sentAfterMs}) async {
    final db = await database;
    final rows = await db.query(
      FnthinkInboxMessage.table,
      columns: ['message_id'],
      where: 'direction = ? AND acked_at = 0 AND received_at >= ?',
      whereArgs: [kFnthinkDirectionOut, sentAfterMs],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 保留与清理：先删掉早于 [olderThanDays] 天的，再把剩下的裁到 [maxRows] 条（删最旧）。
  ///
  /// 返回删掉的条数（`byAge` / `byCap` 分开）：**裁上限不是"删几行"，是一次要让人看见的事件**
  /// —— #94 那次 HistoryCache 静默丢最旧，界面上什么都没发生，用户以为历史都在。
  /// 两个数都必填且必须为正：`0` 在这里的字面意思是"一条都别留"，而它长得太像"没配"。
  Future<({int byAge, int byCap})> pruneFnthinkInbox({
    required int olderThanDays,
    required int maxRows,
    int? now,
  }) async {
    if (olderThanDays <= 0 || maxRows <= 0) {
      throw ArgumentError(
        'pruneFnthinkInbox 不接受非正数（olderThanDays=$olderThanDays, maxRows=$maxRows）：'
        '按 0 执行等于清空收件表，而那绝不是一个"没配"的默认值',
      );
    }
    final cutoff =
        (now ?? DateTime.now().millisecondsSinceEpoch) -
        olderThanDays * 86400000;
    final db = await database;
    return await db.transaction((txn) async {
      final byAge = await txn.delete(
        FnthinkInboxMessage.table,
        where: 'received_at < ?',
        whereArgs: [cutoff],
      );
      // `LIMIT -1 OFFSET n` = 跳过最新的那 n 条、其余都要：SQLite 里没有"删掉超出上限的部分"
      // 这种语句，只能先把这批 id 圈出来。先数再删是因为删完就数不着了。
      final doomed =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM ('
              ' SELECT message_id FROM ${FnthinkInboxMessage.table}'
              ' ORDER BY received_at DESC, message_id ASC LIMIT -1 OFFSET ?)',
              [maxRows],
            ),
          ) ??
          0;
      if (doomed > 0) {
        await txn.rawDelete(
          'DELETE FROM ${FnthinkInboxMessage.table} WHERE message_id IN ('
          ' SELECT message_id FROM ${FnthinkInboxMessage.table}'
          ' ORDER BY received_at DESC, message_id ASC LIMIT -1 OFFSET ?)',
          [maxRows],
        );
      }
      return (byAge: byAge, byCap: doomed);
    });
  }

  /// 删除单条幻念消息（收件或发出都走这一条，message_id 是主键）。
  /// 返回是否命中了那一行 —— false 表示这条已被 prune 或从未存在。
  Future<bool> deleteFnthinkInbox(String messageId) async {
    final db = await database;
    final affected = await db.delete(
      FnthinkInboxMessage.table,
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
    return affected > 0;
  }

  /// 批量删除幻念消息：id 全进 `IN (…)`（一次 DELETE，不在这里循环调单条）。
  /// 返回实际删除的行数（被 prune 裁掉的那些不会计入）。
  Future<int> deleteFnthinkInboxMany(List<String> messageIds) async {
    if (messageIds.isEmpty) return 0;
    final db = await database;
    final marks = List.filled(messageIds.length, '?').join(',');
    return db.delete(
      FnthinkInboxMessage.table,
      where: 'message_id IN ($marks)',
      whereArgs: messageIds,
    );
  }

  // ── 本机配对名单（T42 前置，表 `fnthink_peers`）────────────────────────────

  /// 写一条授权。⚠ 同码**不同公钥** ⇒ 一行都不改、只回 `keySwapped`：
  /// 静默覆盖的语义是"我把信任给了另一把钥匙"，而那正是契约在自登记那一步拦的事
  /// （`clientEvents.register`：同一地址码带另一把公钥来登记必须抛，不覆盖）。
  /// 本机这份如果悄悄跟着换，就等于设备侧替用户点了"同意换钥"。
  ///
  /// ⚠ **空公钥 = 本机没有这一读数**，不是"另一把钥匙"（T130 片3：对面替本机确认那一次，
  /// 本机只拿得到地址码、档位与时刻 —— 那一面的投影 `sentFields` 里没有对面的公钥）。
  /// 于是三条分开：
  ///  - 名单里没有这一行 ⇒ 照写（`created`，公钥那一格空着，等本机自己看见那把钥匙时补）；
  ///  - 已有这一行而来的又是空读数 ⇒ **授权那几格都不改**（`alreadyPresent`）：那一行的档位与
  ///    逐条清单是本机自己在同意屏上勾的，拿一份空清单去覆盖就是把人家勾过的东西抹掉 ——
  ///    收紧也是一次改动，而改这一行的权限在"本机点同意"那一发上，不在升格这一发上。
  ///    ⚠ 唯一的例外是 `peer_name`（T128 片3）：它不是授权，是"那台自己说什么"的读数，
  ///    而升格这一发恰好带它来；只在读数非空时写那一格。
  ///  - 已有这一行、存底是空的而这一发带来真读数 ⇒ 正常刷新，那一格从此有出处。
  Future<FnthinkPeerWrite> upsertFnthinkPeer(FnthinkPeer peer) async {
    final db = await database;
    return await db.transaction((txn) async {
      final existing = await txn.query(
        FnthinkPeer.table,
        columns: ['public_key'],
        where: 'peer_address = ?',
        whereArgs: [peer.peerAddress],
        limit: 1,
      );
      if (existing.isEmpty) {
        await txn.insert(FnthinkPeer.table, peer.toDbRow());
        return FnthinkPeerWrite.created;
      }
      final storedKey = '${existing.first['public_key'] ?? ''}';
      if (peer.publicKey.isEmpty) {
        // 没有读数就没有可比的东西：既不判换钥，也不写授权那几格。
        // ⚠ 唯一可以动的是 `peer_name`（T128 片3）：那一格不是授权，画的是"这台自己说什么"，
        //   而升格这一发恰好带着它的读数来（对面那台自报的设备名）。只写那一格、
        //   且只在读数非空时写 —— alreadyPresent 要守的是"档位与逐条清单一个字不动"。
        if (peer.peerName.isNotEmpty) {
          await txn.update(
            FnthinkPeer.table,
            {'peer_name': peer.peerName},
            where: 'peer_address = ?',
            whereArgs: [peer.peerAddress],
          );
        }
        return FnthinkPeerWrite.alreadyPresent;
      }
      if (storedKey.isNotEmpty && storedKey != peer.publicKey) {
        return FnthinkPeerWrite.keySwapped;
      }
      // ⚠ 重新授权**不许把用户起的名字抹掉**：`peer.toDbRow()` 里那一格来自调用方
      // 刚拼出来的对象（它没有读回旧行），照着写就等于"对面又发了一次配对请求 ⇒
      // 我在屏幕上给这台起的名字没了"。别名只有一个作者（下面的改名那一发），
      // 授权路径必须绕开它。
      final values = peer.toDbRow()..remove('alias');
      // ⚠ 同一条理由也管 `peer_name`（T128 片3）：**空读数不等于"它说它没有名字"**，
      //   而是"这一发没带读数来"（服务端是旧的、或那台还没登记过名字）。让它覆盖就等于
      //   一次重新配对把已经读到的名字抹掉，而这一格除了 poll 没有别的作者 —— 抹掉之后
      //   界面上没有任何一步能把它写回来。
      if (peer.peerName.isEmpty) values.remove('peer_name');
      await txn.update(
        FnthinkPeer.table,
        values,
        where: 'peer_address = ?',
        whereArgs: [peer.peerAddress],
      );
      return FnthinkPeerWrite.refreshed;
    });
  }

  /// 改一条已配对授权的档位/清单（T174）。**只改授权那三格**，不碰别名、名字与转发勾选：
  /// 那几格各有各的作者，授权路径顺手写它们就是第四个作者。
  ///
  /// 返回"有没有这一行"：没有这一行时一个字段都不写（地址码是主键，授权不能凭空生出一行）。
  Future<bool> updateFnthinkPeerGrant(
    String peerAddress, {
    required String level,
    required List<String> items,
    int? revision,
  }) async {
    final db = await database;
    final values = <String, Object?>{'level': level, 'items': items.join('\n')};
    if (revision != null) values['revision'] = revision;
    final n = await db.update(
      FnthinkPeer.table,
      values,
      where: 'peer_address = ?',
      whereArgs: [peerAddress],
    );
    return n > 0;
  }

  /// 给名单里那一行起（或抹）一个本机名字（T128 片1）。
  ///
  /// 返回的是"有没有这一行"，不是"名字变了没有"：给不存在的对端改名必须回 false ——
  /// 界面上那一句「已改名」如果说给了一个已经不在名单里的地址码，用户会以为
  /// 那台还在他的可信列表里。
  Future<bool> setFnthinkPeerAlias(String peerAddress, String alias) async {
    final db = await database;
    final n = await db.update(
      FnthinkPeer.table,
      {'alias': alias},
      where: 'peer_address = ?',
      whereArgs: [peerAddress],
    );
    return n > 0;
  }

  /// 名单页要显示的全部条目，最近同意的在前。
  Future<List<FnthinkPeer>> loadFnthinkPeers() async {
    final db = await database;
    final rows = await db.query(
      FnthinkPeer.table,
      orderBy: 'granted_at DESC, peer_address ASC',
    );
    return rows.map(FnthinkPeer.fromDbRow).toList();
  }

  Future<bool> hasFnthinkPeer(String peerAddress) async {
    final db = await database;
    final rows = await db.query(
      FnthinkPeer.table,
      columns: ['peer_address'],
      where: 'peer_address = ?',
      whereArgs: [peerAddress],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 取消配对：删掉本机这一行。**服务端那份授权不在这里**（那是 T31 的吊销），
  /// 所以删除的返回值要说清有没有命中 —— 界面上"删掉了"而其实没有这一行，
  /// 用户会以为对面已经推不进来了，而对面还能推。
  Future<bool> removeFnthinkPeer(String peerAddress) async {
    final db = await database;
    final n = await db.delete(
      FnthinkPeer.table,
      where: 'peer_address = ?',
      whereArgs: [peerAddress],
    );
    return n > 0;
  }

  // ── 配对请求那一份账（T116，表 `fnthink_pair_requests`）────────────────────

  /// 写一条配对请求。**整行覆盖**（`ConflictAlgorithm.replace`）：这一张表的主键是
  /// 服务端那条请求的 id，同一个 id 先后两次到达（发起时的 pending、poll 带回来的 approved）
  /// 说的就是同一件事的后来，留着两行等于让界面自己数"哪一条更新"。
  ///
  /// ⚠ 与 `saveRemoteExecutionRecord` 同一条理由：不用 update-then-insert，
  /// 那两步之间留的窗口正好是「后台那一轮」与「页面上点一下」同时写的样子。
  Future<void> saveFnthinkPairRequest(FnthinkPairRequestRecord record) async {
    final db = await database;
    await db.insert(
      FnthinkPairRequestRecord.table,
      record.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 本机记下的配对请求。[direction] 传 null = 两个主语一起看。
  ///
  /// ⚠ 排序口径**只有这一处**（`created_at DESC, request_id ASC`）：那三张卡读的是同一个顺序，
  /// 两处各写一次 `ORDER BY` 迟早会不一样（"入口行说 2、进去 3 行"那一族）。
  /// 未知时刻（0）排在最后 —— 一条连"什么时候立的"都不知道的记录不该顶在最前面。
  Future<List<FnthinkPairRequestRecord>> loadFnthinkPairRequests({
    String? direction,
    int limit = 200,
  }) async {
    final db = await database;
    final rows = await db.query(
      FnthinkPairRequestRecord.table,
      orderBy: 'created_at DESC, request_id ASC',
      where: direction == null ? null : 'direction = ?',
      whereArgs: direction == null ? null : [direction],
      limit: limit,
    );
    return rows.map(FnthinkPairRequestRecord.fromMap).toList();
  }

  /// 按 `request_id` 删一条配对请求记录。返回实际删掉的行数（0 = 本来就没有）。
  ///
  /// ⚠ 只删本机那一份账；服务端那条关系不因本机清理而撤销（配对关系在名单表里，
  /// 仍待确认的请求由下一轮 poll 自己带回来）。
  Future<int> deleteFnthinkPairRequest(String requestId) async {
    final db = await database;
    return db.delete(
      FnthinkPairRequestRecord.table,
      where: 'request_id = ?',
      whereArgs: [requestId],
    );
  }

  /// 按 id 列表批量删配对请求记录。返回实际删掉的行数。
  ///
  /// 空列表直接返回 0：拼出 `IN ()` 是语法错误，而"什么都没选"不该报错。
  /// 按 500 条分块：SQLite 默认变量上限 999，一次塞太多会整条失败；整批走事务，
  /// 避免删到一半失败留下半截状态。
  Future<int> deleteFnthinkPairRequests(List<String> requestIds) async {
    if (requestIds.isEmpty) return 0;
    final ids = requestIds.toSet().toList(growable: false);
    final db = await database;
    return db.transaction((txn) async {
      var removed = 0;
      for (var i = 0; i < ids.length; i += 500) {
        final chunk = ids.sublist(i, min(i + 500, ids.length));
        final placeholders = List.filled(chunk.length, '?').join(',');
        removed += await txn.delete(
          FnthinkPairRequestRecord.table,
          where: 'request_id IN ($placeholders)',
          whereArgs: chunk,
        );
      }
      return removed;
    });
  }

  /// 清空配对历史（只删已结论的行，`changed_at > 0`）。返回删掉的行数。
  ///
  /// 仍待确认的行（`changed_at = 0`）**不删**：界面上「不影响已配对设备与待确认请求」
  /// 那句得是真的；待确认记录由 poll 自己维护，历史清空只管已经落了结论的那部分。
  /// 不碰 `fnthink_peers`（已配对的设备关系）。
  Future<int> clearFnthinkPairRequests() async {
    final db = await database;
    return db.delete(FnthinkPairRequestRecord.table, where: 'changed_at > 0');
  }

  // ── 远程执行历史（远程执行 片3b，表 `fnthink_remote_executions`）──────────

  /// 写一条；已存在的那一条**整行覆盖**（状态迁移是这张表的主要写法）。
  ///
  /// ⚠ 用 `insert(..., conflictAlgorithm: replace)` 而不是 update-then-insert：
  /// 后者在"读回来发现没有"与"有人刚好插进来"之间留了一个窗口，而远程执行是**并发**
  /// 的活（后台轮次同时可能在落一条，而用户在界面上正要点撤销）。
  Future<void> saveRemoteExecutionRecord(
    FnthinkRemoteExecutionRecord record,
  ) async {
    final db = await database;
    await db.insert(
      FnthinkRemoteExecutionRecord.table,
      record.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 历史列表。`direction` 传 null = 两个档一起看（界面上的「全部」）。
  /// ⚠ 排序口径**只有这一处**（`created_at DESC, exec_id ASC`）：翻页与"最新那条是谁"
  /// 必须是同一个顺序，两处各写一次 `ORDER BY` 迟早会不一样。
  /// ⚠ `limit` 的缺省值不是口径（T148 差异⑦）：生产读口一律经 `drainAllPages` 续到取尽，
  /// 这一档此前**根本没有翻页**，超过缺省那 200 条就直接看不见而界面不说少。
  Future<List<FnthinkRemoteExecutionRecord>> loadRemoteExecutionRecords({
    String? direction,
    int limit = 200,
    int offset = 0,
  }) async {
    final db = await database;
    final rows = await db.query(
      FnthinkRemoteExecutionRecord.table,
      orderBy: 'created_at DESC, exec_id ASC',
      where: direction == null ? null : 'direction = ?',
      whereArgs: direction == null ? null : [direction],
      limit: limit,
      offset: offset,
    );
    return rows.map(FnthinkRemoteExecutionRecord.fromMap).toList();
  }

  /// 还没到终态的那几条（`pending` / `executing`）。状态栏撤销那一格要读它们 ——
  /// 而它读的不是"全部历史再自己滤"，那会让撤销那一格在历史很长时翻不到。
  ///
  /// [direction] 传 `in` = 本机要执行的那一发；传 `out` = 我在等对面回执的那一发；
  /// null = 两向一起（发件看守的「还有在等的吗」）。
  ///
  /// ⚠ T200 起**清扫必须按方向分档**：`in` 行被系统打断 ⇒ 真的没做成
  /// （`failed/interrupted`）；`out` 行「没拿到回执」只是**状态未知**，把它写成 failed
  /// 就是把一条可能已执行完的指令说成失败。方向判据要能被调用方表达。
  Future<List<FnthinkRemoteExecutionRecord>> loadUnsettledRemoteExecutions({
    String? direction,
  }) async {
    final db = await database;
    final where = StringBuffer('state IN (?, ?)');
    final args = <Object?>[
      RemoteExecutionStates.pending,
      RemoteExecutionStates.executing,
    ];
    if (direction != null) {
      where.write(' AND direction = ?');
      args.add(direction);
    }
    final rows = await db.query(
      FnthinkRemoteExecutionRecord.table,
      orderBy: 'created_at DESC, exec_id ASC',
      where: where.toString(),
      whereArgs: args,
    );
    return rows.map(FnthinkRemoteExecutionRecord.fromMap).toList();
  }

  /// 按收件消息主键批量读（T141①）：收件历史页要把「一条远程指令」的状态画在行上，
  /// 一页几十行不能逐条去查 —— 一发 IN 查询回来按消息号建映射。
  /// 返回 map 里没有的那个消息号 = 没有关联记录（还没判定/判定异常/存量行），
  /// 界面据此只换标题不画状态，不编一句「还没执行」出来。
  /// 表小（逐日上限在契约里）且本查询不走既有索引，不另建 —— 页面量级不需要。
  Future<Map<String, FnthinkRemoteExecutionRecord>>
  remoteExecutionRecordsByMessageIds(List<String> messageIds) async {
    final ids = messageIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return const {};
    final db = await database;
    final rows = await db.query(
      FnthinkRemoteExecutionRecord.table,
      where: 'message_id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
    );
    return {
      for (final row in rows.map(FnthinkRemoteExecutionRecord.fromMap))
        if (row.messageId.isNotEmpty) row.messageId: row,
    };
  }

  /// 读一条。null = 没有这一条（界面那句"没找到"必须是这句话，不是"已取消"）。
  Future<FnthinkRemoteExecutionRecord?> remoteExecutionRecord(
    String execId,
  ) async {
    final db = await database;
    final rows = await db.query(
      FnthinkRemoteExecutionRecord.table,
      where: 'exec_id = ?',
      whereArgs: [execId],
      limit: 1,
    );
    return rows.isEmpty
        ? null
        : FnthinkRemoteExecutionRecord.fromMap(rows.first);
  }

  /// 清掉这一条（T06 那条"删除一律二次确认"的落点之一；用户撤回自己发的一条指令时用）。
  Future<bool> removeRemoteExecutionRecord(String execId) async {
    final db = await database;
    final n = await db.delete(
      FnthinkRemoteExecutionRecord.table,
      where: 'exec_id = ?',
      whereArgs: [execId],
    );
    return n > 0;
  }

  /// 通道健康统计只认真正交给通道试过的结果（[attemptDeliveryStatuses]）：
  /// 黑名单/应用过滤/仅记录等 `intercepted`、`paused`、`backup_disabled`、`not_routed`
  /// 都是限制规则导致的未发送，`queued` 是排队中，统统不算通道失败也不拉低成功率；
  /// 旧版写下的 `chan:blocked + failed` 拦截伪通道行（deliveryKeyBlocked）也无条件排除。
  /// 送达健康统计：N 天内各通道 推送数/成功数（webhook_delivery_log 聚合）
  Future<List<Map<String, dynamic>>> getChannelSuccessRates({
    int days = 7,
  }) async {
    final db = await database;
    final since = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    final attemptMarks = List.filled(
      attemptDeliveryStatuses.length,
      '?',
    ).join(',');
    final successMarks = List.filled(deliveredStatuses.length, '?').join(',');
    return await db.rawQuery(
      'SELECT tag, COUNT(*) AS total, '
      'SUM(CASE WHEN status IN ($successMarks) THEN 1 ELSE 0 END) AS success '
      'FROM webhook_delivery_log WHERE timestamp >= ? AND tag != ? '
      'AND status IN ($attemptMarks) '
      'GROUP BY tag ORDER BY total DESC',
      [
        ...deliveredStatuses,
        since,
        deliveryKeyBlocked,
        ...attemptDeliveryStatuses,
      ],
    );
  }

  /// T220 片2b：最近 N 天的送达日志（按时间倒序），供「最近一次失败」读数用。
  ///
  /// 排除拦截伪通道 `chan:blocked`（旧版把黑名单/应用过滤写成 failed，实际根本没发送）。
  /// ⚠ 只取一页（默认 400 条）而不是全表：这一格回答的是"最近一次"，几百条足够覆盖
  /// 活跃通道的连续失败；取全表会把一次进页变成一次大查询。
  /// ⚠ 列名是表列（`http_code`），不是送达格里的驼峰键 —— 两类读者各用各的名字。
  Future<List<Map<String, dynamic>>> getRecentDeliveryLogs({
    int days = 30,
    int limit = 400,
  }) async {
    final db = await database;
    final since = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    return await db.rawQuery(
      'SELECT tag, channel_id, status, http_code, message, timestamp '
      'FROM webhook_delivery_log WHERE timestamp >= ? AND tag != ? '
      'ORDER BY timestamp DESC LIMIT ?',
      [since, deliveryKeyBlocked, limit],
    );
  }

  /// 失败原因 TOP：N 天内真失败（`status = 'failed'`）按 HTTP 码聚类（code 为空 = 网络/连接类失败）。
  /// 只认真失败；拦截/暂停/主备未路由/排队中与旧 `chan:blocked` 伪通道行都不算。
  Future<List<Map<String, dynamic>>> getTopFailureReasons({
    int days = 7,
    int limit = 5,
  }) async {
    final db = await database;
    final since = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    return await db.rawQuery(
      'SELECT COALESCE(http_code, -1) AS code, COUNT(*) AS cnt '
      'FROM webhook_delivery_log '
      'WHERE status = ? AND tag != ? AND timestamp >= ? '
      'GROUP BY code ORDER BY cnt DESC LIMIT ?',
      ['failed', deliveryKeyBlocked, since, limit],
    );
  }

  /// 高峰时段分布：N 天内通知记录按小时（0-23）计数（notifications 聚合）
  Future<List<Map<String, dynamic>>> getHourlyDistribution({
    int days = 7,
  }) async {
    final db = await database;
    final since = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    return await db.rawQuery(
      "SELECT CAST(strftime('%H', post_time / 1000, 'unixepoch', 'localtime') AS INTEGER) AS hour, "
      'COUNT(*) AS cnt FROM notifications WHERE post_time >= ? '
      'GROUP BY hour',
      [since],
    );
  }

  /// 按通知 ID 查询送达日志（历史详情弹层展示），按时间倒序。
  ///
  /// 展示层去重：历史版本存在广播+补偿拉取双写导致的重复终态行，
  /// 折叠后保留最新一条，兼容清理存量重复数据
  /// （新写入已由 insertDeliveryLog 幂等拦截）。
  Future<List<Map<String, dynamic>>> getDeliveryLogsByNotification(
    String notificationId,
  ) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT * FROM webhook_delivery_log '
      'WHERE notification_id = ? ORDER BY timestamp DESC',
      [notificationId],
    );
    return dedupeDeliveryLogs(rows.map(_normalizeLegacyBlockedLog).toList());
  }

  /// 旧版把 FILTER/SMS 拦截伪通道写成了 `chan:blocked + failed`；它从来没尝试发送，
  /// 读出来时按 `intercepted`（未推送）展示，不能继续冒充通道失败。
  static Map<String, dynamic> _normalizeLegacyBlockedLog(
    Map<String, dynamic> row,
  ) {
    if (row['tag'] != deliveryKeyBlocked || row['status'] != 'failed') {
      return row;
    }
    return {...row, 'status': 'intercepted'};
  }

  /// 送达日志展示层折叠：按 (tag, status, http_code, message) 去重，
  /// 保留顺序中的首条（调用方按 timestamp DESC 排序时即最新一条）。
  static List<Map<String, dynamic>> dedupeDeliveryLogs(
    List<Map<String, dynamic>> rows,
  ) {
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final r in rows) {
      final key =
          '${r['tag']}|${r['status']}|${r['http_code']}|${r['message']}';
      if (seen.add(key)) result.add(r);
    }
    return result;
  }

  Future<int> getNotificationCount({String? type, String? packageName}) async {
    final db = await database;
    var sql = 'SELECT COUNT(*) FROM notifications';
    final args = <dynamic>[];

    if (type != null) {
      sql = 'SELECT COUNT(*) FROM notifications WHERE type = ?';
      args.add(type);
    } else if (packageName != null) {
      sql = 'SELECT COUNT(*) FROM notifications WHERE package_name = ?';
      args.add(packageName);
    }

    final result = await db.rawQuery(sql, args);
    return result.isNotEmpty ? (result.first.values.first as int) : 0;
  }

  /// 当日（本地时区 0 点至次日 0 点）记录数，用于统一三处统计口径
  Future<int> getTodayCount() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final end = DateTime(
      now.year,
      now.month,
      now.day + 1,
    ).millisecondsSinceEpoch;
    final result = await db.rawQuery(
      'SELECT COUNT(*) FROM notifications WHERE post_time >= ? AND post_time < ?',
      [start, end],
    );
    return result.isNotEmpty ? (result.first.values.first as int) : 0;
  }

  /// 更新单条通知记录的送达状态（delivery_info JSON 列）
  /// 按 id 查询单条通知（原始行，含 delivery_info JSON 字符串）。
  /// 用于送达回传兜底：内存列表未命中时仍可更新 DB（分页未加载/裁剪场景）。
  Future<Map<String, dynamic>?> getNotificationById(String id) async {
    final db = await database;
    final rows = await db.query(
      'notifications',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// 按 id 批量读（T147② 组行算「扇出 X·失败 Y」用）。
  ///
  /// 组映射只存成员 id；成员可能不在当前分页里，所以按 id 回表取送达状态。
  /// `IN (?, ?, …)` 的参数仍走 whereArgs（不拼字符串）。
  Future<List<Map<String, dynamic>>> getNotificationsByIds(
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const <Map<String, dynamic>>[];
    final db = await database;
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    final rows = await db.query(
      'notifications',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
    return rows;
  }

  /// 读那些**还可能有在途格子**的旧记录（T175 ② 超时清扫的候选）。
  ///
  /// SQL 只做一次粗筛（JSON 文本里出现 pending/queued），真正的裁决在
  /// `sweepStaleDelivery`：粗筛宽一点没关系，清扫会逐格认状态；粗筛窄了才会漏。
  /// 按 `post_time` 倒序取，limit 只防一次扫全库 —— 剩下的下一轮再扫。
  Future<List<Map<String, dynamic>>> getNotificationsWithUnsettledDelivery({
    required int beforeMs,
    int limit = 500,
  }) async {
    final db = await database;
    return db.query(
      'notifications',
      // T133 走 (c)：SQL 只按**存好的桶值**粗筛（pending/queued 落 `none`），
      // 不再对 `delivery_info` 做 JSON 文本 LIKE —— 那是第二份判据。
      where: 'post_time < ? AND delivery_bucket = ?',
      whereArgs: [beforeMs, deliveryBucketNone],
      orderBy: 'post_time DESC',
      limit: limit,
    );
  }

  /// 读「没发出去的」那一桶里的记录（存量修复的候选，一次一批）。
  ///
  /// SQL 只筛**桶值**，不碰 `delivery_info` 的文本 —— 与历史页筛选同一条纪律
  /// （`delivery_bucket_in_sql_test` 钉着"SQL 那一层不再对 JSON 文本 LIKE"）。具体哪一格要修，
  /// 由 `restoreAcceptedNoReceiptDelivery` 在 Dart 侧裁决（它只认
  /// `failed(no-receipt) + httpCode 202`，别的失败一格都不碰）。
  ///
  /// ⚠ 用 **rowid 键集**分页而不是 OFFSET：修好的行会离开这一桶，OFFSET 会因此越过还没看的行。
  Future<List<Map<String, dynamic>>> getNotDeliveredBucketNotifications({
    int afterRowId = 0,
    int limit = 500,
  }) async {
    final db = await database;
    return db.query(
      'notifications',
      columns: ['rowid AS row_id', '*'],
      where: 'delivery_bucket = ? AND rowid > ?',
      whereArgs: [deliveryBucketNotDelivered, afterRowId],
      orderBy: 'rowid ASC',
      limit: limit,
    );
  }

  Future<void> updateNotificationDelivery(
    String id,
    Map<String, dynamic> delivery,
  ) async {
    final db = await database;
    await _write(
      () => db.update(
        'notifications',
        {
          'delivery_info': delivery.isEmpty ? null : jsonEncode(delivery),
          // 与上面那份同一次写入：判据调唯一作者（见 `lib/models/delivery_status.dart`）
          'delivery_bucket': deliveryBucketOf(delivery),
        },
        where: 'id = ?',
        whereArgs: [id],
      ),
    );
  }

  Future<void> deleteNotification(String id) async {
    final db = await database;
    await db.delete('notifications', where: 'id = ?', whereArgs: [id]);
  }

  /// 批量按 id 删除通知记录：id 全进 `IN (…)`（一次 DELETE）。
  /// 返回实际删除的行数。
  Future<int> deleteNotificationsMany(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final db = await database;
    final marks = List.filled(ids.length, '?').join(',');
    return await db.delete(
      'notifications',
      where: 'id IN ($marks)',
      whereArgs: ids,
    );
  }

  /// 清除今日（T133 量级①）：判据与 [getTodayCount] 同一条（post_time 本地半开区间），
  /// 不再经内存镜像找 id —— 镜像退役后这里就是唯一作者。返回删除行数。
  Future<int> deleteTodayNotifications() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final end = DateTime(
      now.year,
      now.month,
      now.day + 1,
    ).millisecondsSinceEpoch;
    return await db.delete(
      'notifications',
      where: 'post_time >= ? AND post_time < ?',
      whereArgs: [start, end],
    );
  }

  /// 清除指定毫秒段（含头含尾，与原内存判据 `postTime >= startMs && postTime <= endMs`
  /// 同口径）。返回删除行数。
  Future<int> deleteNotificationsInRange(int startMs, int endMs) async {
    final db = await database;
    return await db.delete(
      'notifications',
      where: 'post_time >= ? AND post_time <= ?',
      whereArgs: [startMs, endMs],
    );
  }

  /// 清除最新的 N 条（T133 量级①）：`_records` 镜像退役后，"最新的 N 条"只能在
  /// SQL 里取 —— 子查询按 post_time DESC 定谁最新，外层按 id 删。返回删除行数。
  Future<int> deleteNewestNotifications(int n) async {
    if (n <= 0) return 0;
    final db = await database;
    return await db.delete(
      'notifications',
      where: 'id IN (SELECT id FROM notifications ORDER BY post_time DESC, rowid DESC LIMIT ?)',
      whereArgs: [n],
    );
  }

  Future<void> deleteOldNotifications(int keepDays) async {
    final db = await database;
    final cutoffTime = DateTime.now()
        .subtract(Duration(days: keepDays))
        .millisecondsSinceEpoch;
    await db.delete(
      'notifications',
      where: 'post_time < ?',
      whereArgs: [cutoffTime],
    );
  }

  Future<void> clearAllNotifications() async {
    final db = await database;
    await db.delete('notifications');
  }

  Future<List<Map<String, dynamic>>> getNotificationStats() async {
    final db = await database;
    return await db.rawQuery('''
      SELECT type, app_name AS appName, package_name AS packageName, COUNT(*) as count
      FROM notifications
      GROUP BY type, app_name, package_name
      ORDER BY count DESC
      LIMIT 20
    ''');
  }

  Future<List<Map<String, dynamic>>> getDailyStats(int days) async {
    final db = await database;
    final cutoffTime = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;
    return await db.rawQuery(
      '''
      SELECT date(post_time / 1000, 'unixepoch', 'localtime') as date, COUNT(*) as count
      FROM notifications
      WHERE post_time >= ?
      GROUP BY date
      ORDER BY date DESC
    ''',
      [cutoffTime],
    );
  }

  Future<void> insertPendingNotification(Map<String, dynamic> data) async {
    final db = await database;
    await db.insert(
      'pending_notifications',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getPendingNotifications() async {
    final db = await database;
    return await db.query(
      'pending_notifications',
      orderBy: 'added_time DESC',
      limit: 100,
    );
  }

  Future<void> deletePendingNotification(String id) async {
    final db = await database;
    await db.delete('pending_notifications', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updatePendingNotification(Map<String, dynamic> data) async {
    final db = await database;
    await db.update(
      'pending_notifications',
      data,
      where: 'id = ?',
      whereArgs: [data['id']],
    );
  }

  Future<void> clearAllPendingNotifications() async {
    final db = await database;
    await db.delete('pending_notifications');
  }

  // ========== 邮件通道（email_channels） ==========

  @override
  Future<List<Map<String, dynamic>>> getEmailChannels() async {
    final db = await database;
    return await db.query('email_channels', orderBy: 'updated_at DESC');
  }

  @override
  Future<void> saveEmailChannels(List<Map<String, dynamic>> channels) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete('email_channels');
      var i = 0;
      for (final c in channels) {
        final rawId = c['id']?.toString();
        final row = <String, dynamic>{
          // 与 saveWebhookChannels / saveAppChannels 同规则：id 缺失或为空时兜底生成。
          // 此前写死 `c['id'] ?? ''`，两条无 id 的通道会以同一个空主键落库，
          // 后一条 replace 掉前一条 ⇒ 保存一次静默丢一条邮箱通道。
          'id': (rawId != null && rawId.isNotEmpty)
              ? rawId
              : 'em_${now}_${i++}',
          'name': c['name'] ?? '',
          'enabled': (c['enabled'] == true || c['enabled'] == 1) ? 1 : 0,
          // T11 主备角色：调用方（ChannelConfigCodec）已归一化，这里只兜缺省。
          // 缺省 **primary** = 老库/老备份的既有语义（本来就全量推给每条通道）。
          'role': c['role']?.toString() ?? 'primary',
          'smtp_host': c['smtpHost'] ?? '',
          'smtp_port': c['smtpPort'] ?? EmailChannel.defaultSmtpPort,
          'username': c['username'] ?? '',
          'password': c['password'] ?? '',
          'from_email': c['fromEmail'] ?? '',
          'to_email': c['toEmail'] ?? '',
          'use_ssl': (c['useSSL'] != false) ? 1 : 0,
          'subject_template': c['subjectTemplate'],
          'body_template': c['bodyTemplate'],
          'created_at': c['created_at'] ?? now,
          'updated_at': now,
        };
        await txn.insert(
          'email_channels',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // ========== Webhook 通道（webhook_channels） ==========

  @override
  Future<List<Map<String, dynamic>>> getWebhookChannels() async {
    final db = await database;
    return await db.query('webhook_channels', orderBy: 'updated_at DESC');
  }

  @override
  Future<void> saveWebhookChannels(List<Map<String, dynamic>> channels) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete('webhook_channels');
      var i = 0;
      for (final c in channels) {
        final rawId = c['id'] as String?;
        final row = <String, dynamic>{
          // id 为空时兜底生成，避免主键冲突导致 replace 覆盖前一条记录
          'id': (rawId != null && rawId.isNotEmpty)
              ? rawId
              : 'wh_${now}_${i++}',
          'name': c['name'] ?? '',
          'url': c['url'] ?? '',
          // ⚠ `channel_type`（列名）必须排在最前：调用方是 ChannelConfigCodec，
          // 它已经把 camel/snake 两套键归一化到这一列；这里再从 camel 重算会**倒着
          // 覆盖**归一化结果 —— 只带 snake 键的行（老备份文件、legacy 迁移）会被写成
          // generic，用户恢复一次备份就丢一次通道类型。
          'channel_type':
              c['channel_type']?.toString() ??
              c['channelType']?.toString() ??
              c['type']?.toString() ??
              'generic',
          'enabled': (c['enabled'] == true || c['enabled'] == 1) ? 1 : 0,
          // T11 主备角色：调用方（ChannelConfigCodec）已归一化，这里只兜缺省。
          // 缺省 **primary** = 老库/老备份的既有语义（本来就全量推给每条通道）。
          'role': c['role']?.toString() ?? 'primary',
          'secret': c['secret'],
          // v6: 推送模板系统字段（message_format / message_template）
          'message_format':
              c['message_format']?.toString() ??
              c['messageFormat']?.toString() ??
              'default',
          'message_template': c['message_template'] ?? c['messageTemplate'],
          // T188 片1：snake/camel 两套键名都认，缺省 POST（＝这一列不存在时的实发形状）。
          // 只认一侧的表现是"用户把 PUT 存成 POST"，而页面回显的还是 PUT —— 分叉没人看得见。
          'http_method':
              c['http_method']?.toString() ??
              c['httpMethod']?.toString() ??
              'POST',
          // T188 片1 第②刀：调用方（ChannelConfigCodec）已编码成 JSON 对象；
          // 这里兼容直接给 Map 的调用点（历史备份/手造行），两种都能落库。
          'headers': c['headers'] is String
              ? c['headers']
              : jsonEncode(WebhookChannel.webhookHeadersFrom(c['headers'])),
          // v9 的 extra_config 不再写（roadmap D4 / ㊷）：全链路无人消费它。
          // **列保留**（DDL 与 v9→v10 搬家 SELECT 都在下面），删列要迁用户数据、风险不对等。
          // 老行里已有的值会在下一次保存该通道时被置空 —— 该值从来没人读过，属预期清理。
          'created_at': c['created_at'] ?? now,
          'updated_at': now,
        };
        await txn.insert(
          'webhook_channels',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}
