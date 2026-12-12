package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 「发出去之后要回话」的那六个原语必须挂在 `requestScope` 上（R15-A）。
 *
 * T112 ① 当初只修了 `testWebhook` 一条腿：整发跑在 `activityScope`（`activityJob +
 * Dispatchers.Main`）里、回包只在末尾发一次，`activityJob` 一被取消（离开该页／系统回收／
 * 重建）协程连同 `MethodChannel.Result` 一起消失 —— Dart 的 `await` 既不完成也不抛。
 * 应用通道与邮件两族的「测试并保存」以及三个自动探测当时**都还挂在 `activityScope` 上**，
 * 形状与那条缺陷一模一样：
 *
 *  - `testAppChannel` / `testEmail`：Dart 页面在等一个永不来的回包 ⇒ 按钮永远转圈；
 *  - `probeChannelHealth` / `probeAppChannelToken` / `verifySmtp`：Dart 的探测调度是
 *    「同一时刻只跑一轮」（`ChannelProbeService._running`），那一轮不结束，此后**所有**
 *    探测被静默跳过 —— 首页徽标永久停在旧读数，下拉刷新也没反应，而且没有任何报错。
 *
 * `requestScope` 自身的独立性（自己的 `SupervisorJob`、不在 `onDestroy` 里 cancel）由
 * [WebhookTestReplyLifecycleGuardTest] 钉住，这里只钉「谁该挂在上面」，不重复那一半。
 */
class RequestScopeContractTest {

    private val activitySource: String by lazy {
        stripComments(appFile("src/main/kotlin/com/fnthink/notice/MainActivity.kt").readText())
    }

    /** 三个用户点出来的测试 + 三个自动探测：全部是「发出去之后要回话」。 */
    private val primitives = listOf(
        "internal fun testWebhook(",
        "internal fun testAppChannel(",
        "internal fun testEmail(",
        "internal fun probeChannelHealth(",
        "internal fun probeAppChannelToken(",
        "internal fun verifySmtp(",
    )

    private fun ridesRequestScope(body: String): Boolean =
        body.contains("requestScope.launch(Dispatchers.IO)") && !body.contains("activityScope")

    @Test
    fun everyReplyingPrimitiveRidesTheRequestScope() {
        for (signature in primitives) {
            val body = bodyOf(activitySource, signature)
            assertTrue(
                "$signature 的正文里没有 result.success —— 提取器取错了块，下面两条会空转",
                body.contains("result.success"),
            )
            assertTrue(
                "$signature 必须挂在 requestScope.launch(Dispatchers.IO) 上：挂在 activityScope 上时，" +
                    "activityJob 一取消，飞行中的请求连同回包一起没了，Dart 的 await 既不完成也不抛",
                body.contains("requestScope.launch(Dispatchers.IO)"),
            )
            assertFalse(
                "$signature 的正文里不许再出现 activityScope（含「先 requestScope 再绕回 activityScope 回包」）",
                body.contains("activityScope"),
            )
        }
    }

    @Test
    fun theJudgeRecognisesTheRegression() {
        // 反证自检：把修复退回的两种样本，判据都必须点得着 —— 否则上面那条可能永远绿。
        val reverted = """
            internal fun testAppChannel(configMap: Map<String, Any?>, result: MethodChannel.Result) {
                activityScope.launch(Dispatchers.IO) {
                    withContext(Dispatchers.Main) {
                        result.success(mapOf("success" to true))
                    }
                }
            }
        """.trimIndent()
        assertFalse(
            "判据对「退回 activityScope」的样本不敏感 ⇒ 这条守卫可能永远绿",
            ridesRequestScope(reverted),
        )

        val halfReverted = """
            internal fun probeChannelHealth(url: String, result: MethodChannel.Result) {
                requestScope.launch(Dispatchers.IO) {
                    val probe = ChannelHealthProbe.probe(url)
                    activityScope.launch {
                        result.success(mapOf("reachable" to probe.reachable))
                    }
                }
            }
        """.trimIndent()
        assertFalse(
            "判据对「发在 requestScope、回包绕回 activityScope」的样本不敏感",
            ridesRequestScope(halfReverted),
        )
    }

    /** gradle 跑测试时的 cwd 可能是模块根，也可能是仓库根的上一层：向上找，别把守卫变成「读不到文件所以通过」。 */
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
}
