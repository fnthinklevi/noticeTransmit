package com.fnthink.notice

/**
 * 监听绑定态对账（纯逻辑，JVM 可测）。
 *
 * **背景（B67）**：Flyme 12.7（MEIZU 21 / Android 16）上，撤销与重新授予通知使用权
 * **两个方向都不触发** `onListenerConnected()` / `onListenerDisconnected()` ——
 * 系统侧明确打了 `Disallowing notification listener … (userSet: true)` 与
 * `unbindService is called`，应用侧一条日志都没有。真机两条撤销路径都验过：
 * adb `cmd notification disallow_listener` 与 ROM 设置页手动关闭，结论一致。
 *
 * 后果是三件事同时失效：常驻通知仍写「正在监听通知」、重绑退避从不发起、
 * 两个补扫入口（`recoverMissedNotifications` / `recoverPendingColdStartScan`）从不跑
 * —— 撤销期间的通知静默漏读，而且界面上没有任何提示。
 *
 * **解法**：不再把框架回调当唯一作者，在心跳里主动现读一次绑定态并与标志对账。
 * 读数取两枚，缺一不可：
 * - `granted`：`Settings.Secure` 的 `enabled_notification_listeners` 里还有没有本应用
 *   —— 回答「授权还在不在」；
 * - `bound`：`activeNotifications` 这次读不读得到 —— 回答「绑定真的活着没有」。
 *
 * 只读 `granted` 会在「授权在、绑定死了」时漏判；只读 `bound` 则分不清「绑定暂时
 * 没就绪」与「授权已被撤」，而后者**不需要**防抖。
 *
 * ⚠ 与 [RecoveryWatermark] / [RebindBackoff] 的分工：那两枚管的是「漏了多久、
 * 隔多久再试」，这里管的是「此刻到底连没连上」。本对象不做任何 IO，也不碰时间。
 */
internal object ListenerBindingReconciler {

    /**
     * `granted && !bound` 这一种读数要连续几次才落判失联。
     *
     * 只有这一种读数**可能瞬时**：刚重新授权的那几秒，系统已经允许了但绑定还没建
     * 起来。`!granted`（授权被撤）与 `granted && bound`（快照读得到）都是确定读数，
     * 当场落判 —— 防抖只加在真正会误判的那一格上，否则一次撤销要多静默一个心跳周期。
     */
    const val REQUIRED_AMBIGUOUS_HITS = 2

    /** 一次对账的读数。 */
    internal data class Reading(
        /** `Settings.Secure` 的 `enabled_notification_listeners` 里还有本应用 */
        val granted: Boolean,
        /** `activeNotifications` 这次读得到（不抛异常且非 null） */
        val bound: Boolean,
    ) {
        /** 绑定真的活着 = 授权在 **且** 快照读得到。 */
        val alive: Boolean get() = granted && bound

        /** 「授权在但绑定没起来」—— 唯一可能瞬时的那一格。 */
        val ambiguous: Boolean get() = granted && !bound
    }

    /** 对账结论：只有两种「要动手」的情况，其余一律不动。 */
    internal enum class Verdict {
        /** 读数与标志一致，或者还在防抖期 —— 什么都不做。 */
        NONE,

        /** 读数说活着、标志却说断了 ⇒ 按 `onListenerConnected` 走（置位 + 撤退避 + 两个补扫）。 */
        RECOVER,

        /** 读数说断了、标志却说活着 ⇒ 按 `onListenerDisconnected` 走（记下界 + 切警告 + 发起重绑）。 */
        LOSE,
    }

    /**
     * @param reading 这一次现读的读数
     * @param flagConnected 当前 `listenerConnected` 标志
     * @param ambiguousStreak 此前已经连续几次落在「授权在但绑定没起来」上
     * @return 结论 + 续给下一次的连续计数
     */
    fun judge(reading: Reading, flagConnected: Boolean, ambiguousStreak: Int): Outcome {
        val alive = reading.alive
        // 读数与标志一致：没有账要算，计数清零
        if (alive == flagConnected) return Outcome(Verdict.NONE, 0)
        // 快照读得到 = 绑定真的活着，标志却还说断了：当场按恢复走
        if (alive) return Outcome(Verdict.RECOVER, 0)
        // 授权已被撤：确定读数，当场按失联走
        if (!reading.granted) return Outcome(Verdict.LOSE, 0)
        // 剩下的只有 granted && !bound：可能只是重绑中，连续 REQUIRED 次才落判
        val next = ambiguousStreak + 1
        return if (next >= REQUIRED_AMBIGUOUS_HITS) {
            Outcome(Verdict.LOSE, 0)
        } else {
            Outcome(Verdict.NONE, next)
        }
    }

    /** [judge] 的结论 + 续给下一次的连续计数。 */
    internal data class Outcome(
        val verdict: Verdict,
        val ambiguousStreak: Int,
    )
}
