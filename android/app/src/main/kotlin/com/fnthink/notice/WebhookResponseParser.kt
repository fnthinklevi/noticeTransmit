package com.fnthink.notice

import org.json.JSONObject

/**
 * Webhook 平台响应解析器
 *
 * 解决问题：原代码只看 HTTP 2xx 即视为成功，但企微/钉钉/飞书即使推送失败也返回 200，
 * 错误在 body 的 errcode/code 字段里，导致"已发送"但实际未送达。
 *
 * 平台响应规则：
 * - 企业微信群机器人：errcode == 0 为成功；errcode==45009 限流
 * - 钉钉群机器人：errcode == 0 为成功；errcode==130101 限流
 * - 飞书群机器人：code == 0 / StatusCode == 0 / FalconCode == 0 为成功
 * - Bark：code == 200 为成功
 * - 通用：HTTP 2xx 即成功（202 = 已受理不算送达；3xx = 未送达，见 parseBySpec 的 3xx 分支；
 *   响应体被读取上限截断的 2xx = 无法确认送达，见 R10 分支）
 */
object WebhookResponseParser {
    enum class DeliveryStatus {
        SUCCESS, // 已送达
        QUEUED, // 已交给本机待发队列（幻念设备档），还没有送达事实
        PAUSED, // 推送被用户暂停（监听继续，仅跳过发送）
        BIZ_FAIL, // 业务错误（不重试，例如 errcode!=0）
        HTTP_FAIL, // HTTP 错误（可重试，例如 5xx/4xx）
        RATE_LIMITED, // 限流（延迟重试，例如 errcode==45009）
        NETWORK_FAIL // 网络异常（可重试，例如超时）
    }

    data class ParseResult(
        val status: DeliveryStatus,
        val httpCode: Int,
        val message: String,
        val retryable: Boolean,
        // T220：这一发**实际试了几次、共花了多少毫秒**。默认 0 = 这条链没报这件事
        // （配置/暂停/未激活那种"一个请求都没发出去"的结局，以及口径不同的短信/邮件链路）。
        // 0 在 Dart 侧表示"未知"，不会覆盖上一次的真读数。
        val attempts: Int = 0,
        val elapsedMs: Int = 0,
        // T248：限流响应官方给出的等待秒数（Telegram parameters.retry_after /
        // Slack+Discord 的 Retry-After 头）。null = 对端没给或非限流——发送层据此
        // 校准限流退避；队列重放冷却不受它影响（冷却另有 15 分钟纪律）。
        val retryAfterSeconds: Int? = null,
        // 202 受理响应里的服务端消息 id（幻念端点）。只有它才能让发送端在事后
        // 用 `/p/:endpointId/status?messageId=` 查到最终 delivered/displayed 回执；
        // 普通 webhook 的 202 响应没有这个字段，保持 null。
        val messageId: String? = null,
    )

    fun parse(
        type: WebhookPayloadBuilder.WebhookType,
        httpCode: Int,
        responseBody: String,
        retryAfterHeader: Int? = null,
        bodyTruncated: Boolean = false,
    ): ParseResult = parseBySpec(
        ChannelRegistry.spec(type), type, httpCode, responseBody, retryAfterHeader, bodyTruncated
    )

    /**
     * T248：429 响应体里的 Telegram 官方语义 `parameters.retry_after`（秒）。
     * 头里的 Retry-After 优先（Slack/Discord 官方语义）；两者都缺 → null。
     */
    private fun retryAfterFromBody(responseBody: String): Int? = try {
        val params = JSONObject(responseBody).optJSONObject("parameters")
        params?.optInt("retry_after", -1)?.takeIf { it > 0 }
    } catch (_: Exception) {
        null
    }

