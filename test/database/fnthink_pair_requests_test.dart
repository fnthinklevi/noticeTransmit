import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:notice_transmit/models/fnthink_pair_request_record.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/models/fnthink_remote_execution_record.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_setup.dart';

/// T116：配对请求那一份账（表 `fnthink_pair_requests`）。
///
/// 这里要抓住的三种假绿，各自对应一种"界面上看不出来"的真实缺陷：
///  ① **两处建表列不一致**（`_onCreate` 全量建库 vs `oldVersion < 22` 迁移）：升级上来的设备
///     少一列，读口把那列读成 0，而屏幕上那一格只是"永远显示 —"，不报错。
///  ② **覆盖写变成了两行并存**：同一条请求先 pending 后 approved，若写成两行，
///     「已发起」那张卡会同时画出"还在等对方答复"和"对方已同意" —— 一行说没结论、
///     一行说有结论，而这两个词是同一件事。
///  ③ **口令落盘**：这一张表留存得比服务端那份久，口令一旦进列就等于把一次性口令
///     写进了会随备份走的库里。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initTestDatabase();

  final helper = DatabaseHelper();
  late final String dbPath;

  setUpAll(() async {
    dbPath = join(await getDatabasesPath(), 'fnthink_pair_requests_test.db');
  });

  tearDown(() async {
    helper.debugDatabase = null;
  });

  tearDownAll(() async {
    helper.debugDatabase = null;
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }
  });

  Future<Database> freshDb() async {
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
    return db;
  }

  Future<Set<String>> columnsOf(Database db) async {
    final rows = await db.rawQuery(
      'PRAGMA table_info(${FnthinkPairRequestRecord.table})',
    );
    return rows.map((r) => r['name'].toString()).toSet();
  }

  /// 只跑迁移那一段（建一张空库，假装它是 v21 升上来的）。
  Future<Database> upgradeOnly() async {
    SharedPreferences.setMockInitialValues({});
    if (await databaseFactory.databaseExists(dbPath)) {
      await databaseFactory.deleteDatabase(dbPath);
    }
    final db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(version: 21),
    );
    // ⚠ 这里**写死 21→22**，不写 `dbVersion - 1 → dbVersion`：那一句的真实含义是
    // "跑最新那一条分支"，而本组测的是 `fnthink_pair_requests` 这一张表 —— 两者只在
    // "它恰好是最新一条"的日子才等价。T128 片1 加了 v23（别名列）之后，`dbVersion - 1`
    // 指的就是别名那一刀，本组于是变成"在空库上跑别名迁移，然后断言配对请求表建出来了"。
    await helper.upgradeSchemaForTest(db, 21, 22);
    helper.debugDatabase = db;
    addTearDown(() async {
      helper.debugDatabase = null;
      await db.close();
    });
    return db;
  }

  FnthinkPairRequestRecord out(
    String id, {
    String target = '8K3FJ6QPTM9WZ4VHNS',
    String status = 'pending',
    int changedAt = 0,
    int createdAt = 1700000000000,
  }) => outgoingPairRequest(
    requestId: id,
    target: target,
    level: 'L1',
    status: status,
    createdAt: createdAt,
    changedAt: changedAt,
    expiresAt: createdAt + 300000,
    updatedAt: createdAt + 1,
  );

  group('建表的两处入口必须一模一样', () {
    test('全量建库那一条：列与模型声明的名单逐字相等', () async {
      final db = await freshDb();
      expect(await columnsOf(db), FnthinkPairRequestRecord.columns.toSet());
    });

    test('迁移那一条（v21→v22）建出的是同一套列，不是一眼看上去差不多', () async {
      final db = await upgradeOnly();
      expect(await columnsOf(db), FnthinkPairRequestRecord.columns.toSet());
    });

    test('同一段迁移连跑两次不报错也不留下第二张表（幂等）', () async {
      final db = await upgradeOnly();
      await helper.upgradeSchemaForTest(db, 21, 22);
      expect(await columnsOf(db), FnthinkPairRequestRecord.columns.toSet());
    });

    test('口令与摘要一字节都不进这张表（红线，同契约 pairRequest.neverStored）', () async {
      final db = await freshDb();
      final cols = await columnsOf(db);
      for (final banned in const [
        'pairing_code',
        'codeDigest',
        'code_digest',
        'secret',
        'private_key',
      ]) {
        expect(cols, isNot(contains(banned)), reason: banned);
      }
    });
  });

  group('写与读', () {
    test('同一个 id 写两次是一行、后写的那份赢（pending → approved 不许并存两行）', () async {
      await freshDb();
      await helper.saveFnthinkPairRequest(out('r1'));
      await helper.saveFnthinkPairRequest(
        out('r1', status: 'approved', changedAt: 1700000012345),
      );
      final rows = await helper.loadFnthinkPairRequests();
      expect(rows, hasLength(1));
      expect(rows.single.status, 'approved');
      expect(rows.single.changedAt, 1700000012345);
      expect(rows.single.settled, isTrue);
    });

    test('两个主语共用一张表而不撞行：同一条请求在本机只可能是其中一个主语', () async {
      await freshDb();
      await helper.saveFnthinkPairRequest(out('rA'));
      await helper.saveFnthinkPairRequest(
        incomingPairRequest(
          requestId: 'rB',
          requester: '2M9WZ4VHNS8K3FJ6QP',
          level: 'L1',
          createdAt: 1700000000000,
          updatedAt: 1700000000001,
        ),
      );
      final rows = await helper.loadFnthinkPairRequests();
      expect(rows, hasLength(2));
      expect(rows.where((r) => r.outgoing).single.requestId, 'rA');
      expect(rows.where((r) => r.incoming).single.requestId, 'rB');
    });

    test('按方向读只回那一个主语；不传方向是两个一起看', () async {
      await freshDb();
      await helper.saveFnthinkPairRequest(out('rOut'));
      await helper.saveFnthinkPairRequest(
        incomingPairRequest(
          requestId: 'rIn',
          requester: '2M9WZ4VHNS8K3FJ6QP',
          updatedAt: 1,
        ),
      );
      expect(
        (await helper.loadFnthinkPairRequests(
          direction: kFnthinkRemoteDirectionOut,
        )).map((r) => r.requestId),
        ['rOut'],
      );
      expect(
        (await helper.loadFnthinkPairRequests()).map((r) => r.requestId),
        containsAll(['rOut', 'rIn']),
      );
    });

    test('排序只有这一个口径：新的在前，不知道什么时候的排最后', () async {
      await freshDb();
      await helper.saveFnthinkPairRequest(out('old', createdAt: 500));
      await helper.saveFnthinkPairRequest(out('new', createdAt: 900));
      await helper.saveFnthinkPairRequest(out('unknown', createdAt: 0));
      expect((await helper.loadFnthinkPairRequests()).map((r) => r.requestId), [
        'new',
        'old',
        'unknown',
      ]);
    });

    test('终态那一判据是"结论时刻被写过"，不是状态词的字面巧合', () async {
      await freshDb();
      // 服务端把 pending 的 statusChangedAt 留空 ⇒ 这一条不该进历史格。
      await helper.saveFnthinkPairRequest(
        out('still-waiting', status: 'pending'),
      );
      // 词表外的结论词（将来契约加了第五个词）也必须进历史，而不是被读成"还在等"。
      await helper.saveFnthinkPairRequest(
        out('future-word', status: 'revoked', changedAt: 800),
      );
      final rows = await helper.loadFnthinkPairRequests();
      expect(
        rows.firstWhere((r) => r.requestId == 'still-waiting').settled,
        isFalse,
      );
      expect(
        rows.firstWhere((r) => r.requestId == 'future-word').settled,
        isTrue,
      );
    });
  });

  // R354：配对历史管理的三条删除口（单删 / 按 id 列表批删 / 清空全部）。
  group('删除与清空', () {
    test('按 id 删单条只删那一条，返回删掉的行数；不存在的 id 返回 0', () async {
      await freshDb();
      await helper.saveFnthinkPairRequest(out('keep'));
      await helper.saveFnthinkPairRequest(out('drop'));
      expect(await helper.deleteFnthinkPairRequest('drop'), 1);
      expect((await helper.loadFnthinkPairRequests()).map((r) => r.requestId), [
        'keep',
      ]);
      expect(await helper.deleteFnthinkPairRequest('drop'), 0);
    });

    test('按 id 列表批删只删列表里的，返回实际删掉的行数；空列表是 0 且不报错', () async {
      await freshDb();
      await helper.saveFnthinkPairRequest(out('a'));
      await helper.saveFnthinkPairRequest(out('b'));
      await helper.saveFnthinkPairRequest(out('c'));
      expect(
        await helper.deleteFnthinkPairRequests(const ['a', 'c', 'missing']),
        2,
      );
      expect((await helper.loadFnthinkPairRequests()).map((r) => r.requestId), [
        'b',
      ]);
      expect(await helper.deleteFnthinkPairRequests(const []), 0);
      expect((await helper.loadFnthinkPairRequests()).map((r) => r.requestId), [
        'b',
      ]);
    });

    test('批删超过 500 个 id 会分块而不是撞 SQLite 变量上限', () async {
      final db = await freshDb();
      final batch = db.batch();
      for (var i = 0; i < 520; i++) {
        batch.insert(FnthinkPairRequestRecord.table, out('bulk-$i').toRow());
      }
      await batch.commit(noResult: true);
      final ids = [for (var i = 0; i < 520; i++) 'bulk-$i'];
      expect(await helper.deleteFnthinkPairRequests(ids), 520);
      expect(await helper.loadFnthinkPairRequests(), isEmpty);
    });

    test('清空历史只删已结论的行，待确认行与已配对名单都保留', () async {
      final db = await freshDb();
      await db.insert(
        FnthinkPeer.table,
        const FnthinkPeer(
          peerAddress: 'peer-x',
          publicKey: 'pk',
          level: 'L1',
          grantedAt: 1,
        ).toDbRow(),
      );
      await helper.saveFnthinkPairRequest(out('h1', changedAt: 10));
      await helper.saveFnthinkPairRequest(out('h2', changedAt: 20));
      await helper.saveFnthinkPairRequest(out('waiting'));
      expect(await helper.clearFnthinkPairRequests(), 2);
      expect((await helper.loadFnthinkPairRequests()).map((r) => r.requestId), [
        'waiting',
      ]);
      expect(await db.query(FnthinkPeer.table), hasLength(1));
      expect(await helper.clearFnthinkPairRequests(), 0);
    });
  });
}
