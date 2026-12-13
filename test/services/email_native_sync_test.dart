import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:notice_transmit/services/email_service.dart';
import 'package:notice_transmit/services/platform_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/source_guards.dart';

/// B18（2026-12-13，维护者拍板**方案 A**）：邮件族的 `loadChannels()` 不同步原生。
///
/// 病灶：`_migrateFromLegacyStorage` 只落库、不写原生镜像 ⇒ 老版本升级后，界面有通道
/// 而原生镜像还是旧的/空的 ⇒ 邮件一条都不发，直到用户下一次保存才自愈（从不编辑邮件
/// 通道的用户就一直不发）。
///
/// 修法：**只有迁移那一条路**补一次原生同步。读路径其余部分仍然不写 —— 给读路径加写
/// 副作用会让 `saveChannel` / `deleteChannel` / `setEnabled`（「先 load 再 save」）每次
/// 单条写同步两次，备份导出与冲突检测也各写一次。
///
/// 顺带堵住同一条路上的第二个洞：迁移返回的是**旧存储的 camelCase 形状**，而
/// `loadChannels` 走的是 `fromDbRow`（snake_case）—— 直接交出去，那一次拿到的通道是
/// 「host / 账号 / 收发件人全空、只剩 id 和密码」的残废行，再同步到原生镜像就是
/// 拿残废配置去发信。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Map<String, dynamic>> nativeCalls;

  setUp(() {
    nativeCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppChannels.notification, (call) async {
          if (call.method == 'setEmailChannels') {
            nativeCalls.add(Map<String, dynamic>.from(call.arguments as Map));
          }
          return <String, dynamic>{'secure': true};
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppChannels.notification, null);
  });

  // 旧存储里的一条通道：`EmailChannel.toMap(includePassword: true)` 的 camelCase 形状。
  Map<String, dynamic> legacyChannel() => <String, dynamic>{
    'id': 'em_legacy_1',
    'name': '我的邮箱',
    'enabled': true,
    'role': 'primary',
    'smtpHost': 'smtp.example.com',
    'smtpPort': 465,
    'username': 'u@example.com',
    'password': 'auth-code',
    'fromEmail': 'u@example.com',
    'toEmail': 'to@example.com',
    'useSSL': true,
  };

  // 库里的行（snake_case）—— 真实 `saveEmailChannels` 归一后的形状。
  Map<String, dynamic> dbRow() => <String, dynamic>{
    'id': 'em_db_1',
    'name': '我的邮箱',
    'enabled': 1,
    'role': 'primary',
    'smtp_host': 'smtp.example.com',
    'smtp_port': 465,
    'username': 'u@example.com',
    'password': 'auth-code',
    'from_email': 'u@example.com',
    'to_email': 'to@example.com',
    'use_ssl': 1,
  };

  test('迁移成功 ⇒ 原生镜像立刻跟上，且推的是完整配置（不是残废行）', () async {
    SharedPreferences.setMockInitialValues({
      'email_channels': [jsonEncode(legacyChannel())],
    });
    final store = _FakeStore();
    final service = EmailService(store: store);

    final channels = await service.loadChannels();

    expect(channels, hasLength(1));
    expect(
      channels.single.smtpHost,
      'smtp.example.com',
      reason: '迁移返回的必须是从库里回读的 snake_case 行，不能是旧存储的 camelCase 原件',
    );
    expect(channels.single.username, 'u@example.com');
    expect(channels.single.toEmail, 'to@example.com');

    expect(nativeCalls, hasLength(1), reason: '迁移那条路必须补一次原生同步');
    final pushed = (nativeCalls.single['channels'] as List).single as Map;
    expect(pushed['smtpHost'], 'smtp.example.com');
    expect(pushed['username'], 'u@example.com');
    expect(pushed['password'], 'auth-code', reason: '原生镜像要含密码，否则后台发不出信');
  });

  test('库里已有数据 ⇒ 读路径一个字节都不写原生', () async {
    SharedPreferences.setMockInitialValues({});
    final store = _FakeStore(rows: [dbRow()]);
    final service = EmailService(store: store);

    await service.loadChannels();

    expect(
      nativeCalls,
      isEmpty,
      reason: '进页 / 备份导出 / 冲突检测都走这一条 —— 给读路径加写副作用就是 B18 担心的那个代价',
    );
  });

  test('库空、旧存储也空 ⇒ 既不迁移也不同步', () async {
    SharedPreferences.setMockInitialValues({});
    final store = _FakeStore();
    final service = EmailService(store: store);

    final channels = await service.loadChannels();

    expect(channels, isEmpty);
    expect(store.saveCalls, 0);
    expect(nativeCalls, isEmpty);
  });

  test('迁移后再次 load 走的是库，不再重复同步', () async {
    SharedPreferences.setMockInitialValues({
      'email_channels': [jsonEncode(legacyChannel())],
    });
    final store = _FakeStore();
    final service = EmailService(store: store);

    await service.loadChannels();
    expect(nativeCalls, hasLength(1));

    await service.loadChannels();
    expect(nativeCalls, hasLength(1), reason: '迁移是一次性的；之后每次 load 都该是纯读');
  });

  group('源码守卫：同步只挂在迁移那一条路上', () {
    final src = stripComments(
      File('${projectRoot()}/lib/services/email_service.dart')
          .readAsStringSync(),
    );

    test('loadChannels 的同步被 migrated 门控', () {
      expect(
        src,
        contains('if (migrated) await _syncToNative(channels);'),
        reason: '同步必须由 migrated 门控，否则读路径又带上了写副作用',
      );
      expect(
        src,
        contains('migrated = rows.isNotEmpty;'),
        reason: 'migrated 只能由「迁移真的搬回了数据」置位',
      );
    });

    test('迁移返回的是库里的行，不是旧存储的原件', () {
      expect(
        src,
        contains('return await _db.getEmailChannels();'),
        reason: '交出 camelCase 原件会被 fromDbRow 读成残废行，再同步到原生镜像',
      );
    });

    test('active_channels 那句注释不再把三族说成同一口径', () {
      final active = File('${projectRoot()}/lib/services/active_channels.dart')
          .readAsStringSync();
      expect(
        active,
        contains('邮件族不写'),
        reason: '那句「loadChannels() 会连带写原生」对邮件族不成立，必须在原地改口',
      );
    });
  });
}

/// 内存版 `EmailChannelStore`：`saveEmailChannels` 照抄真实实现的那次 camelCase → snake_case 归一。
class _FakeStore implements EmailChannelStore {
  _FakeStore({List<Map<String, dynamic>> rows = const []})
    : _rows = List.of(rows);

  List<Map<String, dynamic>> _rows;
  int saveCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> getEmailChannels() async => List.of(_rows);

  @override
  Future<void> saveEmailChannels(List<Map<String, dynamic>> channels) async {
    saveCalls++;
    _rows = channels
        .map(
          (c) => <String, dynamic>{
            'id': c['id']?.toString() ?? '',
            'name': c['name'] ?? '',
            'enabled': (c['enabled'] == true || c['enabled'] == 1) ? 1 : 0,
            'role': c['role']?.toString() ?? 'primary',
            'smtp_host': c['smtpHost'] ?? '',
            'smtp_port': c['smtpPort'] ?? 465,
            'username': c['username'] ?? '',
            'password': c['password'] ?? '',
            'from_email': c['fromEmail'] ?? '',
            'to_email': c['toEmail'] ?? '',
            'use_ssl': (c['useSSL'] != false) ? 1 : 0,
            'subject_template': c['subjectTemplate'],
            'body_template': c['bodyTemplate'],
          },
        )
        .toList();
  }
}
