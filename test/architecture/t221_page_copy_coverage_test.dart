import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// T221：全站界面文案由口语转书面，一页一批推进。
///
/// 这本台账是「哪些页已经复核过」的唯一清单：
/// - 48 页缺一行、页文件不存在、状态写错，测试就红；
/// - 标成 `reviewed` 的页必须在 `test/fixtures/t221_reviewed_copy.json`
///   留下逐 key 的中英期望值，实际 ARB 与清单不一致也红；
/// - 标成 `reviewed-noop` 的页是逐 key 复核后确认全部已是书面语的零改写页，
///   不留值锁，但必须不在复核清单里（避免用空清单冒充改写）。
///
/// 新增页面不在 T221 范围内；以后真的新增页面时，要同时补台账并说明。
/// 词条数单独钉住：本任务只改值，不新增/删除 key。
void main() {
  final root = projectRoot();
  final zh = jsonDecode(
    File('$root/lib/l10n/arb/app_zh.arb').readAsStringSync(),
  ) as Map<String, dynamic>;
  final en = jsonDecode(
    File('$root/lib/l10n/arb/app_en.arb').readAsStringSync(),
  ) as Map<String, dynamic>;
  final reviewed = jsonDecode(
    File('$root/test/fixtures/t221_reviewed_copy.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  Set<String> keys(Map<String, dynamic> arb) =>
      arb.keys.where((k) => !k.startsWith('@')).toSet();

  const coverage = <String, String>{
    'lib/pages/history_page.dart': 'reviewed',
    'lib/pages/fnthink_send_page.dart': 'reviewed',
    'lib/pages/rule_edit_page.dart': 'reviewed',
    'lib/pages/fnthink_peers_page.dart': 'reviewed',
    'lib/pages/remote_credential_settings_page.dart': 'reviewed',
    'lib/pages/battery_page.dart': 'reviewed',
    'lib/pages/permission_settings_page.dart': 'reviewed',
    'lib/pages/temperature_page.dart': 'reviewed',
    'lib/pages/rule_tester_page.dart': 'reviewed',
    'lib/pages/device_snapshot_page.dart': 'reviewed',
    'lib/pages/channel_status_page.dart': 'reviewed',
    'lib/pages/fnthink_endpoint_page.dart': 'reviewed',
    'lib/pages/rule_list_page.dart': 'reviewed',
    'lib/pages/app_channel_settings_page.dart': 'reviewed',
    'lib/pages/device_state_page.dart': 'reviewed',
    'lib/pages/fnthink_channel_settings_page.dart': 'reviewed',
    'lib/pages/fnthink_read_caps_page.dart': 'reviewed',
    'lib/pages/app_filter_page.dart': 'reviewed',
    'lib/pages/fnthink_channel_list_page.dart': 'reviewed',
    'lib/pages/fnthink_settings_page.dart': 'reviewed',
    'lib/pages/more_page.dart': 'reviewed',
    'lib/pages/remote_trigger_filter_page.dart': 'reviewed',
    'lib/pages/email_settings_page.dart': 'reviewed',
    'lib/pages/main_page.dart': 'reviewed',
    'lib/pages/notification_engine_page.dart': 'reviewed',
    'lib/pages/app_channel_list_page.dart': 'reviewed-noop',
    'lib/pages/fnthink_shortcuts_page.dart': 'reviewed',
    'lib/pages/notification_page.dart': 'reviewed',
    'lib/pages/remote_history_page.dart': 'reviewed',
    'lib/pages/rule_edit_widgets.dart': 'reviewed',
    'lib/pages/webhook_channel_list_page.dart': 'reviewed',
    'lib/pages/main_page_dialogs.dart': 'reviewed',
    'lib/pages/privacy_policy_page.dart': 'reviewed',
    'lib/pages/notification_forwarding_settings_page.dart': 'reviewed-noop',
    'lib/pages/fnthink_receive_page.dart': 'reviewed',
    'lib/pages/fnthink_remote_page.dart': 'reviewed',
    'lib/pages/keywords_page.dart': 'reviewed',
    'lib/pages/webhook_settings_item.dart': 'reviewed',
    'lib/pages/widget_guide_page.dart': 'reviewed',
    'lib/pages/fnthink_peer_detail_page.dart': 'reviewed',
    'lib/pages/update_server_page.dart': 'reviewed',
    'lib/pages/backup_restore_page.dart': 'reviewed',
    'lib/pages/main_page_actions.dart': 'reviewed',
    'lib/pages/main_page_update.dart': 'reviewed',
    'lib/pages/stats_page.dart': 'reviewed',
    'lib/pages/fnthink_consent_gate.dart': 'reviewed',
    'lib/pages/splash_page.dart': 'reviewed',
    'lib/pages/webhook_settings_page.dart': 'reviewed',
    // 2026-12-18 扫码配对（todo §2）：新页自带词条即书面语，无改写 ⇒ reviewed-noop。
    'lib/pages/fnthink_qr_scan_page.dart': 'reviewed-noop',
    // 2026-12-19 旁路唤醒独立设置页：新页自带词条即书面语，无改写 ⇒ reviewed-noop。
    'lib/pages/fnthink_bypass_wake_page.dart': 'reviewed-noop',
  };

  test('T221 覆盖台账 50 页齐全，状态与复核清单互相对得上', () {
    expect(coverage.length, 50);
    expect(coverage.keys.toSet().length, 50, reason: '台账里同一页只许出现一次');
    for (final entry in coverage.entries) {
      expect(
        File('$root/${entry.key}').existsSync(),
        isTrue,
        reason: '台账里的页面不存在：${entry.key}',
      );
      expect(
        const ['pending', 'reviewed', 'reviewed-noop'].contains(entry.value),
        isTrue,
        reason: '状态只许是 pending / reviewed / reviewed-noop：${entry.key}',
      );
    }

    final reviewedPages = reviewed.keys.toSet();
    for (final page in reviewedPages) {
      expect(coverage[page], 'reviewed', reason: '有复核清单却没在台账里标 reviewed：$page');
    }
    for (final entry in coverage.entries) {
      if (entry.value == 'reviewed-noop') {
        expect(
          reviewedPages.contains(entry.key),
          isFalse,
          reason: '零改写页不该有复核清单：${entry.key}',
        );
      }
      if (entry.value != 'reviewed') continue;
      expect(
        reviewedPages.contains(entry.key),
        isTrue,
        reason: '台账标了 reviewed，却没有逐 key 复核清单：${entry.key}',
      );
    }
  });

  test('T221 已复核页的每条中英文都与复核清单一致', () {
    for (final page in reviewed.keys) {
      final entries = reviewed[page] as Map<String, dynamic>;
      expect(entries, isNotEmpty, reason: '已复核页的清单不能为空：$page');
      for (final entry in entries.entries) {
        final key = entry.key;
        final expected = entry.value as Map<String, dynamic>;
        expect(zh[key], expected['zh'], reason: '中文值被改回口语或与清单不一致：$key');
        expect(en[key], expected['en'], reason: '英文值被改回口语或与清单不一致：$key');
      }
    }
  });

  test('T221 期间词条数不变，中英键集仍相等', () {
    // 基线随新增任务上移：T189（源通知 4 条）与 T198（厂商专组 3 条 + 自检 3 条）各带了新词条。
    // T-SV 再加 4 条（服务端版本那一行的标签/一致/不符/未知）。
    // 2026-12-06 送达文案：+4（未推送 / 黑名单未推送 / 两条统计），−1（已拦截被前者取代）⇒ 1793。
    // 2026-12-06 在线反馈页：+4（在线反馈 / 描述 / 加载失败 / WebView 不可用）⇒ 1797。
    // 2026-12-11 「更多 → 更新内容」那一行：+3（更新内容 / 描述 / 无记录时的那句说明）⇒ 1800。
    // 2026-12-12 探测失败原因分类（R9-A-2b）：+6（明文 HTTP 被拒 / 连接超时 / 域名解析失败 /
    // 连接被拒 / 证书校验失败 / 地址无效）⇒ 1806。
    // 2026-12-12 保存页明文 HTTP 警告（R9-B）：+1（webhookCleartextWarning）⇒ 1807。
    // 2026-12-12 R34 的漏网之鱼：−1（remoteHistoryRemoved —— 历史页「取消此条」改走执行链
    //   唯一咽喉之后不再删库，那句「此条已从本机历史中删除。」失去唯一调用点，由 ARB 死词条
    //   棘轮抓出来并删掉）⇒ 1806。
    // 2026-12-13 B64 首页第四态（R52）：+2（listenerRevokedShort / serviceListenerRevoked）⇒ 1808。
    // 2026-12-13 B13 送达失败原因细分（R63）：+2（channelFailureKindHttpClient /
    //   channelFailureKindHttpServer），−1（channelFailureKindHttp 被拆成两条）⇒ 1809。
    //   网络那五类**没有**新开词条 —— 复用探测侧 R9-A-2b 已经加的 healthFailure*。
    // 2026-12-13 B24 快捷入口坏行保留并标红（R91）：+2（fnthinkShortcutsBrokenTag /
    //   fnthinkShortcutsBrokenExplain）⇒ 1811。
    // 2026-12-13 B68 应用筛选页双数标题（R110）：+1（selectedCountTotal，只在「可见行数 ≠
    //   真实选中数」时出现）⇒ 1812。
    // 2026-12-18 扫码配对（R343）：+7（扫码填入 / 扫出来的提示 / 扫码页标题 / 对准提示 /
    //   判不过 / 相机打不开 / 本机码提示）⇒ 1819。
    // 2026-12-18 配对弹层二选一（R344）：+2（fnthinkPairModeManual「手动输入」/
    //   fnthinkPairModeScan「扫码配对」；原 fnthinkPairPeerScan 只改值不改 key）⇒ 1821。
    // 2026-12-18 重置身份（R346）：+4（按钮 / 确认标题 / 确认正文 / 删除失败提示）⇒ 1825。
    // 2026-12-19 配对弹层扫码格自扫入口（R347）：+2（展示自己二维码 / 本机配对二维码弹层标题）⇒ 1827。
    // 2026-12-19 幻念旁路唤醒阶段 1（门铃）：+9（fnthinkBypassWake* 标题/说明/应用/未选/选择/关键词/关键词说明/接收关提示/隐私）⇒ 1836。
    // 2026-12-19 幻念旁路唤醒阶段 2（门铃状态行）：+8（未配置 / 读不到 / 无记录 / 带时刻与结果 /
    //   四类结果词）⇒ 1844。
    // 2026-12-19 配对历史管理（R354）：+13（多选 / 全选 / 取消全选 / 按结论选择 / 删除所选 /
    //   全部清空 / 单删与批删的确认标题正文 / 清空确认标题正文 / 删除失败）⇒ 1857。
    //   1.6 远程控制失败原因细化 + 发送前自检：删 1 加 89 ⇒ 1945。
    // 2026-12-19 远程执行失败码补全 + 权限页参数提示改写：+15 条失败原因 /
    //   +2 条参数提示 ⇒ 1962。
    // 2026-12-19 远程控制四项补充：删 1（fnthinkPeerGrantAdvanced）加 34
    //   （L1 消息档拒绝原因 1 / 权限按档位分组 6 / 回传可读化 27）⇒ 1995。
    // 2026-12-19 1.9 通知转发设置页：+4（亮屏不转发标题/说明、通知转发设置标题/说明），
    //   −2（首页「短信监听」卡片搬家后不再用的 smsMonitorDesc / smsMonitorSettings）⇒ 1997。
    // 2026-12-19 1.7 各模块初次使用引导：+83（共享 8 / rules 1 / channels 2 /
    //   其余 18 主题各 4）⇒ 2080。
    // 2026-12-19 旁路唤醒独立页：+12（设置入口 1 / 应用类型说明与举例 7 / 模块引导 4）⇒ 2092。
    // 2026-12-19 L1 只读基础状态查询：+23（L1 动作标签 6 / 回传标题 5 / 信号与网络展示 11 /
    //   权限页 L1 包含清单 1，删旧 L1 纯消息拒绝原因 1）⇒ 2115。
    // 2026-12-19 通知转发设置归并到更多「过滤与转发」组并分三段：+3
    //   （转发范围 / 电话与短信 / 短信识别）⇒ 2118。
    // 2026-12-26 账号体系二期 Android 账号与设备页：+90（账号页/扫码/验证码/绑定/错误映射）⇒ 2208。
    // 2026-12-26 账号体系三期 Android：+30（快捷 L1 / 网页只读收信 / 可信设备与确认 / 错误映射）⇒ 2238。
    // 2026-12-26 隐私政策补可选账号体系章节：+2（可选账号标题 / 正文）⇒ 2240。
    // 2026-12-26 账号可信授权收紧：+4（待批准提示 / 完成开通按钮 / 首台须网页密码 / 末台须网页密码）⇒ 2244。
    // 2026-12-27 账号页本机绑定新增「填入本机地址码」按钮：+1 ⇒ 2245。
    // 2026-12-27 账号头像与更多页账号主卡：+15（头像操作/提示/错误、更多页已绑定胶囊与未登录副标题）
    //   并删 3 个随旧设备组账号行/未用头像标签退场的死词条（moreAccountTitle / moreAccountSubtitle /
    //   accountAvatarLabel）⇒ 2257；账号设备状态上报频率自定义与立即上报：+10（标题/说明/秒/分钟/保存/
    //   已保存/立即上报/完成/跳过/越界错误）⇒ 2267；R445 自定义站点入口：改值 3 条 + 新增 14 条
    //   （自定义站卡/窄入口/管理/设置页标题说明/地址提示与说明/保存启用/保存修改/停用/停用确认标题正文/地址非法）⇒ 2281。
    // 这条守的仍是「T221 自己只改值、不偷偷加 key」：跨任务加词条时在这里同步基线。
    expect(keys(zh).length, 2281, reason: '本任务只改值，不新增/删除词条');
    expect(keys(en).length, 2281);
    expect(keys(zh).difference(keys(en)), isEmpty);
    expect(keys(en).difference(keys(zh)), isEmpty);
  });
}
