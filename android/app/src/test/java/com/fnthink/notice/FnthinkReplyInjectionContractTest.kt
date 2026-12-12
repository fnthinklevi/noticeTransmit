package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * T189 `notification:reply` 的**注入形状**（组 5.4 判据⑤）。
 *
 * 为什么是源码契约而不是 JVM 行为用例：`replyToNotification` 站在
 * `NotificationListenerService.getActiveNotifications()` 上，那一套在纯 JVM 上造不出来
 * （本模块没有 Robolectric / mockk，`android.jar` 的方法体是 `throw new RuntimeException("Stub!")`）。
 * 而这一片的**风险全在"注入的那几个参数对不对"上**，不在控制流上 ——
 * 写错一格的表现不是报错，而是 `PendingIntent.send` 照样成功、本机报 `ok=true`，
 * 而对方**什么都没收到**。那种形状只有真机回放才看得见，所以这里钉住参数本身。
 *
 * 五个方向：
 *  ① **resultKey 从 `remoteInput` 读，不许写死**：`RemoteInput.addResultsToIntent` 只搬
 *     `results.get(ri.resultKey)` 那一格，键对不上就**一个字节都不搬**，而 `send` 仍然成功
 *     ⇒ 报 `ok=true` 而对方没收到。微信 / 短信 / 邮件各自的 resultKey 不同，写死等于只对一家有效。
 *  ② **交下去的是找到的那一个 `remoteInput`**，且 `send` 的是 `action.actionIntent` ——
 *     这两处任一处换掉，注入都会落到别的动作上（多半是"点了没反应"）。
 *  ③ **四档理由各在自己的位置**：`no_active_notification` / `no_reply_action` / `send_failed` / `ok`。
 *     把"通知已撤"与"这条没有回复动作"合成一档，Dart 侧就没法告诉用户该去做什么。
 *  ④ **通道那两道空判都在**：`sbnKey` / `text` 任一空回 `bad_input`；`instance == null` 回
 *     `service_not_running`。漏掉后者的表现是 NPE（对 null 调 `replyToNotification`）。
 *  ⑤ **「什么算可回复」只有一个判据**：`listReplyableNotifications`（给 UI 列清单）与
 *     `replyToNotification`（真动手）两处都只看 `remoteInputs` 是否非空。
 *     两处判据不同的表现是：UI 上列出来的通知，发过去全是 `no_reply_action`。
 */
class FnthinkReplyInjectionContractTest {

    private val service = stripComments(appFile(SRC + "NotificationMonitorService.kt").readText())
    private val handler = stripComments(appFile(SRC + "channels/RemoteExecChannelHandler.kt").readText())
    private val di = stripComments(dartFile("lib/di/service_locator.dart").readText())

    private val reply = bodyOf(service, "internal fun replyToNotification(")
    private val listReplyable = bodyOf(service, "internal fun listReplyableNotifications()")

    @Test
    fun `resultKey 取自 remoteInput，不许写死`() {
        assertTrue(
            "注入的键必须是 remoteInput.resultKey —— 写死一个键的话，" +
                "addResultsToIntent 只搬 results.get(那个键)，对不上就一个字节都不搬，" +
                "而 send 照样成功 ⇒ 本机报 ok=true、对方什么都没收到",
            reply.contains("putCharSequence(remoteInput.resultKey, text)"),
        )
        assertFalse(
            "不许拿字符串字面量当键（各家 resultKey 不同，写死等于只对一家有效）",
            reply.contains("putCharSequence(\""),
        )
    }

    @Test
    fun `交下去的是找到的那一个 remoteInput，发出去的是那个动作的 actionIntent`() {
        assertTrue(
            "addResultsToIntent 必须收下找到的那一个 remoteInput —— " +
                "传空数组或不传，注入结果全丢而 send 仍然成功",
            reply.contains("RemoteInput.addResultsToIntent(arrayOf(remoteInput), intent, extras)"),
        )
        assertTrue(
            "send 的必须是 action.actionIntent —— 换成自己 new 的 Intent，" +
                "回复会落到一个没人接的动作上（表现是「点了没反应」）",
            reply.contains("action.actionIntent.send("),
        )
        assertTrue(
            "回复文本必须进得去 extras（putCharSequence 那一格在 addResultsToIntent 之前）",
            reply.indexOf("putCharSequence(remoteInput.resultKey, text)") <
                reply.indexOf("RemoteInput.addResultsToIntent("),
        )
    }

