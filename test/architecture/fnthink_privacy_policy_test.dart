import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// T56-3：应用内隐私政策（privacy_policy_page 全走 ARB）必须讲清"幻念推送经服务器中转"。
///
/// 钉的是**两个语言都不得漏**这件事 —— 隐私政策是法律口径，只补中文、英文留一句"通知绝不上云"，
/// 后果是英文用户在同意门之外读到与现实相反的承诺（与落地页那版是同一类缺陷的两个入口）。
void main() {
  Map<String, dynamic> arb(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  final zh = arb('lib/l10n/arb/app_zh.arb');
  final en = arb('lib/l10n/arb/app_en.arb');
  final zhBody = zh['privacyInfoContent'] as String;
  final enBody = en['privacyInfoContent'] as String;

  test('中文隐私政策含幻念推送中转的四条边界（同意/暂存/不上传密钥/审计只存元数据）', () {
    for (final fact in [
      '幻念推送',
      '一次性显式同意',
      '加密暂存',
      '最长保留 7 天',
      '配对口令与身份私钥不上传',
      '审计日志只保存投递所需的元数据（不含正文）',
      '自行部署', // T75 那第四情形：自部署也由这段一并讲清
    ]) {
      expect(zhBody, contains(fact), reason: '中文隐私政策漏了「$fact」');
    }
  });

  test('英文隐私政策同样含这些边界（不许只在中文里补、英文留一句"绝不上云"）', () {
    for (final fact in [
      'Fnthink Push',
      'explicit',
      'encrypted',
      '7 days',
      'never uploaded',
      'metadata needed for delivery',
      'self-host',
    ]) {
      expect(
        enBody,
        contains(fact),
        reason: 'English privacy policy is missing "$fact"',
      );
    }
  });

  /// T92 第②件：对外文档替应用内文案许了一个诺 —— 那句话今天才补上，
  /// 本用例钉的是**引用与被引用两侧不许再分叉**。
  ///
  /// 为什么写成条件式而不是无条件要求应用内含某句：只有当 `GITHUB_PAGES.md`
  /// 还在说"应用内隐私说明里也写着这一点"时，应用内才**必须**写着它。
  /// 哪天对外文档删掉那句引用，本用例应当安静下来（否则就成了没人许过的诺的通行证）。
  test('对外文档引用了应用内隐私说明 ⇒ 应用内必须真的写着第三方实例那一条', () {
    const claimNeedle = '应用内隐私说明里也写着';
    final pages = File('server/GITHUB_PAGES.md').readAsStringSync();
    final claimsIt = pages.contains(claimNeedle);

    // 先钉住这个条件本身成立：引用还在（否则下面三条断言全是空转，
    // 而"空转的守卫"正是本仓反复踩过的那类假绿）。
    expect(
      claimsIt,
      isTrue,
      reason:
          'GITHUB_PAGES.md 里那句「$claimNeedle…」被删或改写了 —— '
          '本用例的判据主语随之消失，请连同它一起处置，别让它空转。',
    );

    for (final fact in ['别人运营的实例', '信得过的实例', '存储形态']) {
      expect(zhBody, contains(fact), reason: '中文隐私政策漏了第三方实例那条的「$fact」');
    }
    for (final fact in [
      'run by someone else',
      'storage form',
      'instances you trust',
    ]) {
      expect(
        enBody,
        contains(fact),
        reason: 'English privacy policy is missing "$fact"',
      );
    }
    // 措辞红线（维护者 2026-10-06 认的口径）：讲的是**类别**与**存储形态**，
    // 不写"差别在谁能看到正文"，也不写"自部署更私密" —— 落盘加密用的是服务端自己的
    // 密钥（messagestore.js:55 的 envKey ← store.js:48 的 ENCRYPTION_KEY），
    // 所以两种形态对方都读得到，把差别写成"谁能看到"是不实陈述。
    expect(zhBody, isNot(contains('自部署更私密')));
    expect(enBody, isNot(contains('more private')));
  });

  // ===== 同意门那一侧（`privacyBody`）=====
  // 上面这几条只读 `privacyInfoContent`（应用内说明页），于是「落地页修了、说明页
  // 补了、同意门还留着那句全称量词」三件事同时成立而全场全绿 —— 缺口正落在两把尺的
  // 覆盖缝里。同意门是用户点"同意"**之前**唯一读得到的一段话，必须同判。
  final zhGate = zh['privacyBody'] as String;
  final enGate = en['privacyBody'] as String;

  test('同意门（privacyBody）两个语言都写明"经服务器中转"', () {
    for (final fact in ['服务器中转', '不出本机']) {
      expect(zhGate, contains(fact), reason: '同意门中文漏了「$fact」');
    }
    for (final fact in [
      'relayed through the server',
      'never leaves this device',
    ]) {
      expect(enGate, contains(fact), reason: '同意门英文漏了 "$fact"');
    }
  });

  test('同意门与说明页都不许再出现那句全称量词（本次修掉的实陈述本体）', () {
    final bodies = {
      'zh 同意门': zhGate,
      'en 同意门': enGate,
      'zh 说明页': zhBody,
      'en 说明页': enBody,
    };
    for (final e in bodies.entries) {
      // 幻念推送经服务器中转 ⇒ "所有通知内容仅在设备本地处理"这一句在任何一处都是假的。
      expect(
        e.value,
        isNot(contains('所有通知内容仅在设备本地')),
        reason: '${e.key} 又写回了那句全称量词',
      );
      expect(
        e.value,
        isNot(contains('All notification content is matched against rules')),
        reason: '${e.key} 又写回了那句全称量词（英文）',
      );
      expect(
        e.value,
        isNot(contains('All notifications are processed on-device')),
        reason: '${e.key} 又写回了那句全称量词（英文·同意门版）',
      );
    }
  });

  /// T124 片C-1：远程读取（通话记录）这一条**同批**进了说明页与权限清单，
  /// 两个语言都不得漏 —— 只补一边的后果与上面那条全称量词同源：另一边读到的是
  /// 一份少了「对面能读这台什么」的说明，而代码已经能读了。
  /// 片C-2 把定位一并扩进来（同一条披露句 + 权限清单各加一条）；
  /// 片C-3 拍照、片C-4 通讯录同样两处各加一条。
  test('说明页披露远程读取（默认关、单独开）与通话记录/定位那两条权限（两个语言）', () {
    for (final fact in [
      '远程读取',
      '默认关',
      '通话记录',
      '收到指令后立刻获取的当前位置',
      '经纬度、高度、精度与地址',
      '一张照片',
      '联系人',
    ]) {
      expect(zhBody, contains(fact), reason: '中文隐私政策漏了「$fact」');
    }
    for (final fact in [
      'Remote reading',
      'off by default',
      'call-log',
      'fetched immediately on request',
      'latitude, longitude, altitude, accuracy and address',
      'photo taken',
      'contacts matching',
    ]) {
      expect(
        enBody,
        contains(fact),
        reason: 'English privacy policy is missing "$fact"',
      );
    }
    for (final fact in [
      'READ_CALL_LOG',
      '通话记录',
      'ACCESS_FINE_LOCATION',
      'ACCESS_COARSE_LOCATION',
      'CAMERA',
      '拍一张',
      'READ_CONTACTS',
      '通讯录',
    ]) {
      expect(zh['privacyPermContent'] as String, contains(fact));
    }
    for (final fact in [
      'READ_CALL_LOG',
      'ACCESS_FINE_LOCATION',
      'CAMERA',
      'READ_CONTACTS',
    ]) {
      expect(en['privacyPermContent'] as String, contains(fact));
    }
  });

  /// T124② 片2：拍照回传从「照片只存在本机」变成「图像随回传消息经中转发出」——
  /// 这是同一句话在三处的真值变化：说明页、权限清单、拍一行的副标题。
  /// 只改代码不改这三处，用户读到的是「不回传」，而照片已经在网线上跑了一圈。
  test('拍照回传的图像中转在说明页/权限清单/意见门/副标题四处两个语言都写明', () {
    for (final fact in ['拍照回传', '图像随回传消息', '消息历史', '默认关']) {
      expect(zhBody, contains(fact), reason: '中文说明页漏了「$fact」');
      expect(zhGate, contains(fact), reason: '中文同意门漏了「$fact」');
    }
    for (final fact in [
      'Photo capture',
      'image is relayed',
      'message history',
      'off by default',
    ]) {
      expect(enBody, contains(fact), reason: '英文说明页漏了「$fact」');
      expect(enGate, contains(fact), reason: '英文同意门漏了「$fact」');
    }
    for (final fact in ['照片文件保存在本机', '图像随回传消息']) {
      expect(
        zh['privacyPermContent'] as String,
        contains(fact),
        reason: '中文权限清单漏了「$fact」',
      );
      expect(
        zh['fnthinkReadCameraSubtitle'] as String,
        contains(fact),
        reason: '中文拍照副标题漏了「$fact」',
      );
    }
    for (final fact in [
      'photo file stays on this device',
      'image is relayed',
    ]) {
      expect(
        en['privacyPermContent'] as String,
        contains(fact),
        reason: 'English permission list is missing "$fact"',
      );
    }
    expect(
      en['fnthinkReadCameraSubtitle'] as String,
      contains('image is sent back'),
      reason: 'English camera subtitle still says the photo never leaves the device',
    );
    // 旧口径的反面：这三处都不许再留着「照片只在本机、不回传」。
    expect(
      zh['privacyPermContent'] as String,
      isNot(contains('不回传')),
      reason: '权限清单还写着「不回传」＝与实现相反',
    );
    expect(
      en['privacyPermContent'] as String,
      isNot(contains('not sent back')),
      reason: 'English permission list still claims the photo is not sent back',
    );
    expect(
      zh['fnthinkReadCameraSubtitle'] as String,
      isNot(contains('照片存在这台设备上')),
      reason: '拍照那一行的副标题还写着照片只在这台',
    );
    expect(
      en['fnthinkReadCameraSubtitle'] as String,
      isNot(contains('photo stays on this device')),
      reason:
          'English camera subtitle still says the photo stays on this device',
    );
  });

  test('隐私政策同步 L1/L2/L3 远程控制、旁路唤醒、最近通知原文与已安装应用列表权限（两语言）', () {
    for (final fact in [
      'L1 消息与只读基础状态查询',
      '电池温度',
      'L2 应用动作',
      'L3 系统设置',
      '最近的通知原文',
      '旁路唤醒',
      '远程触发的应用筛选',
      '读取已安装应用列表',
    ]) {
      expect(zhBody, contains(fact), reason: '中文隐私政策漏了「$fact」');
    }
    for (final fact in [
      'L2 app actions',
      'L3 system settings',
      'recent notification text',
      'Bypass wake',
      'remote-trigger app filtering',
      'allow access to installed apps',
    ]) {
      expect(
        enBody,
        contains(fact),
        reason: 'English privacy policy is missing "$fact"',
      );
    }
    for (final fact in [
      'L1 基础状态查询',
      '旁路唤醒',
      'QUERY_ALL_PACKAGES',
      'POST_PROMOTED_NOTIFICATIONS',
      'SCHEDULE_EXACT_ALARM',
      '按关键词搜索短信',
    ]) {
      expect(
        zh['privacyPermContent'] as String,
        contains(fact),
        reason: '中文权限清单漏了「$fact」',
      );
    }
    for (final fact in [
      'QUERY_ALL_PACKAGES',
      'POST_PROMOTED_NOTIFICATIONS',
      'SCHEDULE_EXACT_ALARM',
      'Search SMS by keyword',
      'L1 basic status queries',
    ]) {
      expect(
        en['privacyPermContent'] as String,
        contains(fact),
        reason: 'English permission list is missing "$fact"',
      );
    }
    expect(zhGate, contains('L1 基础状态查询'));
    expect(zhGate, contains('最近通知原文'));
    expect(zhGate, contains('旁路唤醒'));
    expect(enGate, contains('L1 basic status queries'));
    expect(enGate, contains('recent notification text'));
    expect(enGate, contains('Bypass wake'));
    expect(zh['lastUpdate'], '最后更新：2026年12月27日');
    expect(en['lastUpdate'], 'Last updated: December 27, 2026');
  });

  test('可选账号体系与网页归档的披露在说明页、同意门与隐私政策页两语言同步', () {
    final zhAccount = zh['privacyAccountTitle'] as String;
    final enAccount = en['privacyAccountTitle'] as String;
    expect(zhAccount, contains('可选账号体系'));
    expect(enAccount, contains('Optional Account System'));
    final zhAccountBody = zh['privacyAccountContent'] as String;
    final enAccountBody = en['privacyAccountContent'] as String;
    for (final fact in [
      '默认不启用',
      '不注册账号不会影响通知转发、幻念推送与远程控制',
      '设备地址码与 Ed25519 设备身份为主键',
      'scrypt 哈希',
      'fn_account_sid',
      'HttpOnly',
      '7 天',
      '最多保留 90 天',
      'Cloudflare Turnstile',
      'hCaptcha',
      'SMTP 服务',
      '设备状态快照',
      '网页只读收信',
      'AES-256-GCM',
      '不是端到端加密',
      '默认保留 7 天、每账号最多 200 条',
      '1–90 天',
      '1–1000 条',
      '有效期 5 分钟至 24 小时可调，默认 15 分钟',
      '剩余有效期与到期时间',
      '24 小时后清理',
      '导出账号数据',
      '最近 100 条安全审计',
      '自助注销账号',
      '卸载应用只清除本机应用数据与本地保存的登录状态',
    ]) {
      expect(zhAccountBody, contains(fact), reason: '中文可选账号隐私披露漏了「$fact」');
    }
    for (final fact in [
      'off by default',
      'does not affect notification forwarding, Fnthink Push or remote control',
      'device address code and Ed25519 device identity',
      'scrypt hash',
      'fn_account_sid',
      'HttpOnly',
      '7 days',
      'at most 90 days',
      'Cloudflare Turnstile',
      'hCaptcha',
      'SMTP service',
      'status snapshots',
      'Read-only web inbox',
      'AES-256-GCM',
      'not end-to-end encryption',
      '7 days by default with at most 200 records per account',
      '1–90 days',
      '1–1000 records',
      'a chosen 5 minutes to 24 hours for the current session (default 15 minutes',
      'remaining validity and expiry time',
      'cleaned up after 24 hours',
      'export account data',
      'up to 100 recent security audit events',
      'delete your account',
      'Uninstalling the app removes only local app data and locally stored sign-in state',
    ]) {
      expect(
        enAccountBody,
        contains(fact),
        reason: 'English optional account disclosure is missing "$fact"',
      );
    }
    for (final fact in ['可选账号', '网页只读收信', '卸载应用']) {
      expect(zhGate, contains(fact));
      expect(zhBody, contains(fact));
    }
    for (final fact in [
      'Optional account',
      'Read-only web inbox',
      'uninstalling the app',
    ]) {
      expect(enGate.toLowerCase(), contains(fact.toLowerCase()));
      expect(enBody.toLowerCase(), contains(fact.toLowerCase()));
    }
    expect(
      zh['privacyStorageContent'] as String,
      contains('卸载应用将清除全部本地数据与本地保存的账号登录状态'),
    );
    expect(
      en['privacyStorageContent'] as String,
      contains('locally stored account sign-in state'),
    );
    expect(
      zh['privacyNoCollectContent'] as String,
      contains('可选账号仅需用户名、邮箱与密码'),
    );
    expect(
      en['privacyNoCollectContent'] as String,
      contains('optional account needs only a username, email and password'),
    );
    expect(zh['privacyRightsContent'] as String, contains('在个人中心解绑设备或注销账号'));
    expect(
      en['privacyRightsContent'] as String,
      contains('delete your account in the personal center'),
    );
    expect(zh['privacyShareContent'] as String, contains('SMTP 服务商'));
    expect(en['privacyShareContent'] as String, contains('SMTP provider'));
    expect(
      zh['privacyThirdPartyContent'] as String,
      contains('https://www.cloudflare.com/privacypolicy/'),
    );
    expect(
      zh['privacyThirdPartyContent'] as String,
      contains('https://www.hcaptcha.com/privacy'),
    );
    final privacyPageSource = File('lib/pages/privacy_policy_page.dart')
        .readAsStringSync();
    expect(privacyPageSource, contains('l10n.privacyAccountTitle'));
    expect(privacyPageSource, contains('l10n.privacyAccountContent'));
  });

  test('「默认不收集」不再做绝对承诺，逐项说明远程读取与本地范围（两语言）', () {
    final zhNo = zh['privacyNoCollectContent'] as String;
    final enNo = en['privacyNoCollectContent'] as String;
    expect(zh['privacyNoCollectTitle'], '默认不收集的信息');
    expect(en['privacyNoCollectTitle'], 'Information Not Collected by Default');
    for (final fact in [
      '仅在对应功能中逐项开启并授予系统权限后',
      '位置信息',
      '通话记录',
      '最近的通知原文',
      '麦克风',
      '不要求您填写姓名、身份证号、手机号',
    ]) {
      expect(zhNo, contains(fact), reason: '中文「不收集」说明漏了「$fact」');
    }
    for (final fact in [
      'only after you enable the corresponding feature item by item',
      'Location',
      'Call logs',
      'Recent notification text',
      'microphone',
      'does not ask you to provide your name',
    ]) {
      expect(
        enNo,
        contains(fact),
        reason: 'English non-collection section is missing "$fact"',
      );
    }
    expect(zhNo, isNot(contains('本应用不会收集以下个人隐私信息')));
    expect(enNo, isNot(contains('does NOT collect the following')));
  });

  test('main.dart 里那个链接真的通向全文页（同一函数体内 onOpenPolicy ⇒ push 全文页）', () {
    final src = File('lib/main.dart').readAsStringSync();
    // 先验主语在场：否则下面每条都是空转（"文件里根本没有这个东西"不能当成"它是对的"）。
    final head = src.indexOf('void _showPrivacyDialog(');
    expect(
      head,
      greaterThan(-1),
      reason: '同意门那个方法不叫 _showPrivacyDialog 了 ⇒ 本条判据的主语已消失，请连同它一起处置',
    );
    final end = src.indexOf('\n  }\n', head);
    expect(end, greaterThan(head), reason: '读不到 _showPrivacyDialog 的函数体结尾');
    // 取**整个函数体**而不是固定字符窗口：窗口会被注释和 format 折行推出范围，
    // 那只会造出"守卫自己红"的假信号（本条第一版就栽在这里）。
    final body = src.substring(head, end);

    expect(
      body.contains('PrivacyGateBody('),
      isTrue,
      reason: '同意门不再用 PrivacyGateBody ⇒ 链接那一层没人画了',
    );
    final atCallback = body.indexOf('onOpenPolicy');
    final atPage = body.indexOf('PrivacyPolicyPage');
    expect(atCallback, greaterThan(-1), reason: '没给 onOpenPolicy ⇒ 链接画出来了却没人接');
    expect(
      atPage,
      greaterThan(-1),
      reason: '函数体里不出现 PrivacyPolicyPage ⇒ 点了链接不去全文页，"请先阅读"没法执行',
    );
    expect(
      atCallback < atPage,
      isTrue,
      reason: '全文页出现在 onOpenPolicy 之前 ⇒ 它多半挂在别处（不是那个回调要推的东西）',
    );
  });

  test('三个链接词条两侧都在、都非空、且都有调用点', () {
    const keys = [
      'privacyGateLinkBefore',
      'privacyPolicyLink',
      'privacyGateLinkAfter',
    ];
    final shell = File('lib/widgets/privacy_gate_body.dart').readAsStringSync();
    for (final k in keys) {
      for (final e in {'zh': zh, 'en': en}.entries) {
        final v = e.value[k];
        expect(v, isA<String>(), reason: '${e.key} 缺词条 $k');
        expect(
          (v as String).trim().isNotEmpty,
          isTrue,
          reason: '${e.key} 的 $k 是空串',
        );
      }
      expect(shell.contains('l10n.$k'), isTrue, reason: '$k 没有调用点 ⇒ 它会变成死词条');
    }
  });
}
