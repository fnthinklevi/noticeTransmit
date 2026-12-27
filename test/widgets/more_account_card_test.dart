import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/more_account_card.dart';

const _uuidCn = '00000000-0000-4000-8000-0000000000c1';

class _MemoryStore implements FnthinkAccountStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

Map<String, Object?> _accountJson({
  String username = 'alice',
  String email = 'alice@example.test',
}) => {
  'id': _uuidCn,
  'username': username,
  'email': email,
  'emailVerifiedAt': 1700000000000,
  'totpEnabled': false,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000000,
  'avatarVersion': 0,
  'hasAvatar': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  FnthinkAccountService buildService(
    _MemoryStore store, {
    int meRequests = 0,
    List<String>? paths,
  }) {
    final loader = FnthinkContractLoader(readAsset: (_) async => '{}');
    return FnthinkAccountService(
      client: MockClient((req) async {
        paths?.add(req.url.path);
        if (req.url.path == '/api/account/me') {
          meRequests++;
          return http.Response(
            jsonEncode({'ok': true, 'account': _accountJson()}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path == '/api/account/devices') {
          return http.Response(
            jsonEncode({'ok': true, 'devices': <Object>[]}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({'ok': false, 'error': 'not_found'}),
          404,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      store: store,
      contracts: loader,
    );
  }

  void seedSession(_MemoryStore store) {
    store.data[FnthinkAccountService.siteStoreKey] = 'cn';
    store.data['fnthink.account.session.cn'] = jsonEncode({
      'site': 'cn',
      'cookie': 'cn-cookie',
      'account': _accountJson(),
    });
  }

  Future<void> pumpCard(
    WidgetTester tester,
    FnthinkAccountService service, {
    Future<void> Function()? onOpen,
  }) async {
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MoreAccountCard(
              accountService: service,
              onOpenAccount: onOpen,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('未登录态：头像在上、登录账号标题与副标题、整卡点击回调', (tester) async {
    final store = _MemoryStore();
    final service = buildService(store);
    addTearDown(service.dispose);
    var opened = 0;
    await pumpCard(tester, service, onOpen: () async => opened++);

    expect(find.byKey(const ValueKey('more-account-hero')), findsOne);
    expect(find.byKey(const ValueKey('more-account-guest-icon')), findsOne);
    expect(find.byKey(const ValueKey('more-account-guest-title')), findsOne);
    expect(find.byKey(const ValueKey('more-account-guest-subtitle')), findsOne);
    expect(find.byKey(const ValueKey('more-account-username')), findsNothing);
    expect(find.byKey(const ValueKey('more-account-bound-pill')), findsNothing);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MoreAccountCard)),
    );
    expect(find.text(l10n.accountLoginTitle), findsOne);
    expect(find.text(l10n.moreAccountGuestSubtitle), findsOne);
    final iconTop = tester
        .getTopLeft(find.byKey(const ValueKey('more-account-guest-icon')))
        .dy;
    final titleTop = tester
        .getTopLeft(find.byKey(const ValueKey('more-account-guest-title')))
        .dy;
    expect(iconTop, lessThan(titleTop));

    await tester.tap(find.byKey(const ValueKey('more-account-hero-tap')));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('已登录已绑定：头像在上、账号名在下、邮箱与已绑定胶囊、返回后刷新', (tester) async {
    final store = _MemoryStore();
    seedSession(store);
    store.data[FnthinkAccountService.bindingStoreKey] = jsonEncode({
      'site': 'cn',
      'accountId': _uuidCn,
      'accountUsername': 'alice',
      'addressCode': 'ABCD1234',
      'alias': '主力机',
      'statusVisible': false,
      'sameAccountL1': true,
      'archiveEnabled': true,
      'boundAtMs': 1700000000000,
      'trusted': false,
    });
    final paths = <String>[];
    final service = buildService(store, paths: paths);
    addTearDown(service.dispose);
    var opened = 0;
    await pumpCard(tester, service, onOpen: () async => opened++);

    expect(find.byKey(const ValueKey('more-account-hero')), findsOne);
    expect(find.byKey(const ValueKey('more-account-guest-icon')), findsNothing);
    expect(find.byKey(const ValueKey('more-account-chevron')), findsOne);
    expect(find.byKey(const ValueKey('more-account-username')), findsOne);
    expect(find.text('alice'), findsOne);
    expect(find.text('alice@example.test'), findsOne);
    expect(find.byKey(const ValueKey('more-account-bound-pill')), findsOne);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MoreAccountCard)),
    );
    expect(find.text(l10n.moreAccountBoundBadge), findsOne);
    expect(find.byKey(const ValueKey('account-avatar-fallback')), findsOne);
    expect(find.text('A'), findsOne);
    final avatarRect = tester.getRect(
      find.byKey(const ValueKey('more-account-avatar')),
    );
    expect(avatarRect.width, 88);
    expect(avatarRect.height, 88);
    final avatarTop = avatarRect.top;
    final usernameTop = tester
        .getTopLeft(find.byKey(const ValueKey('more-account-username')))
        .dy;
    final emailTop = tester
        .getTopLeft(find.byKey(const ValueKey('more-account-email')))
        .dy;
    expect(avatarTop, lessThan(usernameTop));
    expect(usernameTop, lessThan(emailTop));

    final before = paths.where((p) => p == '/api/account/me').length;
    await tester.tap(find.byKey(const ValueKey('more-account-hero-tap')));
    await tester.pumpAndSettle();
    expect(opened, 1);
    final after = paths.where((p) => p == '/api/account/me').length;
    expect(after, greaterThan(before));
  });

  testWidgets('已登录未绑定：不显示已绑定胶囊', (tester) async {
    final store = _MemoryStore();
    seedSession(store);
    final service = buildService(store);
    addTearDown(service.dispose);
    await pumpCard(tester, service);

    expect(find.text('alice'), findsOne);
    expect(find.byKey(const ValueKey('more-account-bound-pill')), findsNothing);
  });
  testWidgets('PageView 保活下切回「更多」tab（tabActive false→true）刷新账号与头像，停留不重复刷', (
    tester,
  ) async {
    final store = _MemoryStore();
    seedSession(store);
    final paths = <String>[];
    final service = buildService(store, paths: paths);
    addTearDown(service.dispose);

    Widget wrap(bool active) => AppRoot(
      locale: const Locale('zh'),
      dark: false,
      home: Scaffold(
        body: SingleChildScrollView(
          child: MoreAccountCard(accountService: service, tabActive: active),
        ),
      ),
    );

    await tester.pumpWidget(wrap(false));
    await tester.pumpAndSettle();
    final initialMe = paths.where((p) => p == '/api/account/me').length;

    await tester.pumpWidget(wrap(false));
    await tester.pumpAndSettle();
    expect(paths.where((p) => p == '/api/account/me').length, initialMe);

    await tester.pumpWidget(wrap(true));
    await tester.pumpAndSettle();
    final afterSwitch = paths.where((p) => p == '/api/account/me').length;
    expect(afterSwitch, greaterThan(initialMe));

    await tester.pumpWidget(wrap(true));
    await tester.pumpAndSettle();
    expect(paths.where((p) => p == '/api/account/me').length, afterSwitch);
  });
}
