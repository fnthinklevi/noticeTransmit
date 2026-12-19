package com.fnthink.notice

import com.fnthink.notice.WebhookResponseParser.DeliveryStatus
import com.fnthink.notice.WebhookResponseParser.ParseResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * R377（todo 1.11）：聚合推送结果汇总回归与静态守卫。
 *
 * 历史缺陷：主通道（自建应用）连续失败达上限、自动切备开关关闭时，路由按规则 8 只选
 * 主通道（`app:通知`），webhook 族 targets 为空 → `sendWebhooksOnly` 回调
 * `noChannelResult()`（err.noWebhook）→ 聚合成员所有通道格都被写成「未配置 Webhook 通道」。
 *
 * 这里用纯逻辑测试锁住「按四族实际选中目标汇总 + 按通道类型分格回写」的语义，并用
 * 源码守卫防 `sendWebhooksOnly(empty)` 再向聚合链路伪造无目标失败。
 */
class MergeAggregateReportTest {

    private val repoRoot: File = listOf(File("../.."), File("."), File("..")).firstOrNull {
        File(it, "android/app/src/main/kotlin/com/fnthink/notice").isDirectory
    } ?: error("无法定位仓库根目录")

    private fun kotlinSource(name: String): String =
        stripComments(File(repoRoot, "android/app/src/main/kotlin/com/fnthink/notice/$name").readText())

