package com.fnthink.notice

import android.content.Context
import android.util.Log
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager

/**
 * T197 片1：解锁 / 亮屏 / 网络恢复时补一轮收货。
 *
 * 触发源只决定"现在可以问一次"，真正取货仍是 [FnthinkPresenceWorker] 那一条路：
 * 服务活着时它起一颗只活一轮的引擎；进程不在时 WorkManager 也能把它拉起来。
 * 不在这里另拼 poll —— 那就等于给同一个协议找第二个作者。
 *
 * 止损：同一进程 5 秒内只排一次（亮屏 + USER_PRESENT + 网络恢复经常连着来）。
 * 接收开关读不到一律按关处理：这个开关的语义是"用户同意过走中转"，兜底成开会替用户同意。
 */
object FnthinkPresenceWake {
    private const val TAG = "FnthinkPresenceWake"
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"

    /** 与 `FnthinkPresenceAlarm.receiveEnabled()` / Dart `FnthinkSettings.keyReceiveEnabled` 同一把开关。 */
    const val KEY_RECEIVE_ENABLED = "flutter.fnthink.receive_enabled"

    @Volatile
    private var lastEnqueueAt: Long = 0L

    fun receiveEnabled(context: Context): Boolean = try {
        context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_RECEIVE_ENABLED, false)
    } catch (e: Exception) {
        false
    }

    /** 只给测试与日志用：这一发该不该排。 */
    internal fun shouldWake(
        receiveEnabled: Boolean,
        lastEnqueueAtMs: Long,
        nowMs: Long,
    ): Boolean = FnthinkPresenceWakePolicy.shouldWake(
        receiveEnabled = receiveEnabled,
        lastEnqueueAtMs = lastEnqueueAtMs,
        nowMs = nowMs,
    )

    /**
     * 排一轮叫醒并把结果细分给调用方（门铃诊断账用）：
     * 开关关着 / 5 秒窗口内 / WorkManager 排队失败 / 真的排上，四种原因不再压成一个布尔。
     */
    fun enqueueRound(context: Context, reason: String): FnthinkWakeOutcome {
        val now = System.currentTimeMillis()
        val outcome = FnthinkPresenceWakePolicy.outcome(
            receiveEnabled = receiveEnabled(context),
            lastEnqueueAtMs = lastEnqueueAt,
            nowMs = now,
        )
        if (outcome != FnthinkWakeOutcome.ENQUEUED) {
            Log.d(TAG, "skip trigger=$reason (${outcome.wire})")
            return outcome
        }
        return try {
            WorkManager.getInstance(context).enqueueUniqueWork(
                FnthinkPresenceWorker.UNIQUE_WORK,
                ExistingWorkPolicy.KEEP,
                OneTimeWorkRequestBuilder<FnthinkPresenceWorker>().build(),
            )
            lastEnqueueAt = now
            Log.d(TAG, "enqueue trigger=$reason")
            FnthinkWakeOutcome.ENQUEUED
        } catch (e: Exception) {
            // 排不上必须留话；下一颗闹钟仍会到点，不能把这一发报成成功。
            Log.e(TAG, "enqueue failed trigger=$reason", e)
            FnthinkWakeOutcome.FAILED
        }
    }
}

/** 叫醒排队的细分结果；`wire` 是落进诊断账的稳定字符串（Dart 侧映射成界面文案）。 */
enum class FnthinkWakeOutcome(val wire: String) {
    ENQUEUED("enqueued"),
    RECEIVE_OFF("receive_off"),
    THROTTLED("throttled"),
    FAILED("enqueue_failed"),
}

/** 纯判据：开关 + 5 秒节流。JVM 可测，不碰 WorkManager。 */
internal object FnthinkPresenceWakePolicy {
    const val THROTTLE_MS = 5_000L

    fun shouldWake(
        receiveEnabled: Boolean,
        lastEnqueueAtMs: Long,
        nowMs: Long,
    ): Boolean = outcome(receiveEnabled, lastEnqueueAtMs, nowMs) == FnthinkWakeOutcome.ENQUEUED

    /** 细分结果：接收总开关关着优先于节流；只有"会真正排队"时才返回 [FnthinkWakeOutcome.ENQUEUED]。 */
    fun outcome(
        receiveEnabled: Boolean,
        lastEnqueueAtMs: Long,
        nowMs: Long,
    ): FnthinkWakeOutcome {
        if (!receiveEnabled) return FnthinkWakeOutcome.RECEIVE_OFF
        if (lastEnqueueAtMs <= 0L) return FnthinkWakeOutcome.ENQUEUED
        return if (nowMs - lastEnqueueAtMs >= THROTTLE_MS) {
            FnthinkWakeOutcome.ENQUEUED
        } else {
            FnthinkWakeOutcome.THROTTLED
        }
    }
}
