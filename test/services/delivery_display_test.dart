import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/services/delivery_display.dart';
import 'package:notice_transmit/theme/app_colors.dart';

/// T150 片1（维护者 2026-10-12 第 6 条：「推送已暂停时为什么一直显示发送中」）。
///
/// 这一格原先是页面里的一个 `switch`，而它的 `default:` 返回「发送中」。两个后果：
/// 1. 任何**对不上号**的状态串（词表外的新值、写坏的旧值）都被界面说成"这条正在发"；
/// 2. 「发送中」于是成了兜底读数 ⇒ 没人会来回执的那些键（`role=none`）也永远亮着这一句。
/// 现在词表只有一个作者：认不出的说「状态未知」，而「发送中」只剩一个来路 ——
/// 入库瞬间写下的 `pending`，且**只有还会被人来回执的键**才拿得到它。
void main() {
  final zh = lookupAppLocalizations(const Locale('zh'));
  final en = lookupAppLocalizations(const Locale('en'));

  group('送达状态那一格只有一个作者', () {
    // T154 片1：五档 → **六档**（加 `queued`，幻念设备档转发的回执档）；
    // T154 端到端：六档 → **七档**（加 `delivered`，对端取走后的回执档）；
    // T175 ③：七档 → **八档**（加 `notAccounted`，快照有这一族而送达表缺这一格）；
    // P2-1：八档 → **九档**（加 `displayed`，对端显示出来了 —— 与 `delivered` 分开）。
    // R369：九档 → **十一档**（主备路由未参与终态：`backup_disabled` / `not_routed`）。
    test('十一个认得的状态各有一句，且互不相同', () {
      final said = <String, String>{
        for (final s in const [
          'success',
          'delivered',
          'displayed',
          'failed',
          'intercepted',
          'paused',
          'pending',
          'queued',
          'not_accounted',
          'backup_disabled',
          'not_routed',
        ])
          s: deliveryStatusText(zh, s),
      };
      expect(said.values.toSet(), hasLength(11), reason: '两档共用一句话 = 这一档白分');
      expect(said['success'], zh.deliverySuccess);
      expect(said['delivered'], zh.deliveryPeerDelivered);
      expect(said['displayed'], zh.deliveryPeerDisplayed);
      // P2-1：这两档是**两个不同的结论**，句子也不许一样 ——
      // 「进了收件表但没弹出来」与「用户真的看见了」混成一句，这一分就白分了。
      expect(said['displayed'], isNot(said['delivered']));
      expect(said['failed'], zh.deliveryFailed);
      expect(said['intercepted'], zh.deliveryNotPushed);
      expect(said['pending'], zh.deliveryPending);
      // 暂停那一档要说的是**这条的下场**，不是"用户动了开关"（T138 ③）
      expect(said['paused'], zh.deliveryPausedNotSent);
      expect(said['paused'], contains('未发送'));
      // T154 片1：`queued` 说的是"本机做完了、球在对面"——
      // 既不许与在途的「发送中」同句，也不许说成「已送达」（202 只是入队）。
      expect(said['queued'], zh.deliveryQueued);
      expect(said['queued'], isNot(said['pending']));
      expect(said['queued'], isNot(said['success']));
      // T175 ③：缺格那一档要说「未入账」，不许与「状态未知」同句 ——
      // 后者是"读到了认不出的状态"，前者是"这一格根本没被写过"。
      expect(said['not_accounted'], zh.deliveryNotAccounted);
      expect(said['not_accounted'], isNot(zh.deliveryUnknown));
      expect(said['not_accounted'], isNot(said['pending']));
      expect(said['backup_disabled'], zh.deliveryBackupDisabled);
      expect(said['backup_disabled'], isNot(said['pending']));
      expect(said['not_routed'], zh.deliveryNotRouted);
      expect(said['not_routed'], isNot(said['pending']));
      // T154 端到端：`delivered` 是服务端按 messageId 交回来的「对端取走了」。
      // 它与 queued 必须是两句话 —— 前者是终点，后者还在等。
      expect(said['delivered'], isNot(said['queued']));
      expect(said['delivered'], isNot(said['pending']));
    });

    test('被黑名单拦下说「黑名单未推送」，其他拦截说「未推送」', () {
      // 2026-12-06（维护者）：「被黑名单筛选而未推送的，不要显示推送失败」。
      expect(
        deliveryStatusText(zh, 'intercepted', message: '黑名单（命中: 取件码）'),
        zh.deliveryBlacklistNotPushed,
      );
      expect(
        deliveryStatusText(
          en,
          'intercepted',
          message: 'Blocked by blacklist (keyword: code)',
        ),
        en.deliveryBlacklistNotPushed,
      );
      for (final reason in const ['应用过滤', '按规则仅记录，未推送', '']) {
        expect(
          deliveryStatusText(zh, 'intercepted', message: reason),
          zh.deliveryNotPushed,
          reason: '「$reason」不是黑名单命中 ⇒ 只说未推送，不冒充黑名单',
        );
      }
      expect(zh.deliveryBlacklistNotPushed, isNot(zh.deliveryFailed));
      expect(zh.deliveryNotPushed, isNot(zh.deliveryFailed));
      expect(zh.deliveryBlacklistNotPushed, isNot(zh.deliveryNotPushed));
    });

    test('认不出的与空串都说「状态未知」，不许兜底成「发送中」', () {
      // ⚠ 这一组里**不能再用 `queued` 当反例**：T154 片1 起它进了表（幻念设备档
      //   转发的回执档）。它被放进来的那一次，这条用例当场红 —— 正是它该有的样子。
      for (final weird in const [
        'sending',
        'PENDING',
        '',
        'queueing',
        'null',
      ]) {
        expect(
          deliveryStatusText(zh, weird),
          zh.deliveryUnknown,
          reason:
              '「$weird」不是这张表上的词 —— 兜底成「发送中」就是界面替本机造了一条在途任务'
              '（这正是维护者这次看到的：暂停期间那一格一直"发送中"）',
        );
        expect(deliveryStatusText(en, weird), en.deliveryUnknown);
      }
      expect(
        zh.deliveryUnknown,
        isNot(zh.deliveryPending),
        reason: '两句话若同义，这一档就白分了',
      );
    });

    test('「发送中」只跟着 pending 一个词，不跟着 default', () {
      // 这条盯的是形状：将来有人把 `default:` 又改回 deliveryPending，上面那条会红，
      // 而这一条说明**为什么**不许 —— 词表外的值不该有一个"看起来在途"的读数。
      for (final s in const ['success', 'failed', 'intercepted', 'paused']) {
        expect(deliveryStatusText(zh, s), isNot(zh.deliveryPending));
      }
      expect(deliveryStatusText(zh, 'pending'), zh.deliveryPending);
    });
  });

  group('颜色与文字同一次判定', () {
    testWidgets('未知不许画在途的蓝', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(
        deliveryStatusColor(ctx, 'sending'),
        isNot(deliveryStatusColor(ctx, 'pending')),
        reason: '一句「状态未知」配一枚在途的蓝点 = 两句谎互相壮胆',
      );
      expect(deliveryStatusColor(ctx, 'pending'), AppColors.blue);
      // T154 片1：`queued` 有自己的点色（幻念族的 teal）—— 与在途的蓝不同，
      // 因为"本机还在发"与"本机发完了、球在对面"要用户做的事完全不同。
      expect(deliveryStatusColor(ctx, 'queued'), AppColors.teal);
      expect(deliveryStatusColor(ctx, 'queued'), isNot(AppColors.blue));
      expect(deliveryStatusColor(ctx, 'not_accounted'), AppColors.orange);
      expect(deliveryStatusColor(ctx, 'success'), AppColors.green);
      // T154 端到端：对端取走了与"本机推成功"同属终点 ⇒ 同一个绿点；
      // 但文案仍是两句（一个是"推成功"、一个是"对方真的收到了"）。
      expect(deliveryStatusColor(ctx, 'delivered'), AppColors.green);
      // P2-1：`displayed` 与 `delivered` 同为终点、同一个绿点，但文案是两句
      // （那一档是"用户真的看见了"，这一档只是"进了收件表"）。
      expect(deliveryStatusColor(ctx, 'displayed'), AppColors.green);
      expect(deliveryStatusColor(ctx, 'failed'), AppColors.red);
      expect(deliveryStatusColor(ctx, 'intercepted'), AppColors.orange);
      expect(deliveryStatusColor(ctx, 'paused'), AppColors.orange);
      expect(
        deliveryStatusColor(ctx, 'backup_disabled'),
        deliveryStatusColor(ctx, ''),
        reason: '未启用的备份渠道不是有结论的失败/在途，复用中性灰',
      );
      for (final concluded in const [
        AppColors.blue,
        AppColors.green,
        AppColors.red,
        AppColors.orange,
      ]) {
        expect(
          deliveryStatusColor(ctx, ''),
          isNot(concluded),
          reason: '认不出的读数不许借用任何一种"有结论"的颜色',
        );
      }
    });
  });
}
