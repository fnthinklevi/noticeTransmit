import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// 明文 HTTP 警告的**真值来源**（R9-B）。
///
/// 保存页那句「明文 HTTP 会被系统拒绝」是一条关于**本构建**的断言：它成立的前提是
/// `network_security_config.xml` 仍然全局禁止明文，且没有任何**生效**的 `domain-config`
/// 放行（文件里那段 localhost / 10.0.2.2 是注释掉的，剥掉注释就不该看得见）。
///
/// 哪天为了自建 ntfy / Gotify 放开明文（挂账 B10），这句话就成了挂在界面上的谎话 ——
/// 而谎话比不显示更坏。所以把两端钉在一起：配置一旦放行，这条守卫就红，迫使改配置的人
/// 回头把警告改掉或删掉（而不是让一句过期的警告一直立在那里）。
void main() {
  final root = projectRoot();
  final config = stripXmlComments(
    File('$root/android/app/src/main/res/xml/network_security_config.xml')
        .readAsStringSync(),
  );
  final page = stripComments(
    File('$root/lib/pages/webhook_settings_item.dart').readAsStringSync(),
  );

  group('明文 HTTP 警告与配置必须同一个口径', () {
    test('配置仍然全局禁止明文（警告的前提没被悄悄改掉）', () {
      expect(
        config,
        contains('cleartextTrafficPermitted="false"'),
        reason: 'base-config 不再禁止明文 ⇒ 保存页那句警告就是谎话',
      );
      expect(
        config.contains('cleartextTrafficPermitted="true"'),
        isFalse,
        reason: '出现了放行明文的配置（domain-config 取消了注释？）⇒ 警告必须跟着改',
      );
    });

    test('保存页必须对明文 http 地址给出警告（否则那句真话没人说）', () {
      expect(
        page,
        contains('webhookCleartextWarning'),
        reason: '警告词条从页面消失 ⇒ 用户又回到「配得进、发不出、看不出为什么」',
      );
      expect(
        page,
        contains("startsWith('http://')"),
        reason: '判据只看 scheme；改成别的写法时这条要一起复核',
      );
    });

    test('判据认得反例（否则守卫是摆设）', () {
      // 合成样本：注释掉的那段 domain-config **不算生效** —— 剥注释后必须看不见 "true"。
      const commented = '''
<network-security-config>
  <base-config cleartextTrafficPermitted="false"/>
  <!--
  <domain-config cleartextTrafficPermitted="true">
    <domain>localhost</domain>
  </domain-config>
  -->
</network-security-config>
''';
      final stripped = stripXmlComments(commented);
      expect(stripped, contains('cleartextTrafficPermitted="false"'));
      expect(stripped.contains('cleartextTrafficPermitted="true"'), isFalse);

      // 反面对手：真放开了 ⇒ 判据必须点得着（否则上面两条只是"总能绿"的摆设）。
      const opened = '''
<network-security-config>
  <base-config cleartextTrafficPermitted="true"/>
</network-security-config>
''';
      expect(
        stripXmlComments(opened),
        isNot(contains('cleartextTrafficPermitted="false"')),
      );
      expect(
        stripXmlComments(opened).contains('cleartextTrafficPermitted="true"'),
        isTrue,
      );
    });
  });
}
