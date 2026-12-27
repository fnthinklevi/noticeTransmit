import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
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
  _FakeCredentials(FnthinkContract contract)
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
  String id = '00000000-0000-4000-8000-000000000042',
  String username = 'alice',
  String email = 'alice@example.test',
  bool totpEnabled = false,
  int avatarVersion = 0,
  bool hasAvatar = false,
}) => {
  'id': id,
  'username': username,
  'email': email,
  'emailVerifiedAt': 1700000000000,
  'totpEnabled': totpEnabled,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000000,
  'avatarVersion': avatarVersion,
  'hasAvatar': hasAvatar,
};

Future<Uint8List> _avatarPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 64, 48),
    ui.Paint()..color = const ui.Color(0xFF3366FF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(64, 48);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

DeviceSnapshot _snapshot() => const DeviceSnapshot(
  model: 'Pixel 9',
  brand: 'Google',
  osVersion: 'Android 16',
  sdkInt: 36,
  network: 'wifi',
  batteryLevel: 88,
  capturedAtMs: 1766731200000,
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

  Future<void> pumpAccount(
    WidgetTester tester,
    FnthinkAccountService service, {
    Future<String?> Function(BuildContext, String)? captchaOpener,
    Future<String?> Function(BuildContext, FnthinkAccountService)? scanOpener,
    Future<Uint8List?> Function()? avatarPicker,
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: AccountPage(
          service: service,
          captchaOpener: captchaOpener,
          scanOpener: scanOpener,
          avatarPicker: avatarPicker,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> waitForWidgetWithIo(
    WidgetTester tester,
    Finder finder, {
    int tries = 80,
  }) async {
    for (var i = 0; i < tries && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('账号页未登录：登录表单、忘记密码与返回登录', (tester) async {
    final service = FnthinkAccountService(
      client: MockClient((_) async => _json({'ok': true})),
      store: _MemoryStore(),
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);

    expect(find.text('账号与设备'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-site-cn')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-site-global')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-site-custom-add')),
      findsOneWidget,
    );
    final cnTitle = tester.widget<Text>(
      find.byKey(const ValueKey('account-site-cn-title')),
    );
    expect(cnTitle.data, '中国站');
    expect(cnTitle.textAlign, TextAlign.center);
    final globalTitle = tester.widget<Text>(
      find.byKey(const ValueKey('account-site-global-title')),
    );
    expect(globalTitle.data, '全球站');
    expect(globalTitle.textAlign, TextAlign.center);
    expect(find.byKey(const ValueKey('account-identifier')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-password')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-login-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account-forgot-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-forgot-email')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-forgot-submit')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account-back-login')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-login-button')), findsOneWidget);
  });

  testWidgets('登录密码错误后要求验证码，带 token 重试进入已登录', (tester) async {
    var loginCalls = 0;
    String? secondCaptcha;
    final store = _MemoryStore();
    final creds = _FakeCredentials(contract);
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        if (req.url.path == '/api/account/login') {
          loginCalls++;
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          if (loginCalls == 1) {
            return _json({
              'ok': false,
              'error': 'invalid_credentials',
              'captchaRequired': true,
              'resetCaptcha': true,
            }, status: 401);
          }
          secondCaptcha = body['captchaToken'] as String?;
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {
              'set-cookie': 'fn_account_sid=cookie-1; Path=/; HttpOnly',
            },
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/me') {
          return _json({'ok': true, 'account': _accountJson()});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => creds,
      now: () => DateTime.utc(2026, 12, 26, 12),
      nonceGenerator: () => 'nonce-fixed-123456',
    );
    addTearDown(service.dispose);
    await pumpAccount(
      tester,
      service,
      captchaOpener: (context, baseUrl) async => 'captcha-token-1',
    );

    await tester.enterText(
      find.byKey(const ValueKey('account-identifier')),
      'alice',
    );
    await tester.enterText(
      find.byKey(const ValueKey('account-password')),
      'wrong',
    );
    await tester.tap(find.byKey(const ValueKey('account-login-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-login-error')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-captcha-button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('account-captcha-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-captcha-ok')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account-login-button')));
    await tester.pumpAndSettle();
    expect(loginCalls, 2);
    expect(secondCaptcha, 'captcha-token-1');
    expect(find.byKey(const ValueKey('account-me-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-binding-desc')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-bind-scan')), findsOneWidget);
  });

  testWidgets('2FA 登录：先进入验证码视图，提交后进入已登录', (tester) async {
    var verifyCalls = 0;
    final store = _MemoryStore();
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        if (req.url.path == '/api/account/login') {
          return _json({
            'ok': true,
            'twoFactorRequired': true,
            'challengeToken': 'challenge-1',
            'expiresInSeconds': 300,
          });
        }
        if (req.url.path == '/api/account/login/2fa') {
          verifyCalls++;
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          expect(body['challengeToken'], 'challenge-1');
          expect(body['code'], '123456');
          return _json(
            {'ok': true, 'account': _accountJson(totpEnabled: true)},
            headers: {
              'set-cookie': 'fn_account_sid=cookie-2fa; Path=/; HttpOnly',
            },
          );
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': []});
        }
        if (req.url.path == '/api/account/me') {
          return _json({
            'ok': true,
            'account': _accountJson(totpEnabled: true),
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);

    await tester.enterText(
      find.byKey(const ValueKey('account-identifier')),
      'alice',
    );
    await tester.enterText(
      find.byKey(const ValueKey('account-password')),
      'pw',
    );
    await tester.tap(find.byKey(const ValueKey('account-login-button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('account-two-factor-hint')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('account-2fa-code')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey('account-2fa-button')));
    await tester.pumpAndSettle();
    expect(verifyCalls, 1);
    expect(find.byKey(const ValueKey('account-me-status')), findsOneWidget);
  });

  testWidgets('登录后扫码绑定本机、关闭状态可见并更新绑定', (tester) async {
    final creds = _FakeCredentials(contract);
    final localCode = creds.ensureAddressCode();
    final store = _MemoryStore();
    final bindBodies = <Map<String, Object?>>[];
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {
              'set-cookie': 'fn_account_sid=cookie-bind; Path=/; HttpOnly',
            },
          );
        }
        if (path == '/api/account/me') {
          return _json({'ok': true, 'account': _accountJson()});
        }
        if (path == '/api/account/devices') {
          final bound = bindBodies.isNotEmpty;
          return _json({
            'ok': true,
            'devices': bound
                ? [
                    {
                      'addressCode': (await localCode).value,
                      'displayName': bindBodies.last['alias'],
                      'alias': bindBodies.last['alias'],
                      'registeredName': 'Pixel 9',
                      'name': 'Pixel 9',
                      'role': 'owner',
                      'presence': 'online',
                      'statusVisible': bindBodies.last['statusVisible'],
                      'sameAccountL1': bindBodies.last['sameAccountL1'],
                      'archiveEnabled': bindBodies.last['archiveEnabled'],
                      'boundAt': 1766731000000,
                      'status': null,
                    },
                  ]
                : <Object>[],
          });
        }
        if (path == '/api/account/devices/bind') {
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          bindBodies.add(body);
          return _json({
            'ok': true,
            'device': {
              'addressCode': body['addressCode'],
              'alias': body['alias'],
              'displayName': body['alias'],
              'statusVisible': body['statusVisible'],
              'sameAccountL1': body['sameAccountL1'],
              'archiveEnabled': body['archiveEnabled'],
              'boundAt': 1766731000000,
            },
          });
        }
        if (path == '/api/account/devices/status') {
          return _json({'ok': true, 'stored': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => creds,
      snapshotReader: () async => _snapshot(),
      signer: (_) async => base64Encode(utf8.encode('sig')),
      now: () => DateTime.utc(2026, 12, 26, 12),
      nonceGenerator: () => 'nonce-fixed-123456',
    );
    addTearDown(service.dispose);
    final code = (await localCode).value;
    await pumpAccount(
      tester,
      service,
      scanOpener: (context, accountService) async => code,
    );

    await tester.enterText(
      find.byKey(const ValueKey('account-identifier')),
      'alice',
    );
    await tester.enterText(
      find.byKey(const ValueKey('account-password')),
      'pw',
    );
    await tester.tap(find.byKey(const ValueKey('account-login-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-bind-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account-bind-scan')));
    await tester.pumpAndSettle();
    final addressField = tester.widget<TextField>(
      find.byKey(const ValueKey('account-bind-address')),
    );
    expect(addressField.controller?.text.replaceAll(' ', ''), code);

    await tester.enterText(
      find.byKey(const ValueKey('account-bind-alias')),
      '主力机',
    );
    expect(
      find.byKey(const ValueKey('account-bind-same-account-l1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('account-bind-archive-enabled')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('account-bind-same-account-l1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('account-bind-archive-enabled')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-bind-button')));
    await tester.pumpAndSettle();
    expect(bindBodies, hasLength(1));
    expect(bindBodies.single['addressCode'], code);
    expect(bindBodies.single['alias'], '主力机');
    expect(bindBodies.single['statusVisible'], isTrue);
    expect(bindBodies.single['sameAccountL1'], isTrue);
    expect(bindBodies.single['archiveEnabled'], isTrue);
    expect(
      find.byKey(const ValueKey('account-trusted-switch')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('account-archive-queue-status')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('account-bound-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-bound-alias')), findsOneWidget);

    // 关闭状态可见后更新绑定，绑定态改走不可见提示。
    await tester.tap(find.byKey(const ValueKey('account-bind-status-visible')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-rebind-button')));
    await tester.pumpAndSettle();
    expect(bindBodies, hasLength(2));
    expect(bindBodies.last['statusVisible'], isFalse);
    expect(
      find.byKey(const ValueKey('account-status-hidden-hint')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('account-bind-info')), findsOneWidget);
  });

  testWidgets('未绑定页「填入本机地址码」：未生成时显式生成并填入，已生成不换码', (tester) async {
    final creds = _FakeCredentials(contract);
    final bindBodies = <Map<String, Object?>>[];
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/account/login') {
          return _json(
            {'ok': true, 'account': _accountJson()},
            headers: {
              'set-cookie': 'fn_account_sid=cookie-fill; Path=/; HttpOnly',
            },
          );
        }
        if (path == '/api/account/me') {
          return _json({'ok': true, 'account': _accountJson()});
        }
        if (path == '/api/account/devices') {
          return _json({'ok': true, 'devices': <Object>[]});
        }
        if (path == '/api/account/devices/bind') {
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          bindBodies.add(body);
          return _json({
            'ok': true,
            'device': {
              'addressCode': body['addressCode'],
              'alias': body['alias'],
              'displayName': body['alias'],
              'statusVisible': body['statusVisible'],
              'sameAccountL1': body['sameAccountL1'],
              'archiveEnabled': body['archiveEnabled'],
              'boundAt': 1766731000000,
            },
          });
        }
        if (path == '/api/account/devices/status') {
          return _json({'ok': true, 'stored': true});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: _MemoryStore(),
      contracts: loader,
      credentialsBuilder: () async => creds,
      snapshotReader: () async => _snapshot(),
      signer: (_) async => base64Encode(utf8.encode('sig')),
      now: () => DateTime.utc(2026, 12, 26, 12),
      nonceGenerator: () => 'nonce-fixed-123456',
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);
    expect(creds.code, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('account-identifier')),
      'alice',
    );
    await tester.enterText(
      find.byKey(const ValueKey('account-password')),
      'pw',
    );
    await tester.tap(find.byKey(const ValueKey('account-login-button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('account-bind-fill-local')),
      findsOneWidget,
    );
    expect(find.textContaining('本机地址码尚未生成'), findsOneWidget);
    expect(creds.code, isNull, reason: '未点「填入本机地址码」不得顺手生成');

    await tester.tap(find.byKey(const ValueKey('account-bind-fill-local')));
    await tester.pumpAndSettle();
    final generated = creds.code!;
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('account-bind-address')),
    );
    expect(field.controller?.text, generated.formatted);
    expect(find.text('本机地址码：${generated.formatted}'), findsOneWidget);

    // 已生成后再点仍用同一枚地址码，不换码。
    await tester.tap(find.byKey(const ValueKey('account-bind-fill-local')));
    await tester.pumpAndSettle();
    expect(creds.code, generated);

    await tester.tap(find.byKey(const ValueKey('account-bind-button')));
    await tester.pumpAndSettle();
    expect(bindBodies, hasLength(1));
    expect(bindBodies.single['addressCode'], generated.value);
  });

  testWidgets('账号页头像：本机压缩上传后提示成功、显示恢复默认按钮', (tester) async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'cn';
    store.data['fnthink.account.session.cn'] = jsonEncode({
      'site': 'cn',
      'cookie': 'cookie-avatar',
      'account': _accountJson(),
    });
    final tempDir = Directory.systemTemp.createTempSync('account_page_avatar_');
    addTearDown(() {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows 上图片句柄可能延后释放。
      }
    });
    final uploadBodies = <Map<String, Object?>>[];
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/account/me') {
          return _json({'ok': true, 'account': _accountJson()});
        }
        if (path == '/api/account/devices') {
          return _json({'ok': true, 'devices': <Object>[]});
        }
        if (path == '/api/account/me/avatar' && req.method == 'POST') {
          uploadBodies.add(
            (jsonDecode(req.body) as Map).cast<String, Object?>(),
          );
          return _json({
            'ok': true,
            'avatarVersion': 1,
            'mime': 'image/png',
            'size': 100,
          });
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
      avatarDirectoryBuilder: () async => tempDir,
    );
    addTearDown(service.dispose);
    final png = await tester.runAsync(_avatarPng);
    await pumpAccount(tester, service, avatarPicker: () async => png);

    expect(find.byKey(const ValueKey('account-avatar')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-avatar-hint')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-avatar-change')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-avatar-reset')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('account-avatar-change')));
    await tester.pump();
    await waitForWidgetWithIo(
      tester,
      find.byKey(const ValueKey('account-me-info')),
    );
    expect(uploadBodies, hasLength(1));
    final body = uploadBodies.single;
    expect(body['mime'], 'image/png');
    final encoded = body['imageBase64'] as String?;
    expect(encoded, isNotEmpty);
    expect(base64Decode(encoded!).length, lessThanOrEqualTo(65536));
    expect(service.account?.avatarVersion, 1);
    expect(service.account?.hasAvatar, isTrue);
    final l10n = AppLocalizations.of(tester.element(find.byType(AccountPage)));
    expect(find.byKey(const ValueKey('account-me-info')), findsOneWidget);
    expect(find.text(l10n.accountAvatarUpdated), findsOneWidget);
    expect(find.byKey(const ValueKey('account-avatar-reset')), findsOneWidget);
  });

  testWidgets('账号页恢复默认头像：二次确认，取消不发请求，确认后隐藏按钮并提示', (tester) async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'cn';
    store.data['fnthink.account.session.cn'] = jsonEncode({
      'site': 'cn',
      'cookie': 'cookie-avatar',
      'account': _accountJson(avatarVersion: 1, hasAvatar: true),
    });
    final tempDir = Directory.systemTemp.createTempSync('account_page_reset_');
    addTearDown(() {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows 上图片句柄可能延后释放。
      }
    });
    final png = await tester.runAsync(_avatarPng);
    var deleteCalls = 0;
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/account/me') {
          return _json({
            'ok': true,
            'account': _accountJson(avatarVersion: 1, hasAvatar: true),
          });
        }
        if (path == '/api/account/devices') {
          return _json({'ok': true, 'devices': <Object>[]});
        }
        if (path == '/api/account/me/avatar') {
          if (req.method == 'DELETE') {
            deleteCalls++;
            return _json({'ok': true, 'avatarVersion': 2});
          }
          return http.Response.bytes(
            png!,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
      avatarDirectoryBuilder: () async => tempDir,
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);
    expect(find.byKey(const ValueKey('account-avatar-reset')), findsOneWidget);

    final l10n = AppLocalizations.of(tester.element(find.byType(AccountPage)));
    await tester.tap(find.byKey(const ValueKey('account-avatar-reset')));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    expect(find.text(l10n.accountAvatarResetConfirmTitle), findsOneWidget);
    expect(find.text(l10n.accountAvatarResetConfirmBody), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(CupertinoAlertDialog),
        matching: find.text(l10n.cancel),
      ),
    );
    await tester.pumpAndSettle();
    expect(deleteCalls, 0);
    expect(find.byKey(const ValueKey('account-avatar-reset')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account-avatar-reset')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(CupertinoAlertDialog),
        matching: find.text(l10n.accountAvatarReset),
      ),
    );
    await tester.pump();
    await waitForWidgetWithIo(
      tester,
      find.byKey(const ValueKey('account-me-info')),
    );
    expect(deleteCalls, 1);
    expect(service.account?.avatarVersion, 2);
    expect(service.account?.hasAvatar, isFalse);
    expect(find.byKey(const ValueKey('account-me-info')), findsOneWidget);
    expect(find.text(l10n.accountAvatarResetDone), findsOneWidget);
    expect(find.byKey(const ValueKey('account-avatar-reset')), findsNothing);
  });

  testWidgets('账号页头像：选图失败与坏图分别显示读取失败与无效图片提示', (tester) async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'cn';
    store.data['fnthink.account.session.cn'] = jsonEncode({
      'site': 'cn',
      'cookie': 'cookie-avatar',
      'account': _accountJson(),
    });
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        if (req.url.path == '/api/account/me') {
          return _json({'ok': true, 'account': _accountJson()});
        }
        if (req.url.path == '/api/account/devices') {
          return _json({'ok': true, 'devices': <Object>[]});
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
    );
    addTearDown(service.dispose);
    await pumpAccount(
      tester,
      service,
      avatarPicker: () async => throw StateError('read failed'),
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(AccountPage)));
    await tester.tap(find.byKey(const ValueKey('account-avatar-change')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-me-error')), findsOneWidget);
    expect(find.text(l10n.accountAvatarReadFailed), findsOneWidget);

    await pumpAccount(
      tester,
      service,
      avatarPicker: () async => Uint8List.fromList([1, 2, 3]),
    );
    await tester.tap(find.byKey(const ValueKey('account-avatar-change')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-me-error')), findsOneWidget);
    expect(find.text(l10n.accountAvatarInvalid), findsOneWidget);
  });
  testWidgets('账号页手动刷新：首轮头像拉取失败后点击刷新会重试拉取并显示头像', (tester) async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'cn';
    store.data['fnthink.account.session.cn'] = jsonEncode({
      'site': 'cn',
      'cookie': 'cookie-avatar',
      'account': _accountJson(avatarVersion: 1, hasAvatar: true),
    });
    final tempDir = Directory.systemTemp.createTempSync(
      'account_page_refresh_avatar_',
    );
    addTearDown(() {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows 上图片句柄可能延后释放，不阻塞测试结束。
      }
    });
    var avatarGetCount = 0;
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/account/me') {
          return _json({
            'ok': true,
            'account': _accountJson(avatarVersion: 1, hasAvatar: true),
          });
        }
        if (path == '/api/account/devices') {
          return _json({'ok': true, 'devices': <Object>[]});
        }
        if (path == '/api/account/me/avatar' && req.method == 'GET') {
          avatarGetCount++;
          if (avatarGetCount == 1) {
            return _json({
              'ok': false,
              'error': 'too_many_attempts',
            }, status: 429);
          }
          return http.Response.bytes(
            const [9, 8, 7],
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return _json({'ok': false, 'error': 'not_found'}, status: 404);
      }),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
      avatarDirectoryBuilder: () async => tempDir,
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);
    await waitForWidgetWithIo(
      tester,
      find.byKey(const ValueKey('account-avatar')),
    );
    for (var i = 0; i < 80 && avatarGetCount == 0; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(avatarGetCount, 1);
    expect(service.cachedAvatarFile, isNull);

    final refreshBtn = find.byKey(const ValueKey('account-refresh-button'));
    await tester.ensureVisible(refreshBtn);
    await tester.pumpAndSettle();
    await tester.tap(refreshBtn);
    for (var i = 0; i < 80 && service.cachedAvatarFile == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(avatarGetCount, greaterThanOrEqualTo(2));
    expect(service.cachedAvatarFile, isNotNull);
  });

  testWidgets('自定义站点：未启用入口露半在右，启用后自定义→中国→全球且全局卡露约43%', (tester) async {
    final service = FnthinkAccountService(
      client: MockClient((_) async => _json({'ok': true})),
      store: _MemoryStore(),
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);

    final scrollFinder = find.byKey(const ValueKey('account-site-scroll'));
    final viewport = tester.getRect(scrollFinder);
    final cnRect = tester.getRect(
      find.byKey(const ValueKey('account-site-cn')),
    );
    final globalRect = tester.getRect(
      find.byKey(const ValueKey('account-site-global')),
    );
    final addRect = tester.getRect(
      find.byKey(const ValueKey('account-site-custom-add')),
    );
    expect(cnRect.right, lessThanOrEqualTo(globalRect.left));
    expect(globalRect.right, lessThanOrEqualTo(addRect.left));
    expect(addRect.left, greaterThan(viewport.left));
    expect(addRect.right, greaterThan(viewport.right));
    final addVisible = (viewport.right - addRect.left).clamp(
      0.0,
      addRect.width,
    );
    expect(addVisible / addRect.width, closeTo(0.5, 0.03));

    // 滑出窄入口并点击，进入自定义站点设置页。
    await tester.drag(scrollFinder, const Offset(-70, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-site-custom-add')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('account-custom-site-url')),
      findsOneWidget,
    );

    // 非 HTTPS 地址被拒绝并给出错误提示。
    await tester.enterText(
      find.byKey(const ValueKey('account-custom-site-url')),
      'http://bad.example.test',
    );
    final saveBtn = find.byKey(const ValueKey('account-custom-site-save'));
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('account-custom-site-error')),
      findsOneWidget,
    );
    expect(service.customSiteEnabled, isFalse);

    // 省略 scheme 的合法 HTTPS 地址保存后启用并返回账号页。
    await tester.enterText(
      find.byKey(const ValueKey('account-custom-site-url')),
      'account.example.test',
    );
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    expect(service.customSiteEnabled, isTrue);
    expect(service.site, FnthinkAccountSite.custom);
    expect(service.customSiteUrl, 'https://account.example.test');
    expect(find.byKey(const ValueKey('account-site-custom')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-site-custom-add')), findsNothing);
    expect(
      find.byKey(const ValueKey('account-site-custom-manage')),
      findsOneWidget,
    );
    expect(find.text('account.example.test'), findsOneWidget);

    final customRect = tester.getRect(
      find.byKey(const ValueKey('account-site-custom')),
    );
    final cnRect2 = tester.getRect(
      find.byKey(const ValueKey('account-site-cn')),
    );
    final globalRect2 = tester.getRect(
      find.byKey(const ValueKey('account-site-global')),
    );
    final viewport2 = tester.getRect(
      find.byKey(const ValueKey('account-site-scroll')),
    );
    expect(customRect.right, lessThanOrEqualTo(cnRect2.left));
    expect(cnRect2.right, lessThanOrEqualTo(globalRect2.left));
    expect(globalRect2.left, lessThan(viewport2.right));
    expect(globalRect2.right, greaterThan(viewport2.right));
    final globalVisible = (viewport2.right - globalRect2.left).clamp(
      0.0,
      globalRect2.width,
    );
    expect(globalVisible / globalRect2.width, closeTo(0.43, 0.03));
    for (final key in const [
      'account-site-custom-title',
      'account-site-cn-title',
      'account-site-global-title',
    ]) {
      final title = tester.widget<Text>(find.byKey(ValueKey(key)));
      expect(title.textAlign, TextAlign.center, reason: key);
    }
  });

  testWidgets('自定义站点：管理入口可修改并二次确认停用，停用后回退中国站', (tester) async {
    final store = _MemoryStore();
    store.data[FnthinkAccountService.siteStoreKey] = 'custom';
    store.data[FnthinkAccountService.customSiteStoreKey] = jsonEncode({
      'baseUrl': 'https://account.example.test',
      'enabled': true,
    });
    final service = FnthinkAccountService(
      client: MockClient((_) async => _json({'ok': true})),
      store: store,
      contracts: loader,
      credentialsBuilder: () async => _FakeCredentials(contract),
    );
    addTearDown(service.dispose);
    await pumpAccount(tester, service);
    expect(service.site, FnthinkAccountSite.custom);
    expect(find.byKey(const ValueKey('account-site-custom')), findsOneWidget);

    final manage = find.byKey(const ValueKey('account-site-custom-manage'));
    await tester.ensureVisible(manage);
    await tester.tap(manage);
    await tester.pumpAndSettle();
    final urlField = tester.widget<TextField>(
      find.byKey(const ValueKey('account-custom-site-url')),
    );
    expect(urlField.controller?.text, 'https://account.example.test');

    final disable = find.byKey(const ValueKey('account-custom-site-disable'));
    await tester.ensureVisible(disable);
    await tester.tap(disable);
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CupertinoAlertDialog)),
    );
    await tester.tap(
      find.descendant(
        of: find.byType(CupertinoAlertDialog),
        matching: find.text(l10n.accountCustomSiteDisable),
      ),
    );
    await tester.pumpAndSettle();

    expect(service.customSiteEnabled, isFalse);
    expect(service.site, FnthinkAccountSite.cn);
    expect(service.customSiteUrl, 'https://account.example.test');
    expect(find.byKey(const ValueKey('account-site-custom')), findsNothing);
    expect(
      find.byKey(const ValueKey('account-site-custom-add')),
      findsOneWidget,
    );
  });
}
