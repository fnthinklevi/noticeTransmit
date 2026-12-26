package com.fnthink.notice

import android.content.Context
import android.util.Log
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder
import java.util.Collections

/**
 * 幻念端点 webhook 的「202 之后」回执轮询器。
 *
 * 为什么需要它：端点 webhook 的 202 只代表服务端受理，端点面本身不产回执。
 * 服务端另外提供了 `GET /api/fnthink/p/:endpointId/status?messageId=`（Bearer 口令），
 * 能返回 `state=delivered/displayed/...`。202 body 里的 `messageId` 就是唯一钥匙。
 *
 * 纪律：
 * - 只轮询**幻念端点**的 202，且必须有 messageId；普通 webhook 的 202 没有这个字段，不猜。
 * - 只有终态才回传：`delivered` / `displayed` / `expired` / `dropped`。中间态
 *   `queued/delivering/waiting_online` 继续等，不把「还在路上」写成失败。
 * - 回传统一落 [DeliveryNotifier]，与发送结果走同一条广播 + 持久化队列，Flutter 侧
 *   的 `updateDelivery` 认 `DELIVERED/DISPLAYED` 两档。
 * - 待轮询条目落 SharedPreferences：服务被杀/Activity 被回收后，下次服务启动
 *   `resume()` 还能接着查，不会因为进程死掉永远停在 queued。
 */
object FnthinkReceiptPoller {
    private const val TAG = "FnthinkReceipt"
    private const val PREFS_NAME = "fnthink_receipt_pending"
    private const val KEY_PENDING = "pending"
    private const val MAX_ITEMS = 100
    private const val MAX_AGE_MS = 24L * 60 * 60 * 1000
    private const val POLL_BUDGET_MS = 10L * 60 * 1000
    private const val CONNECT_TIMEOUT_MS = 8_000
    private const val READ_TIMEOUT_MS = 8_000

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val running: MutableSet<String> = Collections.synchronizedSet(mutableSetOf())

    /**
     * 这一发要不要挂 `/status` 回执轮询（纯判据，所有 webhook 发送出口共用）。
     *
     * 三个条件缺一不可：状态是 QUEUED（202 受理）、响应里带回了 messageId、
     * 目标 URL 是 `/p/:endpointId/:secret` 端点形状（[buildStatusUrl] 能拼出查询地址）。
     * 普通 webhook 的 202 没有 messageId，也不具备端点形状，不会白占轮询协程。
     */
    fun shouldSchedule(channelUrl: String, result: WebhookResponseParser.ParseResult): Boolean {
        if (result.status != WebhookResponseParser.DeliveryStatus.QUEUED) return false
        val messageId = result.messageId?.takeIf { it.isNotBlank() } ?: return false
        return buildStatusUrl(channelUrl, messageId) != null
    }

    /**
     * 所有可能拿到幻念端点 202 的发送出口统一从这里挂回执轮询：
     * 通知 webhook（WebhookSender）、短信（SmsDispatcher）、来电（PhoneCallReceiver）、
     * 幻念通道 webhook 目标（ChannelFanout.dispatchFnthinkHook）与重试队列（RetryQueue）。
     *
     * 短信转发曾经绕开这里：`SmsDispatcher.sendWebhook` 只回传了 `queued` 不挂轮询，
     * 目标设备秒收、历史那一格却永远停在「已推送到服务器 · 待目标设备上线」。
     * 新出口别再手写 `if (status == QUEUED)` 复制一份判据 —— 直接调这个入口。
     */
    fun scheduleIfQueued(
        context: Context,
        notificationId: String,
        channelUrl: String,
        result: WebhookResponseParser.ParseResult,
        channelId: String = "",
    ) {
        if (!shouldSchedule(channelUrl, result)) return
        val messageId = result.messageId?.takeIf { it.isNotBlank() } ?: return
        schedule(
            context = context,
            notificationId = notificationId,
            channelUrl = channelUrl,
            messageId = messageId,
            attempts = result.attempts,
            elapsedMs = result.elapsedMs,
            channelId = channelId,
        )
    }

