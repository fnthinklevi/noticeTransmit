import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// 组 3.4 / R22：`testEmail` 的三个终态在**每个消费侧**都要读全。
///
/// `EmailService.testEmail` 有三个出口：
/// 1. 原生回话 ⇒ `{success, message?}`（message 只在非空时才放进 Map）；
/// 2. 调用本身抛异常 / 超时 ⇒ `{success: false, exception}`；
/// 3. 原生没给 Map ⇒ `{success: false}`（两个原因键都没有）。
///
/// 消费侧有两个：邮件页的 `_testMessage`（先读 `exception` 再读 `message`，都没有就说
/// 「未知结果」）与自检链的 `_checkEmail`。旧写法里自检链**只读 `message`** ⇒
/// 「原生没回话」那一档在自检链上显示成**空原因** —— 既不是"对面说不行"，也不是
/// "没问到"，与别的族（`_outcomeOf` 的 `'no-answer'`）也不是同一档口径。
void main() {
  final root = projectRoot();
  final chain = stripComments(
    librarySource(root, 'lib/services/chain_self_check.dart'),
  );
  final service = stripComments(
    librarySource(root, 'lib/services/email_service.dart'),
  );
  final page = stripComments(
    librarySource(root, 'lib/pages/email_settings_page.dart'),
  );

  /// 判据：返回违规清单（空 = 合格）。真实源码与反证样本共用同一把尺。
  List<String> violations(String chainSrc, String serviceSrc) {
    final bad = <String>[];
    // ⚠ 锚点不能带上记录类型 `({bool ok, String message})`：那对花括号在签名里，
    //    blockAfter 从锚点起点找第一个 `{` 会落在记录类型上，块就只剩签名那一行
    //    ⇒ 断言全假红。所以锚点从 `_checkEmail(` 写起，让第一个 `{` 落在函数体上。
    final checkEmail = blockAfter(
      chainSrc,
      '_checkEmail(ActiveChannel channel) async',
    );
    if (!checkEmail.contains("result?['message']")) {
      bad.add('自检链 _checkEmail 不读 message');
    }
    if (!checkEmail.contains("result?['exception']")) {
      bad.add('自检链 _checkEmail 不读 exception（「原生没回话」会变成空原因）');
    }
    if (!checkEmail.contains("'no-answer'")) {
      bad.add('自检链 _checkEmail 没有 no-answer 兜底（与别的族不是同一档口径）');
    }
    final testEmail = blockAfter(
      serviceSrc,
      'Future<Map<String, dynamic>?> testEmail(',
    );
    if (!testEmail.contains("'message'")) {
      bad.add('testEmail 不再返回 message');
    }
    if (!testEmail.contains("'exception'")) {
      bad.add('testEmail 不再返回 exception');
    }
    return bad;
  }

  test('自检链与 testEmail 的三个终态对得上', () {
    final bad = violations(chain, service);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('邮件页 _testMessage 先读 exception 再读 message，都没有说「未知」', () {
    final body = blockAfter(page, 'String _testMessage(');
    expect(
      body.contains("result?['exception']"),
      isTrue,
      reason: '页面上丢了 exception 那一档',
    );
    expect(
      body.contains("result?['message']"),
      isTrue,
      reason: '页面上丢了 message 那一档',
    );
    expect(
      body.contains('testUnknownResult'),
      isTrue,
      reason: '两个原因键都没有时得说「未知」而不是假装成功',
    );
    expect(
      body.indexOf("result?['exception']") < body.indexOf("result?['message']"),
      isTrue,
      reason: 'exception 必须先读：原生回话时两个键不会同时出现，顺序错了也不报错',
    );
  });

  test('反证：自检链只读 message 必然报红', () {
    final mutated = chain.replaceFirst(
      "result?['exception']?.toString() ??",
      'null ??',
    );
    expect(mutated, isNot(chain), reason: '反证样本没有真的改掉自检链的取法');
    final bad = violations(mutated, service);
    expect(
      bad.any((v) => v.contains('不读 exception')),
      isTrue,
      reason: '判据放过了「自检链只读 message」：$bad',
    );
  });

  test('反证：testEmail 不再返回 exception 必然报红', () {
    final mutated = service.replaceFirst(
      "'exception': e.toString()",
      "'reason': e.toString()",
    );
    expect(mutated, isNot(service), reason: '反证样本没有真的改掉 testEmail 的返回键');
    final bad = violations(chain, mutated);
    expect(
      bad.any((v) => v.contains('testEmail 不再返回 exception')),
      isTrue,
      reason: '判据放过了「testEmail 换键名」：$bad',
    );
  });
}
