import 'package:fnthink_push/fnthink_push.dart';

import 'fnthink_credential_store.dart';
import 'fnthink_pairing_lifecycle.dart';

/// 本机配对二维码的唯一拼装口：把「现在的身份快照 + 口令生命周期」变成二维码里印的那串文本
/// （`FnthinkPairingRequest.qrText` 外面套 [FnthinkPairingQrEnvelope] 封套）。
///
/// 身份卡（设备配对 / 设置页）与配对弹层里的「展示自己二维码」都走这里，不另拼第二份：
/// 两处显示的是同一枚口令，码里的字段顺序、版本、最低档都必须逐字相同；哪天改了载荷拼法
/// 或封套，两处一起变。
///
/// 只在口令还没「死」的时候给码（`active` / `unknown`）：`consumed` / `expired` /
/// `notPublished` 时返回 null —— 那等于让这台替一枚死码作担保。没有契约也返回 null
/// （字段名/前缀/版本只从契约读，不自己编一份）。
String? fnthinkPairingQrText({
  required FnthinkContract? contract,
  required String? addressCode,
  required FnthinkArmedPairingCode? pairing,
  required FnthinkPairingLifecycle? lifecycle,
}) {
  if (contract == null ||
      addressCode == null ||
      pairing == null ||
      lifecycle == null) {
    return null;
  }
  if (lifecycle != FnthinkPairingLifecycle.active &&
      lifecycle != FnthinkPairingLifecycle.unknown) {
    return null;
  }
  return FnthinkPairingQrEnvelope.seal(
    FnthinkPairingRequest(
      addressCode: addressCode,
      pairingCode: pairing.code.value,
      level: contract.pairRequestableLevels.first,
      contractVersion: contract.contractVersion,
    ).qrText(contract),
  );
}
