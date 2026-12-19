import 'package:fnthink_push/fnthink_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_tier_catalog.dart';

/// 三档边界目录（2026-12-19 补；同日补 L1 只读基础状态查询）：
/// L1 消息与只读基础状态 / L2 应用动作 / L3 系统设置互斥。
void main() {
  final contract = FnthinkContract.readFile();

  test('指令档含 L1/L2/L3，L1 同时保留消息与只读基础状态查询', () {
    expect(fnthinkCommandLevels(contract), ['L1', 'L2', 'L3']);
    expect(fnthinkLevelIsCommand('L1'), isTrue);
    expect(fnthinkLevelIsMessage('L1'), isTrue);
  });

  test('每档只列本档能力，且互不重叠', () {
    final l1 = fnthinkActionsForLevel(contract, 'L1').toSet();
    final l2 = fnthinkActionsForLevel(contract, 'L2').toSet();
    final l3 = fnthinkActionsForLevel(contract, 'L3').toSet();
    expect(l1, {
      'battery:get',
      'temperature:get',
      'signal:get',
      'network:get',
      'device:info',
      'storage:get',
    });
    expect(l2, isNotEmpty);
    expect(l3, isNotEmpty);
    expect(l1.intersection(l2), isEmpty, reason: 'L1 与 L2 可操作内容不允许重叠');
    expect(l1.intersection(l3), isEmpty, reason: 'L1 与 L3 可操作内容不允许重叠');
    expect(l2.intersection(l3), isEmpty, reason: 'L2 与 L3 可操作内容不允许重叠');
    expect(l2, isNot(contains('monitoring')));
    expect(l2, isNot(contains('notification:reply')));
    expect(l3, contains('monitoring'));
    expect(l3, contains('notification:reply'));
  });

  test('旧的 L2 监听启停动作已从用户可操作目录隐藏（统一归 L3 monitoring）', () {
    final l2 = fnthinkActionsForLevel(contract, 'L2');
    expect(l2, isNot(contains('listener:start')));
    expect(l2, isNot(contains('listener:stop')));
    // 契约里仍保留这两项做旧对端兼容，而不是从协议词表删掉。
    expect(contract.l2Actions, containsAll(kFnthinkLegacyHiddenL2Actions));
  });
}
