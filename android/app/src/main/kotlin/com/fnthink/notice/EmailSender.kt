package com.fnthink.notice

import android.util.Log
import kotlinx.coroutines.*
import java.util.*
import javax.mail.*
import javax.mail.internet.*

// / SMTP 邮件发送器
// /
// / 使用 javax.mail 实现，支持 SSL 直连(465) 和 STARTTLS(587)。
// / 在后台协程中异步发送，不阻塞通知处理流程。
object EmailSender {

    private const val TAG = "EmailSender"

    /**
     * 用户没填主题模板时**实际发出去**的主题。
     *
     * 提到常量并由 JVM 测试钉住，是因为界面上预置档位「默认」的正文（ARB
     * `emailPresetSubjectDefault`）必须与它同源 —— 不一致的表现是"点这个芯片和
     * 什么都不填，得到两封不一样的邮件"，而两侧各自都不会报错
     * （跨语言守卫见 `channel_descriptor_export_contract_test.dart`）。
     */
    internal const val DEFAULT_SUBJECT = "🔔 %appName% — %title%"

    /**
     * 用户没填正文模板时的默认正文（文案唯一作者在 `I18n`，按当前语言取）。
     * `%subTextLine` 是**整行开关**：有副标题时替换成一行副标题，没有时**连行一起删掉**
     * （不是留一个空行，也不是留占位符原文）。
     */
    internal fun defaultBodyTemplate(): String = I18n.msg("email.bodyDefault")

    data class EmailConfig(
        /** 可用性记账与主备路由的键（与 Dart 侧 `channel_health_email_<id>` 同源） */
        val id: String = "",
        val smtpHost: String,
        val smtpPort: Int,
        val username: String,
        val password: String,
        val fromEmail: String,
        val toEmails: List<String>,
        val useSSL: Boolean,
        val subjectTemplate: String? = null,
        val bodyTemplate: String? = null,
        /** T12 主备角色；`NONE` 由 `EmailManager.getEnabledConfigs()` 挡掉（发送侧唯一入口）。 */
        val role: ChannelRole = ChannelRole.PRIMARY
    )

    /**
     * 授权码**读不到**（加密存储不可用 / 这条 id 压根没存过密码）⇒ **拒发**。
     *
     * 组 3.1 判据②：写侧早已 fail-closed（`EmailManager.saveChannels` 不落明文并把
     * `secure: false` 回报给界面），但读侧一直是 `passwords[id] ?: ""` —— 拿**空密码**
     * 去连服务器。两个后果：① 失败原因被报成「认证失败，请检查账号和授权码是否正确」，
     * 用户会回去重填授权码，而真正的原因（加密存储坏了 / 这条通道的密码没同步过去）
     * 被那句文案盖住；② 宽松的服务端可能放行空密码。两条都是"静默用空密码"。
     *
     * 放在 [sendEmail] 这一个咽喉上：实发、测试、重放三条路都从那里走。
     */
    class MissingPasswordException : Exception("SMTP password is unavailable")

    /**
     * 发送通知邮件（失败自动重试 1 次，错误经分类后回传，供历史失败原因展示）。
     *
     * T243：回调带 [subject]/[body]（本次渲染成品）与 [retryable]（是否瞬时类失败）——
     * 调用方据此决定是否入邮件自动重放队列；把成品带出来而不是让调用方重排模板，
     * 是同一封信"入队的那份"与"失败的那份"必须逐字相同（重放不再重排模板）。
     */
    fun sendNotification(
        configs: List<EmailConfig>,
        info: NotificationInfo,
        scope: CoroutineScope,
        onResult: ((config: EmailConfig, subject: String, body: String, success: Boolean, message: String, retryable: Boolean) -> Unit)? = null
    ) {
        for (config in configs) {
            scope.launch(Dispatchers.IO) {
                // R377：渲染也放进 try —— 之前 buildSubject/buildEmailBody 在 try 之外，
                // 一旦渲染抛异常协程直接失败，onResult 永不回调，聚合轮次会永远等这一族。
                var subject = ""
                var body = ""
                try {
                    subject = buildSubject(config, info)
                    body = buildEmailBody(config, info)
                    sendEmail(config, subject, body)
                    Log.d(TAG, "邮件发送成功 → ${config.toEmails.joinToString()}")
                    onResult?.invoke(
                        config, subject, body, true, I18n.msg("email.sent"), false,
                    )
                } catch (e: Exception) {
                    // 网络抖动类失败重试 1 次（指数退避 2s）；配置类失败（认证/地址错误）重试无意义，直接报错
                    val transient = isTransientFailure(e)
                    if (transient) {
                        try {
                            delay(2000)
                            sendEmail(config, subject, body)
                            Log.d(TAG, "邮件重试成功 → ${config.toEmails.joinToString()}")
                            onResult?.invoke(
                                config, subject, body, true,
                                I18n.msg("email.sentRetry"), false,
                            )
                            return@launch
                        } catch (retry: Exception) {
                            Log.e(TAG, "邮件重试仍失败: ${retry.message}", retry)
                        }
                    }
                    val msg = classifyError(e)
                    Log.e(TAG, "邮件发送失败: $msg", e)
                    onResult?.invoke(config, subject, body, false, msg, transient)
                }
            }
        }
    }

