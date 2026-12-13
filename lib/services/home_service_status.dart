/// 首页那一格的状态判定（纯函数）。
///
/// 为什么要有它：这一格原本只有"监听在跑 / 没在跑"两态，而**推送可以被用户在
/// 通知栏或桌面小部件上单独暂停**（原生 `push_toggle_state/push_active`，监听继续、
/// 只不发 webhook）。那种时刻屏幕上说的是"正在运行、点击可停止"——监听确实开着，
/// 但那一下点的是"恢复推送"，不是"停止监听"，两件事都被这一句糊掉了。
///
/// **B64 起多一态**：通知读取权限被撤之后，原生 `isMonitoringEnabled()` 读的
/// `PREF_MONITORING_ENABLED` **仍是 true**（用户没动过监听开关），所以那一格照旧画
/// 绿圈说"正在运行" —— 而监听器其实已被系统解绑，`onNotificationPosted` 不再回调。
/// 真机坐实（Flyme 12.7 / MEIZU 21，adb 与 ROM 设置页两条撤销路径都验过）。所以
/// 判定必须把权限放在**第一顺位**：权限没了，其余三态说的都是假话。
///
/// ⚠ 颜色、图标、文案都留在页面上（那是 UI 的决定），这里只回答"此刻是哪一态"。
/// ⚠ `pushActive == null` 是"没读到"，不是"暂停了"：把"我们没问"说成"用户暂停了"
///   与把它说成"没暂停"是同一类假话（T52 那本账分开的就是这两档）。
enum HomeServiceTone {
  /// 监听没在跑（红色，点它 = 启动监听）。
  stopped,

  /// 监听在跑、推送被暂停（橙色，点它 = 恢复推送，**不停监听**）。
  paused,

  /// 监听在跑、推送也开着（绿色，点它 = 停止监听）。
  listening,

  /// 通知读取权限已被撤回（B64）：监听器被系统解绑，通知不再被读。
  /// 点它走"启动"那条路 —— `_startForegroundService` 本来就**先**查权限并弹引导框。
  listenerRevoked,
}

/// [listening] 来自原生 `isMonitoringEnabled()`；[pushActive] 来自 `PushToggleManager.isPushActive()`，
/// 读不到时传 null；[listenerGranted] 来自 `PermissionService.notificationListenerGranted`。
///
/// ⚠ [listenerGranted] 是**必填**而不是带默认值：给默认值就等于允许某个调用点悄悄
/// 退回"不看权限"的旧行为，而那一格会继续画绿圈说"正在运行"。
HomeServiceTone homeServiceTone({
  required bool listening,
  bool? pushActive,
  required bool listenerGranted,
}) {
  // 权限第一顺位：没有读取权限，监听器就不可能连着，"在跑 / 暂停 / 停止"三句都无从谈起。
  if (!listenerGranted) return HomeServiceTone.listenerRevoked;
  if (!listening) return HomeServiceTone.stopped;
  if (pushActive == false) return HomeServiceTone.paused;
  return HomeServiceTone.listening;
}
