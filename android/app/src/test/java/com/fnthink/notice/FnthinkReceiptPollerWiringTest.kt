package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 幻念端点 202 回执轮询接线守卫。
 *
 * 病灶（2026-12-26）：短信转发拿到 202 后只回传 `queued`，没有把 `messageId` 交给
 * [FnthinkReceiptPoller]；服务端早已秒投到目标设备，本机历史却永远停在「待目标设备上线」。
 * 根因是各发送出口各写一份「202 只回传」—— `WebhookSender` 挂了轮询，短信/来电/
 * 幻念通道 webhook 目标/重试队列都漏了。
 *
 * 现在所有拿到 202 的出口统一调用 [FnthinkReceiptPoller.scheduleIfQueued]，本测试钉住：
 *  1. 判据本身只认「QUEUED + 非空 messageId + /p/:endpointId/:secret 端点形状」；
 *  2. 每个 webhook 发送出口都接上了这个共享入口，别再出现半挂。
 */
class FnthinkReceiptPollerWiringTest {

    private val repoRoot: File = run {
        val candidates = listOf(File("../.."), File("."), File(".."))
        candidates.firstOrNull {
            File(it, "android/app/src/main/kotlin/com/fnthink/notice").isDirectory
        } ?: error("无法定位仓库根目录（cwd=${File(".").absolutePath}）")
    }

    private fun source(name: String): String {
        val f = File(repoRoot, "android/app/src/main/kotlin/com/fnthink/notice/$name")
        assertTrue("源文件不存在: ${f.absolutePath}", f.isFile)
        return stripComments(f.readText())
    }

    private fun stripComments(source: String): String {
        val noBlock = Regex("""/\*[\s\S]*?\*/""").replace(source, "")
        return Regex("""//[^\n]*""").replace(noBlock, "")
    }

    private fun bodyOf(src: String, signature: String): String {
        val start = src.indexOf(signature)
        assertTrue("未找到 $signature", start >= 0)
        val brace = src.indexOf('{', start)
        var depth = 0
        for (i in brace until src.length) {
            when (src[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return src.substring(brace, i + 1)
                }
            }
        }
        error("函数体大括号不配对：$signature")
    }

    @Test
    fun `shouldSchedule 只认 202 queued 加 messageId 加端点 URL`() {
        val endpoint = "https://push.fnthink.com/api/fnthink/p/ep_demo/SECRET"
        val queued = WebhookResponseParser.ParseResult(
            WebhookResponseParser.DeliveryStatus.QUEUED,
            202,
            "",
            false,
            messageId = "m-202",
        )

        assertTrue(FnthinkReceiptPoller.shouldSchedule(endpoint, queued))
        assertFalse(
            "普通成功响应不该挂轮询",
            FnthinkReceiptPoller.shouldSchedule(
                endpoint,
                queued.copy(status = WebhookResponseParser.DeliveryStatus.SUCCESS),
            ),
        )
        assertFalse(
            "没有 messageId 就没有查询钥匙",
            FnthinkReceiptPoller.shouldSchedule(endpoint, queued.copy(messageId = null)),
        )
        assertFalse(
            "空白 messageId 同样不能查",
            FnthinkReceiptPoller.shouldSchedule(endpoint, queued.copy(messageId = "   ")),
        )
        assertFalse(
            "不是 /p/:endpointId/:secret 形状的 webhook 不该占轮询协程",
            FnthinkReceiptPoller.shouldSchedule(
                "https://qyapi.weixin.qq.com/cgi-bin/webhook/send?key=x",
                queued,
            ),
        )
    }

    @Test
    fun `所有 webhook 202 发送出口都走共享轮询入口`() {
        val poller = source("FnthinkReceiptPoller.kt")
        assertTrue("缺共享判据 shouldSchedule", poller.contains("fun shouldSchedule("))
        assertTrue("缺共享入口 scheduleIfQueued", poller.contains("fun scheduleIfQueued("))
        assertTrue(
            "scheduleIfQueued 必须校验端点 URL 形状，否则普通 webhook 会空转",
            poller.contains("buildStatusUrl(channelUrl, messageId)"),
        )

        for (file in listOf(
            "WebhookSender.kt",
            "SmsDispatcher.kt",
            "PhoneCallReceiver.kt",
            "ChannelFanout.kt",
            "RetryQueue.kt",
        )) {
            assertTrue(
                "$file 拿到 202 后没有调用 FnthinkReceiptPoller.scheduleIfQueued ⇒ 历史会永久停在 queued",
                source(file).contains("FnthinkReceiptPoller.scheduleIfQueued("),
            )
        }

        val sms = bodyOf(source("SmsDispatcher.kt"), "private fun sendWebhook(")
        assertTrue(
            "短信转发的 onResult 必须把 channelConfig.url 传给轮询入口",
            sms.contains("FnthinkReceiptPoller.scheduleIfQueued(") &&
                sms.contains("channelConfig.url"),
        )

        val call = bodyOf(source("PhoneCallReceiver.kt"), "private fun sendCallWebhook(")
        assertTrue(
            "来电转发的 onResult 必须把 channelConfig.url 传给轮询入口",
            call.contains("FnthinkReceiptPoller.scheduleIfQueued(") &&
                call.contains("channelConfig.url"),
        )

        val hook = bodyOf(source("ChannelFanout.kt"), "private fun dispatchFnthinkHook(")
        assertTrue(
            "幻念通道 webhook 目标的 onResult 必须挂轮询",
            hook.contains("FnthinkReceiptPoller.scheduleIfQueued("),
        )
    }
}