    /** 是否属于"重试可能成功"的临时性失败（网络/超时/服务端 4xx 临时拒绝） */
    private fun isTransientFailure(e: Exception): Boolean {
        return e is java.net.SocketTimeoutException ||
            e is java.net.ConnectException ||
            e is java.net.UnknownHostException ||
            e is javax.net.ssl.SSLException ||
            (e is javax.mail.MessagingException && e.message.orEmpty()
                .matches(Regex("(?i).*(connect|timed out|temporary|421).*")))
    }

    /** 发送测试邮件，返回 Pair(success, message) */
    fun sendTestEmail(config: EmailConfig): Pair<Boolean, String> {
        return try {
            val subject = I18n.msg("email.testSubject")
            val body = I18n.msgf(
                "email.testBody",
                Date(),
                "${config.smtpHost}:${config.smtpPort}",
                config.fromEmail,
                config.toEmails.joinToString(),
            )
            sendEmail(config, subject, body)
            Log.d(TAG, "测试邮件发送成功")
            Pair(true, I18n.msg("email.testSent"))
        } catch (e: Exception) {
            val msg = classifyError(e)
            Log.e(TAG, msg, e)
            Pair(false, msg)
        }
    }

    /**
     * SMTP 异常统一分类（D1）：测试邮件与通知邮件共用同一套错误文案，
     * 分类后的原因经 DeliveryNotifier 写入历史失败原因字段，与 webhook 链路一致。
     */
    fun classifyError(e: Exception): String {
        return when (e) {
            // 读不到授权码 ≠ 认证失败：那句「请检查账号和授权码」会把人引到错的地方。
            is MissingPasswordException -> I18n.msg("email.passwordMissing")
            is AuthenticationFailedException -> I18n.msg("email.authFailed")
            is javax.net.ssl.SSLHandshakeException -> I18n.msg("email.sslFailed")
            is java.net.ConnectException -> I18n.msg("email.connectFailed")
            is java.net.SocketTimeoutException -> I18n.msg("email.timeout")
            is java.net.UnknownHostException -> I18n.msg("email.dnsFailed")
            is javax.mail.SendFailedException ->
                I18n.msgf("email.rejected", e.message.orEmpty().take(80))
            is javax.mail.MessagingException -> {
                val rawMsg = e.message.orEmpty()
                when {
                    rawMsg.contains("530", ignoreCase = true) ->
                        I18n.msg("email.smtp530")
                    rawMsg.contains("534", ignoreCase = true) || rawMsg.contains("535", ignoreCase = true) ->
                        I18n.msg("email.smtp535")
                    rawMsg.contains("550", ignoreCase = true) ->
                        I18n.msg("email.smtp550")
                    rawMsg.contains("553", ignoreCase = true) ->
                        I18n.msg("email.smtp553")
                    rawMsg.contains("554", ignoreCase = true) ->
                        I18n.msg("email.smtp554")
                    rawMsg.contains("421", ignoreCase = true) ->
                        I18n.msg("email.smtp421")
                    rawMsg.contains("450", ignoreCase = true) ->
                        I18n.msg("email.smtp450")
                    rawMsg.contains("504", ignoreCase = true) ->
                        I18n.msg("email.smtp504")
                    rawMsg.contains("Connection refused", ignoreCase = true) ->
                        I18n.msg("email.connRefused")
                    rawMsg.contains("UnknownHost", ignoreCase = true) || rawMsg.contains("Unable to resolve host", ignoreCase = true) ->
                        I18n.msg("email.dnsFailed")
                    rawMsg.contains("connect", ignoreCase = true) && rawMsg.contains("timed out", ignoreCase = true) ->
                        I18n.msg("email.timeout")
                    else -> I18n.msgf("email.sendFailed", rawMsg.take(80))
                }
            }
            else -> I18n.msgf("email.sendFailedShort", e.message.orEmpty().take(80))
        }
    }

