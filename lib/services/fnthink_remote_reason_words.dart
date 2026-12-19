import '../l10n/app_localizations.dart';

/// 远程执行历史与发送失败弹层里「理由」那一格的人话 —— **唯一作者**（T144 片2，维护者 2026-10-12 裁定 3）。
///
/// ## 为什么是一张表而不是页面里的一句翻译
/// 判定层（`RemoteCommandRecognizer.judge`）、状态机与两侧执行器各自造 reason 串，
/// 最后落进同一列。在页面里翻一半 ⇒ 屏上同时出现"人话"与"机器词"，而用户分不清哪句是系统的结论、
/// 哪句是没翻译的原始码 —— 这比全不翻更坏（roadmap 那一行原话）。
///
/// ## 三档口径（一次定死，不许后来人各挑一档）
/// 1. **整串封闭词**：查 [_exact]。整串而不是前缀 —— `listener:start` 与 `listener:stop` 说的是
///    "这条动作没做成"，与 `fnthink_remote_action_labels` 那张"动作名"贴纸**同形不同义**，
///    按前缀判会把失败码翻译成动作名。
/// 2. **前缀族**：`<族>:<尾串>`。族进表，尾串**原样带出**。尾串不在这里二次翻：动作名与 L3 项名的
///    人话已有各自作者，在这一格再翻一次就是第二个作者（改了那边、这边静默失配）。
/// 3. **词表外**：**承认没写过**（T201 更正）。原口径是「原样返回」——那一半被 2026-10-26
///    维护者拍板换掉：现在返回「这条我们还没写过说明（原文：`<code>`）」。
///    「不许编」那半句保留：它同样不替本机造原因，只是把「英文裸码糊在屏上」换成
///    「这句我们没写过 + 原始码」。**这是对 T144 那条裁定的显式翻案**，所以写在这里，
///    不留成一次看不见的改动。
///
/// ⚠ `item:` 是个**包装**（判定层把"这一项的问题"统一挂在这个前缀下），先剥掉再走上面三档。
///
/// ## 1.6：逐码补上「发生环节 + 具体原因 + 下一步怎么做」
/// 只翻一句原因不知道下一步去哪修。每一枚整串词与每一个前缀族都在 [_exactMeta] / [_familyMeta]
/// 显式登记环节与处置建议（守卫按双向集合钉住，漏一个就红）。帮助正文只讲**当前这一条码**，
/// 不再把整张词典平铺给用户。
String remoteReasonText(String reason, AppLocalizations l10n) {
  final inner = _stripWrapper(reason);
  final exact = _exact[inner];
  if (exact != null) return exact(l10n);

  final at = inner.indexOf(':');
  if (at > 0) {
    final family = inner.substring(0, at);
    final tail = inner.substring(at + 1);
    final text = _families[family];
    if (text != null) return text(l10n, tail);
    if (family == 'auth') return l10n.remoteReasonUnknown(tail);
  }
  // T201 ③：词表外不再裸打印 —— 那句「没写过」本身就是事实，原文照带，不猜原因。
  return l10n.remoteReasonUnknownCode(inner);
}

/// 这个词典认不认得这枚理由（T201 ③ 的诊断读数用）。
///
/// 与 [remoteReasonText] 共用同一张三档表：不另写一份"什么算认得"的判据。
bool remoteReasonIsKnown(String reason) {
  final inner = _stripWrapper(reason);
  if (_exact.containsKey(inner)) return true;
  final at = inner.indexOf(':');
  if (at > 0) {
    final family = inner.substring(0, at);
    if (_families.containsKey(family) || family == 'auth') return true;
  }
  return false;
}

String _stripWrapper(String reason) =>
    reason.startsWith('item:') ? reason.substring('item:'.length) : reason;

/// 一条失败码的完整说明：哪一环、具体原因、下一步去哪修、原始码。
class RemoteReasonDetails {
  const RemoteReasonDetails({
    required this.known,
    required this.stage,
    required this.cause,
    required this.nextStep,
    required this.code,
  });

  /// 词典认不认得这枚码；false 时 [stage] 是「未知环节」，[nextStep] 是反馈建议。
  final bool known;

  /// 发生环节的人话（发送前 / 本机接收判定 / 凭据校验 / 目标机执行 / 结果回传 / 送达与回执 / 状态机与历史）。
  final String stage;

  /// 具体原因的人话（与 [remoteReasonText] 同一作者）。
  final String cause;

