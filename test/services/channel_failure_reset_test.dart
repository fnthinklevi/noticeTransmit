import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/channel_failure_reset.dart';

/// R374：幻念探针/设备档测试成功后回调原生按 `family:id` 清连续失败计数。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/channel_failure_reset');
  late List<MethodCall> calls;
  bool result = true;
  bool throwOnCall = false;

  setUp(() {
    calls = <MethodCall>[];
    result = true;
    throwOnCall = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (throwOnCall) throw MissingPluginException('no handler');
          return result;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('按 family:id 发 clearChannelFailures 并透传原生布尔', () async {
    final ok = await resetNativeChannelFailures(
      'fnthink',
      'fc_1',
      channel: channel,
    );
    expect(ok, isTrue);
    expect(calls.single.method, 'clearChannelFailures');
    expect(calls.single.arguments, {'family': 'fnthink', 'channelId': 'fc_1'});
  });

  test('空 id / 空 family 不发调用（未保存的新配置不能误清别的通道）', () async {
    expect(
      await resetNativeChannelFailures('fnthink', null, channel: channel),
      isFalse,
    );
    expect(
      await resetNativeChannelFailures('fnthink', '  ', channel: channel),
      isFalse,
    );
    expect(
      await resetNativeChannelFailures('', 'fc_1', channel: channel),
      isFalse,
    );
    expect(calls, isEmpty);
  });

  test('原生拒绝 / 调用抛异常只回 false，不影响已经成功的测试结论', () async {
    result = false;
    expect(
      await resetNativeChannelFailures('fnthink', 'fc_1', channel: channel),
      isFalse,
    );

    throwOnCall = true;
    expect(
      await resetNativeChannelFailures('fnthink', 'fc_1', channel: channel),
      isFalse,
    );
  });

  test('空白 id 会先 trim 再发送', () async {
    await resetNativeChannelFailures(' fnthink ', ' fc_1 ', channel: channel);
    expect(calls.single.arguments, {'family': 'fnthink', 'channelId': 'fc_1'});
  });
}
