import 'package:fnthink_push/fnthink_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_l1_actions.dart';

/// 记录哪种查询被派发到执行器，其余方法统一返回失败（只有被派发的那一项会返回 ok）。
class _RecordingExecutor implements FnthinkL1Executor {
  final List<String> calls = [];

  @override
  Future<FnthinkL1Result> queryBattery() async {
    calls.add('battery:get');
    return const FnthinkL1Result.ok('{"battery":1}');
  }

  @override
  Future<FnthinkL1Result> queryTemperature() async {
    calls.add('temperature:get');
    return const FnthinkL1Result.ok('{"temperature":1}');
  }

  @override
  Future<FnthinkL1Result> querySignal() async {
    calls.add('signal:get');
    return const FnthinkL1Result.ok('{"signal":1}');
  }

  @override
  Future<FnthinkL1Result> queryNetwork() async {
    calls.add('network:get');
    return const FnthinkL1Result.ok('{"network":1}');
  }

  @override
  Future<FnthinkL1Result> queryDeviceInfo() async {
    calls.add('device:info');
    return const FnthinkL1Result.ok('{"device":1}');
  }

  @override
  Future<FnthinkL1Result> queryStorage() async {
    calls.add('storage:get');
    return const FnthinkL1Result.ok('{"storage":1}');
  }
}

class _ThrowingExecutor implements FnthinkL1Executor {
  @override
  Future<FnthinkL1Result> queryBattery() async => throw StateError('boom');

  @override
  Future<FnthinkL1Result> queryTemperature() async =>
      const FnthinkL1Result.failed('unused');

  @override
  Future<FnthinkL1Result> querySignal() async =>
      const FnthinkL1Result.failed('unused');

  @override
  Future<FnthinkL1Result> queryNetwork() async =>
      const FnthinkL1Result.failed('unused');

  @override
  Future<FnthinkL1Result> queryDeviceInfo() async =>
      const FnthinkL1Result.failed('unused');

  @override
  Future<FnthinkL1Result> queryStorage() async =>
      const FnthinkL1Result.failed('unused');
}

void main() {
  final contract = FnthinkContract.readFile();

  group('L1 词表契约', () {
    test('L1 只读基础状态查询与 L2 动作、L3 设置互斥', () {
      expect(contract.l1Actions, isNotEmpty);
      expect(contract.l1Actions.toSet(), hasLength(contract.l1Actions.length));
      expect(
        contract.l1Actions.toSet().intersection(contract.l2Actions.toSet()),
        isEmpty,
      );
      expect(
        contract.l1Actions.toSet().intersection(
          contract.l3Settings.keys.toSet(),
        ),
        isEmpty,
      );
      for (final action in const [
        'battery:get',
        'temperature:get',
        'signal:get',
        'network:get',
        'device:info',
        'storage:get',
      ]) {
        expect(contract.l1Actions, contains(action));
      }
    });
  });

  group('parseL1Item', () {
    test('词表内动作逐项解析成功', () {
      for (final action in contract.l1Actions) {
        expect(
          parseL1Item(contract, action),
          FnthinkL1Ok(FnthinkL1Action(action)),
        );
      }
    });

    test('缺失/空串拒为 missing-item', () {
      expect(
        parseL1Item(contract, null),
        const FnthinkL1Rejected('missing-item'),
      );
      expect(
        parseL1Item(contract, ''),
        const FnthinkL1Rejected('missing-item'),
      );
    });

    test('L2/L3 动作不在 L1 词表内', () {
      expect(
        parseL1Item(contract, 'alert:ring'),
        const FnthinkL1Rejected('unknown-action:alert:ring'),
      );
      expect(
        parseL1Item(contract, 'notification:reply'),
        const FnthinkL1Rejected('unknown-action:notification:reply'),
      );
    });

    test('L1 查询不接受任何参数', () {
      expect(
        parseL1Item(contract, 'battery:get/now'),
        const FnthinkL1Rejected('unexpected-argument:battery:get'),
      );
    });
  });

  group('dispatchL1Action', () {
    test('词表内每项都派发到对应执行器方法并回传结果', () async {
      final executor = _RecordingExecutor();
      final results = <String, FnthinkL1Result>{};
      for (final action in contract.l1Actions) {
        results[action] = await dispatchL1Action(
          contract,
          executor,
          FnthinkL1Action(action),
        );
      }
      expect(executor.calls, unorderedEquals(contract.l1Actions));
      for (final action in contract.l1Actions) {
        expect(results[action]!.ok, isTrue, reason: action);
      }
    });

    test('词表外动作被拒为 unknown-action，不触达执行器', () async {
      final executor = _RecordingExecutor();
      final result = await dispatchL1Action(
        contract,
        executor,
        const FnthinkL1Action('alert:ring'),
      );
      expect(result.ok, isFalse);
      expect(result.reason, 'unknown-action:alert:ring');
      expect(executor.calls, isEmpty);
    });

    test('执行器抛异常收敛为 threw:<action>', () async {
      final result = await dispatchL1Action(
        contract,
        _ThrowingExecutor(),
        const FnthinkL1Action('battery:get'),
      );
      expect(result.ok, isFalse);
      expect(result.reason, 'threw:battery:get');
    });
  });
}
