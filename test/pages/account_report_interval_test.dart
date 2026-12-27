import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notice_transmit/models/device_snapshot.dart';
import 'package:notice_transmit/pages/account_page.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_credential_store.dart';
import 'package:notice_transmit/widgets/app_root.dart';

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
      code ??= FnthinkAddressCode.generate(_contract, random: Random(9));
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String contractText;
  late FnthinkContract contract;
  late FnthinkContractLoader loader;

  setUpAll(() {
    contractText = File('server/protocol/fnthink-v1.json').readAsStringSync();
    contract = FnthinkContract.parse(contractText);
    loader = FnthinkContractLoader(readAsset: (_) async => contractText);
  });

  Future<void> pumpBound(WidgetTester tester, String locale) async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(contract);
    final patchBodies = <Map<String, Object?>>[];
    var statusPosts = 0;
    var serverInterval = 120;

    final service = FnthinkAccountService(
      store: store,
      contracts: loader,
      credentialsBuilder: () async => creds,
      snapshotReader: () async => const DeviceSnapshot(
        model: 'Pixel 9',
        brand: 'Google',
        osVersion: 'Android 16',
        sdkInt: 36,
        network: 'wifi',
        batteryLevel: 88,
        capturedAtMs: 1766731200000,
      ),
      signer: (_) async => 'sig',
      client: MockClient((req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        if (req.url.path == '/api/account/login') {
          return _json(
            {
              'ok': true,
              'account': {
                'id': '00000000-0000-4000-8000-000000000042',
                'username': 'alice',
                'email': 'alice@example.test',
                'emailVerifiedAt': 1700000000000,
                'totpEnabled': false,
                'createdAt': 1700000000000,
                'updatedAt': 1700000000000,
              },
            },
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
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
                'reportIntervalSec': serverInterval,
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
              'statusVisible': true,
              'sameAccountL1': false,
              'archiveEnabled': false,
              'reportIntervalSec': serverInterval,
              'role': 'owner',
              'boundAt': 1700000000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          statusPosts += 1;
          return _json({
            'ok': true,
            'stored': true,
            'reportIntervalSec': serverInterval,
          });
        }
        if (req.url.path.endsWith('/report-interval') &&
            req.method == 'PATCH') {
          patchBodies.add(body);
          serverInterval = body['reportIntervalSec'] as int;
          return _json({
            'ok': true,
            'addressCode': req.url.pathSegments[3],
            'reportIntervalSec': serverInterval,
          });
        }
        return _json({'ok': true});
      }),
    );

    await creds.ensureAddressCode();
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    await service.bindDevice(
      addressCodeInput: creds.code!.value,
      alias: '',
      statusVisible: true,
    );

    tester.view.physicalSize = const Size(1080, 5200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      AppRoot(
        locale: Locale(locale),
        dark: false,
        home: AccountPage(service: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('account-report-interval-input')),
      findsOneWidget,
    );

    // 初始 120 秒按整分钟展示成 2 分钟
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('account-report-interval-input')),
          )
          .controller!
          .text,
      '2',
    );

    // 切到秒单位后数值自动换算为 120
    await tester.tap(find.text(locale == 'zh' ? '秒' : 'sec').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('account-report-interval-input')),
          )
          .controller!
          .text,
      '120',
    );

    // 保存 45 秒
    await tester.enterText(
      find.byKey(const ValueKey('account-report-interval-input')),
      '45',
    );
    await tester.tap(
      find.byKey(const ValueKey('account-report-interval-save')),
    );
    await tester.pumpAndSettle();
    expect(patchBodies.last, {'reportIntervalSec': 45});
    expect(
      find.text(
        locale == 'zh' ? '上报频率已保存并生效' : 'Report interval saved and applied',
      ),
      findsOneWidget,
    );

    // 越界 10 秒本地拦截不发 PATCH
    await tester.enterText(
      find.byKey(const ValueKey('account-report-interval-input')),
      '10',
    );
    await tester.tap(
      find.byKey(const ValueKey('account-report-interval-save')),
    );
    await tester.pumpAndSettle();
    expect(patchBodies, hasLength(1));
    expect(
      find.text(
        locale == 'zh'
            ? '上报间隔需为 30 到 3600 秒之间的整数'
            : 'Report interval must be an integer between 30 and 3600 seconds',
      ),
      findsOneWidget,
    );

    // 立即上报按钮触发一次状态上报
    final before = statusPosts;
    await tester.tap(find.byKey(const ValueKey('account-report-now-button')));
    await tester.pumpAndSettle();
    expect(statusPosts, before + 1);
    expect(
      find.text(locale == 'zh' ? '已立即上报一次设备状态' : 'Device status reported now'),
      findsOneWidget,
    );
  }

  testWidgets('已绑定卡片：上报频率自定义、单位切换、越界拦截与立即上报（中文）', (tester) async {
    await pumpBound(tester, 'zh');
  });

  testWidgets('已绑定卡片：上报频率与立即上报英文文案（英文）', (tester) async {
    await pumpBound(tester, 'en');
  });
}
