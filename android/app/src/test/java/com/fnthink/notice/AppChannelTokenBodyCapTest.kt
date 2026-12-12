package com.fnthink.notice

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * 换 token 的响应体封顶读取（R16-B）行为用例。
 *
 * 守住三件事：① 正常 token 响应零行为变化（整份读出）；② 超过上限（1 MiB）一律判失败，
 * 且失败形状是调用链既有的 [AppChannelTokenManager.TokenFetchException]（不是 JSONException
 * 之类会绕过 `AppChannelSender` 的 catch 冒泡的东西）；③ 恰好等于上限不算截断。
 *
 * 为什么必须封顶：token 端点的 `baseUrl` 是用户自己填的（`normalizeBase` 只校验 http/https
 * 前缀），一个回 200 + 几百 MB 的"token 端点"就能在点一下「仅测试」、进页自动探测、或真发
 * 一条消息时把进程撑爆 —— 而在那之前界面不会有任何提示。
 */
class AppChannelTokenBodyCapTest {

    private val json = "application/json; charset=utf-8".toMediaType()

    @Test
    fun normalTokenBody_isReturnedWhole() {
        val body = """{"errcode":0,"access_token":"t-abc","expires_in":7200}"""
        assertEquals(body, AppChannelsTokenParsers.tokenBodyOf(body.toResponseBody(json)))
    }

    @Test
    fun emptyTokenBody_isEmptyAndPassesThrough() {
        assertEquals("", AppChannelsTokenParsers.tokenBodyOf("".toResponseBody(json)))
    }

    @Test
    fun utf8TokenBody_isDecodedByContentTypeCharset() {
        assertEquals("已受理", AppChannelsTokenParsers.tokenBodyOf("已受理".toResponseBody(json)))
    }

    @Test
    fun exactlyAtLimit_isNotTreatedAsTruncated() {
        val limit = ResponseBodyReader.MAX_RESPONSE_BODY_BYTES
        val text = "a".repeat(limit)
        assertEquals(limit, AppChannelsTokenParsers.tokenBodyOf(text.toResponseBody(json)).length)
    }

    @Test
    fun oversizedTokenBody_failsClosedWithTokenFetchException() {
        val text = "a".repeat(ResponseBodyReader.MAX_RESPONSE_BODY_BYTES + 16)
        try {
            AppChannelsTokenParsers.tokenBodyOf(text.toResponseBody(json))
            fail("超过 1 MiB 的 token 响应体必须判失败 —— 截断后的正文不可信，不能当凭据用")
        } catch (e: AppChannelTokenManager.TokenFetchException) {
            assertEquals(-1, e.errcode)
            assertEquals(
                "失败原因要与真实推送那一路同一句（R10 的 err.bodyTooLarge）",
                I18n.msg("err.bodyTooLarge"),
                e.message,
            )
        }
    }

    @Test
    fun truncatedButValidLookingJson_stillFailsClosed() {
        // 最坏形状：前 1 MiB 恰好是一段**合法**的 token JSON，后面还跟着一大段垃圾。
        // 只做封顶读而不拦截断的话，解析器会从被截断的正文里读出一个"看起来没问题"的 token。
        val head = """{"errcode":0,"access_token":"t-abc","expires_in":7200}"""
        val text = head + " ".repeat(ResponseBodyReader.MAX_RESPONSE_BODY_BYTES)
        try {
            AppChannelsTokenParsers.tokenBodyOf(text.toResponseBody(json))
            fail("被截断的 token 响应体必须判失败，哪怕截断点之前是一段合法 JSON")
        } catch (e: AppChannelTokenManager.TokenFetchException) {
            assertEquals(-1, e.errcode)
            assertTrue(
                "失败原因必须说出是响应体超限，而不是把它当成普通非 JSON",
                e.message == I18n.msg("err.bodyTooLarge"),
            )
        }
    }
}