    /**
     * 按**描述符**判定（第 4 步）：不查全局注册表，因此未登记的合成描述符也能走同一条路。
     * [type] 仅用于给业务码判定回传原始类型（parse lambda 的既有签名），可为 null。
     * [retryAfterHeader]：HTTP `Retry-After` 头的秒数（T248，Slack/Discord 官方语义）——
     * 仅在 429 终点回传时挂到结果上。
     * [bodyTruncated]：响应体是否因超过读取上限被截断（R10，由 [ResponseBodyReader] 给出）。
     * 只影响 2xx 的判定：4xx / 5xx / 429 只用前 200 字，截断不改变它们的结论。
     */
    internal fun parseBySpec(
        spec: ChannelSpec,
        type: WebhookPayloadBuilder.WebhookType?,
        httpCode: Int,
        responseBody: String,
        retryAfterHeader: Int? = null,
        bodyTruncated: Boolean = false,
    ): ParseResult {
        // HTTP 5xx → 可重试
        if (httpCode in 500..599) {
            return ParseResult(
                DeliveryStatus.HTTP_FAIL, httpCode,
                I18n.msgf("err.httpServer", httpCode, responseBody.take(200)), true
            )
        }
        // HTTP 429 → 限流
        if (httpCode == 429) {
            return ParseResult(
                DeliveryStatus.RATE_LIMITED, httpCode,
                I18n.msgf("err.httpRate", responseBody.take(200)), true,
                retryAfterSeconds = retryAfterHeader ?: retryAfterFromBody(responseBody),
            )
        }
        // HTTP 4xx → 业务失败不重试（除 429）
        //
        // R27：这里**先给平台业务码一个机会**，解析不出更有信息量的结论才回 HTTP_FAIL。
        //   真机实测（B 档，2026-12-12）：飞书自建应用 token 失效回的是
        //   **HTTP 400 + {"code":99991663,"msg":"Invalid access token for authorization"}**，
        //   不是 200。原来这里在解析 body 之前就短路成 HTTP_FAIL ⇒
        //   `AppChannelSender.deliver` 的 token 失效分支（要求 status == BIZ_FAIL）永远进不去
        //   ⇒ 不清缓存、不重试、不入队，通道一直失败到本地缓存自然过期（实测 expire=5763s
        //   ≈ 96 分钟）或进程重启。**R23（补码）与 R24（移出限流档）因此在真机路径上完全无效。**
        if (httpCode in 400..499) {
            // B23②：408 Request Timeout 按 HTTP 语义**可重试** —— 它说的是「服务器等你的请求体
            // 等超时了」，不是「你的请求被拒」，与 400/401/403/404 那一类「再发一次还是同样结果」
            // 的终态不是一回事。原来它落在下面那条 4xx 终态档（retryable=false）⇒ 不 inline 重试、
            // 也不入自动重试队列，一次网关抖动就吞掉一条通知。
            //
            // 放在问平台业务码**之前**：408 的 body 不可信（多半是网关默认错误页），拿它去喂
            // spec.parse 只会误判 —— 判可重试比判「某个平台说这是业务错误」更接近真相。
            if (httpCode == 408) {
                return ParseResult(
                    DeliveryStatus.HTTP_FAIL, httpCode,
                    I18n.msgf("err.httpClient", httpCode, responseBody.take(200)), true
                )
            }
            val business = parseBusinessCodeOnClientError(spec, httpCode, responseBody)
            if (business != null) return business
            return ParseResult(
                DeliveryStatus.HTTP_FAIL, httpCode,
                I18n.msgf("err.httpClient", httpCode, responseBody.take(200)), false
            )
        }
        // HTTP 3xx → 未送达，不重试（R11-A）。
        //
        // B14（`1ec5d31c`）起，跟随重定向由 `NetworkClient.sendOnce` 自己裁决
        // （`followRedirects(false)`）⇒ 走到这里的只剩它**不跟**的：301/302/303（跟随会把
        // POST 改写成 GET 并丢正文）、304、换主机 / https→http / 缺 Location / 超跳数被拒的
        // 307/308，以及 300/305/306/309–399 这些没有跟随语义的码。它们一个字节的投递都
        // 没发生，而原来这里没有 3xx 分支 —— 3xx 直接落进下面的「2xx 解析」：
        // 实测（临时取证用例）GENERIC 304 空体 / 302 HTML / 301 `{"code":0}`、企微 301
        // `{"errcode":0}`、幻念 307 带 messageId **全部判 SUCCESS**；202 那条「不许停在
        // SUCCESS」的纪律在 3xx 上完全没生效。
        //
        // 不重试：同一个 URL 再发一次还是同一个重定向。
        // 307/308 被拒时走的是 `sendOnce` 里的 `err.redirectRefused`（带具体原因），不回落到这里。
        if (httpCode in 300..399) {
            return ParseResult(
                DeliveryStatus.HTTP_FAIL, httpCode,
                I18n.msgf("err.httpRedirect", httpCode, responseBody.take(200)), false
            )
        }

        // R10：响应体超过读取上限被截断 ⇒ 2xx 的正文已经不可信（可能是被截断的 JSON，
        // 也可能是几百 MB 的错误页）。4xx / 5xx / 429 上面已经判完（它们只用前 200 字，
        // 截断不改变结论），所以这里只拦 2xx —— 宁可报失败，也不给一条「已送达」发出去。
        //
        // 不重试：同一个端点再发一次还是同样的超大响应体。
        if (bodyTruncated) {
            return ParseResult(
                DeliveryStatus.HTTP_FAIL, httpCode, I18n.msg("err.bodyTooLarge"), false
            )
        }

        // HTTP 2xx：解析 body 判断业务状态
        val body = responseBody.trim()
        if (body.isEmpty()) {
            // P0：202 = 已受理，不是已送达（异步网关、幻念 /p/... 端点都这么用）。
            // 它没有可查询的终态回执；标 SUCCESS 就是"幽灵消息"的起点。
            if (httpCode == 202) {
                return ParseResult(
                    DeliveryStatus.QUEUED, httpCode, I18n.msg("err.acceptedQueued"), false
                )
            }
            // HTTP 2xx 且 body 为空：视为成功
            return ParseResult(DeliveryStatus.SUCCESS, httpCode, "OK (empty body)", false)
        }

        val parsed = try {
            val json = JSONObject(body)
            parseBusinessCode(spec, httpCode, json, body)
        } catch (e: Exception) {
            // body 非 JSON 时不能一律按 HTTP 2xx 判成功：反代 / 认证门户 / 风控网关常回
            // 200 + HTML，此时消息其实没送达，历史却显示「已送达」——属「假成功 +
            // 静默丢内容」，比报失败危险得多（失败至少会提示、还能手动重推）。
            //
            // 只对**契约要求 JSON 业务码的平台**判失败（企微/钉钉/飞书/Telegram/Bark/
            // Server酱/PushPlus）：
            //  - GENERIC 排除：自建端点回 200 + "OK" 纯文本完全合法，其 parse 本就按
            //    「HTTP 成功」兜底，判失败会造成大面积误报；
            //  - 未登记 parse 的通道（ntfy / Gotify / Slack / Discord）排除：语义就是
            //    HTTP 状态码（ntfy 回 text/plain，Discord 回 204 空 body）。
            // 声明位：响应契约由描述符给出（此前写成 type != GENERIC && parse != null 的间接推断）
            val jsonContractPlatform = spec.requiresJsonContract
            if (jsonContractPlatform) {
                ParseResult(
                    DeliveryStatus.BIZ_FAIL,
                    httpCode,
                    I18n.msgf("err.nonJson", body.take(120)),
                    false
                )
            } else if (httpCode == 202) {
                ParseResult(
                    DeliveryStatus.QUEUED, httpCode, I18n.msg("err.acceptedQueued"), false
                )
            } else {
                ParseResult(DeliveryStatus.SUCCESS, httpCode, body.take(200), false)
            }
        }
        // P0：202 无论走哪条解析（含平台自己的 parse），都不许停在 SUCCESS。
        // 平台在 202 body 里明确报错（BIZ_FAIL / RATE_LIMITED）时保留它的结论。
        //
        // P1（本轮）：202 body 里的 `messageId` 是事后查 `/status` 的唯一钥匙。
        // 放在这里统一提取，是因为平台描述符的 parse 只关心业务码，不会替我们留这个字段。
        val withMessageId = parsed.copy(messageId = extractMessageId(body))
        return if (httpCode == 202 && withMessageId.status == DeliveryStatus.SUCCESS) {
            withMessageId.copy(
                status = DeliveryStatus.QUEUED,
                message = I18n.msg("err.acceptedQueued"),
                retryable = false,
            )
        } else {
            withMessageId
        }
    }

