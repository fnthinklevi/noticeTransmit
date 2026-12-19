package com.fnthink.notice

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * 幻念旁路唤醒（通知监听门铃）的纯判据：JVM 可测，不碰 Android。
 *
 * 三把配置键默认全关 / 全空 = fail-closed：开关关闭、包名为空、包名不符都不命中；
 * 关键词留空表示「该应用任意通知都算门铃（包名级）」。
 */
internal object FnthinkDoorbellPolicy {
    fun matches(
        enabled: Boolean,
        configuredPackage: String,
        postedPackage: String,
        keyword: String,
        title: String,
        content: String,
    ): Boolean {
        if (!enabled) return false
        if (configuredPackage.isBlank()) return false
        if (postedPackage != configuredPackage) return false
        if (keyword.isBlank()) return true
        return title.contains(keyword, ignoreCase = true) ||
            content.contains(keyword, ignoreCase = true)
    }
}

/**
 * 幻念旁路唤醒（通知监听门铃）的原生处理口。
 *
 * 命中门铃的通知只做两件事：交给 [FnthinkPresenceWake.enqueueRound] 叫醒一轮收货，
 * 再尝试把这条通知取消掉；不进转发 / 过滤 / 规则 / 去重 / 历史 / 投递任何一路。
 * 三把配置键与 Dart `FnthinkBypassWakeSettings` 同一组（原生读带 `flutter.` 前缀）。
 */
object FnthinkDoorbell {
    private const val TAG = "FnthinkDoorbell"
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"

    const val KEY_ENABLED = "flutter.fnthink.bypass_wake.enabled"
    const val KEY_PACKAGE = "flutter.fnthink.bypass_wake.package"
    const val KEY_KEYWORD = "flutter.fnthink.bypass_wake.keyword"

    fun handle(service: NotificationListenerService, sbn: StatusBarNotification): Boolean {
        // 自家通知不当门铃：门铃配置若误填自家包名会形成自激（通知→叫醒→自家通知）。
        if (sbn.packageName == service.packageName) return false

        val prefs = try {
            service.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        } catch (_: Exception) {
            return false
        }
        val enabled = try {
            prefs.getBoolean(KEY_ENABLED, false)
        } catch (_: Exception) {
            false
        }
        if (!enabled) return false

        val configuredPackage = try {
            prefs.getString(KEY_PACKAGE, "") ?: ""
        } catch (_: Exception) {
            ""
        }
        // 包名先过：不匹配立刻 false，不为其他应用的通知读 extras。
        if (configuredPackage.isBlank() || sbn.packageName != configuredPackage) return false

        val keyword = try {
            prefs.getString(KEY_KEYWORD, "") ?: ""
        } catch (_: Exception) {
            ""
        }

        val extras = sbn.notification?.extras
        val title = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val content = listOf(
            extras?.getCharSequence(Notification.EXTRA_TEXT),
            extras?.getCharSequence(Notification.EXTRA_BIG_TEXT),
            extras?.getCharSequence(Notification.EXTRA_SUB_TEXT),
        ).filterNotNull().joinToString("\n") { it.toString() }

        val matched = FnthinkDoorbellPolicy.matches(
            enabled = true,
            configuredPackage = configuredPackage,
            postedPackage = sbn.packageName,
            keyword = keyword,
            title = title,
            content = content,
        )
        if (!matched) return false

        val outcome = FnthinkPresenceWake.enqueueRound(service, "doorbell")
        FnthinkDiag.markDoorbell(service, outcome.wire)
        try {
            service.cancelNotification(sbn.key)
        } catch (_: Exception) {
            // 取消失败只留通知在栏里；命中与叫醒已经完成，不能因为 ROM 拒绝而回退吞掉。
        }
        // 日志隐私：只记包名与 enqueue 结果，不记标题 / 关键词 / 正文。
        Log.i(TAG, "doorbell matched pkg=${sbn.packageName} enqueue=${outcome == FnthinkWakeOutcome.ENQUEUED}")
        return true
    }
}
