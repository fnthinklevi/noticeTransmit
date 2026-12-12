package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * webhook 族扇出的接线守卫（R12 / R13）。
 *
 * 两条都是**静默型**缺陷：不出错、不崩，只是某一档配置下主备路由永远不动作，或者
 * 一条通道的意外异常把其余通道连坐掉。`WebhookSender` 依赖 `Context`，JVM 上跑不出
 * 行为用例，所以按仓库既有做法钉接线（`QueuedTerminalContractTest` /
 * `MergePushLockContractTest` 同一形态），并带**反证自检**防止守卫假绿。
 *
 * - **R12**：可用性记账原先只写在多通道那条回调里，单通道（最常见配置）走"直透"快路径
 *   ⇒ 发送侧连续失败计数恒为 0 ⇒ 主备路由的「主通道不可用 → 切备用」永不触发；
 * - **R13**：两条路径都没有异常边界 ⇒ 一条通道在造计划 / 造载荷阶段抛异常时，后面的
 *   通道一条都不发、异常冒泡让另外三族这一轮全跳过、且这条通道不回传任何终态。
 */
class WebhookFanoutIsolationContractTest {

    private val src: String by lazy {
        stripComments(File(SRC + "WebhookSender.kt").readText(Charsets.UTF_8))
    }

    @Test
    fun everyChannelGoesThroughTheSingleSafeEntry() {
        assertTrue(
            "sendWebhooksOnly 必须把每一条通道都交给 sendToSingleUrlSafely（记账 + 异常边界只有这一处）",
            funnelIsSafe(bodyOf(src, "fun sendWebhooksOnly(")),
        )
        assertEquals(
            "sendToSingleUrl 的调用点必须只有一处（就在 sendToSingleUrlSafely 里）",
            1,
            Regex("sendToSingleUrl\\(cfg").findAll(src).count(),
        )
    }

    @Test
    fun theSafeEntryBooksTheResultAndReportsATerminalStateOnException() {
        assertTrue(
            "sendToSingleUrlSafely 必须：正常路径记账（R12）、异常路径记账 + 回传终态 + 让汇总收尾（R13）",
            entryIsSafe(bodyOf(src, "private fun sendToSingleUrlSafely(")),
        )
    }

    @Test
    fun theJudgesRecogniseTheRegression() {
        // 反证：把修复退回，判据必须点得着 —— 否则上面两条是假绿。
        assertFalse(
            "判据认不出「sendWebhooksOnly 直接调 sendToSingleUrl」",
            funnelIsSafe("fun sendWebhooksOnly() { sendToSingleUrl(cfg, info, force) }"),
        )
        assertFalse(
            "判据认不出「单通道入口没有异常边界」",
            entryIsSafe(
                "private fun sendToSingleUrlSafely() { sendToSingleUrl(cfg, info, force) { } }"
            ),
        )
        assertFalse(
            "判据认不出「异常分支不回传终态」",
            entryIsSafe(
                "private fun sendToSingleUrlSafely() { try { sendToSingleUrl(cfg, info, force) { " +
                    "ChannelAvailability.noteResult(context, \"webhook\", cfg.id, status = result.status,) " +
                    "} } catch (e: Exception) { Log.e(TAG, \"boom\") } }"
            ),
        )
    }

    /** 扇出口的判据：每条通道都走安全入口，且不再自己直调。 */
    private fun funnelIsSafe(body: String): Boolean =
        body.contains("sendToSingleUrlSafely(") && !body.contains("sendToSingleUrl(")

    /** 安全入口的判据：正常路径记账；异常路径三件齐全。 */
    private fun entryIsSafe(body: String): Boolean {
        val catchAt = body.indexOf("catch (e: Exception)")
        if (!body.contains("try {") || catchAt < 0) return false
        if (!body.contains("status = result.status,")) return false
        val tail = body.substring(catchAt)
        return listOf(
            "ChannelAvailability.noteResult(",
            "notifyDeliveryResult(",
            "onResultDone?.invoke(",
        ).all { tail.contains(it) }
    }

    /** 取一个函数体：从签名到花括号配对结束（与仓库里各 Kotlin 源码守卫同一口径）。 */
    private fun bodyOf(source: String, signature: String): String {
        val start = source.indexOf(signature)
        assertTrue("源码里找不到 $signature —— 它被改名或删掉了？", start >= 0)
        val bodyStart = source.indexOf('{', start)
        var depth = 0
        var i = bodyStart
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> depth--
            }
            if (depth == 0) return source.substring(bodyStart, i + 1)
            i++
        }
        throw AssertionError("$signature 的正文花括号不配对")
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