    /**
     * 非侵入探测的结论：通不通、给人看的那一句、以及**是不是认证失败**。
     *
     * `authFailure` 单独占一格，是因为调用方（Dart 的探测调度）要拿它决定「要不要进冷却」，
     * 而它只看得到 [message] 那句中文 —— 让它去匹配措辞就成了第二份口径：文案一改，
     * 冷却静默失效，而失效方向恰好是「又开始频繁认证」（那正是要防的事）。
     */
    data class ProbeOutcome(
        val ok: Boolean,
        val message: String,
        val authFailure: Boolean,
    )

    /**
     * 认证类失败：**会引来厂商临时封禁的那一类**（授权码错、账号被拒），与「连不上／超时」分开。
     *
     * 判据与 [classifyError] 里那几臂同源（530／534／535 与 AuthenticationFailedException），
     * 这样「探测说通而实发失败」那类分裂就少一处能藏身的地方。
     */
    fun isAuthFailure(e: Exception): Boolean =
        when (e) {
            is AuthenticationFailedException -> true
            is MessagingException -> {
                val raw = e.message.orEmpty()
                raw.contains("530", ignoreCase = true) ||
                    raw.contains("534", ignoreCase = true) ||
                    raw.contains("535", ignoreCase = true)
            }
            else -> false
        }

    /**
     * 6e 非侵入探测：**只握手 + 认证，不投递任何邮件**。
     *
     * 为什么要有第三条路：`sendTestEmail` 会真的发出一封信 —— 用户只是想确认
     * "这组授权码对不对"，不该给收件人造成一封测试信；正因如此，邮件页此前
     * **没有任何自动化手段**能刷新通道状态（只能靠人点「测试」）。
     * ⚠ 与 webhook 侧的 `probeChannelHealth` 不同，这条**会真的走到厂商服务器并认证**，
     * 所以调用方必须只在"用户进页面 + 缓存超过 staleness"或用户主动点测试时触发，
     * 不得做成轮询（QQ/163 对连续认证失败有临时封禁）。
     * ⚠ T115 护栏②：认证失败之后 **Dart 侧还会再挡一道冷却**（见
     * `ChannelProbeService.authCooldown`）—— 那一侧只看得到这一发回传的 `authFailure`
     * 布尔（判据住在这一侧，因为它看得见异常类型），而界面那一句「多久可以再试」归界面。
     */

    fun verifyConnection(config: EmailConfig): ProbeOutcome {
        return try {
            // 与实发共用 [connectTransport]：探测与实发的连接口径必须逐字相同 —— 只给实发加
            // B22 回退会造出「探测说通、真发不通」的反向分裂，而那种分裂在界面上只是徽标与
            // 实收不一致，没有任何报错。
            val transport = connectTransport(config, sessionFor(config))
            runCatching { transport.close() }
            ProbeOutcome(true, I18n.msg("email.probeOk"), false)
        } catch (e: Exception) {
            val msg = classifyError(e)
            Log.e(TAG, "SMTP 探测失败: $msg", e)
            ProbeOutcome(false, msg, isAuthFailure(e))
        }
    }

