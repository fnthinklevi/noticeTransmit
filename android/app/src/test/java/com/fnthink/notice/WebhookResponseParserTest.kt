package com.fnthink.notice

import com.fnthink.notice.WebhookPayloadBuilder.WebhookType
import com.fnthink.notice.WebhookResponseParser.DeliveryStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * WebhookResponseParser 单元测试（纯逻辑，JVM 直测）。
 * 守住「HTTP 2xx 不等于业务送达」的核心语义：各平台业务码判定与限流/重试分类。
 */
class WebhookResponseParserTest {

    private fun parse(type: WebhookType, httpCode: Int, body: String) =
        WebhookResponseParser.parse(type, httpCode, body)

    // ===== HTTP 层 =====

    @Test
    fun http5xx_isRetryableHttpFail() {
        val r = parse(WebhookType.GENERIC, 502, "Bad Gateway")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertTrue(r.retryable)
    }

    @Test
    fun http429_isRateLimited() {
        val r = parse(WebhookType.GENERIC, 429, "Too Many Requests")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertTrue(r.retryable)
    }

    @Test
    fun http4xx_isHttpFailNotRetryable() {
        val r = parse(WebhookType.GENERIC, 403, "Forbidden")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertFalse(r.retryable)
    }

    // ===== B23②：408 Request Timeout 可重试 =====

    @Test
    fun http408_isRetryableHttpFail() {
        // 408 说的是「服务器等你的请求体等超时了」，不是「你的请求被拒」—— 与 400/401/403/404
        // 那一类「再发一次还是同样结果」的终态不是一回事。原来它落在 4xx 终态档 ⇒ 不 inline
        // 重试、也不入自动重试队列，一次网关抖动就吞掉一条通知。
        val r = parse(WebhookType.GENERIC, 408, "Request Timeout")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertTrue("HTTP 408 必须可重试", r.retryable)
    }

    @Test
    fun http408_winsOverPlatformBusinessCode() {
        // 408 的 body 不可信（多半是网关默认错误页）—— 拿它去喂 spec.parse 只会误判。
        // GENERIC 的 parse 会把 errcode != 0 判成 BIZ_FAIL（不可重试），那正是要挡住的误判。
        val r = parse(WebhookType.GENERIC, 408, """{"errcode":40001,"errmsg":"invalid credential"}""")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertTrue("408 必须先于平台业务码判定，否则会被误判成不可重试的业务失败", r.retryable)
    }

    @Test
    fun other4xx_stayTerminal() {
        // 除 408 外的 4xx 一律保持不可重试 —— 别把这条口子开得太大
        for (code in listOf(400, 401, 403, 404, 409, 410, 418, 451)) {
            val r = parse(WebhookType.GENERIC, code, "client error")
            assertEquals("HTTP $code 的状态不对", DeliveryStatus.HTTP_FAIL, r.status)
            assertFalse("HTTP $code 不该可重试", r.retryable)
        }
    }

    // ===== HTTP 3xx（R11-A：3xx 落到解析器 = 一个字节都没投递，不许判成功） =====

    @Test
    fun http3xx_neverSuccess_forGeneric() {
        // 修之前的实测（临时取证用例）：GENERIC 304 空体 / 302 HTML / 301 `{"code":0}`
        // 全部判 SUCCESS —— 3xx 落进了「2xx 解析」分支。
        for (code in listOf(300, 301, 302, 303, 304, 307, 308)) {
            for (body in listOf("", "<html>moved</html>", """{"code":0}""")) {
                val r = parse(WebhookType.GENERIC, code, body)
                // 注意：JUnit 的消息在**第一个**参数（Kotlin 不会自动挑重载）
                assertEquals(
                    "HTTP $code + body=[$body] 被判成 ${r.status}",
                    DeliveryStatus.HTTP_FAIL, r.status
                )
                assertFalse("同一个 URL 再发一次还是同一个重定向", r.retryable)
            }
        }
    }