    /** 202 受理响应里的 `messageId`；没有/不是 JSON 一律 null，不拿别的字段顶替。 */
    private fun extractMessageId(body: String): String? {
        if (body.isEmpty()) return null
        return try {
            JSONObject(body).optString("messageId").takeIf { it.isNotBlank() }
        } catch (_: Exception) {
            null
        }
    }

    /**
     * 「测试」按钮的判据：SUCCESS 与 QUEUED（已受理）都算通。
     * 测试只验证地址/凭据是否可达，不承担"已送达"的证明 —— 202 不该把一次正常测试显示成失败。
     */
    fun isTestSuccess(status: DeliveryStatus): Boolean =
        status == DeliveryStatus.SUCCESS || status == DeliveryStatus.QUEUED

    /**
     * 业务码判定 —— 分派经 [ChannelRegistry] 描述符表（新增通道只需改表）。
     * 未登记 parse 的通道按「HTTP 2xx 即成功」兜底（与原行为一致）。
     */
    private fun parseBusinessCode(
        spec: ChannelSpec,
        httpCode: Int,
        json: JSONObject,
        rawBody: String
    ): ParseResult = spec.parse?.invoke(httpCode, json, rawBody)
        ?: ParseResult(DeliveryStatus.SUCCESS, httpCode, rawBody.take(200), false)

