package com.fnthink.notice

import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/**
 * 通道健康探测（P2）。
 *
 * 对用户配置的 Webhook URL 发起轻量 HEAD 请求：**任何 HTTP 响应（含 4xx/405）都视为
 * 连通**——各平台的 webhook 端点对 HEAD 的合法响应不同（Slack 405 / Discord 401 /
 * ntfy 200 JSON feed），无法也无需按业务码判定；只有超时 / DNS 失败 / 连接拒绝
 * 才判定为「连接失败」。业务层健康由最近一次真实推送的送达结果（delivery log）反映。
 *
 * ⚠ 探测**不能**证明"推送能送达"：凭据填错时端点照样回 401，这一发仍算连通。
 * 所以「清除发送侧连续失败计数」这件事**不**看 [ProbeResult.reachable]，只看
 * [ProbeResult.countsAsSendEvidence]（2xx/3xx）—— 那是 B15 修掉的那个形状：
 * 拿"有响应"当"这一发能过"，凭据填错的通道会被每一次自动探测救回主通道。
 *
 * 结果不落盘：Flutter 端触发探测时携带 channelId，结果即时回传并由 Dart 持久化
 * （SharedPreferences），与通道卡片徽标共用一份数据源。
 */
object ChannelHealthProbe {

    /**
     * 探测失败的原因分类（**wire 值一律 ASCII**：原生这边不做翻译，Dart 侧按值翻成人话）。
     *
     * 为什么需要：原来 `catch (_: Exception)` 把异常类型与消息全丢了，界面只能说"不可达"。
     * 而"明文 HTTP 被系统拒绝"恰恰是最常见、也最需要说出口的那一类 —— 它来自
     * `network_security_config` 的 `cleartextTrafficPermitted=false`（Android 9 起对 OkHttp
     * 生效），与网络抖动完全是两回事。
     */
    enum class FailureKind(val wire: String) {
        /** URL 不是 http/https（前置校验就没过，根本没发请求） */
        INVALID_URL("invalid_url"),

        /** 系统网络安全策略拒绝明文 HTTP（cleartext not permitted） */
        CLEARTEXT_BLOCKED("cleartext_blocked"),

        /** 连接 / 读 / 整体调用超时 */
        TIMEOUT("timeout"),

        /** 域名解析失败 */
        DNS("dns"),

        /** 连接被拒（对端没在听） */
        CONNECT_REFUSED("connect_refused"),

        /** TLS 握手 / 证书校验失败 */
        TLS("tls"),

        /** 其它网络错误 */
        OTHER("other"),
    }

    data class ProbeResult(
        val reachable: Boolean,
        val latencyMs: Int,
        val httpCode: Int,
        /** 失败原因分类；可达时为 null */
        val failureKind: FailureKind? = null,
        /**
         * 幻念端点探针的权威结论（`/probe` 响应里的 `ready`）：
         * true = 这条入口现在收得进；false = 问到了但结论是"不收"（或拿不到结论）；
         * null = 不适用（普通 webhook 的 HEAD 探测）。
         */
        val endpointReady: Boolean? = null,
    ) {
        /**
         * 「这一发探测能不能当**发送侧**的救免证据」（B15）。
         *
         * 只有 **2xx / 3xx** 才算 —— 那是「这条请求真的过得了」。401 / 403 / 405 这类是
         * 「端点活着、但这一发过不去」：**凭据填错恰好就长这样**。拿它清掉发送侧的连续失败
         * 计数，结果就是「凭据填错、端点可达」的通道被每一次自动探测救回主通道 ——
         * 主备锁存失效、推送继续失败、而徽标显示正常（B15 记的正是这个形状）。
         *
         * 与 [reachable] 分得很清：后者回答「**连不连得上**」（界面徽标用它，任何 HTTP 响应
         * 都算连通，各平台 webhook 对 HEAD 的合法响应本就五花八门），前者回答
         * 「**这一发过不过得了**」。两个问题混成一句判据，就是 B15。
         */
        fun countsAsSendEvidence(): Boolean =
            reachable && httpCode in 200..399 && endpointReady != false
    }