  /// 下一步怎么做（按码给对应建议，不是一句通用"请重试"）。
  final String nextStep;

  /// 原始码（调用方传进来的原串，含 `item:` 包装也原样保留）。
  final String code;
}

/// 发生环节。
enum RemoteReasonStage {
  send,
  receive,
  decision,
  auth,
  execute,
  report,
  delivery,
  state,
  unknown,
}

/// 下一步建议。只在表里出名字；真正文案从 ARB 读，中英各一份。
enum RemoteReasonAdvice {
  remoteSettings,
  pairing,
  argument,
  credential,
  credentialMode,
  version,
  state,
  retry,
  connection,
  calibration,
  signing,
  receipt,
  cancelled,
  execution,
  localData,
  channel,
  confirm,
  delivery,
  endpoint,
  precondition,
  feedback,
}

class _ReasonMeta {
  const _ReasonMeta(this.stage, this.advice);

  final RemoteReasonStage stage;
  final RemoteReasonAdvice advice;
}

String _stageText(RemoteReasonStage stage, AppLocalizations l10n) {
  return switch (stage) {
    RemoteReasonStage.send => l10n.remoteReasonStageSend,
    RemoteReasonStage.receive => l10n.remoteReasonStageReceive,
    RemoteReasonStage.decision => l10n.remoteReasonStageDecision,
    RemoteReasonStage.auth => l10n.remoteReasonStageAuth,
    RemoteReasonStage.execute => l10n.remoteReasonStageExecute,
    RemoteReasonStage.report => l10n.remoteReasonStageReport,
    RemoteReasonStage.delivery => l10n.remoteReasonStageDelivery,
    RemoteReasonStage.state => l10n.remoteReasonStageState,
    RemoteReasonStage.unknown => l10n.remoteReasonStageUnknown,
  };
}

String _adviceText(RemoteReasonAdvice advice, AppLocalizations l10n) {
  return switch (advice) {
    RemoteReasonAdvice.remoteSettings => l10n.remoteReasonAdviceRemoteSettings,
    RemoteReasonAdvice.pairing => l10n.remoteReasonAdvicePairing,
    RemoteReasonAdvice.argument => l10n.remoteReasonAdviceArgument,
    RemoteReasonAdvice.credential => l10n.remoteReasonAdviceCredential,
    RemoteReasonAdvice.credentialMode => l10n.remoteReasonAdviceCredentialMode,
    RemoteReasonAdvice.version => l10n.remoteReasonAdviceVersion,
    RemoteReasonAdvice.state => l10n.remoteReasonAdviceState,
    RemoteReasonAdvice.retry => l10n.remoteReasonAdviceRetry,
    RemoteReasonAdvice.connection => l10n.remoteReasonAdviceConnection,
    RemoteReasonAdvice.calibration => l10n.remoteReasonAdviceCalibration,
    RemoteReasonAdvice.signing => l10n.remoteReasonAdviceSigning,
    RemoteReasonAdvice.receipt => l10n.remoteReasonAdviceReceipt,
    RemoteReasonAdvice.cancelled => l10n.remoteReasonAdviceCancelled,
    RemoteReasonAdvice.execution => l10n.remoteReasonAdviceExecution,
    RemoteReasonAdvice.localData => l10n.remoteReasonAdviceLocalData,
    RemoteReasonAdvice.channel => l10n.remoteReasonAdviceChannel,
    RemoteReasonAdvice.confirm => l10n.remoteReasonAdviceConfirm,
    RemoteReasonAdvice.delivery => l10n.remoteReasonAdviceDelivery,
    RemoteReasonAdvice.endpoint => l10n.remoteReasonAdviceEndpoint,
    RemoteReasonAdvice.precondition => l10n.remoteReasonAdvicePrecondition,
    RemoteReasonAdvice.feedback => l10n.remoteReasonAdviceFeedback,
  };
}

