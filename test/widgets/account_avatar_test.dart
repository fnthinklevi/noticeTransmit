import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/theme/app_colors.dart';
import 'package:notice_transmit/widgets/account_avatar.dart';
import 'package:notice_transmit/widgets/app_root.dart';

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

Future<Uint8List> _tinyPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 16, 16),
    ui.Paint()..color = const ui.Color(0xFF3366FF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(16, 16);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('首字母与配色索引：去空白取首 rune、空名回退问号、同名校稳定', () {
    expect(accountAvatarInitial('  alice '), 'A');
    expect(accountAvatarInitial('张三'), '张');
    expect(accountAvatarInitial('   '), '?');
    expect(accountAvatarInitial('😀abc'), '😀');
    expect(
      accountAvatarPaletteIndex('alice'),
      accountAvatarPaletteIndex(' alice '),
    );
    expect(
      accountAvatarPaletteIndex('alice'),
      inInclusiveRange(0, AppColors.avatarPalette.length - 1),
    );
    expect(accountAvatarPaletteIndex('bob'), isNonNegative);
  });

  testWidgets('没有服务或无头像时显示用户名首字母圆底', (tester) async {
    await tester.pumpWidget(
      const AppRoot(
        locale: Locale('zh'),
        dark: false,
        home: Scaffold(
          body: Center(child: AccountAvatar(service: null, username: 'alice')),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('account-avatar-fallback')), findsOne);
    expect(find.text('A'), findsOne);
  });

  testWidgets('已登录且有本地缓存时显示图片', timeout: const Timeout(Duration(seconds: 20)), (
    tester,
  ) async {
    final contractText = File('server/protocol/fnthink-v1.json')
        .readAsStringSync();
    final loader = FnthinkContractLoader(readAsset: (_) async => contractText);
    final tempDir = Directory.systemTemp.createTempSync('avatar_widget_');
    addTearDown(() {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows 上 Image.file 句柄可能延后释放，临时目录留给系统清理。
      }
    });
    final store = _MemoryStore();
    final service = FnthinkAccountService(
      client: MockClient((req) async {
        if (req.url.path == '/api/account/login') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'ok': true,
                'account': {
                  'id': _uuidCn,
                  'username': 'alice',
                  'email': 'alice@example.test',
                  'totpEnabled': false,
                  'avatarVersion': 1,
                  'hasAvatar': true,
                },
              }),
            ),
            200,
            headers: {
              'content-type': 'application/json; charset=utf-8',
              'set-cookie': 'fn_account_sid=cookie; Path=/; HttpOnly',
            },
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
      avatarDirectoryBuilder: () async => tempDir,
    );
    addTearDown(service.dispose);
    final file = await tester.runAsync(() async {
      await service.init();
      await service.login(identifier: 'alice', password: 'pw');
      final png = await _tinyPng();
      final dir = Directory(
        '${tempDir.path}${Platform.pathSeparator}account_avatars',
      );
      await dir.create(recursive: true);
      final file = File(
        '${dir.path}${Platform.pathSeparator}cn_${_uuidCn}_v1.img',
      );
      await file.writeAsBytes(png, flush: true);
      return file;
    });
    expect(file, isNotNull);

    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: Scaffold(
          body: Center(
            child: AccountAvatar(service: service, username: 'alice'),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    expect(
      find.byKey(ValueKey('account-avatar-image-${file!.path}')),
      findsOne,
    );
    expect(find.text('A'), findsNothing);
  });
}
