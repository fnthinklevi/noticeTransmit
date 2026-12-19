package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 1.9「亮屏时不转发通知」原生判据测试。
 *
 * 口径钉死：只有**解锁且亮屏**才跳过；锁屏状态下亮屏（来电/短信唤醒屏幕、
 * 锁屏界面）不算亮屏，必须继续转发。另加源码守卫确保入口在监听总开关之后、
 * 提取/处理之前，且开关默认关。
 */
class NotificationScreenGateTest {
    private fun stripComments(src: String): String =
        src.replace(Regex("""/\*[\s\S]*?\*/"""), "")
            .replace(Regex("""(?m)^\s*//.*$"""), "")

    private fun read(rel: String): String {
        val root = System.getProperty("user.dir") ?: "."
        val candidates = listOf(
            File(root, rel),
            File(root, "app/$rel"),
            File(root, "../$rel"),
        )
        val hit = candidates.firstOrNull { it.exists() }
            ?: error("读不到 $rel（cwd=${File(root).absolutePath}）")
        return hit.readText()
    }

    @Test
    fun onlyUnlockedAndScreenOnSkips() {
        assertTrue(
            "开关开 + 亮屏 + 已解锁 ⇒ 跳过转发",
            NotificationScreenGate.shouldSkipNotification(
                skipEnabled = true,
                screenOn = true,
                keyguardLocked = false,
            ),
        )
        assertFalse(
            "锁屏亮屏不算亮屏 ⇒ 不跳过",
            NotificationScreenGate.shouldSkipNotification(
                skipEnabled = true,
                screenOn = true,
                keyguardLocked = true,
            ),
        )
        assertFalse(
            "屏幕熄灭 ⇒ 不跳过",
            NotificationScreenGate.shouldSkipNotification(
                skipEnabled = true,
                screenOn = false,
                keyguardLocked = false,
            ),
        )
        assertFalse(
            "开关关闭（默认）⇒ 不跳过",
            NotificationScreenGate.shouldSkipNotification(
                skipEnabled = false,
                screenOn = true,
                keyguardLocked = false,
            ),
        )
    }

    @Test
    fun gateReadsInteractiveAndKeyguardLocked() {
        val gate = stripComments(read("src/main/kotlin/com/fnthink/notice/NotificationScreenGate.kt"))
        assertTrue("必须读 PowerManager.isInteractive", gate.contains("isInteractive"))
        assertTrue(
            "必须读 KeyguardManager.isKeyguardLocked 且否定（未锁屏）",
            Regex("""!\s*\w+\.isKeyguardLocked""").containsMatchIn(gate),
        )
    }

    @Test
    fun dispatchOrderAndDefaultOff() {
        val service = stripComments(
            read("src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt"),
        )
        val body = service.substringAfter("private fun dispatchPosted(sbn: StatusBarNotification) {")
        val monitoringGateAt = body.indexOf("if (!monitoringEnabled) return")
        val screenGateAt = body.indexOf("val screenSkipped = NotificationScreenGate.shouldSkipNotification(")
        val launchAt = body.indexOf("serviceScope.launch")
        val processAt = body.indexOf("notificationProcessor.processNotification(")
        val screenSkipBranchAt = body.indexOf("} else if (screenSkipped) {")
        val ruleDecideAt = body.indexOf("RuleEngine.decide(")
        assertTrue("监听总开关必须仍在亮屏闸门之前", monitoringGateAt >= 0 && monitoringGateAt < screenGateAt)
        assertTrue("亮屏判据必须在入口算出，但不得在提取前早退", screenGateAt in 0 until launchAt)
        assertTrue(
            "亮屏闸门不得早退：提取前不得直接 return",
            !body.substring(screenGateAt, launchAt).contains("return"),
        )
        assertTrue(
            "亮屏通知仍要提取并写入历史，分支必须在提取与过滤之后、规则决策之前",
            processAt in 0 until screenSkipBranchAt &&
                screenSkipBranchAt in 0 until ruleDecideAt,
        )
        assertTrue(
            "亮屏闸门必须读 ForwardingPrefs.unlockedScreenNoForward(this)",
            body.contains("ForwardingPrefs.unlockedScreenNoForward(this)"),
        )
        assertTrue(
            "亮屏闸门必须豁免来电/短信（含通知栏兜底第三链路）",
            body.contains("!notificationProcessor.isCallOrSmsNotification(sbn)"),
        )
        val branchSnippet = body.substring(screenSkipBranchAt, ruleDecideAt)
        assertTrue(
            "亮屏未推送分支必须调用留痕helper",
            branchSnippet.contains("recordScreenOnNotForwarded(rawInfo)"),
        )

        val helper = service.substringAfter("private fun recordScreenOnNotForwarded(info: NotificationInfo) {")
            .substringBefore("\n    /** 亮屏且提取失败")
        assertTrue(
            "亮屏留痕必须带 suppressSendReason，入库即 intercepted（未推送）",
            helper.contains("suppressSendReason = reason"),
        )
        assertTrue(
            "亮屏留痕必须使用 I18n 原因（亮屏 / Screen on）",
            helper.contains("I18n.screenOnNotForwardedReason()"),
        )
        assertTrue(
            "亮屏留痕必须回传 FILTER 伪通道兜底同步已入库记录",
            helper.contains("\"FILTER\"") && helper.contains("DeliveryStatus.BIZ_FAIL"),
        )

        val i18n = read("src/main/kotlin/com/fnthink/notice/I18n.kt")
        assertTrue(
            "亮屏原因中文必须是「亮屏」、英文是 Screen on",
            i18n.contains("fun screenOnNotForwardedReason()") &&
                i18n.contains("\"Screen on\"") &&
                i18n.contains("\"亮屏\""),
        )

        val prefs = stripComments(read("src/main/kotlin/com/fnthink/notice/ForwardingPrefs.kt"))
        assertTrue(
            "原生键必须与 Dart prefs 前缀一致",
            prefs.contains("UNLOCKED_SCREEN_NO_FORWARD = \"flutter.unlocked_screen_no_forward\""),
        )
        assertTrue(
            "缺键默认必须是 false（升级不改现有行为）",
            Regex("""getBoolean\(UNLOCKED_SCREEN_NO_FORWARD,\s*false\)""").containsMatchIn(prefs),
        )
    }
}
