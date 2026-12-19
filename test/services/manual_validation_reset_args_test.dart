import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:notice_transmit/models/email_channel.dart';
import 'package:notice_transmit/services/app_channel_service.dart';
import 'package:notice_transmit/services/channel_config_codec.dart';
import 'package:notice_transmit/services/email_service.dart';
import 'package:notice_transmit/services/webhook_service.dart';

/// R374：四族手动验证入口把通道归属 `channelId` 带进测试/探测载荷；
/// 未保存且没有 id 的草稿不带，避免原生误清别的通道。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('探针目标都带 channelId', () {
    test('webhook probeTargets → probeChannelHealth', () async {
      final service = WebhookService(
        store: _WebhookStore([
          {
            'id': 'w1',
            'name': 'W',
            'url': 'https://example.com/hook',
            'enabled': 1,
            'type': 'auto',
          },
        ]),
      );
      await service.loadChannels();
      final target = service.probeTargets.single;
      expect(target.method, 'probeChannelHealth');
      expect(target.args['url'], 'https://example.com/hook');
      expect(target.args['channelId'], 'w1');
    });

    test('app probeTargets → appProbePayload 带 channelId', () async {
      final service = AppChannelService(
        store: _AppStore([
          {
            'id': 'app-1',
            'name': 'A',
            'type': 'wecom_app',
            'base_url': 'https://qyapi.weixin.qq.com',
            'secret': 's',
            'enabled': 1,
          },
        ]),
      );
      await service.loadChannels();
      final target = service.probeTargets.single;
      expect(target.method, 'probeAppChannelToken');
      expect(target.args['channelId'], 'app-1');
    });

    test('email probeTargetsFor → verifySmtp 带 channelId', () {
      final service = EmailService(store: _EmailStore());
      final c = _email('em-1');
      final target = service.probeTargetsFor([c]).single;
      expect(target.method, 'verifySmtp');
      expect(target.args['channelId'], 'em-1');
    });
  });

  test('EmailService.testEmail 载荷带 channelId，旧字段一个不少', () async {
    const channelName = 'com.fnthink.notice/notification';
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(channelName), (
          call,
        ) async {
          calls.add(call);
          if (call.method == 'testEmail') {
            return {'success': true, 'message': '已送达'};
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel(channelName), null),
    );

    final service = EmailService(store: _EmailStore());
    final result = await service.testEmail(_email('em-1'));
    expect(result?['success'], isTrue);
    final call = calls.firstWhere((c) => c.method == 'testEmail');
    final args = Map<String, dynamic>.from(call.arguments as Map);
    expect(args['channelId'], 'em-1');
    expect(args['smtpHost'], 'smtp.example.com');
    expect(args['password'], 'pw');
  });

  group('未保存草稿没有 id 时绝不带 channelId', () {
    test('appProbePayload 无 id 时省略 channelId', () {
      final withId = ChannelConfigCodec.appProbePayload({
        'id': 'app-1',
        'appType': 'wecom_app',
        'baseUrl': 'https://example.com',
      });
      expect(withId['channelId'], 'app-1');

      final draft = ChannelConfigCodec.appProbePayload({
        'id': '',
        'appType': 'wecom_app',
        'baseUrl': 'https://example.com',
      });
      expect(draft.containsKey('channelId'), isFalse);
    });

    test('EmailService.testEmail 空 id 不带 channelId', () async {
      const channelName = 'com.fnthink.notice/notification';
      Map<Object?, Object?>? seen;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel(channelName), (
            call,
          ) async {
            if (call.method == 'testEmail') {
              seen = call.arguments as Map<Object?, Object?>;
              return {'success': false, 'message': 'no'};
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel(channelName), null),
      );
      final service = EmailService(store: _EmailStore());
      await service.testEmail(_email(''));
      expect(seen, isNotNull);
      expect(seen!.containsKey('channelId'), isFalse);
    });
  });
}

EmailChannel _email(String id) => EmailChannel(
  id: id,
  name: 'E',
  smtpHost: 'smtp.example.com',
  smtpPort: 465,
  username: 'u',
  password: 'pw',
  fromEmail: 'from@example.com',
  toEmail: 'to@example.com',
);

class _WebhookStore implements WebhookChannelStore {
  _WebhookStore(this.rows);
  List<Map<String, dynamic>> rows;
  @override
  Future<List<Map<String, dynamic>>> getWebhookChannels() async => rows;
  @override
  Future<void> saveWebhookChannels(List<Map<String, dynamic>> channels) async {
    rows = channels;
  }
}

class _AppStore implements AppChannelStore {
  _AppStore(this.rows);
  List<Map<String, dynamic>> rows;
  @override
  Future<List<Map<String, dynamic>>> getAppChannels() async => rows;
  @override
  Future<void> saveAppChannels(List<Map<String, dynamic>> channels) async {
    rows = channels;
  }
}

class _EmailStore implements EmailChannelStore {
  @override
  Future<List<Map<String, dynamic>>> getEmailChannels() async => [];
  @override
  Future<void> saveEmailChannels(List<Map<String, dynamic>> channels) async {}
}
