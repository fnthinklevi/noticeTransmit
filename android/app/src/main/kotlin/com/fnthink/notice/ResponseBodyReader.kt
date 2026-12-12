package com.fnthink.notice

import okhttp3.ResponseBody
import java.io.ByteArrayOutputStream

/**
 * 响应体读取的**唯一**入口：封顶读取（R10）。
 *
 * 此前各发送路径都是 `response.body.string()` —— OkHttp 会把**整份**响应体读进一个
 * String。webhook 的回执正常只有几十字节，但端点地址是用户自己配的：一个回 200 +
 * 几百 MB 的端点（或被反代 / 认证门户接管后回一整页错误 HTML）就能把进程撑爆，而在那
 * 之前界面不会有任何提示。
 *
 * 封顶之后：超限只读前 [MAX_RESPONSE_BODY_BYTES] 字节，并**如实**告诉调用方「被截断
 * 了」，由解析器决定怎么判（2xx 被截断 ⇒ 无法确认送达，见
 * [WebhookResponseParser.parseBySpec]）。截断后不再继续读 —— 剩余内容由调用方的
 * `use {}` 关闭连接时丢弃。
 */
internal object ResponseBodyReader {

    /**
     * 单次响应体读取上限：1 MiB。
     *
     * 取值理由：webhook / 应用通道的回执都在几百字节量级（企微 `{"errcode":0}`、幻念
     * 202 的 `{"messageId":...}`、ntfy 的 text/plain），1 MiB 留了三个数量级的余量，
     * 不会误伤"回显整个请求体"的调试端点；同时又确实挡住了"几百 MB 把进程撑爆"那一类。
     */
    const val MAX_RESPONSE_BODY_BYTES = 1024 * 1024

    /** 读缓冲：8 KiB，与 OkHttp 默认段大小同量级。 */
    private const val CHUNK_BYTES = 8 * 1024

    /**
     * 读出至多 [limit] 字节；返回 (正文, 是否被截断)。
     *
     * * 正常回执（几十字节）：整份读出、`truncated = false` —— 零行为变化；
     * * 恰好等于上限：`truncated = false`（多探一个字节才知道后面还有没有内容）；
     * * 超过上限：只保留前 [limit] 字节、`truncated = true`，且**不再往下读**。
     *
     * 字符集取响应头 `Content-Type` 里的 charset，缺省 UTF-8（与
     * `ResponseBody.string()` 的口径一致）。
     */
    fun readCapped(
        body: ResponseBody,
        limit: Int = MAX_RESPONSE_BODY_BYTES,
    ): Pair<String, Boolean> {
        val charset = body.contentType()?.charset() ?: Charsets.UTF_8
        val out = ByteArrayOutputStream()
        var total = 0
        var truncated = false
        body.byteStream().use { input ->
            val buf = ByteArray(CHUNK_BYTES)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                val room = limit - total
                if (n >= room) {
                    if (room > 0) out.write(buf, 0, room)
                    // n > room ⇒ 这一段本身就超了；n == room ⇒ 正好读到上限，再探一个字节
                    truncated = (n > room) || input.read() >= 0
                    break
                }
                out.write(buf, 0, n)
                total += n
            }
        }
        return String(out.toByteArray(), charset) to truncated
    }
}
