# sqflite_sqlcipher 3.4.1（vendored）

来源：`pub.dev` 的 `sqflite_sqlcipher 3.4.1`，保留 Android / iOS / macOS 与
`lib/`、`pubspec.yaml`、`LICENSE`、`CHANGELOG.md`、`README.md`、`analysis_options.yaml`
（`example/`、`test/` 没有随包进来）。`pubspec.yaml` 的 `dependency_overrides` 指向本目录。

## 为什么 vendored

`3.4.1` 的 Android `Database.open()` 只传 `SQLiteDatabase.CREATE_IF_NECESSARY`，
没有带 `ENABLE_WRITE_AHEAD_LOGGING`。

而 `DatabaseHelper._configureConnection()` 从 T306/交接确认制起把加密库持久设为
WAL。于是每个新连接（UI、常驻服务引擎、WorkManager 工作引擎各持一条，
`singleInstance: false`）在 SQLCipher 的 `SQLiteConnection.open()` 里都会走
`setWalModeFromConfiguration()` → `setJournalMode("DELETE")`：

- 另一条连接开着时，切 WAL→DELETE 抢排他锁失败，真机日志刷
  `SQLiteConnection: Could not change the database journal mode ... from 'wal' to 'delete' ... database is locked`
  （2026-12-19 魅族 21 / 小米 HyperOS 启动日志均见）；
- 另一条连接恰好空闲时，这次 `PRAGMA journal_mode=DELETE` 可能真的成功；
  随后 Dart `onConfigure` 再切回 WAL。切换窗口里其它连接正在提交的写会吃
  `SQLITE_BUSY`（同批魅族 21 日志：`[fnthink] 配对账没落下去：DatabaseException(database is locked (code 5)) ... fnthink_pair_requests`）。

## 补丁（一处，带 `PATCH(fnthink)` 注释）

`android/src/main/java/com/davidmartos96/sqflite_sqlcipher/Database.java` 的 `open()`：

```java
openWithFlags(
        SQLiteDatabase.CREATE_IF_NECESSARY
                | SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING);
```

带上 WAL flag 后，`SQLiteConnection.open()` 的 `setWalModeFromConfiguration()`
走 `setJournalMode("WAL")`：已有的 WAL 库读到的就是 `wal`，不再执行任何切换；
新库 / 旧 rollback 库在 open 内直接进入 WAL。`openReadOnly()` 保持 `OPEN_READONLY`
不变（只读连接本来就不会执行 `setWalModeFromConfiguration`，`WAL` flag 也会被
`enableWriteAheadLogging()` 拒绝）。

## 维护

- 升级 `sqflite_sqlcipher` 时：先看上游 `Database.open()` 有没有带上 WAL flag；
  修了就删本目录与 `pubspec.yaml` 的 override，否则把这一处补丁重放到新版本。
- 守卫：`test/architecture/sqflite_sqlcipher_vendored_patch_test.dart`
  钉住 override 指向、vendored 包版本/许可证、`open()` 带
  `ENABLE_WRITE_AHEAD_LOGGING`、只读路径不变、以及整个 Android 源码不再出现
  无 WAL flag 的 `openWithFlags(SQLiteDatabase.CREATE_IF_NECESSARY)`。
- 许可证：见同目录 `LICENSE`（上游 MIT）。