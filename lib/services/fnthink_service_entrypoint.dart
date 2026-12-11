import 'dart:async';
import 'dart:ui' show DartPluginRegistrant, PluginUtilities;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../di/service_locator.dart';
import 'fnthink_fanout_entrypoint.dart';
import 'fnthink_presence_scheduler.dart';
import 'fnthink_receive_coordinator.dart';
import 'fnthink_service_bridge.dart';

/// 常驻服务引擎的 handle 键（不带 `flutter.` 前缀；原生读 `flutter.fnthink_service_handle`）。
const String kFnthinkServiceHandleKey = 'fnthink_service_handle';

/// 与原生 `FnthinkServiceEngine.SERVICE_CHANNEL` 同名。
const String kFnthinkServiceChannel = 'com.fnthink.notice/service';

/// 把服务引擎入口写进 prefs。UI 冷启动写一次，服务引擎起来后再重写一次。
Future<bool> publishFnthinkServiceHandle() async {
  final handle = PluginUtilities.getCallbackHandle(fnthinkServiceEntrypoint);
  if (handle == null) return false;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(kFnthinkServiceHandleKey, handle.toRawHandle());
  return true;
}

/// 常驻服务引擎入口（T197 片3）：服务进程里一直活着，只在 UI 不再持有收货循环时接管。
///
/// 与 [fnthinkPresenceEntrypoint] 的区别：那一颗只跑一轮就退出（WorkManager 的兜底），
/// 这一颗**不退出**——正常交接靠原生转来的 `uiReceiveActive` 事件（UI 循环起/停各一发，
/// 划掉任务时原生直接置 false）；60 秒一次的同步只做兜底心跳、报活与事件丢失后的纠偏，
/// 同时在同一颗 isolate 里接住原生转来的 `fanoutNow`（发送端秒级的那一半）。
///
/// ⚠ 必须 `@pragma('vm:entry-point')`：只有原生按 handle 进，没有 Dart 调用点。
/// ⚠ 先 binding 再插件注册：这是独立 isolate，没有 `runApp` 就没有 `defaultBinaryMessenger`。
@pragma('vm:entry-point')
Future<void> fnthinkServiceEntrypoint() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  // 长活引擎要持 SSE；它不是"只活一轮"的后台轮。
  fnthinkAllowStream = true;
  // 与后台轮同一档：不开常驻轮询档/不持前台锁（那是 UI 与原生服务的事），
  // 但允许门铃。重连退避沿用后台那一档的上限。
  fnthinkBackgroundIsolate = true;
  // 后台引擎没有界面：不许替用户做任何破坏性开库动作。
  DatabaseHelper.allowDestructiveOpen = false;

  if (!getIt.isRegistered<FnthinkReceiveCoordinator>()) setupLocator();
  final coordinator = getIt<FnthinkReceiveCoordinator>();

  // handle 由 UI 主 isolate 写（`PluginUtilities.getCallbackHandle` 的根 isolate 语义）：
  // 后台 isolate 不重写这三枚，避免把 UI 写好的值覆盖成 null/旧值。
  const channel = MethodChannel(kFnthinkServiceChannel);
  channel.setMethodCallHandler((call) async {
    if (call.method == 'fanoutNow') {
      await drainPendingFanout();
      return true;
    }
    if (call.method == 'uiReceiveActive') {
      await _applyUiReceiveActive(coordinator, call.arguments == true);
      return true;
    }
    if (call.method == 'stop') {
      coordinator.stopLoopOnly();
      return true;
    }
    if (call.method == 'closeDb') {
      // 原生在销毁这颗引擎之前先叫这一发：计划内关闭把连接从插件的进程静态表里
      // 摘掉，避免"引擎死了、连接还攥着事务"成为整个库的残留锁。
      await DatabaseHelper().close();
      return true;
    }
    return null;
  });

  // 原生那一份静态状态在进程内保留：UI 循环起/停时已经写过，服务引擎晚启动也能
  // 读到当前值（进程被杀后默认 false ⇒ 服务接管，不会抱着旧心跳让位）。
  final uiActive =
      await channel.invokeMethod<bool>('getUiReceiveActive') ?? false;
  await _applyUiReceiveActive(coordinator, uiActive);

  // 兜底一拍：事件通道丢了、或者 UI 被系统冻住时，60 秒后按心跳纠偏并给原生报活。
  Timer.periodic(
    const Duration(seconds: 60),
    (_) => unawaited(_syncReceiveOwnership(coordinator, channel)),
  );
  await _reportAlive(channel);
}

/// 起链失败后的重试间隔。60 秒的兜底同步照跑，但**不拿它当重试节奏**：
/// 签名不可用/注册被限流时每 60 秒重来一次既费流量也刷日志。
const Duration kFnthinkServiceStartRetry = Duration(seconds: 60);

int _nextStartAttemptAt = 0;