    private val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(8, TimeUnit.SECONDS)
            .readTimeout(8, TimeUnit.SECONDS)
            .callTimeout(8, TimeUnit.SECONDS)
            .retryOnConnectionFailure(false)
            .build()
    }

    /** 仅接受 http/https（构造 URL 前置校验） */
    fun isProbeableUrl(url: String): Boolean {
        val u = url.trim()
        return u.startsWith("https://") || u.startsWith("http://")
    }

    /**
     * 把一次探测抛出的异常归类（纯函数，JVM 可测）。
     *
     * 走 cause 链：OkHttp 会把底层异常包一层，只看最外层会全落进 [FailureKind.OTHER]。
     * 消息判据排在类型判据之前 —— 明文被拒在两家实现里都是 `UnknownServiceException`
     * （OkHttp: "CLEARTEXT communication to X not permitted by network security policy"；
     * 平台: "Cleartext HTTP traffic to X not permitted"），类型上不唯一、消息上才唯一。
     */
    fun classify(error: Throwable?): FailureKind {
        var cur: Throwable? = error
        var hops = 0
        while (cur != null && hops++ < 8) {
            val message = cur.message.orEmpty()
            if (message.contains("cleartext", ignoreCase = true) &&
                message.contains("not permitted", ignoreCase = true)
            ) {
                return FailureKind.CLEARTEXT_BLOCKED
            }
            when (cur) {
                is java.net.UnknownHostException -> return FailureKind.DNS
                is java.net.SocketTimeoutException -> return FailureKind.TIMEOUT
                is java.io.InterruptedIOException -> return FailureKind.TIMEOUT
                is java.net.ConnectException -> return FailureKind.CONNECT_REFUSED
                is javax.net.ssl.SSLException -> return FailureKind.TLS
            }
            cur = cur.cause
        }
        return FailureKind.OTHER
    }

    /** 同步探测（调用方自行放 IO 线程）；[url] 不合法或网络失败 → reachable=false */
    fun probe(url: String): ProbeResult {
        val trimmed = url.trim()
        if (!isProbeableUrl(trimmed)) {
            return ProbeResult(false, 0, 0, FailureKind.INVALID_URL)
        }
        // 幻念的 webhook 端点是 POST-only（`postOnly` 默认开）：HEAD 会吃 405，就算
        // 端点允许 GET 也只会在空载荷上吃 400 ⇒ 永远造不出「发送侧证据」，连续失败
        // 计数清不掉。识别出端点 URL 时改打非侵入探针 `POST /api/fnthink/p/<id>/probe`
        // （Bearer 口令，结论在响应正文 ready，一条都不投）。
        val endpoint = fnthinkEndpointProbeTarget(trimmed)
        if (endpoint != null) return probeFnthinkEndpoint(endpoint)
        val start = System.currentTimeMillis()
        return try {
            val request = Request.Builder()
                .url(trimmed)
                .head()
                .addHeader("User-Agent", "NotificationMonitor/1.0")
                .build()
            client.newCall(request).execute().use { response ->
                ProbeResult(
                    reachable = true,
                    latencyMs = (System.currentTimeMillis() - start).toInt(),
                    httpCode = response.code,
                )
            }
        } catch (e: Exception) {
            ProbeResult(
                reachable = false,
                latencyMs = (System.currentTimeMillis() - start).toInt(),
                httpCode = 0,
                failureKind = classify(e),
            )
        }
    }

    internal data class EndpointProbeTarget(val probeUrl: String, val secret: String)

    /**
     * 从幻念端点 URL 里削出非侵入探针目标；不是这个形状 → null。
     *
     * 认的是路径段 `api/fnthink/p/<endpointId>/<secret>`（允许反代前缀，尾段必须正好是
     * 口令）：口令从路径搬进 `Authorization: Bearer`，端点 id 保留，尾段换成字面量
     * `probe` —— 与契约 `endpoint.probe.bearerPath` 同形。用路径而非 host 识别，自部署
     * 服务器不需要额外维护 host 名单。
     */
    internal fun fnthinkEndpointProbeTarget(url: String): EndpointProbeTarget? {
        val parsed = url.trim().toHttpUrlOrNull() ?: return null
        val segs = parsed.pathSegments.toMutableList()
        if (segs.isNotEmpty() && segs.last().isEmpty()) segs.removeAt(segs.size - 1)
        if (segs.size < 5) return null
        val marker = (0..segs.size - 5).firstOrNull { i ->
            segs[i] == "api" && segs[i + 1] == "fnthink" && segs[i + 2] == "p"
        } ?: return null
        if (marker + 5 != segs.size) return null
        val endpointId = segs[marker + 3]
        val secret = segs[marker + 4]
        if (endpointId.isEmpty() || secret.isEmpty()) return null
        val builder = parsed.newBuilder()
        builder.encodedPath("/")
        for (i in 0..marker + 3) builder.addPathSegment(segs[i])
        builder.addPathSegment("probe")
        builder.query(null).fragment(null)
        return EndpointProbeTarget(builder.build().toString(), secret)
    }

    /** 解析端点探针响应正文里的 `ready`；正文不是 JSON / 读不出布尔 → null（没问到）。 */
    internal fun parseEndpointReady(body: String): Boolean? = try {
        JSONObject(body).opt("ready") as? Boolean
    } catch (_: Exception) {
        null
    }

    private fun probeFnthinkEndpoint(target: EndpointProbeTarget): ProbeResult {
        val start = System.currentTimeMillis()
        return try {
            val request = Request.Builder()
                .url(target.probeUrl)
                .post("{}".toRequestBody("application/json; charset=utf-8".toMediaType()))
                .header("Authorization", "Bearer ${target.secret}")
                .addHeader("User-Agent", "NotificationMonitor/1.0")
                .build()
            client.newCall(request).execute().use { response ->
                val latency = (System.currentTimeMillis() - start).toInt()
                if (response.code == 200) {
                    val ready = parseEndpointReady(ResponseBodyReader.readCapped(response.body).first)
                    when (ready) {
                        true -> ProbeResult(
                            reachable = true,
                            latencyMs = latency,
                            httpCode = 200,
                            endpointReady = true,
                        )
                        // 服务端明确说"这条入口现在收不进"：徽标要红，不能显示正常
                        false -> ProbeResult(
                            reachable = false,
                            latencyMs = latency,
                            httpCode = 200,
                            failureKind = FailureKind.OTHER,
                            endpointReady = false,
                        )
                        // 200 但读不出结论（反代错误页 / 旧版本没这枚键）：算可达，但不算发送证据
                        null -> ProbeResult(
                            reachable = true,
                            latencyMs = latency,
                            httpCode = 200,
                            endpointReady = false,
                        )
                    }
                } else {
                    // 非 200（429 洪水闸 / 404 探针未挂 / 反代拦截）：连得上但没问到结论；
                    // 按 B15 同一口径：可达 ≠ 这一发过得了，不给发送证据。
                    ProbeResult(
                        reachable = true,
                        latencyMs = latency,
                        httpCode = response.code,
                        endpointReady = false,
                    )
                }
            }
        } catch (e: Exception) {
            ProbeResult(
                reachable = false,
                latencyMs = (System.currentTimeMillis() - start).toInt(),
                httpCode = 0,
                failureKind = classify(e),
            )
        }
    }
}