    @Test
    fun `四档理由各在自己的位置`() {
        assertTrue(
            "通知已撤 / key 不在 active 列表 ⇒ no_active_notification",
            reply.contains("reason = \"no_active_notification\""),
        )
        assertTrue(
            "这条通知没有 actions、或没有带 RemoteInput 的那一枚 ⇒ no_reply_action",
            reply.contains("reason = \"no_reply_action\""),
        )
        assertTrue(
            "PendingIntent.send 抛了 ⇒ send_failed（不许吞成 ok）",
            reply.contains("reason = \"send_failed\""),
        )
        assertTrue("发出去 ⇒ ok", reply.contains("reason = \"ok\""))
        // 找 key 那一段必须按 key 精确比，不能"找不到就用第一条"
        assertTrue(
            "目标必须按 sbnKey 精确找（firstOrNull { it.key == sbnKey }）—— " +
                "退化成取第一条的表现是「回复发到了别的会话」",
            reply.contains("active.firstOrNull { it.key == sbnKey }"),
        )
    }

    @Test
    fun `通道那两道空判都在`() {
        val gate = bodyOf(handler, "\"fnthinkReplyNotification\" ->")
        assertTrue(
            "sbnKey / text 任一空必须回 bad_input（拿空键去原生问只会得到一句与真因无关的理由）",
            gate.contains("if (sbnKey.isEmpty() || text.isEmpty())") &&
                gate.contains("\"reason\" to \"bad_input\""),
        )
        assertTrue(
            "监听服务不在（instance == null）必须回 service_not_running —— 漏了它就是对 null 调方法",
            gate.contains("NotificationMonitorService.instance") &&
                gate.contains("\"reason\" to \"service_not_running\""),
        )
        assertTrue(
            "放行那一发必须真的调到 replyToNotification",
            gate.contains("svc.replyToNotification(sbnKey, text)"),
        )
    }

    @Test
    fun `什么算可回复：两处都只看 remoteInputs 非空`() {
        assertTrue(
            "列清单那一侧按 remoteInputs 判",
            listReplyable.contains("it.remoteInputs?.isNotEmpty() == true"),
        )
        assertTrue(
            "动手那一侧也按 remoteInputs 判（两处判据不同的表现是：UI 列出来的通知发过去全是 no_reply_action）",
            reply.contains("remoteInputs == null || remoteInputs.isEmpty()"),
        )
        assertTrue(
            "列清单那一侧必须把真实的 sbn.key 交出去 —— " +
                "Dart 侧要拿它拼进下一次指令的 argument，交别的就永远对不上",
            listReplyable.contains("\"key\" to sbn.key"),
        )
    }

    @Test
    fun `方法名只有一个作者：Dart 装配处与原生 handler 用的是同一串`() {
        assertTrue(
            "Dart 侧（service_locator.dart）必须打 fnthinkReplyNotification",
            di.contains("'fnthinkReplyNotification'"),
        )
        assertTrue(
            "原生侧必须认 fnthinkReplyNotification —— 两边各改一边的话，" +
                "编译与测试都仍然绿，而表现是「回复永远发不出去、只回一个 false」",
            handler.contains("\"fnthinkReplyNotification\" ->"),
        )
        assertTrue(
            "列清单那一路同样只有一个名字",
            di.contains("'fnthinkListReplyableNotifications'") &&
                handler.contains("\"fnthinkListReplyableNotifications\" ->"),
        )
    }

    /** 取一个函数从签名那一行到下一个同缩进 `}` 的正文（够钉住调用点顺序，不引解析器）。 */
    private fun bodyOf(source: String, signaturePrefix: String): String {
        val start = source.indexOf(signaturePrefix)
        assertTrue("源码里找不到 $signaturePrefix —— 它被改名或删掉了？", start >= 0)
        val bodyStart = source.indexOf("{", start)
        var depth = 0
        var i = bodyStart
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return source.substring(bodyStart, i + 1)
                }
            }
            i++
        }
        throw IllegalStateException("$signaturePrefix 的正文没有闭合")
    }

    /** 见 [FnthinkInboxDisplayTest] 里同一段注释：cwd 可能是模块根，也可能是仓库根的上一层。 */
    private fun appFile(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    /** Dart 那一侧不在 `android/` 里，所以从模块根往上找仓库根再接 `lib/...`。 */
    private fun dartFile(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    private companion object {
        const val SRC = "src/main/kotlin/com/fnthink/notice/"
    }
}
