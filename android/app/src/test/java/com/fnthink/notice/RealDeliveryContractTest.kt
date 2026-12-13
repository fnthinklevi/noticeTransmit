package com.fnthink.notice

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.net.InetSocketAddress
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

/**
 * 组 2.6「真实投递（B 档）」的取证用例：对**本机自建最小接收端**打真实 socket，
 * 驱动**生产**的 [NetworkClient.sendOnce]（请求构造 → OkHttp → [ResponseBodyReader] 封顶
 * → [WebhookResponseParser] 判定），把 2.2 的映射逐条对照一遍。
 *
 * 为什么不是又一个"喂解析器假响应"的用例：2.2 已经用合成响应体把判定矩阵钉死了。这里要验的
 * 是**判定矩阵之外的那一层**——真 socket 上的行为（OkHttp 到底跟不跟随重定向、超大响应体
 * 会不会真被截断、读超时到底落在哪一档、HTTP 头里的 Retry-After 到底进不进结果），
 * 而这些只有把请求真的发出去才知道。
 *
 * 接收端用 JDK 自带的 [HttpServer]（测试依赖里没有 MockWebServer，也不必为它加依赖）：
 * 每个 @Test 起一台绑定 127.0.0.1 随机端口的服务器，@After 立刻关掉。
 *
 * 取证口：[NetworkClient.sendOnce] 为此从 `private` 放宽到 `internal` 并多了一个
 * **默认仍是全局那把 15s client** 的 [okhttp3.OkHttpClient] 参数 —— 既有调用点一个字没改。
 */
class RealDeliveryContractTest {

    private lateinit var server: HttpServer
    private lateinit var baseUrl: String

    /**
     * 与生产同口径（`retryOnConnectionFailure(false)` —— 不让 OkHttp 自己悄悄重试），
     * 只是把三个超时从 15s 缩到 2s，让「超时」这一档在单测里跑得动。
     */
    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(2, TimeUnit.SECONDS)
        .writeTimeout(2, TimeUnit.SECONDS)
        .readTimeout(2, TimeUnit.SECONDS)
        .retryOnConnectionFailure(false)
        .build()

    @Before
    fun start() {
        // 端口 0 = 让内核挑一个空闲端口；不与任何固定端口撞。
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        baseUrl = "http://127.0.0.1:${server.address.port}"
        server.start()
    }

    @After
    fun stop() {
        server.stop(0)
    }

    /** 注册一条路由；handler 里抛的异常一律咽掉（超时档对端会提前断开）。 */
    private fun route(path: String, handler: (HttpExchange) -> Unit) {
        server.createContext(path) { exchange ->
            try {
                handler(exchange)
            } catch (_: Exception) {
                // 对端已经走了（读超时 / 连接被关）⇒ 不往 dispatcher 线程上抛。
            } finally {
                exchange.close()
            }
        }
    }

    /**
     * 回一发的最小实现：空体走 `-1`（无响应体，304 / 204 必须这么回），
     * 非空体带 `Content-Length`，与真实网关一致。
     */
    private fun respond(
        exchange: HttpExchange,
        code: Int,
        body: String = "",
        headers: Map<String, String> = emptyMap(),
    ) {
        headers.forEach { (k, v) -> exchange.responseHeaders.add(k, v) }
        val bytes = body.toByteArray(Charsets.UTF_8)
        exchange.sendResponseHeaders(code, if (bytes.isEmpty()) -1L else bytes.size.toLong())
        if (bytes.isNotEmpty()) {
            exchange.responseBody.use { it.write(bytes) }
        }
    }

    /** 走生产的那一发：签名件用最朴素的（空签名头），只验投递与判定。 */
    private fun send(
        path: String,
        type: WebhookPayloadBuilder.WebhookType = WebhookPayloadBuilder.WebhookType.GENERIC,
        httpClient: OkHttpClient = client,
    ): WebhookResponseParser.ParseResult =
        NetworkClient.sendOnce(
            WebhookSigner.SignedRequest("$baseUrl$path", """{"title":"t","body":"b"}""", emptyMap()),
            tag = "real-delivery",
            attempt = 0,
            webhookType = type,
            httpClient = httpClient,
        )