/// 取出一条失败码的完整说明（环节 + 原因 + 下一步 + 原始码）。
RemoteReasonDetails remoteReasonDetails(String reason, AppLocalizations l10n) {
  final inner = _stripWrapper(reason);
  final cause = remoteReasonText(reason, l10n);
  final exactMeta = _exactMeta[inner];
  if (exactMeta != null) {
    return RemoteReasonDetails(
      known: true,
      stage: _stageText(exactMeta.stage, l10n),
      cause: cause,
      nextStep: _adviceText(exactMeta.advice, l10n),
      code: reason,
    );
  }
  final at = inner.indexOf(':');
  if (at > 0) {
    final family = inner.substring(0, at);
    final familyMeta = _familyMeta[family];
    if (familyMeta != null) {
      return RemoteReasonDetails(
        known: true,
        stage: _stageText(familyMeta.stage, l10n),
        cause: cause,
        nextStep: _adviceText(familyMeta.advice, l10n),
        code: reason,
      );
    }
    if (family == 'auth') {
      return RemoteReasonDetails(
        known: true,
        stage: _stageText(RemoteReasonStage.auth, l10n),
        cause: cause,
        nextStep: _adviceText(RemoteReasonAdvice.credential, l10n),
        code: reason,
      );
    }
  }
  return RemoteReasonDetails(
    known: false,
    stage: _stageText(RemoteReasonStage.unknown, l10n),
    cause: cause,
    nextStep: _adviceText(RemoteReasonAdvice.feedback, l10n),
    code: reason,
  );
}

/// 报错说明弹层的正文（T201 ④⑤；1.6 起**只讲当前这一条码**）。
///
/// 由 [remoteReasonDetails] 生成同一份「环节 / 原因 / 下一步 / 原始码」，不另抄一份说明。
/// 调用点只剩两个：发送后的当场结论与远程历史行的问号（都带着那一条码进来）。
/// 词表外的码也走这里：保留原文、承认没写过、并提示反馈开发者。
String remoteReasonHelpBody(AppLocalizations l10n, String reason) {
  final d = remoteReasonDetails(reason, l10n);
  return [
    l10n.remoteReasonHelpIntro,
    l10n.remoteReasonHelpStageLine(d.stage),
    l10n.remoteReasonHelpCauseLine(d.cause),
    l10n.remoteReasonHelpNextLine(d.nextStep),
    l10n.remoteReasonHelpCodeLine(d.code),
  ].join('\n');
}

