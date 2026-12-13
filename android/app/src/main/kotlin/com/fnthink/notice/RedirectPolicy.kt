package com.fnthink.notice

import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import java.io.IOException

/**
 * B14 续：重定向的**唯一**裁决口 —— 真实推送、手动测试、应用通道换 token 三处共用一份。
 *
 * 之前只有 `NetworkClient.sendOnce` 接管了跟随，另外两处仍吃 OkHttp 的缺省
 * （`followRedirects = true`）：
 *  - `MainActivity.testWebhook` / `testAppChannel`：对 301/302/303 仍会跟到 200 报成功 ——
 *    真实推送判失败、测试却说通过，**方向相反的假绿**；
 *  - `AppChannelSpec.fetchToken`：飞书的 `app_id` + `app_secret` 在**正文**里，企微的
 *    `corpsecret` 在 **query** 里；307/308 会把它们连正文/地址一起跟到 `Location` 指的
 *    另一台主机 —— OkHttp 只在换主机时摘 `Authorization`，摘不掉正文与 query 里的 secret。
 *
 * 规则（全部 fail-closed，拒跟一律判失败、不重试）：
 *  1. 只跟 **307/308**；301/302/303 不跟（HTTP 语义允许它们把 POST 改写成 GET 并丢正文，
 *     那就不是「把这一条再发一遍」了）；
 *  2. 不从 https 降到 http；
 *  3. **同源**：host 必须一致；scheme 不变时 port 也必须一致（同一台机器上的另一个服务
 *     也是别人）；http→https 的升级允许端口随 scheme 走（80→443 是这件的常规形态）；
 *  4. `Location` 的 query 必须与原 URL 的 query **逐字节相同** —— `resolve()` 会用 Location
 *     的 query 覆盖原来的，而企微（秒戳）/ 钉钉（毫秒戳）把签名时间戳放在 query 里：第二跳
 *     会变成一条**无签名**请求。我们没有「换个 URL 重新签名」的入口，所以 query 变了就不跟；
 *  5. 最多 [MAX_HOPS] 跳（挡环）。
 *
 * 被拒时抛 [Refused]（响应已关闭）：调用方按失败处理。因为不重试，单次发送最多
 * 1 + [MAX_HOPS] = 4 次请求，有界。
 */
internal object RedirectPolicy {

    /** 最多跟几跳。 */
    const val MAX_HOPS = 3

    /**
     * 拒跟。继承 [IOException] 是为了让既有 `catch (e: Exception)` 链路照旧接得住
     * （它最终还是判失败）；需要具体原因的调用方另加一条 `catch (e: Refused)`。
     */
    class Refused(val code: Int, val reasonKey: String, message: String) : IOException(message)

    /** 与注入的 client 无关地关掉 OkHttp 的缺省跟随（派生 client 共享连接池 / 线程池 / 拦截器）。 */
    fun direct(base: OkHttpClient): OkHttpClient = base.newBuilder().followRedirects(false).build()

    private class Decision(val nextUrl: String?, val problemKey: String?)

    private fun decide(currentUrl: String, location: String?, hops: Int): Decision {
        val from = currentUrl.toHttpUrlOrNull()
            ?: return Decision(null, "err.redirectNoLocation")
        val to = location?.takeIf { it.isNotBlank() }?.let { from.resolve(it) }
            ?: return Decision(null, "err.redirectNoLocation")
        if (from.isHttps && !to.isHttps) return Decision(null, "err.redirectDowngrade")
        if (to.host != from.host) return Decision(null, "err.redirectCrossHost")
        if (to.isHttps == from.isHttps && to.port != from.port) {
            return Decision(null, "err.redirectCrossPort")
        }
        if (to.encodedQuery != from.encodedQuery) return Decision(null, "err.redirectQueryLost")
        if (hops >= MAX_HOPS) return Decision(null, "err.redirectTooMany")
        return Decision(to.toString(), null)
    }

    /**
     * 发一发，返回**最终**响应（调用方负责 `use` / `close`）。
     *
     * · 301/302/303 原样返回 3xx（交给解析器判 `HTTP_FAIL`）；
     * · 307/308 按 [decide] 跟 —— `Request.newBuilder().url(...)` 会把方法、正文、全部头
     *   原样带走（307/308 的语义就是「一个字都不许改」）；
     * · 拒跟抛 [Refused]，此时响应已经关掉，不会泄漏连接。
     */
    fun execute(base: OkHttpClient, request: Request): Response {
        val client = direct(base)
        var current = request
        var hops = 0
        while (true) {
            val response = client.newCall(current).execute()
            val code = response.code
            if (code != 307 && code != 308) return response
            val location = response.header("Location")
            response.close()
            val decision = decide(current.url.toString(), location, hops)
            val problemKey = decision.problemKey
            if (problemKey != null) {
                throw Refused(
                    code, problemKey,
                    I18n.msgf("err.redirectRefused", code, I18n.msg(problemKey)),
                )
            }
            hops += 1
            current = current.newBuilder().url(decision.nextUrl!!).build()
        }
    }

    /**
     * http→https 的**升级**提示：301/302/303 未跟随，但 `Location` 只是把同一地址升到 https。
     *
     * 这是「用户配了 `http://`、对端 301 到 `https://`」的常见形态。不跟随是对的
     * （跟随会降级成 GET 丢正文），但此时光说「重定向未送达」不够 —— 用户只需要把通道地址
     * 从 http 改成 https。返回非 null 时调用方据此换一条更可执行的文案。
     */
    fun upgradeTarget(currentUrl: String, code: Int, location: String?): HttpUrl? {
        if (code !in 301..303) return null
        val from = currentUrl.toHttpUrlOrNull() ?: return null
        if (from.isHttps) return null
        val to = location?.takeIf { it.isNotBlank() }?.let { from.resolve(it) } ?: return null
        return to.takeIf { it.isHttps && it.host == from.host }
    }
}
