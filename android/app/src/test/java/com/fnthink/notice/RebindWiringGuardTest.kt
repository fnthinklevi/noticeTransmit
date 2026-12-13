package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 监听器重绑的**接线**守卫（组 7・7.2）。
 *
 * 为什么单独一份：`RebindBackoffTest` 钉的是**纯退避表**（数字、封顶、越界），
 * 而"谁在什么时候排、什么时候停、失败会不会把服务带崩"这一层**一个用例都没有** ——
 * 2026-12-12 逐条核 7.2 时发现的缺口（本轮补）。这一层的失败形态全部是"看起来在跑"：
 *
 * | 被改掉的东西 | 现场表现 |
 * | --- | --- |
 * | `onListenerDisconnected` 不再调 `requestRebindCompat()` | 解绑后**永不重绑**，通知静默漏读直到用户手动进设置 |
 * | `requestRebindCompat` 只发一次不排续 | 只试一次；系统稍后仍不重绑就再也没有第二次 |
 * | `scheduleRebindRetry` 少了 `if (isConnected) return` | 连上之后还留着一个必然空转的 Runnable |
 * | 续排不再递归 | 退避表还在，但只走第一格就停 |
 * | `onListenerConnected` / `onDestroy` 不撤续排 | 服务销毁后主线程 Handler 还在按 5 分钟一格重试（进程没死时） |
 * | `requestRebindOnce` 去掉 try/catch | 系统 API 抛一次就把服务带崩（降级态不可预期） |
 *
 * 全部是**剥注释后的源码断言**：这一族只能靠守卫，真机上要等"系统把监听解绑"才现形。
 */
class RebindWiringGuardTest {

    private val service: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt").readText(),
        )
    }

    private val backoff: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/RebindBackoff.kt").readText(),
        )
    }

    @Test
    fun `解绑后进入持续重绑（不是只试一次）`() {
        // B67 起两个框架回调只是薄壳，动作在 handleListener* 里（心跳对账共用同一份）。
        // 断言跟着下移：保护的东西没变，只是换了个作者。
        assertTrue(
            "onListenerDisconnected 必须走 handleListenerDisconnected",
            fn("override fun onListenerDisconnected()").contains("handleListenerDisconnected("),
        )
        val disconnected = fn("private fun handleListenerDisconnected(")
        assertTrue(
            "handleListenerDisconnected 缺少 requestRebindCompat() —— 解绑后永不重绑，" +
                "通知静默漏读直到用户手动进设置",
            disconnected.contains("requestRebindCompat()"),
        )
        val compat = fn("private fun requestRebindCompat()")
        assertTrue(
            "requestRebindCompat 必须先发一次重绑（requestRebindOnce）",
            compat.contains("requestRebindOnce()"),
        )
        assertTrue(
            "requestRebindCompat 必须同时排续（scheduleRebindRetry）—— 只试一次等于没有重绑",
            compat.contains("scheduleRebindRetry(attempt = 0)"),
        )
        assertTrue(
            "requestRebind 是 N（API 24）才有的 API，老版本必须直接返回而不是抛",
            compat.contains("Build.VERSION_CODES.N"),
        )
    }

    @Test
    fun `续排：连上就停、退避只有一个作者、递归续到连上为止`() {
        val retry = fn("private fun scheduleRebindRetry(")
        assertTrue(
            "续排前必须先判 isConnected —— 否则会留下一个必然空转的 Runnable",
            retry.contains("if (isConnected) return"),
        )
        assertTrue(
            "延时要向退避表要（RebindBackoff.delayFor），接线层不许自己写数字",
            retry.contains("RebindBackoff.delayFor(attempt)"),
        )
        assertTrue(
            "排程必须走 postDelayed（Runnable 挂在主线程 Handler 上）",
            retry.contains("mainHandler.postDelayed(retry, delay)"),
        )
        assertTrue(
            "Runnable 里必须递归续排下一格 —— 少了这一句，退避表只走第一格就停",
            retry.contains("scheduleRebindRetry(attempt + 1)"),
        )
        assertTrue(
            "Runnable 里必须再判一次 isConnected（跑之前可能已经连上了）",
            retry.contains("if (!isConnected)"),
        )
        assertTrue(
            "接线层不许出现写死的毫秒数（第二个退避作者）",
            !Regex("postDelayed\\(retry, [0-9]").containsMatchIn(retry),
        )
        // 退避表在服务里只许被读一次：多一处就是两份裁决。
        val readers = Regex("RebindBackoff\\.delayFor\\(").findAll(service).count()
        assertTrue("RebindBackoff.delayFor 在服务里只许出现一次（实测 $readers 处）", readers == 1)
        assertTrue("退避表必须封顶（MAX_DELAY_MS）", backoff.contains("MAX_DELAY_MS"))
        assertTrue("退避表必须导出 delayFor(attempt)", backoff.contains("fun delayFor(attempt"))
    }

    @Test
    fun `连上与销毁都要撤掉续排（不留空转的 Runnable）`() {
        val cancel = fn("private fun cancelRebindRetry()")
        assertTrue(
            "cancelRebindRetry 必须 removeCallbacks",
            cancel.contains("mainHandler.removeCallbacks(it)"),
        )
        assertTrue(
            "cancelRebindRetry 必须把句柄清空（否则下次撤的是上一发）",
            cancel.contains("rebindRetry = null"),
        )
        assertTrue(
            "handleListenerConnected 必须撤续排",
            fn("private fun handleListenerConnected(").contains("cancelRebindRetry()"),
        )
        val destroy = fn("override fun onDestroy()")
        assertTrue(
            "onDestroy 必须撤续排 —— 服务销毁后主线程 Handler 还在按退避表重试",
            destroy.contains("cancelRebindRetry()"),
        )
        assertTrue(
            "onDestroy 必须清空主线程 Handler 的全部回调（保活排程之外的兜底）",
            destroy.contains("mainHandler.removeCallbacksAndMessages(null)"),
        )
    }

    @Test
    fun `降级态可预期：重绑与显隐对账都不许把服务带崩`() {
        val once = fn("private fun requestRebindOnce()")
        assertTrue(
            "重绑那一发必须包在 try 里 —— 系统 API 抛一次就把服务带崩，" +
                "而未授权 / 被系统回收正是它会抛的场景",
            once.contains("try {") && once.contains("catch (e: Exception)"),
        )
        for (signature in listOf(
            "private fun handleListenerDisconnected(",
            "private fun handleListenerConnected(",
        )) {
            val block = fn(signature)
            assertTrue(
                "$signature 里的显隐对账必须包在 try 里（通知权限被撤时它会抛）",
                block.contains("refreshForegroundVisibility()") && block.contains("catch"),
            )
        }
    }

    private fun fn(signature: String): String {
        val start = service.indexOf(signature)
        assertTrue("未找到函数：$signature", start >= 0)
        val bodyStart = service.indexOf('{', start)
        var depth = 0
        var i = bodyStart
        while (i < service.length) {
            when (service[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return service.substring(start, i + 1)
                }
            }
            i++
        }
        return service.substring(start)
    }
}