    /**
     * 挂一条轮询。重复 messageId 只保留一个协程；重复调用会刷新持久化条目（保留原 createdAt）。
     */
    fun schedule(
        context: Context,
        notificationId: String,
        channelUrl: String,
        messageId: String,
        attempts: Int = 0,
        elapsedMs: Int = 0,
        channelId: String = "",
    ) {
        if (notificationId.isBlank() || channelUrl.isBlank() || messageId.isBlank()) return
        val app = context.applicationContext
        val entry = Entry(
            notificationId = notificationId,
            channelUrl = channelUrl,
            channelId = channelId,
            messageId = messageId,
            attempts = attempts,
            elapsedMs = elapsedMs,
            createdAt = System.currentTimeMillis(),
        )
        upsert(app, entry)
        if (!running.add(messageId)) return
        scope.launch {
            try {
                poll(app, entry)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w(TAG, "receipt poll failed messageId=${shortId(messageId)}", e)
            } finally {
                running.remove(messageId)
                remove(app, messageId)
            }
        }
    }

    /** 服务启动时续上还没终结的轮询（进程被杀/Activity 被回收后的补偿）。 */
    fun resume(context: Context) {
        val app = context.applicationContext
        val now = System.currentTimeMillis()
        for (entry in read(app)) {
            if (now - entry.createdAt > MAX_AGE_MS) {
                remove(app, entry.messageId)
                continue
            }
            schedule(
                context = app,
                notificationId = entry.notificationId,
                channelUrl = entry.channelUrl,
                messageId = entry.messageId,
                attempts = entry.attempts,
                elapsedMs = entry.elapsedMs,
                channelId = entry.channelId,
            )
        }
    }

    private suspend fun poll(app: Context, entry: Entry) {
        val deadline = System.currentTimeMillis() + POLL_BUDGET_MS
        var attempt = 0
        while (currentCoroutineContext().isActive && System.currentTimeMillis() < deadline) {
            val status = query(entry)
            if (status != null) {
                when (status.state) {
                    "delivered" -> {
                        emit(app, entry, "DELIVERED", "receipt: delivered")
                        return
                    }
                    "displayed" -> {
                        emit(app, entry, "DISPLAYED", "receipt: displayed")
                        return
                    }
                    "expired" -> {
                        emit(app, entry, "BIZ_FAIL", "receipt: expired")
                        return
                    }
                    "dropped" -> {
                        emit(app, entry, "BIZ_FAIL", "receipt: dropped")
                        return
                    }
                }
                if (status.terminal) {
                    // 契约以后加了新终态：不猜成功，按失败记原词。
                    emit(app, entry, "BIZ_FAIL", "receipt: ${status.state}")
                    return
                }
            }
            delay(nextDelayMs(attempt))
            attempt++
        }
        // 预算用完仍是中间态：保留 queued 是诚实的（目标设备可能一直不上线）。
        Log.w(
            TAG,
            "receipt poll timed out messageId=${shortId(entry.messageId)}, keeping queued",
        )
    }

    private fun nextDelayMs(attempt: Int): Long {
        // 前 10 次 2s，之后逐步放到 15s；服务端正常时第一次就能拿到终态。
        return when {
            attempt < 10 -> 2_000L
            attempt < 25 -> 5_000L
            else -> 15_000L
        }
    }

    private fun emit(app: Context, entry: Entry, status: String, message: String) {
        try {
            DeliveryNotifier.notifyRaw(
                context = app,
                notificationId = entry.notificationId,
                type = "FNTHINK",
                status = status,
                message = message,
                httpCode = 200,
                channelUrl = entry.channelUrl,
                attempts = entry.attempts,
                elapsedMs = entry.elapsedMs,
                channelId = entry.channelId,
            )
            Log.w(TAG, "receipt terminal messageId=${shortId(entry.messageId)} status=$status")
        } catch (e: Exception) {
            Log.w(TAG, "failed to deliver receipt terminal messageId=${shortId(entry.messageId)}", e)
        }
    }