    /**
     * 邮件会话（props + 认证器）的**唯一构造点**：实发、测试、非侵入探测三条路
     * 必须用同一份 SSL/STARTTLS 口径，否则"探测说通、实发不通"这类分裂无法避免。
     *
     * [tlsProtocols] 默认 null = **不加** `mail.smtp.ssl.protocols`（沿用 JVM 默认协商）。
     * 只有 B22 的连接阶段回退会显式传 `"TLSv1.2"` —— 永久钉死会把本来正常的 QQ 587
     * 用户一起降级，所以它只能是「第二次连接」的那一份会话，不能是默认那一份。
     */
    internal fun sessionFor(config: EmailConfig, tlsProtocols: String? = null): Session {
        val props = Properties().apply {
            put("mail.smtp.host", config.smtpHost)
            put("mail.smtp.port", config.smtpPort.toString())
            put("mail.smtp.auth", "true")

            if (config.useSSL) {
                put("mail.smtp.ssl.enable", "true")
                put("mail.smtp.socketFactory.port", config.smtpPort.toString())
                put("mail.smtp.socketFactory.class", "javax.net.ssl.SSLSocketFactory")
            } else {
                put("mail.smtp.starttls.enable", "true")
            }

            put("mail.smtp.connectiontimeout", "15000")
            put("mail.smtp.timeout", "15000")
            put("mail.smtp.writetimeout", "15000")

            // B22 回退专用：默认不写 ⇒ 默认会话仍走 JVM 自动协商（不降级）。
            if (tlsProtocols != null) {
                put("mail.smtp.ssl.protocols", tlsProtocols)
            }
        }

        return Session.getInstance(props, object : Authenticator() {
            override fun getPasswordAuthentication(): PasswordAuthentication {
                return PasswordAuthentication(config.username, config.password)
            }
        })
    }

    /**
     * B22：exmail 的 587 STARTTLS 在 JVM 协商到 TLS 1.3 时，服务器对「TLS 之后的第二个
     * EHLO」**不回任何字节** ⇒ 连接阶段读超时（≈16s，多次复现；纯 JVM socket 版同样卡 ⇒
     * 与 JavaMail 会话形状无关）。同机 Python（同样协商 TLS 1.3）四种组合全部正常，临时会话
     * 钉 `mail.smtp.ssl.protocols=TLSv1.2` 后 3.8s 真发成功 ⇒ 病根在 JVM 侧的握手后时序。
     *
     * 回退只在**连接阶段**做一次：
     * - 只对 STARTTLS 路径（`useSSL == false`）—— 465 直连默认不受影响，降级只会白等一轮；
     * - 只在 connect 抛**读超时**时换一份钉 TLSv1.2 的会话再连一次；
     * - connect 成功之后的任何失败**不回退**（那时已经在发信路上，重连 = 可能双发）；
     * - 认证失败 / DNS / 连接被拒一律原样抛出（换协议救不了，只白等一轮）。
     *
     * 实发与探测共用这一个入口 —— 只给实发加回退会造出「探测说通、真发不通」的反向分裂。
     */
    private fun connectTransport(config: EmailConfig, session: Session): Transport {
        val transport = session.getTransport("smtp")
        try {
            transport.connect(config.smtpHost, config.smtpPort, config.username, config.password)
            return transport
        } catch (e: Exception) {
            runCatching { transport.close() }
            if (!shouldFallbackToTls12(config, e)) throw e
            Log.w(
                TAG,
                "STARTTLS connect read-timed-out on ${config.smtpHost}:${config.smtpPort}; retry once with TLSv1.2",
            )
            val retry = sessionFor(config, tlsProtocols = "TLSv1.2").getTransport("smtp")
            try {
                retry.connect(config.smtpHost, config.smtpPort, config.username, config.password)
                return retry
            } catch (retryError: Exception) {
                runCatching { retry.close() }
                throw retryError
            }
        }
    }

    /**
     * B22 回退判据：**STARTTLS 路径 + 连接阶段读超时**。
     *
     * 读超时认 `SocketTimeoutException` 且 message 含 "read"（JavaMail 实际抛的是
     * `MessagingException: Exception reading response <- SocketTimeoutException: Read timed out`）。
     * `Connect timed out`（TCP 建连超时）**不算** —— 那不是 TLS 1.3 那个病，换协议只会白等 15s。
     *
     * 代价说明：读超时若发生在 AUTH 途中，回退会多一次认证尝试（不是连续认证**失败**，
     * 服务器是卡住没回话，不会计入厂商的封禁计数）。
     */
    internal fun shouldFallbackToTls12(config: EmailConfig, e: Throwable): Boolean {
        if (config.useSSL) return false
        var cur: Throwable? = e
        var depth = 0
        while (cur != null && depth < 8) {
            if (cur is java.net.SocketTimeoutException &&
                cur.message.orEmpty().contains("read", ignoreCase = true)
            ) {
                return true
            }
            cur = cur.cause
            depth++
        }
        return false
    }

