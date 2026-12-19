// 档位能力目录（发送页、权限编辑器与判据共用的唯一派生入口）。
//
// 档位语义以契约 `capabilities.levelMeaning` 为准：
// - `L1` **消息**：配对即有，只发纯文本通知，不执行动作、不改设置；
// - `L2` **应用动作**：逐项授权后执行，本档只列 L2 动作；
// - `L3` **系统设置**：默认全关、逐项授权、每次需本机确认，本档只列 L3 设置。
//
// 旧的 L2 动作 `listener:start` / `listener:stop` 与 L3 设置 `monitoring`
// （监听服务总开关）能力重叠。监听启停统一归 L3 `monitoring`，这两个旧动作
// 不再出现在发送页与权限编辑器中；协议层仍保留它们作为旧对端的兼容词。
library;

import 'package:fnthink_push/fnthink_push.dart';

const String kFnthinkMessageLevel = 'L1';
const String kFnthinkActionLevel = 'L2';
const String kFnthinkSettingLevel = 'L3';

/// 与 L3 `monitoring` 重叠、不再向用户开放的历史 L2 动作。
const Set<String> kFnthinkLegacyHiddenL2Actions = {
  'listener:start',
  'listener:stop',
};

bool fnthinkLevelIsMessage(String level) => level == kFnthinkMessageLevel;

bool fnthinkLevelIsCommand(String level) =>
    level == kFnthinkActionLevel || level == kFnthinkSettingLevel;

/// 发送指令时可选的档位（L1 不是指令档）。
List<String> fnthinkCommandLevels(FnthinkContract contract) => contract
    .capabilityLevels
    .where(fnthinkLevelIsCommand)
    .toList(growable: false);

/// L2 档当前对用户开放的动作（去掉已由 L3 承担的历史动作）。
List<String> fnthinkVisibleL2Actions(FnthinkContract contract) => contract
    .l2Actions
    .where((action) => !kFnthinkLegacyHiddenL2Actions.contains(action))
    .toList(growable: false);

/// 某一档可操作的内容：L1 消息档没有任何动作，L2 仅应用动作，L3 仅系统设置。
List<String> fnthinkActionsForLevel(FnthinkContract contract, String level) {
  if (level == kFnthinkActionLevel) return fnthinkVisibleL2Actions(contract);
  if (level == kFnthinkSettingLevel) {
    return contract.l3Settings.keys.toList(growable: false);
  }
  return const <String>[];
}
