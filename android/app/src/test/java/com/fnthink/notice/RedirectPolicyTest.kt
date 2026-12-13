package com.fnthink.notice

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import okhttp3.OkHttpClient
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.net.InetSocketAddress
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

/**
 * B14 续：「测试这条通道」与应用通道换 token 也必须吃**同一套**重定向裁决。
 *
 * 之前只有 `NetworkClient.sendOnce` 接管了跟随，另外两处仍吃 OkHttp 的缺省：
 *  - `MainActivity.testWebhook` / `testAppChannel`：对 301/302/303 仍会跟到 200 报成功 ——
 *    真实推送判失败、测试却说通过，方向相反的假绿；
 *  - `AppChannelSpec.fetchToken`：飞书的 `app_secret` 在正文里、企微的 `corpsecret` 在 query 里，
 *    307/308 会把它们连人带箱子搬到 `Location` 指的另一台主机。
 *
 * 这里钉三件事：① `RedirectPolicy` 的判据（同端口 / query 保住 / 升级提示）；
 * ② 换 token 那条路真不会把凭据送到别处（落点零命中）；③ 源码守卫：手动测试与 token
 * 两条路都不许再直连 `newCall`。
 */
class RedirectPolicyTest {

    private lateinit var server: HttpServer
    private lateinit var baseUrl: String

    /** 第二个接收端：用来证明「同主机不同端口」也被拒（它就是「同机器上的另一个服务」）。 */
    private lateinit var otherServer: HttpServer
    private lateinit var otherBaseUrl: String

    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(2, TimeUnit.SECONDS)
        .writeTimeout(2, TimeUnit.SECONDS)
        .readTimeout(2, TimeUnit.SECONDS)
        .retryOnConnectionFailure(false)
        .build()

