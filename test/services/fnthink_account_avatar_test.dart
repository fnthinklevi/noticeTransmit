import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';

const _uuidCn = '00000000-0000-4000-8000-0000000000c1';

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
  String id = _uuidCn,
  String username = 'alice',
  String email = 'alice@example.test',
  int avatarVersion = 0,
  bool hasAvatar = false,
}) => {
  'id': id,
  'username': username,
  'email': email,
  'emailVerifiedAt': 1700000000000,
  'totpEnabled': false,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000000,
  'avatarVersion': avatarVersion,
  'hasAvatar': hasAvatar,
};

class _MemoryStore implements FnthinkAccountStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FnthinkContractLoader loader;
  late Directory tempDir;

  setUpAll(() {
    final text = File('server/protocol/fnthink-v1.json').readAsStringSync();
    loader = FnthinkContractLoader(readAsset: (_) async => text);
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('notice_avatar_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  FnthinkAccountService buildService({
    required MockClientHandler handler,
    required _MemoryStore store,
  }) => FnthinkAccountService(
    client: MockClient(handler),
    store: store,
    contracts: loader,
    avatarDirectoryBuilder: () async => tempDir,
    now: () => DateTime.utc(2026, 12, 27, 12),
    nonceGenerator: () => 'nonce-fixed-123456',
  );

  Future<File> writeAvatarCache(String name, List<int> bytes) async {
    final dir = Directory(
      '${tempDir.path}${Platform.pathSeparator}account_avatars',
    );
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  MockClientHandler loginHandler({
    required int avatarVersion,
    required bool hasAvatar,
    required Future<http.Response> Function(http.Request req) avatarHandler,
    Future<http.Response> Function(http.Request req)? extra,
  }) {
    return (req) async {
      final path = req.url.path;
      if (path == '/api/account/login') {
        return _json(
          {
            'ok': true,
            'account': _accountJson(
              avatarVersion: avatarVersion,
              hasAvatar: hasAvatar,
            ),
          },
          headers: {'set-cookie': 'fn_account_sid=cn-cookie; Path=/; HttpOnly'},
        );
      }
      if (path == '/api/account/devices') {
        return _json({'ok': true, 'devices': <Object>[]});
      }
      if (path == '/api/account/me/avatar') {
        return avatarHandler(req);
      }
      if (extra != null) return extra(req);
      return _json({'ok': false, 'error': 'not_found'}, status: 404);
    };
  }

  test('FnthinkAccountInfo 兼容 avatarVersion / hasAvatar 及旧 JSON', () {
    final legacy = FnthinkAccountInfo.fromJson({
      'id': 'a',
      'username': 'alice',
      'email': 'a@example.test',
      'totpEnabled': false,
      'avatarVersion': 3,
    });
    expect(legacy.avatarVersion, 3);
    expect(legacy.hasAvatar, isTrue);
    expect(legacy.toJson()['avatarVersion'], 3);
    expect(legacy.toJson()['hasAvatar'], isTrue);

    final explicit = FnthinkAccountInfo.fromJson({
      'id': 'a',
      'username': 'alice',
      'email': 'a@example.test',
      'totpEnabled': false,
      'avatarVersion': 3,
      'hasAvatar': false,
    });
    expect(explicit.avatarVersion, 3);
    expect(explicit.hasAvatar, isFalse);

    final missing = FnthinkAccountInfo.fromJson({
      'id': 'a',
      'username': 'alice',
      'email': 'a@example.test',
      'totpEnabled': false,
    });
    expect(missing.avatarVersion, 0);
    expect(missing.hasAvatar, isFalse);

    final copied = legacy.copyWith(avatarVersion: 4, hasAvatar: false);
    expect(copied.avatarVersion, 4);
    expect(copied.hasAvatar, isFalse);
    expect(copied.username, 'alice');
  });

  test('loadCachedAvatarFile 按版本命名下载落盘并复用本地缓存', () async {
    final store = _MemoryStore();
    final requests = <http.Request>[];
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 1,
        hasAvatar: true,
        avatarHandler: (req) async {
          requests.add(req);
          return http.Response.bytes(
            [1, 2, 3, 4],
            200,
            headers: {'content-type': 'image/png'},
          );
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final first = await service.loadCachedAvatarFile();
    expect(first, isNotNull);
    expect(
      first!.path,
      endsWith('account_avatars${Platform.pathSeparator}cn_${_uuidCn}_v1.img'),
    );
    expect(await first.readAsBytes(), [1, 2, 3, 4]);
    expect(requests, hasLength(1));
    expect(requests.single.headers['Cookie'], 'fn_account_sid=cn-cookie');
    expect(requests.single.headers['Origin'], 'https://notice.fnthink.com');
    expect(service.cachedAvatarFile?.path, first.path);

    final second = await service.loadCachedAvatarFile();
    expect(second?.path, first.path);
    expect(requests, hasLength(1));
  });

  test('远端 avatar_not_set 清理旧缓存并把 hasAvatar 置 false', () async {
    final store = _MemoryStore();
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 2,
        hasAvatar: true,
        avatarHandler: (_) async =>
            _json({'ok': false, 'error': 'avatar_not_set'}, status: 404),
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final stale = await writeAvatarCache('cn_${_uuidCn}_v1.img', [7]);

    final file = await service.loadCachedAvatarFile();
    expect(file, isNull);
    expect(await stale.exists(), isFalse);
    expect(service.account?.avatarVersion, 2);
    expect(service.account?.hasAvatar, isFalse);
    final persisted =
        jsonDecode(store.data['fnthink.account.session.cn']!) as Map;
    expect((persisted['account'] as Map)['hasAvatar'], false);
  });

  test('头像请求 401 清会话并通知监听者', () async {
    final store = _MemoryStore();
    var notified = 0;
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 1,
        hasAvatar: true,
        avatarHandler: (_) async =>
            _json({'ok': false, 'error': 'unauthorized'}, status: 401),
      ),
    );
    addTearDown(service.dispose);
    service.addListener(() => notified++);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final before = notified;
    final file = await service.loadCachedAvatarFile();
    expect(file, isNull);
    expect(service.isLoggedIn, isFalse);
    expect(store.data.containsKey('fnthink.account.session.cn'), isFalse);
    expect(notified, greaterThan(before));
  });

  test('弱网时静默失败并保留旧缓存，refreshAccountAndAvatar 不抛错', () async {
    final store = _MemoryStore();
    var fail = true;
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 2,
        hasAvatar: true,
        avatarHandler: (_) async {
          if (fail) throw http.ClientException('offline');
          return http.Response.bytes([5, 6], 200);
        },
        extra: (req) async {
          if (req.url.path == '/api/account/me') {
            if (fail) throw http.ClientException('offline');
            return _json({
              'ok': true,
              'account': _accountJson(avatarVersion: 2, hasAvatar: true),
            });
          }
          return _json({'ok': false, 'error': 'not_found'}, status: 404);
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final stale = await writeAvatarCache('cn_${_uuidCn}_v1.img', [7]);

    expect(await service.loadCachedAvatarFile(), isNull);
    await service.refreshAccountAndAvatar();
    expect(service.isLoggedIn, isTrue);
    expect(await stale.exists(), isTrue);

    fail = false;
    await service.refreshAccountAndAvatar();
    expect(await stale.exists(), isFalse);
    final fresh = service.cachedAvatarFile;
    expect(fresh, isNotNull);
    expect(fresh!.path, endsWith('cn_${_uuidCn}_v2.img'));
    expect(await fresh.readAsBytes(), [5, 6]);
  });

  test('uploadAvatar 发送纯 base64、更新版本并落盘缓存、清旧版本', () async {
    final store = _MemoryStore();
    final bodies = <Map<String, Object?>>[];
    var notified = 0;
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 1,
        hasAvatar: true,
        avatarHandler: (req) async {
          expect(req.method, 'POST');
          bodies.add((jsonDecode(req.body) as Map).cast<String, Object?>());
          return _json({
            'ok': true,
            'avatarVersion': 2,
            'mime': 'image/png',
            'size': 3,
          });
        },
      ),
    );
    addTearDown(service.dispose);
    service.addListener(() => notified++);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final old = await writeAvatarCache('cn_${_uuidCn}_v1.img', [7, 7]);

    await service.uploadAvatar(Uint8List.fromList([9, 8, 7]), 'image/png');
    expect(bodies.single['mime'], 'image/png');
    expect(bodies.single['imageBase64'], base64Encode([9, 8, 7]));
    expect(service.account?.avatarVersion, 2);
    expect(service.account?.hasAvatar, isTrue);
    final cached = service.cachedAvatarFile;
    expect(cached, isNotNull);
    expect(cached!.path, endsWith('cn_${_uuidCn}_v2.img'));
    expect(await cached.readAsBytes(), [9, 8, 7]);
    expect(await old.exists(), isFalse);
    final persisted =
        jsonDecode(store.data['fnthink.account.session.cn']!) as Map;
    final persistedAccount = persisted['account'] as Map;
    expect(persistedAccount['avatarVersion'], 2);
    expect(persistedAccount['hasAvatar'], true);
    expect(notified, greaterThan(0));
    // 已落盘直接复用，不再请求 GET。
    final loaded = await service.loadCachedAvatarFile();
    expect(loaded?.path, cached.path);
  });

  test('resetAvatar 更新版本、清当前账号缓存且不误删其他账号/站点', () async {
    final store = _MemoryStore();
    var deleteCalls = 0;
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 2,
        hasAvatar: true,
        avatarHandler: (req) async {
          if (req.method == 'DELETE') {
            deleteCalls++;
            return _json({'ok': true, 'avatarVersion': 3});
          }
          return http.Response.bytes([1], 200);
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final current = await writeAvatarCache('cn_${_uuidCn}_v2.img', [1]);
    final old = await writeAvatarCache('cn_${_uuidCn}_v1.img', [1]);
    final otherAccount = await writeAvatarCache('cn_other_v2.img', [2]);
    final otherSite = await writeAvatarCache('global_${_uuidCn}_v2.img', [3]);

    await service.resetAvatar();
    expect(deleteCalls, 1);
    expect(service.account?.avatarVersion, 3);
    expect(service.account?.hasAvatar, isFalse);
    expect(service.cachedAvatarFile, isNull);
    expect(await current.exists(), isFalse);
    expect(await old.exists(), isFalse);
    expect(await otherAccount.exists(), isTrue);
    expect(await otherSite.exists(), isTrue);
    final persisted =
        jsonDecode(store.data['fnthink.account.session.cn']!) as Map;
    expect((persisted['account'] as Map)['avatarVersion'], 3);
    expect((persisted['account'] as Map)['hasAvatar'], false);
    expect(await service.loadCachedAvatarFile(), isNull);
  });

  test('logout 清理当前站点当前账号的头像缓存，保留其他文件', () async {
    final store = _MemoryStore();
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 2,
        hasAvatar: true,
        avatarHandler: (req) async {
          if (req.url.path == '/api/account/logout') {
            return _json({'ok': true});
          }
          return http.Response.bytes([1], 200);
        },
        extra: (req) async {
          if (req.url.path == '/api/account/logout') {
            return _json({'ok': true});
          }
          return _json({'ok': false, 'error': 'not_found'}, status: 404);
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');
    final current = await writeAvatarCache('cn_${_uuidCn}_v2.img', [1]);
    final otherAccount = await writeAvatarCache('cn_other_v2.img', [2]);
    final otherSite = await writeAvatarCache('global_${_uuidCn}_v2.img', [3]);

    await service.logout();
    expect(service.isLoggedIn, isFalse);
    expect(await current.exists(), isFalse);
    expect(await otherAccount.exists(), isTrue);
    expect(await otherSite.exists(), isTrue);
  });

  test('登出途中头像下载才返回时不得把缓存文件重新写回磁盘', () async {
    final store = _MemoryStore();
    final getStarted = Completer<void>();
    final releaseGet = Completer<http.Response>();
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 1,
        hasAvatar: true,
        avatarHandler: (req) async {
          if (req.method == 'GET') {
            if (!getStarted.isCompleted) getStarted.complete();
            return releaseGet.future;
          }
          return _json({'ok': false, 'error': 'not_found'}, status: 404);
        },
        extra: (req) async {
          if (req.url.path == '/api/account/logout') {
            return _json({'ok': true});
          }
          return _json({'ok': false, 'error': 'not_found'}, status: 404);
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');

    final pending = service.fetchAvatarIfNeeded();
    await getStarted.future;
    await service.logout();
    expect(service.isLoggedIn, isFalse);

    releaseGet.complete(http.Response.bytes(const [1, 2, 3], 200));
    await pending;

    final dir = Directory(
      '${tempDir.path}${Platform.pathSeparator}account_avatars',
    );
    final leftovers = await dir.exists()
        ? await dir
              .list()
              .where((e) => e.path.contains('cn_${_uuidCn}_'))
              .toList()
        : <FileSystemEntity>[];
    expect(leftovers, isEmpty, reason: '登出后迟到的头像响应不得把缓存文件重新写回磁盘');
    expect(service.cachedAvatarFile, isNull);
  });

  test('旧版本下载途中本机上传新版本后，迟到旧响应不得删新版本缓存', () async {
    final store = _MemoryStore();
    final getStarted = Completer<void>();
    final releaseGet = Completer<http.Response>();
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 1,
        hasAvatar: true,
        avatarHandler: (req) async {
          if (req.method == 'POST') {
            return _json({
              'ok': true,
              'avatarVersion': 2,
              'mime': 'image/png',
              'size': 4,
            });
          }
          if (!getStarted.isCompleted) getStarted.complete();
          return releaseGet.future;
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');

    final oldFetch = service.fetchAvatarIfNeeded();
    await getStarted.future;
    await service.uploadAvatar(
      Uint8List.fromList(const [9, 9, 9, 9]),
      'image/png',
    );
    expect(service.account?.avatarVersion, 2);

    releaseGet.complete(http.Response.bytes(const [1, 1], 200));
    await oldFetch;

    final v2 = File(
      '${tempDir.path}${Platform.pathSeparator}account_avatars${Platform.pathSeparator}cn_${_uuidCn}_v2.img',
    );
    expect(await v2.exists(), isTrue, reason: '新版本缓存不应被迟到的旧下载清掉');
    expect(await v2.readAsBytes(), const [9, 9, 9, 9]);
    expect(service.cachedAvatarFile?.path, v2.path);
  });

  test('在途下载为旧版本时，refreshAccountAndAvatar 仍会继续拉最新版本落盘', () async {
    final store = _MemoryStore();
    final getStarted = Completer<void>();
    final releaseGet1 = Completer<http.Response>();
    var currentVersion = 1;
    var getCount = 0;
    final service = buildService(
      store: store,
      handler: loginHandler(
        avatarVersion: 1,
        hasAvatar: true,
        avatarHandler: (req) async {
          getCount++;
          if (getCount == 1) {
            if (!getStarted.isCompleted) getStarted.complete();
            return releaseGet1.future;
          }
          return http.Response.bytes(const [2, 2], 200);
        },
        extra: (req) async {
          if (req.url.path == '/api/account/me') {
            return _json({
              'ok': true,
              'account': _accountJson(
                avatarVersion: currentVersion,
                hasAvatar: true,
              ),
            });
          }
          return _json({'ok': false, 'error': 'not_found'}, status: 404);
        },
      ),
    );
    addTearDown(service.dispose);
    await service.init();
    await service.login(identifier: 'alice', password: 'pw');

    final f1 = service.fetchAvatarIfNeeded();
    await getStarted.future;
    currentVersion = 2;
    final f2 = service.refreshAccountAndAvatar();
    releaseGet1.complete(http.Response.bytes(const [1, 1], 200));
    await Future.wait([f1, f2]);

    expect(service.account?.avatarVersion, 2);
    final cached = service.cachedAvatarFile;
    expect(cached, isNotNull);
    expect(cached!.path, endsWith('cn_${_uuidCn}_v2.img'));
    expect(await cached.readAsBytes(), const [2, 2]);
  });
}
