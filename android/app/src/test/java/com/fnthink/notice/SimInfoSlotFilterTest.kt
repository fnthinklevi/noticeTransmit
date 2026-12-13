package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B9：双卡来电的卡归属是**推断**的（`PHONE_STATE` 广播通常不带 subscriptionId，
 * `SimInfoHelper` 策略 4 退到「默认语音卡」），推断出来的卡**不能拿来拦截**。
 *
 * 病灶：`SmsMonitorGate.allowSim(filterSlot, simSlot)` 认的是「识别出且不属于所选卡 ⇒
 * 拦截」，而那一档的兜底（`simSlot == null` ⇒ 放行）**永远够不着** —— 策略 4 让双卡场景下
 * `simSlot` 从不为 null。于是「仅监听卡 1 + 来电实际在卡 1 + 默认语音卡是卡 2」这通电话被
 * 按错的卡**静默丢掉**，连历史都不留痕。
 *
 * 修法（维护者 2026-12-13 拍板 A）：`SimInfo` 带上 `inferred` 来源标记，`slotForFilter`
 * 把推断那一格按「无法识别」处理；单卡（策略 3）与真 subId（策略 2）照旧参与过滤。
 *
 * ⚠ 与 `QueueNoSilentDropContractTest` / `RetryQueueDropContractTest` 同族：纯函数断言 +
 * **剥注释的源码守卫**，改生产代码结构时必须同步更新本文件。
 */
class SimInfoSlotFilterTest {

    private fun src(rel: String): String =
        stripComments(File(SRC + rel).readText(Charsets.UTF_8))

    private val helper = src("SimInfoHelper.kt")
    private val receiver = src("PhoneCallReceiver.kt")

    private fun stripComments(s: String): String =
        s.replace(Regex("(?s)/\\*.*?\\*/"), "")
            .lines()
            .filterNot { it.trimStart().startsWith("//") }
            .joinToString("\n")

    private fun sim(slot: Int, inferred: Boolean) = SimInfoHelper.SimInfo(
        subscriptionId = 100 + slot,
        slotIndex = slot,
        carrierName = "CMCC",
        displayLabel = "card${slot + 1}",
        inferred = inferred,
    )

    // ── ① 纯函数：哪一格能拿去做卡槽过滤 ─────────────────────────────────

    @Test
    fun inferredSlotIsNotUsedForFiltering() {
        assertNull(
            "推断出来的卡不是真卡，不能拿去拦截 —— 那一格必须回「无法识别」",
            SimInfoHelper.slotForFilter(sim(slot = 1, inferred = true)),
        )
    }

    @Test
    fun realSubIdSlotIsStillUsedForFiltering() {
        assertEquals(
            "真 subId 识别出来的卡照旧参与过滤（单卡与广播带 subId 两条路都不受影响）",
            0,
            SimInfoHelper.slotForFilter(sim(slot = 0, inferred = false)),
        )
    }

    @Test
    fun unknownSimIsNull() {
        assertNull("没识别出 SIM 本来就是 null", SimInfoHelper.slotForFilter(null))
    }

    @Test
    fun inferredIsTheDefault() {
        // 存量调用点（getSimInfoBySubId / 策略 3 单卡）不传这个参数 ⇒ 必须是 false，
        // 否则单卡与真 subId 两条路会被误判成「推断」而失去卡槽过滤。
        val dflt = SimInfoHelper.SimInfo(
            subscriptionId = 1,
            slotIndex = 0,
            carrierName = "CMCC",
            displayLabel = "card1",
        )
        assertFalse("不传 inferred 时必须默认 false（= 识别，不是推断）", dflt.inferred)
        assertEquals(
            "默认构造的那一格照旧参与过滤",
            0,
            SimInfoHelper.slotForFilter(dflt),
        )
    }

    // ── ② 联动：推断那一格在 allowSim 里必须放行 ─────────────────────────

    @Test
    fun inferredCallPassesTheSlotFilter() {
        val filterSlot = 0 // 用户设「仅监听卡 1」
        val slotForFilter = SimInfoHelper.slotForFilter(sim(slot = 1, inferred = true))
        assertTrue(
            "推断成卡 2 而用户只监听卡 1 ⇒ 这一格必须放行，不能静默丢",
            SmsMonitorGate.allowSim(filterSlot, slotForFilter),
        )
    }

    @Test
    fun realOtherSlotIsStillBlocked() {
        val filterSlot = 0
        val slotForFilter = SimInfoHelper.slotForFilter(sim(slot = 1, inferred = false))
        assertFalse(
            "真 subId 说这通电话在卡 2、用户只监听卡 1 ⇒ 照旧拦截（这一档不能被 B9 顺手放掉）",
            SmsMonitorGate.allowSim(filterSlot, slotForFilter),
        )
    }

    // ── ③ 源码守卫：判据只有一个作者，且来电链真的用了它 ─────────────────

    @Test
    fun onlyStrategyFourMarksItsResultInferred() {
        val inferredTrue = helper.split("inferred = true").size - 1
        assertEquals(
            "只有策略 4（默认语音卡）那一支能置 inferred = true；第二处就是第二个作者",
            1,
            inferredTrue,
        )
        assertTrue(
            "策略 4 那一支必须显式带上 inferred = true",
            helper.contains("buildSimInfo(it, inferred = true)"),
        )
    }

    @Test
    fun phoneChainFiltersThroughSlotForFilter() {
        assertTrue(
            "来电链的卡槽过滤必须走 slotForFilter（推断那一格回 null ⇒ 放行）",
            receiver.contains("SmsMonitorGate.allowSim(configManager.getSmsSimFilterSlot(), slotForFilter)"),
        )
        assertFalse(
            "来电链不许再把 sim?.slotIndex 直接喂给 allowSim —— 那正是 B9 的病根",
            receiver.contains("SmsMonitorGate.allowSim(configManager.getSmsSimFilterSlot(), sim?.slotIndex)"),
        )
        assertTrue(
            "slotForFilter 必须来自 SimInfoHelper 那一处作者",
            receiver.contains("val slotForFilter = SimInfoHelper.slotForFilter(sim)"),
        )
    }

    @Test
    fun inferredStillShowsItsLabel() {
        // 推断那一格只是「没有权威性」，标签照旧显示 —— 用户至少看得到是哪张卡。
        assertTrue(
            "推断时仍要拿 displayLabel 显示（只是不参与拦截）",
            receiver.contains("val simInfo: String? = sim?.displayLabel"),
        )
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
