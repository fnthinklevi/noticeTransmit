import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/models/fnthink_channel.dart';
import 'package:notice_transmit/services/channel_health_store.dart';
import 'package:notice_transmit/services/fnthink_channel_probe.dart';
import 'package:notice_transmit/services/fnthink_channel_service.dart';

/// R374：幻念非侵入探针是纯 Dart 发出的；探到「通」时由 Dart 回调原生
/// `clearChannelFailures`，按 `fnthink:<id>` 清连续失败计数；不通/异常不清。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channelName = 'com.fnthink.notice/notification';
  late List<MethodCall> calls;

  setUp(() async {
    await GetIt.instance.reset();
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(channelName), (
          call,
        ) async {
          if (call.method == 'clearChannelFailures') {
            calls.add(call);
            return true;
          }
          return null;
        });
    final health = ChannelHealthStore();
    await health.load();
    GetIt.instance.registerSingleton<ChannelHealthStore>(health);
    final service = FnthinkChannelService();
    service.cachedChannels = [
      const FnthinkChannel(
        id: 'fc_1',
        name: '孩子的手机',
        target: '8KMNPQRSTVWX999777',
        createdAt: 1,
        updatedAt: 1,
      ),
    ];
    GetIt.instance.registerSingleton<FnthinkChannelService>(service);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(channelName), null);
    await GetIt.instance.reset();
  });

  test('探针 ready:true ⇒ 按 fnthink:fc_1 回调原生清零', () async {
    final n = await probeFnthinkChannels(
      force: true,
      call: ({required peer}) async =>
          const FnthinkProbeResult(status: FnthinkPollStatus.ok, ready: true),
    );
    expect(n, 1);
    expect(calls, hasLength(1));
    expect(calls.single.method, 'clearChannelFailures');
    expect(calls.single.arguments, {'family': 'fnthink', 'channelId': 'fc_1'});
  });

  test('探针 ready:false ⇒ 不清零', () async {
    final n = await probeFnthinkChannels(
      force: true,
      call: ({required peer}) async =>
          const FnthinkProbeResult(status: FnthinkPollStatus.ok, ready: false),
    );
    expect(n, 1);
    expect(calls, isEmpty);
  });

  test('没有结论（重试耗尽）⇒ 按不通记，不清零', () async {
    final n = await probeFnthinkChannels(
      force: true,
      call: ({required peer}) async =>
          const FnthinkProbeResult(status: FnthinkPollStatus.transportError),
    );
    expect(n, 1);
    expect(calls, isEmpty);
  });
}