    @Test
    fun http3xx_platformBusinessCode_doesNotRescueIt() {
        // 企微 301 + errcode 0：平台业务码说"成功"，但这一发根本没到平台。
        val r = parse(WebhookType.WECHAT_WORK, 301, """{"errcode":0,"errmsg":"ok"}""")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertFalse(r.retryable)

        // 企微 302 + 非 JSON：原来落 BIZ_FAIL（"响应非 JSON"），真因是重定向。
        val nonJson = parse(WebhookType.WECHAT_WORK, 302, "Moved Permanently")
        assertEquals(DeliveryStatus.HTTP_FAIL, nonJson.status)
    }

    @Test
    fun http3xx_fnthinkWithMessageId_isNeitherSuccessNorQueued() {
        // 幻念端点 307 带 messageId：原来判 SUCCESS（连 202 的「不许停在 SUCCESS」都绕过了）。
        val r = parse(WebhookType.FNTHINK, 307, """{"messageId":"m1"}""")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertNull("没送达的一发不该带着 messageId 去查回执", r.messageId)
    }

    @Test
    fun http202_stillQueued_after3xxBranch() {
        // 反面对手：3xx 分支不许把 202 一起吃掉（202 仍走「已受理」那一档）。
        val r = parse(WebhookType.GENERIC, 202, "")
        assertEquals(DeliveryStatus.QUEUED, r.status)
    }

    // ===== 响应体被读取上限截断（R10：2xx 的正文已不可信，不许判成功） =====

    @Test
    fun truncated2xx_isHttpFailNotSuccess_forEveryPlatform() {
        // 截断的 2xx：不管平台业务码写的是什么、也不管是不是 202 —— 正文已经读不全了，
        // 没有「已送达」可言（202 截断同样判失败：messageId 没了，回执查不了）。
        for (type in listOf(
            WebhookType.GENERIC, WebhookType.WECHAT_WORK, WebhookType.FNTHINK
        )) {
            for (code in listOf(200, 202, 204)) {
                val r = WebhookResponseParser.parse(type, code, """{"errcode":0}""", null, true)
                assertEquals(
                    "$type HTTP $code 被截断却判成 ${r.status}",
                    DeliveryStatus.HTTP_FAIL, r.status
                )
                assertFalse("同一端点再发一次还是同样的超大响应体", r.retryable)
                assertNull(r.messageId)
            }
        }
    }

    @Test
    fun truncatedErrorCodes_keepTheirOwnVerdict() {
        // 4xx / 5xx / 429 只用前 200 字，截断不改变它们的结论（别把真因改写成「响应体过大」）。
        val big = "x".repeat(5000)
        val s5 = WebhookResponseParser.parse(WebhookType.GENERIC, 502, big, null, true)
        assertEquals(DeliveryStatus.HTTP_FAIL, s5.status)
        assertTrue(s5.retryable)

        val s4 = WebhookResponseParser.parse(WebhookType.GENERIC, 404, big, null, true)
        assertEquals(DeliveryStatus.HTTP_FAIL, s4.status)
        assertFalse(s4.retryable)

        val s429 = WebhookResponseParser.parse(WebhookType.GENERIC, 429, big, null, true)
        assertEquals(DeliveryStatus.RATE_LIMITED, s429.status)
        assertTrue(s429.retryable)
    }

    @Test
    fun notTruncated_keepsExistingVerdicts() {
        // 反面对手：默认 false 时行为一个字都不能变（正常回执仍判成功 / 已受理）。
        val ok = WebhookResponseParser.parse(WebhookType.GENERIC, 200, "ok")
        assertEquals(DeliveryStatus.SUCCESS, ok.status)
        val queued = WebhookResponseParser.parse(WebhookType.GENERIC, 202, "")
        assertEquals(DeliveryStatus.QUEUED, queued.status)
        val biz = WebhookResponseParser.parse(WebhookType.WECHAT_WORK, 200, "not json")
        assertEquals(DeliveryStatus.BIZ_FAIL, biz.status)
    }

