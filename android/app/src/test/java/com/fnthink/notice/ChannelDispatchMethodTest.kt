package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * T188 片1：`httpMethod` 的两道边界。
 *
 * 这一格写错的三种方式都很安静：
 *  - **平台通道跟着配置走**：12 类通道的请求形状是平台契约的一部分，配置里存着 PUT 也必须是 POST，
 *    否则对面收到一个它不认识的请求（而且只在用户手改过之后才现形）；
 *  - **词表外的值直接抛**：老配置里存着一个现在不再提供的档位时，这条通道的每一次推送都会失败；
 *  - **GET/HEAD 带 body**：OkHttp 直接抛，重试队列还会把这一发记成"网络失败"。
 *
 * 裁决点在 [ChannelDispatch.plan]（发送层不许按 WebhookType 分支）；本类钉的就是那一处。
 */
class ChannelDispatchMethodTest {

    private fun input(method: String) = OutboundInput(
        url = "https://gw.example/hook",
        secret = null,
        chatId = "",
        urlToken = "",
        overrideBody = { null },
        platformBody = { "{}" },
        rawTemplateBody = { null },
        defaultBody = { "{}" },
        configuredHttpMethod = method,
    )

    @Test
    fun genericChannelHonoursAnyConfigurableMethod() {
        val plan = ChannelDispatch.plan(
            ChannelRegistry.spec(WebhookPayloadBuilder.WebhookType.GENERIC),
            input("PUT"),
        )
        assertEquals("通用通道要按配置发", "PUT", plan.httpMethod)
    }

    @Test
    fun platformChannelIgnoresACustomMethod() {
        val plan = ChannelDispatch.plan(
            ChannelRegistry.spec(WebhookPayloadBuilder.WebhookType.WECHAT_WORK),
            input("PUT"),
        )
        assertEquals(
            "平台通道不接受自定义方法（描述符没给这一档 ⇒ POST）",
            HttpMethods.DEFAULT,
            plan.httpMethod,
        )
    }

    @Test
    fun unknownMethodFallsBackInsteadOfFailing() {
        val plan = ChannelDispatch.plan(
            ChannelRegistry.spec(WebhookPayloadBuilder.WebhookType.GENERIC),
            input("BREW"),
        )
        assertEquals(
            "词表外的值回落 POST，不是让这条通道从此每条都失败",
            HttpMethods.DEFAULT,
            plan.httpMethod,
        )
    }

    @Test
    fun normalizeTrimsAndUppercases_andBodylessIsTheOkHttpPair() {
        assertEquals("PUT", HttpMethods.normalize(" put "))
        assertEquals(HttpMethods.DEFAULT, HttpMethods.normalize(""))
        assertEquals(HttpMethods.DEFAULT, HttpMethods.normalize(null))
        assertTrue(HttpMethods.isBodyless("GET"))
        assertTrue(HttpMethods.isBodyless(" head "))
        assertFalse(HttpMethods.isBodyless("POST"))
        assertFalse(HttpMethods.isBodyless("DELETE"))
    }
}
