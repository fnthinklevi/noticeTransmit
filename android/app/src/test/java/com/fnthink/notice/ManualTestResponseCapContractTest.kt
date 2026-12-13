package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 手动测试路径与应用通道换 token 的响应体必须**封顶读**（R16-A / R16-B）。
 *
 * R10 只给真实推送那一路（`NetworkClient.sendOnce`）加了封顶读取（`ResponseBodyReader
 * .readCapped`，1 MiB）并把「被截断」交给解析器。本轮逐个核对发现另外两处仍是
 * `response.body.string()` —— OkHttp 会把**整份**响应体读进一个 String：
 *
 *  - `MainActivity.testWebhook`（5 处：ntfy / Gotify / Server酱 / PushPlus / 通用）与
 *    `testAppChannel`（1 处）：用户点一下「测试这条通道」就能触发；
 *  - `AppChannelSpec` 的两个 `fetchToken`（企微 / 飞书）：「仅测试」、进页自动探测、真发
 *    一条消息三条路都会先换 token，而 token 端点的 `baseUrl` 是用户自己填的。
 *
 * 端点地址都由用户配置：一个回 200 + 几百 MB 的端点（或被反代 / 认证门户接管后回一整页
 * 错误 HTML）就能把进程撑爆，而在那之前界面不会有任何提示。
 *
 * 这里钉的是「读体入口」这一半；`ResponseBodyReader` 自身的行为由 [ResponseBodyReaderTest]
 * 钉，`tokenBodyOf` 被截断即失败由 [AppChannelTokenBodyCapTest] 钉。
 */
class ManualTestResponseCapContractTest {

    private val mainDir: File by lazy { appDir("src/main/kotlin/com/fnthink/notice") }
    private val activitySource: String by lazy { stripComments(File(mainDir, "MainActivity.kt").readText()) }
    private val appChannelSpecSource: String by lazy { stripComments(File(mainDir, "AppChannelSpec.kt").readText()) }

    /** 判据一：整份读进内存（OkHttp 的 `ResponseBody.string()`）。 */
    private fun readsWholeBody(src: String): Boolean = src.contains(".body.string(")

    /** 判据二：封顶读，且把「被截断」如实交给解析器（只封顶不报截断 = 把谎换成另一个谎）。 */
    private fun capsAndReportsTruncation(src: String): Boolean =
        src.contains("ResponseBodyReader.readCapped(") && src.contains("bodyTruncated = bodyTruncated")

    @Test
    fun noSourceFileReadsResponseBodyWhole() {
        val offenders = mainDir.walkTopDown()
            .filter { it.isFile && it.name.endsWith(".kt") }
            .filter { readsWholeBody(stripComments(it.readText())) }
            .map { it.name }
            .toList()
        assertTrue(
            "这些文件仍在整份读响应体（唯一入口是 ResponseBodyReader.readCapped）：$offenders",
            offenders.isEmpty(),
        )
    }

    @Test
    fun everyManualTestCallGoesThroughTheCappedHelper() {
        for (signature in listOf("internal fun testWebhook(", "internal fun testAppChannel(")) {
            val body = bodyOf(activitySource, signature)
            // B14 续：发送入口从 `okHttpClient.newCall(...)` 收成 `RedirectPolicy.execute(...)`
            // （测试与真实推送同一套重定向裁决），所以这里跟着换成新入口来数。
            val calls = countOf(body, "RedirectPolicy.execute(okHttpClient")
            val capped = countOf(body, "parseTestResponse(")
            assertTrue("$signature 里没有 RedirectPolicy.execute(okHttpClient —— 提取器取错块了", calls > 0)
            assertEquals(
                "$signature 的每一发都必须走 RedirectPolicy.execute + parseTestResponse" +
                    "（重定向裁决同口径 + 封顶读 + 把被截断交给解析器）",
                calls,
                capped,
            )
            assertFalse(
                "$signature 仍在直连 okHttpClient.newCall —— 那会吃 OkHttp 的缺省跟随" +
                    "（302 跟到 200 报成功：测试绿、推送红）",
                body.contains("newCall("),
            )
        }
    }

    @Test
    fun theHelperCapsAndReportsTruncation() {
        val helper = bodyOf(activitySource, "private fun parseTestResponse(")
        assertTrue(
            "parseTestResponse 必须走 ResponseBodyReader.readCapped（封顶 1 MiB）",
            helper.contains("ResponseBodyReader.readCapped("),
        )
        assertTrue(
            "parseTestResponse 必须把 bodyTruncated 交给 WebhookResponseParser.parse —— " +
                "只封顶不报截断 ⇒ 2xx 会被照样判成功",
            helper.contains("bodyTruncated = bodyTruncated"),
        )
        assertTrue(
            "parseTestResponse 必须仍然调用 WebhookResponseParser.parse（判定口径不许分叉）",
            helper.contains("WebhookResponseParser.parse("),
        )
    }

