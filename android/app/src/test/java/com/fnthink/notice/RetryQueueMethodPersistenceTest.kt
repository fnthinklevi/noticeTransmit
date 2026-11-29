package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * T188 片1：重试队列必须把「这一发是什么方法」一起落盘，并在重放时原样带回去。
 *
 * 只测 `plan` 会漏掉这一格：失败的不是第一次发送，而是重试。队列里没有 method，
 * 「PUT 失败重试成 POST」就是**静默改请求形状** —— 对面看到的是同一条消息，
 * 语义已经变了，而本地历史只会写一句"重试成功"。
 *
 * 走源码守卫而不是行为用例，是因为落盘/读取走 `JSONObject`（Android 运行时），
 * 纯 JVM 测试里拿不到；这一格要钉的是"这三处都在"，文本判据已经足够且更稳。
 */
class RetryQueueMethodPersistenceTest {

    private fun repoFile(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    private val queue: String
        get() = stripComments(
            repoFile("app/src/main/kotlin/com/fnthink/notice/RetryQueue.kt").readText()
        )

    @Test
    fun methodIsPersistedParsedAndReplayed() {
        assertTrue(
            "入队落盘少了 method：进程重启后重试会退回 POST",
            queue.contains("put(\"method\", item.method)"),
        )
        assertTrue(
            "读取少了 method 的归一（老条目无键 ⇒ POST）：升级前落盘的队列会读成空方法",
            queue.contains("method = HttpMethods.normalize(o.optString(\"method\", \"\"))"),
        )
        assertTrue(
            "重放没带原方法：PUT 失败重试会变成 POST",
            queue.contains("method = item.method,"),
        )
    }

    @Test
    fun headersKeepTheSameRoundTrip() {
        assertTrue(queue.contains("put(\"headers\", JSONObject(item.headers))"))
        assertTrue(queue.contains("headers = HttpHeaders.normalize("))
        assertTrue(queue.contains("extraHeaders = item.headers,"))
    }
}
