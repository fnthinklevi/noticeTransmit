import 'package:notice_transmit/services/fnthink_l1_actions.dart';

/// 测试用的空 L1 执行器：不关心 L1 查询的用例传它即可，
/// L1 专项用例自行注入会记录/返回脚本结果的实现。
class NoopL1Executor implements FnthinkL1Executor {
  const NoopL1Executor();

  Future<FnthinkL1Result> _noop() async =>
      const FnthinkL1Result.failed('report-failed');

  @override
  Future<FnthinkL1Result> queryBattery() => _noop();

  @override
  Future<FnthinkL1Result> queryTemperature() => _noop();

  @override
  Future<FnthinkL1Result> querySignal() => _noop();

  @override
  Future<FnthinkL1Result> queryNetwork() => _noop();

  @override
  Future<FnthinkL1Result> queryDeviceInfo() => _noop();

  @override
  Future<FnthinkL1Result> queryStorage() => _noop();
}
