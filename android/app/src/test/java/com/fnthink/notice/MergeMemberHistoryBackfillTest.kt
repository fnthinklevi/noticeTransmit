package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * R3 契约：聚合组 flush 前必须**幂等补写**成员历史行。
 *
 * 背景：`append` 把组写进持久化队列之后、成员那条历史广播发出之前进程被杀（或广播抛异常
 * 被 `sendBroadcast` 自己吞掉）⇒ 队列里还在、历史里没有：这条通知在历史页彻底消失，
 * `markMembersDelivered` 回传时也找不到行。
 *
 * 补写本身靠两侧**既有**的幂等性兜底，本文件不重复证明它们：
 *  - 原生 `HistoryCache.resolve` 对同 id 是就地更新，不会多出一行；
 *  - Dart `_saveRecordIfNew` 先查库，同 id 已存在就 ack 且不覆盖已有送达状态。
 *
 * 这里只锁住三件源码事实：
 *  1. `flushMergedGroup` 的**第一条语句**就是补写 —— 早于 `dispatchToChannels` 与
 *     `markMembersDelivered`（补写只负责把行找回来，送达终态仍由回传决定）；
 *  2. 补写按 `group.items` 逐条发，组 id 取 `mergedId()`（与 append 时同一个 id）；
 *  3. 补写走 Service 持有的 `webhookSender` 实例（通道配置已注入），不新建发送器。
 *
 * ⚠ 本文件是**静态源码断言**（读 .kt 源文本，不启动 Android 运行时）：flush 逻辑在
 *   Service 内，需要 Context 与真实发送器，仓库没有 Robolectric / mockk，写不出行为用例。
 */
class MergeMemberHistoryBackfillTest {

    private val root: String = run {
        val candidates = listOf("../..", "..", ".")
        candidates.firstOrNull { rel ->
            File("$rel/android/app/src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt").exists()
        } ?: throw IllegalStateException("未找到仓库根目录")
    }

    private val service: String = stripComments(
        File("$root/android/app/src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt").readText()
    )

    private fun functionBody(source: String, signature: String): String {
        val start = source.indexOf(signature)
        require(start >= 0) { "未找到函数签名: $signature" }
        val braceStart = source.indexOf('{', start)
        require(braceStart >= 0) { "函数无函数体: $signature" }
        var depth = 0
        var i = braceStart
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return source.substring(braceStart, i + 1)
                }
            }
            i++
        }
        throw IllegalStateException("函数体不闭合: $signature")
    }

    // ── 1. 补写必须是 flush 的第一条语句 ─────────────────────────────────

    @Test
    fun flushMergedGroup_backfillsBeforeDispatchAndMark() {
        val body = functionBody(service, "private fun flushMergedGroup(")
        val firstStatement = body.substringAfter('{').trim()
        assertTrue(
            "flushMergedGroup 的第一条语句必须是补写，实际是: ${firstStatement.take(80)}",
            firstStatement.startsWith("backfillMemberHistory(group)"),
        )
        val backfill = body.indexOf("backfillMemberHistory(group)")
        val dispatch = body.indexOf("dispatchToChannels(")
        val mark = body.indexOf("markMembersDelivered(")
        assertTrue("补写必须早于 dispatch", dispatch > backfill)
        assertTrue("补写必须早于 markMembersDelivered", mark > backfill)
    }

    // ── 2. 补写按成员逐条发，组 id 与 append 时一致 ───────────────────────

    @Test
    fun backfillMemberHistory_sendsEveryMemberWithMergedGroupId() {
        val body = functionBody(service, "private fun backfillMemberHistory(")
        assertTrue("必须遍历 group.items", body.contains("for (member in group.items)"))
        assertTrue("组 id 必须取 mergedId()（与 append 时同一个 id）", body.contains("group.mergedId()"))
        assertTrue(
            "补写必须逐成员发历史广播（不新增参数，保持与 append 时同一形状）",
            body.contains("""webhookSender.sendBroadcast(member, groupId, "merge")"""),
        )
    }

    // ── 3. 不许新建发送器（通道配置只注入在 Service 持有的实例上） ──────────

    @Test
    fun backfillMemberHistory_usesInjectedSender() {
        val body = functionBody(service, "private fun backfillMemberHistory(")
        assertTrue("必须用注入的 webhookSender", body.contains("webhookSender.sendBroadcast("))
        assertTrue("不许新建 WebhookSender（通道配置会为空）", !body.contains("WebhookSender("))
    }
}