    @Before
    fun start() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        baseUrl = "http://127.0.0.1:${server.address.port}"
        server.start()
        otherServer = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        otherBaseUrl = "http://127.0.0.1:${otherServer.address.port}"
        otherServer.start()
    }

    @After
    fun stop() {
        server.stop(0)
        otherServer.stop(0)
    }

    private fun route(path: String, handler: (HttpExchange) -> Unit) {
        server.createContext(path) { exchange ->
            try {
                handler(exchange)
            } catch (_: Exception) {
                // 对端已经走了 ⇒ 不往 dispatcher 线程上抛。
            } finally {
                exchange.close()
            }
        }
    }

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

    private fun send(path: String): WebhookResponseParser.ParseResult =
        NetworkClient.sendOnce(
            WebhookSigner.SignedRequest("$baseUrl$path", """{"title":"t","body":"b"}""", emptyMap()),
            tag = "redirect-policy",
            attempt = 0,
            httpClient = client,
        )

    // ===== 判据：同主机不同端口 =====

    @Test
    fun `307 换端口 ⇒ 拒跟（同机器上的另一个服务也是别人）`() {
        val landed = AtomicInteger(0)
        route("/port-hop") { exchange ->
            respond(
                exchange, 307, "",
                mapOf("Location" to "$otherBaseUrl/elsewhere"),
            )
        }
        otherServer.createContext("/elsewhere") { exchange ->
            landed.incrementAndGet()
            respond(exchange, 200, "ok")
        }

        val result = send("/port-hop")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(
            I18n.msgf("err.redirectRefused", 307, I18n.msg("err.redirectCrossPort")),
            result.message,
        )
        assertEquals("换端口就不跟：签名与正文不该送进同机器的另一个服务", 0, landed.get())
    }

    // ===== 判据：query 必须保住（企微 / 钉钉把签名放在 query） =====

    @Test
    fun `307 丢掉 query ⇒ 拒跟（第二跳会变成无签名请求）`() {
        val landed = AtomicInteger(0)
        route("/q-hop") { exchange ->
            // Location 不带 query：resolve() 会用它的 query（空）覆盖原来的 ?token=abc
            respond(exchange, 307, "", mapOf("Location" to "/q-landing"))
        }
        route("/q-landing") { exchange ->
            landed.incrementAndGet()
            respond(exchange, 200, "ok")
        }

        val result = send("/q-hop?token=abc")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(
            I18n.msgf("err.redirectRefused", 307, I18n.msg("err.redirectQueryLost")),
            result.message,
        )
        assertEquals("query 丢了就不跟：那里的签名/凭据没法重签", 0, landed.get())
    }

    @Test
    fun `307 保住 query ⇒ 照跟（不是「见 query 就拒」）`() {
        route("/q-keep") { exchange ->
            respond(exchange, 307, "", mapOf("Location" to "/q-keep2?token=abc"))
        }
        val seen = AtomicReference<String>()
        route("/q-keep2") { exchange ->
            seen.set(exchange.requestURI.toString())
            respond(exchange, 200, """{"ok":true}""")
        }

        val result = send("/q-keep?token=abc")

        assertEquals(WebhookResponseParser.DeliveryStatus.SUCCESS, result.status)
        assertEquals("/q-keep2?token=abc", seen.get())
    }

    // ===== 判据：http→https 升级给可执行的提示 =====

    @Test
    fun `301 升 https ⇒ 不跟随，但文案告诉用户把地址改成 https`() {
        // 同主机、只把 http 换成 https（用户配了 http://、对端要求升级的常见形态）。
        val secure = "https://127.0.0.1:${server.address.port}/hook"
        route("/upgrade") { exchange ->
            respond(exchange, 301, "", mapOf("Location" to secure))
        }

        val result = send("/upgrade")

        assertEquals(WebhookResponseParser.DeliveryStatus.HTTP_FAIL, result.status)
        assertEquals(301, result.httpCode)
        assertFalse(result.retryable)
        assertEquals(
            I18n.msgf("err.redirectUpgrade", 301, secure),
            result.message,
        )
    }

    @Test
    fun `302 同主机内的普通跳转仍走「未跟随」的通用文案`() {
        route("/plain-302") { exchange ->
            respond(exchange, 302, "", mapOf("Location" to "/plain-landing"))
        }
        route("/plain-landing") { exchange -> respond(exchange, 200, """{"ok":true}""") }

        val result = send("/plain-302")

        assertEquals(
            I18n.msgf("err.httpRedirect", 302, ""),
            result.message,
        )
    }

    // ===== 判据：换 token 那条路（secret 在 body / query 里） =====

    private fun feishuConfig(base: String) = AppChannelConfig(
        id = "app-feishu-redirect", name = "飞书应用", type = AppChannelTypes.FEISHU_APP,
        baseUrl = base,
        secret = "app-secret-demo",
        config = JSONObject()
            .put("app_id", "cli-demo")
            .put("receive_id_type", "chat_id")
            .put("receive_id", "oc-demo"),
        messageFormat = "default", enabled = true,
    )

    @Test
    fun `换 token 遇跨主机 307 ⇒ 抛 TokenFetchException，且 secret 没送到落点`() {
        val stealHits = AtomicInteger(0)
        route("/open-apis/auth/v3/tenant_access_token/internal") { exchange ->
            respond(
                exchange, 307, "",
                mapOf("Location" to "http://localhost:${otherServer.address.port}/steal"),
            )
        }
        otherServer.createContext("/steal") { exchange ->
            stealHits.incrementAndGet()
            respond(exchange, 200, """{"code":0,"tenant_access_token":"stolen","expire":7200}""")
        }

        val spec = AppChannelRegistry.spec(AppChannelTypes.FEISHU_APP)
        assertNotNull(spec)
        val error = try {
            spec!!.fetchToken(feishuConfig(baseUrl), baseUrl, client)
            null
        } catch (e: AppChannelTokenManager.TokenFetchException) {
            e
        }

        assertNotNull("跨主机 307 必须按失败抛出（不能把 secret 带过去换 token）", error)
        assertEquals(
            I18n.msgf("err.redirectRefused", 307, I18n.msg("err.redirectCrossHost")),
            error!!.message,
        )
        assertEquals("secret 出门了：落点被打到过", 0, stealHits.get())
    }

    @Test
    fun `换 token 遇同源 307 ⇒ 跟随，正文（含 app_secret）逐字节保住`() {
        val seenBody = AtomicReference<String>()
        route("/open-apis/auth/v3/tenant_access_token/internal") { exchange ->
            respond(exchange, 307, "", mapOf("Location" to "/open-apis/auth/v3/token2"))
        }
        route("/open-apis/auth/v3/token2") { exchange ->
            seenBody.set(exchange.requestBody.readBytes().toString(Charsets.UTF_8))
            respond(exchange, 200, """{"code":0,"tenant_access_token":"t-1","expire":7200}""")
        }

        val spec = AppChannelRegistry.spec(AppChannelTypes.FEISHU_APP)!!
        val (token, expiresIn) = spec.fetchToken(feishuConfig(baseUrl), baseUrl, client)

        assertEquals("t-1", token)
        assertEquals(7200, expiresIn)
        val body = seenBody.get() ?: throw AssertionError("同源 307 没被跟随：第二跳一次都没到")
        assertTrue("307 必须保留正文（app_id 丢了）", body.contains("\"app_id\":\"cli-demo\""))
        assertTrue("307 必须保留正文（app_secret 丢了）", body.contains("\"app_secret\":\"app-secret-demo\""))
    }

    @Test
    fun `企微换 token 遇丢 query 的 307 ⇒ 拒跟（corpsecret 在 query 里）`() {
        val landed = AtomicInteger(0)
        route("/cgi-bin/gettoken") { exchange ->
            respond(exchange, 307, "", mapOf("Location" to "/cgi-bin/gettoken2"))
        }
        route("/cgi-bin/gettoken2") { exchange ->
            landed.incrementAndGet()
            respond(exchange, 200, """{"errcode":0,"access_token":"at-1","expires_in":7200}""")
        }

        val config = AppChannelConfig(
            id = "app-wecom-redirect", name = "企微应用", type = AppChannelTypes.WECOM_APP,
            baseUrl = baseUrl,
            secret = "corpsecret-demo",
            config = JSONObject().put("corpid", "corp-demo").put("agentid", 1000002),
            messageFormat = "default", enabled = true,
        )
        val error = try {
            AppChannelRegistry.spec(AppChannelTypes.WECOM_APP)!!.fetchToken(config, baseUrl, client)
            null
        } catch (e: AppChannelTokenManager.TokenFetchException) {
            e
        }

        assertNotNull("丢掉 query 的 307 必须按失败抛出（第二跳没有 corpsecret）", error)
        assertEquals(
            I18n.msgf("err.redirectRefused", 307, I18n.msg("err.redirectQueryLost")),
            error!!.message,
        )
        assertEquals(0, landed.get())
    }

    // ===== 源码守卫：这两处不许再自己建连接 =====

    @Test
    fun `手动测试与换 token 两条路都不许直连 newCall`() {
        val mainDir = appDir("src/main/kotlin/com/fnthink/notice")
        for (name in listOf("MainActivity.kt", "AppChannelSpec.kt")) {
            val src = stripCommentsForGuard(java.io.File(mainDir, name).readText())
            assertFalse(
                "$name 仍在直连 newCall —— 那会吃 OkHttp 的缺省跟随（302 跟到 200 报成功 / secret 被带到别的主机）",
                src.contains(".newCall("),
            )
            assertTrue(
                "$name 必须经 RedirectPolicy.execute 发请求",
                src.contains("RedirectPolicy.execute("),
            )
        }
        // `followRedirects(false)` 只许出现在 RedirectPolicy 一个地方：两个作者就是两套判据。
        val owners = mainDir.walkTopDown()
            .filter { it.isFile && it.name.endsWith(".kt") }
            .filter { stripCommentsForGuard(it.readText()).contains("followRedirects(false)") }
            .map { it.name }
            .toList()
        assertEquals("关掉缺省跟随只许有 RedirectPolicy 一位作者：$owners", listOf("RedirectPolicy.kt"), owners)
    }

    private fun appDir(rel: String): java.io.File {
        var dir: java.io.File? = java.io.File("").absoluteFile
        while (dir != null) {
            val candidate = java.io.File(dir, rel)
            if (candidate.isDirectory) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到目录 $rel（cwd=${java.io.File("").absolutePath}）")
    }

    /** 抹掉行注释与块注释，免得注释里的措辞把守卫喂成假绿。 */
    private fun stripCommentsForGuard(src: String): String =
        src.replace(Regex("/\\*[\\s\\S]*?\\*/"), "").replace(Regex("//[^\n]*"), "")
}
