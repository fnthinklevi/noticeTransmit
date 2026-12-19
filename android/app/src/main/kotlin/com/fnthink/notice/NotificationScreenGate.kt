package com.fnthink.notice

import android.app.KeyguardManager
import android.content.Context
import android.os.PowerManager

/**
 * 1.9「亮屏时不转发通知」的唯一判据。
 *
 * ⚠ 口径（维护者 2026-12-19 明确）：这里的亮屏指**解锁且亮屏**。
 * 锁屏状态下的亮屏（来电/短信唤醒、AOD 退出后的锁屏界面）不算亮屏 ——
 * 只判 `PowerManager.isInteractive` 会把「锁屏亮着」误当成「用户正在用手机」，
 * 导致锁屏时普通通知被静默吞掉。必须同时满足：
 *   - 屏幕交互中：`isInteractive == true`
 *   - 且未锁屏：`KeyguardManager.isKeyguardLocked == false`（含滑动锁在内的锁屏都算锁着）
 *
 * 另外 `KeyguardManager` / `PowerManager` 任一取不到时按“没解锁”处理（返回 false），
 * 宁可按原样转发，也不在系统服务异常时静默丢通知。
 *
 * ⚠ 命中本闸门只表示**不转发**，不等于丢弃：通知仍要读取并写入历史，
 * 各启用通道记「未推送」+ 原因「亮屏」（见 NotificationMonitorService.recordScreenOnNotForwarded）。
 */
object NotificationScreenGate {
    /**
     * 纯判据（可直接单测）：开关打开 + 屏幕亮 + 未锁屏 ⇒ 跳过转发。
     * 锁屏亮屏（keyguardLocked=true）必须返回 false。
     */
    fun shouldSkipNotification(
        skipEnabled: Boolean,
        screenOn: Boolean,
        keyguardLocked: Boolean,
    ): Boolean = skipEnabled && screenOn && !keyguardLocked

    /** 读取当前「解锁且亮屏」状态；系统服务不可用时保守返回 false。 */
    fun isUnlockedAndScreenOn(context: Context): Boolean {
        val power = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            ?: return false
        if (!power.isInteractive) return false
        val keyguard = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            ?: return false
        return !keyguard.isKeyguardLocked
    }

    /** 通知入口用的组合判据：开关开着且当前「解锁且亮屏」才跳过。 */
    fun shouldSkipNotification(skipEnabled: Boolean, context: Context): Boolean =
        skipEnabled && isUnlockedAndScreenOn(context)
}