/// 整串封闭词。每一枚都必须真的被源码造出来，且源码造的每一枚都在这里 ——
/// 守卫 `test/architecture/remote_reason_words_guard_test.dart` 按双向差集钉。
final Map<String, String Function(AppLocalizations)> _exact = {
  'switch-off': (l) => l.remoteReasonSwitchOff,
  'message-level-only': (l) => l.remoteReasonMessageLevelOnly,
  'local-trigger-off': (l) => l.remoteReasonLocalTriggerOff,
  'app-not-allowed': (l) => l.remoteReasonAppNotAllowed,
  'missing-item': (l) => l.remoteReasonMissingItem,
  'confirm-required': (l) => l.remoteReasonConfirmRequired,
  'auth:wrong': (l) => l.remoteReasonAuthWrong,
  'auth:missing-required': (l) => l.remoteReasonAuthMissing,
  'auth:unsupported-mode': (l) => l.remoteReasonAuthMode,
  'terminal-state': (l) => l.remoteReasonTerminalState,
  'illegal-move': (l) => l.remoteReasonIllegalMove,
  'interrupted': (l) => l.remoteReasonInterrupted,
  // T200：发起端重启后「这一轮没拿到回执」只说明状态未知，与送达清扫那枚同词同源
  // （`delivery_status.dart` 的 `deliveryNoReceiptReason`）。
  'no-receipt': (l) => l.remoteReasonNoReceipt,
  'cancelled-by-user': (l) => l.remoteReasonCancelledByUser,
  'cancelled-from-status-bar': (l) => l.remoteReasonCancelledStatusBar,
  'report-not-sent': (l) => l.remoteReasonReportNotSent,
  'report-failed': (l) => l.remoteReasonReportFailed,
  'sms-search-disabled': (l) => l.remoteReasonSmsDisabled,
  'sms-search-refused': (l) => l.remoteReasonSmsRefused,
  'sms-search-failed': (l) => l.remoteReasonSmsFailed,
  'calls-search-disabled': (l) => l.remoteReasonCallsDisabled,
  'calls-search-refused': (l) => l.remoteReasonCallsRefused,
  'calls-search-failed': (l) => l.remoteReasonCallsFailed,
  'location-disabled': (l) => l.remoteReasonLocationDisabled,
  'location-refused': (l) => l.remoteReasonLocationRefused,
  'location-unavailable': (l) => l.remoteReasonLocationUnavailable,
  'location-failed': (l) => l.remoteReasonLocationFailed,
  'camera-snap-disabled': (l) => l.remoteReasonCameraDisabled,
  'camera-snap-refused': (l) => l.remoteReasonCameraRefused,
  'camera-snap-no-foreground': (l) => l.remoteReasonCameraNoForeground,
  'camera-snap-failed': (l) => l.remoteReasonCameraFailed,
  'contacts-search-disabled': (l) => l.remoteReasonContactsDisabled,
  'contacts-search-refused': (l) => l.remoteReasonContactsRefused,
  'contacts-search-failed': (l) => l.remoteReasonContactsFailed,
  'app-launch-unknown-name': (l) => l.remoteReasonAppLaunchUnknownName,
  'app-launch-refused': (l) => l.remoteReasonAppLaunchRefused,
  'app-launch-failed': (l) => l.remoteReasonAppLaunchFailed,
  'device-state-push-refused': (l) => l.remoteReasonDeviceStateRefused,
  'alert-ring-refused': (l) => l.remoteReasonAlertRefused,
  'listener:start': (l) => l.remoteReasonListenerStart,
  'listener:stop': (l) => l.remoteReasonListenerStop,
  // ── T201：发起端与包侧真会落到 reason 那一格的码 ────────────────────
  // 11 枚 `FnthinkSendStatus` 名称（`send_kernel.dart`；发送页在 reason 缺失时用它）
  'accepted': (l) => l.remoteReasonSendAccepted,
  'rejectedUnsigned': (l) => l.remoteReasonSendRejectedUnsigned,
  'rejectedCapability': (l) => l.remoteReasonSendRejectedCapability,
  'replayed': (l) => l.remoteReasonSendReplayed,
  'needsCalibration': (l) => l.remoteReasonSendNeedsCalibration,
  'rateLimited': (l) => l.remoteReasonSendRateLimited,
  'transportError': (l) => l.remoteReasonSendTransportError,
  'signingUnavailable': (l) => l.remoteReasonSendSigningUnavailable,
  'preconditionFailed': (l) => l.remoteReasonSendPreconditionFailed,
  'badInput': (l) => l.remoteReasonSendBadInput,
  'unparseable': (l) => l.remoteReasonSendUnparseable,
  // 发送内核自己造的那几枚整串理由（`_lastReason = '…'`）
  'ts-expired-needs-calibration': (l) => l.remoteReasonTsExpired,
  'nonce-replayed': (l) => l.remoteReasonNonceReplayed,
  'unsigned-or-unknown': (l) => l.remoteReasonUnsignedOrUnknown,
  'accepted-without-message-id': (l) => l.remoteReasonAcceptedWithoutId,
  // 原生通道失败码（`WebhookResponseParser.DeliveryStatus`）
  'BIZ_FAIL': (l) => l.remoteReasonBizFail,
  'HTTP_FAIL': (l) => l.remoteReasonHttpFail,
  'NETWORK_FAIL': (l) => l.remoteReasonNetworkFail,
  'RATE_LIMITED': (l) => l.remoteReasonRateLimitedNative,
  // ── 1.6：发送前/发送中本机就能细分出来的拒绝码 ──────────────────────
  'send-unpaired': (l) => l.remoteReasonSendUnpaired,
  'send-rejected-other': (l) => l.remoteReasonSendRejectedOther,
  // 接入端点那条面（`fnthink_endpoint_send.dart` / `fnthink_webhook_targets.dart`）
  'not-an-endpoint-target': (l) => l.remoteReasonNotEndpointTarget,
  'contract-unavailable': (l) => l.remoteReasonContractUnavailable,
  'endpoint-rejected': (l) => l.remoteReasonEndpointRejected,
};

