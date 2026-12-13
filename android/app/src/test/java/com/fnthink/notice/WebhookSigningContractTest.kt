package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B12：通用 webhook 签名的两个缺口（维护者 2026-12-13 拍板）。
 *
 * ① **不防重放**：`X-Signature` 只签 body，`X-Timestamp` **不在签名里** ⇒ 截获一个合法请求后
 *    任意改时间戳重放，签名照样有效。修法：新增并存的 `X-Signature-V2`（签
 *    `"<timestampMs>.<body>"`），**V1 一个字节都不变** —— 存量自建服务端一条都不会坏。
 * ② **签名失败静默降级**：`signBy` 的 catch 原来返回一份**不签名**的请求让发送层照推 ——
 *    用户配了 secret 却静默不签名（对端验签会失败；不验签就是 secret 白配），而发出去的
 *    那一刻没有任何一方知道这条没签名。修法：`SignedRequest.signFailed` + 推送主链
 *    `NetworkClient` **fail-closed**（不发、判 BIZ_FAIL、不重试、不入队）。
 *
 * 为什么用源码守卫：② 那条分支只有在 HMAC 真抛异常时才会走到（`Mac.getInstance("HmacSHA256")`
 * 在 JVM 上不会抛），JVM 单测够不着；与 `SimInfoSlotFilterTest` / `RetryQueueDropContractTest`
 * 同族，用**剥注释的源码守卫**钉住接线 —— 改生产代码结构时必须同步更新本文件。
 * ① 的取值与「V2 随时间戳变、V1 不变」的行为断言在 `WebhookSignerTest`。
 */
class WebhookSigningContractTest {

    private fun src(rel: String): String =
        stripComments(File(SRC + rel).readText(Charsets.UTF_8))

    private val signer = src("WebhookSigner.kt")
    private val network = src("NetworkClient.kt")
    private val i18n = src("I18n.kt")

    private fun stripComments(s: String): String =
        s.replace(Regex("(?s)/\\*.*?\\*/"), "")
            .lines()
            .filterNot { it.trimStart().startsWith("//") }
            .joinToString("\n")

    // ── ① V2 并存：V1 不动，V2 把时间戳纳入签名 ────────────────────────────

    @Test
    fun genericSchemeSendsBothSignatureHeaders() {
        val body = signer.substringAfter("SignatureScheme.HEADER_HEX_BODY -> {")
            .substringBefore("SignatureScheme.BEARER_HEADER ->")
        assertTrue("V1 头必须照旧发", body.contains("\"X-Signature\" to \"sha256=\$signHex\""))
        assertTrue("V2 头必须存在", body.contains("\"X-Signature-V2\" to \"sha256=\$signV2Hex\""))
        assertTrue(
            "V2 必须签 <时间戳>.<body>（拼接符是英文句点）",
            body.contains("\"\$timestampMs.\$payload\".toByteArray(Charsets.UTF_8)"),
        )
        assertTrue("V1 仍只签 body", body.contains("payload.toByteArray(Charsets.UTF_8)"))
    }

    @Test
    fun v2IsNeverEmittedByOtherSchemes() {
        // 平台方案与 NONE/BEARER 一个字节都不该多出 V2 —— 它只属于通用 webhook 那一档。
        val genericStart = signer.indexOf("SignatureScheme.HEADER_HEX_BODY -> {")
        val genericEnd = signer.indexOf("SignatureScheme.BEARER_HEADER ->")
        assertTrue(genericStart in 1 until genericEnd)
        val outside = signer.removeRange(genericStart, genericEnd)
        assertFalse("V2 头只该出现在通用 webhook 那一档", outside.contains("X-Signature-V2"))
    }

    // ── ② 签名失败必须 fail-closed ────────────────────────────────────────

    @Test
    fun signerMarksFailureInsteadOfReturningAnUnsignedRequest() {
        // 锚在「签名失败的 catch」这一处：`Sign failed for` 只有它一个作者。
        // 不能用泛化的 `} catch (e: Exception) {` 取 —— 飞书那一档还有一个内层 catch 在前面，
        // 会把 `SignatureScheme.NONE -> SignedRequest(url, payload, emptyMap())` 一并框进来。
        val catchBlock = signer.substringAfter("Log.e(TAG, \"Sign failed for")
            .substringBefore("\n        }")
        assertTrue(
            "签名失败的 catch 必须打 signFailed = true（原来是静默返回不签名的请求继续推）",
            catchBlock.contains("SignedRequest(url, payload, emptyMap(), signFailed = true)"),
        )
        assertFalse(
            "签名器自己不许再交出一份「可照发」的不签名请求",
            catchBlock.contains("SignedRequest(url, payload, emptyMap())"),
        )
    }

    @Test
    fun signedRequestCarriesTheFailureFlag() {
        assertTrue(
            "SignedRequest 必须带 signFailed 字段（默认 false，存量构造点不受影响）",
            signer.contains("val signFailed: Boolean = false,"),
        )
    }

    @Test
    fun pushChainRefusesToSendWhenSigningFailed() {
        val signIdx = network.indexOf("val signed = WebhookSigner.sign(webhookType, url, payload, secret)")
        val guardIdx = network.indexOf("if (signed.signFailed) {")
        val firstSendIdx = network.indexOf("sendOnce(signed")
        assertTrue("推送主链必须调 WebhookSigner.sign", signIdx > 0)
        assertTrue("推送主链必须判 signed.signFailed", guardIdx > 0)
        assertTrue(
            "fail-closed 判据必须出现在第一次真发请求之前",
            guardIdx in signIdx until firstSendIdx,
        )
    }

    @Test
    fun failClosedBranchIsTerminalAndNonRetryable() {
        val branch = network.substringAfter("if (signed.signFailed) {")
            .substringBefore("return@withPermit")
            .plus("\nreturn@withPermit")
        assertTrue("该条必须就地终结（不进重试循环）", branch.contains("return@withPermit"))
        assertTrue(
            "失败结论必须是 BIZ_FAIL —— 不在入队白名单（HTTP_FAIL / NETWORK_FAIL / RATE_LIMITED）里",
            branch.contains("WebhookResponseParser.DeliveryStatus.BIZ_FAIL"),
        )
        assertTrue("不重试", branch.contains("I18n.msg(\"err.signFailed\"), false"))
        assertFalse(
            "一个请求都没发出去 ⇒ 不许打 telemetry（attempts 必须保持 0 = 未知）",
            branch.contains("withTelemetry"),
        )
    }

    // ── 词条 ──────────────────────────────────────────────────────────────

    @Test
    fun signFailedMessageExistsInBothLanguages() {
        val count = i18n.split("\"err.signFailed\" to").size - 1
        assertTrue("err.signFailed 必须中英各一条（实测 $count 条）", count == 2)
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
