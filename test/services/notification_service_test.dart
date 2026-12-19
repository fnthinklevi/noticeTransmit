import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/database/database_helper.dart'
    show DatabaseHelper, WebhookChannelStore;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:notice_transmit/services/notification_service.dart';
import 'package:notice_transmit/services/webhook_service.dart';

import '../test_setup.dart';

/// 伪 Webhook 存储：纯 Dart 测试中 sqflite_sqlcipher 平台通道不可用，
/// 注入内存实现避免测试直接访问加密数据库。
class _FakeWebhookStore implements WebhookChannelStore {
  List<Map<String, dynamic>> rows = [];

  @override
  Future<List<Map<String, dynamic>>> getWebhookChannels() async => rows;

  @override
  Future<void> saveWebhookChannels(List<Map<String, dynamic>> channels) async {
    rows = channels;
  }
}

/// NotificationService 送达回传逻辑单元测试。
///
/// 模拟 Kotlin 端短信/电话链路通过 onDeliveryResult 回传的送达结果，
/// 验证首页推送记录逐条送达状态（pending → success/failed）正确生效：
/// - 短信链路：SmsReceiver.onResult → DeliveryNotifier.notify → onDeliveryResult
/// - 电话链路：PhoneCallReceiver.onResult → DeliveryNotifier.notify → onDeliveryResult
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initTestDatabase();

  group('NotificationService – 短信/电话送达回传', () {
    late NotificationService service;

    setUp(() {
      service = NotificationService();
    });

    Map<String, dynamic> smsRecord({String id = 'sms_1700000000000_12345'}) {
      return {
        'id': id,
        'type': 'sms',
        'title': '验证码',
        'content': '您的验证码是 123456',
        'packageName': 'com.android.mms',
        'appName': '短信',
        'postTime': 1700000000000,
        'time': '2024-01-01 12:00:00',
      };
    }

    Map<String, dynamic> callRecord({
      String id = 'call_call_incoming_1700000000000_999',
    }) {
      return {
        'id': id,
        'type': 'call_incoming',
        'title': '来电',
        'content': '未知来电',
        'packageName': 'com.android.dialer',
        'appName': '电话',
        'postTime': 1700000000000,
        'time': '2024-01-01 12:00:00',
      };
    }

    test('短信送达成功：SUCCESS 回传 → 企业微信通道状态更新为 success', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'WECHAT_WORK',
        'SUCCESS',
        'ok',
      );

      final delivery = service.records.first.deliveryStatus['chan:wechat_work'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'success');
      expect(delivery['message'], 'ok');
    });

    test('幻念入队：QUEUED 回传 → queued（不是 failed，也不是 pending）', () async {
      service.addRecord(smsRecord());
      await service.updateDelivery(
        'sms_1700000000000_12345',
        'fnthink',
        'QUEUED',
        'queued: 1 target(s)',
      );
      final delivery = service.records.first.deliveryStatus['chan:fnthink'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'queued');
    });

    test('主备路由未选中回传：BACKUP_DISABLED → backup_disabled（不是 failed）', () async {
      const id = 'sms_1700000000001_backup';
      service.addRecord(smsRecord(id: id));
      await service.updateDelivery(id, 'FEISHU', 'BACKUP_DISABLED', '');
      final delivery = service.records.first.deliveryStatus['chan:feishu'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'backup_disabled');
    });

    test('幻念端点回执：DELIVERED 回传 → delivered（不是 failed）', () async {
      service.addRecord(smsRecord());
      await service.updateDelivery(
        'sms_1700000000000_12345',
        'fnthink',
        'DELIVERED',
        'receipt: delivered',
      );
      final delivery = service.records.first.deliveryStatus['chan:fnthink'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'delivered');
      expect(delivery['message'], 'receipt: delivered');
    });

    test('短信送达失败：HTTP_FAIL 回传 → 钉钉通道状态更新为 failed', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'DINGTALK',
        'HTTP_FAIL',
        'HTTP 502',
      );

      final delivery = service.records.first.deliveryStatus['chan:dingtalk'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'failed');
      expect(delivery['message'], 'HTTP 502');
    });

    test('电话送达失败：RATE_LIMITED 回传 → 飞书通道状态更新为 failed', () async {
      service.addRecord(callRecord());

      await service.updateDelivery(
        'call_call_incoming_1700000000000_999',
        'FEISHU',
        'RATE_LIMITED',
        '请求过于频繁，已被限流',
      );

      final delivery = service.records.first.deliveryStatus['chan:feishu'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'failed');
      expect(delivery['message'], '请求过于频繁，已被限流');
    });

    test('键映射正确：WECHAT_WORK 回传写的是 chan:wechat_work 而非通用键', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'WECHAT_WORK',
        'SUCCESS',
        '',
      );

      final status = service.records.first.deliveryStatus;
      expect(status.keys, contains('chan:wechat_work'));
      expect(status.keys, isNot(contains('chan:generic')));
    });

    test('未知 id 回传：不抛异常且记录送达状态无变化', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_unknown_id',
        'WECHAT_WORK',
        'SUCCESS',
        'ok',
      );

      expect(service.records.first.deliveryStatus, isEmpty);
    });

    test('空 id 回传：直接忽略', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery('', 'WECHAT_WORK', 'SUCCESS', 'ok');

      expect(service.records.first.deliveryStatus, isEmpty);
    });

    test('多条记录按 id 精确定位更新', () async {
      service.addRecord(smsRecord());
      service.addRecord(callRecord());

      await service.updateDelivery(
        'call_call_incoming_1700000000000_999',
        'DINGTALK',
        'SUCCESS',
        'ok',
      );

      final callStatus = service.records.first.deliveryStatus['chan:dingtalk'];
      expect(callStatus['status'], 'success');
      // 短信记录不受影响
      final smsStatus = service.records[1].deliveryStatus['chan:dingtalk'];
      expect(smsStatus, isNull);
    });
  });

  group('NotificationService – 暂停推送与手动补推', () {
    late NotificationService service;

    setUp(() async {
      // 注册一个带启用通道的 WebhookService，使 addRecord/pushRecordNow 能生成通道状态
      GetIt.instance.reset();
      final webhookService = WebhookService(store: _FakeWebhookStore());
      await webhookService.saveChannels([
        {
          'name': '企业微信',
          'url': 'https://qyapi.weixin.qq.com/cgi-bin/webhook/send?key=test',
          'channelType': 'wechatWork',
          'type': 'wechatWork',
          'enabled': true,
        },
      ]);
      GetIt.instance.registerLazySingleton<WebhookService>(
        () => webhookService,
      );
      service = NotificationService();
    });

    Map<String, dynamic> smsRecord({String id = 'sms_1700000000000_12345'}) {
      return {
        'id': id,
        'type': 'sms',
        'title': '验证码',
        'content': '您的验证码是 123456',
        'packageName': 'com.android.mms',
        'appName': '短信',
        'postTime': 1700000000000,
        'time': '2024-01-01 12:00:00',
      };
    }

    test('用户暂停推送：PAUSED 回传 → 通道状态更新为 paused', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'WECHAT_WORK',
        'PAUSED',
        'Push paused (skipped)',
      );

      final delivery = service.records.first.deliveryStatus['chan:wechat_work'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'paused');
      expect(delivery['message'], 'Push paused (skipped)');
    });

    test('邮件通道回传：EMAIL → 邮件标签更新为 success', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'EMAIL',
        'SUCCESS',
        '邮件发送成功',
      );

      final delivery = service.records.first.deliveryStatus['chan:email'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'success');
      expect(delivery['message'], '邮件发送成功');
    });

    test('现在推送：pushRecordNow 将 paused 状态重置为发送中(pending)', () async {
      service.addRecord(smsRecord());
      await service.updateDelivery(
        'sms_1700000000000_12345',
        'WECHAT_WORK',
        'PAUSED',
        'Push paused (skipped)',
      );
      expect(
        service.records.first.deliveryStatus['chan:wechat_work']['status'],
        'paused',
      );

      await service.pushRecordNow(service.records.first);

      final delivery = service.records.first.deliveryStatus['chan:wechat_work'];
      expect(delivery, isNotNull);
      expect(delivery['status'], 'pending');
      // paused 原因已被清除
      expect(delivery['message'], isEmpty);
    });
  });

  group('NotificationService – 黑白名单/应用过滤拦截回传', () {
    late NotificationService service;

    setUp(() async {
      GetIt.instance.reset();
      final webhookService = WebhookService(store: _FakeWebhookStore());
      await webhookService.saveChannels([
        {
          'name': '企业微信',
          'url': 'https://qyapi.weixin.qq.com/cgi-bin/webhook/send?key=test',
          'channelType': 'wechatWork',
          'type': 'wechatWork',
          'enabled': true,
        },
      ]);
      GetIt.instance.registerLazySingleton<WebhookService>(
        () => webhookService,
      );
      service = NotificationService();
    });

    Map<String, dynamic> smsRecord({String id = 'sms_1700000000000_12345'}) {
      return {
        'id': id,
        'type': 'sms',
        'title': '验证码',
        'content': '您的验证码是 123456',
        'packageName': 'com.android.mms',
        'appName': '短信',
        'postTime': 1700000000000,
        'time': '2024-01-01 12:00:00',
      };
    }

    test('应用过滤记录入库即 intercepted：不依赖 FILTER 回传，也不会先显示发送中', () async {
      final record = smsRecord()..['suppressSendReason'] = '应用过滤';
      await service.addRecord(record);

      final status = service.records.first.deliveryStatus;
      expect(status['chan:wechat_work']['status'], 'intercepted');
      expect(status['chan:wechat_work']['message'], '应用过滤');
    });

    test('按规则仅记录入库即 intercepted，理由随记录一起落库', () async {
      final record = smsRecord(id: 'sms_1700000000000_67890')
        ..['suppressSendReason'] = '按规则仅记录，未推送';
      await service.addRecord(record);

      final status = service.records.first.deliveryStatus;
      expect(status['chan:wechat_work']['status'], 'intercepted');
      expect(status['chan:wechat_work']['message'], '按规则仅记录，未推送');
    });

    test('亮屏不转发仍入库：各启用通道为 intercepted，原因「亮屏」', () async {
      final record = smsRecord(id: 'sms_1700000000000_11111')
        ..['suppressSendReason'] = '亮屏';
      await service.addRecord(record);

      final status = service.records.first.deliveryStatus;
      expect(status['chan:wechat_work']['status'], 'intercepted');
      expect(status['chan:wechat_work']['message'], '亮屏');
    });

    test('通知被拦截：FILTER 回传 → 真实通道置为 intercepted 并标注原因', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'FILTER',
        'BIZ_FAIL',
        '黑名单（命中: 验证码）',
      );

      final status = service.records.first.deliveryStatus;
      expect(status['chan:wechat_work']['status'], 'intercepted');
      expect(status['chan:wechat_work']['message'], '黑名单（命中: 验证码）');
      // 不再新开"过滤拦截"独立 key，避免真实通道停留"发送中"
      expect(status.keys, isNot(contains('chan:blocked')));
    });

    test('短信被拦截：SMS 回传 → 真实通道置为 intercepted 并标注原因', () async {
      service.addRecord(smsRecord());

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'SMS',
        'BIZ_FAIL',
        '应用过滤',
      );

      final status = service.records.first.deliveryStatus;
      expect(status['chan:wechat_work']['status'], 'intercepted');
      expect(status['chan:wechat_work']['message'], '应用过滤');
    });

    test('拦截回传落在其他通道状态之后：全部真实通道统一置为 intercepted', () async {
      service.addRecord(smsRecord());
      // 拦截前某一通道已有终态（罕见时序）——拦截应覆盖所有通道
      await service.updateDelivery(
        'sms_1700000000000_12345',
        'WECHAT_WORK',
        'SUCCESS',
        'ok',
      );
      expect(
        service.records.first.deliveryStatus['chan:wechat_work']['status'],
        'success',
      );

      await service.updateDelivery(
        'sms_1700000000000_12345',
        'FILTER',
        'BIZ_FAIL',
        '黑名单（命中: 验证码）',
      );

      expect(
        service.records.first.deliveryStatus['chan:wechat_work']['status'],
        'intercepted',
      );
    });

    test('无启用通道时拦截回传：兜底写入 chan:blocked 键且状态为 intercepted', () async {
      await GetIt.instance.reset();
      final bareService = NotificationService();
      bareService.addRecord(smsRecord());
      expect(bareService.records.first.deliveryStatus, isEmpty);

      await bareService.updateDelivery(
        'sms_1700000000000_12345',
        'FILTER',
        'BIZ_FAIL',
        '黑名单（命中: 验证码）',
      );

      final status = bareService.records.first.deliveryStatus;
      expect(status['chan:blocked']['status'], 'intercepted');
      expect(status['chan:blocked']['message'], '黑名单（命中: 验证码）');
    });

    test('拦截/暂停/主备未路由回传不落送达日志，真实失败仍落 failed', () async {
      final helper = DatabaseHelper();
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await helper.createSchemaForTest(db);
      helper.debugDatabase = db;
      addTearDown(() async {
        helper.debugDatabase = null;
        await db.close();
      });
      const id = 'sms_1700000000000_filter_log';
      service.addRecord(smsRecord(id: id));

      await service.updateDelivery(id, 'FILTER', 'BIZ_FAIL', '黑名单（命中: 验证码）');
      await service.updateDelivery(id, 'SMS', 'BIZ_FAIL', '应用过滤');
      await service.updateDelivery(id, 'EMAIL', 'PAUSED', '用户暂停推送');
      await service.updateDelivery(id, 'FEISHU', 'BACKUP_DISABLED', '');
      await service.updateDelivery(id, 'DINGTALK', 'NOT_ROUTED', '');

      expect(
        await db.query('webhook_delivery_log'),
        isEmpty,
        reason: '规则拦截 / 暂停 / 主备未路由都没实际发送，不能落成失败日志',
      );

      await service.updateDelivery(
        id,
        'WECHAT_WORK',
        'HTTP_FAIL',
        'HTTP 502',
        httpCode: 502,
      );
      final logs = await db.query('webhook_delivery_log');
      expect(logs, hasLength(1));
      expect(logs.single['tag'], 'chan:wechat_work');
      expect(logs.single['status'], 'failed');
    });

    // ⚠ 存量迁移那条用例挪去了 test/services/history_paging_service_test.dart ——
    //   T133 量级① 迁移改为 DB 驱动（内存镜像退役），它需要真库台架才能种老形状、
    //   从 DB 读回修复结果；本文件没有 debugDatabase 台架（其余用例都是内存语义）。
  });
}
