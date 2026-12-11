package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * [DedupGate] 行为级守卫：不读实现源码文本，只钉运行时行为。
 *
 * 核 API 的组合语义由本用例钉住；生产调用顺序（先抽正文 → 空正文直接返回 → 再写 key）
 * 由放宽后的结构守卫 `NotificationProcessorDedupOrderTest` + 唯一写入钉住。
 */
class DedupGateTest {

    @Test
    fun `空正文丢弃不写 key，随后同来源非空仍被放行`() {
        val gate = DedupGate()
        val key = gate.buildKey("com.example.chat", "thread-1", 1001)

        // 标题与正文都空 ⇒ 丢弃，此路径不写 key。
        assertTrue(gate.isEmptyContent("", ""))
        assertFalse("空正文路径不得写 key", gate.contains(key))

        // 随后同来源、正文非空：key 没被空正文占住 ⇒ 放行并记一次。
        assertFalse(gate.isEmptyContent("标题", "正文内容"))
        gate.markNotified(key)
        assertTrue(gate.contains(key))
    }

    @Test
    fun `同 key 第二次常驻通知只放行一次`() {
        val gate = DedupGate()
        val key = gate.buildKey("com.example.chat", "tag-x", 2002)

        // 首次：未记过 ⇒ 放行；写入后判重命中。
        assertFalse(gate.contains(key))
        gate.markNotified(key)
        assertTrue(gate.contains(key))

        // 第二次同 key：已在表内 ⇒ 重复，不放行。
        assertTrue(gate.contains(key))
    }

    @Test
    fun `字段顺序不同则生成的 key 不同`() {
        val gate = DedupGate()

        // tag 为空退化为 包名:id；tag 非空为 包名:tag:id。
        val withTag = gate.buildKey("com.example.app", "tag-a", 3003)
        val withoutTag = gate.buildKey("com.example.app", null, 3003)
        assertEquals("com.example.app:tag-a:3003", withTag)
        assertEquals("com.example.app:3003", withoutTag)
        assertNotEquals(withTag, withoutTag)

        // 包名 / 通知 id 不同 ⇒ key 不同。
        assertNotEquals(withTag, gate.buildKey("com.example.other", "tag-a", 3003))
        assertNotEquals(withTag, gate.buildKey("com.example.app", "tag-a", 3004))

        // 顺序敏感性：tag 与通知 id 换值必须产生不同 key（tag 排在包名之后、id 之前）。
        val swappedTagAndId = gate.buildKey("com.example.app", "3003", 0)
        assertNotEquals(withTag, swappedTagAndId)
    }

    @Test
    fun `超容量淘汰最旧一批，最新条目保留`() {
        // 先用字面量钉死容量与淘汰批两个常量；被改动本用例即红。
        assertEquals(200, DedupGate.MAX_NOTIFIED_KEYS)
        assertEquals(50, DedupGate.EVICT_BATCH)

        val gate = DedupGate()
        // 连续写入 201 个不同 key（超出容量 200 共 1 条）。
        val keys = (0 until 201).map { gate.buildKey("com.example.app", "tag-$it", it) }
        keys.forEach { gate.markNotified(it) }

        // 淘汰条数 = 超出量 1 + 淘汰批 50 = 51 条最旧；保留 = 200 − 50 = 150 条最新。
        // 最旧 51 条全部淘汰、最新 150 条全部保留；常量被改动会红。
        keys.take(51).forEach { assertFalse(gate.contains(it)) }
        keys.drop(51).forEach { assertTrue(gate.contains(it)) }
        assertEquals(150, keys.drop(51).count())
    }

    @Test
    fun `forget 后同 key 常驻通知可再次放行`() {
        val gate = DedupGate()
        val key = gate.buildKey("com.example.chat", "tag-y", 4004)

        gate.markNotified(key)
        assertTrue(gate.contains(key))

        gate.forget(key)
        assertFalse(gate.contains(key))

        // 旧记录已移除，再次记 key 不被拦。
        gate.markNotified(key)
        assertTrue(gate.contains(key))
    }
}
