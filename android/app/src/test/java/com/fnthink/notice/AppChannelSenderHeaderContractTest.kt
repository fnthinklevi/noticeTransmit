package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * R369：飞书自建应用转发失败（99991661 Missing access token）的源码守卫。
 *
 * 测试路径自己把 headers 加到了请求上，真实转发 `sendToSingle` 却漏传 `extraHeaders`，
 * 于是 token 已拿到、请求却没带 Authorization 头。用源码守卫钉死两个发送入口都要传。
 */
class AppChannelSenderHeaderContractTest {

    private val repoRoot: File = run {
        val candidates = listOf(File("../.."), File("."), File(".."))
        candidates.firstOrNull {
            File(it, "android/app/src/main/kotlin/com/fnthink/notice").isDirectory
        } ?: error("无法定位仓库根目录（cwd=${File(".").absolutePath}）")
    }

    @Test
    fun `真实转发与重放都必须把鉴权头传给网络层`() {
        val src = File(
            repoRoot,
            "android/app/src/main/kotlin/com/fnthink/notice/AppChannelSender.kt",
        ).readText()
        val singleStart = src.indexOf("private fun sendToSingle(")
        val singleEnd = src.indexOf("private fun replayStoredInternal(")
        assertTrue("找不到 sendToSingle", singleStart >= 0 && singleEnd > singleStart)
        val single = src.substring(singleStart, singleEnd)
        assertTrue(
            "sendToSingle 的 NetworkClient.sendWithRetry 漏传 extraHeaders ⇒ 飞书 Bearer token 丢失",
            single.contains("extraHeaders = headers"),
        )
        val replay = src.substring(singleEnd)
        assertTrue(
            "replayStoredInternal 也必须继续传 extraHeaders",
            replay.contains("extraHeaders = headers"),
        )
    }
}