    /**
     * R27：HTTP 4xx 上**先问一次平台业务码**，返回 null 表示「没有比 4xx 终态更有信息量的结论」。
     *
     * 三道闸，缺一不可：
     * ① `spec.parse == null` 直接返回 null —— ntfy / Gotify / Slack / Discord 都没有平台判定，
     *    `parseBusinessCode` 的兜底会把它们的 4xx 判成 **SUCCESS（假成功）**。
     * ② body 不是合法 JSON 就返回 null —— 私有化部署 / 代理网关的 4xx 常是 HTML 错误页
     *    或 `invalid_payload` 这类纯文本，喂给 `parse` 只会抛或误判。
     * ③ 只采信 BIZ_FAIL / RATE_LIMITED，**SUCCESS 一律不采信** —— 4xx 判成功就是幽灵消息；
     *    没带 code/errcode 的 `{"error":"denied"}` 会被 GENERIC 的 parse 判成 SUCCESS，必须挡掉。
     *
     * 采信后的收益：
     * - 飞书 400 + 99991663 ⇒ BIZ_FAIL ⇒ `AppChannelTokenManager.isTokenErrorMessage` 认得出
     *   ⇒ 清缓存 + 换新 token 重试一次（R23/R24 终于在真机路径上生效）。
     * - 飞书 400 + 230020（官方限流码）⇒ RATE_LIMITED ⇒ 可重试 + 入队，不再被吞成终态。
     * - 企微/钉钉 4xx + 42001/130101 等 ⇒ 由各自 parse 给出真实判定
     *   （私有化部署 host 匹配不上、只能回退到 GENERIC 判定时同享）。
     */
    private fun parseBusinessCodeOnClientError(
        spec: ChannelSpec,
        httpCode: Int,
        responseBody: String,
    ): ParseResult? {
        val parse = spec.parse ?: return null
        val body = responseBody.trim()
        if (body.isEmpty()) return null
        val json = try {
            JSONObject(body)
        } catch (_: Exception) {
            return null
        }
        val result = parse.invoke(httpCode, json, responseBody)
        return when (result.status) {
            DeliveryStatus.BIZ_FAIL, DeliveryStatus.RATE_LIMITED -> result
            else -> null
        }
    }
}
