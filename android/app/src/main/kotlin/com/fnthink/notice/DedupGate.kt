package com.fnthink.notice

import java.util.Collections
import java.util.LinkedHashSet

/**
 * 通知去重纯 Kotlin 核：不依赖任何 Android 框架类（`android.*` / `androidx.*`），也不持有 `Context`。
 *
 * 四块职责：
 * 1. 去重键构造：字段组成与顺序与历史实现逐字一致；
 * 2. 空正文丢弃判定：标题与正文同时为空 ⇒ 丢弃，该路径不写 key；
 * 3. 常驻通知判定（[isPersistentFlags]）与内容指纹构造（[buildFingerprint]）；
 * 4. 常驻通知去重表：记 key + 内容指纹 / 判同 key 同内容 / 移除，并按
 *    [MAX_NOTIFIED_KEYS] 淘汰最旧条目。
 *
 * 2026-12-19 补：旧表只记 key，同一个常驻通知被系统原地刷新（postTime 变了、
 * 标题正文一字未变）会被 `isOngoing && contains(key)` 拦掉，看似没问题；但小米蓝牙
 * 耳机卡片（`com.xiaomi.bluetooth`，flags 只有 `SHOW_LIGHTS`，渠道 MIN）并不带任何
 * 常驻 flag，旧判据完全放行 ⇒ 每次刷新都当成新消息转发。现在按「常驻/低干扰通知 +
 * 同 key 同内容指纹」判重，内容变了仍放行（电量变化等更新要通知）。
 *
 * 去重表由调用方注入（默认自建一枚线程安全的 [LinkedHashSet]），顺序即插入顺序，
 * 与历史 `notifiedKeys` 的淘汰口径一致。
 */
class DedupGate(
    private val keys: MutableSet<String> =
        Collections.synchronizedSet(LinkedHashSet<String>()),
) {
    companion object {
        /** 常驻通知去重表容量（与历史实现一致）。 */
        const val MAX_NOTIFIED_KEYS = 200

        /** 超容量时一次回淘汰的批大小（与历史实现一致）。 */
        const val EVICT_BATCH = 50

        // 与 android.app.Notification 的 flag 位一致（纯 Kotlin 核不依赖 Android 框架类）。
        const val FLAG_ONGOING_EVENT = 0x00000002
        const val FLAG_ONLY_ALERT_ONCE = 0x00000008
        const val FLAG_NO_CLEAR = 0x00000020
        const val FLAG_FOREGROUND_SERVICE = 0x00000040

        /**
         * 是否属于「常驻 / 静默刷新」类通知：
         * ONGOING / NO_CLEAR / FOREGROUND_SERVICE / ONLY_ALERT_ONCE 任一命中。
         * 注意：部分系统通知（如小米蓝牙耳机电量卡片）一个常驻 flag 都不带，调用方还要
         * 叠加低重要性渠道（`NotificationManager.IMPORTANCE_MIN..LOW`）一起判定。
         */
        fun isPersistentFlags(flags: Int): Boolean =
            (flags and (FLAG_ONGOING_EVENT or FLAG_ONLY_ALERT_ONCE or FLAG_NO_CLEAR or FLAG_FOREGROUND_SERVICE)) != 0
    }

    /** key → 最近一次已放行的可见内容指纹（标题/正文/副标题）。 */
    private val fingerprints: MutableMap<String, String> =
        Collections.synchronizedMap(LinkedHashMap())

    /**
     * 构造去重键。字段顺序：包名 → tag → 通知 id。
     * - tag 为空：`包名:通知id`
     * - tag 非空：`包名:tag:通知id`
     */
    fun buildKey(packageName: String, tag: String?, notificationId: Int): String =
        if (tag.isNullOrEmpty()) {
            "$packageName:$notificationId"
        } else {
            "$packageName:$tag:$notificationId"
        }

    /**
     * 空正文丢弃判定：标题与正文同时为空。命中时调用方必须直接返回，**不得写 key**。
     */
    fun isEmptyContent(title: String, content: String): Boolean =
        title.isEmpty() && content.isEmpty()

    /** 该 key 是否已记过（常驻通知判重）。 */
    fun contains(key: String): Boolean = keys.contains(key)

    /** 构造常驻通知的可见内容指纹：标题 + 正文 + 副标题，用 NUL 分隔避免串位碰撞。 */
    fun buildFingerprint(title: String, content: String, subText: String = ""): String =
        "$title\u0000$content\u0000$subText"

    /** 同 key 且可见内容指纹未变 ⇒ 这次刷新不重复转发。 */
    fun isUnchanged(key: String, fingerprint: String): Boolean =
        keys.contains(key) && fingerprints[key] == fingerprint

    /**
     * 记 key 与内容指纹：先删后插以刷新表内顺序；超容量时按插入顺序淘汰最旧的一批。
     * 不传 fingerprint 的旧调用只记 key（指纹为空），供旧单测/兼容路径使用。
     */
    fun markNotified(key: String, fingerprint: String = "") {
        keys.remove(key)
        keys.add(key)
        fingerprints[key] = fingerprint
        evictOverCapacity()
    }

    /** 通知被移除时 forget 对应 key（同时清掉指纹，下次同 key 重新放行）。 */
    fun forget(key: String) {
        keys.remove(key)
        fingerprints.remove(key)
    }

    /**
     * 容量淘汰：超过 [MAX_NOTIFIED_KEYS] 时按插入顺序删最旧的一批。
     * 淘汰条数与历史实现一致：超出量 + [EVICT_BATCH] 条，从表首（最旧）开始删。
     */
    private fun evictOverCapacity() {
        if (keys.size <= MAX_NOTIFIED_KEYS) return
        synchronized(keys) {
            val toRemove = keys.size - MAX_NOTIFIED_KEYS + EVICT_BATCH
            val list = ArrayList(keys)
            for (i in 0 until toRemove) {
                keys.remove(list[i])
                fingerprints.remove(list[i])
            }
        }
    }
}
