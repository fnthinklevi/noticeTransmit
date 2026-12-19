import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// R374：四族手动验证入口的静态接线守卫。
///
/// 逐个入口钉的是「成功结论必须能落到原生 `family:id` 计数」以及「没有 id 的草稿不能
/// 把 channelId 带出去」；负向断言钉住「不能只写 Dart 健康缓存」。
void main() {
  String read(String rel) => File(rel).readAsStringSync();
  String stripComments(String source) => source
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
      .replaceAll(RegExp(r'//[^\n]*'), '');

  test('webhook：探测与两种手动测试都带 channelId，未保存草稿不带', () {
    final webhook = stripComments(read('lib/services/webhook_service.dart'));
    expect(
      webhook,
      contains("'channelId': ChannelConfigCodec.nullableText(c['id']) ?? ''"),
      reason: 'probeChannelHealth 必须按 webhook:<id> 清，不能只靠 URL',
    );

    final page = stripComments(read('lib/pages/webhook_settings_page.dart'));
    expect(page, contains("final channelId = _channelId?.trim() ?? '';"));
    expect(page, contains("if (channelId.isNotEmpty) 'channelId': channelId,"));
    expect(
      page,
      isNot(contains('resetWebhookFailuresForUrl')),
      reason: '不得再用 URL 清计数',
    );
  });

  test('app：探针与测试共用 appProbePayload，里面带 channelId', () {
    final codec = stripComments(read('lib/services/channel_config_codec.dart'));
    final payload = _bodyOf(
      codec,
      'static Map<String, dynamic> appProbePayload(',
    );
    expect(payload, contains("nullableText(ui['id'])"));
    expect(
      payload,
      contains("if (channelId.isNotEmpty) 'channelId': channelId,"),
    );
    expect(
      read('lib/services/app_channel_service.dart'),
      contains('args: ChannelConfigCodec.appProbePayload(c)'),
    );
  });

  test('email：verifySmtp 探针与 testEmail 测试都带 channelId', () {
    final email = stripComments(read('lib/services/email_service.dart'));
    expect(
      email,
      contains("args: {...c.toMap(includePassword: true), 'channelId': c.id}"),
    );
    expect(
      email,
      contains(
        "if (channel.id.trim().isNotEmpty) 'channelId': channel.id.trim()",
      ),
    );
  });

  test('全链路自检：三族测试带 channelId，幻念结论为通时回调原生清零', () {
    final chain = stripComments(read('lib/services/chain_self_check.dart'));
    const sig = 'Future<({bool ok, String message})> ';
    final webhook = _bodyOf(chain, '${sig}_checkWebhook(');
    expect(
      webhook,
      contains("if (channel.id.isNotEmpty) 'channelId': channel.id"),
    );
    final app = _bodyOf(chain, '${sig}_checkAppChannel(');
    expect(app, contains("if (channel.id.isNotEmpty) 'channelId': channel.id"));
    final email = _bodyOf(chain, '${sig}_checkEmail(');
    expect(email, contains('service.testEmail(model)'));
    final fnthink = _bodyOf(chain, '${sig}_checkFnthink(');
    expect(
      fnthink,
      contains("resetNativeChannelFailures('fnthink', channel.id)"),
    );
    expect(fnthink, contains('if (health.reachable'));
  });

  test('全链路自检结论为通时补写健康单点，避免清计数后被旧记录挡回', () {
    final chain = stripComments(read('lib/services/chain_self_check.dart'));
    expect(chain, contains('Future<void> recordChainCheckSuccess('));
    expect(
      chain,
      contains("const _chainHealthFamilies = {'webhook', 'app', 'email'};"),
    );
    expect(chain, contains('if (result.ok && onSuccess != null)'));
    final page = stripComments(read('lib/pages/channel_status_page.dart'));
    expect(page, contains('onSuccess: recordChainCheckSuccess'));
  });

  test('幻念：探针为通与设置页测试成功都回调原生清零，失败不清', () {
    final probe = stripComments(
      read('lib/services/fnthink_channel_probe.dart'),
    );
    expect(probe, contains('if (ready)'));
    expect(
      probe,
      contains('resetNativeChannelFailures(kFnthinkChannelSlug, channel.id)'),
    );

    final page = stripComments(
      read('lib/pages/fnthink_channel_settings_page.dart'),
    );
    expect(page, contains('if (failure == null && ok)'));
    expect(
      page,
      contains('resetNativeChannelFailures(kFnthinkChannelSlug, channel.id)'),
    );

    final helper = stripComments(
      read('lib/services/channel_failure_reset.dart'),
    );
    expect(helper, contains("invokeMethod<Object?>('clearChannelFailures'"));
    expect(helper, contains("'family': family.trim()"));
    expect(helper, contains("'channelId': id"));
    expect(
      helper,
      contains('if (family.trim().isEmpty || id.isEmpty) return false;'),
    );
  });

  test('通道状态页下拉刷新与全链路自检确实走上面两条路', () {
    final page = stripComments(read('lib/pages/channel_status_page.dart'));
    expect(page, contains('await probeChannelsAcrossFamilies('));
    expect(page, contains('force: true,'));
    expect(page, contains('runChainSelfCheck('));
    expect(page, contains('defaultChainCheckSend'));
  });
}

String _bodyOf(String source, String signature) {
  final start = source.indexOf(signature);
  if (start < 0) return '';
  // signature 以方法名 + `(` 结尾；先配对参数括号（返回类型里的 record `({...})`
  // 不算），再找函数体 `{`。
  final open = signature.lastIndexOf('(');
  var paren = 0;
  var scan = start + open;
  for (; scan < source.length; scan++) {
    final ch = source[scan];
    if (ch == '(') {
      paren++;
    } else if (ch == ')') {
      paren--;
      if (paren == 0) break;
    }
  }
  final braceStart = source.indexOf('{', scan);
  if (braceStart < 0) return '';
  var depth = 0;
  for (var i = braceStart; i < source.length; i++) {
    final ch = source[i];
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) return source.substring(braceStart, i + 1);
    }
  }
  return source.substring(braceStart);
}
