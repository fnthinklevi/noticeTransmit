package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B6：重试队列**丢掉**条目时必须给历史格一个终态说法（webhook 队列 + 邮件队列）。
 *
 * 病灶：入队成功那一刻原生把该记录的回传改判成 QUEUED（"已转入自动重试"），而 `purge`
 * （超重放预算 / 超 24h）与 `applyCap`（挤出最旧）会把条目**直接丢掉**。丢掉 ≠ 终态 ——
 * 那一格停在 `queued`，要等 Dart 侧 30 分钟超时清扫才变 `failed(no-receipt)`；而清扫只在
 * 启动 / 回前台跑，用户一直不开应用就一直看着一条"在途"。
 *
 * 为什么不能无条件回传失败：手动补推成功的记录其队列条目**可能还在队列里**（补推不清队列），
 * 无条件覆盖会把一条已经送达的格子改回失败 —— 那比停在 `queued` 更坏。所以这一发走
 * [DeliveryNotifier.STATUS_DROPPED] 这个**条件回传**状态词，Dart 侧只在那一格仍未终态时
 * 才写（见 `lib/services/notification_service.dart` 的 `onlyIfUnsettled`）。
 *
 * ⚠ 与 `QueueNoSilentDropContractTest` 同族：**静态源码断言** + 纯逻辑，改生产代码结构时
 * 必须同步更新本文件。断言一律先 `stripComments` —— 否则"解释为什么不再这么做"的那句注释
 * 会把自己的守卫打红（本仓踩过）。
 */
class RetryQueueDropContractTest {

    private fun src(rel: String): String =
        stripComments(File(SRC + rel).readText(Charsets.UTF_8))

    private val retry = src("RetryQueue.kt")
    private val email = src("EmailRetryQueue.kt")
    private val notifier = src("DeliveryNotifier.kt")