    private fun sendEmail(config: EmailConfig, subject: String, body: String) {
        // 组 3.1 判据②：授权码读不到就拒发，绝不拿空密码去连 —— 理由见 [MissingPasswordException]。
        // 必须在 sessionFor / 连接 **之前**：挪到后面就等于"先连了再说"。
        if (config.password.isEmpty()) throw MissingPasswordException()

        val session = sessionFor(config)

        val message = MimeMessage(session).apply {
            setFrom(InternetAddress(config.fromEmail))
            config.toEmails.forEach { recipient ->
                addRecipient(Message.RecipientType.TO, InternetAddress(recipient))
            }
            this.subject = subject
            setText(body, "UTF-8")
            setHeader("X-Mailer", "NoticeTransmit/1.0")
            setHeader("X-Priority", "3")
        }

        // 显式 transport 而不是 Transport.send：后者把「连接」与「发信」糊成一步，连接阶段的
        // 读超时就没法单独识别（B22 回退必须只发生在连接阶段，见 [connectTransport]）。
        // 其余口径与 Transport.send 一致：sendMessage 内部会在未保存时调 saveChanges()，
        // 收件人为空同样抛 SendFailedException("No recipient addresses")。
        val transport = connectTransport(config, session)
        try {
            transport.sendMessage(message, message.allRecipients)
        } finally {
            runCatching { transport.close() }
        }
    }

    /**
     * T243 重放专用入口：把队列里**渲染好的** subject/body 原样再寄一遍。
     * 返回 (成功?, 分类后的原因)——成功与否由异常路径判定，原因复用 [classifyError]
     * 与实发/测试同一套文案。
     */
    fun resend(config: EmailConfig, subject: String, body: String): Pair<Boolean, String> {
        return try {
            sendEmail(config, subject, body)
            Pair(true, I18n.msg("email.sent"))
        } catch (e: Exception) {
            // message 可能为 null（如 NetworkOnMainThreadException）——带异常类名，
            // 否则历史/日志只剩一句空文案无从排查
            val msg = classifyError(e)
            Log.e(TAG, "邮件重放失败: $msg", e)
            Pair(false, msg)
        }
    }

    /**
     * 模板变量替换，支持主题模板与正文模板。
     *
     * `internal` 而不是 `private`：这是**纯函数**，却是 T09 证据矩阵里"邮件的构造载荷"
     * 那一列唯一的被测对象（此前邮件渲染零证据 —— 变量表与 `%subTextLine` 删行都在
     * private 里，改坏了没有任何一处会红）。不开测试缝就只能把那两类缺陷留到人眼验收。
     */
    internal fun applyTemplate(template: String, info: NotificationInfo): String {
        val rendered = template
            .replace("%appName%", info.appName)
            .replace("%title%", info.title)
            .replace("%content%", info.content)
            .replace("%subText%", info.subText)
            .replace("%packageName%", info.packageName)
            .replace("%deviceName%", info.deviceName)
            .replace("%time%", info.time)
            .replace("%postTime%", info.postTime.toString())
            .replace("%type%", info.type)
            // T186 片1：设备态变量（读不到为空串）
            .replace("%battery%", info.batteryPercent?.toString() ?: "")
            .replace("%network%", info.networkType)
            .replace("%date%", java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.getDefault()).format(Date()))
            .replace("%datetime%", java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", java.util.Locale.getDefault()).format(Date()))
        // 名单外的占位符清成空串（口径与 TemplateEngine.render 完全一致），并留一条日志。
        val stripped = TemplateEngine.stripUnknownPlaceholders(rendered)
        if (stripped.removed.isNotEmpty()) {
            Log.w(TAG, "email template has unknown placeholders, cleaned: ${stripped.removed.joinToString()}")
        }
        return stripped.text
    }

    internal fun buildSubject(config: EmailConfig, info: NotificationInfo): String {
        val template = config.subjectTemplate ?: DEFAULT_SUBJECT
        return applyTemplate(template, info)
    }

    internal fun buildEmailBody(config: EmailConfig, info: NotificationInfo): String {
        val template = config.bodyTemplate?.ifBlank { null } ?: defaultBodyTemplate()
        val body = applyTemplate(template, info)
        return if (info.subText.isNotEmpty()) {
            body.replace(
                "%subTextLine",
                I18n.msgf("email.subTextLine", info.subText) + "\n",
            )
        } else {
            body.lines().filter { !it.contains("%subTextLine") }.joinToString("\n")
        }
    }

    private fun List<String>.joinToString(): String = joinToString(", ")
}