/// 前缀族：族名 →（尾串原样带出）。
final Map<String, String Function(AppLocalizations, String)> _families = {
  'source-not-allowed': (l, t) => l.remoteReasonSourceNotAllowed(t),
  'not-granted': (l, t) => l.remoteReasonNotGranted(t),
  'missing-grant': (l, t) => l.remoteReasonMissingGrant(t),
  'unknown-action': (l, t) => l.remoteReasonUnknownAction(t),
  'unknown-setting': (l, t) => l.remoteReasonUnknownSetting(t),
  'unknown-item': (l, t) => l.remoteReasonUnknownItem(t),
  'unknown-ceiling': (l, t) => l.remoteReasonUnknownCeiling(t),
  'level': (l, t) => l.remoteReasonLevel(t),
  'unmapped-action': (l, t) => l.remoteReasonUnmappedAction(t),
  'not-applied': (l, t) => l.remoteReasonNotApplied(t),
  // 参数形状那一族（`fnthink_l2_actions.dart` 与 `fnthink_grant_items.dart` 的拒绝码）。
  // 尾巴是**动作名或那一段参数** ⇒ 原样带出，别在这一格再翻一次动作名（那是第二个作者）。
  // 这一族是守卫 ①（双向差集）量出来的，不是手抄的：少了任何一枚，那一格就落成机器词。
  'bad-argument-kind': (l, t) => l.remoteReasonBadArgumentKind(t),
  // T189 execute 形态：argument 不是 JSON 对象 / JSON 解析失败（尾巴是那枚键名）。
  'bad-argument-format': (l, t) => l.remoteReasonBadArgumentFormat(t),
  'bad-argument-json': (l, t) => l.remoteReasonBadArgumentJson(t),
  'bad-channel-argument': (l, t) => l.remoteReasonBadChannelArgument(t),
  'bad-keyword': (l, t) => l.remoteReasonBadKeyword(t),
  'bad-report-count': (l, t) => l.remoteReasonBadReportCount(t),
  'missing-argument': (l, t) => l.remoteReasonMissingArgument(t),
  'no-such-channel': (l, t) => l.remoteReasonNoSuchChannel(t),
  'unexpected-argument': (l, t) => l.remoteReasonUnexpectedArgument(t),
  'unknown-target-word': (l, t) => l.remoteReasonUnknownTargetWord(t),
  // 形状最松的一族：尾巴可能是动作名、可能是异常文本 ⇒ 只说"抛了异常"，不替它挑原因。
  'threw': (l, t) => l.remoteReasonThrew(t),
  // ── T201：发送内核的 `<族>:<细节>` 那几族 ─────────────────────────────
  'signing': (l, t) => l.remoteReasonSigningFailed(t),
  'transport': (l, t) => l.remoteReasonTransportFailed(t),
  'rate-limited': (l, t) => l.remoteReasonRateLimitFamily(t),
  'capability': (l, t) => l.remoteReasonCapabilityFamily(t),
  'unexpected-status': (l, t) => l.remoteReasonUnexpectedStatus(t),
  // ── 1.6：发送页细分出的拒绝码 + 接入端点 HTTP 码 ──────────────────────
  'send-level-insufficient': (l, t) => l.remoteReasonSendLevelInsufficient(t),
  'send-item-not-granted': (l, t) => l.remoteReasonSendItemNotGranted(t),
  'send-unknown-item': (l, t) => l.remoteReasonSendUnknownItem(t),
  'endpoint-http': (l, t) => l.remoteReasonEndpointHttp(t),
};

/// 每一枚整串词的环节 + 下一步（与 [_exact] 逐 key 一一对应，守卫双向钉）。
const Map<String, _ReasonMeta> _exactMeta = {
  'switch-off': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.remoteSettings,
  ),
  'message-level-only': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.pairing,
  ),
  'local-trigger-off': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.remoteSettings,
  ),
  'app-not-allowed': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.remoteSettings,
  ),
  'missing-item': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.argument,
  ),
  'confirm-required': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.confirm,
  ),
  'auth:wrong': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.credential,
  ),
  'auth:missing-required': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.credential,
  ),
  'auth:unsupported-mode': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.credentialMode,
  ),
  'terminal-state': _ReasonMeta(
    RemoteReasonStage.state,
    RemoteReasonAdvice.state,
  ),
  'illegal-move': _ReasonMeta(
    RemoteReasonStage.state,
    RemoteReasonAdvice.state,
  ),
  'interrupted': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.retry,
  ),
  'no-receipt': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.receipt,
  ),
  'cancelled-by-user': _ReasonMeta(
    RemoteReasonStage.state,
    RemoteReasonAdvice.cancelled,
  ),
  'cancelled-from-status-bar': _ReasonMeta(
    RemoteReasonStage.state,
    RemoteReasonAdvice.cancelled,
  ),
  'report-not-sent': _ReasonMeta(
    RemoteReasonStage.report,
    RemoteReasonAdvice.delivery,
  ),
  'report-failed': _ReasonMeta(
    RemoteReasonStage.report,
    RemoteReasonAdvice.delivery,
  ),
  'sms-search-disabled': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'sms-search-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'sms-search-failed': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'calls-search-disabled': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'calls-search-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'calls-search-failed': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'location-disabled': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'location-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'location-unavailable': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'location-failed': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'camera-snap-disabled': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'camera-snap-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'camera-snap-no-foreground': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'camera-snap-failed': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'contacts-search-disabled': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'contacts-search-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'contacts-search-failed': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.localData,
  ),
  'app-launch-unknown-name': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'app-launch-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'app-launch-failed': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'device-state-push-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'alert-ring-refused': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'listener:start': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'listener:stop': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'accepted': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.receipt,
  ),
  'rejectedUnsigned': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.signing,
  ),
  'rejectedCapability': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'replayed': _ReasonMeta(RemoteReasonStage.send, RemoteReasonAdvice.retry),
  'needsCalibration': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.calibration,
  ),
  'rateLimited': _ReasonMeta(RemoteReasonStage.send, RemoteReasonAdvice.retry),
  'transportError': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.connection,
  ),
  'signingUnavailable': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.signing,
  ),
  'preconditionFailed': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.precondition,
  ),
  'badInput': _ReasonMeta(RemoteReasonStage.send, RemoteReasonAdvice.argument),
  'unparseable': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.connection,
  ),
  'ts-expired-needs-calibration': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.calibration,
  ),
  'nonce-replayed': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.retry,
  ),
  'unsigned-or-unknown': _ReasonMeta(
    RemoteReasonStage.auth,
    RemoteReasonAdvice.signing,
  ),
  'accepted-without-message-id': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.receipt,
  ),
  'BIZ_FAIL': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.delivery,
  ),
  'HTTP_FAIL': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.connection,
  ),
  'NETWORK_FAIL': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.connection,
  ),
  'RATE_LIMITED': _ReasonMeta(
    RemoteReasonStage.delivery,
    RemoteReasonAdvice.retry,
  ),
  'send-unpaired': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'send-rejected-other': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'not-an-endpoint-target': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.endpoint,
  ),
  'contract-unavailable': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.precondition,
  ),
  'endpoint-rejected': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.endpoint,
  ),
};

