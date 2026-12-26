import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:notice_transmit/models/delivery_status.dart';
import 'package:notice_transmit/services/channel_display.dart';
import 'package:notice_transmit/services/fnthink_delivery_link_store.dart';
import 'package:notice_transmit/services/fnthink_fanout_entrypoint.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test_setup.dart';

/// T154 端到端「已送达」：`messageId ↔ 本地通知记录 id` 的映射与回执落库。
///
/// 这一片补的是片1 留下的那句「对端取走后回『已送达』要另立一行」：
///  - 发送侧只拿到 `messageId`，而历史那一格挂在**通知记录 id** 上 ⇒ 中间必须有这枚映射；
///  - 映射由后台转发 isolate 写、由收货 isolate 读，而 SharedPreferences 在两个
///    isolate 里各有一份缓存 ⇒ 读之前必须 `reload()`（否则永远读不到对方刚写的那条）；
///  - 回执可能迟到、重复、或来自旧服务端：终态只许往「已送达」走，不许被后到的失败回执降级。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initTestDatabase();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('映射的读写', () {
    test('link 之后取得到，且取一次就没了（回执只该改一次那一行）', () async {
      final store = FnthinkDeliveryLinkStore();
      await store.link(messageId: 'm_1', recordId: 'rec_1');

      expect(await store.takeRecordId('m_1'), 'rec_1');
      expect(
        await store.takeRecordId('m_1'),
        isNull,
        reason: '同一条回执重复送到时，第二次已经没有映射可改 —— 这是幂等，不是丢失',
      );
    });

    test('空 messageId / 空 recordId 不写（写进去也只会留一条永远对不上的账）', () async {
      final store = FnthinkDeliveryLinkStore();
      await store.link(messageId: '', recordId: 'rec_1');
      await store.link(messageId: 'm_1', recordId: '');

      expect(await store.takeRecordId(''), isNull);
      expect(await store.takeRecordId('m_1'), isNull);
    });

    test('上限 500：第 501 条进来时最旧的那条被挤掉，新的一条照取', () async {
      final store = FnthinkDeliveryLinkStore();
      for (var i = 0; i < FnthinkDeliveryLinkStore.maxLinks + 1; i++) {
        await store.link(messageId: 'm_$i', recordId: 'rec_$i');
      }

      expect(
        await store.takeRecordId('m_0'),
        isNull,
        reason: '映射没有上限就会让 prefs 无界增长；挤掉最旧的那条是可接受的代价',
      );
      expect(
        await store.takeRecordId('m_${FnthinkDeliveryLinkStore.maxLinks}'),
        'rec_${FnthinkDeliveryLinkStore.maxLinks}',
      );
    });

    test('存量不是合法 JSON ⇒ 按"没有映射"处理，且下一发照写不崩', () async {
      SharedPreferences.setMockInitialValues({
        FnthinkDeliveryLinkStore.prefsKey: '这不是 JSON',
      });
      final store = FnthinkDeliveryLinkStore();

      expect(await store.takeRecordId('m_1'), isNull);
      await store.link(messageId: 'm_1', recordId: 'rec_1');
      expect(await store.takeRecordId('m_1'), 'rec_1');
    });

    // ── R30：link 与 forget 各写各的账（实测：旧实现会把 m_new 整个丢掉）──────────
    group('R30 两本账：link 与结清互不覆盖', () {
      test('link 与 forget 并发 ⇒ 两笔都在，谁也不抹谁', () async {
        final writer = FnthinkDeliveryLinkStore();
        final settler = FnthinkDeliveryLinkStore();
        await writer.link(messageId: 'm_old', recordId: 'rec_old');

        // 转发那一路在 link 新映射，收货那一路同时在结清旧映射。
        // 旧实现两者写的是**同一个键的整表**，后写的那本把对方那一笔抹掉。
        await Future.wait([
          writer.link(messageId: 'm_new', recordId: 'rec_new'),
          settler.forgetRecordId('m_old'),
        ]);

        final probe = FnthinkDeliveryLinkStore();
        expect(
          await probe.peekRecordId('m_new'),
          'rec_new',
          reason:
              '旧实现下这一格是 null：结清那一路写回的整表把 m_new 抹掉了，'
              '而服务端回执只给一次（receiptSentAt 在响应写出前就落盘）⇒ '
              '那条消息的送达格永久停在 queued，而对面早已收下',
        );
        expect(
          await probe.peekRecordId('m_old'),
          isNull,
          reason: '结清那一笔同样不许被 link 抹掉',
        );
      });

      test('两本账各自分开：link 只碰映射本，结清只碰结清本', () async {
        final store = FnthinkDeliveryLinkStore();
        await store.link(messageId: 'm_1', recordId: 'rec_1');

        await store.forgetRecordId('m_1');
        final prefs = await SharedPreferences.getInstance();

        expect(
          prefs.getString(FnthinkDeliveryLinkStore.settledKey),
          contains('m_1'),
          reason: '结清必须落在自己的账上',
        );
        expect(
          prefs.getString(FnthinkDeliveryLinkStore.prefsKey),
          contains('m_1'),
          reason: '映射那一本一个字节都不许被结清改掉 —— 这就是不再丢映射的原因',
        );
      });

      test('重新 link 之后再结清 ⇒ 映射清掉（结清时刻不许沿用旧的）', () async {
        // 注入时钟：两本账的先后是**毫秒**时刻判的，走墙钟时这条守卫时绿时红。
        var clock = 1000;
        final store = FnthinkDeliveryLinkStore(nowMs: () => clock);
        await store.link(messageId: 'm_1', recordId: 'rec_1'); // at=1000
        clock = 2000;
        await store.forgetRecordId('m_1'); // settled=2000
        clock = 3000;
        await store.link(messageId: 'm_1', recordId: 'rec_1'); // at=3000
        clock = 4000;
        await store.forgetRecordId('m_1'); // settled=4000
        expect(
          await store.peekRecordId('m_1'),
          isNull,
          reason:
              '第二次结清若沿用旧时刻（"已经结清过就短路"），2000 < 3000 '
              '⇒ 映射复活，而那一格其实已经结清过了',
        );
      });

      test('旧设备（只有映射本、没有结清本）行为与过去一致（零迁移）', () async {
        SharedPreferences.setMockInitialValues({
          FnthinkDeliveryLinkStore.prefsKey:
              '[{"m":"m_legacy","r":"rec_legacy","t":1780000000000}]',
        });
        final store = FnthinkDeliveryLinkStore();

        expect(
          await store.peekRecordId('m_legacy'),
          'rec_legacy',
          reason: '存量映射读得到 ⇒ 升级不会把在途消息的映射清掉',
        );
        await store.forgetRecordId('m_legacy');
        expect(await store.peekRecordId('m_legacy'), isNull);
      });
    });
  });

  group('回执 → 送达格（纯函数）', () {
    final key = channelDeliveryKey(kFnthinkChannelSlug);

    test('delivered / displayed 各落**各自那一格**；expired / dropped 落失败', () {
      // P2-1：这两个词不再合并 —— 合并之后发送端看不出"进了收件表但没弹出来"
      // 与"用户真的看见了"的区别。
      for (final receipt in const ['delivered', 'displayed']) {
        final next = applyFnthinkReceiptToDelivery(<String, dynamic>{
          key: {'status': 'queued'},
        }, receipt);
        expect(next?[key]['status'], receipt, reason: receipt);
      }
      for (final receipt in const ['expired', 'dropped']) {
        final next = applyFnthinkReceiptToDelivery(<String, dynamic>{
          key: {'status': 'queued'},
        }, receipt);
        expect(next?[key]['status'], 'failed', reason: receipt);
      }
    });

    test('P2-1 后到的 delivered 不许把 displayed 降级（反过来可以覆盖）', () {
      // 回执会乱序：先到 displayed、后到 delivered。后者只说明"进了表"，
      // 拿它覆盖是在对用户改口（"你看见了"→"只是收下了"）。
      expect(
        applyFnthinkReceiptToDelivery(<String, dynamic>{
          key: {'status': peerDisplayedStatus},
        }, 'delivered'),
        isNull,
        reason: '更强的那个已经在了，弱的不许覆盖',
      );
      final upgraded = applyFnthinkReceiptToDelivery(<String, dynamic>{
        key: {'status': peerDeliveredStatus},
      }, 'displayed');
      expect(
        upgraded?[key]['status'],
        peerDisplayedStatus,
        reason: '反过来是升级：先到「进了表」、后到「用户看见了」',
      );
    });

    test('非终态回执不改那一格（宁可不说，也不把"还在路上"写成失败）', () {
      for (final receipt in const ['waiting_online', 'queued', '', 'unknown']) {
        expect(
          applyFnthinkReceiptToDelivery(<String, dynamic>{
            key: {'status': 'queued'},
          }, receipt),
          isNull,
          reason: receipt,
        );
      }
    });

    test('一台设备取走就够了：后到的失败回执不许把「已送达」降级', () {
      final next = applyFnthinkReceiptToDelivery(<String, dynamic>{
        key: {'status': peerDeliveredStatus},
      }, 'expired');
      expect(next, isNull, reason: '多目标里一台成一台败是常态；把已送达改成失败＝对用户撒一次谎');
    });

    test('别的通道那一格与 viaBackup 标记都留着', () {
      final next = applyFnthinkReceiptToDelivery(<String, dynamic>{
        'chan:webhook': {'status': 'success'},
        key: {'status': 'queued', 'viaBackup': true},
      }, 'delivered');
      expect(next?['chan:webhook'], {'status': 'success'});
      expect(next?[key]['viaBackup'], true, reason: '这一发确实走了备用 ⇒ 回执不许把它抹掉');
    });
  });

  group('落库那一路（映射 → 记录 id → delivery_info）', () {
    final helper = DatabaseHelper();
    late final String dbPath;

    setUpAll(() async {
      dbPath = join(await getDatabasesPath(), 'fnthink_delivery_link_test.db');
    });

    tearDownAll(() async {
      helper.debugDatabase = null;
      if (await databaseFactory.databaseExists(dbPath)) {
        await databaseFactory.deleteDatabase(dbPath);
      }
    });

    Future<Database> freshDb() async {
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

    Future<String> insertRecord() async {
      final key = channelDeliveryKey(kFnthinkChannelSlug);
      await helper.insertNotification({
        'id': 'rec_1',
        'title': '标题',
        'content': '正文',
        'postTime': 1780000000000,
        'deliveryStatus': <String, dynamic>{
          key: {'status': 'queued', 'viaBackup': true},
        },
      });
      return key;
    }

    test('回执顺着映射改到本机那一行：状态、桶值、viaBackup 一起对', () async {
      await freshDb();
      final key = await insertRecord();
      await FnthinkDeliveryLinkStore().link(
        messageId: 'm_out',
        recordId: 'rec_1',
      );

      await applyFnthinkDeliveryReceipt('m_out', 'delivered');

      final row = await helper.getNotificationById('rec_1');
      final info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(info[key]['status'], peerDeliveredStatus);
      expect(info[key]['viaBackup'], true);
      expect(
        row['delivery_bucket'],
        deliveryBucketDelivered,
        reason:
            '只改 delivery_info 不重算桶值 ⇒ 历史页「已送达」那一档永远筛不到这一条 '
            '（写入咽喉里两列是同一次写的）',
      );
    });

    test('映射被取走之后，同一条回执再来一次什么都不改（幂等）', () async {
      await freshDb();
      await insertRecord();
      await FnthinkDeliveryLinkStore().link(
        messageId: 'm_out',
        recordId: 'rec_1',
      );

      await applyFnthinkDeliveryReceipt('m_out', 'delivered');
      await applyFnthinkDeliveryReceipt('m_out', 'expired');

      final row = await helper.getNotificationById('rec_1');
      final info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(
        info.values.single['status'],
        peerDeliveredStatus,
        reason: '后到的失败回执既没有映射、也不许把已送达降级',
      );
    });

    test('非终态回执不消耗映射：后到的 delivered 照样落得到那一行', () async {
      await freshDb();
      final key = await insertRecord();
      await FnthinkDeliveryLinkStore().link(
        messageId: 'm_out',
        recordId: 'rec_1',
      );

      await applyFnthinkDeliveryReceipt('m_out', 'waiting_online');
      var row = await helper.getNotificationById('rec_1');
      var info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(info[key]['status'], 'queued', reason: '还在路上 ⇒ 那一格不动');

      await applyFnthinkDeliveryReceipt('m_out', 'delivered');
      row = await helper.getNotificationById('rec_1');
      info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(
        info[key]['status'],
        peerDeliveredStatus,
        reason:
            '取映射是消耗性的 ⇒ 若在判词之前取走，非终态那一条会把映射用掉，'
            '同一 messageId 后面真正的 delivered 就永远对不上本地那一行',
      );
    });

    test('回执先到、转发结局后到 ⇒ 已送达不许被 queued 降级', () async {
      await freshDb();
      final key = await insertRecord();
      await FnthinkDeliveryLinkStore().link(
        messageId: 'm_out',
        recordId: 'rec_1',
      );
      // 收货循环（另一个 author）先拿到回执。
      await applyFnthinkDeliveryReceipt('m_out', 'delivered');
      // 后台转发轮此时才写完这一条的结局（多目标时两件事会并行）。
      await fnthinkDefaultRecordFanoutOutcome(
        'rec_1',
        const FnthinkFanoutOutcome(sent: 1, failed: 0),
      );

      final row = await helper.getNotificationById('rec_1');
      final info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(
        info[key]['status'],
        peerDeliveredStatus,
        reason:
            '转发结局那一笔是后到的：它对这一格的了解比回执旧 ⇒ '
            '拿 queued 覆盖 delivered，用户会看到已经取走的记录退回「待目标设备上线」',
      );
    });

    test('回执 displayed 先到、转发结局后到 ⇒ 已展示同样不许被 queued 降级', () async {
      await freshDb();
      final key = await insertRecord();
      await FnthinkDeliveryLinkStore().link(
        messageId: 'm_out',
        recordId: 'rec_1',
      );
      // 目标设备秒收并显示，收货循环先拿到 displayed 回执。
      await applyFnthinkDeliveryReceipt('m_out', 'displayed');
      // 后台转发轮此时才写完这一条的结局（旧判据只认 delivered，这里会被覆盖成 queued）。
      await fnthinkDefaultRecordFanoutOutcome(
        'rec_1',
        const FnthinkFanoutOutcome(sent: 1, failed: 0),
      );

      final row = await helper.getNotificationById('rec_1');
      final info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(
        info[key]['status'],
        peerDisplayedStatus,
        reason:
            'displayed 是比 delivered 更强的对端终态：后到的 queued 把它覆盖，'
            '用户会看到已经显示过的记录退回「待目标设备上线」且回执已被消费无法自愈',
      );
    });

    test('找不到映射 / 记录已被删 ⇒ 不抛，静默收手', () async {
      await freshDb();
      await insertRecord();

      await applyFnthinkDeliveryReceipt('m_unknown', 'delivered');

      final row = await helper.getNotificationById('rec_1');
      final info = jsonDecode(row!['delivery_info'] as String) as Map;
      expect(info.values.single['status'], 'queued', reason: '没有映射就不该改任何人的那一格');
    });

    // ── P1-4：映射「先消费再写」改为「写成功才删」 ──────────────────────────
    group('P1-4 映射在 DB 写成功之后才删', () {
      final key = channelDeliveryKey(kFnthinkChannelSlug);

      test('DB 写失败 ⇒ 映射仍在，下一轮同一条回执还能把状态补上', () async {
        await freshDb();
        await insertRecord();
        await FnthinkDeliveryLinkStore().link(
          messageId: 'm_out',
          recordId: 'rec_1',
        );

        // 让那一发 update 抛：把库关掉，`_write` 里那一步就会失败（真实故障形状之一）。
        final db = helper.debugDatabase!;
        await db.close();
        await applyFnthinkDeliveryReceipt('m_out', 'delivered');

        // 映射还在 —— 这就是 P1-4 的整个要点（原来这里已经没了）。
        expect(
          await FnthinkDeliveryLinkStore().peekRecordId('m_out'),
          'rec_1',
          reason: '先消费再写 ⇒ DB 一失败映射就没了，那条回执永远改不动历史那一行',
        );

        // 故障解除，同一条回执再来一次 ⇒ 那一格终于翻过去。
        final reopened = await databaseFactory.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(version: DatabaseHelper.dbVersion),
        );
        helper.debugDatabase = reopened;
        addTearDown(() async {
          helper.debugDatabase = null;
          await reopened.close();
        });
        await applyFnthinkDeliveryReceipt('m_out', 'delivered');
        final row = await helper.getNotificationById('rec_1');
        final info = jsonDecode(row!['delivery_info'] as String) as Map;
        expect(info[key]['status'], peerDeliveredStatus);
        // 写成功之后映射才消失。
        expect(await FnthinkDeliveryLinkStore().peekRecordId('m_out'), isNull);
      });

      test('写成功之后映射消失 ⇒ 同一条回执再来一次是幂等的', () async {
        await freshDb();
        await insertRecord();
        await FnthinkDeliveryLinkStore().link(
          messageId: 'm_out',
          recordId: 'rec_1',
        );

        await applyFnthinkDeliveryReceipt('m_out', 'delivered');
        expect(await FnthinkDeliveryLinkStore().peekRecordId('m_out'), isNull);
        await applyFnthinkDeliveryReceipt('m_out', 'delivered');
        final row = await helper.getNotificationById('rec_1');
        final info = jsonDecode(row!['delivery_info'] as String) as Map;
        expect(info[key]['status'], peerDeliveredStatus);
      });

      test('记录已被删 ⇒ 映射也清掉（它已经对不上任何一行了）', () async {
        await freshDb();
        await insertRecord();
        await FnthinkDeliveryLinkStore().link(
          messageId: 'm_out',
          recordId: 'rec_gone',
        );

        await applyFnthinkDeliveryReceipt('m_out', 'delivered');
        expect(
          await FnthinkDeliveryLinkStore().peekRecordId('m_out'),
          isNull,
          reason: '目标行不在时留着映射只会让每次回执都白读一遍',
        );
      });

      test('那一格已经是终态 ⇒ 映射也清掉（重复回执不该永久占着一条映射）', () async {
        await freshDb();
        await insertRecord();
        await FnthinkDeliveryLinkStore().link(
          messageId: 'm_out',
          recordId: 'rec_1',
        );
        // 先落一次，让那一格变成"已送达"；再手动把映射放回去模拟"重复回执 + 映射仍在"。
        await applyFnthinkDeliveryReceipt('m_out', 'delivered');
        await FnthinkDeliveryLinkStore().link(
          messageId: 'm_out',
          recordId: 'rec_1',
        );

        await applyFnthinkDeliveryReceipt('m_out', 'delivered');
        expect(await FnthinkDeliveryLinkStore().peekRecordId('m_out'), isNull);
      });
    });
  });
}
