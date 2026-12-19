import 'package:flutter/services.dart';

import 'platform_channel.dart';

/// R374：按 `family:id` 清原生 `ChannelAvailability` 的连续失败计数。
///
/// 原生三族（webhook / app / email）的测试、探测方法自己在「通」的分支里清；
/// 幻念族的探针与设备档测试是纯 Dart 发出的，成功后只能由 Dart 回调原生这一发。
/// 判据由调用方掌握（webhook 只认 `countsAsSendEvidence()`；幻念只认探针 `ready:true`），
/// 这里只负责把 `family` 与 `channelId` 原样送过去；空 id 一律不发（未保存的新配置
/// 不能去清别的通道），调用失败也不许把已经成功的测试改判成失败。
Future<bool> resetNativeChannelFailures(
  String family,
  String? channelId, {
  MethodChannel? channel,
}) async {
  final id = channelId?.trim() ?? '';
  if (family.trim().isEmpty || id.isEmpty) return false;
  try {
    final result = await (channel ?? AppChannels.notification)
        .invokeMethod<Object?>('clearChannelFailures', {
          'family': family.trim(),
          'channelId': id,
        });
    return result == true;
  } catch (_) {
    // 原生未就绪 / 测试缺桩：辅助清零失败不该影响测试结论本身。
    return false;
  }
}