    private fun query(entry: Entry): Status? {
        val statusUrl = buildStatusUrl(entry.channelUrl, entry.messageId) ?: return null
        val secret = extractSecret(entry.channelUrl) ?: return null
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(statusUrl).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                setRequestProperty("Authorization", "Bearer $secret")
                setRequestProperty("Accept", "application/json")
            }
            val code = conn.responseCode
            if (code !in 200..299) {
                Log.w(TAG, "receipt query HTTP $code messageId=${shortId(entry.messageId)}")
                return null
            }
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(body)
            Status(
                state = json.optString("state"),
                terminal = json.optBoolean("terminal", false),
            )
        } catch (e: Exception) {
            // 查询失败不终结：网络抖动/服务端短暂 5xx 时下一轮继续。
            Log.w(TAG, "receipt query failed messageId=${shortId(entry.messageId)}: ${e.message}")
            null
        } finally {
            conn?.disconnect()
        }
    }

    /**
     * 把 `.../p/:endpointId/:secret` 改写成 `.../p/:endpointId/status?messageId=...`。
     * 只认 `/p/` 之后的 endpointId/secret 两段；URL 不是这个形状就不猜。
     */
    private fun buildStatusUrl(channelUrl: String, messageId: String): String? {
        return try {
            val uri = URI(channelUrl)
            val path = uri.path ?: return null
            val marker = "/p/"
            val at = path.indexOf(marker)
            if (at < 0) return null
            val rest = path.substring(at + marker.length)
            val parts = rest.split('/')
            if (parts.size < 2) return null
            val endpointId = parts[0]
            if (endpointId.isBlank()) return null
            val base = "${uri.scheme}://${uri.authority}${path.substring(0, at)}"
            "$base/p/$endpointId/status?messageId=${URLEncoder.encode(messageId, "UTF-8")}"
        } catch (_: Exception) {
            null
        }
    }

    private fun extractSecret(channelUrl: String): String? {
        return try {
            val path = URI(channelUrl).path ?: return null
            val at = path.indexOf("/p/")
            if (at < 0) return null
            val parts = path.substring(at + 3).split('/')
            if (parts.size < 2) return null
            URLDecoder.decode(parts[1], "UTF-8").takeIf { it.isNotBlank() }
        } catch (_: Exception) {
            null
        }
    }

    private fun shortId(id: String): String = if (id.length <= 12) id else id.take(12) + "…"

    // ── 持久化（只存查回执所需的四元组，不存通知正文/标题）────────────────────

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Synchronized
    private fun upsert(context: Context, entry: Entry) {
        val p = prefs(context)
        val arr = JSONArray(p.getString(KEY_PENDING, "[]") ?: "[]")
        var replaced = false
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            if (item.optString("messageId") == entry.messageId) {
                // 刷新字段但保留第一次入队时间，避免反复 resume 把 24h 上限一直往后推。
                val createdAt = item.optLong("createdAt", entry.createdAt)
                arr.put(i, entry.toJson(createdAt))
                replaced = true
                break
            }
        }
        if (!replaced) arr.put(entry.toJson(entry.createdAt))
        while (arr.length() > MAX_ITEMS) arr.remove(0)
        p.edit().putString(KEY_PENDING, arr.toString()).apply()
    }

    @Synchronized
    private fun remove(context: Context, messageId: String) {
        val p = prefs(context)
        val arr = JSONArray(p.getString(KEY_PENDING, "[]") ?: "[]")
        val next = JSONArray()
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            if (item.optString("messageId") != messageId) next.put(item)
        }
        p.edit().putString(KEY_PENDING, next.toString()).apply()
    }

    private fun read(context: Context): List<Entry> {
        val arr = try {
            JSONArray(prefs(context).getString(KEY_PENDING, "[]") ?: "[]")
        } catch (_: Exception) {
            return emptyList()
        }
        val out = mutableListOf<Entry>()
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            val entry = Entry.fromJson(item) ?: continue
            out.add(entry)
        }
        return out
    }

    private data class Status(val state: String, val terminal: Boolean)

    private data class Entry(
        val notificationId: String,
        val channelUrl: String,
        val channelId: String = "",
        val messageId: String,
        val attempts: Int,
        val elapsedMs: Int,
        val createdAt: Long,
    ) {
        fun toJson(createdAt: Long): JSONObject = JSONObject().apply {
            put("notificationId", notificationId)
            put("channelUrl", channelUrl)
            put("channelId", channelId)
            put("messageId", messageId)
            put("attempts", attempts)
            put("elapsedMs", elapsedMs)
            put("createdAt", createdAt)
        }

        companion object {
            fun fromJson(item: JSONObject): Entry? {
                val notificationId = item.optString("notificationId").trim()
                val channelUrl = item.optString("channelUrl").trim()
                val messageId = item.optString("messageId").trim()
                if (notificationId.isEmpty() || channelUrl.isEmpty() || messageId.isEmpty()) return null
                return Entry(
                    notificationId = notificationId,
                    channelUrl = channelUrl,
                    channelId = item.optString("channelId", ""),
                    messageId = messageId,
                    attempts = item.optInt("attempts", 0),
                    elapsedMs = item.optInt("elapsedMs", 0),
                    createdAt = item.optLong("createdAt", 0L),
                )
            }
        }
    }
}
