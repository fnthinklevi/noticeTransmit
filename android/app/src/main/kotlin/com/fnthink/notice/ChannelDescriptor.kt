package com.fnthink.notice

/**
 * 通道描述符的**声明位**（第 4 步引入）。
 *
 * 这些类型不承载行为，只把过去散落在 `when (type)` 里的**事实**变成表里的数据：
 * - [SignatureScheme]：原 `WebhookSigner.sign` 的 12 臂 `when`（漏一臂就编译不过 = 强制改动点）
 * - [ChannelTransport]：原 `WebhookSender.sendToSingleUrl` 里 5 个 `if (cfg.type == ...)` 早退分支
 * - `legacyTokens`：原 `ConfigManager.parseWebhookType` 的字符串 + 数字 `"0".."11"` 映射表
 * - 正文上限：原散在 `buildTelegramMessage` / `truncateForDiscord` 里的魔数
 *
 * 判据（守卫测试 [ChannelDescriptorContractTest] 逐条锁）：**新增一个通道时，
 * 除 `WebhookType` 枚举与本表外，不得再有需要动的生产代码**。
 * `WebhookType` 保留是因为它是跨进程身份（`RetryQueue` 持久化 `.name`、
 * `DeliveryNotifier` 广播 `.name`、送达日志键 `parse:<idx>:<TYPE>:<code>`），
 * 换成字符串键属于独立的破坏性变更，不在本步范围。
 *
 * ⚠ 中文原因串（[ChannelTransport.missingParamReason] 等）暂存在本表：
 * 它们原本是 `WebhookSender` 里的字面量，搬进表里只是把"第二处真相"合并到"唯一一处"。
 * 第 5 步连同 `MainActivity` 的 typeLabel 一起改走资源 id / ARB。
 */

/** 签名方案：`WebhookSigner` 按此声明分派，不再按平台名分支。 */
internal enum class SignatureScheme {
    /** 不签名（Telegram/Bark/Server酱/PushPlus/Slack/Discord：凭据在 URL 或 body 里） */
    NONE,

    /**
     * URL 追加 `&timestamp=<ts>&sign=<urlencoded base64>`；
     * HMAC 的 key = secret、data = `"<ts>\n<secret>"`。企微与钉钉**只差时间戳单位**
     * （企微秒、钉钉毫秒），所以拆成两个值而不是加参数——避免出现"半个枚举值"。
     */
    URL_TIMESTAMP_SECONDS,
    URL_TIMESTAMP_MILLIS,

    /**
     * 飞书：在 JSON 顶层注入 `timestamp` + `sign`；
     * HMAC 的 key = `"<ts>\n<secret>"`、data = 空字节串（与钉钉/企微**正好相反**，
     * 用错算法平台返回 code 19021 Sign match fail）。
     */
    FEISHU_PAYLOAD_JSON,

    /** 通用 webhook：HTTP 头 `X-Signature: sha256=<hex(HMAC(body, secret))>` + `X-Timestamp` */
    HEADER_HEX_BODY,

    /** ntfy：secret 是访问令牌，以 `Authorization: Bearer <secret>` 传递（不参与签名） */
    BEARER_HEADER,
}

/** 凭据/参数从哪儿取、缺失时怎么办。 */
internal enum class UrlParam { NONE, CHAT_ID, TOKEN }

/**
 * 自定义模板（`message_format` + `message_template`）对该通道是否生效。
 *
 * 重构前这件事是靠 `sendToSingleUrl` 里的**早退顺序**偶然形成的：
 * NTFY/GOTIFY/SERVER_CHAN/PUSH_PLUS 在模板代码之前就 return 了，所以用户在界面上
 * 选的格式与模板对它们**静默不生效**。改成显式声明，行为保持不变，但事实可见。
 */
internal enum class TemplateSupport {
    /** 走平台模板包装（企微/钉钉/飞书 text/markdown 等；无 platformPayload 的等于无包装） */
    STANDARD,

