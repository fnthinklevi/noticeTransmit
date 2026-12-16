package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.net.UnknownServiceException
import javax.net.ssl.SSLHandshakeException

/**
 * 通道健康探测 URL 校验单元测试（纯逻辑，JVM 直测）。
 *
 * probe() 的**联网**本体走真实网络，不在 JVM 单测范围；
 * 此处守住 URL scheme 前置校验，以及 R9-A-1 的失败原因分类（纯函数）。
 */
class ChannelHealthProbeTest {

    @Test
    fun isProbeableUrl_acceptsHttpAndHttps() {
        assertTrue(ChannelHealthProbe.isProbeableUrl("https://qyapi.weixin.qq.com"))
        assertTrue(ChannelHealthProbe.isProbeableUrl("http://192.168.1.10:8080/message"))
        assertTrue(ChannelHealthProbe.isProbeableUrl("https://ntfy.sh/mytopic"))
    }

    @Test
    fun isProbeableUrl_rejectsNonHttpSchemes() {
        assertFalse(ChannelHealthProbe.isProbeableUrl("ftp://example.com/file"))
        assertFalse(ChannelHealthProbe.isProbeableUrl("file:///etc/hosts"))
        assertFalse(ChannelHealthProbe.isProbeableUrl("javascript:alert(1)"))
    }

    @Test
    fun isProbeableUrl_rejectsEmptyAndMalformed() {
        assertFalse(ChannelHealthProbe.isProbeableUrl(""))
        assertFalse(ChannelHealthProbe.isProbeableUrl("   "))
        assertFalse(ChannelHealthProbe.isProbeableUrl("qyapi.weixin.qq.com"))
        assertFalse(ChannelHealthProbe.isProbeableUrl("not a url"))
    }

    // ===== R9-A-1：失败原因不再被 `catch (_: Exception)` 吞掉 =====

    @Test
    fun wireValuesAreStableLowercaseAscii() {
        // wire 值是跨到 Dart 的契约：改名/加空格/带中文都会让对面读不到。
        for (kind in ChannelHealthProbe.FailureKind.values()) {
            assertTrue(
                "wire 值必须是小写 ASCII 下划线：${kind.name}=${kind.wire}",
                Regex("^[a-z_]+$").matches(kind.wire),
            )
        }
        assertEquals("invalid_url", ChannelHealthProbe.FailureKind.INVALID_URL.wire)
        assertEquals("cleartext_blocked", ChannelHealthProbe.FailureKind.CLEARTEXT_BLOCKED.wire)
        assertEquals("timeout", ChannelHealthProbe.FailureKind.TIMEOUT.wire)
        assertEquals("dns", ChannelHealthProbe.FailureKind.DNS.wire)
        assertEquals("connect_refused", ChannelHealthProbe.FailureKind.CONNECT_REFUSED.wire)
        assertEquals("tls", ChannelHealthProbe.FailureKind.TLS.wire)
        assertEquals("other", ChannelHealthProbe.FailureKind.OTHER.wire)
    }

    @Test
    fun cleartextBlockedIsRecognizedOnBothMessageShapes() {
        // OkHttp 5.x
        assertEquals(
            ChannelHealthProbe.FailureKind.CLEARTEXT_BLOCKED,
            ChannelHealthProbe.classify(
                UnknownServiceException(
                    "CLEARTEXT communication to 192.168.1.10 not permitted by network security policy",
                ),
            ),
        )
        // 平台 HttpURLConnection 那句
        assertEquals(
            ChannelHealthProbe.FailureKind.CLEARTEXT_BLOCKED,
            ChannelHealthProbe.classify(
                UnknownServiceException("Cleartext HTTP traffic to example.com not permitted"),
            ),
        )
    }

    @Test
    fun timeoutDnsRefusedTlsAreSeparated() {
        assertEquals(
            ChannelHealthProbe.FailureKind.TIMEOUT,
            ChannelHealthProbe.classify(SocketTimeoutException("timeout")),
        )
        // OkHttp 的 callTimeout 抛的是 InterruptedIOException（不是 SocketTimeoutException）
        assertEquals(
            ChannelHealthProbe.FailureKind.TIMEOUT,
            ChannelHealthProbe.classify(InterruptedIOException("timeout")),
        )
        assertEquals(
            ChannelHealthProbe.FailureKind.DNS,
            ChannelHealthProbe.classify(UnknownHostException("no such host")),
        )
        assertEquals(
            ChannelHealthProbe.FailureKind.CONNECT_REFUSED,
            ChannelHealthProbe.classify(ConnectException("Connection refused")),
        )
        assertEquals(
            ChannelHealthProbe.FailureKind.TLS,
            ChannelHealthProbe.classify(SSLHandshakeException("handshake failed")),
        )
    }

    @Test
    fun causeChainIsWalked() {
        // OkHttp 会把底层异常包一层：只看最外层会全落进 OTHER。
        assertEquals(
            ChannelHealthProbe.FailureKind.TIMEOUT,
            ChannelHealthProbe.classify(
                IOException("wrapped", SocketTimeoutException("timeout")),
            ),
        )
        assertEquals(
            ChannelHealthProbe.FailureKind.CLEARTEXT_BLOCKED,
            ChannelHealthProbe.classify(
                IOException(
                    "wrapped",
                    UnknownServiceException("CLEARTEXT communication to h not permitted"),
                ),
            ),
        )
    }

    @Test
    fun unknownAndNullFallBackToOther() {
        assertEquals(
            ChannelHealthProbe.FailureKind.OTHER,
            ChannelHealthProbe.classify(IOException("boom")),
        )
        assertEquals(ChannelHealthProbe.FailureKind.OTHER, ChannelHealthProbe.classify(null))
    }

