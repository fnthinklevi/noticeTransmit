import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test_setup.dart';

/// 存量修复的候选读法（`getNotDeliveredBucketNotifications`）。
///
/// 钉三件事：
/// ① 只读「没发出去的」那一桶（已送达/未判定的行不许混进来）；
/// ② rowid 键集分页：limit=1 连读两页，两条失败行各出现一次、不重不漏；
/// ③ 行里带回 `row_id`（调用方要靠它推进游标）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initTestDatabase();

  final helper = DatabaseHelper();
  late final String dbPath;

  setUpAll(() async {
    dbPath = join(
      await getDatabasesPath(),
      'not_delivered_bucket_paging_test.db',
    );
  });

  tearDownAll(() async {
    helper.debugDatabase = null;
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }
  });

  Future<void> freshDb() async {
    SharedPreferences.setMockInitialValues({});
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }
    final db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(version: DatabaseHelper.dbVersion),
    );
    await helper.createSchemaForTest(db);
    helper.debugDatabase = db;
    addTearDown(() async {
      helper.debugDatabase = null;
      await db.close();
    });
  }

  Future<void> insert(String id, String status, {String message = ''}) {
    return helper.insertNotification({
      'id': id,
      'title': 't',
      'content': 'c',
      'packageName': 'p',
      'appName': 'a',
      'postTime': 1,
      'time': '00:00',
      'deliveryStatus': {
        'chan:fnthink': {'status': status, 'message': message},
      },
    });
  }

  test('只回失败桶；rowid 键集翻页不重不漏', () async {
    await freshDb();
    await insert('a', 'failed', message: 'no-receipt');
    await insert('b', 'success');
    await insert('c', 'failed', message: 'HTTP 502');
    await insert('d', 'queued');

    final first = await helper.getNotDeliveredBucketNotifications(limit: 1);
    expect(first.map((r) => r['id']), ['a']);
    final second = await helper.getNotDeliveredBucketNotifications(
      afterRowId: (first.single['row_id'] as num).toInt(),
      limit: 1,
    );
    expect(second.map((r) => r['id']), ['c']);
    final third = await helper.getNotDeliveredBucketNotifications(
      afterRowId: (second.single['row_id'] as num).toInt(),
      limit: 1,
    );
    expect(third, isEmpty);
  });
}
