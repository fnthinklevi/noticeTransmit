package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 绑定态对账的**接线**守卫（B67）。
 *
 * 为什么单独一份：`ListenerBindingReconcilerTest` 钉的是纯判据（两枚读数 + 标志 +
 * 连续计数 → 结论），而"谁在什么时候对账、判出结论之后走的是不是同一份动作"这一层
 * 一个用例都没有 —— 这一层的失败形态全部是"看起来在跑"：
 *
 * | 被改掉的东西 | 现场表现 |
 * | --- | --- |
 * | 框架回调不再委托给 `handleListener*` | 两条路径各写一套，对账判 RECOVER 时漏跑两个补扫 |
 * | 对账自己写一套恢复动作 | 同上：界面说恢复了、漏的通知没补 |
 * | 对账只读 `Settings.Secure` 不读 `activeNotifications` | 授权在、绑定死了时永远判成活着 |
 * | 对账不包 try | 绑定真的死了时 `activeNotifications` 抛一次就把服务带崩 |
 * | 心跳不再调对账 | 只剩"回到前台"一条路，App 一直挂后台时撤销永不发现 |
 * | 对账开始判 `monitoringEnabled` | 监听关着时绑定断了没人管，用户再打开时已经死了很久 |
 * | `onResume` 不再守 `instance != null` | 打开 App 就把用户停掉的服务拉起来 |
 *
 * 全部是**剥注释后的源码断言**：这一族只能靠守卫，真机上要等"系统把监听解绑"才现形
 * —— 而 Flyme 上它**不触发回调**，真机连现形的机会都没有。
 */
class ListenerBindingWiringGuardTest {

