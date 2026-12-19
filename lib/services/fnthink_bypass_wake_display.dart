import '../l10n/app_localizations.dart';
import 'fnthink_presence_scheduler.dart';

/// 幻念旁路唤醒（通知门铃）的状态文案：接收页自检文本与独立设置页共用同一作者。
///
/// 优先按当前配置说「未配置」，避免把「未配置门铃」误读成「门铃没有收到」；
/// 已配置但原生读不到 diag（旧原生 / 状态读失败）时如实说读不到，不伪造「还没有记录」。
String fnthinkBypassWakeStatusText(
  AppLocalizations l10n, {
  required bool enabled,
  required String packageName,
  required FnthinkDiagSnapshot? diag,
}) {
  if (!enabled || packageName.isEmpty) {
    return l10n.fnthinkBypassWakeStatusUnconfigured;
  }
  if (diag == null) return l10n.fnthinkBypassWakeStatusUnavailable;
  if (diag.lastDoorbellAt <= 0) return l10n.fnthinkBypassWakeStatusNever;
  return l10n.fnthinkBypassWakeStatusAt(
    _clock(diag.lastDoorbellAt),
    fnthinkBypassWakeResultText(l10n, diag.lastDoorbellResult),
  );
}

String fnthinkBypassWakeResultText(AppLocalizations l10n, String code) {
  switch (code) {
    case 'enqueued':
      return l10n.fnthinkBypassWakeResultEnqueued;
    case 'throttled':
      return l10n.fnthinkBypassWakeResultThrottled;
    case 'receive_off':
      return l10n.fnthinkBypassWakeResultReceiveOff;
    case 'enqueue_failed':
      return l10n.fnthinkBypassWakeResultFailed;
    default:
      return code.isEmpty ? '—' : code;
  }
}

String _clock(int millis) {
  final at = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
}
