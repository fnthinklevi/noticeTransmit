package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * R374：所有「手动验证成功」入口都必须把原生 `channel_send_fails` 连续失败计数按
 * `family:id` 清掉，且不能用 URL 兜底猜通道。
 *
 * 为什么钉源码：这些入口分散在 `MainActivity` 四族测试/探测方法和配置域 handler 里，
 * 少接一族就会表现成「界面测试说通、自动转发一直被连续失败计数挡在路由外」——
 * 全仓功能测试都不走真实路由现场，没有源码守卫就会静默漏掉。
 */
class ChannelManualResetContractTest {

    private val activitySource: String by lazy {
        stripComments(appFile("src/main/kotlin/com/fnthink/notice/MainActivity.kt").readText())
    }
    private val configHandlerSource: String by lazy {
        stripComments(
            appFile("src/main/kotlin/com/fnthink/notice/channels/ConfigChannelHandler.kt").readText()
        )
    }
    private val availabilitySource: String by lazy {
        stripComments(
            appFile("src/main/kotlin/com/fnthink/notice/ChannelAvailability.kt").readText()
        )
    }

    @Test
    fun clearFailuresRemovesBothCountAndTimestampForOneFamilyId() {
        val body = bodyOf(availabilitySource, "fun clearFailures(")
        assertTrue("没取到 clearFailures 正文 ⇒ 守卫变瞎", body.isNotEmpty())
        assertTrue("必须清 fails_<family>:<id>", body.contains("remove(FAILS_KEY_PREFIX + key)"))
        assertTrue("必须清 fail_at_<family>:<id>", body.contains("remove(FAIL_AT_KEY_PREFIX + key)"))
        assertTrue("空 family/id 不许落盘（草稿没有归属）", body.contains("family.isEmpty() || id.isEmpty()"))
        assertFalse("清计数不许碰历史送达日志", body.contains("delivery_log") || body.contains("History"))
    }

    @Test
    fun webhookTestClearsByChannelIdOnlyOnSuccess() {
        val body = bodyOf(activitySource, "internal fun testWebhook(")
        assertTrue("testWebhook 必须新增 channelId 形参", body.contains("channelId: String? = null"))
        assertTrue(
            "成功分支必须按 webhook:id 清计数",
            body.contains("""ChannelAvailability.clearFailures(applicationContext, "webhook", id)"""),
        )
        val successAt = body.indexOf("if (success)")
        val clearAt = body.indexOf("""ChannelAvailability.clearFailures(applicationContext, "webhook", id)""")
        assertTrue("清计数必须在 success 判定之后", successAt >= 0 && clearAt > successAt)
        assertTrue("清之前必须校验 id 非空（未保存草稿不带 id）", body.contains("id.isNotEmpty()"))
        assertFalse(
            "不能按 URL 清（同 URL 的草稿测试会误清已存通道）",
            body.contains("resetWebhookFailuresForUrl"),
        )
    }

    @Test
    fun appProbeAndTestClearByChannelIdOnlyOnSuccess() {
        for ((fn, condition) in listOf(
            "probeAppChannelToken" to "reason.isEmpty()",
            "testAppChannel" to "outcome.first",
        )) {
            val body = bodyOf(activitySource, "internal fun $fn(")
            assertTrue("没取到 $fn 正文 ⇒ 守卫变瞎", body.isNotEmpty())
            assertTrue("$fn 必须读 channelId", body.contains("channelIdOf(configMap)"))
            assertTrue(
                "$fn 必须按 app:id 清计数",
                body.contains("""ChannelAvailability.clearFailures(applicationContext, "app", channelId)"""),
            )
            val guardAt = body.indexOf("if ($condition && channelId.isNotEmpty())")
            val clearAt = body.indexOf("""ChannelAvailability.clearFailures(applicationContext, "app", channelId)""")
            assertTrue("$fn 只在成功且 id 非空时清计数", guardAt >= 0 && clearAt > guardAt)
            assertFalse("$fn 不许按 URL 清计数", body.contains("resetWebhookFailuresForUrl"))
        }
    }

