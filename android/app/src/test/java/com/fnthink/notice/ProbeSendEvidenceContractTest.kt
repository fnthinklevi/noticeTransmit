package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B15 + R374：自动探测**清不清**发送侧的连续失败计数，不许再看 `probe.reachable`；
 * 清的时候必须按 `webhook:<channelId>` 精确清，不能按 URL 猜（同 URL 的未保存草稿
 * 测试不该把已保存通道的计数清掉）。
 *
 * 病根不在 `ChannelHealthProbe`（它一直老实写着"任何 HTTP 响应都算连通"），而在
 * `MainActivity.probeChannelHealth` 拿"连得上"去当"这一发过得了"：401（凭据填错）、
 * 405（HEAD 不被收）都算成功 ⟹ 每次自动探测把 `FAILURE_THRESHOLD` 归零 ⟹ 已经判死的
 * 通道被反复救回主通道（主备锁存失效），推送继续失败而徽标显示正常。
 *
 * 规则只有一个作者：[ChannelHealthProbe.ProbeResult.countsAsSendEvidence]。这一条守卫钉
 * 「调用点确实用了它」，`ChannelHealthProbeTest.only2xx3xxCountAsSendEvidence` 钉「它自己的
 * 判据」。两半缺一：只钉判据、调用点悄悄退回 `reachable` ⇒ 全绿但 B15 复发。
 */
class ProbeSendEvidenceContractTest {

    private val activitySource: String by lazy {
        stripComments(appFile("src/main/kotlin/com/fnthink/notice/MainActivity.kt").readText())
    }

    @Test
    fun probeResetsFailuresOnlyOnSendEvidence() {
        val body = bodyOf(activitySource, "internal fun probeChannelHealth(")
        assertTrue(
            "没取到 probeChannelHealth 的正文 ⇒ 这条守卫变瞎（$body）",
            body.contains("""ChannelAvailability.clearFailures(applicationContext, "webhook", id)"""),
        )
        assertTrue(
            "探测这一处必须改用 countsAsSendEvidence() 再清失败计数（B15）",
            body.contains("countsAsSendEvidence()"),
        )
        assertTrue(
            "R374：探测接口必须带 channelId，按 family:id 精确清计数",
            body.contains("channelId: String?"),
        )
        assertFalse(
            "R374：探测这一处不许再退回按 URL 清（同 URL 的未保存草稿会误清别的通道）",
            body.contains("resetWebhookFailuresForUrl"),
        )
        // 回包那一行本来就要带 `probe.reachable` 当徽标读数 —— 所以不能简单禁掉这个词，
        // 只禁「拿它当分支条件」这个形状（B15 之前正是 `if (probe.reachable)`）。
        assertFalse(
            "探测这一处又不许拿 reachable 当救免证据 —— 401/405 都算 reachable（B15 复发）",
            body.contains("if (probe.reachable)"),
        )
    }

    @Test
    fun guardIsSensitiveToTheRevertedSample() {
        // 反证：把这一处退回 B15 之前的样子，判据必须点得着 —— 否则它只是在读一句注释。
        val reverted = """
            internal fun probeChannelHealth(url: String, result: MethodChannel.Result) {
                requestScope.launch(Dispatchers.IO) {
                    val probe = ChannelHealthProbe.probe(url)
                    if (probe.reachable) {
                        ChannelAvailability.resetWebhookFailuresForUrl(applicationContext, url)
                    }
                    activityScope.launch { result.success(mapOf("reachable" to probe.reachable)) }
                }
            }
        """.trimIndent()
        val body = bodyOf(reverted, "internal fun probeChannelHealth(")
        assertFalse("判据对「退回 reachable」的样本不敏感", passesSample(body))
    }

    @Test
    fun probeReachableOnlyAppearsInTheBadgeField() {
        // 上一条只禁 `if (probe.reachable)` 这一个精确形状；`countsAsSendEvidence() || probe.reachable`
        // 这类「又把它加回判据」的写法能整条绕过。回包里那一行是**唯一**允许出现的地方，
        // 所以直接数出现次数：多一次就红，少一次（徽标读数丢了）也红。
        val body = bodyOf(activitySource, "internal fun probeChannelHealth(")
        assertEquals(
            "probe.reachable 只允许出现在回包那一行（徽标读数）；多一次就是把「连得上」又拿回当判据（B15 复发）",
            1,
            Regex("""probe\.reachable""").findAll(body).count(),
        )
        assertTrue(
            "回包必须仍然带徽标读数 \"reachable\" to probe.reachable（不许被顺手改丢）",
            body.contains("\"reachable\" to probe.reachable"),
        )
        assertTrue(
            "回包必须把「是不是发送侧证据」这个布尔交出去（Dart 的切回计数读它，B15 第二出口）",
            body.contains("\"countsAsSendEvidence\" to probe.countsAsSendEvidence()"),
        )
    }

    private fun passesSample(body: String): Boolean =
        body.contains("""ChannelAvailability.clearFailures(applicationContext, "webhook", id)""") &&
            body.contains("countsAsSendEvidence()") &&
            !body.contains("if (probe.reachable)") &&
            !body.contains("resetWebhookFailuresForUrl")

    /** gradle 跑测试时的 cwd 可能是模块根，也可能是仓库根的上一层：向上找。 */
    private fun appFile(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    /** 取一个函数从签名那一行到与之配对的 `}` 的正文（够钉住调用点，不引解析器）。 */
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

    /** 注释里写着 `probe.reachable` 不算数：先剥掉注释再判。 */
    private fun stripComments(source: String): String {
        val noBlock = Regex("""/\*[\s\S]*?\*/""").replace(source, "")
        return Regex("""//[^\n]*""").replace(noBlock, "")
    }
}