    @Test
    fun invalidUrlReturnsImmediatelyWithItsOwnKind() {
        // 前置校验不过 ⇒ 根本不发请求，所以这一格在 JVM 里可测（不会碰 OkHttp）。
        val result = ChannelHealthProbe.probe("ftp://example.com/file")
        assertFalse(result.reachable)
        assertEquals(0, result.httpCode)
        assertEquals(ChannelHealthProbe.FailureKind.INVALID_URL, result.failureKind)
    }

    // ===== 幻念端点：HEAD 永远不够，改打非侵入 /probe =====

    @Test
    fun fnthinkEndpointProbeTarget_rewritesEndpointUrlToProbe() {
        val target = ChannelHealthProbe.fnthinkEndpointProbeTarget(
            "https://push.fnthink.com/api/fnthink/p/ep_abc123/s3cr3t-token?x=1",
        )
        assertTrue("幻念端点 URL 必须识别成探针目标", target != null)
        assertEquals(
            "https://push.fnthink.com/api/fnthink/p/ep_abc123/probe",
            target!!.probeUrl,
        )
        assertEquals("s3cr3t-token", target.secret)
        // 自部署服务器走反代前缀也认（路径形状识别，不依赖 host 名单）
        val prefixed = ChannelHealthProbe.fnthinkEndpointProbeTarget(
            "https://example.com/notice/api/fnthink/p/ep_x/tok",
        )
        assertTrue(prefixed != null)
        assertEquals(
            "https://example.com/notice/api/fnthink/p/ep_x/probe",
            prefixed!!.probeUrl,
        )
        // 末尾带斜杠也认（用户复制粘贴常见形状）
        val trailing = ChannelHealthProbe.fnthinkEndpointProbeTarget(
            "https://push.fnthink.com/api/fnthink/p/ep_y/tok_y/",
        )
        assertTrue(trailing != null)
        assertEquals(
            "https://push.fnthink.com/api/fnthink/p/ep_y/probe",
            trailing!!.probeUrl,
        )
        // 普通 webhook 不被误识别
        assertTrue(
            ChannelHealthProbe.fnthinkEndpointProbeTarget(
                "https://qyapi.weixin.qq.com/cgi-bin/webhook/send?key=abc",
            ) == null,
        )
    }

    @Test
    fun parseEndpointReady_onlyBooleanReadyIsAVerdict() {
        assertEquals(true, ChannelHealthProbe.parseEndpointReady("""{"ready":true,"serverTime":1}"""))
        assertEquals(false, ChannelHealthProbe.parseEndpointReady("""{"ready":false,"serverTime":1}"""))
        assertEquals(null, ChannelHealthProbe.parseEndpointReady("""{"serverTime":1}"""))
        assertEquals(null, ChannelHealthProbe.parseEndpointReady("not json"))
    }

    @Test
    fun endpointProbeWithoutReadyVerdictIsNotSendEvidence() {
        // 200 但读不出 ready（反代错误页 / 旧服务端）与非 200：可达 ≠ 这一发过得了
        val noVerdict = ChannelHealthProbe.ProbeResult(
            reachable = true,
            latencyMs = 5,
            httpCode = 200,
            endpointReady = false,
        )
        assertFalse(noVerdict.countsAsSendEvidence())
        val rejected = ChannelHealthProbe.ProbeResult(
            reachable = false,
            latencyMs = 5,
            httpCode = 200,
            failureKind = ChannelHealthProbe.FailureKind.OTHER,
            endpointReady = false,
        )
        assertFalse(rejected.countsAsSendEvidence())
        val ready = ChannelHealthProbe.ProbeResult(
            reachable = true,
            latencyMs = 5,
            httpCode = 200,
            endpointReady = true,
        )
        assertTrue(ready.countsAsSendEvidence())
    }

    /**
     * B15：探测能不能当**发送侧**的救免证据 —— 只有 2xx/3xx 算。
     *
     * 反过来的那个形状（本条要防的）：401/405 也算 ⟹ 凭据填错、端点可达的通道，
     * 每一次自动探测都把"连续失败"计数清零 ⟹ 主备锁存失效、推送继续失败、徽标正常。
     */
    @Test
    fun only2xx3xxCountAsSendEvidence() {
        fun probe(code: Int, reachable: Boolean = true) =
            ChannelHealthProbe.ProbeResult(
                reachable = reachable,
                latencyMs = 0,
                httpCode = code,
            )

        // 「这一发真的过得了」
        for (code in listOf(200, 201, 204, 301, 302, 307, 399)) {
            assertTrue("HTTP $code 应当算发送侧证据", probe(code).countsAsSendEvidence())
        }
        // 「端点活着、但这一发过不去」—— 401 是凭据填错的形状，405 是 HEAD 不被收，
        // 4xx 一律不许当救免证据（拿它清计数就是 B15）。
        for (code in listOf(400, 401, 402, 403, 404, 405, 409, 429)) {
            assertFalse("HTTP $code 不该算发送侧证据", probe(code).countsAsSendEvidence())
        }
        for (code in listOf(500, 502, 503, 504, 599)) {
            assertFalse("HTTP $code 不该算发送侧证据", probe(code).countsAsSendEvidence())
        }
        // 连不上（httpCode=0）当然不算 —— 这一格与"能连上但过不去"必须一起为假。
        assertFalse(probe(0, reachable = false).countsAsSendEvidence())
        // 但要分清：`reachable` 仍然只回答"连不连得上"，401 那一条**是**可达的（徽标用这一格）。
        assertTrue(probe(401).reachable)
        assertTrue(probe(405).reachable)
    }
}
