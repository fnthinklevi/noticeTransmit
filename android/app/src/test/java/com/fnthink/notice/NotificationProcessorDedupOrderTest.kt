package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * P0：常驻通知的**去重键**必须在"确认这条真的要转发"之后才写入。
 *
 * 旧顺序（2026-11-27 审计）：先 `notifiedKeys.add(dedupKey)`，再抽正文、判空。
 * 首条纯进度条 / 纯 Custom RemoteViews（标题与正文都空）会 `return null` 丢掉，
 * 但 key 已经留在表里 —— 同一个 key 的后续更新全被当重复拦掉，直到通知被移除
 * 或进程重启。表现是"常驻通知只来第一条"，且历史里一条都没有（连丢弃记录都不写）。
 *
 * 这是源码顺序守卫而非行为用例：`NotificationProcessor` 依赖 StatusBarNotification /
 * Bundle 等 Android 类，JVM 单测拿不到；而这条缺陷的判据就是两行的相对顺序。
 *
 * 空正文条件与写 key 各接受两种写法（内联表达式 / 委托 [DedupGate]），但判据不弱化：
 * 空正文分支必须有 `return null`；去重键写入**所有写法合计恰好一处**，且位置在该
 * `return null` 之后。2026-12-19 常驻通知改带内容指纹，写入形式增加
 * `dedupGate.markNotified(dedupKey, fingerprint)`。出现多处写入都会红。
 */
class NotificationProcessorDedupOrderTest {
    private val source = stripComments(
        File("src/main/kotlin/com/fnthink/notice/NotificationProcessor.kt").readText(),
    )

    private val emptyForms = listOf(
        "title.isEmpty() && content.isEmpty()",
        "dedupGate.isEmptyContent(title, content)",
    )

    private val writeForms = listOf(
        "notifiedKeys.add(dedupKey)",
        "dedupGate.markNotified(dedupKey)",
        "dedupGate.markNotified(dedupKey, fingerprint)",
    )

    private fun firstIndexOf(forms: List<String>, from: Int = 0): Int =
        forms.map { source.indexOf(it, from) }.filter { it >= 0 }.minOrNull() ?: -1

    @Test
    fun `空内容丢弃的判断在去重键写入之前`() {
        // 判空已经长成一个带诊断的块（P2-3），所以不能再找 "… return null" 这一行的字面量；
        // 找条件本身 + 它后面的第一个 return null，再看去重键是否在它之后。
        val emptyAt = firstIndexOf(emptyForms)
        val returnAt = source.indexOf("return null", emptyAt)
        val addAt = firstIndexOf(writeForms)
        assertTrue("空内容判断消失", emptyAt >= 0)
        assertTrue("空内容分支没有 return null", returnAt > emptyAt)
        assertTrue("去重键写入消失", addAt >= 0)
        assertTrue(
            "先写 key 再判空 ⇒ 首条空内容会把 key 锁死，后续更新全被当重复",
            addAt > returnAt,
        )
    }

    @Test
    fun `去重键只写一处`() {
        // 两种写法合计计数 == 1：同时存在两种写法也视为多处，判据不弱化。
        val count = writeForms.sumOf { Regex(Regex.escape(it)).findAll(source).count() }
        assertEquals("去重键出现多处 ⇒ 顺序守卫只看得到第一处", 1, count)
    }
}
