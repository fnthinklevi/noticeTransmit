package com.fnthink.notice

import org.junit.Assert.assertFalse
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
 * | 两类 action 少写一个 | 升级包那一支（`MY_PACKAGE_REPLACED`）不再拉起服务（`BOOT_COMPLETED` 那支还在，看不出来） |
 * | 去掉 `goAsync()` | `onReceive` 返回后进程优先级立刻回落，3 秒后的延迟任务不执行 ⇒ 重启手机后一条通知都没收到 |
 * | O 以上不用 `startForegroundService` | Android 8+ 后台启动服务直接抛 `IllegalStateException`（被 catch 吞掉 ⇒ 静默不自启） |
 * | 清单少一个 action / 少了 `RECEIVE_BOOT_COMPLETED` | 广播根本投不到，代码再对也没用 |
 *
 * 另一侧（被拉起的服务必须在 5 秒内 `startForeground`）由
 * `ForegroundNotificationContractTest` 的「onCreate 无条件进入前台」钉。
 *
 * ⚠ 系统层边界（本守卫钉不了，也不该由代码绕）：**从未启动过**的应用处于 stopped 状态，
 * `BOOT_COMPLETED` 不会投递；`LOCKED_BOOT_COMPLETED` 只发给 direct-boot aware 的应用，
 * 而本 application / receiver 都**故意**没有声明 `android:directBootAware` ⇒ 那一支不接
 * （组 7・B63；哪天要真支持，得先做出解锁前可用的读数路径）。
 */
class BootReceiverStartGuardTest {

    private val boot: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/BootReceiver.kt").readText(),
        )
    }

    private val manifest: String by lazy {
        // XML 注释先剥掉再判：B63 之后清单里只剩一条「故意不声明」的注释，不剥的话
        // 下面那条 assertFalse 会被注释里的字样误伤（哪天注释把 action 写全了就假红）。
        stripComments(File("src/main/AndroidManifest.xml").readText())
            .replace(Regex("<!--[\\s\\S]*?-->"), "")
    }

    @Test
    fun `两类广播都要拉起服务（升级那一支不许漏；解锁前那一支故意不接）`() {
        val onReceive = fn("override fun onReceive(")
        for (action in listOf(
            "Intent.ACTION_BOOT_COMPLETED",
            "Intent.ACTION_MY_PACKAGE_REPLACED",
        )) {
            assertTrue(
                "onReceive 缺少 $action —— 少写一个 action 的表现是那一支不再拉起服务，" +
                    "而 BOOT_COMPLETED 那支照常工作，日志里看不出异常",
                onReceive.contains(action),
            )
        }
        // B63 的反向半边：解锁前那一支**故意不接**（清单没给 directBootAware，广播不会来）。
        // 少了这条，将来有人"顺手补回"一个永远不投递的分支，就没有任何东西会红。
        assertFalse(
            "onReceive 又接回了 Intent.ACTION_LOCKED_BOOT_COMPLETED —— 本 receiver 没有 " +
                "android:directBootAware，该广播解锁前不会投递，接它只会得到一个永远不进的分支（组 7・B63）",
            onReceive.contains("Intent.ACTION_LOCKED_BOOT_COMPLETED"),
        )
        assertTrue(
            "拉起与重排必须在同一个分支里（两类 action 共用一段）",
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
    fun `清单必须声明两类 action 与 RECEIVE_BOOT_COMPLETED（解锁前那一类不声明）`() {
        assertTrue(
            "清单缺少 uses-permission RECEIVE_BOOT_COMPLETED —— 开机广播根本收不到",
            manifest.contains("<uses-permission android:name=\"android.permission.RECEIVE_BOOT_COMPLETED\""),
        )
        assertTrue("清单缺少 .BootReceiver", manifest.contains("android:name=\".BootReceiver\""))
        for (action in listOf(
            "android.intent.action.BOOT_COMPLETED",
            "android.intent.action.MY_PACKAGE_REPLACED",
        )) {
            assertTrue("BootReceiver 的 intent-filter 缺少 $action", manifest.contains(action))
        }
        // B63：声明了也收不到（没有 directBootAware），所以这一格钉的是「不许声明」——
        // 与实现侧那条 assertFalse 成对，否则「清单声明 + 实现不接」这种半截状态没人拦。
        assertFalse(
            "清单又声明了 android.intent.action.LOCKED_BOOT_COMPLETED —— 没有 " +
                "android:directBootAware 时它不会投递，声明它等于把一条假通路写进合并清单（组 7・B63）",
            manifest.contains("android.intent.action.LOCKED_BOOT_COMPLETED"),
        )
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