    /** 通用 webhook：渲染结果原样作为请求体，并采用该格式自己的 content-type */
    RAW_BODY,

    /** 模板一律不生效（正文形状由平台强约束，或正文由 [ChannelTransport.bodyOverride] 决定） */
    DISABLED,
}

/** [ChannelTransport.bodyOverride] 的入参（实发正文只用到这几个字段，故不复用 NotifyInput） */
internal class BodyInput(
    val title: String,
    val content: String,
    val time: String,
    val deviceName: String,
    val url: String,
)

/**
 * 发送层的通道事实。全部默认值 = "普通 JSON webhook"，因此**大多数通道不需要写这一段**。
 */
/**
 * HTTP 方法的词表（T188 片1）。
 *
 * ⚠ 这里是**唯一作者**：界面 offered 的名单、发送层认得的名单、缺省值都从这三枚常量派生。
 * Dart 侧不存第二份（与 `TemplateEngine.formatOptions` 同一条纪律 —— 加一档只改原生，
 * 界面跟着走；反过来两处各写一份的话，"界面上能选但发不出去"没人会红）。
 *
 * [configurable] 只给**通用 webhook**（自建网关、私有变体服务）用：平台通道的请求方法是
 * 平台契约的一部分，让它可改只会制造"用户以为是配置问题"的错判 —— 那份名单在描述符里
 * 是空的，UI 与发送层都因此不接这个字段（见 `ChannelTransport.httpMethodOptions`）。
 *
 * [bodyless] 单独立出来是因为 OkHttp 对 `GET/HEAD` 带请求体会直接抛
 * `IllegalArgumentException`（"GET/HEAD does not support request bodies"）——
 * 漏掉这一判的表现是"选了 GET 就 100% 崩溃"，而不是"发了一个空 body"。
 */
internal object HttpMethods {
    const val DEFAULT = "POST"

    /** 描述符可对外提供的档位（顺序即界面顺序）。 */
    val configurable = listOf("GET", "POST", "PUT", "PATCH", "DELETE")

    /** 这两个方法**必须**不带请求体（OkHttp 的硬约束）。 */
    val bodyless = setOf("GET", "HEAD")

    fun isBodyless(method: String): Boolean = bodyless.contains(method.trim().uppercase())

    /** 归一化：trim + 大写；空串回落到 [DEFAULT]。**不**在这里判合法性（合法性由描述符判）。 */
    fun normalize(raw: String?): String {
        val v = raw?.trim()?.uppercase()?.takeIf { it.isNotEmpty() }
        return v ?: DEFAULT
    }
}

/**
 * T188 片1 第②刀：自定义请求头的**唯一裁决点**（白名单）。
 *
 * 为什么要有它：`headers` 一开放，用户就拿到了"直接改 HTTP 请求"的一小截能力。
 * 其中有几类头**不该由用户填**，而且填了往往不会报错、只会发出一个别的请求：
 *  - `host` / `content-length` / `transfer-encoding` / `connection` / `upgrade` / `te` /
 *    `trailer` / `expect` 由 HTTP 栈掌管（覆盖它们等于让 OkHttp 与请求体长度打架）；
 *  - `content-type` 由模板格式决定（`ChannelDispatch.plan` 会按 raw 格式给），
 *    用户再填一个就是同一请求里两套说法；
 *  - `x-signature` / `x-timestamp` 由本机签名层写（`WebhookSigner`），用户填了会被覆盖，
 *    而"被覆盖"比"被拒绝"更难查。
 *
 * ⚠ 只做**头**这一层：危险的是"谁来写这个请求"，不是"头里的内容"。
 *   `authorization` 是允许的（自建网关常用它），且通用通道不走 ntfy 那条 Bearer 分支。
 * ⚠ 拒绝是**静默丢弃**在这里，调用方（配置页）要用 [sanitize] 的 `rejected` 说出来 ——
 *   静默丢弃的表现是"我明明填了，对面没收到"，与"根本没填"长得一样。
 */
