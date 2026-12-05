package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * `BatteryMonitor` 轮询准入守卫（后台空闲降 CPU 第 3 项 + 监听开关那条回归）。
 *
 * 旧实现只要 `monitoringEnabled` 就无条件 `startPolling()`；`pollingRunnable` 虽然每轮
 * 先看 `hasRules()`，但**零规则也照旧 `postDelayed(60s)`**。于是三族规则全空时，服务
 * 仍每分钟醒一次、进一次引擎方法 —— 不推送、不读电池，但会阻止 CPU 深睡。
 *
 * 第二轮：`syncPolling()` 被挂到每个 update/set 入口之后，**配置重载会把停掉的轮询
 * 重新拉起来**。监听关掉时 `applyMonitoringState()` 只 stop 一次，用户之后改任意一项
 * 设置（`loadConfig()` → 各个 update/set）就复活 —— 表现是"推送开关关着，插拔充电
 * 各推一条"。所以准入从三个条件变成四个，`monitoringActive` 由服务唯一写入。
 *
 * 这类缺陷在行为测试里很难抓：没有通知、没有异常、界面完全正常；只有"队列里还有没有
 * 下一发"能说明它在空转。因此这里钉住四件事：谁决定轮询、规则变时谁重算、停掉后还会
 * 不会自己把自己排回去、以及监听关着时设备态告警出不出得去。
 */
class BatteryPollingContractTest {

    private val src: String by lazy {
        stripComments(File("src/main/kotlin/com/fnthink/notice/BatteryMonitor.kt").readText())
    }

    private val service: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt").readText(),
        )
    }

    @Test
    fun `轮询只在监听在位且总开关开且真有规则时启动`() {
        val sync = blockAfter(src, "fun syncPolling()")
        assertTrue(
            "syncPolling 必须同时看监听开关、告警族总开关与三族规则；少看一枚就是" +
                "「零规则仍空转」或「监听关了照样推」",
            Regex(
                """if \(monitoringActive && _enabled && hasRules\(\)\) """ +
                    """startPolling\(\) else stopPolling\(\)""",
            ).containsMatchIn(sync),
        )
        for (trigger in listOf(
            "fun setEnabled(",
            "fun updateRules(",
            "fun updateTemperatureRules(",
            "fun updateDeviceStateRules(",
            "fun setTemperatureEnabled(",
            "fun setDeviceStateEnabled(",
        )) {
            assertTrue(
                "$trigger 变更后必须重算轮询准入：漏一处就是规则恢复后永远不响",
                Regex(
                    Regex.escape(trigger) + """[\s\S]{0,900}?syncPolling\(\)""",
                ).containsMatchIn(src),
            )
        }
    }

    @Test
    fun `监听在位只由服务写且启停都走它`() {
        assertTrue(
            "BatteryMonitor 必须提供唯一写入点 setMonitoringActive",
            Regex("""fun setMonitoringActive\(active: Boolean\)""").containsMatchIn(src),
        )
        assertTrue(
            "服务启用监听必须 setMonitoringActive(true)",
            service.contains("batteryMonitor.setMonitoringActive(true)"),
        )
        assertTrue(
            "服务关闭监听必须 setMonitoringActive(false)",
            service.contains("batteryMonitor.setMonitoringActive(false)"),
        )
        assertFalse(
            "服务里直接 syncPolling 会绕过监听闸门 —— 配置重载一次就把轮询拉回来",
            Regex("""batteryMonitor\.syncPolling\(""").containsMatchIn(service),
        )
        assertFalse(
            "服务里直接 startPolling 会绕过零规则与监听两道闸门",
            Regex("""batteryMonitor\.startPolling\(""").containsMatchIn(service),
        )
    }

    @Test
    fun `停掉之后 runnable 不许把自己排回去`() {
        val runnable = blockAfter(src, "private val pollingRunnable")
        assertTrue(
            "runnable 开头必须看 polling：stopPolling 只 removeCallbacks 时，正在执行的那一轮" +
                "仍会把下一发排进队列，停轮询就变成「下一次才停」",
            Regex("""if \(!polling\) return""").containsMatchIn(runnable),
        )
        assertTrue(
            "重排也必须受 polling 管",
            Regex("""if \(polling\) handler\.postDelayed\(""").containsMatchIn(runnable),
        )
        assertTrue(
            "startPolling 必须幂等：重复 sync 不许叠出两条 60 秒链",
            Regex("""if \(polling\) return""").containsMatchIn(blockAfter(src, "fun startPolling()")),
        )
    }

    @Test
    fun `设备态告警的出口在监听关着时直接返回`() {
        val gate = blockAfter(service, "private fun dispatchDeviceAlert(")
        assertTrue(
            "dispatchDeviceAlert 必须以 !monitoringEnabled 早退开头：轮询回调那条上游" +
                "判不到监听开关，唯一出口就是最后一道闸",
            Regex("""\{\s*if \(!monitoringEnabled\) return""").containsMatchIn(gate),
        )
    }
}

private fun blockAfter(source: String, anchor: String): String {
    val start = source.indexOf(anchor)
    if (start < 0) return ""
    val end = source.indexOf("\n    }", start)
    return source.substring(start, if (end < 0) source.length else end)
}
