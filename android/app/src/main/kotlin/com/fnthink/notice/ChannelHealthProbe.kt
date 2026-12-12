package com.fnthink.notice

import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

/**
 * 通道健康探测（P2）。
 *
 * 对用户配置的 Webhook URL 发起轻量 HEAD 请求：**任何 HTTP 响应（含 4xx/405）都视为
 * 连通**——各平台的 webhook 端点对 HEAD 的合法响应不同（Slack 405 / Discord 401 /
 * ntfy 200 JSON feed），无法也无需按业务码判定；只有超时 / DNS 失败 / 连接拒绝
 * 才判定为「连接失败」。业务层健康由最近一次真实推送的送达结果（delivery log）反映。
 *
 * ⚠ 探测因此**不能**证明"推送能送达"：凭据填错时端点照样回 401，这一发仍算连通。
 * 而 `MainActivity.probeChannelHealth` 会在「可达」时清掉发送侧的连续失败计数
 * （`ChannelAvailability.resetWebhookFailuresForUrl`）—— 两件事的口径冲突见
 * `docs/core_paths_verification.md` 附录 B 的 B15。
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
    )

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
        if (!isProbeableUrl(url)) {
            return ProbeResult(false, 0, 0, FailureKind.INVALID_URL)
        }
        val start = System.currentTimeMillis()
        return try {
            val request = Request.Builder()
                .url(url.trim())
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
}