    private fun functionBody(source: String, signature: String): String {
        val start = source.indexOf(signature)
        assertTrue("未找到 $signature", start >= 0)
        val brace = source.indexOf('{', start)
        assertTrue("$signature 无函数体", brace >= 0)
        var depth = 0
        for (i in brace until source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return source.substring(brace, i + 1)
                }
            }
        }
        error("$signature 大括号不配对")
    }

    private fun result(
        status: DeliveryStatus,
        message: String = "raw",
        httpCode: Int = 0,
    ) = ParseResult(status, httpCode, message, false)

    @Test
    fun `无实际目标时汇总器直接完成且不伪造任何失败`() {
        val unrouted = listOf(
            UnroutedDeliveryChannel("FEISHU", UnroutedChannelKind.BACKUP_DISABLED),
            UnroutedDeliveryChannel("fnthink", UnroutedChannelKind.BACKUP_DISABLED),
        )
        val reports = ArrayList<ChannelDispatchReport>()
        val collector = ChannelDispatchCollector(emptyMap(), unrouted) { reports.add(it) }

        // 多调一次 record 也不得产生第二个报告或未知键失败
        collector.record("webhook:fake", result(DeliveryStatus.BIZ_FAIL, "不应出现"))
        assertEquals(1, reports.size)
        val report = reports.single()
        assertTrue(report.outcomes.isEmpty())
        assertNull("没有实际目标时 worst 必须是 null，不是失败", report.worst)
        assertEquals(unrouted, report.unrouted)
        assertTrue(report.outcomesByWireType().isEmpty())
    }

    @Test
    fun `四族目标全部回执后才汇总且重复回执不提前完成`() {
        val expected = linkedMapOf(
            "webhook:wh1" to "FEISHU",
            "app:app1" to "feishu_app",
            "email:mail1" to "EMAIL",
            "fnthink-devices" to "fnthink",
        )
        val reports = ArrayList<ChannelDispatchReport>()
        val collector = ChannelDispatchCollector(expected, emptyList()) { reports.add(it) }

        collector.record("app:app1", result(DeliveryStatus.NETWORK_FAIL, "token 超时"))
        collector.record("app:app1", result(DeliveryStatus.NETWORK_FAIL, "重复回执"))
        assertTrue("重复回执不应让汇总提前完成", reports.isEmpty())

        collector.record("webhook:wh1", result(DeliveryStatus.SUCCESS, "ok"))
        collector.record("email:mail1", result(DeliveryStatus.QUEUED, "已入重试队列"))
        assertTrue("还差幻念族时不得完成", reports.isEmpty())

        collector.record("fnthink-devices", result(DeliveryStatus.QUEUED, "queued: 1 target(s)"))
        assertEquals(1, reports.size)

        // 完成后的额外回执/未知键一律忽略，不得二次回调
        collector.record("fnthink-devices", result(DeliveryStatus.SUCCESS, "迟到"))
        collector.record("unknown:key", result(DeliveryStatus.BIZ_FAIL, "未知"))
        assertEquals(1, reports.size)

        val report = reports.single()
        assertEquals(expected.size, report.outcomes.size)
        assertEquals(
            "整体最差结果必须是自建应用的网络失败",
            "token 超时",
            report.worst?.message,
        )
        val byType = report.outcomesByWireType().associateBy { it.wireType }
        assertEquals(setOf("FEISHU", "feishu_app", "EMAIL", "fnthink"), byType.keys)
        assertEquals(DeliveryStatus.SUCCESS, byType.getValue("FEISHU").result.status)
        assertEquals(DeliveryStatus.NETWORK_FAIL, byType.getValue("feishu_app").result.status)
        assertEquals(DeliveryStatus.QUEUED, byType.getValue("EMAIL").result.status)
        assertEquals(DeliveryStatus.QUEUED, byType.getValue("fnthink").result.status)
    }

    @Test
    fun `同类型多条配置共用一格时按最差优先合并且不互相覆盖`() {
        val expected = linkedMapOf(
            "webhook:feishu1" to "FEISHU",
            "webhook:feishu2" to "FEISHU",
        )
        val reports = ArrayList<ChannelDispatchReport>()
        val collector = ChannelDispatchCollector(expected, emptyList()) { reports.add(it) }
        collector.record("webhook:feishu1", result(DeliveryStatus.SUCCESS, "ok", 200), "https://a")
        collector.record("webhook:feishu2", result(DeliveryStatus.HTTP_FAIL, "HTTP 502", 502), "https://b")

        val report = reports.single()
        val cell = report.outcomesByWireType().single()
        assertEquals("FEISHU", cell.wireType)
        assertEquals(DeliveryStatus.HTTP_FAIL, cell.result.status)
        assertEquals("HTTP 502", cell.result.message)
        assertEquals("https://b", cell.channelUrl)
        assertEquals("HTTP 502", report.worst?.message)
    }

    @Test
    fun `主通道自建应用失败达上限且关自动切备时只回主通道真实错误而不误报无Webhook`() {
        val candidates = listOf(
            "feishu_app" to ChannelRole.PRIMARY,
            "FEISHU" to ChannelRole.BACKUP,
            "fnthink" to ChannelRole.BACKUP,
        )
        val decision = ChannelRouting.route(
            members = listOf(
                ChannelRouting.Member("app:通知", ChannelRole.PRIMARY, available = false),
                ChannelRouting.Member("webhook:飞书", ChannelRole.BACKUP, available = true),
                ChannelRouting.Member("fnthink:幻念", ChannelRole.BACKUP, available = true),
            ),
            backupEngaged = false,
            autoBackup = false,
        )
        assertEquals(listOf("app:通知"), decision.keys)
        assertFalse(decision.viaBackup)

        // 路由结果是 app:通知 → 线值 feishu_app；未路由的备用 webhook / 幻念按 BACKUP_DISABLED。
        val routedWireTypes = linkedSetOf("feishu_app")
        val unrouted = classifyUnroutedDeliveryChannels(candidates, routedWireTypes)
        assertEquals(
            listOf(
                UnroutedDeliveryChannel("FEISHU", UnroutedChannelKind.BACKUP_DISABLED),
                UnroutedDeliveryChannel("fnthink", UnroutedChannelKind.BACKUP_DISABLED),
            ),
            unrouted,
        )

        val expected = linkedMapOf("app:通知" to "feishu_app")
        val reports = ArrayList<ChannelDispatchReport>()
        val collector = ChannelDispatchCollector(expected, unrouted) { reports.add(it) }
        collector.record("app:通知", result(DeliveryStatus.HTTP_FAIL, "HTTP 500: token 获取失败", 500))

        val report = reports.single()
        assertTrue("聚合报告里不应出现未选中 webhook 族的失败", report.outcomes.size == 1)
        assertEquals("feishu_app", report.outcomes.single().wireType)
        assertEquals("HTTP 500: token 获取失败", report.worst?.message)
        assertFalse(report.worst?.message.orEmpty().contains("Webhook"))
        assertEquals(listOf("feishu_app"), report.outcomesByWireType().map { it.wireType })
        assertEquals(2, report.unrouted.size)
        assertTrue(report.unrouted.none { it.kind != UnroutedChannelKind.BACKUP_DISABLED })
    }

    @Test
    fun `没有 webhook 目标但有 app email fnthink 时三族真实结果各自保留`() {
        val expected = linkedMapOf(
            "app:app1" to "wecom_app",
            "email:mail1" to "EMAIL",
            "fnthink-hook:hook1" to "fnthink",
        )
        assertTrue(expected.keys.none { it.startsWith("webhook:") })
        val reports = ArrayList<ChannelDispatchReport>()
        val collector = ChannelDispatchCollector(expected, emptyList()) { reports.add(it) }
        collector.record("email:mail1", result(DeliveryStatus.SUCCESS, "sent"))
        collector.record("fnthink-hook:hook1", result(DeliveryStatus.SUCCESS, "ok"))
        collector.record("app:app1", result(DeliveryStatus.BIZ_FAIL, "应用 token 无效"))

        val report = reports.single()
        assertEquals(3, report.outcomes.size)
        assertEquals(DeliveryStatus.BIZ_FAIL, report.worst?.status)
        assertEquals("应用 token 无效", report.worst?.message)
        assertFalse(report.outcomes.any { it.result.message.contains("Webhook") })
    }

    @Test
    fun `推送暂停时聚合报告为全部启用通道回 PAUSED 且无未路由项`() {
        val report = pausedAggregateReport(
            webhookTypes = listOf("FEISHU", "FEISHU", "DINGTALK"),
            appTypes = listOf("feishu_app"),
            hasEmail = true,
            hasFnthink = true,
        )
        val byType = report.outcomesByWireType()
        assertEquals(
            setOf("FEISHU", "DINGTALK", "feishu_app", "EMAIL", "fnthink"),
            byType.map { it.wireType }.toSet(),
        )
        assertTrue(byType.all { it.result.status == DeliveryStatus.PAUSED })
        assertTrue(report.unrouted.isEmpty())
        assertEquals(DeliveryStatus.PAUSED, report.worst?.status)

        val empty = pausedAggregateReport(emptyList(), emptyList(), false, false)
        assertTrue(empty.outcomes.isEmpty())
        assertNull(empty.worst)
    }

    @Test
    fun `静态守卫 暂停分支也必须给聚合成员回传报告`() {
        val fanout = kotlinSource("ChannelFanout.kt")
        val dispatch = functionBody(fanout, "private fun dispatchToChannels(")
        assertTrue(
            "暂停分支必须把全部启用通道的 PAUSED 报告交给聚合回调",
            dispatch.contains("pausedAggregateReport("),
        )
        assertTrue(
            "暂停分支完成后必须调用 onReportComplete",
            dispatch.contains("onReportComplete?.invoke(report, false)"),
        )
    }

    @Test
    fun `静态守卫 sendWebhooksOnly 无目标时不得回调 noChannelResult`() {
        val sender = kotlinSource("WebhookSender.kt")
        val body = functionBody(sender, "fun sendWebhooksOnly(")
        val emptyGuard = Regex("""if \(targets\.isEmpty\(\)\)\s*\{[\s\S]*?\n\s*\}""").find(body)
        assertTrue("sendWebhooksOnly 必须有 targets.isEmpty() 早退分支", emptyGuard != null)
        val emptyBranch = emptyGuard!!.value
        assertTrue("无目标必须直接 return", emptyBranch.contains("return"))
        assertFalse(
            "无目标分支不得回调 noChannelResult/onAllComplete（会伪造 err.noWebhook 铺满聚合成员）",
            emptyBranch.contains("noChannelResult(") || emptyBranch.contains("onAllComplete"),
        )
        assertFalse(
            "sendWebhooksOnly 不得在任何地方对空目标主动调用 noChannelResult",
            Regex("""if \(targets\.isEmpty\(\)\)\s*\{\s*onAllComplete\?\.invoke\(noChannelResult\(\)\)""")
                .containsMatchIn(body),
        )
        assertTrue("单通道/多通道都必须接逐目标回调", body.contains("onTargetComplete?.invoke(cfg, result)"))
    }

    @Test
    fun `静态守卫 聚合链路接四族 collector 且逐类型回写`() {
        val fanout = kotlinSource("ChannelFanout.kt")
        val dispatch = functionBody(fanout, "private fun dispatchToChannels(")
        assertTrue(dispatch.contains("ChannelDispatchCollector(expectedWireTypes, routed.unrouted)"))
        assertEquals(
            "四族调用都必须把逐目标回执接进 collector",
            4,
            Regex("""onTargetComplete = collector\?\.let""").findAll(dispatch).count(),
        )
        assertTrue(
            "webhook 自己的 onAllComplete 不能再直接充当聚合结果",
            dispatch.contains("onAllComplete = null"),
        )
        assertTrue(
            "单发路径仍要把未路由终态回传给 Dart",
            dispatch.contains("notifyUnroutedChannels(info.id, routed.unrouted)"),
        )

        val service = kotlinSource("NotificationMonitorService.kt")
        val flush = functionBody(service, "private fun flushMergedGroup(")
        assertTrue(flush.contains("onReportComplete = { result, viaBackup ->"))
        assertTrue(flush.contains("mergePushManager.markMembersDelivered(group, result, viaBackup)"))

        val merge = kotlinSource("MergePushManager.kt")
        val mark = functionBody(merge, "fun markMembersDelivered(")
        assertTrue(mark.contains("report.outcomesByWireType()"))
        assertTrue(mark.contains("report.unrouted"))
        assertTrue(mark.contains("DeliveryNotifier.STATUS_BACKUP_DISABLED"))
        assertTrue(mark.contains("DeliveryNotifier.STATUS_NOT_ROUTED"))
        assertFalse(
            "新聚合回写不得再用 MERGE 伪通道一条结果铺满所有成员通道",
            mark.contains("\"MERGE\""),
        )
    }
}