internal object HttpHeaders {
    /** 一次最多带几个（再多就不是"补一个网关要的头"，而是把整条请求搬进配置）。 */
    const val MAX_HEADERS = 8

    const val MAX_NAME_LENGTH = 64
    const val MAX_VALUE_LENGTH = 512

    /** 由 HTTP 栈 / 本机签名层掌管的头（见对象注释）。 */
    val forbidden = setOf(
        "host",
        "content-length",
        "transfer-encoding",
        "connection",
        "upgrade",
        "te",
        "trailer",
        "expect",
        "content-type",
        "x-signature",
        "x-timestamp",
    )

    /** 头名合法字符（RFC 7230 tchar；`:`、空格、换行都不在里面）。 */
    private fun isTokenChar(ch: Char): Boolean =
        ch.isLetterOrDigit() || ch in "!#$%&'*+-.^_`|~"

    class Sanitized(
        val accepted: Map<String, String>,
        /** 被丢掉的**原始头名**（按输入顺序）—— 界面据此说"这几条没带上"。 */
        val rejected: List<String>,
    )

    fun sanitize(raw: Map<String, String>?): Sanitized {
        if (raw == null || raw.isEmpty()) return Sanitized(emptyMap(), emptyList())
        val accepted = LinkedHashMap<String, String>()
        val rejected = mutableListOf<String>()
        for ((rawName, rawValue) in raw) {
            val name = rawName.trim()
            val value = rawValue.trim()
            when {
                name.isEmpty() || value.isEmpty() -> rejected.add(rawName)
                name.length > MAX_NAME_LENGTH || value.length > MAX_VALUE_LENGTH ->
                    rejected.add(rawName)
                name.all(::isTokenChar).not() -> rejected.add(rawName)
                name.lowercase() in forbidden -> rejected.add(rawName)
                else -> {
                    // 同名（大小写不敏感）以**后写的值**为准：用户在界面上改过的那一条就该赢。
                    accepted.keys.firstOrNull { it.equals(name, ignoreCase = true) }
                        ?.let { accepted.remove(it) }
                    if (accepted.size >= MAX_HEADERS) {
                        rejected.add(rawName)
                    } else {
                        accepted[name] = value
                    }
                }
            }
        }
        return Sanitized(accepted, rejected)
    }

    /** 只要发得出去的那几条（配置解析与 plan 裁决共用这一份）。 */
    fun normalize(raw: Map<String, String>?): Map<String, String> = sanitize(raw).accepted

    /**
     * B23④：应用通道的 `Authorization` 是**当时的 access_token**（飞书走 `Bearer …`）。
     * 重放路径不用它 —— `AppChannelSender.replayStoredInternal` 会重算 `sendTarget` 换一份
     * 新 token —— 但它会随队列落进加密存储。凭据落盘这件事本身该收紧：入队前剔掉。
     *
     * ⚠ **只给应用通道用**：通用通道的 `authorization` 是用户自己配的网关凭据（见对象注释
     * 「`authorization` 是允许的（自建网关常用它）」），重放必须带着它，剔掉会静默丢鉴权。
     */
    fun withoutAuthorization(raw: Map<String, String>?): Map<String, String> =
        normalize(raw).filterKeys { !it.equals("authorization", ignoreCase = true) }
}