/// 事件驱动交接：`active=true` ⇒ UI 收货循环在跑，服务停自己的循环（**不动闹钟**，
/// 那颗归 UI）；`active=false` ⇒ UI 已交班，服务按当前设置决定要不要接管。
Future<void> _applyUiReceiveActive(
  FnthinkReceiveCoordinator coordinator,
  bool active,
) async {
  if (active) {
    _nextStartAttemptAt = 0;
    if (coordinator.isRunning) coordinator.stopLoopOnly();
    return;
  }
  if (coordinator.isRunning) return;

  final now = DateTime.now().millisecondsSinceEpoch;
  if (now < _nextStartAttemptAt) return;
  final result = await coordinator.startIfEnabled();
  if (result.started) {
    _nextStartAttemptAt = 0;
  } else {
    _nextStartAttemptAt = now + kFnthinkServiceStartRetry.inMilliseconds;
    if (result.reason != 'disabled') {
      debugPrint('[fnthink] 服务引擎收货没起来：${result.reason}');
    }
  }
}

/// 兜底检查（60 秒一拍）：新鲜 ⇒ UI 在，服务只停自己的循环；过期 ⇒ UI 已被收走，
/// 服务接管收货。事件通道正常时这里通常只是在重复确认"谁持有"。
Future<void> _syncReceiveOwnership(
  FnthinkReceiveCoordinator coordinator,
  MethodChannel channel,
) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final uiAlive = prefs.getInt(kFnthinkUiAliveKey);
    final fresh = fnthinkUiAlive(uiAlive, now);
    if (fresh) {
      if (coordinator.isRunning) coordinator.stopLoopOnly();
    } else if (!coordinator.isRunning && now >= _nextStartAttemptAt) {
      await _applyUiReceiveActive(coordinator, false);
    }
    await _reportRoundStuck(coordinator, channel);
    await _reportAlive(channel);
  } catch (e) {
    // 这条链上的失败不许把 Timer 打死；下一轮继续。
    debugPrint('[fnthink] 服务引擎同步失败：$e');
  }
}

Future<void> _reportAlive(MethodChannel channel) async {
  try {
    // 给原生报活：引擎僵尸时服务侧按 180 秒超时重建。
    await channel.invokeMethod<void>('alive');
  } catch (e) {
    debugPrint('[fnthink] 服务引擎报活失败：$e');
  }
}

/// 引擎活着、**收货链卡死**时的那一发（2026-12-11「通知栏常驻更新、却收不到幻念通知」）。
///
/// 为什么单独一发：原生的健康判据只有心跳（`alive` 每 60 秒无条件报），所以"引擎活着但
/// 那一轮永久挂在 poll / 落库 / ack 上"这种形状它判不出来 —— 既不重建，
/// `FnthinkPresenceWorker` 又因 `isAlive()` 为真而整路跳过 ⇒ 闹钟那一路兜底也空转。
///
/// 判据是**精确**的：在途那一轮「多久没有任何进展」超过看门狗预算（预算由契约的长轮询
/// 超时派生）。不用"最近一次 poll 时刻过期"那种启发式 —— 卡死期间 `skipped` 的轮次照样
/// 会刷新 last-poll，服务端 429 的长退避也会被误判成僵尸。
///
/// 原生收到后把心跳作废（`isAlive()` 立刻为假 ⇒ 兜底那一路不再跳过）并立刻重建引擎。
/// 循环自己的看门狗是**第一层**：它会在预算到点时作废那一轮并重起一轮；这一发是第二层，
/// 覆盖"重起了还是挂"（socket 栈/isolate 已经坏掉）的形状。
Future<void> _reportRoundStuck(
  FnthinkReceiveCoordinator coordinator,
  MethodChannel channel,
) async {
  final budget = coordinator.roundStuckBudget;
  if (budget == null) return;
  final stuckMs = coordinator.roundStuckForMs;
  if (stuckMs < budget.inMilliseconds) return;
  debugPrint(
    '[fnthink] 服务引擎在途那一轮已 $stuckMs ms 无进展'
    '（预算 ${budget.inMilliseconds} ms）⇒ 请原生重建',
  );
  try {
    await channel.invokeMethod<void>('roundStuck', {'stuckMs': stuckMs});
  } catch (e) {
    debugPrint('[fnthink] 上报在途轮卡死失败：$e');
  }
}

/// 在同一颗常驻 isolate 里排空待发队列（发送端秒级）。
///
/// 队列的"读 + 清"仍由 [claimPendingFanoutBatch] 一次做完；这里只负责在
/// 有货时连续跑到空（或到上限），不另开一颗引擎。
Future<void> drainPendingFanout() async {
  for (var i = 0; i < 20; i++) {
    final batch = await claimPendingFanoutBatch();
    if (batch == '[]') return;
    await runFnthinkFanoutRound(batch);
  }
  debugPrint('[fnthink] 服务引擎待发队列一轮未排空（到 20 轮上限）');
}