    // ── 2xx：成功 / 已受理 ──────────────────────────────────────────────

    @Test
    fun `200 + 空响应体 ⇒ SUCCESS（不是已受理）`() {
        route("/ok-empty") { exchange -> respond(exchange, 200) }

        val result = send("/ok-empty")

        assertEquals(WebhookResponseParser.DeliveryStatus.SUCCESS, result.status)
        assertEquals(200, result.httpCode)
        assertFalse(result.retryable)
        assertEquals("OK (empty body)", result.message)
    }

    @Test
    fun `200 + 纯文本回执（通用 webhook）⇒ SUCCESS`() {
        route("/ok-text") { exchange -> respond(exchange, 200, "OK") }

        val result = send("/ok-text")

        // GENERIC 不是 JSON 契约平台：自建端点回 200 + 纯文本完全合法，不该判失败。
        assertEquals(WebhookResponseParser.DeliveryStatus.SUCCESS, result.status)
        assertEquals(200, result.httpCode)
        assertEquals("OK", result.message)
    }

    @Test
    fun `200 + 企微 errcode 0 ⇒ SUCCESS；errcode 非 0 ⇒ BIZ_FAIL（不重试）`() {
        route("/wecom-ok") { exchange ->
            respond(exchange, 200, """{"errcode":0,"errmsg":"ok"}""")
        }
        route("/wecom-biz") { exchange ->
            respond(exchange, 200, """{"errcode":93000,"errmsg":"invalid webhook url"}""")
        }

        val ok = send("/wecom-ok", WebhookPayloadBuilder.WebhookType.WECHAT_WORK)
        assertEquals(WebhookResponseParser.DeliveryStatus.SUCCESS, ok.status)
        assertEquals(200, ok.httpCode)
        assertEquals("ok", ok.message)

        val biz = send("/wecom-biz", WebhookPayloadBuilder.WebhookType.WECHAT_WORK)
        assertEquals(WebhookResponseParser.DeliveryStatus.BIZ_FAIL, biz.status)
        assertEquals(200, biz.httpCode)
        assertFalse(biz.retryable)
        assertEquals(I18n.msgf("err.bizFailErrcode", 93000, "invalid webhook url"), biz.message)
    }

