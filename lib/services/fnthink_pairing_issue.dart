import 'fnthink_credential_store.dart';

/// 「挂出一枚新口令 → 交给服务器」的唯一流程。
///
/// 设备配对页身份卡上的「挂出一枚新口令」与配对弹层扫码格里的「新建」必须完全同一套动作：
/// 挂码 + 补齐地址码 + 清「上一枚已用过」标记（由宿主 [onArm] 打包），再由 [onPublish]
/// 交给协调者发布；结论也只有这里判一次（`ok` / `note`），文案的**唯一作者**仍是
/// `fnthinkPairingAckText`，调用方拿同一句去弹层或格子里显示。
///
/// 这里不碰 UI、不碰日志、不持有口令副本：一次性口令只在这条调用栈里过一遍。
typedef FnthinkPairingArm = Future<FnthinkArmedPairingCode?> Function();
typedef FnthinkPairingPublish = Future<({bool ok, String? reason})> Function(
  String code,
);

/// 一次「新建口令」的结果（给调用方回填界面读数 / 弹同一句结论）。
class FnthinkPairingIssueOutcome {
  const FnthinkPairingIssueOutcome({
    required this.armed,
    required this.acked,
    required this.note,
    required this.credentialError,
  });

  /// 挂出来的那一枚。null = 没挂成（凭证损坏时看 [credentialError]）。
  final FnthinkArmedPairingCode? armed;

  /// 服务器收下没有。null = 没走到发布那一步（[armed] 为 null）。
  final bool? acked;

  /// 发布失败时协调者给的原因（同 `fnthinkPairingAckText` 的 note 参数）。
  final String? note;

  /// 存量凭证与契约对不上时原话（与 `FnthinkCredentialCorrupted.reason` 同源）。
  final String? credentialError;
}

/// 执行一次新建口令流程。不抛：凭证损坏收成 [credentialError]，与身份卡原先的 catch 同形。
Future<FnthinkPairingIssueOutcome> fnthinkIssuePairingCode({
  required FnthinkPairingArm onArm,
  required FnthinkPairingPublish onPublish,
}) async {
  FnthinkArmedPairingCode? armed;
  try {
    armed = await onArm();
  } on FnthinkCredentialCorrupted catch (e) {
    return FnthinkPairingIssueOutcome(
      armed: null,
      acked: null,
      note: null,
      credentialError: e.reason,
    );
  }
  if (armed == null) {
    return const FnthinkPairingIssueOutcome(
      armed: null,
      acked: null,
      note: null,
      credentialError: null,
    );
  }
  final result = await onPublish(armed.code.value);
  return FnthinkPairingIssueOutcome(
    armed: armed,
    acked: result.ok,
    note: result.ok ? null : (result.reason ?? 'no-answer'),
    credentialError: null,
  );
}