internal class ChannelTransport(
    /** null = 用 `NetworkClient` 的默认 JSON content-type */
    val contentType: String? = null,

    /**
     * 请求路径后缀（Gotify 用 `/message`）。
     * 与 [secretAsQueryToken] 配合：真实 URL = `trimEnd('/') + pathSuffix + "?token=<secret>"`。
     */
    val pathSuffix: String? = null,

    /** secret 以 URL query `token=` 传（Gotify）；true 时**不得**再把 secret 交给签名层（会二次签名） */
    val secretAsQueryToken: Boolean = false,

    /** secret 为必填（缺失即早失败，不发请求） */
    val secretRequired: Boolean = false,

    /** 必须能从 URL query 里取到该参数，否则早失败 */
    val requiredUrlParam: UrlParam = UrlParam.NONE,

    /** 早失败时给用户的中文原因（原 WebhookSender 分支里的字面量，逐字保留） */
    val missingParamReason: String? = null,

    /**
     * 实发正文覆写（Server酱 的表单正文、PushPlus 的带 token 正文）。
     *
     * ⚠ 非 null 即表示「该通道**实发正文 ≠ 描述符 notify 产出的 JSON**」——这是既成事实，
     * 不是本步引入的。此前它藏在 `WebhookSender` 的两个 `if (cfg.type == ...)` 里，
     * 于是快照里的 `notify|SERVER_CHAN` 描述的是一条生产上永不发送的正文（**快照虚覆盖了不存在的行为**）。
     * 现在它进声明位，并由快照额外锁 `body|<TYPE>` 两条，覆盖关系才与运行时一致。
     */
    val bodyOverride: ((BodyInput) -> String)? = null,

    /** 自定义模板策略（默认走平台包装）。见 [TemplateSupport]。 */
    val templateSupport: TemplateSupport = TemplateSupport.STANDARD,

    /**
     * 正文上限（**字符**，代理项对安全；Telegram 4096 / Discord 2000）。
     * null = 不截断。数值只在 [ChannelLimits] 里定义一次，载荷 lambda 与本字段共用同一常量。
     */
    val textLimitChars: Int? = null,

    /**
     * 该方法允许用户改请求方法的档位（T188 片1）；**空 = 不给改**（12 类平台通道全是空）。
     *
     * 写成描述符字段而不是在发送层写 `if (type == GENERIC)`：后者被
     * `productionCodeMustNotBranchOnWebhookTypeAgain` 明令禁止，而且新通道要改核心才能带上这条。
     * 消费方只有两处 —— `ChannelDispatch.plan`（按它过滤配置值）与 `capabilitiesOf`（派生能力位）。
     */
    val httpMethodOptions: List<String> = emptyList(),

    /**
     * 这一类通道允不允许用户自定义请求头（T188 片1 第②刀）。
     *
     * 与 [httpMethodOptions] 同一条纪律：平台通道的头是平台契约的一部分（企微要
     * `Content-Type: application/json`、ntfy 的鉴权头由本机签名层写），让用户再填一份
     * 只会造出"配置看着对、对面收到另一个请求"的现场 ⇒ 只有通用 webhook 为 true。
     *
     * 消费者与 [httpMethodOptions] 一致：`ChannelDispatch.plan`（按它过滤配置值）、
     * `capabilitiesOf`（派生能力位）、界面（决定露不露那一格）。
     */
    val customHeaders: Boolean = false,
)

/**
 * 表单字段类型：Dart 渲染器按它决定控件形态（键盘类型 / 遮罩 / 多行）与落库类型。
 *
 * T08-C 之前只有 TEXT/NUMBER 两值 —— 那是"应用通道只有三个文本框"的形状。邮件族第一次
 * 出现了开关（useSSL）、要遮罩的凭据（SMTP 授权码）、多行正文（bodyTemplate）与
 * 邮箱/主机两种键盘，所以补齐。**每个值都必须有渲染分支**：`kind` 落回 text 的表现是
 * "密码明文显示 / 开关画成输入框"，由 `ChannelFormRenderer` 的用例与
 * `channel_descriptor_export_contract_test` 的"未登记 kind 不得静默降级"一起钉。
 */
enum class FieldKind { TEXT, NUMBER, SWITCH, SECRET, MULTILINE, EMAIL_ADDRESS, HOST }

/**
 * 字段上的一个预置档位（点一下把模板正文填进该字段）。
 *
 * 只存 **ARB 资源名**，不存文案：正文曾经硬编码在 Dart 页面上（11 条中文字面量），
 * 于是英文界面点预置会往用户配置里写中文。现在文本只在 ARB 一处，语言跟着界面走。
 * [valueKey] = null 表示"清空该字段"（= 交回运行时默认，邮件正文的「默认」档位就是这种）。
 */