    @Test
    fun tokenFetchGoesThroughTheCappedEntry() {
        val blocks = blocksStartingAt(appChannelSpecSource, "fetchToken = {")
        assertTrue("AppChannelSpec 里一个 fetchToken 都没有 —— 提取器取错文件了？", blocks.isNotEmpty())
        for (block in blocks) {
            assertTrue(
                "每一个 fetchToken 都必须经 tokenBodyOf 读响应体（封顶 + 被截断即失败）",
                block.contains(".tokenBodyOf("),
            )
        }
        val entry = bodyOf(appChannelSpecSource, "fun tokenBodyOf(")
        assertTrue("tokenBodyOf 必须走 ResponseBodyReader.readCapped", entry.contains("ResponseBodyReader.readCapped("))
        assertTrue(
            "tokenBodyOf 被截断时必须抛 AppChannelTokenManager.TokenFetchException（调用链既有的失败约定）",
            entry.contains("AppChannelTokenManager.TokenFetchException("),
        )
    }

    @Test
    fun theJudgeRecognisesTheRegression() {
        // 反证自检：把修复退回的三种样本，判据都必须点得着 —— 否则上面几条可能永远绿。
        val reverted = """
            internal fun testWebhook(url: String, secret: String?, result: MethodChannel.Result) {
                requestScope.launch(Dispatchers.IO) {
                    okHttpClient.newCall(request).execute().use { response ->
                        val responseBody = response.body.string()
                        val parseResult = WebhookResponseParser.parse(webhookType, response.code, responseBody)
                        withContext(Dispatchers.Main) { result.success(mapOf("success" to true)) }
                    }
                }
            }
        """.trimIndent()
        assertTrue("判据对「退回整份读」的样本不敏感", readsWholeBody(reverted))
        assertFalse("判据对「退回整份读」的样本不敏感", capsAndReportsTruncation(reverted))

        val capsButSwallows = """
            private fun parseTestResponse(
                type: WebhookPayloadBuilder.WebhookType,
                response: Response,
            ): WebhookResponseParser.ParseResult {
                val (body, _) = ResponseBodyReader.readCapped(response.body)
                return WebhookResponseParser.parse(type, response.code, body)
            }
        """.trimIndent()
        assertFalse("判据对「只封顶、不报截断」的样本不敏感", capsAndReportsTruncation(capsButSwallows))

        val fixed = """
            private fun parseTestResponse(
                type: WebhookPayloadBuilder.WebhookType,
                response: Response,
            ): WebhookResponseParser.ParseResult {
                val (body, bodyTruncated) = ResponseBodyReader.readCapped(response.body)
                return WebhookResponseParser.parse(type, response.code, body, bodyTruncated = bodyTruncated)
            }
        """.trimIndent()
        assertFalse("已修复的样本不该被判成「整份读」", readsWholeBody(fixed))
        assertTrue("已修复的样本必须被判成「封顶且报截断」", capsAndReportsTruncation(fixed))
    }

    /** gradle 跑测试时的 cwd 可能是模块根，也可能是仓库根的上一层：向上找，别把守卫变成「读不到文件所以通过」。 */
    private fun appDir(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.isDirectory) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到目录 $rel（cwd=${File("").absolutePath}）")
    }

    private fun countOf(src: String, needle: String): Int {
        var n = 0
        var i = src.indexOf(needle)
        while (i >= 0) {
            n++
            i = src.indexOf(needle, i + needle.length)
        }
        return n
    }

    /** 取一个函数从签名那一行到与之配对的 `}` 的正文（够钉住调用点，不引解析器）。 */
    private fun bodyOf(source: String, signaturePrefix: String): String {
        val start = source.indexOf(signaturePrefix)
        assertTrue("源码里找不到 $signaturePrefix —— 它被改名或删掉了？", start >= 0)
        val bodyStart = source.indexOf("{", start)
        var depth = 0
        var i = bodyStart
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> depth--
            }
            if (depth == 0) return source.substring(bodyStart, i + 1)
            i++
        }
        throw AssertionError("$signaturePrefix 的正文花括号不配对")
    }

    /** 取**每一处** `needle`（它自己以 `{` 结尾）到与之配对的 `}` 的块；用于「每个 lambda 都得走某一入口」这类判据。 */
    private fun blocksStartingAt(source: String, needle: String): List<String> {
        val out = mutableListOf<String>()
        var from = source.indexOf(needle)
        while (from >= 0) {
            val bodyStart = source.indexOf("{", from)
            var depth = 0
            var i = bodyStart
            while (i < source.length) {
                when (source[i]) {
                    '{' -> depth++
                    '}' -> depth--
                }
                if (depth == 0) {
                    out.add(source.substring(bodyStart, i + 1))
                    break
                }
                i++
            }
            from = source.indexOf(needle, i + 1)
        }
        return out
    }
}
