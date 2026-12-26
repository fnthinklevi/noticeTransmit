import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/delivery_status.dart';
import '../theme/app_colors.dart';

/// 送达状态那一格的**词表→人话**唯一作者（T150 片1）。
///
/// 病灶不是措辞，是 `default:`：此前它是那张表上最后一句「发送中」。于是任何一个
/// 对不上号的状态串 —— 词表外的新值、写坏的旧值、将来加的一档 —— 都会被界面替本机
/// 说成「这条正在发」。与维护者 T150 第 6 条同一类：暂停中的记录一路停在 `pending`，
/// 界面就一直报「发送中」，而那台设备根本没把这条交给任何发送器。
///
/// ⚠ 「发送中」只许在**真的在途**时说（`pending` 那一档，见下面那条注释）；
/// ⚠ 认不出的也不许一律说「已暂停」—— 那会把正在重推的那几条说成没发（同一个错的反方向）。
/// 两头的错共用同一个解：**说不认得**。这与 T01（首页不许恒绿）、T115（未知不是红灯也不是绿灯）
/// 是同一条纪律换了个位置。
String deliveryStatusText(
  AppLocalizations l10n,
  String status, {
  String message = '',
}) {
  switch (status) {
    case 'success':
      return l10n.deliverySuccess;
    case 'delivered':
      // T154 端到端：对端已经取走并 ack。与「推送成功」分开 ——
      // 前者说的是"本机交给通道成功"，这一档说的是"对面收下了"。
      return l10n.deliveryPeerDelivered;
    case 'displayed':
      // P2-1：对端不仅收下、还**显示出来了**。与上一档分开是这条审计的要点：
      // 显示失败的接收端报的是 `delivered`（进表但没弹出来），那一档说明对端的
      // 显示路有故障；这一档才是"用户真的看见了"。
      return l10n.deliveryPeerDisplayed;
    case 'failed':
      return l10n.deliveryFailed;
    case 'intercepted':
      // 2026-12-06（维护者）：「被黑名单筛选而未推送的，不要显示推送失败」。
      // 拦下这一格的**规则**就是它的下场：黑名单说「黑名单未推送」，其余拦截
      // （应用过滤/按规则仅记录）说「未推送」——理由由 chip 下面那一行原样带出。
      return deliveryInterceptIsBlacklist(status: status, message: message)
          ? l10n.deliveryBlacklistNotPushed
          : l10n.deliveryNotPushed;
    case 'paused':
      // T138 ③：「已暂停」只说用户动了开关，没说**这条的下场** —— 那一格要回答
      // 的是"这条发出去没有"：暂停期间根本没发。与 failure 同一档的措辞密度。
      return l10n.deliveryPausedNotSent;
    case 'pending':
      // 这一句现在只有一个来源：入库瞬间写下的初值，且**只有还会被人来回执的键**才该被写进去
      // （见 `deliveryKeysOfActiveChannels` 把 `role=none` 筛掉那一条）。
      // 初值与"在途"因此是同一件事 —— 以前不是：不参与推送的通道也领了一个 `pending`，
      // 而没有任何回执会来推离它，这一格就永远替本机说了一句「发送中」。
      return l10n.deliveryPending;
    case 'queued':
      // T154 片1：幻念设备档转发的回执档（维护者 2026-10-15：「对端未上线一直显示
      // 「发送中」」）。它与 `pending` 的区别是**球在哪一边**：
      //   `pending` = 本机还没交出去（在途）；
      //   `queued`  = 本机做完了 —— 服务端已收下并替我们排着，等那台设备来取。
      // 不说成「已送达」：202 只是入队，对面可能一直不上线；
      // 也不说成「发送中」：本机这一侧确实已经没有在途的东西了。
      return l10n.deliveryQueued;
    case notAccountedStatus:
      // T175 ③：快照有这一族、送达表没有这一格。旧界面直接不画那一行，
      // 用户读到的就是"这条只发过一个通道"——而事实是这一格从来没被写过。
      return l10n.deliveryNotAccounted;
    case backupDisabledStatus:
      // 主备路由没有选中备用通道：给一个明确终态，不再一直说「发送中」误导用户。
      return l10n.deliveryBackupDisabled;
    case notRoutedStatus:
      return l10n.deliveryNotRouted;
    default:
      return l10n.deliveryUnknown;
  }
}

/// 同一张表的**点色与字色**（与 [deliveryStatusText] 同一次判定，不许两处各判一遍）。
///
/// ⚠ 这一位的 `default:` 以前是蓝（在途那一档的颜色）：状态词认不出时，界面一边写着
/// 「发送中」一边画着在途的蓝点，两句谎互相壮胆。未知就该是未知的那副脸色。
Color deliveryStatusColor(BuildContext context, String status) {
  return switch (status) {
    'success' => AppColors.green,
    'delivered' => AppColors.green,
    // P2-1：`displayed` 与 `delivered` 同为终点、同一个绿点（两档都算"到了"）——
    // 但它们说的是两句不同的话，所以文案仍是两句（见 [deliveryStatusText]）。
    'displayed' => AppColors.green,
    'failed' => AppColors.red,
    'intercepted' => AppColors.orange,
    'paused' => AppColors.orange,
    'pending' => AppColors.blue,
    // T154 片1：`queued` 用**幻念族自己的色**（teal）而不是在途的蓝 ——
    // 蓝点那句"正在发"是给 `pending` 的，而这一档要说的是"本机已经交出去了、
    // 球在服务器那边"。两档都画蓝会让"哪一段没做完"这件事在屏上分不出来。
    'queued' => AppColors.teal,
    notAccountedStatus => AppColors.orange,
    backupDisabledStatus => AppColors.systemGray(context),
    notRoutedStatus => AppColors.systemGray(context),
    _ => AppColors.systemGray(context),
  };
}