    private val service: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt").readText(),
        )
    }

    private val activity: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/MainActivity.kt").readText(),
        )
    }

    @Test
    fun `两个框架回调必须委托给共用处理函数（不许各写一套动作）`() {
        val connected = fn(service, "override fun onListenerConnected()")
        val disconnected = fn(service, "override fun onListenerDisconnected()")
        assertTrue(
            "onListenerConnected 必须走 handleListenerConnected —— 否则对账判出 RECOVER 时" +
                "走的是另一套动作，两个补扫会漏",
            connected.contains("handleListenerConnected("),
        )
        assertTrue(
            "onListenerDisconnected 必须走 handleListenerDisconnected —— 否则对账判出 LOSE 时" +
                "走的是另一套动作，重绑与警告文案会漏",
            disconnected.contains("handleListenerDisconnected("),
        )
    }

    @Test
    fun `恢复动作一份都不能少（置位 + 撤退避 + 刷新常驻通知 + 两个补扫）`() {
        val body = fn(service, "private fun handleListenerConnected(")
        for (needle in listOf(
            "isConnected = true",
            "listenerConnected = true",
            "touchAlive()",
            "writeLiveness(running = true",
            "refreshWidgetsQuietly()",
            "cancelRebindRetry()",
            "refreshForegroundVisibility()",
            "recoverMissedNotifications()",
            "recoverPendingColdStartScan()",
        )) {
            assertTrue("handleListenerConnected 缺少 $needle", body.contains(needle))
        }
        assertTrue(
            "恢复时的显隐对账必须包在 try 里（通知权限被撤时它会抛）",
            body.contains("catch"),
        )
    }

    @Test
    fun `失联动作一份都不能少（记下界 + 切警告 + 发起重绑）`() {
        val body = fn(service, "private fun handleListenerDisconnected(")
        for (needle in listOf(
            "isConnected = false",
            "listenerConnected = false",
            "disconnectedAt = System.currentTimeMillis()",
            "refreshForegroundVisibility()",
            "requestRebindCompat()",
        )) {
            assertTrue("handleListenerDisconnected 缺少 $needle", body.contains(needle))
        }
        assertTrue(
            "失联时的显隐对账必须包在 try 里（通知权限被撤时它会抛）",
            body.contains("catch"),
        )
    }

    @Test
    fun `对账必须读两枚判据，且结论交给共用处理函数（不许自己另写一套）`() {
        val body = fn(service, "private fun reconcileListenerBinding(")
        assertTrue(
            "对账必须现读授权（isListenerGrantedNow）—— 只读绑定会在授权被撤时漏判",
            body.contains("isListenerGrantedNow()"),
        )
        assertTrue(
            "对账必须现读绑定（activeNotifications）—— 只读授权会在「授权在、绑定死了」时漏判",
            body.contains("activeNotifications"),
        )
        assertTrue(
            "读绑定那一发必须自己包 try —— 绑定真的死了时它会抛，抛了要算「没绑定」而不是把服务带崩",
            Regex("""bound\s*=\s*try\s*\{""").containsMatchIn(body),
        )
        assertTrue(
            "RECOVER 必须交给 handleListenerConnected",
            body.contains("handleListenerConnected("),
        )
        assertTrue(
            "LOSE 必须交给 handleListenerDisconnected",
            body.contains("handleListenerDisconnected("),
        )
        // 对账里不许出现第二套动作的作者：这些只许出现在两个 handle* 里
        assertTrue(
            "对账不许自己发起重绑 —— 重绑退避只有一个作者（handleListenerDisconnected）",
            !body.contains("requestRebindCompat()"),
        )
        assertTrue(
            "对账不许自己跑补扫 —— 补扫入口只有一个作者（handleListenerConnected）",
            !body.contains("recoverMissedNotifications()") &&
                !body.contains("recoverPendingColdStartScan()"),
        )
        assertTrue(
            "对账整体必须包在 try 里 —— 这一发只是补回调的账，抛了不能把服务带崩",
            body.contains("catch (e: Exception)"),
        )
    }

    @Test
    fun `授权判据必须现读 Settings_Secure（不许读缓存）`() {
        val body = fn(service, "private fun isListenerGrantedNow()")
        assertTrue(
            "必须现读 Settings.Secure 的 enabled_notification_listeners",
            body.contains("Settings.Secure.getString") &&
                body.contains("enabled_notification_listeners"),
        )
        assertTrue(
            "口径与 PermissionOps 保持一致（contains(packageName)），不另立第二套判据",
            body.contains("contains(packageName)"),
        )
    }

    @Test
    fun `对账不许判监听总开关（与 scheduleRebindRetry 同规）`() {
        val body = fn(service, "private fun reconcileListenerBinding(")
        assertTrue(
            "对账不许读 monitoringEnabled —— 总开关管的是「要不要转发」，绑定本身断了" +
                "即使没在转发也要保持能收",
            !body.contains("monitoringEnabled"),
        )
    }

    @Test
    fun `两个时点都要接上：60 秒心跳 + 回到前台`() {
        val heartbeat = fn(service, "private val heartbeatRunnable = object : Runnable")
        assertTrue(
            "心跳那一拍必须顺手对账 —— App 一直挂后台时，这是发现撤销的唯一常驻时机",
            heartbeat.contains("reconcileListenerBinding("),
        )
        val startCommand = fn(service, "override fun onStartCommand(")
        assertTrue(
            "onStartCommand 必须处理 ACTION_RECONCILE_LISTENER（回到前台那一发）",
            startCommand.contains("ACTION_RECONCILE_LISTENER") &&
                startCommand.contains("reconcileListenerBinding("),
        )
        assertTrue(
            "ACTION_RECONCILE_LISTENER 必须导出在 companion 里（MainActivity 要发它）",
            service.contains("const val ACTION_RECONCILE_LISTENER"),
        )
    }

    @Test
    fun `回到前台那一发必须守服务实例（不许把用户停掉的服务拉起来）`() {
        val resume = fn(activity, "override fun onResume()")
        assertTrue(
            "onResume 必须发 ACTION_RECONCILE_LISTENER",
            resume.contains("ACTION_RECONCILE_LISTENER"),
        )
        assertTrue(
            "发之前必须判 NotificationMonitorService.instance != null —— 否则「打开 App」" +
                "会把用户主动停掉的服务拉起来",
            resume.contains("NotificationMonitorService.instance != null"),
        )
        assertTrue(
            "startService 必须包在 try 里（后台启动受限那一档会抛）",
            resume.contains("catch (e: Exception)"),
        )
    }

    private fun fn(source: String, signature: String): String {
        val start = source.indexOf(signature)
        assertTrue("未找到：$signature", start >= 0)
        val bodyStart = source.indexOf('{', start)
        var depth = 0
        var i = bodyStart
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return source.substring(start, i + 1)
                }
            }
            i++
        }
        return source.substring(start)
    }
}
