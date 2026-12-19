package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 幻念旁路唤醒阶段 1：门铃接线守卫。
 *
 * 这一族的失败是静默的：入口不在 dispatchPosted 第一行 ⇒ 门铃 ping 被当普通通知转发/入历史；
 * 触发绕过 FnthinkPresenceWake ⇒ 开关与 5 秒节流失效；键名写错 ⇒ 原生永远读不到用户配置。
 */
class FnthinkDoorbellSourceGuardTest {

    private val doorbell: String by lazy {
        stripComments(
            File(SRC + "FnthinkDoorbell.kt").readText(Charsets.UTF_8),
        )
    }
    private val service: String by lazy {
        stripComments(
            File(SRC + "NotificationMonitorService.kt").readText(Charsets.UTF_8),
        )
    }
    private val dartSettings: String by lazy {
        stripComments(
            repoFile("lib/services/fnthink_bypass_wake_settings.dart").readText(Charsets.UTF_8),
        )
    }

    @Test
    fun dispatchPostedCallsDoorbellFirstBeforeMonitoringGate() {
        val body = service.substringAfter("private fun dispatchPosted(sbn: StatusBarNotification) {")
        val firstStatement = body.lineSequence()
            .map { it.trim() }
            .firstOrNull { it.isNotEmpty() }
        assertTrue(
            "dispatchPosted 第一句必须是门铃早退；实际: $firstStatement",
            firstStatement == "if (FnthinkDoorbell.handle(this, sbn)) return",
        )
        assertEquals(
            "门铃入口只该有一个作者（只在 dispatchPosted 第一行调用一次）",
            2,
            service.split("FnthinkDoorbell.handle(").size,
        )
        val doorbellAt = body.indexOf("FnthinkDoorbell.handle(this, sbn)")
        val monitoringGateAt = body.indexOf("if (!monitoringEnabled) return")
        assertTrue("门铃必须放在 monitoringEnabled 之前", doorbellAt in 0 until monitoringGateAt)
    }

    @Test
    fun doorbellOnlySwallowsWithoutTouchingDownstream() {
        for (needle in listOf(
            "processNotification(",
            "webhookSender",
            "DeliveryNotifier",
            "appChannelSender",
            "RuleEngine",
            "LocalRemoteCommandInbox",
            "insertFnthinkInbox",
        )) {
            assertFalse("FnthinkDoorbell.kt 不许碰下游 $needle", doorbell.contains(needle))
        }
        assertTrue(
            "门铃触发只能走 FnthinkPresenceWake.enqueueRound(service, \"doorbell\") 唯一入口",
            doorbell.contains("FnthinkPresenceWake.enqueueRound(service, \"doorbell\")"),
        )
        for (needle in listOf("WorkManager", "enqueueUniqueWork")) {
            assertFalse("门铃不许自己排 WorkManager：$needle", doorbell.contains(needle))
        }
        assertTrue(
            "命中后要将细分叫醒结果记入诊断账（否则界面只能看到排上与否）",
            doorbell.contains("FnthinkDiag.markDoorbell(service, outcome.wire)"),
        )
        assertTrue(
            "命中后要尝试取消这一条门铃通知",
            doorbell.contains("service.cancelNotification(sbn.key)"),
        )
        assertTrue(
            "门铃通知必须忽略自家包名，避免自激",
            doorbell.contains("sbn.packageName == service.packageName"),
        )
    }

    @Test
    fun nativeKeysPairWithDartKeys() {
        val pairs = listOf(
            "fnthink.bypass_wake.enabled",
            "fnthink.bypass_wake.package",
            "fnthink.bypass_wake.keyword",
        )
        for (key in pairs) {
            assertTrue(
                "FnthinkDoorbell.kt 缺原生键 flutter.$key",
                doorbell.contains("\"flutter.$key\""),
            )
            assertTrue(
                "Dart settings 缺键 $key",
                dartSettings.contains("'$key'"),
            )
        }
    }

    @Test
    fun logLineOnlyCarriesPackageAndEnqueueResult() {
        val logLine = doorbell.substringAfter("Log.i(TAG,", missingDelimiterValue = "")
            .lineSequence().firstOrNull().orEmpty()
        assertTrue("门铃命中必须留日志", logLine.isNotEmpty())
        for (forbidden in listOf("title", "keyword", "content")) {
            assertFalse("日志行不许出现 $forbidden：$logLine", logLine.contains(forbidden))
        }
        assertTrue("日志必须记包名", logLine.contains("pkg="))
        assertTrue("日志必须记 enqueue 结果", logLine.contains("enqueue="))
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
