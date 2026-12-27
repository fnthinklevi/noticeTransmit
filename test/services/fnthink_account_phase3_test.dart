import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/services/fnthink_account_phase3.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_credential_store.dart';

class _MemoryStore implements FnthinkAccountStore {
  _MemoryStore([Map<String, String>? initial]) : data = {...?initial};
  final Map<String, String> data;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _FakeCredentials extends FnthinkCredentialStore {
  _FakeCredentials(FnthinkContract contract, this.code)
    : super(contract: contract);
  FnthinkAddressCode? code;

  @override
  Future<FnthinkAddressCode?> storedAddressCode() async => code;

  @override
  Future<FnthinkAddressCode> ensureAddressCode() async => code!;
}

http.Response _json(Object body, {int status = 200}) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> _waitUntil(bool Function() cond, {int tries = 100}) async {
  for (var i = 0; i < tries; i++) {
    if (cond()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('condition not met in time');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String contractText;
  late FnthinkContract contract;
  late FnthinkContractLoader loader;
  late FnthinkAddressCode localCode;

  setUpAll(() {
    contractText = File('server/protocol/fnthink-v1.json').readAsStringSync();
    contract = FnthinkContract.parse(contractText);
    loader = FnthinkContractLoader(readAsset: (_) async => contractText);
    localCode = FnthinkAddressCode.generate(contract, random: Random(7));
  });

  Map<String, Object?> accountJson() => {
    'id': '00000000-0000-4000-8000-000000000042',
    'username': 'alice',
    'email': 'alice@example.test',
    'emailVerifiedAt': 1700000000000,
    'totpEnabled': false,
    'createdAt': 1700000000000,
    'updatedAt': 1700000000000,
  };

  Map<String, String> seededStore({
    bool trusted = true,
    bool archiveEnabled = true,
    bool sameAccountL1 = true,
  }) => {
    'fnthink.account.site': 'cn',
    'fnthink.account.session.cn': jsonEncode({
      'site': 'cn',
      'cookie': 'fn_account_sid=abc',
      'account': accountJson(),
    }),
    'fnthink.account.binding': jsonEncode({
      'site': 'cn',
      'accountId': '00000000-0000-4000-8000-000000000042',
      'accountUsername': 'alice',
      'addressCode': localCode.value,
      'alias': 'phone',
      'statusVisible': false,
      'sameAccountL1': sameAccountL1,
      'archiveEnabled': archiveEnabled,
      'boundAtMs': 1000,
      'trusted': trusted,
    }),
  };

  FnthinkAccountService build({
    required _MemoryStore store,
    required MockClientHandler handler,
    FnthinkSameAccountRequestExecutor? executor,
  }) => FnthinkAccountService(
    client: MockClient(handler),
    store: store,
    contracts: loader,
    credentialsBuilder: () async => _FakeCredentials(contract, localCode),
    signer: (bytes) async => base64Encode(bytes),
    now: () => DateTime.utc(2026, 12, 26, 12),
    nonceGenerator: () => 'nonce-p3-1234567890',
    requestExecutor: executor,
  );

  test('第三期纯函数：签名原文与规范化 JSON 对齐服务端', () {
    expect(
      fnthinkAccountTrustSignedText(
        addressCode: 'abc',
        trusted: true,
        nonce: 'n',
        ts: 10,
      ),
      'fnthink-account-trust-v1\nabc\n1\nn\n10',
    );
    expect(
      fnthinkAccountConfirmPollSignedText(
        addressCode: 'abc',
        nonce: 'n',
        ts: 10,
      ),
      'fnthink-account-confirm-poll-v1\nabc\nn\n10',
    );
    expect(
      fnthinkAccountConfirmDecideSignedText(
        addressCode: 'abc',
        confirmationId: 'cid',
        approve: false,
        nonce: 'n',
        ts: 10,
      ),
      'fnthink-account-confirm-decide-v1\nabc\ncid\nreject\nn\n10',
    );
    expect(
      fnthinkAccountRequestsPollSignedText(
        addressCode: 'abc',
        nonce: 'n',
        ts: 10,
      ),
      'fnthink-account-requests-poll-v1\nabc\nn\n10',
    );
    expect(
      fnthinkAccountRequestResultSignedText(
        addressCode: 'abc',
        requestId: 'rid',
        status: 'completed',
        resultHash: 'h',
        nonce: 'n',
        ts: 10,
      ),
      'fnthink-account-request-result-v1\nabc\nrid\ncompleted\nh\nn\n10',
    );
    expect(
      fnthinkAccountArchiveSignedText(
        addressCode: 'abc',
        archiveId: 'aid',
        payloadHash: 'h',
        nonce: 'n',
        ts: 10,
      ),
      'fnthink-account-archive-v1\nabc\naid\nh\nn\n10',
    );
    final archive = fnthinkCanonicalizeArchivePayload(
      title: ' 标题\r\n一 ',
      body: '正文\u0007内容',
      appName: '微信',
      packageName: 'com.tencent.mm',
      postedAt: -5,
    );
    expect(
      archive,
      '{"appName":"微信","body":"正文内容","packageName":"com.tencent.mm","postedAt":0,"title":" 标题\\n一 "}',
    );
    expect(
      fnthinkCanonicalizeRequestResult({
        'b': 'x' * 600,
        'a': 2,
        'bad-key': 'ignored',
        'flag': true,
      }),
      '{"a":2,"b":"${'x' * 500}","flag":true}',
    );
  });

  test('bindDevice 把 sameAccountL1 / archiveEnabled 写进签名与请求并保存', () async {
    final store = _MemoryStore({
      'fnthink.account.site': 'cn',
      'fnthink.account.session.cn': jsonEncode({
        'site': 'cn',
        'cookie': 'fn_account_sid=abc',
        'account': accountJson(),
      }),
    });
    late Map<String, Object?> body;
    final service = build(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/devices/bind') {
          body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          return _json({
            'ok': true,
            'device': {
              'addressCode': localCode.value,
              'alias': 'phone',
              'statusVisible': false,
              'sameAccountL1': true,
              'archiveEnabled': true,
              'boundAt': 1234,
              'role': 'owner',
            },
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    final binding = await service.bindDevice(
      addressCodeInput: localCode.value,
      alias: 'phone',
      statusVisible: false,
      sameAccountL1: true,
      archiveEnabled: true,
    );
    expect(body['sameAccountL1'], isTrue);
    expect(body['archiveEnabled'], isTrue);
    expect(body['statusVisible'], isFalse);
    final signed = utf8.decode(base64Decode(body['signature']! as String));
    expect(
      signed,
      fnthinkAccountBindSignedText(
        accountId: '00000000-0000-4000-8000-000000000042',
        addressCode: localCode.value,
        statusVisible: false,
        sameAccountL1: true,
        archiveEnabled: true,
        alias: 'phone',
        nonce: 'nonce-p3-1234567890',
        ts: DateTime.utc(2026, 12, 26, 12).millisecondsSinceEpoch ~/ 1000,
      ),
    );
    expect(binding.sameAccountL1, isTrue);
    expect(binding.archiveEnabled, isTrue);
    expect(binding.trusted, isFalse);
    final stored =
        jsonDecode(store.data[FnthinkAccountService.bindingStoreKey]!) as Map;
    expect(stored['sameAccountL1'], isTrue);
    expect(stored['archiveEnabled'], isTrue);
  });

  test('归档：通知入队后签名上传；失败保留队列并可重试补传', () async {
    final store = _MemoryStore(seededStore());
    var fail = true;
    final requests = <Map<String, Object?>>[];
    final service = build(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/devices/archive') {
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          requests.add(body);
          if (fail) {
            return _json({'ok': false, 'error': 'overloaded'}, status: 503);
          }
          return _json({'ok': true, 'stored': true, 'duplicate': false});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.binding?.archiveEnabled, isTrue);

    await service.archiveNotification({
      'id': 'rec-1',
      'title': '标题',
      'content': '正文',
      'appName': '微信',
      'packageName': 'com.tencent.mm',
      'postTime': 1700000000123,
    });
    await _waitUntil(() => requests.isNotEmpty);
    await _waitUntil(() => service.lastArchiveError == 'overloaded');
    expect(service.archiveQueueLength, 1);
    final first = requests.first;
    expect(first['archiveId'], 'rec-1');
    final payloadJson = fnthinkCanonicalizeArchivePayload(
      title: '标题',
      body: '正文',
      appName: '微信',
      packageName: 'com.tencent.mm',
      postedAt: 1700000000123,
    );
    expect(jsonEncode(first['payload']), payloadJson);
    final hash = crypto.sha256.convert(utf8.encode(payloadJson)).toString();
    final signed = utf8.decode(base64Decode(first['signature']! as String));
    expect(
      signed,
      fnthinkAccountArchiveSignedText(
        addressCode: localCode.value,
        archiveId: 'rec-1',
        payloadHash: hash,
        nonce: 'nonce-p3-1234567890',
        ts: DateTime.utc(2026, 12, 26, 12).millisecondsSinceEpoch ~/ 1000,
      ),
    );
    // 持久化队列可在重启后恢复：新实例读到同一份队列。
    expect(
      store.data[FnthinkAccountService.archiveQueueStoreKey],
      contains('rec-1'),
    );
    fail = false;
    await service.flushArchiveQueue();
    await _waitUntil(() => service.archiveQueueLength == 0);
    expect(service.lastArchiveError, isNull);
    expect(service.lastArchiveSentAt, isNotNull);
    expect(requests.length, 2);

    // 关闭归档后不再入队/上传。
    final disabledStore = _MemoryStore(seededStore(archiveEnabled: false));
    var calls = 0;
    final disabled = build(
      store: disabledStore,
      handler: (req) async {
        if (req.url.path == '/api/account/devices/archive') calls++;
        return _json({'ok': true});
      },
    );
    addTearDown(disabled.dispose);
    await disabled.init();
    await disabled.archiveNotification({'id': 'rec-2', 'title': 'x'});
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(calls, 0);
    expect(disabled.archiveQueueLength, 0);
  });

  test('归档：未先 init 时按需初始化，冷启动首帧补库竞态不丢归档', () async {
    final store = _MemoryStore(seededStore());
    final requests = <String>[];
    final service = build(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/devices/archive') {
          requests.add((jsonDecode(req.body) as Map)['archiveId']! as String);
          return _json({'ok': true, 'stored': true, 'duplicate': false});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    expect(service.binding, isNull, reason: '前置：还没 init 过');

    await service.archiveNotification({
      'id': 'rec-lazy-1',
      'title': '标题',
      'content': '正文',
      'appName': '微信',
      'packageName': 'com.tencent.mm',
      'postTime': 1700000000123,
    });
    await _waitUntil(() => requests.length == 1);
    expect(requests.single, 'rec-lazy-1');
    expect(service.archiveQueueLength, 0);
  });

  test('只读归档：原生含 /、超长、中文或空 id 用确定性 sha256 映射，不静默丢弃', () async {
    final store = _MemoryStore(seededStore(archiveEnabled: true));
    final requests = <Map<String, Object?>>[];
    final service = build(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/devices/archive') {
          requests.add((jsonDecode(req.body) as Map).cast<String, Object?>());
          return _json({'ok': true, 'stored': true, 'duplicate': false});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.binding?.archiveEnabled, isTrue);

    final nativeIds = [
      'com.tencent.mm:msg/12345:88:1798286400000',
      'com.example.verylongpackagename.example.module:channel:tag-with-a-very-long-tail-part-here-123456:1:1798286400000',
      'com.example.app:中文标签:42:1798286400000',
      '',
    ];
    for (var i = 0; i < nativeIds.length; i++) {
      service.archiveNotification({
        'id': nativeIds[i],
        'packageName': 'com.example.$i',
        'title': '标题$i',
        'content': '正文$i',
        'postTime': 1798286400000 + i,
      });
    }
    await _waitUntil(
      () => requests.length >= 4 && service.archiveQueueLength == 0,
    );
    expect(service.lastArchiveError, isNull);
    expect(requests, hasLength(4));
    for (var i = 0; i < 4; i++) {
      final id = requests[i]['archiveId']! as String;
      expect(RegExp(r'^[a-f0-9]{64}$').hasMatch(id), isTrue);
      final signed = utf8.decode(
        base64Decode(requests[i]['signature']! as String),
      );
      expect(signed, contains('\n$id\n'));
    }

    service.archiveNotification({
      'id': nativeIds.first,
      'packageName': 'com.example.0',
      'title': '标题0',
      'content': '正文0',
      'postTime': 1798286400000,
    });
    await _waitUntil(() => requests.length == 5);
    expect(requests[4]['archiveId'], requests[0]['archiveId']);
  });

  test('只读归档：服务端判 invalid_archive 的坏项只丢自己，不阻塞同批后续归档', () async {
    final store = _MemoryStore(seededStore(archiveEnabled: true));
    final sentIds = <String>[];
    var attempts = 0;
    final service = build(
      store: store,
      handler: (req) async {
        if (req.url.path == '/api/account/devices/archive') {
          attempts += 1;
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          final id = body['archiveId']! as String;
          if (id == 'rec-bad') {
            return _json({
              'ok': false,
              'error': 'invalid_archive',
            }, status: 400);
          }
          sentIds.add(id);
          return _json({'ok': true, 'stored': true, 'duplicate': false});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    for (final id in ['rec-bad', 'rec-good-1', 'rec-good-2']) {
      service.archiveNotification({
        'id': id,
        'packageName': 'com.example.app',
        'title': '标题$id',
        'content': '正文$id',
        'postTime': 1798286400000,
      });
    }
    await _waitUntil(() => attempts >= 3 && service.archiveQueueLength == 0);
    expect(attempts, 3);
    expect(sentIds, ['rec-good-1', 'rec-good-2']);
  });

  test('可信设备：签名切换信任、拉取待确认并签批/拒绝', () async {
    final store = _MemoryStore(seededStore(trusted: false));
    final requests = <String, Map<String, Object?>>{};
    var list = <Map<String, Object?>>[
      {
        'id': 'conf-1',
        'action': 'password_change',
        'summary': '修改密码',
        'createdAt': 1,
        'expiresAt': 2,
      },
    ];
    final service = build(
      store: store,
      handler: (req) async {
        final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
        if (req.url.path == '/api/account/devices/trust') {
          requests['trust'] = body;
          return _json({
            'ok': true,
            'addressCode': localCode.value,
            'trusted': body['trusted'],
            'role': body['trusted'] == true ? 'trusted' : 'owner',
          });
        }
        if (req.url.path == '/api/account/devices/confirmations/poll') {
          requests['poll'] = body;
          return _json({'ok': true, 'confirmations': list});
        }
        if (req.url.path.endsWith('/decide')) {
          requests['decide'] = body;
          list = [];
          return _json({
            'ok': true,
            'confirmation': {'id': 'conf-1', 'status': 'approved'},
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.confirmationPolling, isFalse);
    await service.refreshConfirmations();
    expect(requests.containsKey('poll'), isFalse);

    final trusted = await service.setTrustedDevice(true);
    expect(trusted.trusted, isTrue);
    expect(service.confirmationPolling, isTrue);
    expect(requests['trust']!['trusted'], isTrue);
    expect(
      utf8.decode(base64Decode(requests['trust']!['signature']! as String)),
      fnthinkAccountTrustSignedText(
        addressCode: localCode.value,
        trusted: true,
        nonce: 'nonce-p3-1234567890',
        ts: DateTime.utc(2026, 12, 26, 12).millisecondsSinceEpoch ~/ 1000,
      ),
    );

    final pending = await service.refreshConfirmations();
    expect(pending.single.id, 'conf-1');
    expect(pending.single.action, 'password_change');
    expect(service.pendingConfirmations.length, 1);

    await service.decideConfirmation('conf-1', approve: true);
    expect(service.pendingConfirmations, isEmpty);
    expect(requests['decide']!['decision'], 'approve');
    expect(
      utf8.decode(base64Decode(requests['decide']!['signature']! as String)),
      fnthinkAccountConfirmDecideSignedText(
        addressCode: localCode.value,
        confirmationId: 'conf-1',
        approve: true,
        nonce: 'nonce-p3-1234567890',
        ts: DateTime.utc(2026, 12, 26, 12).millisecondsSinceEpoch ~/ 1000,
      ),
    );
  });

  test('同账号快捷请求：轮询、执行器执行、结果规范化签名回传', () async {
    final store = _MemoryStore(seededStore());
    final requests = <String, Map<String, Object?>>{};
    final executed = <String>[];
    var pollBatch = <Map<String, Object?>>[
      {
        'id': 'req-1',
        'kind': 'message',
        'targetAddressCode': 'peer-target',
        'payload': {'text': 'hello'},
        'createdAt': 1,
        'expiresAt': 9999999999999,
      },
      {
        'id': 'req-2',
        'kind': 'l1',
        'targetAddressCode': 'peer-target',
        'payload': {'item': 'status:report'},
        'createdAt': 1,
        'expiresAt': 9999999999999,
      },
    ];
    final service = build(
      store: store,
      handler: (req) async {
        final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
        if (req.url.path == '/api/account/devices/requests/poll') {
          requests['poll'] = body;
          final out = pollBatch;
          pollBatch = [];
          return _json({'ok': true, 'requests': out});
        }
        if (req.url.path.endsWith('/result')) {
          requests[req.url.path] = body;
          return _json({'ok': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      },
      executor: (request) async {
        executed.add(request.id);
        if (request.id == 'req-2') {
          throw const FnthinkAccountException('l1_result_timeout');
        }
        return {'messageId': 'm-1', 'flag': true};
      },
    );
    addTearDown(service.dispose);
    await service.init();
    expect(service.requestPolling, isTrue);
    await service.pollSameAccountRequestsOnce();
    await _waitUntil(() => requests.length >= 3);
    expect(executed.toSet(), {'req-1', 'req-2'});
    final result1 = requests['/api/account/devices/requests/req-1/result']!;
    final result2 = requests['/api/account/devices/requests/req-2/result']!;
    expect(result1['status'], 'completed');
    expect(result1['result'], {'flag': true, 'messageId': 'm-1'});
    expect(result2['status'], 'failed');
    expect(result2['errorCode'], 'l1_result_timeout');
    final canonical = fnthinkCanonicalizeRequestResult({
      'messageId': 'm-1',
      'flag': true,
    });
    expect(
      utf8.decode(base64Decode(result1['signature']! as String)),
      fnthinkAccountRequestResultSignedText(
        addressCode: localCode.value,
        requestId: 'req-1',
        status: 'completed',
        resultHash: crypto.sha256.convert(utf8.encode(canonical)).toString(),
        nonce: 'nonce-p3-1234567890',
        ts: DateTime.utc(2026, 12, 26, 12).millisecondsSinceEpoch ~/ 1000,
      ),
    );
    expect(service.lastRequestPollError, isNull);
  });
}
