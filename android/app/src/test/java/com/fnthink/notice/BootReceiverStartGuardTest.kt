package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 开机广播**拉起服务**那一半的守卫（组 7・7.3 判据①）。
 *
 * 为什么单独一份：`FnthinkPresenceSourceGuardTest` 钉的是开机后**幻念闹钟要不要补**
 * （`reArmPresence` 那三档），而"广播到了之后服务到底起不起来"这一半一个用例都没有 ——
 * 2026-12-12 逐条核 7.3 时发现的缺口（本轮补）。这一半的失败形态同样是"看起来在跑"：
 *
 * | 被改掉的东西 | 现场表现 |
 * | --- | --- |
 * | 三个 action 少写一个 | 升级包 / 解锁前那一支不再拉起服务（`BOOT_COMPLETED` 那支还在，看不出来） |
 * | 去掉 `goAsync()` | `onReceive` 返回后进程优先级立刻回落，3 秒后的延迟任务不执行 ⇒ 重启手机后一条通知都没收到 |
 * | O 以上不用 `startForegroundService` | Android 8+ 后台启动服务直接抛 `IllegalStateException`（被 catch 吞掉 ⇒ 静默不自启） |
 * | 清单少一个 action / 少了 `RECEIVE_BOOT_COMPLETED` | 广播根本投不到，代码再对也没用 |
 *
 * 另一侧（被拉起的服务必须在 5 秒内 `startForeground`）由
 * `ForegroundNotificationContractTest` 的「onCreate 无条件进入前台」钉。
 *
 * ⚠ 系统层边界（本守卫钉不了，也不该由代码绕）：**从未启动过**的应用处于 stopped 状态，
 * `BOOT_COMPLETED` / `LOCKED_BOOT_COMPLETED` 都不会投递；`LOCKED_BOOT_COMPLETED` 只发给
 * direct-boot aware 的应用，而本应用没有声明 `android:directBootAware`（见组 7・B63）。
 */
class BootReceiverStartGuardTest {

    private val boot: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/BootReceiver.kt").readText(),
        )
    }

    private val manifest: String by lazy {
        stripComments(File("src/main/AndroidManifest.xml").readText())
    }

    @Test
    fun `三类广播都要拉起服务（升级与解锁前那两支不许漏）`() {
        val onReceive = fn("override fun onReceive(")
        for (action in listOf(
            "Intent.ACTION_BOOT_COMPLETED",
            "Intent.ACTION_MY_PACKAGE_REPLACED",
            "Intent.ACTION_LOCKED_BOOT_COMPLETED",
        )) {
            assertTrue(
                "onReceive 缺少 $action —— 少写一个 action 的表现是那一支不再拉起服务，" +
                    "而 BOOT_COMPLETED 那支照常工作，日志里看不出异常",
                onReceive.contains(action),
            )
        }
        assertTrue(
            "拉起与重排必须在同一个分支里（三个 action 共用一段）",
            onReceive.contains("reArmPresence(context, action)"),
        )
    }

    @Test
    fun `拉起必须挂住 goAsync、延迟 3 秒，且 O 以上用 startForegroundService`() {
        val onReceive = fn("override fun onReceive(")
        assertTrue(
            "缺少 goAsync() —— onReceive 返回后进程优先级立刻回落，3 秒后的延迟任务可能根本不执行",
            onReceive.contains("goAsync()"),
        )
        assertTrue(
            "goAsync 拿到的 PendingResult 必须 finish()，否则系统一直等这个广播（ANR 风险）",
            onReceive.contains("pendingResult.finish()"),
        )
        assertTrue(
            "拉起必须延迟执行（postDelayed）—— 开机瞬间系统还在起别的进程",
            onReceive.contains("postDelayed("),
        )
        assertTrue(
            "O 以上必须用 startForegroundService —— 后台 startService 在 Android 8+ 直接抛",
            onReceive.contains("Build.VERSION_CODES.O") &&
                onReceive.contains("context.startForegroundService(serviceIntent)"),
        )
        assertTrue(
            "O 以下要保留 startService 那一支（老版本没有前台启动的概念）",
            onReceive.contains("context.startService(serviceIntent)"),
        )
        assertTrue(
            "拉起失败只许记日志，不许把广播接收器带崩",
            onReceive.contains("catch (e: Exception)") &&
                onReceive.contains("Failed to start service on boot"),
        )
    }

    @Test
    fun `清单必须声明三个 action 与 RECEIVE_BOOT_COMPLETED`() {
        assertTrue(
            "清单缺少 uses-permission RECEIVE_BOOT_COMPLETED —— 开机广播根本收不到",
            manifest.contains("<uses-permission android:name=\"android.permission.RECEIVE_BOOT_COMPLETED\""),
        )
        assertTrue("清单缺少 .BootReceiver", manifest.contains("android:name=\".BootReceiver\""))
        for (action in listOf(
            "android.intent.action.BOOT_COMPLETED",
            "android.intent.action.MY_PACKAGE_REPLACED",
            "android.intent.action.LOCKED_BOOT_COMPLETED",
        )) {
            assertTrue("BootReceiver 的 intent-filter 缺少 $action", manifest.contains(action))
        }
    }

    private fun fn(signature: String): String {
        val start = boot.indexOf(signature)
        assertTrue("未找到函数：$signature", start >= 0)
        val bodyStart = boot.indexOf('{', start)
        var depth = 0
        var i = bodyStart
        while (i < boot.length) {
            when (boot[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return boot.substring(start, i + 1)
                }
            }
            i++
        }
        return boot.substring(start)
    }
}
