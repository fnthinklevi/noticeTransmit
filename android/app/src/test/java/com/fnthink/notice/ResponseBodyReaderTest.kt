package com.fnthink.notice

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 响应体封顶读取（R10）的行为用例。
 *
 * 守住三件事：① 正常回执零行为变化（整份读出、报「没截断」）；② 恰好等于上限不算截断；
 * ③ 超过上限只留前 limit 字节、如实报「截断」，且不再往下读。
 */
class ResponseBodyReaderTest {

    private val json = "application/json; charset=utf-8".toMediaType()

    @Test
    fun shortBody_isReadWhole_andNotTruncated() {
        val (text, truncated) = ResponseBodyReader.readCapped("""{"errcode":0}""".toResponseBody(json))
        assertEquals("""{"errcode":0}""", text)
        assertFalse(truncated)
    }

    @Test
    fun emptyBody_isEmptyAndNotTruncated() {
        val (text, truncated) = ResponseBodyReader.readCapped("".toResponseBody(json))
        assertEquals("", text)
        assertFalse(truncated)
    }

    @Test
    fun utf8Body_isDecodedByContentTypeCharset() {
        val (text, truncated) = ResponseBodyReader.readCapped("已受理".toResponseBody(json))
        assertEquals("已受理", text)
        assertFalse(truncated)
    }

    @Test
    fun bodySpanningManyChunks_isReadWhole() {
        // 20 KB > 8 KiB 读缓冲：必须跨段累加，不能只拿到第一段
        val body = "a".repeat(20_000)
        val (text, truncated) = ResponseBodyReader.readCapped(body.toResponseBody(json))
        assertEquals(20_000, text.length)
        assertFalse(truncated)
    }

    @Test
    fun exactlyAtLimit_isNotTruncated() {
        val limit = 64
        val (text, truncated) = ResponseBodyReader.readCapped("a".repeat(limit).toResponseBody(json), limit)
        assertEquals(limit, text.length)
        assertFalse("恰好等于上限不算截断", truncated)
    }

    @Test
    fun overLimit_keepsExactlyLimitBytes_andReportsTruncated() {
        val limit = 64
        val (text, truncated) = ResponseBodyReader.readCapped(
            "a".repeat(limit + 5000).toResponseBody(json), limit
        )
        assertEquals(limit, text.length)
        assertTrue("超过上限必须如实报截断", truncated)
    }

    @Test
    fun truncationMayCutMultiByteChar_butStillReportsTruncated() {
        // 上限按字节算：「已」是 3 字节，limit=2 会把它切开 —— 解码出替换字符无所谓，
        // 关键是 truncated 必须是 true（解析器据此不判成功），且读出来的绝不可能是原文。
        val (text, truncated) = ResponseBodyReader.readCapped("已受理".toResponseBody(json), 2)
        assertTrue(truncated)
        assertFalse(text.contains("已"))
        assertFalse(text.contains("受理"))
    }

    @Test
    fun defaultLimit_isOneMiB() {
        assertEquals(1024 * 1024, ResponseBodyReader.MAX_RESPONSE_BODY_BYTES)
    }
}
