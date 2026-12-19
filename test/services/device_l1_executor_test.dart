import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/models/device_snapshot.dart';
import 'package:notice_transmit/services/fnthink_l1_actions.dart';
import 'package:notice_transmit/services/fnthink_remote_executors.dart';

void main() {
  const snapshot = DeviceSnapshot(
    model: 'Pixel 9 Pro',
    brand: 'Google',
    manufacturer: 'Google',
    osVersion: '16',
    sdkInt: 36,
    network: 'wifi',
    networkValidated: true,
    networkMetered: false,
    networkDownKbps: 15000,
    networkUpKbps: 3000,
    cellularSignalDbm: -75,
    cellularSignalLevel: 3,
    wifiRssiDbm: -58,
    batteryLevel: 85,
    batteryCharging: true,
    batteryChargingState: 'charging',
    batteryTemperatureC: 31.5,
    storageTotalMb: 102400,
    storageFreeMb: 51200,
    memoryTotalMb: 8192,
    memoryAvailableMb: 4096,
    brightnessPercent: 60,
    brightnessMode: 'auto',
    uptimeSeconds: 7200,
    capturedAtMs: 1752205200000,
  );

  Map<String, dynamic> decode(FnthinkL1Result result) {
    expect(result.ok, isTrue, reason: result.reason);
    return jsonDecode(result.payload!) as Map<String, dynamic>;
  }

  group('DeviceL1Executor', () {
    final executor = DeviceL1Executor(readSnapshot: () async => snapshot);

    test('battery:get 只回电量与充电状态', () async {
      final body = decode(await executor.queryBattery());
      expect(body['batteryLevel'], 85);
      expect(body['batteryCharging'], isTrue);
      expect(body['batteryChargingState'], 'charging');
      expect(body['capturedAtMs'], 1752205200000);
      expect(body.keys.toSet(), {
        'batteryLevel',
        'batteryCharging',
        'batteryChargingState',
        'capturedAtMs',
      });
    });

    test('temperature:get 只回电池温度', () async {
      final body = decode(await executor.queryTemperature());
      expect(body['batteryTemperatureC'], 31.5);
      expect(body.keys.toSet(), {'batteryTemperatureC', 'capturedAtMs'});
    });

    test('signal:get 只回网络类型与信号读数', () async {
      final body = decode(await executor.querySignal());
      expect(body['network'], 'wifi');
      expect(body['cellularSignalDbm'], -75);
      expect(body['cellularSignalLevel'], 3);
      expect(body['wifiRssiDbm'], -58);
      expect(body.keys.toSet(), {
        'network',
        'cellularSignalDbm',
        'cellularSignalLevel',
        'wifiRssiDbm',
        'capturedAtMs',
      });
    });

    test('network:get 只回网络连通/计费/带宽', () async {
      final body = decode(await executor.queryNetwork());
      expect(body['network'], 'wifi');
      expect(body['networkValidated'], isTrue);
      expect(body['networkMetered'], isFalse);
      expect(body['networkDownKbps'], 15000);
      expect(body['networkUpKbps'], 3000);
      expect(body.keys.toSet(), {
        'network',
        'networkValidated',
        'networkMetered',
        'networkDownKbps',
        'networkUpKbps',
        'capturedAtMs',
      });
    });

    test('device:info 只回设备与亮度/运行时长信息', () async {
      final body = decode(await executor.queryDeviceInfo());
      expect(body['model'], 'Pixel 9 Pro');
      expect(body['brand'], 'Google');
      expect(body['manufacturer'], 'Google');
      expect(body['osVersion'], '16');
      expect(body['sdkInt'], 36);
      expect(body['uptimeSeconds'], 7200);
      expect(body['brightnessPercent'], 60);
      expect(body['brightnessMode'], 'auto');
      expect(body.keys.toSet(), {
        'model',
        'brand',
        'manufacturer',
        'osVersion',
        'sdkInt',
        'uptimeSeconds',
        'brightnessPercent',
        'brightnessMode',
        'capturedAtMs',
      });
    });

    test('storage:get 只回存储与内存信息', () async {
      final body = decode(await executor.queryStorage());
      expect(body['storageTotalMb'], 102400);
      expect(body['storageFreeMb'], 51200);
      expect(body['memoryTotalMb'], 8192);
      expect(body['memoryAvailableMb'], 4096);
      expect(body.keys.toSet(), {
        'storageTotalMb',
        'storageFreeMb',
        'memoryTotalMb',
        'memoryAvailableMb',
        'capturedAtMs',
      });
    });

    test('快照缺失/读快照抛异常 ⇒ report-failed', () async {
      for (final executor in [
        DeviceL1Executor(readSnapshot: () async => null),
        DeviceL1Executor(readSnapshot: () async => throw StateError('boom')),
      ]) {
        for (final result in [
          await executor.queryBattery(),
          await executor.queryTemperature(),
          await executor.querySignal(),
          await executor.queryNetwork(),
          await executor.queryDeviceInfo(),
          await executor.queryStorage(),
        ]) {
          expect(result.ok, isFalse);
          expect(result.reason, 'report-failed');
        }
      }
    });

    test('快照读不到的字段不写进回传载荷（不伪造 0）', () async {
      final empty = DeviceL1Executor(
        readSnapshot: () async => const DeviceSnapshot(),
      );
      final body = decode(await empty.querySignal());
      expect(body, isEmpty);
    });
  });
}