class FieldPreset(
    val labelKey: String,
    val valueKey: String? = null,
) {
    fun toMap(): Map<String, Any?> = mapOf("labelKey" to labelKey, "valueKey" to valueKey)
}

/**
 * 通道配置字段声明（应用通道的扩展参数、邮件族的连接参数）。
 *
 * ⚠ [labelKey]/[hintKey] 存的是 **Dart ARB 资源名**、不是文案：译文只在 ARB 一处。
 * 这里此前另存 `labelZh/labelEn/hintZh/hintEn` 四份字面量，已与 ARB 漂移
 * （agentid：Kotlin「应用 agentid」vs ARB「应用 agentid（纯数字）」），
 * 而且整份 schema 在生产代码里零消费者 —— Dart 表单是四处硬编码列表（第 5 步收口）。
 */
class FieldSpec(
    val key: String,
    val labelKey: String,
    val kind: FieldKind = FieldKind.TEXT,
    val required: Boolean = false,
    /** 留空时落库的默认值（touser=@all、receive_id_type=chat_id、agentid=0、smtpPort=465） */
    val defaultValue: String? = null,
    /** 输入框提示的 ARB 资源名；null = 不给提示 */
    val hintKey: String? = null,
    /** 预置档位（模板类字段才有）；空列表 = 界面不给档位按钮 */
    val presets: List<FieldPreset> = emptyList(),
) {
    /** MethodChannel 可序列化的 Map（不放 org.json 对象，Dart 侧拿不到） */
    fun toMap(): Map<String, Any?> = mapOf(
        "key" to key,
        "labelKey" to labelKey,
        "kind" to kind.name.lowercase(),
        "required" to required,
        "defaultValue" to defaultValue,
        "hintKey" to hintKey,
        // 空列表也发出去：Dart 侧要能区分"这字段没档位"与"描述符没拉到"
        // （后者不得把已存配置写空）。
        "presets" to presets.map { it.toMap() },
    )
}

/**
 * 能力位名字（导出给 Dart 的是**派生布尔**，不是平台名单）。
 *
 * 派生规则唯一定义在 `ChannelRegistry.capabilitiesOf` / `AppChannelRegistry.capabilitiesOf`。
 * Dart 侧只读这些名字决定表单显隐 —— 此前 `webhook_settings_page._supportsSigning`
 * 自带一份"排除 6 个平台"的黑名单，是原生签名表之外的第二处真相。
 */
object Capability {
    /** secret 字段承载真实凭据（HMAC 密钥 / Bearer 令牌 / App Token）⇒ UI 需要显示它 */
    const val SECRET_USED = "secretUsed"

    /** secret 走 Authorization: Bearer 头（ntfy），不参与签名 */
    const val BEARER_TOKEN = "bearerToken"

    /** secret 以 URL query token 传（Gotify），不再交给签名层 */
    const val SECRET_IN_QUERY = "secretInQuery"

    /** secret 必填，缺失即早失败 */
    const val SECRET_REQUIRED = "secretRequired"

    /** 必须从 URL 取 chat_id（Telegram） */
    const val CHAT_ID_REQUIRED = "chatIdRequired"

    /** 必须从 URL 取 token（PushPlus） */
    const val URL_TOKEN_REQUIRED = "urlTokenRequired"

    /** 自定义消息格式 / 模板对该通道生效 */
    const val CUSTOM_TEMPLATE = "customTemplate"

    /** 渲染结果原样作为请求体（通用 webhook），并采用该格式自己的 content-type */
    const val RAW_TEMPLATE_BODY = "rawTemplateBody"

    /** 响应按业务码判定：2xx + 非 JSON 视为未送达（防反代/认证门户页假成功） */
    const val JSON_CONTRACT = "jsonContract"

    /** 请求方法可由用户配置（T188 片1，只有通用 webhook 给这一档） */
    const val CUSTOM_HTTP_METHOD = "customHttpMethod"

