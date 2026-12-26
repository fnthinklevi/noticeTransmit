package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * T220 片2：送达取证（`attempts` / `elapsedMs`）的**跨三处接线**守卫。
 *
 * 这三处的失效都是静默的：原生不写 ⇒ 界面显示"没报"；写成不同键名 ⇒ 那条路径永远 0；
 * 广播与持久化队列只补一边 ⇒ 同一条通知"实时"与"补拉"给出两套读数。所以钉三件事：
 *  - 原生只在**真的发过请求**的那条路上打这两枚数（早退那两条不许打：一个请求都没发）；
 *  - 两条回传路径（广播 extra 与 `DeliveryResultStore`）用同一组键名；
 *  - Dart 的两个读口（实时 `onDeliveryResult`、补拉 `drainDeliveryResults`）读同一对键。
 */
class DeliveryTelemetrySourceGuardTest {

    private val network: String by lazy {
        stripComments(File(SRC + "NetworkClient.kt").readText(Charsets.UTF_8))
    }
    private val notifier: String by lazy {
        stripComments(File(SRC + "DeliveryNotifier.kt").readText(Charsets.UTF_8))
    }
    private val store: String by lazy {
        stripComments(File(SRC + "DeliveryResultStore.kt").readText(Charsets.UTF_8))
    }
    private val activity: String by lazy {
        stripComments(File(SRC + "MainActivity.kt").readText(Charsets.UTF_8))
    }
    private val service: String by lazy {
        repoFile("lib/services/notification_service.dart").readText(Charsets.UTF_8)
    }
    private val mainPage: String by lazy {
        repoFile("lib/pages/main_page.dart").readText(Charsets.UTF_8)
    }

    @Test
    fun networkClientStampsEveryTerminalResultThatActuallySent() {
        // 成功 / 已受理(202) / 不可重试 / 重试耗尽 —— 四个终点各打一次；早退那两条
        // （未激活、推送暂停）不该打：它们一个请求都没发，attempts 必须是 0（未知）而不是 1。
        assertEquals(
            "打戳的点必须是「真发过请求」的四个终点（202/QUEUED 也是一次真请求）",
            4,
            // 只数调用点：定义那一行是 `.withTelemetry(` 换行后接参数，不会命中这个模式。
            Regex("""\.withTelemetry\(startedAtMs""").findAll(network).count(),
        )
        assertTrue(
            "戳必须写在这两格上（Dart 侧按这两枚读）",
            network.contains("attempts = attemptCount") &&
                network.contains("elapsedMs = "),
        )
    }

    @Test
    fun bothNativeResultPathsCarryTheSameKeyPair() {
        assertTrue(
            "广播必须带 attempts/elapsed_ms",
            notifier.contains("putExtra(\"attempts\"") &&
                notifier.contains("putExtra(\"elapsed_ms\""),
        )
        assertTrue(
            "持久化队列也必须带（只补一边 ⇒ 实时与补拉两套读数）",
            notifier.contains("result.attempts") && notifier.contains("result.elapsedMs"),
        )
        assertTrue(
            "队列落盘用同名键",
            store.contains("put(\"attempts\"") && store.contains("put(\"elapsedMs\""),
        )
        assertTrue(
            "队列出队也要交出去（少这一行 ⇒ 补拉那一路永远 0）",
            store.contains("\"attempts\" to") && store.contains("\"elapsedMs\" to"),
        )
        assertTrue(
            "Activity 读广播 extra 时必须映射回同名键",
            activity.contains("getIntExtra(\"attempts\"") &&
                activity.contains("getIntExtra(\"elapsed_ms\""),
        )
    }

    @Test
    fun bothDartReadersReadTheSameKeyPair() {
        // 两个读口：补拉（notification_service）与实时（main_page）。键名逐字为
        // attempts / elapsedMs —— 与原生出队 map 的那两枚是同一对。
        for (source in listOf(service, mainPage)) {
            assertTrue(
                "两条 Dart 读口都要读 attempts/elapsedMs（少一边 ⇒ 一半的送达没有取证）",
                source.contains("['attempts']") && source.contains("['elapsedMs']"),
            )
        }
        assertTrue(
            "写口必须把这两枚落进送达格",
            service.contains("'attempts': tried") && service.contains("'elapsedMs': spent"),
        )
    }

