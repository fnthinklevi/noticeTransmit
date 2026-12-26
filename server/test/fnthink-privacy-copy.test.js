// T56 隐私边界（片2）：落地页 index.html 的隐私文案 + i18n.js 词条守卫。
//
// 钉的全是"公开文案与真实行为对不上"这一类静默缺陷 —— 幻念推送上线后，
// "通知内容会不会经服务器"这件事不再是单一答案。旧文案三处都写死了"通知不上云 /
// 不会上传到任何服务器"，那是开启幻念推送之前的口径，如今配上中转就是**公开页面对用户说假话**。
// 这片要求：① 那几条绝对性声明必须没了；② 情形逐条说清、且把"经服务器需一次性显式同意 /
// 最长 7 天 / 审计只存元数据"讲到位；③ 新增可选账号与网页只读收信后，归档非端到端加密、
// 默认保留 7 天 / 200 条、卸载不等于注销这些边界同样必须在公开页面与英文词条里说清。
const fs = require('fs');
const path = require('path');

const html = fs.readFileSync(path.join(__dirname, '../public/index.html'), 'utf8');
const i18n = fs.readFileSync(path.join(__dirname, '../public/i18n.js'), 'utf8');

describe('落地页隐私文案：开启幻念推送中转之后，公开口径必须诚实', () => {
  test('旧的绝对性"不上云/不上传任何服务器"声明已撤（它们只在没有中转时成立）', () => {
    for (const stale of [
      '通知不上云',
      '不会上传到任何服务器',
      '所有通知与短信内容仅在设备本地处理与推送',
    ]) {
      expect(html).not.toContain(stale);
    }
  });

  test('三情形逐条说清，且把中转的边界讲到位（不是含糊一句"可能上传"）', () => {
    expect(html).toContain('① 不使用「幻念推送」且未开启网页只读收信归档');
    expect(html).toContain('② 只用本软件转发通知');
    expect(html).toContain('③ 使用「幻念推送」');
    // 这三句是 T56 定稿的边界，缺任何一句，用户在页面上就看不出"同意之后到底存什么"
    expect(html).toContain('一次性显式同意');
    expect(html).toContain('加密暂存');
    expect(html).toContain('最长保留 7 天');
    expect(html).toContain('审计只保存元数据（不含正文）');
    expect(html).toContain('配对口令与身份私钥不上传');
  });

  test('官方实例与自行部署的边界说清（T92，现为第 ⑤ 条）', () => {
    // 只写"自部署也可以"是不够的：用户真正要判断的是**谁在运营那台机器**。
    // 而"谁能看到正文"两者是一样的（契约 privacy.serverStoresBodyPlaintext=false）——
    // 把它写成"自部署更私密"是**不实陈述**，会让用户以为官方侧能看到明文。
    for (const fact of [
      '⑤ 官方实例与自行部署',
      'push.fnthink.top',
      'push.fnthink.com',
      '既不运营也不接触',
      '没有官方侧的限流与风控兜底',
      '服务器不落明文正文',
    ]) {
      expect(html).toContain(fact);
    }
    // 英文侧必须同形：只补中文 ⇒ 英文模式的用户读到的是没有这一情形的旧口径
    expect(i18n).toContain('(5) Official instance vs self-hosting');
    expect(i18n).toContain('the server never stores plaintext bodies');
  });

  test('旁路唤醒仍单列为第 ④ 条，且不再与官方实例序号冲突', () => {
    expect(html).toContain('④ 旁路唤醒与远程控制');
    expect(html).toContain('⑤ 官方实例与自行部署');
    expect(html.indexOf('④ 旁路唤醒与远程控制')).toBeLessThan(html.indexOf('⑤ 官方实例与自行部署'));
    expect(html.indexOf('⑤ 官方实例与自行部署')).toBeLessThan(
      html.indexOf('⑥ 可选账号体系（默认不启用）与网页只读收信'),
    );
    expect(i18n).toContain("D['④ 旁路唤醒与远程控制");
    expect(i18n).not.toContain("D['④ 官方实例");
    expect(i18n).not.toContain("D['⑤ 旁路唤醒");
  });

  test('新增的三处中文句子都在 i18n.js 里有词条（漏一条 = 英文模式漏译）', () => {
    const zh = [
      '通知默认在本机处理、管理后台二步验证、敏感数据加密',
      '通知，默认留在你自己的设备上',
      '默认情况下，通知与短信内容只在你的设备本地处理',
      '默认不会上传；以下边界需要说清',
    ];
    for (const s of zh) {
      expect(i18n).toContain(`D['${s}`);
    }
  });

  test('可选账号与网页只读收信的边界在页面与英文词条里说清', () => {
    for (const fact of [
      '可选账号与个人中心',
      '可选账号安全（默认不启用）',
      '⑥ 可选账号体系（默认不启用）与网页只读收信',
      '服务端持有解密子钥',
      '非端到端加密',
      'AES-256-GCM 静态加密',
      '默认保留 7 天',
      '每账号最多 200 条',
      '实例可配 1–90 天 / 1–1000 条',
      'Cap / Cloudflare Turnstile / hCaptcha',
      '可信设备确认',
      '数据导出与自助注销',
      '卸载应用不等于注销账号',
    ]) {
      expect(html).toContain(fact);
    }
    for (const en of [
      'Optional Account & Personal Center',
      'Optional Account Security (Off by Default)',
      '(6) Optional account system (off by default) and read-only web inbox',
      'server-held decryption subkey',
      'not end-to-end encrypted',
      'AES-256-GCM at rest',
      '7 days / 200 records per account by default',
      'uninstalling the app does not delete your account',
    ]) {
      expect(i18n).toContain(en);
    }
  });

  test('旧文案与易漂移计数不留在公开页面和字典里冒充当前口径', () => {
    for (const stale of ['无需注册账号', '无账号直投', '2115 词条', '11 章节', '2026-12-19']) {
      expect(html).not.toContain(stale);
    }
    // 这些旧 key 的中文已从页面消失；若 i18n.js 还留着它们，说明改文案只改了 html 没同步字典，
    // 或者更糟——字典与页面各说一套。
    expect(i18n).not.toContain("D['通知不上云'");
    expect(i18n).not.toContain('不会上传到任何服务器');
    expect(i18n).not.toContain("D['无广告 · 无需注册账号']");
    expect(i18n).not.toContain('中英各 2115 词条');
    expect(i18n).not.toContain("D['不会——");
  });
});