    @Test
    fun http2xxEmptyBody_isSuccess() {
        val r = parse(WebhookType.WECHAT_WORK, 200, "  ")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun http2xxNonJsonBody_isSuccess() {
        // 通用 webhook 的端点回 200 + "OK" 纯文本完全合法，其契约本就是 HTTP 成功；
        // 若一并判失败会造成大面积误报 —— 这是 GENERIC 被排除在 jsonContractPlatform
        // 之外的原因，勿改成统一失败。
        val r = parse(WebhookType.GENERIC, 200, "ok,plain text")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun http2xxNonJsonBody_jsonContractPlatform_isBizFail() {
        // 契约要求 JSON 业务码的平台（企微/钉钉/飞书/Telegram/Bark/Server酱/PushPlus）：
        // 200 + 非 JSON 多为反代/认证门户/风控页，消息其实没送达。判成功=假成功+静默丢内容。
        for (t in listOf(
            WebhookType.WECHAT_WORK,
            WebhookType.DINGTALK,
            WebhookType.FEISHU,
            WebhookType.TELEGRAM,
            WebhookType.BARK,
            WebhookType.SERVER_CHAN,
            WebhookType.PUSH_PLUS,
        )) {
            val r = parse(t, 200, "<html>login required</html>")
            assertEquals(
                "$t 的 200 + 非 JSON 响应必须判 BIZ_FAIL（不得假成功）",
                DeliveryStatus.BIZ_FAIL,
                r.status,
            )
            assertTrue(r.message.contains("响应非 JSON"))
        }
    }

    @Test
    fun http2xxNonJsonBody_channelWithoutParseContract_isSuccess() {
        // 未登记 parse 的通道按 HTTP 状态码判定（ntfy 回 text/plain、Discord 回 204 空 body）
        assertEquals(
            DeliveryStatus.SUCCESS,
            parse(WebhookType.SLACK, 200, "ok").status,
        )
        assertEquals(
            DeliveryStatus.SUCCESS,
            parse(WebhookType.NTFY, 200, "text reply").status,
        )
    }

    // ===== P0：HTTP 202 = 已受理，不是已送达 =====

    @Test
    fun http202_emptyBody_isQueuedNotSuccess() {
        val r = parse(WebhookType.GENERIC, 202, "  ")
        assertEquals(DeliveryStatus.QUEUED, r.status)
        assertFalse("已受理不是失败，不触发自动重试", r.retryable)
    }

    @Test
    fun http202_genericNoBusinessCode_isQueued() {
        // 幻念 /p/... 端点回 202 + {messageId, action}；没有业务码 ⇒ 不能落 SUCCESS。
        val r = parse(
            WebhookType.GENERIC,
            202,
            """{"messageId":"m_1","action":"queued"}""",
        )
        assertEquals(DeliveryStatus.QUEUED, r.status)
        assertTrue(r.message.contains("202"))
    }

    @Test
    fun http202_genericNonJsonBody_isQueued() {
        val r = parse(WebhookType.GENERIC, 202, "accepted")
        assertEquals(DeliveryStatus.QUEUED, r.status)
    }

    @Test
    fun http202_platformSuccess_isQueuedNotSuccess() {
        // 平台自己的 parse 说"业务成功"，也只证明它受理了；202 仍不能标已送达。
        val r = parse(WebhookType.WECHAT_WORK, 202, """{"errcode":0,"errmsg":"ok"}""")
        assertEquals(DeliveryStatus.QUEUED, r.status)
    }

    @Test
    fun http202_platformBizError_stillFails() {
        // 202 + 明确错误码：不能因为状态码是 202 就把错误吞成"排队中"。
        val r = parse(WebhookType.WECHAT_WORK, 202, """{"errcode":42001,"errmsg":"token expired"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertFalse(r.retryable)
    }

    @Test
    fun testSuccess_acceptsQueued_butNotFailure() {
        assertTrue(WebhookResponseParser.isTestSuccess(DeliveryStatus.SUCCESS))
        assertTrue(WebhookResponseParser.isTestSuccess(DeliveryStatus.QUEUED))
        assertFalse(WebhookResponseParser.isTestSuccess(DeliveryStatus.BIZ_FAIL))
        assertFalse(WebhookResponseParser.isTestSuccess(DeliveryStatus.NETWORK_FAIL))
    }

    // ===== 企业微信 / 钉钉：errcode =====

    @Test
    fun wechatWork_errcode0_success() {
        val r = parse(WebhookType.WECHAT_WORK, 200, """{"errcode":0,"errmsg":"ok"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
        assertEquals("ok", r.message)
    }

    @Test
    fun wechatWork_errcode45009_rateLimited() {
        val r = parse(WebhookType.WECHAT_WORK, 200, """{"errcode":45009,"errmsg":"freq limited"}""")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertTrue(r.retryable)
    }

    @Test
    fun dingTalk_errcode130101_rateLimited() {
        val r = parse(WebhookType.DINGTALK, 200, """{"errcode":130101,"errmsg":"too fast"}""")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertTrue(r.retryable)
    }

    @Test
    fun dingTalk_errcodeOther_bizFail() {
        val r = parse(WebhookType.DINGTALK, 200, """{"errcode":310000,"errmsg":"sign not match"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertFalse(r.retryable)
    }

    // ===== 飞书：code / StatusCode / FalconCode =====

    @Test
    fun feishu_code0_success() {
        val r = parse(WebhookType.FEISHU, 200, """{"code":0,"msg":"success"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun feishu_statusCode0_success() {
        val r = parse(WebhookType.FEISHU, 200, """{"StatusCode":0}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun feishu_tokenInvalidCode_isBizFailNotRateLimited() {
        // R24：99991663 = Invalid access token for authorization（官方排查文档：tenant_access_token
        // 已过期或不正确），99991664 = invalid app token —— **都不是限流**。它们原先与 230020
        // 并列在限流档里，导致应用通道的「token 失效 ⇒ 清缓存 + 重试一次」永远不触发。
        val r = parse(
            WebhookType.FEISHU, 200,
            """{"code":99991663,"msg":"Invalid access token for authorization."}"""
        )
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertFalse(r.retryable)
        // 判定消息必须带 code=<值>：AppChannelTokenManager.isTokenErrorMessage 靠它认出 token 失效
        assertTrue(AppChannelTokenManager.isTokenErrorMessage(r.message))

        val appToken = parse(WebhookType.FEISHU, 200, """{"code":99991664,"msg":"invalid app token"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, appToken.status)
        assertFalse(appToken.retryable)
    }

    @Test
    fun feishu_otherCode_bizFail() {
        val r = parse(WebhookType.FEISHU, 200, """{"code":19021,"msg":"sign error"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
    }

    // ===== 通用 webhook：code 字段 =====

    @Test
    fun generic_code0_success() {
        val r = parse(WebhookType.GENERIC, 200, """{"code":0,"message":"ok"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun generic_codeNonZero_bizFail() {
        val r = parse(WebhookType.GENERIC, 200, """{"code":400,"message":"bad"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
    }

    @Test
    fun generic_noCodeField_httpSuccessWins() {
        val r = parse(WebhookType.GENERIC, 200, """{"status":"done"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    // ===== Telegram / Bark =====

    @Test
    fun telegram_okTrue_success() {
        val r = parse(WebhookType.TELEGRAM, 200, """{"ok":true,"result":{"message_id":1}}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun telegram_okFalse_bizFail() {
        val r = parse(WebhookType.TELEGRAM, 200, """{"ok":false,"description":"chat not found"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertEquals("chat not found", r.message)
    }

    @Test
    fun bark_code200_success() {
        val r = parse(WebhookType.BARK, 200, """{"code":200,"message":"success"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun bark_code400_bizFail_notSilentSuccess() {
        // 修复回归守卫：Bark 响应无 ok 字段，原先 optBoolean("ok", true) 恒判成功，
        // 400（参数错）/404（路径错）/500（服务端错）都会被标成「推送成功」
        val r = parse(WebhookType.BARK, 200, """{"code":400,"message":"bad request"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertEquals(false, r.retryable)
    }

    @Test
    fun bark_code429_rateLimited() {
        val r = parse(WebhookType.BARK, 200, """{"code":429,"message":"too many requests"}""")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertEquals(true, r.retryable)
    }

    @Test
    fun bark_codeMissing_conservativeFail() {
        // code 缺失保守判失败：宁可让用户看到失败，不要静默标成功
        val r = parse(WebhookType.BARK, 200, """{"message":"weird"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
    }

    // ===== Server酱 / PushPlus =====

    @Test
    fun serverChan_code0_success() {
        val r = parse(WebhookType.SERVER_CHAN, 200, """{"code":0,"message":"发送成功"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun serverChan_codeNonZero_bizFail() {
        val r = parse(WebhookType.SERVER_CHAN, 200, """{"code":40001,"message":"bad key"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
    }

    @Test
    fun pushPlus_code200_success() {
        val r = parse(WebhookType.PUSH_PLUS, 200, """{"code":200,"msg":"发送成功"}""")
        assertEquals(DeliveryStatus.SUCCESS, r.status)
    }

    @Test
    fun pushPlus_codeNot200_bizFail() {
        val r = parse(WebhookType.PUSH_PLUS, 200, """{"code":903,"msg":"invalid token"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
    }

    // ===== T248：限流等待秒数（对端官方语义）=====

    @Test
    fun http429_retryAfterHeaderWinsOverBody() {
        val r = WebhookResponseParser.parse(
            WebhookType.GENERIC, 429,
            """{"parameters":{"retry_after":17}}""",
            42,
        )
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertEquals(42, r.retryAfterSeconds)
    }

    @Test
    fun http429_telegramBodyRetryAfter() {
        val r = WebhookResponseParser.parse(
            WebhookType.TELEGRAM, 429,
            """{"ok":false,"error_code":429,"parameters":{"retry_after":17}}""",
        )
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertEquals(17, r.retryAfterSeconds)
    }

    @Test
    fun http429_withoutHint_hasNullRetryAfter() {
        val r = WebhookResponseParser.parse(WebhookType.GENERIC, 429, "Too Many Requests")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertNull(r.retryAfterSeconds)
    }

    @Test
    fun non429_neverCarriesRetryAfter() {
        assertNull(
            WebhookResponseParser.parse(WebhookType.GENERIC, 500, "err", 42).retryAfterSeconds,
        )
        assertNull(
            WebhookResponseParser.parse(WebhookType.GENERIC, 200, "ok", 42).retryAfterSeconds,
        )
    }

    // ===== T250：企微机器人限流码 11232（与 45009/130101 同一档）=====

    @Test
    fun wechatWork_errcode11232_isRateLimited() {
        val r = parse(WebhookType.WECHAT_WORK, 200, """{"errcode":11232,"errmsg":"rate limit"}""")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertTrue(r.retryable)
        assertTrue("失败文案必须带原始码，便于取证", r.message.contains("11232"))
    }

    @Test
    fun feishu_code230020_isRateLimited() {
        // 飞书自建应用 im/v1/messages 的官方频率限制码，走 host 回退到 FEISHU 判定
        val r = parse(WebhookType.FEISHU, 200, """{"code":230020,"msg":"freq limit"}""")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertTrue(r.retryable)
    }

    @Test
    fun feishu_otherBizCode_isBizFail() {
        val r = parse(WebhookType.FEISHU, 200, """{"code":9499,"msg":"bad request"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertFalse(r.retryable)
    }

    // ===== R27：4xx 先给平台业务码一个机会（B 档真机实测逼出来的）=====

    @Test
    fun feishuTokenInvalid_overHttp400_landsInBizFail() {
        // 真机实测：飞书 token 失效回的是 **HTTP 400** + code=99991663（不是 200）。
        // 修之前这里被 4xx 短路成 HTTP_FAIL ⇒ AppChannelSender 的 token 失效分支
        // （要求 status == BIZ_FAIL）永远进不去 ⇒ R23/R24 在真机路径上完全无效。
        val r = parse(
            WebhookType.FEISHU, 400,
            """{"code":99991663,"msg":"Invalid access token for authorization. Please make a request with token attached."}"""
        )
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertFalse(r.retryable)
        // 文案必须走 err.bizFailCodeStatus 模板（code=NNN 形态），isTokenErrorMessage 才认得出
        assertTrue(r.message.contains("code=99991663"))
        assertTrue(
            "R23 补的码必须能被 token 管理器认出",
            AppChannelTokenManager.isTokenErrorMessage(r.message)
        )
    }

    @Test
    fun feishuRateLimitCode_overHttp400_staysRetryable() {
        // 飞书真限流码 230020 同样可能挂在 4xx 上；修之前被吞成 HTTP_FAIL 终态、不入队。
        val r = parse(WebhookType.FEISHU, 400, """{"code":230020,"msg":"freq limit"}""")
        assertEquals(DeliveryStatus.RATE_LIMITED, r.status)
        assertTrue(r.retryable)
    }

    @Test
    fun feishuMissingToken_overHttp400_landsInBizFail() {
        // 99991661（Missing access token）同样是 400；R23 保留的码之一。
        val r = parse(
            WebhookType.FEISHU, 400,
            """{"code":99991661,"msg":"Missing access token for authorization."}"""
        )
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertTrue(AppChannelTokenManager.isTokenErrorMessage(r.message))
    }

    @Test
    fun generic4xx_withoutCodeField_neverBecomesFalseSuccess() {
        // 第③道闸：GENERIC 的 parse 对「既无 code 也无 errcode」的 body 判 SUCCESS，
        // 而 4xx 判成功就是幽灵消息 —— 必须挡掉，仍回 HTTP_FAIL 终态。
        val r = parse(WebhookType.GENERIC, 400, """{"error":"denied"}""")
        assertEquals(DeliveryStatus.HTTP_FAIL, r.status)
        assertFalse(r.retryable)
        assertEquals(
            I18n.msgf("err.httpClient", 400, """{"error":"denied"}"""),
            r.message
        )
    }

    @Test
    fun channelWithoutParse_keepsHttpFailOn4xxEvenWithJson() {
        // 第①道闸：parse == null 的通道（ntfy / Gotify / Slack / Discord）不能被兜底判成成功。
        val slack = parse(WebhookType.SLACK, 400, """{"ok":false,"error":"invalid_payload"}""")
        assertEquals(DeliveryStatus.HTTP_FAIL, slack.status)
        assertFalse(slack.retryable)

        val ntfy = parse(WebhookType.NTFY, 403, """{"code":40301,"http":403,"error":"forbidden"}""")
        assertEquals(DeliveryStatus.HTTP_FAIL, ntfy.status)
        assertFalse(ntfy.retryable)
    }

    @Test
    fun nonJson4xx_keepsHttpFail() {
        // 第②道闸：反代 / 认证门户 / 风控网关的 4xx 常是 HTML 错误页或纯文本。
        val html = parse(WebhookType.FEISHU, 401, "<html><body>401 Unauthorized</body></html>")
        assertEquals(DeliveryStatus.HTTP_FAIL, html.status)
        assertFalse(html.retryable)

        val plain = parse(WebhookType.GENERIC, 403, "Forbidden")
        assertEquals(DeliveryStatus.HTTP_FAIL, plain.status)
        assertFalse(plain.retryable)
    }

    @Test
    fun wechatWorkTokenExpired_overHttp401_landsInBizFail() {
        // 企微 42001（access_token expired）在私有化部署 / 代理网关上可能挂 4xx，
        // 修之前同样拿不到 token 失效判定。
        val r = parse(WebhookType.WECHAT_WORK, 401, """{"errcode":42001,"errmsg":"access_token expired"}""")
        assertEquals(DeliveryStatus.BIZ_FAIL, r.status)
        assertTrue(AppChannelTokenManager.isTokenErrorMessage(r.message))
    }
}
