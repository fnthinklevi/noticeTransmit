package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * 绑定态对账的**纯判据**（B67）。
 *
 * 为什么单独一份：`ListenerBindingWiringGuardTest` 钉的是"谁在什么时候对账、判出结论
 * 之后走的是不是同一份动作"，这里钉的是"两枚读数 + 一个标志 + 连续计数 → 结论"这一格。
 * 这一格的失败形态全部是"看起来在跑"：
 *
 * | 被改掉的东西 | 现场表现 |
 * | --- | --- |
 * | `alive` 只看 `granted` | 授权还在、绑定其实死了时判成活着，撤销后永不重绑 |
 * | `alive` 只看 `bound` | 分不出"授权被撤"与"绑定暂时没起来"，前者白等一轮心跳 |
 * | `!granted` 也走防抖 | 撤销要等一个心跳周期才切警告文案、才发起重绑 |
 * | 防抖计数不清零 | 隔了几轮零星抖动也会累积到落判，重绑中误判失联 |
 * | 落判后不清零 | 同上 |
 */
class ListenerBindingReconcilerTest {

    private fun r(granted: Boolean, bound: Boolean) =
        ListenerBindingReconciler.Reading(granted = granted, bound = bound)

    private fun judge(
        granted: Boolean,
        bound: Boolean,
        flagConnected: Boolean,
        streak: Int = 0,
    ) = ListenerBindingReconciler.judge(r(granted, bound), flagConnected, streak)

    @Test
    fun `alive 必须是 granted 且 bound（两枚读数缺一不可）`() {
        assertEquals("授权在 + 快照读得到 = 活着", true, r(true, true).alive)
        assertEquals("授权在但快照读不到 = 没活着", false, r(true, false).alive)
        assertEquals("授权被撤（绑定必然也没了）= 没活着", false, r(false, true).alive)
        assertEquals("两枚都无 = 没活着", false, r(false, false).alive)
        assertEquals(
            "只有「授权在但绑定没起来」是模糊读数",
            true,
            r(true, false).ambiguous,
        )
        assertEquals("确定读数不许算模糊", false, r(true, true).ambiguous)
        assertEquals("确定读数不许算模糊", false, r(false, false).ambiguous)
    }

    @Test
    fun `读数与标志一致时什么都不做，计数清零`() {
        val a = judge(granted = true, bound = true, flagConnected = true, streak = 1)
        assertEquals(ListenerBindingReconciler.Verdict.NONE, a.verdict)
        assertEquals("一致的读数必须把防抖计数清零", 0, a.ambiguousStreak)

        val b = judge(granted = false, bound = false, flagConnected = false, streak = 1)
        assertEquals(ListenerBindingReconciler.Verdict.NONE, b.verdict)
        assertEquals(0, b.ambiguousStreak)

        val c = judge(granted = true, bound = false, flagConnected = false, streak = 1)
        assertEquals(
            "标志已经说断了、读数也说没绑定：没有账要算（重绑退避自己在跑）",
            ListenerBindingReconciler.Verdict.NONE,
            c.verdict,
        )
        assertEquals(0, c.ambiguousStreak)
    }

    @Test
    fun `快照读得到而标志说断了：当场 RECOVER（确定读数不防抖）`() {
        val out = judge(granted = true, bound = true, flagConnected = false)
        assertEquals(ListenerBindingReconciler.Verdict.RECOVER, out.verdict)
        assertEquals(0, out.ambiguousStreak)
    }

    @Test
    fun `授权被撤而标志说活着：当场 LOSE（确定读数不防抖）`() {
        val out = judge(granted = false, bound = false, flagConnected = true)
        assertEquals(
            "撤销是确定读数 —— 再等一轮心跳只会让撤销多静默一个周期",
            ListenerBindingReconciler.Verdict.LOSE,
            out.verdict,
        )
        assertEquals(0, out.ambiguousStreak)
    }

    @Test
    fun `授权在但绑定没起来：连续 REQUIRED 次才落判 LOSE`() {
        val required = ListenerBindingReconciler.REQUIRED_AMBIGUOUS_HITS
        assertEquals("防抖档位必须是 2（1 等于不防抖）", 2, required)

        val first = judge(granted = true, bound = false, flagConnected = true, streak = 0)
        assertEquals(
            "第一次模糊读数不许落判 —— 刚重新授权那几秒会误判失联",
            ListenerBindingReconciler.Verdict.NONE,
            first.verdict,
        )
        assertEquals(1, first.ambiguousStreak)

        val second = judge(
            granted = true,
            bound = false,
            flagConnected = true,
            streak = first.ambiguousStreak,
        )
        assertEquals(ListenerBindingReconciler.Verdict.LOSE, second.verdict)
        assertEquals("落判后必须清零，否则下一轮重绑中会接着累计", 0, second.ambiguousStreak)
    }

    @Test
    fun `防抖中途读数恢复：计数必须清零（不许隔几轮累积到落判）`() {
        val first = judge(granted = true, bound = false, flagConnected = true, streak = 0)
        assertEquals(1, first.ambiguousStreak)

        val recovered = judge(
            granted = true,
            bound = true,
            flagConnected = true,
            streak = first.ambiguousStreak,
        )
        assertEquals(ListenerBindingReconciler.Verdict.NONE, recovered.verdict)
        assertEquals(0, recovered.ambiguousStreak)

        // 恢复之后再抖一次，仍应从 0 起算 —— 不能因为"上一次抖过"就第二轮直接落判
        val again = judge(
            granted = true,
            bound = false,
            flagConnected = true,
            streak = recovered.ambiguousStreak,
        )
        assertEquals(ListenerBindingReconciler.Verdict.NONE, again.verdict)
        assertEquals(1, again.ambiguousStreak)
    }

    @Test
    fun `撤销后重新授权：标志仍是断开、快照读得到时走 RECOVER（补扫的唯一入口）`() {
        // 真机顺序：撤销（对账判 LOSE，标志转 false）→ 用户重新授权（框架回调不触发）
        // → 对账读到 granted && bound → 必须判 RECOVER，否则两个补扫永远不跑
        val out = judge(granted = true, bound = true, flagConnected = false)
        assertEquals(ListenerBindingReconciler.Verdict.RECOVER, out.verdict)
    }
}
