package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 组 3.3 / R21：邮件重试队列只许落**加密**存储。
 *
 * 旧行为：`EmailRetryQueue` 直接拿 `SecurePrefs.get(context)` 读写，而 `SecurePrefs.get` 在
 * `EncryptedSharedPreferences.create` 抛异常（API < 23 / KeyStore 异常）时会**降级成普通
 * SharedPreferences**（同一个文件名），`putString` 在那条路上照样"成功"。后果两条：
 * 1. 队列里存的是**渲染好的邮件正文**（通知内容），明文落盘违背队列自己的 KDoc
 *    「正文含通知内容，明文落盘违背项目加密原则」；
 * 2. 更坏的是会把此前加密写好的那份**整份覆盖成明文**（同一个文件、同一把键）。
 *
 * 现在钉四件事（缺任何一条，缺陷都会以另一种形状回来）：
 * 1. 落盘入口只有 `securePrefsOrNull`，且它先问 `SecurePrefs.isEncrypted`；
 * 2. 四个读写口（enqueue / earliestDueAt / replayIfEligible / removeSuccess）都从它取 prefs，
 *    拿不到就**早退**（不入队、不清扫、不重写、不重放）；
 * 3. 源码里不再存在裸 `SecurePrefs.get(`（除 helper 里那 1 处）；
 * 4. 反证自检：把 `enqueue` 换回裸 `SecurePrefs.get` 时，判据必须报红。
 */
class EmailRetryQueueSecureStoreTest {
    private val src: String = stripComments(
        File("src/main/kotlin/com/fnthink/notice/EmailRetryQueue.kt").readText(),
    )

    /** 取一个方法体：从签名到下一个 4 空格缩进的 `fun `/`}`（守卫用，不必完美）。 */
    private fun functionBody(text: String, signature: String): String {
        val start = text.indexOf(signature)
        if (start < 0) return ""
        val anchors = listOf("\n    fun ", "\n    private fun ", "\n}")
            .mapNotNull { anchor ->
                val i = text.indexOf(anchor, start + 1)
                if (i > start) i else null
            }
        val end = anchors.minOrNull() ?: text.length
        return text.substring(start, end)
    }

    /** 判据：返回违规清单（空 = 合格）。真实源码与反证样本共用同一把尺。 */
    private fun violations(text: String): List<String> {
        val bad = mutableListOf<String>()
        if (!text.contains("SecurePrefs.isEncrypted(context)")) {
            bad += "落盘前没有问 SecurePrefs.isEncrypted（光靠 try/catch 挡不住静默降级）"
        }
        val directGets = Regex("SecurePrefs\\.get\\(").findAll(text).count()
        if (directGets != 1) {
            bad += "裸 SecurePrefs.get( 出现 $directGets 处（只允许 helper 里那 1 处）"
        }
        val gates = mapOf(
            "fun enqueue(" to "?: return false",
            "fun earliestDueAt(" to "?: return 0L",
            "fun replayIfEligible(" to "?: return",
            "fun removeSuccess(" to "?: return",
        )
        for ((signature, earlyReturn) in gates) {
            val body = functionBody(text, signature)
            if (body.isEmpty()) {
                bad += "找不到 $signature（签名改了 ⇒ 守卫口径要跟着改）"
                continue
            }
            if (!body.contains("securePrefsOrNull(context) $earlyReturn")) {
                bad += "$signature 没有「拿不到加密存储就早退」（缺 securePrefsOrNull(context) $earlyReturn）"
            }
            if (body.contains("prefs(context)")) {
                bad += "$signature 里还留着裸 prefs(context)"
            }
        }
        return bad
    }

    @Test
    fun `队列四个读写口都从加密存储取 prefs`() {
        val bad = violations(src)
        assertTrue("R21 守卫被破坏：\n" + bad.joinToString("\n"), bad.isEmpty())
    }

    @Test
    fun `重放口的清扫与重排只写同一把加密 prefs`() {
        val body = functionBody(src, "fun replayIfEligible(")
        assertTrue("找不到 replayIfEligible", body.isNotEmpty())
        // 取出的那条 prefs 既用于读，也用于两次 commit（清扫 / attempts++ 重排）——
        // 若中途换成别的句柄，就可能把密文那份写回明文存储。
        assertEquals(
            "replayIfEligible 里出现了第二把 prefs 句柄",
            2,
            Regex("prefs\\.edit\\(\\)").findAll(body).count(),
        )
        assertTrue(
            "replayIfEligible 必须仍然 commit()（apply 在进程被杀时可能整笔丢失）",
            body.contains(".commit()"),
        )
    }

    @Test
    fun `反证：换回裸 SecurePrefs get 必然报红`() {
        val mutated = src.replace(
            "val prefs = securePrefsOrNull(context) ?: return false",
            "val prefs = SecurePrefs.get(context)",
        )
        assertTrue("反证样本没有真的改掉 enqueue 的取法", mutated != src)
        val bad = violations(mutated)
        assertTrue("判据放过了「裸 SecurePrefs.get」", bad.any { it.contains("裸 SecurePrefs.get(") })
        assertTrue(
            "判据放过了「enqueue 没有早退」",
            bad.any { it.contains("fun enqueue( 没有「拿不到加密存储就早退」") },
        )
    }

    @Test
    fun `反证：去掉 isEncrypted 询问必然报红`() {
        val mutated = src.replace(
            "if (!SecurePrefs.isEncrypted(context)) {",
            "if (false) {",
        )
        assertTrue("反证样本没有真的去掉 isEncrypted", mutated != src)
        val bad = violations(mutated)
        assertTrue(
            "判据放过了「没问 isEncrypted」",
            bad.any { it.contains("落盘前没有问 SecurePrefs.isEncrypted") },
        )
    }
}
