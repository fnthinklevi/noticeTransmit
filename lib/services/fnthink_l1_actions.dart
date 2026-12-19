import 'package:fnthink_push/fnthink_push.dart';

/// L1 只读基础状态查询（2026-12-19 补）：解析、执行器接口与派发。
///
/// 与 L2 动作表、L3 设置表**三表互斥**：L1 的每一项只读取一项低敏感基础状态并回传，
/// 不改设置、不读通知/短信/通话/通讯录/位置/照片等私人内容；配对即有、无需逐项授权与凭据。
/// 词表以契约 `capabilities.l1.actions` 为唯一出处。

class FnthinkL1Action {
  const FnthinkL1Action(this.name);

  final String name;

  @override
  bool operator ==(Object other) =>
      other is FnthinkL1Action && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'FnthinkL1Action($name)';
}

sealed class FnthinkL1Parse {
  const FnthinkL1Parse();
}

class FnthinkL1Ok extends FnthinkL1Parse {
  const FnthinkL1Ok(this.action);

  final FnthinkL1Action action;

  @override
  bool operator ==(Object other) =>
      other is FnthinkL1Ok && other.action == action;

  @override
  int get hashCode => action.hashCode;
}

class FnthinkL1Rejected extends FnthinkL1Parse {
  const FnthinkL1Rejected(this.reason);

  final String reason;

  @override
  String toString() => 'FnthinkL1Rejected($reason)';

  @override
  bool operator ==(Object other) =>
      other is FnthinkL1Rejected && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}

/// 一条 L1 查询的执行结果：成功时必带一段可回传正文；失败带本机失败原因。
class FnthinkL1Result {
  const FnthinkL1Result.ok(String this.payload) : reason = null;
  const FnthinkL1Result.failed(String this.reason) : payload = null;

  final String? payload;
  final String? reason;

  bool get ok => reason == null;
}

/// 把载荷里的 `item` 读成 L1 查询。纯函数：只读契约，不碰系统。
///
/// L1 查询不接受任何参数：主体形状与 L2 相同（`<family>:<verb>`），
/// 出现 `/<参数>` 一律拒为 `unexpected-argument:<name>`。
FnthinkL1Parse parseL1Item(FnthinkContract contract, String? item) {
  if (item == null || item.isEmpty) {
    return const FnthinkL1Rejected('missing-item');
  }
  final head = item.split('/');
  final name = head.first;
  if (!contract.l1Actions.contains(name)) {
    return FnthinkL1Rejected('unknown-action:$name');
  }
  if (head.length > 1) {
    return FnthinkL1Rejected('unexpected-argument:$name');
  }
  return FnthinkL1Ok(FnthinkL1Action(name));
}

/// 设备侧执行 L1 只读查询的那一层（真正碰系统/快照的那一半）。
abstract class FnthinkL1Executor {
  Future<FnthinkL1Result> queryBattery();
  Future<FnthinkL1Result> queryTemperature();
  Future<FnthinkL1Result> querySignal();
  Future<FnthinkL1Result> queryNetwork();
  Future<FnthinkL1Result> queryDeviceInfo();
  Future<FnthinkL1Result> queryStorage();
}

/// 按词表派发一项 L1 查询；不在词表里的名字拒为 `unknown-action`。
Future<FnthinkL1Result> dispatchL1Action(
  FnthinkContract contract,
  FnthinkL1Executor executor,
  FnthinkL1Action action,
) async {
  try {
    if (!contract.l1Actions.contains(action.name)) {
      return FnthinkL1Result.failed('unknown-action:${action.name}');
    }
    switch (action.name) {
      case 'battery:get':
        return await executor.queryBattery();
      case 'temperature:get':
        return await executor.queryTemperature();
      case 'signal:get':
        return await executor.querySignal();
      case 'network:get':
        return await executor.queryNetwork();
      case 'device:info':
        return await executor.queryDeviceInfo();
      case 'storage:get':
        return await executor.queryStorage();
      default:
        return FnthinkL1Result.failed('unknown-action:${action.name}');
    }
  } catch (e) {
    return FnthinkL1Result.failed('threw:${action.name}');
  }
}
