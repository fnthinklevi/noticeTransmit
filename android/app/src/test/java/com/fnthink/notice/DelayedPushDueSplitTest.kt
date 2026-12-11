package com.fnthink.notice

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 延迟推送「到点分堆」的纯算术测试（[DelayedPushLogic.splitByDue]，无 Android 依赖）。
 *
 * 为什么这一发值得单独钉：这一刀原先内联在 [DelayedPushManager.drainDue] 里，而 `drainDue`
 * 依赖 `Context` / SharedPreferences，JVM 单测拿不到 —— 于是「延迟推送到点能发」这件事
 * **一个行为用例都没有**：
 * - `fireAt <= now` 被写成 `< now` ⇒ 恰好卡在那一刻的那条永远等下一次闹钟；
 * - 剩余堆写成 `>= now` ⇒ 到期条目留在队列里，下一轮被**重复推一遍**；
 * - 两堆各写各的 `filter` ⇒ 中途改口径就会漏一条或重一条，而漏掉的那条在历史里已经占了一行、
 *   送达列停在 `pending`，界面上永远写着「发送中」。
 *
 * 现在判据收敛到一处，逐条可断言。
 */
class DelayedPushDueSplitTest {

    private fun item(key: String, fireAt: Long?): JSONObject =
        JSONObject().apply {
            put("key", key)
            if (fireAt != null) put("fireAt", fireAt)
        }

    private fun keys(items: List<JSONObject>): List<String> = items.map { it.optString("key") }

    @Test
    fun splitByDue_isInclusiveOfNow() {
        val queue = listOf(item("exactly", 1_000L), item("later", 1_001L))
        val (due, remaining) = DelayedPushLogic.splitByDue(queue, now = 1_000L)
        assertEquals(
            "fireAt == now 必须算到期：写成 `<` 会让恰好卡点的那条永远等下一次闹钟",
            listOf("exactly"),
            keys(due),
        )
        assertEquals(listOf("later"), keys(remaining))
    }

    @Test
    fun splitByDue_splitsPastAndFuture_preservingOrder() {
        val queue = listOf(
            item("future-b", 300L),
            item("past-a", 100L),
            item("future-a", 200L),
            item("past-b", 50L),
        )
        val (due, remaining) = DelayedPushLogic.splitByDue(queue, now = 150L)
        // 各自保持入队顺序（drainDue 按这个顺序把到期的那批发出去）
        assertEquals(listOf("past-a", "past-b"), keys(due))
        assertEquals(listOf("future-b", "future-a"), keys(remaining))
    }

    @Test
    fun splitByDue_neverLosesOrDuplicatesItems() {
        val queue = (1..7).map { item("k$it", it * 10L) }
        val (due, remaining) = DelayedPushLogic.splitByDue(queue, now = 45L)
        assertEquals("两堆数量之和必须等于进来时", 7, due.size + remaining.size)
        assertEquals(
            "既不重复也不漏 —— 漏一条就是历史上多一行永远「发送中」",
            (1..7).map { "k$it" }.toSet(),
            keys(due + remaining).toSet(),
        )
        assertEquals(
            "同一条不许出现在两堆里（那会被推两遍）",
            due.size + remaining.size,
            keys(due + remaining).toSet().size,
        )
    }

    @Test
    fun splitByDue_treatsMissingFireAtAsAlreadyDue() {
        val queue = listOf(item("noFireAt", null), item("soon", 5L))
        val (due, remaining) = DelayedPushLogic.splitByDue(queue, now = 1L)
        assertEquals(
            "缺 fireAt 按 0 处理 ⇒ 立即到期（与历史实现逐字一致；脏数据宁可早发，" +
                "也别让它永远躺在队列里把历史那行钉在「发送中」）",
            listOf("noFireAt"),
            keys(due),
        )
        assertEquals(listOf("soon"), keys(remaining))
        // ⚠ 与 splitByCap 的口径**故意相反**（那边缺 fireAt 视为「最晚」而留下）。
        // 两处口径不同是历史事实，本用例把它钉死，防止有人顺手"统一"成一边。
    }

    @Test
    fun splitByDue_nothingDue_returnsEmptyDueAndKeepsEverything() {
        val queue = listOf(item("a", 10L), item("b", 20L))
        val (due, remaining) = DelayedPushLogic.splitByDue(queue, now = 5L)
        assertTrue("没到点就不该有任何到期条目", due.isEmpty())
        assertEquals("没到点时队列必须原样留着", queue, remaining)
    }

    @Test
    fun splitByDue_emptyQueue() {
        val (due, remaining) = DelayedPushLogic.splitByDue(emptyList(), now = 1_000L)
        assertTrue(due.isEmpty())
        assertTrue(remaining.isEmpty())
    }
}
