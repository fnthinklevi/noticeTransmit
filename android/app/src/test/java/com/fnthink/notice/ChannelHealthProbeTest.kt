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
}