    @Test
    fun emailProbeAndTestClearByChannelIdOnlyOnSuccess() {
        for ((fn, condition) in listOf(
            "verifySmtp" to "outcome.ok",
            "testEmail" to "success",
        )) {
            val body = bodyOf(activitySource, "internal fun $fn(")
            assertTrue("没取到 $fn 正文 ⇒ 守卫变瞎", body.isNotEmpty())
            assertTrue("$fn 必须读 channelId", body.contains("channelIdOf(configMap)"))
            assertTrue(
                "$fn 必须按 email:id 清计数",
                body.contains("""ChannelAvailability.clearFailures(applicationContext, "email", channelId)"""),
            )
            val guardAt = body.indexOf("if ($condition && channelId.isNotEmpty())")
            val clearAt =
                body.indexOf("""ChannelAvailability.clearFailures(applicationContext, "email", channelId)""")
            assertTrue("$fn 只在成功且 id 非空时清计数", guardAt >= 0 && clearAt > guardAt)
            assertFalse("$fn 不许按 URL 清计数", body.contains("resetWebhookFailuresForUrl"))
        }
    }

    @Test
    fun channelIdComesOnlyFromExplicitChannelIdField() {
        val helper = bodyOf(activitySource, "private fun channelIdOf(")
        assertTrue("必须只认载荷里的 channelId 键", helper.contains("""configMap["channelId"]"""))
        assertTrue("空值/空白按未保存处理", helper.contains("trim().orEmpty()"))
    }

    @Test
    fun handlerPassesChannelIdForWebhookTestAndProbe() {
        val testBranch = branchOf(configHandlerSource, "\"testWebhook\" ->")
        assertTrue("testWebhook 分支必须取 channelId", testBranch.contains("call.argument<String>(\"channelId\")"))
        assertTrue("testWebhook 分支必须把 channelId 交给 activity", testBranch.contains("channelId = channelId"))

        val probeBranch = branchOf(configHandlerSource, "\"probeChannelHealth\" ->")
        assertTrue("probeChannelHealth 分支必须取 channelId", probeBranch.contains("call.argument<String>(\"channelId\")"))
        assertTrue(
            "probeChannelHealth 分支必须把 channelId 传下去",
            probeBranch.contains("activity.probeChannelHealth(url, result, channelId)"),
        )
    }

    @Test
    fun handlerExposesClearChannelFailuresForDartOnlyProbes() {
        val branch = branchOf(configHandlerSource, "\"clearChannelFailures\" ->")
        assertTrue("ConfigChannelHandler 必须挂 clearChannelFailures 分支", branch.isNotEmpty())
        assertTrue("必须读 family", branch.contains("call.argument<String>(\"family\")"))
        assertTrue("必须读 channelId", branch.contains("call.argument<String>(\"channelId\")"))
        assertTrue("两者都非空才清", branch.contains("family.isNotEmpty() && channelId.isNotEmpty()"))
        assertTrue(
            "必须转调 ChannelAvailability.clearFailures",
            branch.contains("ChannelAvailability.clearFailures(") &&
                branch.contains("activity.applicationContext, family, channelId"),
        )
        assertFalse("不能按 URL 清", branch.contains("resetWebhookFailuresForUrl"))
    }

    @Test
    fun mainActivityNoLongerClearsByUrl() {
        assertFalse(
            "R374 后 MainActivity 的四族测试/探测不再允许按 URL 清计数（重放链路的按 URL 清在 RetryQueue）",
            activitySource.contains("resetWebhookFailuresForUrl"),
        )
    }

    private fun branchOf(source: String, marker: String): String {
        val start = source.indexOf(marker)
        if (start < 0) return ""
        val end = source.indexOf("->", start + marker.length).let { if (it < 0) source.length else it }
        // 取到下一个同级 when 分支标记之前；用简单的下一个 "\n            \"" 或 else 分支作为边界。
        val next = Regex("""\n\s*"[A-Za-z0-9_]+"\s*->|\n\s*else\s*->""")
            .find(source, start + marker.length)
        val stop = next?.range?.first ?: source.length
        return source.substring(start, stop.coerceAtLeast(end))
    }

    private fun appFile(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    private fun bodyOf(source: String, signaturePrefix: String): String {
        val start = source.indexOf(signaturePrefix)
        if (start < 0) return ""
        var depth = 0
        var seenBrace = false
        for (i in start until source.length) {
            when (source[i]) {
                '{' -> {
                    depth++
                    seenBrace = true
                }
                '}' -> {
                    depth--
                    if (seenBrace && depth == 0) return source.substring(start, i + 1)
                }
            }
        }
        return source.substring(start)
    }

    private fun stripComments(source: String): String {
        val noBlock = Regex("""/\*[\s\S]*?\*/""").replace(source, "")
        return Regex("""//[^\n]*""").replace(noBlock, "")
    }
}