    @Test
    fun channelIdTravelsFromSenderThroughBothNativeResultPathsToDart() {
        // v32：同类型多条通道（如两个通用 Webhook）的失败摘要要各归各的，不能共用族级 tag。
        // 这条链任何一环漏传，表现都是"失败又记回同族所有通道身上"。
        assertTrue(
            "广播必须带 channel_id",
            notifier.contains("""putExtra("channel_id", channelId)"""),
        )
        assertTrue(
            "持久化兜底同样要带（命令式参数列表末尾别掉）",
            notifier.contains("DeliveryResultStore.push(") &&
                notifier.contains("channelId,"),
        )
        assertTrue(
            "队列落盘/出队字段成对",
            store.contains("""put("channelId", channelId)""") &&
                store.contains(""""channelId" to item.optString("channelId")"""),
        )
        assertTrue(
            "队列去重必须带上 channelId：同通知两条同类型通道的结果不能互相覆盖",
            store.contains("""item.optString("channelId") == channelId"""),
        )
        assertTrue(
            "Activity 读广播 extra 时必须映射回 channelId",
            activity.contains("""getStringExtra("channel_id")"""),
        )
        for (source in listOf(service, mainPage)) {
            assertTrue(
                "Dart 两条读口都要读 channelId",
                source.contains("['channelId']"),
            )
        }
        assertTrue(
            "写口必须把 channelId 落进送达日志",
            service.contains("channelId: channelId,") &&
                service.contains("String channelId = '',"),
        )
        val db = stripComments(repoFile("lib/database/database_helper.dart").readText(Charsets.UTF_8))
        assertTrue(
            "webhook_delivery_log 建表/迁移/SELECT/insert 四处都要有 channel_id",
            db.contains("channel_id TEXT NOT NULL DEFAULT ''") &&
                db.contains("'channel_id': channelId") &&
                db.contains("SELECT tag, channel_id, status") &&
                db.contains("if (oldVersion < 32)"),
        )
        val summary = stripComments(
            repoFile("lib/services/channel_failure_summary.dart").readText(Charsets.UTF_8),
        )
        assertTrue(
            "摘要按 tag+channel_id 分账，无 id 旧行才用族键",
            summary.contains("channelFailureKey(tag, channelId)"),
        )
    }

    @Test
    fun everyNativeChannelSenderPassesItsOwnChannelId() {
        fun kt(name: String) = stripComments(File(SRC + name).readText(Charsets.UTF_8))
        val webhook = kt("WebhookSender.kt")
        assertEquals(
            "WebhookSender 三条终态出口（异常/参数缺失/正常回执）都要带 cfg.id",
            3,
            Regex("""notifyDeliveryResult\(info\.id, cfg\.type, \w+, cfg\.url, cfg\.id, viaBackup\)""")
                .findAll(webhook).count(),
        )
        assertTrue(
            "WebhookSender 直接发送也要把通道 id 交给重试队列",
            webhook.contains("channelId = cfg.id,"),
        )
        assertTrue(
            "AppChannelSender 回传助手要把通道 id 透给 DeliveryNotifier",
            kt("AppChannelSender.kt").contains("channelId = channelId,"),
        )
        val retry = kt("RetryQueue.kt")
        assertTrue(
            "重试队列条目带 channelId（缺省回落 appChannelId），重放成功/丢弃都回传它",
            retry.contains("""put("channelId", item.channelId)""") &&
                retry.contains("channelId = item.channelId.ifEmpty { item.appChannelId }"),
        )
        val fanout = kt("ChannelFanout.kt")
        assertTrue(
            "ChannelFanout 四族真实发送都带各自通道 id",
            fanout.contains("channelId = cfg.id") &&
                fanout.contains("channelId = config.id"),
        )
        val emailRetry = kt("EmailRetryQueue.kt")
        assertEquals(
            "邮件重试丢弃/通道移除/重放成功三条回传都要带 item.configId",
            3,
            Regex("""channelId = item\.configId""").findAll(emailRetry).count(),
        )
        val poller = kt("FnthinkReceiptPoller.kt")
        assertTrue(
            "202 回执轮询条目保存并回传 channelId",
            poller.contains("""put("channelId", channelId)""") &&
                poller.contains("channelId = entry.channelId,"),
        )
        val merge = kt("MergePushManager.kt")
        assertTrue(
            "聚合成员回写保留真实通道 id",
            merge.contains("channelId = outcome.channelId"),
        )
        val report = kt("ChannelDispatchReport.kt")
        assertTrue(
            "聚合结果结构带 channelId，且兜底可从目标 key 还原",
            report.contains("val channelId: String = \"\",") &&
                report.contains("""key.startsWith("fnthink-hook:") -> key.removePrefix("fnthink-hook:")"""),
        )
    }

    private fun repoFile(rel: String): File {
        val candidates = listOf(File("../.."), File("."), File(".."))
        for (root in candidates) {
            val f = File(root, rel)
            if (f.exists()) return f
        }
        return File("../../$rel")
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