/// 每一个前缀族的环节 + 下一步（与 [_families] 逐 key 一一对应，守卫双向钉）。
const Map<String, _ReasonMeta> _familyMeta = {
  'source-not-allowed': _ReasonMeta(
    RemoteReasonStage.receive,
    RemoteReasonAdvice.remoteSettings,
  ),
  'not-granted': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'missing-grant': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'unknown-action': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'unknown-setting': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'unknown-item': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'unknown-ceiling': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'level': _ReasonMeta(RemoteReasonStage.decision, RemoteReasonAdvice.pairing),
  'unmapped-action': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'not-applied': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.execution,
  ),
  'bad-argument-kind': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'bad-argument-format': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'bad-argument-json': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'bad-channel-argument': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.channel,
  ),
  'bad-keyword': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'bad-report-count': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'missing-argument': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'no-such-channel': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.channel,
  ),
  'unexpected-argument': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'unknown-target-word': _ReasonMeta(
    RemoteReasonStage.execute,
    RemoteReasonAdvice.argument,
  ),
  'threw': _ReasonMeta(RemoteReasonStage.execute, RemoteReasonAdvice.execution),
  'signing': _ReasonMeta(RemoteReasonStage.auth, RemoteReasonAdvice.signing),
  'transport': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.connection,
  ),
  'rate-limited': _ReasonMeta(RemoteReasonStage.send, RemoteReasonAdvice.retry),
  'capability': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'unexpected-status': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.precondition,
  ),
  'send-level-insufficient': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'send-item-not-granted': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.pairing,
  ),
  'send-unknown-item': _ReasonMeta(
    RemoteReasonStage.decision,
    RemoteReasonAdvice.version,
  ),
  'endpoint-http': _ReasonMeta(
    RemoteReasonStage.send,
    RemoteReasonAdvice.endpoint,
  ),
};

/// 两张键集与两张元数据表，**只给守卫用**（双向差集要拿表与源码对；表本身不对外可写）。
Set<String> get remoteReasonExactKeys => _exact.keys.toSet();

/// 前缀族名集合（同上调；`item:` 是包装、不算一族，故不在这里）。
Set<String> get remoteReasonFamilyNames => _families.keys.toSet();

/// 元数据是否齐全的守卫读口（只返回缺 meta 的 key，正常应为空）。
Set<String> get remoteReasonKeysMissingMeta => {
  for (final k in _exact.keys)
    if (!_exactMeta.containsKey(k)) k,
  for (final k in _families.keys)
    if (!_familyMeta.containsKey(k)) k,
  for (final k in _exactMeta.keys)
    if (!_exact.containsKey(k)) 'meta:$k',
  for (final k in _familyMeta.keys)
    if (!_families.containsKey(k)) 'meta:$k',
};
