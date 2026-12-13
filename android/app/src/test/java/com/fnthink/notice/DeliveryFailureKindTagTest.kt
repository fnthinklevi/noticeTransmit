package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B13：送达侧失败原因粒度（维护者 2026-12-13 拍板**方案 A —— 不新开存储**）。
 *
 * 病灶：送达侧 `NETWORK_FAIL` 把五种**用户该做的事完全不同**的情况糊成一格 ——
 * DNS 挂了（查域名）、超时（等）、连接被拒（对端没起）、TLS 失败（查证书）、
 * 明文 HTTP 被拒（改 https）。探测侧 R9-A-1 早就细分成七类了，送达侧反而比探测侧粗。
 *
 * 修法：原生在 `NETWORK_FAIL` 的 message 头部打一个**已测过的** cause 链分类标记
 * （复用 `ChannelHealthProbe.classify`，不靠 ROM 异常文本），形如
 * `Network error [dns]: <异常原文>[idle]`；Dart 侧 `deliveryFailureKindOf` 优先认它，
 * 存量行（没有标记）回退现有文本猜法。**送达日志表一个字节都不动。**
 *
 * ⚠ 与 Dart 侧的耦合点只有一个：`ChannelHealthProbe.FailureKind.wire` 的取值集合。
 * Dart 侧 `channel_failure_summary.dart` 的 `_nativeKindPattern` 只认这里列出的五个，
 * 认不出一律回 `null`（退回文本猜法，不猜）。**改 wire 值必须两端同时改**，
 * `deliveryKindWireValuesMatchDartSide` 就是钉这一点的。
 */
class DeliveryFailureKindTagTest {

    private fun src(rel: String): String =
        stripComments(File(SRC + rel).readText(Charsets.UTF_8))

    private val network = src("NetworkClient.kt")

    private fun stripComments(s: String): String =
        s.replace(Regex("(?s)/\\*.*?\\*/"), "")
            .lines()
            .filterNot { it.trimStart().startsWith("//") }
            .joinToString("\n")

    // ── ① 送达侧真的用了探测侧那套分类 ────────────────────────────────────

    @Test
    fun pushChainTagsNetworkFailuresWithTheProbedKind() {
        val catchBlock = network.substringAfter("} catch (e: Exception) {")
            .substringBefore("\n        }")
        assertTrue(
            "送达侧的 catch 必须调 ChannelHealthProbe.classify（复用探测侧那套已测过的 cause 链分类）",
            catchBlock.contains("ChannelHealthProbe.classify(e)"),
        )
        assertTrue(
            "标记必须取 wire 值（与 Dart 侧认的字符串同源）",
            catchBlock.contains("\" [\${kind.wire}]\""),
        )
        assertTrue(
            "标记必须落在 message 头部、紧跟 Network error（异常原文里的方括号才不会被误认）",
            catchBlock.contains("\"Network error\$kindTag: \${e.message}"),
        )
    }

    @Test
    fun otherKindIsNotTagged() {
        val catchBlock = network.substringAfter("} catch (e: Exception) {")
            .substringBefore("\n        }")
        assertTrue(
            "OTHER 没有信息量，不打标记（落到 Dart 的 network 兜底）",
            catchBlock.contains("if (kind == ChannelHealthProbe.FailureKind.OTHER) \"\""),
        )
    }

    @Test
    fun failureStatusIsStillNetworkFail() {
        val catchBlock = network.substringAfter("} catch (e: Exception) {")
            .substringBefore("\n        }")
        assertTrue(
            "状态词不能变 —— B13 只加粒度，不动 DeliveryStatus 的语义与入队白名单",
            catchBlock.contains("WebhookResponseParser.DeliveryStatus.NETWORK_FAIL"),
        )
    }

    // ── ② 跨端耦合：wire 取值集合 ─────────────────────────────────────────

    @Test
    fun deliveryKindWireValuesMatchDartSide() {
        // Dart 侧 `_nativeNetworkKind` 只认这五个；INVALID_URL 是探测前置校验才有的，
        // 送达侧（classify 的输出）永远走不到；OTHER 不打标记。
        val tagged = ChannelHealthProbe.FailureKind.values()
            .filter { it != ChannelHealthProbe.FailureKind.OTHER }
            .filter { it != ChannelHealthProbe.FailureKind.INVALID_URL }
            .map { it.wire }
            .sorted()
        assertEquals(
            "wire 集合漂移 ⇒ Dart 侧会认不出标记、静默退回文本猜法",
            listOf("cleartext_blocked", "connect_refused", "dns", "timeout", "tls"),
            tagged,
        )
        assertFalse(
            "OTHER 的 wire 值不能被当成标记发出去",
            ChannelHealthProbe.FailureKind.OTHER.wire in tagged,
        )
    }

    @Test
    fun classifyIsStillTheSingleAuthorOfTheTaxonomy() {
        // 送达侧不许自己再判一遍异常类型 —— 第二个作者就是第二套口径。
        val catchBlock = network.substringAfter("} catch (e: Exception) {")
            .substringBefore("\n        }")
        for (type in listOf("UnknownHostException", "SocketTimeoutException", "ConnectException", "SSLException")) {
            assertFalse(
                "送达侧不许自己认 $type（分类的唯一作者是 ChannelHealthProbe.classify）",
                catchBlock.contains(type),
            )
        }
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
