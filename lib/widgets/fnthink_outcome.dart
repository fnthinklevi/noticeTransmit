/// 幻念这一族「这一步做成了没有」的**当场**出口（T126 片1）。
///
/// ## 为什么要有它
/// 配对链上每一发的结论此前只落在格子里那枚 12px 灰小字上（`FnthinkNote`）。维护者
/// 2026-10-10 的读感是「刚才你显示的密钥失效、发送成功之类的，很不起眼」—— 而这几条
/// 恰恰是**只有当场有用**的信息：等对面答复要过一轮收取，用户早就滚去看别的了。
///
/// ## 它不替换那枚小字，只补"当场"这一发
/// 小字那一格**留着**：它是事后翻回去看的地方（`fnthink_peers_page.dart` 里那句
/// 「答过一条之后要留着」的纪律仍然成立）。这一发补的是"答完那一下屏幕上要有东西"。
///
/// ## ⚠ 措辞不在这里造
/// 标题只有两档（做成了／没做成），而且**不分辨原因** —— 那一句原话由各页现有的唯一作者给
/// （`_pairAnswerText`、`fnthinkPairSubmitText`）。在这里再按 reason 翻一遍，就长出第二个
/// 词表：内核加一种 reason 时，这一处不会红，而它会开始说"未知"。
///
/// ## ⚠ 两档而不是三档
/// 「还在等对面答复」在用户这一侧就是**这一发做成了**（`ok:true`）：等答复是后续状态，
/// 不是失败。做成第三档会诱导用户重发那一发，而重发会换掉 `requestId`。
///
/// ## 1.6：失败时带「下一步」与按当前码的说明
/// [reason] 给了且失败 ⇒ 正文下面追加那枚码对应的下一步；问号打开 [remoteReasonHelpBody]
/// 只讲**当前这一条码**（环节 / 原因 / 下一步 / 原始码）。原始码不在正文里裸奔，而是折叠在
/// 这份说明里。没有 reason 的失败（例如配对链的普通失败）不出现问号：没有码可解释。
library;

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../services/fnthink_remote_reason_words.dart';
import 'ios_dialog_actions.dart';

/// 弹一次结论。[detail] 必须是那一页现有那句结论的**原话**，不许在这里另拼。
///
/// [reason] 是那枚**原始码**（不是翻过的那句）。失败且非空时：正文追加该码对应的下一步；
/// 问号里按这一条码读 [remoteReasonHelpBody]（词表外照原文承认没写过并提示反馈）。
Future<void> showFnthinkOutcome(
  BuildContext context, {
  required bool ok,
  required String detail,
  String reason = '',
  String? retryLabel,
  VoidCallback? onRetry,
}) {
  final l10n = AppLocalizations.of(context);
  final hasReason = !ok && reason.isNotEmpty;
  final message = hasReason
      ? '$detail\n${l10n.remoteReasonHelpNextLine(remoteReasonDetails(reason, l10n).nextStep)}'
      : detail;
  return IosDialogActions.showInfo(
    context,
    title: ok ? l10n.fnthinkOutcomeDone : l10n.fnthinkOutcomeFailed,
    message: message,
    helpText: hasReason ? l10n.remoteReasonHelpShort : null,
    retryLabel: retryLabel,
    onRetry: onRetry,
    onHelp: hasReason
        ? () => IosDialogActions.showExplainer<void>(
            context,
            title: l10n.remoteReasonHelpTitle,
            body: SingleChildScrollView(
              child: Text(remoteReasonHelpBody(l10n, reason)),
            ),
            bodyHeight: 360,
          )
        : null,
  );
}
