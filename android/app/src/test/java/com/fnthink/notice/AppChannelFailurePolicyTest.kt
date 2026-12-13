package com.fnthink.notice

import org.json.JSONException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.net.ConnectException
import java.net.SocketTimeoutException
import java.net.UnknownHostException

/**
 * T242 token 失败分诊的纯判据测试。
 *
 * 背景（PRD R5）：AppChannelSender.deliver 的 token 阶段此前把**任何**异常都归 BIZ_FAIL
 * （不重试、不入队列）⇒ Doze 下 gettoken 连不上时自建应用通道零自动恢复。
 * 新判据：网络类异常 ⇒ NETWORK_FAIL / 入队重放（replayStored 会重取 token）；
 * TokenFetchException（端点回了业务错误码）⇒ 凭据/配置问题，重试无意义，保持 BIZ_FAIL。
 */
class AppChannelFailurePolicyTest {

    @Test
    fun networkExceptions_areClassifiedAsNetworkFailure() {
        assertTrue(AppChannelFailurePolicy.isNetworkFailure(UnknownHostException("dns fail")))
        assertTrue(AppChannelFailurePolicy.isNetworkFailure(ConnectException("refused")))
        assertTrue(AppChannelFailurePolicy.isNetworkFailure(SocketTimeoutException("timeout")))
        assertTrue(
            AppChannelFailurePolicy.isNetworkFailure(java.net.SocketException("network unreachable")),
        )
        assertTrue(
            AppChannelFailurePolicy.isNetworkFailure(javax.net.ssl.SSLHandshakeException("tls")),
        )
        // OkHttp 其余 IO 形态（响应体读一半断流等）
        assertTrue(AppChannelFailurePolicy.isNetworkFailure(java.io.IOException("broken pipe")))
    }

    @Test
    fun tokenFetchException_isBusinessFailure_notNetwork() {
        // 端点明确回了错误码（凭据错/账号停用）⇒ 重试无意义
        assertFalse(
            AppChannelFailurePolicy.isNetworkFailure(
                AppChannelTokenManager.TokenFetchException(40001, "gettoken 失败 errcode=40001"),
            ),
        )
    }

    @Test
    fun programmingErrors_areNotNetwork() {
        // JSON 解析失败等编程类错误不该被当成网络抖动去重放
        assertFalse(AppChannelFailurePolicy.isNetworkFailure(JSONException("no json")))
        assertFalse(AppChannelFailurePolicy.isNetworkFailure(IllegalStateException("bad state")))
        assertFalse(AppChannelFailurePolicy.isNetworkFailure(NullPointerException("npe")))
    }

    // ── B23①：token 阶段的可重试分诊 ──────────────────────────────────

    @Test
    fun retryableTokenCode_entersTheQueue() {
        // 企微 errcode=-1（系统繁忙）/ 飞书 55001（内部错误）本可重试 —— 原来和「授权码填错」
        // 一样收敛成不可重试的终态，厂商一次偶发抖动就吞掉一条通知且永不自动恢复。
        assertTrue(
            AppChannelFailurePolicy.shouldRetryTokenStage(
                AppChannelTokenManager.TokenFetchException(-1, "gettoken 失败 errcode=-1", retryable = true),
            ),
        )
    }

    @Test
    fun nonRetryableTokenCode_staysTerminal() {
        // 凭据 / 权限 / 参数类重试必然再失败 ⇒ 仍然 BIZ_FAIL，不入队
        assertFalse(
            AppChannelFailurePolicy.shouldRetryTokenStage(
                AppChannelTokenManager.TokenFetchException(40001, "gettoken 失败 errcode=40001"),
            ),
        )
        // 解析器没标 retryable（默认 false）时也是终态
        assertFalse(
            AppChannelFailurePolicy.shouldRetryTokenStage(
                AppChannelTokenManager.TokenFetchException(40013, "invalid corpid", retryable = false),
            ),
        )
    }

    @Test
    fun networkFailures_stillEnterTheQueue() {
        // T242 的既有口径不能被 B23① 挤掉
        assertTrue(AppChannelFailurePolicy.shouldRetryTokenStage(UnknownHostException("dns fail")))
        assertTrue(AppChannelFailurePolicy.shouldRetryTokenStage(ConnectException("refused")))
        assertTrue(AppChannelFailurePolicy.shouldRetryTokenStage(java.io.IOException("broken pipe")))
    }

    @Test
    fun programmingErrors_stillStayTerminal() {
        assertFalse(AppChannelFailurePolicy.shouldRetryTokenStage(JSONException("no json")))
        assertFalse(AppChannelFailurePolicy.shouldRetryTokenStage(IllegalStateException("bad state")))
    }

    // ── B23① 的接线守卫 ────────────────────────────────────────────────
    //
    // 上面四条只测**函数本身**。`deliver` 的 catch 里若换回 `isNetworkFailure(e)`，
    // 函数照样存在、测试照样全绿，但「业务码可重试」这条路径在真机上就断了。
    // 所以按源码形状钉住调用点 —— 摘掉 / 换掉都得报红。

    private fun senderSource(): String {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, "app/src/main/kotlin/com/fnthink/notice/AppChannelSender.kt")
            if (candidate.exists()) return stripLineComments(candidate.readText(Charsets.UTF_8))
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 AppChannelSender.kt（cwd=${File("").absolutePath}）")
    }

    /** 逐行剥掉 `//` 注释；该行 `//` 之前引号数为奇数时视为字符串内容（如 URL），不剥。 */
    private fun stripLineComments(src: String): String =
        src.lineSequence().joinToString("\n") { line ->
            val at = line.indexOf("//")
            if (at < 0) return@joinToString line
            val before = line.substring(0, at)
            if (before.count { it == '"' } % 2 == 1) line else before
        }

    private fun countOf(src: String, needle: String): Int {
        var n = 0
        var from = 0
        while (true) {
            val at = src.indexOf(needle, from)
            if (at < 0) return n
            n++
            from = at + needle.length
        }
    }

    @Test
    fun deliverGoesThroughShouldRetryTokenStage() {
        val src = senderSource()
        assertEquals(
            "deliver 的 token 阶段必须恰好经由 AppChannelFailurePolicy.shouldRetryTokenStage 一次",
            1,
            countOf(src, "AppChannelFailurePolicy.shouldRetryTokenStage("),
        )
        assertEquals(
            "AppChannelSender 里不该再出现 isNetworkFailure 的直接调用 —— " +
                "那条路径会在「业务码可重试」上退回终态（变异自检 M6 挡的就是这里）",
            0,
            countOf(src, "AppChannelFailurePolicy.isNetworkFailure("),
        )
        assertEquals(
            "shouldRetryTokenStage 应当恰好 1 处定义 + 1 处调用",
            2,
            countOf(src, "shouldRetryTokenStage("),
        )
        assertTrue(
            "判据本身必须真的读 TokenFetchException.retryable，否则回到「只看网络类」",
            src.contains("TokenFetchException && e.retryable"),
        )
    }
}