    @Test
    fun `200 + 非 JSON（JSON 契约平台）⇒ BIZ_FAIL，不给假成功`() {
        // 反代 / 认证门户 / 风控网关最常见的嘴脸：HTTP 200 + 一页 HTML，消息其实没送达。
        val html = "<html><body>login required</body></html>"
        route("/portal") { exchange -> respond(exchange, 200, html) }

        val result = send("/portal", WebhookPayloadBuilder.WebhookType.WECHAT_WORK)

        assertEquals(WebhookResponseParser.DeliveryStatus.BIZ_FAIL, result.status)
        assertEquals(200, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(I18n.msgf("err.nonJson", html.take(120)), result.message)
    }

    @Test
    fun `202 + messageId ⇒ QUEUED（不许停在 SUCCESS）且留得住 messageId`() {
        val body = """{"messageId":"m-202"}"""
        route("/accepted") { exchange -> respond(exchange, 202, body) }

        val result = send("/accepted")

        // P0：202 = 已受理，不是已送达；它没有可查询的终态回执，标 SUCCESS 就是"幽灵消息"。
        assertEquals(WebhookResponseParser.DeliveryStatus.QUEUED, result.status)
        assertEquals(202, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(I18n.msg("err.acceptedQueued"), result.message)
        // 事后查 /status 的唯一钥匙，必须真从响应体里拿到了。
        assertEquals("m-202", result.messageId)
    }

    // ── 4xx / 429 / 5xx ────────────────────────────────────────────────

    @Test
    fun `400 401 403 404 ⇒ HTTP_FAIL 且不重试`() {
        for (code in listOf(400, 401, 403, 404)) {
            val path = "/client-error-$code"
            val body = """{"error":"denied"}"""
            route(path) { exchange -> respond(exchange, code, body) }

            val result = send(path)

            assertEquals("HTTP $code 应判 HTTP_FAIL", WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
            assertEquals(code, result.httpCode)
            assertFalse("HTTP $code 不该重试", result.retryable)
            assertEquals(I18n.msgf("err.httpClient", code, body), result.message)
        }
    }

    @Test
    fun `429 + Retry-After 头 ⇒ RATE_LIMITED 且带回等待秒数`() {
        val body = """{"error":"slow down"}"""
        route("/rate-limited") { exchange ->
            respond(exchange, 429, body, mapOf("Retry-After" to "7"))
        }

        val result = send("/rate-limited")

        assertEquals(WebhookResponseParser.DeliveryStatus.RATE_LIMITED, result.status)
        assertEquals(429, result.httpCode)
        assertTrue(result.retryable)
        // 头里的秒数真进了结果 —— 发送层据此校准限流退避。
        assertEquals(7, result.retryAfterSeconds)
        assertEquals(I18n.msgf("err.httpRate", body), result.message)
    }

    @Test
    fun `500 ⇒ HTTP_FAIL 且可重试`() {
        val body = "upstream is down"
        route("/server-error") { exchange -> respond(exchange, 500, body) }

        val result = send("/server-error")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(500, result.httpCode)
        assertTrue("5xx 应可重试", result.retryable)
        assertEquals(I18n.msgf("err.httpServer", 500, body), result.message)
    }

    // ── 传输层：超时 / 重定向 / 超大响应体 ───────────────────────────────

    @Test
    fun `读超时 ⇒ NETWORK_FAIL（httpCode 0，可重试）`() {
        // 端点连上了却迟迟不回响应头：这是"网络层失败"，不是 HTTP 失败。
        route("/slow") { exchange ->
            Thread.sleep(1500)
            respond(exchange, 200, """{"ok":true}""")
        }
        val impatient = client.newBuilder().readTimeout(300, TimeUnit.MILLISECONDS).build()

        val result = send("/slow", httpClient = impatient)

        assertEquals(WebhookResponseParser.DeliveryStatus.NETWORK_FAIL, result.status)
        assertEquals(0, result.httpCode)
        assertTrue(result.retryable)
        // B13（2026-12-13）：送达侧现在沿用探测侧那套 cause 链分类，把 wire 标记打在
        // message 头部 —— 读超时必须归到 `timeout`，而不是笼统一句"网络没连上"。
        assertTrue(
            "失败原因应说明是网络错误并带上分类标记：${result.message}",
            result.message.startsWith("Network error [timeout]:"),
        )
    }

    @Test
    fun `304 ⇒ HTTP_FAIL（httpRedirect，不重试）`() {
        // OkHttp 不跟随 304 ⇒ 它真的走到了解析器；一个字节都没投递，必须判失败。
        route("/not-modified") { exchange -> respond(exchange, 304) }

        val result = send("/not-modified")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(304, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(I18n.msgf("err.httpRedirect", 304, ""), result.message)
    }

    // ── B14：重定向由发送层自己判（只跟同主机 307/308） ──────────────────

    @Test
    fun `302 ⇒ HTTP_FAIL 且**不跟随**（跟随会把 POST 改写成 GET 并丢掉正文）`() {
        val landed = AtomicInteger(0)
        route("/redirect") { exchange ->
            respond(exchange, 302, "", mapOf("Location" to "/landing"))
        }
        route("/landing") { exchange ->
            landed.incrementAndGet()
            respond(exchange, 200, """{"ok":true}""")
        }

        val result = send("/redirect")

        // B14：老行为是 OkHttp 缺省跟随 ⇒ 302 的 POST 被改成 GET 重发、正文丢掉，
        // 对端回 200 就判 SUCCESS（一条从未投出去的推送被记成"已送达"）。
        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(302, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(
            I18n.msgf("err.httpRedirect", 302, ""),
            result.message,
        )
        // 关键判据：跟随这件事**根本没有发生** —— 落点一次都没被打到。
        assertEquals("302 不该被跟随：跟随那一刻 POST 已经变成 GET", 0, landed.get())
    }

    @Test
    fun `同主机 307 ⇒ 跟随，且方法 正文 与签名头逐跳保留`() {
        val seen = AtomicReference<Triple<String, String, String?>>()
        route("/hop") { exchange ->
            respond(exchange, 307, "", mapOf("Location" to "/final"))
        }
        route("/final") { exchange ->
            val body = exchange.requestBody.readBytes().toString(Charsets.UTF_8)
            seen.set(
                Triple(
                    exchange.requestMethod,
                    body,
                    exchange.requestHeaders.getFirst("X-Signature"),
                ),
            )
            respond(exchange, 200, """{"ok":true}""")
        }

        val payload = """{"title":"t","body":"b"}"""
        val result = NetworkClient.sendOnce(
            WebhookSigner.SignedRequest(
                "$baseUrl/hop",
                payload,
                mapOf("X-Signature" to "sig-1"),
            ),
            tag = "real-delivery",
            attempt = 0,
            httpClient = client,
        )

        // 307/308 的语义就是"方法、正文一个字都不许改"—— 这条路径上的用户靠它工作（B14 原文）。
        assertEquals(WebhookResponseParser.DeliveryStatus.SUCCESS, result.status)
        val hop = seen.get()
            ?: throw AssertionError("307 没有被跟随：第二跳一次都没到")
        assertEquals("POST", hop.first)
        assertEquals(payload, hop.second)
        assertEquals("sig-1", hop.third)
    }

    @Test
    fun `跨主机 307 ⇒ HTTP_FAIL（签名与正文不送过去）`() {
        val landed = AtomicInteger(0)
        route("/cross") { exchange ->
            respond(
                exchange, 307, "",
                mapOf("Location" to "http://localhost:${server.address.port}/elsewhere"),
            )
        }
        route("/elsewhere") { exchange ->
            landed.incrementAndGet()
            respond(exchange, 200, "ok")
        }

        val result = send("/cross")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(307, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(
            I18n.msgf("err.redirectRefused", 307, I18n.msg("err.redirectCrossHost")),
            result.message,
        )
        assertEquals("换主机就不跟：这一发不是同一发，签名与正文都不该出门", 0, landed.get())
    }

    @Test
    fun `307 环 ⇒ 第 4 跳前停住，判 HTTP_FAIL（不无限跟）`() {
        for (i in 1..4) {
            route("/loop$i") { exchange ->
                respond(exchange, 307, "", mapOf("Location" to "/loop${i + 1}"))
            }
        }
        route("/loop5") { exchange -> respond(exchange, 200, "ok") }

        val result = send("/loop1")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(307, result.httpCode)
        assertEquals(
            I18n.msgf("err.redirectRefused", 307, I18n.msg("err.redirectTooMany")),
            result.message,
        )
    }

    @Test
    fun `200 + 2 MiB 响应体 ⇒ HTTP_FAIL（bodyTooLarge，不重试）`() {
        // 超过 ResponseBodyReader 的 1 MiB 上限 ⇒ 封顶读取如实报"被截断"，
        // 2xx 的正文已经不可信，宁可报失败也不发一条"已送达"出去。
        val huge = "a".repeat(2 * 1024 * 1024)
        route("/huge") { exchange -> respond(exchange, 200, huge) }

        val result = send("/huge")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(200, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(I18n.msg("err.bodyTooLarge"), result.message)
    }
}
