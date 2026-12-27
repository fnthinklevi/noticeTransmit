import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/models/device_snapshot.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_credential_store.dart';

class _MemoryStore implements FnthinkAccountStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _FakeCredentials extends FnthinkCredentialStore {
  _FakeCredentials(this._contract) : super(contract: _contract);

  final FnthinkContract _contract;
  FnthinkAddressCode? code;

  @override
  Future<FnthinkAddressCode?> storedAddressCode() async => code;

  @override
  Future<FnthinkAddressCode> ensureAddressCode() async =>
      code ??= FnthinkAddressCode.generate(_contract, random: Random(11));
}

http.Response _json(
  Object body, {
  int status = 200,
  Map<String, String>? headers,
}) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...?headers},
);

Map<String, Object?> _accountJson() => {
  'id': '00000000-0000-4000-8000-000000000042',
  'username': 'alice',
  'email': 'alice@example.test',
  'emailVerifiedAt': 1700000000000,
  'totpEnabled': false,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000000,
};

DeviceSnapshot _snapshot() => const DeviceSnapshot(
  model: 'Pixel 9',
  brand: 'Google',
  osVersion: 'Android 16',
  sdkInt: 36,
  network: 'wifi',
  batteryLevel: 80,
  capturedAtMs: 1766731200000,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FnthinkContract contract;
  late FnthinkContractLoader loader;

  setUpAll(() {
    final text = File('server/protocol/fnthink-v1.json').readAsStringSync();
    contract = FnthinkContract.parse(text);
    loader = FnthinkContractLoader(readAsset: (_) async => text);
  });

  test('validStatusReportIntervalSec 严格校验 30–3600 整数', () {
    expect(defaultStatusReportIntervalSec, 60);
    expect(validStatusReportIntervalSec(30), 30);
    expect(validStatusReportIntervalSec(60.0), 60);
    expect(validStatusReportIntervalSec(3600), 3600);
    expect(validStatusReportIntervalSec(29), isNull);
    expect(validStatusReportIntervalSec(3601), isNull);
    expect(validStatusReportIntervalSec(60.5), isNull);
    expect(validStatusReportIntervalSec('60'), isNull);
    expect(validStatusReportIntervalSec(null), isNull);
  });

  test('云端 setStatusReportInterval 与上报/轮询响应下发同步本地间隔与持久化', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(contract);
    final recorded = <Map<String, Object?>>[];
    var intervalOnServer = 60;

    final service = FnthinkAccountService(
      store: store,
      contracts: loader,
      credentialsBuilder: () async => creds,
      snapshotReader: () async => _snapshot(),
      signer: (_) async => 'sig',
      client: MockClient((req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/me') {
          return _json({'ok': true, 'account': _accountJson()});
        }
        if (req.url.path == '/api/account/devices' && req.method == 'GET') {
          return _json({
            'ok': true,
            'devices': [
              {
                'addressCode': creds.code?.value ?? '',
                'alias': '',
                'statusVisible': true,
                'sameAccountL1': false,
                'archiveEnabled': false,
                'reportIntervalSec': intervalOnServer,
                'role': 'owner',
                'boundAt': 1700000000000,
              },
            ],
          });
        }
        if (req.url.path == '/api/account/devices/bind') {
          return _json({
            'ok': true,
            'device': {
              'addressCode': body['addressCode'],
              'alias': body['alias'],
              'statusVisible': body['statusVisible'],
              'sameAccountL1': false,
              'archiveEnabled': false,
              'reportIntervalSec': intervalOnServer,
              'role': 'owner',
              'boundAt': 1700000000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          return _json({
            'ok': true,
            'stored': true,
            'reportIntervalSec': intervalOnServer,
          });
        }
        if (req.url.path.endsWith('/report-interval') &&
            req.method == 'PATCH') {
          recorded.add(body);
          final sec = body['reportIntervalSec'];
          if (sec is! int || sec < 30 || sec > 3600) {
            return _json({
              'ok': false,
              'error': 'invalid_report_interval',
            }, status: 400);
          }
          intervalOnServer = sec;
          return _json({
            'ok': true,
            'addressCode': req.url.pathSegments[3],
            'reportIntervalSec': sec,
          });
        }
        if (req.url.path == '/api/account/archive/status') {
          return _json({'ok': true, 'enabled': false});
        }
        return _json({'ok': true});
      }),
    );
    addTearDown(service.dispose);

    await creds.ensureAddressCode();
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final bound = await service.bindDevice(
      addressCodeInput: creds.code!.value,
      alias: '主力机',
      statusVisible: true,
    );
    expect(bound.reportIntervalSec, 60);
    expect(service.currentAutoReportIntervalSec, 60);
    expect(service.autoReportRunning, isTrue);

    // 本地越界直接拒绝且不发请求
    await expectLater(
      service.setStatusReportInterval(10),
      throwsA(
        isA<FnthinkAccountException>().having(
          (e) => e.code,
          'code',
          'invalid_report_interval',
        ),
      ),
    );
    expect(recorded, isEmpty);

    // 合法保存到云端并立即更新本地定时器周期与本地存储
    await service.setStatusReportInterval(90);
    expect(recorded, [
      {'reportIntervalSec': 90},
    ]);
    expect(service.binding!.reportIntervalSec, 90);
    expect(service.currentAutoReportIntervalSec, 90);
    expect(service.autoReportRunning, isTrue);
    final savedMap = jsonDecode(store.data['fnthink.account.binding']!) as Map;
    expect(savedMap['reportIntervalSec'], 90);

    // 旧版 JSON 没有 reportIntervalSec 字段时回退默认 60
    savedMap.remove('reportIntervalSec');
    final legacy = FnthinkAccountBinding.fromJson(savedMap);
    expect(legacy!.reportIntervalSec, 60);

    // 模拟网页端把云端改成 180 秒，手机下次状态上报响应里带回新间隔后本地同步
    intervalOnServer = 180;
    final report = await service.reportStatusNow();
    expect(report.sent, isTrue);
    expect(service.binding!.reportIntervalSec, 180);
    expect(service.currentAutoReportIntervalSec, 180);

    // 云端拒绝（例如权限被撤销）时不改本地间隔
    await expectLater(
      service.setStatusReportInterval(29),
      throwsA(isA<FnthinkAccountException>()),
    );
    expect(service.binding!.reportIntervalSec, 180);
  });
}