    /** 取函数体（大括号字符配平，不识别字符串里的大括号 —— 与同类守卫同样局限）。 */
    private fun functionBody(source: String, signature: String): String {
        val at = source.indexOf(signature)
        assertTrue("未找到 $signature（源码结构可能已变，需同步更新本测试）", at >= 0)
        val start = source.indexOf('{', at)
        assertTrue("$signature 没有函数体", start >= 0)
        var depth = 0
        var i = start
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) break
                }
            }
            i++
        }
        return source.substring(start, i + 1)
    }

    private fun stripComments(s: String): String =
        s.replace(Regex("(?s)/\\*.*?\\*/"), "")
            .lines()
            .filterNot { it.trimStart().startsWith("//") }
            .joinToString("\n")

    // ── ① 那个状态词只有一处作者，且不与真失败混用 ─────────────────────────

    @Test
    fun droppedStatusWordHasASingleAuthor() {
        assertTrue(
            "DROPPED 必须是 DeliveryNotifier 的具名常量，不能在两个队列里各写一个字面量",
            notifier.contains("const val STATUS_DROPPED = \"DROPPED\""),
        )
        for (file in listOf(retry, email)) {
            assertFalse(
                "队列里不许直接写 \"DROPPED\" 字面量 —— 第二处就是第二个作者",
                file.contains("\"DROPPED\""),
            )
        }
    }

    @Test
    fun droppedIsNotReportedAsARealSendFailure() {
        for (file in listOf(retry, email)) {
            val body = functionBody(file, "private fun notifyDropped(")
            assertTrue(
                "回传必须走 STATUS_DROPPED（条件回传），不是 BIZ_FAIL（无条件覆盖）",
                body.contains("status = DeliveryNotifier.STATUS_DROPPED"),
            )
            assertFalse(
                "notifyDropped 里不许出现 BIZ_FAIL —— 无条件回传失败会把已送达的格子改回失败",
                body.contains("BIZ_FAIL"),
            )
        }
    }

    @Test
    fun droppedItemsWithoutRecordIdAreSkipped() {
        for (file in listOf(retry, email)) {
            val body = functionBody(file, "private fun notifyDropped(")
            assertTrue(
                "recordId 为空的条目没有落点，必须跳过（否则回传打在空 id 上）",
                body.contains("if (item.recordId.isEmpty()) continue"),
            )
        }
    }

    // ── ② 两条队列的四个丢弃点都必须接上回传 ───────────────────────────────

    @Test
    fun webhookEnqueueReportsEveryCappedOutItem() {
        val body = functionBody(retry, "fun enqueue(")
        assertTrue(
            "上限挤出的条目必须逐条回传终态（否则那一格停在 QUEUED 等 30 分钟清扫）",
            body.contains("notifyDropped(context, dropped, I18n.msg(\"err.retryQueueDroppedCap\"))"),
        )
    }

    @Test
    fun webhookReplayReportsEveryPurgedItem() {
        val body = functionBody(retry, "fun replayIfEligible()")
        assertTrue(
            "超预算 / 超 24h 被丢掉的条目必须逐条回传终态",
            body.contains("notifyDropped(context, purgedDropped, I18n.msg(\"err.retryQueueDroppedStale\"))"),
        )
    }

    @Test
    fun emailEnqueueReportsEveryCappedOutItem() {
        val body = functionBody(email, "fun enqueue(")
        assertTrue(
            "邮件队列与 webhook 队列同一条纪律：上限挤出的必须回传终态",
            body.contains("notifyDropped(context, dropped, I18n.msg(\"err.retryQueueDroppedCap\"))"),
        )
    }

    @Test
    fun emailReplayReportsEveryPurgedItem() {
        val body = functionBody(email, "fun replayIfEligible()")
        assertTrue(
            "邮件队列清扫丢掉的必须回传终态",
            body.contains("notifyDropped(context, purgedDropped, I18n.msg(\"err.retryQueueDroppedStale\"))"),
        )
    }

    @Test
    fun bothQueuesStillWriteBackTheKeptSide() {
        // 只接 dropped 不接 kept = 把留下的那批写丢（整队列消失）。
        assertTrue(
            "webhook 队列写盘必须写 kept 那一半",
            functionBody(retry, "fun enqueue(")
                .contains("RetryQueueLogic.toJson(capped.kept)"),
        )
        assertTrue(
            "邮件队列写盘必须写 kept 那一半",
            functionBody(email, "fun enqueue(")
                .contains("EmailRetryQueueLogic.toJson(capped.kept)"),
        )
    }

    // ── ③ 两句理由两种语言都得有 ──────────────────────────────────────────

    @Test
    fun droppedReasonsHaveBothLocales() {
        for (key in listOf("err.retryQueueDroppedCap", "err.retryQueueDroppedStale")) {
            val zh = I18n.msg(key)
            I18n.setLocale("en")
            val en: String
            try {
                en = I18n.msg(key)
            } finally {
                I18n.setLocale("zh")
            }
            assertEquals("locale 要还原（全局那一份别的用例也在用）", "zh", I18n.getLocale())
            assertNotEquals("键不存在时 msg 回键本身 —— $key 中文那半没登记", key, zh)
            assertNotEquals("键不存在时 msg 回键本身 —— $key 英文那半没登记", key, en)
            assertNotEquals("两句必须真的不同（只写中文，英文用户读到的是中文）", zh, en)
        }
    }

    // ── ④ 邮件队列的纯算术（与 webhook 队列同形状）─────────────────────────

    private fun mail(id: String, attempts: Int = 0, createdAt: Long = 0L) = EmailRetryItem(
        id = id,
        configId = "cfg",
        subject = "s",
        body = "b",
        recordId = "rec_$id",
        attempts = attempts,
        nextAttemptAt = 0L,
        createdAt = createdAt,
    )

    @Test
    fun emailPurgeWithDroppedSplitsKeptAndDropped() {
        val now = 100L
        val items = listOf(
            mail("fresh", attempts = 0, createdAt = now),
            mail("exhausted", attempts = EmailRetryQueueLogic.MAX_ATTEMPTS, createdAt = now),
            mail("expired", attempts = 0, createdAt = now - EmailRetryQueueLogic.MAX_AGE_MS - 1),
        )
        val out = EmailRetryQueueLogic.purgeWithDropped(items, now)
        assertEquals(listOf("fresh"), out.kept.map { it.id })
        assertEquals(
            "丢掉的那几条必须交回去（否则调用方没法给它们回传终态）",
            listOf("exhausted", "expired"),
            out.dropped.map { it.id },
        )
    }

    @Test
    fun emailPurgeDelegatesToTheDroppedVariant() {
        val now = 100L
        val items = listOf(mail("a"), mail("b", attempts = EmailRetryQueueLogic.MAX_ATTEMPTS))
        assertEquals(
            "purge 必须与 purgeWithDropped.kept 逐条一致 —— 两份算术就是漂开的开始",
            EmailRetryQueueLogic.purgeWithDropped(items, now).kept,
            EmailRetryQueueLogic.purge(items, now),
        )
    }

    @Test
    fun emailApplyCapWithDroppedKeepsNewestAndReportsTheRest() {
        val items = (1..EmailRetryQueueLogic.MAX_RECORDS + 3).map {
            mail("id$it", createdAt = it.toLong())
        }
        val out = EmailRetryQueueLogic.applyCapWithDropped(items)
        assertEquals(EmailRetryQueueLogic.MAX_RECORDS, out.kept.size)
        assertEquals("保留最新的那一条", "id${EmailRetryQueueLogic.MAX_RECORDS + 3}", out.kept.first().id)
        assertEquals(
            "挤掉最早的三条（顺序按 createdAt 降序排出来，这里不钉那个次序）",
            listOf("id1", "id2", "id3"),
            out.dropped.map { it.id }.sorted(),
        )
        assertEquals(
            "applyCap 必须与 applyCapWithDropped.kept 逐条一致",
            out.kept,
            EmailRetryQueueLogic.applyCap(items),
        )
    }

    @Test
    fun emailApplyCapWithDroppedIsANoopUnderTheLimit() {
        val items = listOf(mail("a"), mail("b"))
        val out = EmailRetryQueueLogic.applyCapWithDropped(items)
        assertEquals("没超限就不该动任何东西", items, out.kept)
        assertTrue("没超限就没有丢掉的", out.dropped.isEmpty())
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
