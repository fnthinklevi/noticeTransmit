import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:notice_transmit/models/email_channel.dart';
import 'package:notice_transmit/services/email_service.dart';
import 'package:notice_transmit/services/platform_channel.dart';

import '../support/source_guards.dart';

/// 附录 B / B20：「原生没回话」≠「端点不可达」。
///
/// 邮件页三处测试入口（`_saveAndTest` / `_doEditorTest` / `_testChannel`）原先只看
/// `success == true` 就 `saveTestResult(id, false)`，于是 `EmailService.testEmail` 的
/// **三档**里有两档都被写成「不可达」：
///
/// | 档 | 触发 | 返回 |
/// |---|---|---|
/// | 原生回话 | 收到 Map | `{success, message?, answered: true}` |
/// | 原生没回 Map | 版本错配 / 缺桩 | `{success: false, answered: false}` |
/// | 调用抛异常 / 超时 | 引擎 detach / Activity 被回收 | `{success: false, exception, answered: false}` |
///
/// 写了「不可达」会被原生 `ChannelAvailability.readHealth` 读走 ⇒ 一条好通道从主备路由里
/// 被摘掉，直到 30 分钟时效过期。探测路（`channel_probe_service` 的不变量 3）、webhook 页、
/// app 页（B16）早就是同一口径 —— 邮件页是最后一处。
///
/// 三个终态的**原因键**（`message` / `exception` / 自检链的 `no-answer`）由 R22 的
/// `email_test_reason_contract_test` 守；这里守的是**要不要落单点**那一条。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = EmailChannel(
    id: 'em-1',
    name: '我的邮箱',
    smtpHost: 'smtp.example.com',
    smtpPort: 465,
    username: 'u@example.com',
    password: 'auth-code',
    fromEmail: 'u@example.com',
    toEmail: 'to@example.com',
  );

  late EmailService service;

  setUp(() {
    service = EmailService(store: _EmptyStore());
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppChannels.notification, null);
  });

  void stub(Future<Object?> Function(MethodCall) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppChannels.notification, (call) {
          return handler(call);
        });
  }

  group('testEmail 的 answered 三档', () {
    test('原生回话（成功）⇒ answered: true', () async {
      stub((_) async => {'success': true, 'message': 'ok'});
      final r = await service.testEmail(channel);
      expect(r?['success'], isTrue);
      expect(r?['answered'], isTrue);
      expect(r?['message'], 'ok');
    });

    test('原生回话（失败）⇒ answered: true —— 这一档照旧写不可达', () async {
      stub((_) async => {'success': false, 'message': '凭据无效'});
      final r = await service.testEmail(channel);
      expect(r?['success'], isFalse);
      expect(r?['answered'], isTrue, reason: '原生**回话说失败**不是「没回话」—— 它必须照旧落不可达');
    });

    test('原生没回 Map ⇒ answered: false', () async {
      stub((_) async => null);
      final r = await service.testEmail(channel);
      expect(r?['success'], isFalse);
      expect(r?['answered'], isFalse);
      expect(
        r?.containsKey('message'),
        isFalse,
        reason: '这一档不该凭空造一个原因（自检链靠「两个键都没有」认 no-answer）',
      );
      expect(r?.containsKey('exception'), isFalse);
    });

    test('调用抛异常 ⇒ answered: false 且带 exception', () async {
      stub((_) async => throw PlatformException(code: 'boom'));
      final r = await service.testEmail(channel);
      expect(r?['success'], isFalse);
      expect(r?['answered'], isFalse);
      expect(r?['exception'], isNotNull);
    });
  });

  group('源码守卫：三处入口都只在 answered 时落单点', () {
    final page = stripComments(
      librarySource(projectRoot(), 'lib/pages/email_settings_page.dart'),
    );

    /// 取成员体：从签名到下一个 2 空格缩进的成员。
    ///
    /// ⚠ 不用 `blockAfter`：那是从锚点起找第一个 `{` 再配对，而
    /// `_saveAndTest({required EmailChannel channel})` 的**命名参数**花括号就在签名里，
    /// 块会只剩签名那一行 ⇒ 断言全假红（R22 那条注释踩的是同形的记录类型）。
    String functionBody(String src, String sig) {
      final start = src.indexOf(sig);
      if (start < 0) return '';
      var end = src.length;
      for (final anchor in <String>[
        '\n  Future<',
        '\n  String ',
        '\n  void ',
        '\n  @override',
        '\n}',
      ]) {
        final i = src.indexOf(anchor, start + sig.length);
        if (i > start && i < end) end = i;
      }
      return src.substring(start, end);
    }

    /// 判据：返回违规清单（空 = 合格）。真实源码与反证样本共用同一把尺。
    List<String> violations(String src) {
      final bad = <String>[];
      final entries = <String>[
        'Future<void> _saveAndTest(',
        'Future<void> _doEditorTest(',
        'Future<void> _testChannel(',
      ];
      for (final sig in entries) {
        final body = functionBody(src, sig);
        if (body.isEmpty) {
          bad.add('找不到 $sig（签名改了 ⇒ 守卫口径要跟着改）');
          continue;
        }
        if (!body.contains("result?['answered'] == true")) {
          bad.add('$sig 没有 answered 门控（「没回话」会写成不可达）');
        }
        final gate = body.indexOf("result?['answered'] == true");
        final save = body.indexOf('saveTestResult(');
        if (save < 0) {
          bad.add('$sig 不再落单点（是撤回还是改口径，要说清楚）');
        } else if (gate > save) {
          bad.add('$sig 的 answered 门控出现在 saveTestResult 之后（等于没门控）');
        }
      }
      // 门控不能被写成「只认 success」—— 那正是旧写法。
      if (src.contains("result?['answered'] == false")) {
        bad.add('answered 判据写反了（false 才落单点）');
      }
      return bad;
    }

    test('三处入口都门控了', () {
      final bad = violations(page);
      expect(bad, isEmpty, reason: bad.join('\n'));
    });

    test('反证：摘掉一处门控必然报红', () {
      final mutated = page.replaceFirst(
        "if (result?['answered'] == true) {",
        'if (true) {',
      );
      expect(mutated, isNot(page), reason: '反证样本没有真的摘掉门控');
      final bad = violations(mutated);
      expect(
        bad.any((v) => v.contains('没有 answered 门控')),
        isTrue,
        reason: '判据放过了「摘掉门控」：$bad',
      );
    });

    test('反证：testEmail 不再返回 answered 必然报红', () {
      final service = stripComments(
        librarySource(projectRoot(), 'lib/services/email_service.dart'),
      );
      final body = blockAfter(
        service,
        'Future<Map<String, dynamic>?> testEmail(',
      );
      expect(body, isNotEmpty);
      expect(
        body.contains("'answered': true"),
        isTrue,
        reason: '原生回话那一档必须标 answered: true',
      );
      expect(
        body.contains("'answered': false"),
        isTrue,
        reason: '没回 Map / 抛异常两档必须标 answered: false',
      );
    });
  });
}

/// `testEmail` 不碰库，给一个空实现即可。
class _EmptyStore implements EmailChannelStore {
  @override
  Future<List<Map<String, dynamic>>> getEmailChannels() async => [];

  @override
  Future<void> saveEmailChannels(List<Map<String, dynamic>> channels) async {}
}
