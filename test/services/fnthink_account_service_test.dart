import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/models/device_snapshot.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_credential_store.dart';

const _uuidDefault = '00000000-0000-4000-8000-000000000042';
const _uuidCn = '00000000-0000-4000-8000-0000000000c1';
const _uuidGl = '00000000-0000-4000-8000-0000000000c2';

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
  _FakeCredentials(FnthinkContract contract, {this.code})
    : _contract = contract,
      super(contract: contract);

  final FnthinkContract _contract;
  FnthinkAddressCode? code;

  @override
  Future<FnthinkAddressCode?> storedAddressCode() async => code;

  @override
  Future<FnthinkAddressCode> ensureAddressCode() async =>
      code ??= FnthinkAddressCode.generate(_contract, random: Random(7));
}

class _RecordedRequest {
  _RecordedRequest(this.method, this.url, this.headers, this.body);
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final Map<String, Object?> body;
}

http.Response _json(
  Object body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

Map<String, Object?> _accountJson({
  String id = _uuidDefault,
  String username = 'alice',
  String email = 'alice@example.test',
  bool totpEnabled = false,
}) => {
  'id': id,
  'username': username,
  'email': email,
  'emailVerifiedAt': 1700000000000,
  'totpEnabled': totpEnabled,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000000,
};

DeviceSnapshot _snapshot() => const DeviceSnapshot(
  model: 'Pixel 9',
  brand: 'Google',
  osVersion: 'Android 16',
  sdkInt: 36,
  network: 'wifi',
  networkValidated: true,
  networkMetered: false,
  networkDownKbps: 120000,
  networkUpKbps: 30000,
  wifiRssiDbm: -55,
  batteryLevel: 88,
  batteryCharging: true,
  batteryChargingState: 'charging',
  batteryTemperatureC: 36.5,
  storageTotalMb: 256000.0,
  storageFreeMb: 128000.5,
  memoryTotalMb: 8192.0,
  memoryAvailableMb: 4096.0,
  uptimeSeconds: 3600,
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

  FnthinkAccountService buildService({
    required MockClientHandler handler,
    required _MemoryStore store,
    _FakeCredentials? creds,
    Future<DeviceSnapshot?> Function()? snapshotReader,
    FnthinkAccountSigner? signer,
  }) => FnthinkAccountService(
    client: MockClient(handler),
    store: store,
    contracts: loader,
    credentialsBuilder: () async => creds ?? _FakeCredentials(contract),
    snapshotReader: snapshotReader,
    signer: signer,
    now: () => DateTime.utc(2026, 12, 26, 12),
    nonceGenerator: () => 'nonce-fixed-123456',
  );

  test('登录成功保存会话 Cookie、按站点隔离且切换站点不串号', () async {
    final store = _MemoryStore();
    final requests = <_RecordedRequest>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          final isCn = req.url.host == 'notice.fnthink.com';
          return _json(
            {'ok': true, 'account': _accountJson(id: isCn ? _uuidCn : _uuidGl)},
            headers: {
              'set-cookie':
                  'fn_account_sid=${isCn ? 'cn-cookie' : 'global-cookie'}; Path=/; HttpOnly',
            },
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/me') {
          final isCn = req.url.host == 'notice.fnthink.com';
          return _json({
            'ok': true,
            'account': _accountJson(id: isCn ? _uuidCn : _uuidGl),
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.site, FnthinkAccountSite.cn);
    expect(service.isLoggedIn, isFalse);

    final result = await service.login(
      identifier: ' alice ',
      password: 'Str0ng!Passw0rd',
    );
    expect(result.loggedIn, isTrue);
    expect(service.account?.username, 'alice');
    expect(service.account?.id, _uuidCn);
    expect(store.data['fnthink.account.session.cn'], contains('cn-cookie'));
    expect(store.data.containsKey('fnthink.account.session.global'), isFalse);

    await service.switchSite(FnthinkAccountSite.global);
    expect(service.isLoggedIn, isFalse);
    expect(service.account, isNull);
    await service.login(identifier: 'alice', password: 'Str0ng!Passw0rd');
    expect(service.account?.id, _uuidGl);
    expect(
      store.data['fnthink.account.session.global'],
      contains('global-cookie'),
    );

    await service.switchSite(FnthinkAccountSite.cn);
    expect(service.isLoggedIn, isTrue);
    expect(service.account?.id, _uuidCn);

    final me = await service.refreshAccount();
    expect(me?.id, _uuidCn);
    final meReq = requests.lastWhere((r) => r.url.path == '/api/account/me');
    expect(meReq.headers['cookie'], 'fn_account_sid=cn-cookie');
    expect(meReq.headers['origin'], 'https://notice.fnthink.com');
    expect(meReq.url.host, 'notice.fnthink.com');

    // 重新实例化（模拟进程重启）从安全存储恢复站点、会话与 Cookie。
    final restored = buildService(
      store: store,
      handler: (req) async =>
          _json({'ok': true, 'account': _accountJson(id: _uuidCn)}),
    );
    addTearDown(restored.dispose);
    await restored.init();
    expect(restored.site, FnthinkAccountSite.cn);
    expect(restored.isLoggedIn, isTrue);
    expect(restored.account?.id, _uuidCn);
  });

  test('登录错误一次后 captchaRequired：异常带附加字段，带 token 可重试成功', () async {
    final store = _MemoryStore();
    final bodies = <Map<String, Object?>>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          bodies.add(body);
          if (bodies.length == 1) {
            return _json({
              'ok': false,
              'error': 'invalid_credentials',
              'message': '账号或密码错误',
              'captchaRequired': true,
              'resetCaptcha': true,
            }, status: 401);
          }
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=ok; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();

    FnthinkAccountException? error;
    try {
      await service.login(identifier: 'alice', password: 'bad');
    } on FnthinkAccountException catch (e) {
      error = e;
    }
    expect(error, isNotNull);
    expect(error!.code, 'invalid_credentials');
    expect(error.captchaRequired, isTrue);
    expect(error.resetCaptcha, isTrue);
    expect(service.isLoggedIn, isFalse);
    expect(bodies.first.containsKey('captchaToken'), isFalse);

    final ok = await service.login(
      identifier: 'alice',
      password: 'Str0ng!Passw0rd',
      captchaToken: 'captcha-token-1',
    );
    expect(ok.loggedIn, isTrue);
    expect(bodies.last['captchaToken'], 'captcha-token-1');
  });

  test('2FA 登录先返回 challengeToken，再提交动态码/恢复码换取会话', () async {
    final store = _MemoryStore();
    final requests = <_RecordedRequest>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          return _json({
            'ok': true,
            'twoFactorRequired': true,
            'challengeToken': 'challenge-1',
            'expiresInSeconds': 300,
          });
        }
        if (req.url.path == '/api/account/login/2fa') {
          return _json(
            {'ok': true, 'account': _accountJson(totpEnabled: true)},
            headers: {'set-cookie': 'fn_account_sid=2fa-cookie; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();

    final first = await service.login(identifier: 'alice', password: 'pw');
    expect(first.twoFactorRequired, isTrue);
    expect(first.challengeToken, 'challenge-1');
    expect(first.expiresInSeconds, 300);
    expect(service.isLoggedIn, isFalse);

    final second = await service.verifyTwoFactor(
      challengeToken: first.challengeToken!,
      code: ' 123456 ',
    );
    expect(second.loggedIn, isTrue);
    expect(service.account?.totpEnabled, isTrue);
    final twoFa = requests.firstWhere(
      (r) => r.url.path == '/api/account/login/2fa',
    );
    expect(twoFa.body, {'challengeToken': 'challenge-1', 'code': '123456'});
    expect(twoFa.headers.containsKey('cookie'), isFalse);
    expect(store.data['fnthink.account.session.cn'], contains('2fa-cookie'));
  });

  test('找回密码必须带人机验证 token；重发验证邮件按站点提交', () async {
    final store = _MemoryStore();
    final requests = <_RecordedRequest>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        return _json({'ok': true, 'message': '已发送'});
      },
    );
    addTearDown(service.dispose);
    await service.init();
    final msg = await service.forgotPassword(
      email: 'alice@example.test',
      captchaToken: 'cap-1',
    );
    expect(msg, '已发送');
    expect(requests.last.url.path, '/api/account/password/forgot');
    expect(requests.last.body, {
      'email': 'alice@example.test',
      'captchaToken': 'cap-1',
    });
    await service.resendVerification('alice@example.test');
    expect(requests.last.url.path, '/api/account/resend-verification');
    expect(requests.last.body, {'email': 'alice@example.test'});
  });

  test('绑定本机：签名原文逐行正确、带上账号 Cookie，成功后落本地绑定并上报状态', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    final requests = <_RecordedRequest>[];
    final signedTexts = <String>[];
    final service = buildService(
      store: store,
      creds: creds,
      snapshotReader: () async => _snapshot(),
      signer: (bytes) async {
        signedTexts.add(utf8.decode(bytes));
        return base64Encode(utf8.encode('sig-${signedTexts.length}'));
      },
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=cookie-1; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/devices/bind') {
          return _json({
            'ok': true,
            'device': {
              'addressCode': creds.code!.value,
              'alias': '我的主力机',
              'displayName': '我的主力机',
              'statusVisible': true,
              'sameAccountL1': false,
              'archiveEnabled': false,
              'boundAt': 1766731000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          return _json({'ok': true, 'stored': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');

    final bindings = await service.bindDevice(
      addressCodeInput: creds.code!.formatted.toLowerCase(),
      alias: ' 我的主力机 ',
      statusVisible: true,
    );
    expect(bindings.addressCode, creds.code!.value);
    expect(bindings.alias, '我的主力机');
    expect(bindings.accountId, _uuidDefault);
    expect(service.binding?.alias, '我的主力机');
    expect(service.autoReportRunning, isTrue);
    expect(store.data['fnthink.account.binding'], contains('我的主力机'));

    final bindReq = requests.firstWhere(
      (r) => r.url.path == '/api/account/devices/bind',
    );
    expect(bindReq.headers['cookie'], 'fn_account_sid=cookie-1');
    expect(bindReq.body['addressCode'], creds.code!.value);
    expect(bindReq.body['alias'], '我的主力机');
    expect(bindReq.body['statusVisible'], isTrue);
    expect(bindReq.body['sameAccountL1'], isFalse);
    expect(bindReq.body['archiveEnabled'], isFalse);
    expect(bindReq.body['ts'], 1798286400);
    expect(bindReq.body['nonce'], 'nonce-fixed-123456');
    expect(
      signedTexts.first,
      [
        'fnthink-account-bind-v1',
        _uuidDefault,
        creds.code!.value,
        '1',
        '0',
        '0',
        '我的主力机',
        'nonce-fixed-123456',
        '1798286400',
      ].join('\n'),
    );
    expect(bindReq.body['signature'], base64Encode(utf8.encode('sig-1')));

    final statusReq = requests.firstWhere(
      (r) => r.url.path == '/api/account/devices/status',
    );
    expect(statusReq.headers.containsKey('cookie'), isFalse);
    expect(statusReq.body['addressCode'], creds.code!.value);
    expect(statusReq.body['signature'], base64Encode(utf8.encode('sig-2')));
    final statusMap = (statusReq.body['status'] as Map).cast<String, Object?>();
    expect(statusMap['batteryLevel'], 88);
    expect(statusMap['batteryCharging'], isTrue);
    expect(statusMap['batteryTemperatureC'], 36.5);
    expect(statusMap['storageTotalMb'], 256000);
    expect(statusMap['online'], true);
    expect(statusMap.length, lessThanOrEqualTo(24));
    expect(service.lastStatusReportAt, isNotNull);
    expect(service.lastStatusError, isNull);

    // 签名的状态原文：hash 必须等于 canonical status JSON 的 SHA-256。
    final canonical = fnthinkCanonicalizeStatusJson(statusMap);
    final expectedHash = _sha256Hex(canonical);
    expect(
      signedTexts[1],
      'fnthink-account-status-v1\n${creds.code!.value}\n$expectedHash\n'
      'nonce-fixed-123456\n1798286400',
    );
  });

  test('绑定前校验：地址码非法、不是本机地址码、别名超长都不发请求', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    var calls = 0;
    final service = buildService(
      store: store,
      creds: creds,
      signer: (_) async => 'sig',
      handler: (req) async {
        calls += 1;
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        return _json({'ok': false, 'error': 'should_not_call'}, status: 500);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final before = calls;

    Future<void> expectCode(Future<Object?> future, String code) async {
      await expectLater(
        future,
        throwsA(
          isA<FnthinkAccountException>().having((e) => e.code, 'code', code),
        ),
      );
    }

    await expectCode(
      service.bindDevice(
        addressCodeInput: 'not-an-address',
        alias: '',
        statusVisible: true,
      ),
      'invalid_address_code',
    );
    var other = FnthinkAddressCode.generate(contract, random: Random(99));
    var guard = 0;
    while (other.value == creds.code!.value && guard++ < 10) {
      other = FnthinkAddressCode.generate(contract, random: Random(99 + guard));
    }
    await expectCode(
      service.bindDevice(
        addressCodeInput: other.value,
        alias: '',
        statusVisible: true,
      ),
      'local_address_mismatch',
    );
    await expectCode(
      service.bindDevice(
        addressCodeInput: creds.code!.value,
        alias: 'x' * 41,
        statusVisible: true,
      ),
      'invalid_alias',
    );
    expect(calls, before);
    expect(service.binding, isNull);
  });

  test('备注名口径对齐服务端 normalizeAlias：25 个 emoji 放行、41 码点与首尾控制符拒绝', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    final bindBodies = <Map<String, Object?>>[];
    final service = buildService(
      store: store,
      creds: creds,
      snapshotReader: () async => _snapshot(),
      signer: (_) async => 'sig',
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices/bind') {
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          bindBodies.add(body);
          return _json({
            'ok': true,
            'device': {
              'addressCode': creds.code!.value,
              'alias': body['alias'],
              'displayName': body['alias'],
              'statusVisible': true,
              'sameAccountL1': false,
              'archiveEnabled': false,
              'boundAt': 1766731000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          return _json({'ok': true, 'stored': true});
        }
        return _json({'ok': true, 'devices': []});
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');

    // 25 个 emoji = 25 个 Unicode 码点，但在 UTF-16 下是 50 个 code unit。
    final emoji25 = List<String>.filled(25, '📱').join();
    expect(emoji25.length, 50);
    expect(emoji25.runes.length, 25);
    final bindings = await service.bindDevice(
      addressCodeInput: creds.code!.value,
      alias: '  $emoji25  ',
      statusVisible: true,
    );
    expect(bindings.alias, emoji25);
    expect(bindBodies.last['alias'], emoji25);

    final emoji41 = List<String>.filled(41, '📱').join();
    for (final bad in [emoji41, '\t手机', '手机\n']) {
      await expectLater(
        service.bindDevice(
          addressCodeInput: creds.code!.value,
          alias: bad,
          statusVisible: true,
        ),
        throwsA(
          isA<FnthinkAccountException>().having(
            (e) => e.code,
            'code',
            'invalid_alias',
          ),
        ),
      );
    }
    expect(bindBodies, hasLength(1));
  });

  test('绑定冲突与签名能力缺失的错误码原样上抛，不落本地绑定', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    var signed = false;
    final service = buildService(
      store: store,
      creds: creds,
      signer: (_) async => signed ? 'sig' : null,
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/devices/bind') {
          return _json({
            'ok': false,
            'error': 'device_bound_elsewhere',
          }, status: 409);
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');

    await expectLater(
      service.bindDevice(
        addressCodeInput: creds.code!.value,
        alias: '',
        statusVisible: true,
      ),
      throwsA(
        isA<FnthinkAccountException>().having(
          (e) => e.code,
          'code',
          'signing_unavailable',
        ),
      ),
    );
    signed = true;
    await expectLater(
      service.bindDevice(
        addressCodeInput: creds.code!.value,
        alias: '',
        statusVisible: true,
      ),
      throwsA(
        isA<FnthinkAccountException>().having(
          (e) => e.code,
          'code',
          'device_bound_elsewhere',
        ),
      ),
    );
    expect(service.binding, isNull);
    expect(store.data.containsKey('fnthink.account.binding'), isFalse);
  });

  test('statusVisible=false 不上报；解绑调用 DELETE 并清本地记录；404 也视为已解绑', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    final requests = <_RecordedRequest>[];
    var statusCalls = 0;
    var deleteStatus = 200;
    final service = buildService(
      store: store,
      creds: creds,
      snapshotReader: () async => _snapshot(),
      signer: (_) async => 'sig',
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/devices/bind') {
          return _json({
            'ok': true,
            'device': {
              'addressCode': creds.code!.value,
              'alias': '',
              'statusVisible': false,
              'sameAccountL1': false,
              'archiveEnabled': false,
              'boundAt': 1766731000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          statusCalls += 1;
          return _json({'ok': true, 'stored': true});
        }
        if (req.method == 'DELETE' &&
            req.url.path.startsWith('/api/account/devices/')) {
          if (deleteStatus == 404) {
            return _json({
              'ok': false,
              'error': 'device_not_bound',
            }, status: 404);
          }
          return _json({'ok': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    await service.bindDevice(
      addressCodeInput: creds.code!.value,
      alias: '',
      statusVisible: false,
    );
    expect(statusCalls, 0);
    expect(service.autoReportRunning, isFalse);
    final skipped = await service.reportStatusNow();
    expect(skipped.skippedReason, 'status_hidden');
    expect(statusCalls, 0);

    await service.unbindDevice();
    expect(service.binding, isNull);
    expect(store.data.containsKey('fnthink.account.binding'), isFalse);
    final del = requests.last;
    expect(del.method, 'DELETE');
    expect(del.url.path, '/api/account/devices/${creds.code!.value}');

    // 再绑定后服务端返回已不存在（404 device_not_bound）：仍清本地绑定。
    await service.bindDevice(
      addressCodeInput: creds.code!.value,
      alias: '',
      statusVisible: false,
    );
    deleteStatus = 404;
    await service.unbindDevice();
    expect(service.binding, isNull);
  });

  test('状态上报遇到 device_not_bound 清本地绑定；snapshot 不可用不伪造数据', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    DeviceSnapshot? snapshot = _snapshot();
    final service = buildService(
      store: store,
      creds: creds,
      snapshotReader: () async => snapshot,
      signer: (_) async => 'sig',
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/devices/bind') {
          return _json({
            'ok': true,
            'device': {
              'addressCode': creds.code!.value,
              'alias': '',
              'statusVisible': true,
              'sameAccountL1': false,
              'archiveEnabled': false,
              'boundAt': 1766731000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          return _json({'ok': false, 'error': 'device_not_bound'}, status: 404);
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    await service.bindDevice(
      addressCodeInput: creds.code!.value,
      alias: '',
      statusVisible: true,
    );
    expect(service.binding, isNull);
    expect(service.lastStatusError, 'device_not_bound');

    // 解绑后不想再上报；snapshot 暂不可用不是撤销绑定，保留原因并跳过。
    snapshot = null;
    final skipped = await service.reportStatusNow();
    expect(skipped.skippedReason, 'not_bound');
    expect(service.lastStatusError, 'device_not_bound');
  });

  test('refreshDevices 对本机地址码对账：服务端未绑定清本地，已绑定恢复展示', () async {
    final store = _MemoryStore();
    final creds = _FakeCredentials(
      contract,
      code: FnthinkAddressCode.generate(contract, random: Random(7)),
    );
    var devices = <Map<String, Object?>>[];
    final service = buildService(
      store: store,
      creds: creds,
      signer: (_) async => 'sig',
      snapshotReader: () async => _snapshot(),
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': devices});
        }
        if (req.url.path == '/api/account/devices/bind') {
          return _json({
            'ok': true,
            'device': {
              'addressCode': creds.code!.value,
              'alias': '书房手机',
              'statusVisible': true,
              'sameAccountL1': false,
              'archiveEnabled': false,
              'boundAt': 1766731000000,
            },
          });
        }
        if (req.url.path == '/api/account/devices/status') {
          return _json({'ok': true, 'stored': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    expect(service.binding, isNull);

    devices = [
      {
        'addressCode': creds.code!.value,
        'alias': '书房手机',
        'displayName': '书房手机',
        'role': 'owner',
        'presence': 'online',
        'statusVisible': true,
        'sameAccountL1': false,
        'archiveEnabled': false,
        'boundAt': 1766731000000,
      },
    ];
    final list = await service.refreshDevices();
    expect(list.single.presence, 'online');
    expect(service.binding?.alias, '书房手机');
    expect(service.autoReportRunning, isTrue);

    devices = [];
    await service.refreshDevices();
    expect(service.binding, isNull);
    expect(service.autoReportRunning, isFalse);
  });

  test('canonical status 按 ASCII 键升序、过滤空值、整数化整数值浮点，非法值拒收', () {
    final status = fnthinkStatusFromSnapshot(_snapshot());
    expect(status.containsKey('manufacturer'), isFalse);
    expect(status['storageTotalMb'], 256000);
    expect(status['storageTotalMb'], isA<int>());
    final canonical = fnthinkCanonicalizeStatusJson(status);
    final decoded = (jsonDecode(canonical) as Map).keys.cast<String>().toList();
    final sorted = List<String>.from(decoded)..sort();
    expect(decoded, sorted);
    expect(canonical, isNot(contains(':null')));
    expect(utf8.encode(canonical).length, lessThanOrEqualTo(4096));

    expect(
      () => fnthinkCanonicalizeStatusJson({'1bad': 1}),
      throwsA(isA<FnthinkAccountException>()),
    );
    expect(
      () => fnthinkCanonicalizeStatusJson({'model': 'bad\nline'}),
      throwsA(isA<FnthinkAccountException>()),
    );
    expect(
      () => fnthinkCanonicalizeStatusJson({'model': 'x' * 201}),
      throwsA(isA<FnthinkAccountException>()),
    );
    expect(
      () => fnthinkCanonicalizeStatusJson({
        for (var i = 0; i < 25; i++) 'k$i': i,
      }),
      throwsA(isA<FnthinkAccountException>()),
    );
  });

  test('退出登录清当前站会话与归属绑定，不影响另一站会话', () async {
    final store = _MemoryStore();
    final requests = <_RecordedRequest>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          return _json(
            {
              'ok': true,
              'account': _accountJson(
                id: req.url.host.contains('com') ? _uuidGl : _uuidCn,
              ),
            },
            headers: {
              'set-cookie':
                  'fn_account_sid=${req.url.host.contains('com') ? 'cn' : 'global'}; Path=/',
            },
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/logout') {
          return _json({'ok': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'a', password: 'pw');
    await service.switchSite(FnthinkAccountSite.global);
    await service.login(identifier: 'a', password: 'pw');

    await service.switchSite(FnthinkAccountSite.cn);
    expect(service.isLoggedIn, isTrue);
    await service.logout();
    expect(service.isLoggedIn, isFalse);
    expect(store.data.containsKey('fnthink.account.session.cn'), isFalse);
    expect(store.data['fnthink.account.session.global'], contains('global'));
    final logoutReq = requests.lastWhere(
      (r) => r.url.path == '/api/account/logout',
    );
    expect(logoutReq.headers['cookie'], 'fn_account_sid=cn');
    expect(logoutReq.headers['origin'], 'https://notice.fnthink.com');
  });

  test('会话失效（401 unauthorized）自动清会话与绑定', () async {
    final store = _MemoryStore();
    final service = buildService(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {'set-cookie': 'fn_account_sid=c; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        return _json({'ok': false, 'error': 'unauthorized'}, status: 401);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'a', password: 'pw');
    expect(service.isLoggedIn, isTrue);
    await expectLater(
      service.refreshAccount(),
      throwsA(
        isA<FnthinkAccountException>().having(
          (e) => e.code,
          'code',
          'unauthorized',
        ),
      ),
    );
    expect(service.isLoggedIn, isFalse);
    expect(store.data.containsKey('fnthink.account.session.cn'), isFalse);
  });

  test('真实 UUID account.id：登录不抛类型异常、绑定签名与服务端九行原文一致', () async {
    final store = _MemoryStore();
    const realUuid = 'ae4eaeb3-aec5-4aa2-88d0-3cfba9fa664b';
    final ed = Ed25519();
    final seed = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
    final kp = await ed.newKeyPairFromSeed(seed);
    final pub = await kp.extractPublicKey();

    final service = buildService(
      store: store,
      creds: _FakeCredentials(contract),
      signer: (bytes) async {
        final sig = await ed.sign(bytes, keyPair: kp);
        return base64Encode(sig.bytes);
      },
      handler: (req) async {
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson(id: realUuid)},
            headers: {
              'set-cookie': 'fn_account_sid=uuid-cookie; Path=/; HttpOnly',
            },
          );
        }
        if (req.url.path == '/api/account/devices/bind') {
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          final sigB64 = body['signature']! as String;
          final canonical = fnthinkAccountBindSignedText(
            accountId: realUuid,
            addressCode: body['addressCode']! as String,
            statusVisible: body['statusVisible']! as bool,
            sameAccountL1: body['sameAccountL1']! as bool,
            archiveEnabled: body['archiveEnabled']! as bool,
            alias: body['alias']! as String,
            nonce: body['nonce']! as String,
            ts: (body['ts']! as num).toInt(),
          );
          expect(canonical.split('\n')[1], realUuid);
          final okSig = await ed.verify(
            utf8.encode(canonical),
            signature: Signature(base64Decode(sigB64), publicKey: pub),
          );
          if (!okSig) {
            return _json({
              'ok': false,
              'error': 'invalid_signature',
            }, status: 401);
          }
          return _json({
            'ok': true,
            'device': {
              'addressCode': body['addressCode'],
              'alias': body['alias'],
              'statusVisible': body['statusVisible'],
              'sameAccountL1': body['sameAccountL1'],
              'archiveEnabled': body['archiveEnabled'],
              'boundAt': 1766731200000,
            },
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    final login = await service.login(
      identifier: 'alice@probe.test',
      password: 'Str0ng!PassA',
    );
    expect(login.loggedIn, isTrue);
    expect(service.account?.id, realUuid);

    final creds = await _FakeCredentials(contract).ensureAddressCode();
    final binding = await service.bindDevice(
      addressCodeInput: creds.value,
      alias: '手机A',
      statusVisible: true,
      sameAccountL1: true,
      archiveEnabled: true,
    );
    expect(binding.accountId, realUuid);
    expect(binding.belongsTo(FnthinkAccountSite.cn, realUuid), isTrue);

    // 模拟冷启动恢复：从安全存储读回字符串 UUID 会话。
    final restored = buildService(
      store: store,
      handler: (req) async =>
          _json({'ok': true, 'account': _accountJson(id: realUuid)}),
    );
    addTearDown(restored.dispose);
    await restored.init();
    expect(restored.isLoggedIn, isTrue);
    expect(restored.account?.id, realUuid);
  });

  test('本地旧缓存整型 accountId 迁移为字符串且不会误配真实 UUID', () {
    final b = FnthinkAccountBinding.fromJson({
      'site': 'cn',
      'accountId': 42,
      'accountUsername': 'legacy',
      'addressCode': 'ABCDEFGHJKMNPQRSTVW',
      'alias': 'old',
      'statusVisible': true,
      'sameAccountL1': false,
      'archiveEnabled': false,
      'boundAtMs': 1000,
    });
    expect(b, isNotNull);
    expect(b!.accountId, '42');
    expect(b.belongsTo(FnthinkAccountSite.cn, '42'), isTrue);
    expect(
      b.belongsTo(
        FnthinkAccountSite.cn,
        'ae4eaeb3-aec5-4aa2-88d0-3cfba9fa664b',
      ),
      isFalse,
    );
    expect(b.belongsTo(FnthinkAccountSite.cn, ''), isFalse);
  });

  test('自定义站点地址归一化：只收 HTTPS 纯 origin', () {
    expect(
      FnthinkAccountService.normalizeCustomSiteUrl('account.example.com'),
      'https://account.example.com',
    );
    expect(
      FnthinkAccountService.normalizeCustomSiteUrl(
        '  https://Account.Example.com/  ',
      ),
      'https://account.example.com',
    );
    expect(
      FnthinkAccountService.normalizeCustomSiteUrl(
        'https://account.example.com:8443',
      ),
      'https://account.example.com:8443',
    );
    expect(
      FnthinkAccountService.normalizeCustomSiteUrl(
        'https://account.example.com:443/',
      ),
      'https://account.example.com',
    );
    for (final bad in const [
      '',
      '   ',
      'http://account.example.com',
      'ftp://account.example.com',
      'https://account.example.com/path',
      'https://account.example.com?x=1',
      'https://account.example.com#frag',
      'https://user@account.example.com',
      'https://exa mple.com',
      'https://',
      'https://a..example.com',
    ]) {
      expect(
        FnthinkAccountService.normalizeCustomSiteUrl(bad),
        isNull,
        reason: '应拒绝：$bad',
      );
    }
  });

  test('启用自定义站点：排在独立站点会话中，请求走自定义 origin 并跨重启恢复', () async {
    final store = _MemoryStore();
    final requests = <_RecordedRequest>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson(id: 'uuid-custom')},
            headers: {'set-cookie': 'fn_account_sid=custom-cookie; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/me') {
          return _json({
            'ok': true,
            'account': _accountJson(id: 'uuid-custom'),
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.customSiteEnabled, isFalse);
    await service.switchSite(FnthinkAccountSite.custom);
    expect(service.site, FnthinkAccountSite.cn, reason: '未启用时不允许切到自定义站');

    await service.configureCustomSite('account.example.test/');
    expect(service.customSiteEnabled, isTrue);
    expect(service.customSiteUrl, 'https://account.example.test');
    expect(service.site, FnthinkAccountSite.custom);
    expect(
      service.baseUrlFor(FnthinkAccountSite.custom),
      'https://account.example.test',
    );
    expect(
      service.siteDisplayHost(FnthinkAccountSite.custom),
      'account.example.test',
    );

    await service.login(identifier: 'alice', password: 'pw');
    expect(service.isLoggedIn, isTrue);
    final loginReq = requests.firstWhere(
      (r) => r.url.path == '/api/account/login',
    );
    expect(loginReq.url.host, 'account.example.test');
    expect(loginReq.headers['origin'], 'https://account.example.test');
    expect(store.data['fnthink.account.site'], 'custom');
    expect(
      jsonDecode(store.data[FnthinkAccountService.customSiteStoreKey]!)
          as Map<String, Object?>,
      {'baseUrl': 'https://account.example.test', 'enabled': true},
    );

    // 切回中国站仍是已隔离的未登录态，自定义站 Cookie 不串过去。
    await service.switchSite(FnthinkAccountSite.cn);
    expect(service.isLoggedIn, isFalse);
    await service.switchSite(FnthinkAccountSite.custom);
    expect(service.account?.id, 'uuid-custom');
    final me = await service.refreshAccount();
    expect(me?.id, 'uuid-custom');
    final meReq = requests.lastWhere((r) => r.url.path == '/api/account/me');
    expect(meReq.url.host, 'account.example.test');
    expect(meReq.headers['origin'], 'https://account.example.test');
    expect(meReq.headers['cookie'], 'fn_account_sid=custom-cookie');

    // 冷启动恢复站点、配置与会话。
    final restored = buildService(
      store: store,
      handler: (req) async =>
          _json({'ok': true, 'account': _accountJson(id: 'uuid-custom')}),
    );
    addTearDown(restored.dispose);
    await restored.init();
    expect(restored.customSiteEnabled, isTrue);
    expect(restored.customSiteUrl, 'https://account.example.test');
    expect(restored.site, FnthinkAccountSite.custom);
    expect(restored.isLoggedIn, isTrue);
    expect(restored.account?.id, 'uuid-custom');
  });

  test('停用自定义站点：回退中国站、清会话与绑定并保留地址', () async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'custom';
    store.data[FnthinkAccountService.customSiteStoreKey] = jsonEncode({
      'baseUrl': 'https://account.example.test',
      'enabled': true,
    });
    store.data['fnthink.account.session.custom'] = jsonEncode({
      'site': 'custom',
      'cookie': 'fn_account_sid=custom-cookie',
      'account': _accountJson(id: 'uuid-custom'),
    });
    store.data[FnthinkAccountService.bindingStoreKey] = jsonEncode({
      'site': 'custom',
      'accountId': 'uuid-custom',
      'accountUsername': 'alice',
      'addressCode': 'ABCDEFGHJKMNPQRSTVW',
      'alias': 'my phone',
      'statusVisible': true,
      'sameAccountL1': false,
      'archiveEnabled': false,
      'boundAtMs': 1000,
    });
    final service = buildService(
      store: store,
      handler: (req) async => _json({'ok': true}),
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.site, FnthinkAccountSite.custom);
    expect(service.isLoggedIn, isTrue);
    expect(service.binding, isNotNull);

    await service.disableCustomSite();
    expect(service.customSiteEnabled, isFalse);
    expect(service.customSiteUrl, 'https://account.example.test');
    expect(service.site, FnthinkAccountSite.cn);
    expect(service.isLoggedIn, isFalse);
    expect(service.binding, isNull);
    expect(store.data.containsKey('fnthink.account.session.custom'), isFalse);
    expect(
      store.data.containsKey(FnthinkAccountService.bindingStoreKey),
      isFalse,
    );
    expect(
      jsonDecode(store.data[FnthinkAccountService.customSiteStoreKey]!)
          as Map<String, Object?>,
      {'baseUrl': 'https://account.example.test', 'enabled': false},
    );

    // 再次启用同一地址：会话不会复活，需要重新登录。
    await service.configureCustomSite('https://account.example.test');
    expect(service.customSiteEnabled, isTrue);
    expect(service.site, FnthinkAccountSite.custom);
    expect(service.isLoggedIn, isFalse);
  });

  test('修改自定义站点地址：清掉旧地址会话与绑定，不复用旧 Cookie', () async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'custom';
    store.data[FnthinkAccountService.customSiteStoreKey] = jsonEncode({
      'baseUrl': 'https://old.example.test',
      'enabled': true,
    });
    store.data['fnthink.account.session.custom'] = jsonEncode({
      'site': 'custom',
      'cookie': 'fn_account_sid=old-cookie',
      'account': _accountJson(id: 'uuid-old'),
    });
    store.data[FnthinkAccountService.bindingStoreKey] = jsonEncode({
      'site': 'custom',
      'accountId': 'uuid-old',
      'accountUsername': 'alice',
      'addressCode': 'ABCDEFGHJKMNPQRSTVW',
      'alias': '',
      'statusVisible': true,
      'sameAccountL1': false,
      'archiveEnabled': false,
      'boundAtMs': 1000,
    });
    final requests = <_RecordedRequest>[];
    final service = buildService(
      store: store,
      handler: (req) async {
        final body = req.body.isEmpty
            ? const <String, Object?>{}
            : (jsonDecode(req.body) as Map).cast<String, Object?>();
        requests.add(_RecordedRequest(req.method, req.url, req.headers, body));
        if (req.url.path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson(id: 'uuid-new')},
            headers: {'set-cookie': 'fn_account_sid=new-cookie; Path=/'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.isLoggedIn, isTrue);
    expect(service.binding, isNotNull);

    await service.configureCustomSite('https://new.example.test');
    expect(service.customSiteEnabled, isTrue);
    expect(service.site, FnthinkAccountSite.custom);
    expect(service.isLoggedIn, isFalse);
    expect(service.binding, isNull);
    expect(store.data.containsKey('fnthink.account.session.custom'), isFalse);
    expect(
      store.data.containsKey(FnthinkAccountService.bindingStoreKey),
      isFalse,
    );

    await service.login(identifier: 'alice', password: 'pw');
    final loginReq = requests.firstWhere(
      (r) => r.url.path == '/api/account/login',
    );
    expect(loginReq.url.host, 'new.example.test');
    expect(loginReq.headers['origin'], 'https://new.example.test');
    expect(loginReq.headers.containsKey('cookie'), isFalse);
  });
}

String _sha256Hex(String text) {
  // 与服务端 security.sha256Hex 对同一份 UTF-8 canonical JSON 取十六进制摘要。
  final digest = crypto.sha256.convert(utf8.encode(text));
  return digest.toString();
}
