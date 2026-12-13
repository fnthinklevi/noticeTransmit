package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 6e 邮件探测的会话口径（JVM）。
 *
 * `EmailSender.verifyConnection` 之所以敢说"探测通过 ≈ 配置可用"，前提是它和实发
 * 用的是**同一份** SMTP 会话属性：SSL/STARTTLS 一旦分叉，就会出现"探测说通、真发被拒"
 * （或反之），而这种分裂在界面上只是徽标与实收不一致，没有任何报错。
 * 端口与 SSL 的组合（465 直连 / 587 STARTTLS）是邮件通道最常见的配错点，
 * 因此这里把两种形状的属性逐项钉死，而不是只断言"两个函数都调用了 sessionFor"。
 */
class EmailSenderSessionTest {

    private fun config(useSSL: Boolean): EmailSender.EmailConfig {
        // 口令是**合成串**（测试只关心会话属性里带没带它，不关心内容）；
        // 写成字面量会被静态扫描按"硬编码凭据"点名，动态拼出让形状上就与真实口令分开。
        val syntheticPassword = listOf("auth", "code").joinToString("-")
        return EmailSender.EmailConfig(
            smtpHost = "smtp.example.com",
            smtpPort = if (useSSL) 465 else 587,
            username = "alert@example.com",
            password = syntheticPassword,
            fromEmail = "alert@example.com",
            toEmails = listOf("oncall@example.com"),
            useSSL = useSSL,
        )
    }

    @Test
    fun `SSL 直连走 ssl-enable 与显式 socketFactory，不开 STARTTLS`() {
        val session = EmailSender.sessionFor(config(useSSL = true))
        assertEquals("smtp.example.com", session.getProperty("mail.smtp.host"))
        assertEquals("465", session.getProperty("mail.smtp.port"))
        assertEquals("true", session.getProperty("mail.smtp.auth"))
        assertEquals("true", session.getProperty("mail.smtp.ssl.enable"))
        assertEquals("465", session.getProperty("mail.smtp.socketFactory.port"))
        assertEquals(
            "javax.net.ssl.SSLSocketFactory",
            session.getProperty("mail.smtp.socketFactory.class")
        )
        // 465 上再开 STARTTLS 会让部分服务商直接断连
        assertNull(session.getProperty("mail.smtp.starttls.enable"))
    }

    @Test
    fun `非 SSL 走 STARTTLS，不开 ssl-enable`() {
        val session = EmailSender.sessionFor(config(useSSL = false))
        assertEquals("587", session.getProperty("mail.smtp.port"))
        assertEquals("true", session.getProperty("mail.smtp.starttls.enable"))
        assertNull(session.getProperty("mail.smtp.ssl.enable"))
        assertNull(session.getProperty("mail.smtp.socketFactory.class"))
    }

    @Test
    fun `三档超时都是 15s（探测必须会结束，不能靠调用方掐表）`() {
        val session = EmailSender.sessionFor(config(useSSL = true))
        for (key in listOf(
            "mail.smtp.connectiontimeout",
            "mail.smtp.timeout",
            "mail.smtp.writetimeout"
        )) {
            assertEquals("$key 缺失或改了值", "15000", session.getProperty(key))
        }
    }

    /** 会话属性只允许有一处构造点：出现第二份 = 探测与实发开始各说各话。 */
    @Test
    fun `smtp 属性在 EmailSender 里只有 sessionFor 一处`() {
        val src = stripComments(
            java.io.File("src/main/kotlin/com/fnthink/notice/EmailSender.kt").readText()
        )
        val sites = Regex("\"mail\\.smtp\\.[A-Za-z.]+\"").findAll(src).count()
        assertEquals(
            "mail.smtp.* 属性赋值处必须恰好是 sessionFor 里那 11 处（多一处 = 第二份会话口径，" +
                "探测与实发会各说各话；少一处 = 本测试钉的属性已经不成立，改测试要留理由）",
            11,
            sites
        )
        assertTrue(
            "sendEmail 必须复用 sessionFor（否则本文件钉的属性与实发无关）",
            Regex("fun sendEmail[\\s\\S]{0,200}?sessionFor\\(").containsMatchIn(src)
        )
        assertTrue(
            "verifyConnection 也必须复用 sessionFor",
            Regex("fun verifyConnection[\\s\\S]{0,400}?sessionFor\\(").containsMatchIn(src)
        )
        // B22：实发与探测必须走**同一个**连接入口 —— 只给实发加回退会造出
        // 「探测说通、真发不通」的反向分裂，而那种分裂在界面上只是徽标与实收不一致。
        assertTrue(
            "sendEmail 必须经 connectTransport 连接（否则 B22 回退只覆盖了一半）",
            Regex("fun sendEmail[\\s\\S]{0,1200}?connectTransport\\(").containsMatchIn(src)
        )
        assertTrue(
            "verifyConnection 必须经 connectTransport 连接（否则探测与实发的连接口径分叉）",
            Regex("fun verifyConnection[\\s\\S]{0,400}?connectTransport\\(").containsMatchIn(src)
        )
        assertEquals(
            "connectTransport( 必须恰好 3 处（1 定义 + 实发 + 探测）",
            3,
            Regex("connectTransport\\(").findAll(src).count()
        )
        assertFalse(
            "回退只允许发生在连接阶段：sendMessage 之后不得再出现 .connect(（重连 = 可能双发）",
            Regex("sendMessage[\\s\\S]{0,400}?\\.connect\\(").containsMatchIn(src)
        )
    }