    /** 请求头可由用户配置（T188 片1 第②刀，同样只有通用 webhook；危险头见 `HttpHeaders`） */
    const val CUSTOM_HEADERS = "customHeaders"

    /** 支持 markdown 消息（企业微信自建应用；飞书统一降级为 text） */
    const val MARKDOWN = "markdown"

    /**
     * 凭据字段**留空 = 沿用已存值**（邮件的 SMTP 授权码）。
     *
     * 与 webhook 族正好相反：那边"清空密钥框"是真的清（见 T07-B 的载荷语义），
     * 因为邮件授权码在原生按 id 键控单独存（`EmailManager` 的 passwords 表），
     * 编辑弹层从来读不回明文 ⇒ 空白只能解释为"没改"。这条差异必须在表里可见，
     * 否则 UI 要么把已存授权码洗成空，要么反过来让用户清不掉。
     */
    const val SECRET_KEEPS_PREVIOUS = "secretKeepsPrevious"
}

/** 正文上限常量：唯一定义处（描述符声明与截断实现共用，避免魔数漂移）。 */
internal object ChannelLimits {
    /** Telegram sendMessage 文本上限（超出平台直接回 400） */
    const val TELEGRAM_CHARS = 4096

    /** Discord content 上限（超出回 400） */
    const val DISCORD_CHARS = 2000

    /** 企业微信自建应用 text 正文上限（UTF-8 **字节**，超出回 40058） */
    const val WECOM_APP_BYTES = 2048

    /** 飞书自建应用正文上限（字符） */
    const val FEISHU_APP_CHARS = 3000

    /** T249：企微**群机器人** text content 上限（UTF-8 字节，超出回 45002 报错——与
     *  自建应用 message/send 的"服务端截断"不同，群机器人是直接拒收，必须客户端预截断） */
    const val WECHAT_WORK_TEXT_BYTES = 2048

    /** T249：企微群机器人 markdown content 上限（UTF-8 字节，官方 91770 文档） */
    const val WECHAT_WORK_MARKDOWN_BYTES = 4096
}

/**
 * T251：通道的**重试预算**（官方文档对照，D5=A 拍板）。
 *
 * - [inlineRetries]：单发在协程内的重试次数（NetworkClient 的 while 循环）。
 * - [queueReplays]：失败入自动重试队列后的最大重放次数（RetryQueue 的取出即 attempts++）。
 *
 * 为什么默认 3+3 而个别通道收紧：Server酱**失败也计数**、失控重试会 429 封 24h（免费
 * 每天仅 5 条）；PushPlus **相同内容 1 小时限 3 条**（重放同一载荷正好撞上）。这类
 * 限额敏感平台的预算收在描述符里（数据驱动，发送层不许按类型分支）。
 */
data class RetryBudget(
    val inlineRetries: Int = 3,
    val queueReplays: Int = 3,
) {
    companion object {
        val DEFAULT = RetryBudget()
    }
}

/**
 * 截断工具（代理项对安全）。
 *
 * 此前 Telegram/Discord 各自内联一份「判断长度→回退一位避免拆开头代理」的逻辑，
 * 字节级截断（企微应用）又是第三种写法；三处同源逻辑只要有一处改动就会漂移。
 */
internal object ChannelDefaults {
    /** 按**字符**截断，不拆开代理项对（与既有 Telegram/Discord 行为逐字节一致） */
    fun truncateChars(text: String, limit: Int): String {
        if (text.length <= limit) return text
        var end = limit
        if (end > 0 && Character.isHighSurrogate(text[end - 1])) end--
        return text.substring(0, end)
    }

    /** 按 **UTF-8 字节**截断（超出即整段回退一位，直到落进上限） */
    fun truncateBytes(text: String, limit: Int): String {
        if (text.toByteArray(Charsets.UTF_8).size <= limit) return text
        var end = text.length
        while (end > 0 && text.substring(0, end).toByteArray(Charsets.UTF_8).size > limit) {
            end--
        }
        return text.substring(0, end)
    }
}
