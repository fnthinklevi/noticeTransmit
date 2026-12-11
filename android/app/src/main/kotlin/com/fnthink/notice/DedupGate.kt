package com.fnthink.notice

import java.util.Collections
import java.util.LinkedHashSet

/**
 * 通知去重纯 Kotlin 核：不依赖任何 Android 框架类（`android.*` / `androidx.*`），也不持有 `Context`。
 *
 * 三块职责：
 * 1. 去重键构造：字段组成与顺序与历史实现逐字一致；
 * 2. 空正文丢弃判定：标题与正文同时为空 ⇒ 丢弃，该路径不写 key；
 * 3. 常驻通知去重表：记 key / 判重 / 移除，并按 [MAX_NOTIFIED_KEYS] 淘汰最旧条目。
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
    }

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

    /**
     * 记 key：先删后插以刷新表内顺序；超容量时按插入顺序淘汰最旧的一批。
     */
    fun markNotified(key: String) {
        keys.remove(key)
        keys.add(key)
        evictOverCapacity()
    }

    /** 通知被移除时 forget 对应 key。 */
    fun forget(key: String) {
        keys.remove(key)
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
            }
        }
    }
}