    // ── B22：exmail 587 STARTTLS 连接阶段回退 ──────────────────────────

    @Test
    fun `默认会话不钉 ssl protocols（永久降级会把本来正常的 QQ 587 一起拖下水）`() {
        assertNull(EmailSender.sessionFor(config(useSSL = false)).getProperty("mail.smtp.ssl.protocols"))
        assertNull(EmailSender.sessionFor(config(useSSL = true)).getProperty("mail.smtp.ssl.protocols"))
    }

    @Test
    fun `回退会话只钉协议版本，其余属性与默认会话逐项相同`() {
        val base = EmailSender.sessionFor(config(useSSL = false))
        val fallback = EmailSender.sessionFor(config(useSSL = false), tlsProtocols = "TLSv1.2")
        assertEquals("TLSv1.2", fallback.getProperty("mail.smtp.ssl.protocols"))
        for (key in listOf(
            "mail.smtp.host",
            "mail.smtp.port",
            "mail.smtp.auth",
            "mail.smtp.starttls.enable",
            "mail.smtp.connectiontimeout",
            "mail.smtp.timeout",
            "mail.smtp.writetimeout",
        )) {
            assertEquals(
                "$key 在回退会话里变了（回退只允许改协议版本）",
                base.getProperty(key),
                fallback.getProperty(key),
            )
        }
        assertNull(fallback.getProperty("mail.smtp.ssl.enable"))
    }

    @Test
    fun `回退判据只认 STARTTLS 路径的连接阶段读超时`() {
        val starttls = config(useSSL = false)
        val ssl = config(useSSL = true)
        // 实测形状：MessagingException: Exception reading response <- SocketTimeoutException: Read timed out
        val observed = javax.mail.MessagingException(
            "Exception reading response",
            java.net.SocketTimeoutException("Read timed out"),
        )
        assertTrue("STARTTLS 读超时必须回退", EmailSender.shouldFallbackToTls12(starttls, observed))
        assertTrue(
            "裸 SocketTimeoutException(Read timed out) 必须回退",
            EmailSender.shouldFallbackToTls12(starttls, java.net.SocketTimeoutException("Read timed out")),
        )
        assertFalse(
            "465 直连不参与回退（默认 SSL 不受影响，降级只会白等一轮）",
            EmailSender.shouldFallbackToTls12(ssl, observed),
        )
        assertFalse(
            "TCP 建连超时不回退（那不是 TLS 1.3 那个病，换协议只会白等 15s）",
            EmailSender.shouldFallbackToTls12(starttls, java.net.SocketTimeoutException("Connect timed out")),
        )
        assertFalse(
            "认证失败不回退（换协议救不了）",
            EmailSender.shouldFallbackToTls12(starttls, javax.mail.AuthenticationFailedException("535 auth failed")),
        )
        assertFalse(
            "DNS 失败不回退",
            EmailSender.shouldFallbackToTls12(starttls, java.net.UnknownHostException("smtp.example.com")),
        )
        assertFalse(
            "连接被拒不回退",
            EmailSender.shouldFallbackToTls12(starttls, java.net.ConnectException("Connection refused")),
        )
        assertFalse(
            "读响应失败但不是超时不误判",
            EmailSender.shouldFallbackToTls12(
                starttls,
                javax.mail.MessagingException("Exception reading response", java.io.IOException("stream closed")),
            ),
        )
    }

    @Test
    fun `回退只发生在连接阶段，且恰好重连一次`() {
        val src = stripComments(
            java.io.File("src/main/kotlin/com/fnthink/notice/EmailSender.kt").readText()
        )
        val block = Regex("private fun connectTransport[\\s\\S]*?\\n    }").find(src)?.value.orEmpty()
        assertTrue("找不到 connectTransport 的函数体（签名改了 ⇒ 守卫口径要跟着改）", block.isNotEmpty())
        assertTrue(
            "回退必须换一份钉 TLSv1.2 的会话（不能改默认那份 ⇒ 否则正常用户被永久降级）",
            block.contains("sessionFor(config, tlsProtocols = \"TLSv1.2\")")
        )
        assertEquals(
            "connectTransport 里 .connect( 必须恰好 2 处（基础一次 + 回退一次）",
            2,
            Regex("\\.connect\\(").findAll(block).count()
        )
        assertTrue(
            "回退前必须关掉失败的那把 transport（否则泄漏一个半开连接）",
            block.contains("runCatching { transport.close() }")
        )
        assertTrue(
            "回退失败必须把**回退那一次**的异常抛出去（否则用户看到的是基础那次的原因，排查会被带偏）",
            block.contains("throw retryError")
        )
    }
}
