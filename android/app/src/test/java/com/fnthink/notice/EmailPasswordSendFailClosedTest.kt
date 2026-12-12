package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 组 3.1 判据②：**授权码读不到时拒发**（fail-closed），不静默用空密码。
 *
 * 写侧早就 fail-closed 了（`EmailPasswordFailClosedContractTest` 钉的是「不落明文 +
 * 把 `secure: false` 回报给界面」）。缺的是读/发侧：`EmailManager.getEnabledConfigs`
 * 一直是 `passwords[id] ?: ""`，于是加密存储读不出来时，这一发会拿**空密码**去连服务器 ——
 * ① 失败原因被报成「认证失败，请检查账号和授权码是否正确」，把用户引去重填授权码，而
 * 真正该做的是重新保存通道；② 宽松的服务端可能放行空密码。
 *
 * 这里钉三件事：① 三条发送入口（实发 / 测试 / 重放）在空密码时都拒发，且给出**专用**原因
 * （不是那句认证失败）；② 守卫住在 `sendEmail` 这一个咽喉上，且在连服务器**之前**；
 * ③ 缺省端口 / 传输方式不再在 `MainActivity.emailConfigOf` 里写死第三份（判据③）。
 */
class EmailPasswordSendFailClosedTest {

    private fun source(name: String): String =
        File("src/main/kotlin/com/fnthink/notice/$name").readText()

    private fun config(password: String) = EmailSender.EmailConfig(
        id = "c1",
        smtpHost = "127.0.0.1",
        smtpPort = 465,
        username = "u@example.com",
        password = password,
        fromEmail = "u@example.com",
        toEmails = listOf("to@example.com"),
        useSSL = true,
    )

    // ── 行为：三条入口都拒发 ────────────────────────────────────────────

    @Test
    fun `测试邮件在授权码读不到时拒发并给出专用原因`() {
        val (ok, message) = EmailSender.sendTestEmail(config(""))

        assertFalse("空密码必须拒发，而不是拿去连服务器", ok)
        assertEquals(I18n.msg("email.passwordMissing"), message)
        // 专用原因 ≠ 认证失败：后者会把人引去重填授权码。
        assertNotEquals(I18n.msg("email.authFailed"), message)
    }

    @Test
    fun `重放入口在授权码读不到时同样拒发`() {
        val (ok, message) = EmailSender.resend(config(""), "主题", "正文")

        assertFalse(ok)
        assertEquals(I18n.msg("email.passwordMissing"), message)
    }

    @Test
    fun `分类器认得这一档`() {
        assertEquals(
            I18n.msg("email.passwordMissing"),
            EmailSender.classifyError(EmailSender.MissingPasswordException()),
        )
        assertTrue(source("EmailSender.kt").contains("is MissingPasswordException -> I18n.msg(\"email.passwordMissing\")"))
    }

    // ── 结构：守卫在咽喉上、且在连接之前 ─────────────────────────────────

    private fun sendEmailBlock(src: String): String {
        val start = src.indexOf("private fun sendEmail(")
        require(start >= 0) { "找不到 sendEmail" }
        return src.substring(start, src.indexOf("\n    }", start))
    }

    /** 守卫必须在 sendEmail 里、且排在 sessionFor 之前（挪到后面 = 先连了再说）。 */
    private fun refusesBeforeConnecting(block: String): Boolean {
        val guard = block.indexOf("if (config.password.isEmpty()) throw MissingPasswordException()")
        val connect = block.indexOf("sessionFor(config)")
        return guard >= 0 && connect >= 0 && guard < connect
    }

    @Test
    fun `守卫住在 sendEmail 咽喉上且在连服务器之前`() {
        val block = sendEmailBlock(source("EmailSender.kt"))

        assertTrue("sendEmail 必须先拒发空密码再连服务器", refusesBeforeConnecting(block))
        // 反证自检：守卫被删 / 被挪到连接之后，判据都必须点得着。
        val withoutGuard = block.replace(
            "if (config.password.isEmpty()) throw MissingPasswordException()", "",
        )
        assertFalse("删掉守卫后判据应当点得着", refusesBeforeConnecting(withoutGuard))
        assertFalse(
            "守卫挪到连接之后判据应当点得着",
            refusesBeforeConnecting(withoutGuard + "\n        if (config.password.isEmpty()) throw MissingPasswordException()"),
        )
    }

    @Test
    fun `读不到密码这一档真实存在`() {
        // 守卫拦的正是这一档：加密存储读不出来时 getEnabledConfigs 落成空串。
        assertTrue(
            source("EmailManager.kt").contains("password = passwords[id] ?: \"\""),
        )
    }

    // ── 判据③：缺省端口 / 传输方式只留描述符这一位作者 ──────────────────

    @Test
    fun `emailConfigOf 的缺省端口与传输方式取自描述符`() {
        val src = source("MainActivity.kt")
        val start = src.indexOf("private fun emailConfigOf(")
        require(start >= 0) { "找不到 emailConfigOf" }
        val block = src.substring(start, src.indexOf("\n        )", start))

        assertTrue("端口缺省必须取 EmailChannelSpec.DEFAULT_PORT", block.contains("EmailChannelSpec.DEFAULT_PORT"))
        assertTrue("传输方式缺省必须取 EmailChannelSpec.DEFAULT_USE_SSL", block.contains("EmailChannelSpec.DEFAULT_USE_SSL"))
        assertFalse("又出现第三处写死的 465", block.contains("?: 465"))
    }
}
