package com.fnthink.notice.channels

import android.content.Context
import android.content.Intent
import com.fnthink.notice.DeviceSnapshot
import com.fnthink.notice.NotificationMonitorService
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * 不需要 Activity、只需 Context 的远程执行动作原语。
 *
 * 为什么单独拆出来：这两发以前挂在 [DeviceChannelHandler] / [StatsChannelHandler]，
 * 而这两个 Handler 走 [ChannelHandler] 基类、必须拿 MainActivity 才能装；
 * 服务引擎（[com.fnthink.notice.FnthinkServiceEngine]）里没有 Activity，
 * 于是后台轮次收到「推送设备状态」时 `getDeviceSnapshot` 会回
 * `MissingPluginException`，被 Dart 吞成 `device-state-push-refused`
 * （2026-12-19 两台真机复现的根因之一；另一个根因是 DeviceSnapshot 缺 `toJson`）。
 *
 * 只收 Context 的这两个方法在主引擎与服务引擎两边都注册，仍由同一个
 * ChannelDispatcher 按方法名分派，行为与拆前一致；别再给这里塞需要 Activity 的动作
 * （跳系统页、请求权限、桌面图标/小部件那类）。
 */
internal class RemoteActionChannelHandler(context: Context) : ChannelScope(context) {
    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "getDeviceSnapshot" -> {
                // T17：一次调用读全（型号/版本/网络/电量与温度/存储/内存/亮度/运行时长）。
                // StatFs、ActivityManager、Settings 都是跨进程或 syscall ⇒ 不能在平台线程读
                // （handle 跑在主线程，这是本 handler 里唯一会卡 UI 的方法）。
                ioScope.launch {
                    val raw = DeviceSnapshot.readRaw(context.applicationContext)
                    postSuccess(
                        result,
                        DeviceSnapshot.normalize(raw, System.currentTimeMillis()),
                    )
                }
            }
            "pushRecordNow" -> {
                // 历史记录"现在推送"：把记录转发给服务手动补推（忽略推送暂停开关）。
                // 后台引擎里也要能用，所以从 MainActivity 挪到这里，只依赖 Context。
                val record = call.argument<Map<String, Any?>>("record") ?: emptyMap()
                // 补推范围（T133 片4）。缺键 = null = 不限定；空列表原样传下去 = 谁都不发。
                val onlySlugs = call.argument<List<String>>("onlySlugs")
                try {
                    val intent =
                        Intent(context, NotificationMonitorService::class.java).apply {
                            action = NotificationMonitorService.ACTION_PUSH_RECORD_NOW
                            putExtra(
                                NotificationMonitorService.EXTRA_RECORD_DATA,
                                JSONObject(record).toString(),
                            )
                            onlySlugs?.let {
                                putStringArrayListExtra(
                                    NotificationMonitorService.EXTRA_REPUSH_SLUGS,
                                    ArrayList(it),
                                )
                            }
                        }
                    context.startService(intent)
                } catch (e: Exception) {
                    android.util.Log.e("RemoteActionChannelHandler", "pushRecordNow failed", e)
                }
                result.success(true)
            }
            else -> return false
        }
        return true
    }
}
