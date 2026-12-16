package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 重放成功必须回写发送侧失败计数（半开/恢复链路的另一半）。
 *
 * 症状：通道连续失败 3 次被主备路由跳过；单条重试队列后来真的重放成功，
 * 但成功分支只移队列、回传记录，没清 `channel_send_fails` ⇒ 计数仍 ≥3，
 * 下一轮路由继续跳过它（重放白做，表现是"修好了却永远只推企微"）。
 *
 * 这一组钉住两个重放口（webhook / 自建应用）以及按 URL 清理时覆盖两族配置。
 */
class ReplaySuccessClearsFailuresContractTest {

    private fun kotlin(name: String): String {
        val rel = "app/src/main/kotlin/com/fnthink/notice/$name"
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return stripComments(candidate.readText(Charsets.UTF_8))
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    private fun functionBody(source: String, signaturePrefix: String): String {
        val start = source.indexOf(signaturePrefix)
        if (start < 0) return ""
        val bodyStart = source.indexOf("{", start)
        var depth = 0
        for (i in bodyStart until source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return source.substring(bodyStart, i + 1)
                }
            }
        }
        return source.substring(bodyStart)
    }

    private fun stripComments(source: String): String {
        val noBlock = Regex("""/\*[\s\S]*?\*/""").replace(source, "")
        return Regex("""//[^\n]*""").replace(noBlock, "")
    }

    @Test
    fun webhookReplaySuccessClearsFailureCount() {
        val body = functionBody(
            kotlin("RetryQueue.kt"),
            "private fun sendOne(context: Context, item: RetryItem) {",
        )
        assertTrue("没取到 sendOne 正文 ⇒ 守卫自身变瞎", body.isNotEmpty())
        val successAt = body.indexOf("DeliveryStatus.SUCCESS")
        val clearAt = body.indexOf("ChannelAvailability.resetWebhookFailuresForUrl(context, item.url)")
        assertTrue("webhook 重放成功分支没清失败计数", successAt >= 0 && clearAt > successAt)
    }

    @Test
    fun appReplaySuccessClearsFailureCount() {
        val body = functionBody(
            kotlin("AppChannelSender.kt"),
            "private fun replayStoredInternal(item: RetryItem) {",
        )
        assertTrue("没取到 replayStoredInternal 正文", body.isNotEmpty())
        val successAt = body.indexOf("if (result.status == WebhookResponseParser.DeliveryStatus.SUCCESS)")
        val clearAt = body.indexOf("""ChannelAvailability.clearFailures(context, "app", cfg.id)""")
        assertTrue("自建应用重放成功分支没清失败计数", successAt >= 0 && clearAt > successAt)
    }

    @Test
    fun urlResetCoversWebhookAndFnthinkFamilies() {
        val body = functionBody(
            kotlin("ChannelAvailability.kt"),
            "fun resetWebhookFailuresForUrl(",
        )
        assertTrue("按 URL 清理没扫 webhook 配置", body.contains("getWebhookChannelConfigs()"))
        assertTrue("按 URL 清理没扫幻念 webhook 配置", body.contains("getFnthinkChannelConfigs()"))
        assertTrue(body.contains("""clearFailures(context, "webhook", it.id)"""))
        assertTrue(body.contains("""clearFailures(context, "fnthink", it.id)"""))
    }
}
