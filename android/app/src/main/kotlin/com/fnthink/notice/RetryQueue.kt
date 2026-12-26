package com.fnthink.notice

import android.content.Context
import android.content.SharedPreferences
import android.net.ConnectivityManager
import android.net.Network
import android.os.PowerManager
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 重试条目（纯数据）。
 *
 * [url]/[payload]/[secret]/[contentType]/[webhookType] 为失败时刻的完整重放参数——
 * 重放时**重新签名**（WebhookSigner.sign），不落盘签名结果（签名含时间戳，过期无意义）。
 * [recordId] 为推送历史记录 id：重放成功后经 DeliveryNotifier 回传，把记录从
 * 「推送失败」如实翻转为「推送成功」。
 */
data class RetryItem(
    val id: String,
    val url: String,
    val payload: String,
    val webhookType: String,
    val secret: String,
    val contentType: String,
    val recordId: String,
    val attempts: Int,
    val nextAttemptAt: Long,
    val createdAt: Long,
    /** 应用通道（自建应用体系）：非空时重放走 AppChannelSender（token 按凭据重取），v1.5.73 */
    val appChannelId: String = "",
    val appType: String = "",
    /** v32：通道行 id（webhook 重放成功/丢弃回传时写进送达日志的归属列）。 */
    val channelId: String = "",
    /**
     * T251：这一条在队列里的**最大重放次数**（通道自己的重试预算，默认 3；
     * Server酱/PushPlus 这类「失败也计数」的平台为 1）。入队时由调用方按通道盖戳。
     */
    val queueReplays: Int = 3,
    /**
     * T188 片1：入队那一刻的**请求方法**。
     *
     * ⚠ 这一枚必须带着：重试不是"重新组一次请求"，而是"把失败那一发再发一遍"。
     * 队列里没带方法 ⇒ 用户在通用通道上设的 PUT 在第一次失败后就静默变回 POST，
     * 而对很多自建网关来说"PUT 建档 / POST 追加"是两种操作 —— 重放会做出另一件事。
     * （同一形状还欠一枚 `extraHeaders`：enqueue 收它但**不**落盘，今天没有受害者
     * —— 带鉴权头的应用通道走 `replayStored` 重取凭据 —— 但 T188 片2 一旦让用户自定义头，
     * 那就是同一个坑的第二落点，必须同片补上。）**→ T188 片1 第②刀已补 [headers]。**
     */
    val method: String = HttpMethods.DEFAULT,
    /**
     * T188 片1 第②刀：入队那一刻的**自定义请求头**（已过白名单）。
     *
     * 与 [method] 同一条纪律：不带 ⇒ 用户那条"网关要 `X-Api-Key`"的配置在第一次失败后
     * 静默失效，重放必被拒，而界面只会说"又失败了一次"。
     */
    val headers: Map<String, String> = emptyMap(),
)

/**
 * 重试队列纯逻辑（无 Android 依赖，JVM 可测）。
 *
 * 约束（roadmap N4）：上限 50 条（保留最新）/ 过期 24h / 每条最多重放 3 次 /
 * 重放冷却 15 分钟（失败后不立即重打，避免与 NetworkClient 协程内重试叠加成风暴）。
 */
object RetryQueueLogic {
    const val MAX_RECORDS = 50
    const val MAX_AGE_MS = 24 * 60 * 60 * 1000L
    const val MAX_ATTEMPTS = 3
    const val COOLDOWN_MS = 15 * 60 * 1000L

    /** 是否可重放：未超**本条自己的**重放预算（T251，默认 3）、未过期、过了冷却 */
    fun isReplayable(item: RetryItem, now: Long): Boolean {
        if (item.attempts >= item.queueReplays) return false
        if (now - item.createdAt > MAX_AGE_MS) return false
        return now >= item.nextAttemptAt
    }

    /** 一次清扫 / 限幅的结果：留下的 + **被丢掉的**（丢掉的那几条要说得出是谁）。 */
    data class DropResult(val kept: List<RetryItem>, val dropped: List<RetryItem>)

    /**
     * 清扫：留下未超本条预算且未超过 24h 的条目，其余算**被丢掉**。
     *
     * ⚠ 丢掉 ≠ 该记录有了终态：入队成功那一刻 NetworkClient 已把该记录的回传改判成
     * QUEUED（T241「已转入自动重试」），所以被丢掉的那几条历史格会停在 QUEUED，直到
     * Dart 侧 30 分钟超时清扫（启动 / 回前台）把它标成 `failed(no-receipt)`。
     *
     * B6：调用方（[enqueue] / [replayIfEligible]）拿到 `dropped` 后**逐条回传**
     * [DeliveryNotifier.STATUS_DROPPED]，那一格不必再等 30 分钟。回传是**条件**的
     * （Dart 侧 `onlyIfUnsettled`）：手动补推成功的记录其队列条目可能还在队列里
     * （补推不清队列），无条件覆盖会把已经送达的格子改回失败 —— 那比停在 QUEUED 更坏。
     */
    fun purgeWithDropped(items: List<RetryItem>, now: Long): DropResult {
        val kept = ArrayList<RetryItem>(items.size)
        val dropped = ArrayList<RetryItem>()
        for (item in items) {
            if (item.attempts < item.queueReplays && now - item.createdAt <= MAX_AGE_MS) {
                kept.add(item)
            } else {
                dropped.add(item)
            }
        }
        return DropResult(kept, dropped)
    }

    fun purge(items: List<RetryItem>, now: Long): List<RetryItem> =
        purgeWithDropped(items, now).kept

    /** 上限保护：超出 [MAX_RECORDS] 时保留最新（按 createdAt 降序取前 N），其余算被丢掉。 */
    fun applyCapWithDropped(items: List<RetryItem>): DropResult {
        if (items.size <= MAX_RECORDS) return DropResult(items, emptyList())
        val sorted = items.sortedByDescending { it.createdAt }
        return DropResult(sorted.take(MAX_RECORDS), sorted.drop(MAX_RECORDS))
    }

    fun applyCap(items: List<RetryItem>): List<RetryItem> = applyCapWithDropped(items).kept

    /** 重放失败后的下次可重放时间：固定冷却 15 分钟 */
    fun nextAttemptAfter(now: Long): Long = now + COOLDOWN_MS

    fun toJson(items: List<RetryItem>): String {
        val arr = JSONArray()
        for (item in items) {
            arr.put(
                JSONObject().apply {
                    put("id", item.id)
                    put("url", item.url)
                    put("payload", item.payload)
                    put("webhookType", item.webhookType)
                    put("secret", item.secret)
                    put("contentType", item.contentType)
                    put("recordId", item.recordId)
                    put("appChannelId", item.appChannelId)
                    put("appType", item.appType)
                    put("channelId", item.channelId)
                    put("method", item.method)
                    put("headers", JSONObject(item.headers))
                    put("queueReplays", item.queueReplays)
                    put("attempts", item.attempts)
                    put("nextAttemptAt", item.nextAttemptAt)
                    put("createdAt", item.createdAt)
                }
            )
        }
        return arr.toString()
    }

    fun parse(json: String): List<RetryItem> {
        return try {
            val arr = JSONArray(json)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                RetryItem(
                    id = o.optString("id", ""),
                    url = o.optString("url", ""),
                    payload = o.optString("payload", ""),
                    webhookType = o.optString("webhookType", "GENERIC"),
                    secret = o.optString("secret", ""),
                    contentType = o.optString("contentType", "application/json; charset=utf-8"),
                    recordId = o.optString("recordId", ""),
                    appChannelId = o.optString("appChannelId", ""),
                    appType = o.optString("appType", ""),
                    // 升级前落盘的队列没有这一枚 ⇒ 空串；回传日志落空，页面只在单通道时兼容旧行。
                    channelId = o.optString("channelId", ""),
                    // 升级前落盘的队列没有这一枚 ⇒ POST，而那正是它们当初实发的方法（不是猜的）
                    method = HttpMethods.normalize(o.optString("method", "")),
                    // 升级前落盘的队列没有自定义头 ⇒ 空；回来的一律再过一遍白名单
                    headers = HttpHeaders.normalize(
                        o.optJSONObject("headers")?.let { h ->
                            buildMap { h.keys().forEach { k -> put(k, h.optString(k, "")) } }
                        }
                    ),
                    attempts = o.optInt("attempts", 0),
                    // 升级前落盘的队列没有这一枚 ⇒ 3（当时的全局预算，不是猜的）
                    queueReplays = o.optInt("queueReplays", 3),
                    nextAttemptAt = o.optLong("nextAttemptAt", 0L),
                    createdAt = o.optLong("createdAt", 0L),
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }
}

/**
 * T240 重放门控的纯判据：深睡（deep Doze）且**未**豁免电池优化 ⇒ 本轮延后。
 *
 * 官方语义（developer.android.com / Optimize for Doze and App Standby）：
 * 豁免名单内的应用在 Doze 期间**可以使用网络并持有 partial wake lock** —— 所以豁免用户
 * 的重放照常跑；未豁免用户的深睡窗口里重放注定失败，而 `replayIfEligible` 是**取出时**
 * 就 attempts++（防网络回调风暴的既有设计），照跑会把宝贵的 3 次重放烧在不可用窗口里
 * （E3 真机实证：45 分钟长锁屏后队列即被烧空）。轻度 Doze 网络可用概率高，不过度门控
 * （D4 拍板：仅深 Doze）。JVM 可测。
 */
internal object RetryIdleGatePolicy {
    fun shouldDefer(deviceIdle: Boolean, batteryExempt: Boolean): Boolean =
        deviceIdle && !batteryExempt
}

/**
 * 失败推送自动重试队列（N4）。
 *
 * **背景**：`NetworkClient.sendWithRetry` 的重试发生在协程内，进程被杀即丢失；
 * 兜底是失败已写入推送历史（可手动「现在推送」），缺的是**自动重放**。
 *
 * **入队**：`NetworkClient` 在 webhook（tag == "notification"）重试耗尽且失败状态为
 * 可重试类（HTTP_FAIL / NETWORK_FAIL / RATE_LIMITED；BIZ_FAIL 属业务性拒绝不重试）
 * 且非 force（手动补推不再自动排队）时调用 [enqueue]。
 *
 * **存储**：SecurePrefs（加密文件）——payload 含通知内容，明文落盘违背项目加密原则。
 *
 * **重放触发**：① 服务启动（onCreate）；② 网络恢复（registerDefaultNetworkCallback）。
 * 重放前检查推送暂停开关（暂停 → 保持队列不动，与「用户主动暂停」语义一致）。
 *
 * **重放方式**：按条重发（`NetworkClient.sendWithRetry`，tag = "notification_retry"，
 * force = true——暂停门控已在 drain 时判定），成功 → 移出队列 + 回传记录送达状态
 * （failed → success 如实翻转）；失败 → attempts++ 并按冷却重排，超限/过期自动清扫。
 */
object RetryQueue {
    private const val TAG = "RetryQueue"
    private const val SECURE_KEY = "webhook_retry_queue"

    @Volatile
    private var appContext: Context? = null
    private var appChannelSender: AppChannelSender? = null
    private val watching = AtomicBoolean(false)
    private val lock = Any()

    /** 幂等初始化（NetworkClient 无 Context，入队依赖此处注入的应用上下文） */
    fun init(context: Context) {
        if (appContext == null) {
            appContext = context.applicationContext
        }
        if (appChannelSender == null) {
            appChannelSender = AppChannelSender(context.applicationContext)
        }
    }

    /**
     * 队列落盘的**唯一**入口，且**加密不可用就不给**（附录 B / B19）。
     *
     * `SecurePrefs.get` 在 `EncryptedSharedPreferences.create` 抛异常（KeyStore 异常）时
     * 会**降级成普通 SharedPreferences**（同一个文件名），而 `putString` 在那条路上照样
     * "成功" —— 于是通知正文会落成明文。项目对授权码（`EmailManager.writeEncryptedPasswords`
     * 先问 `isEncrypted`）与邮件重试队列（R21 `EmailRetryQueue.securePrefsOrNull`）早已是
     * fail-closed，webhook / 自建应用这条队列同一纪律：加密不可用 ⇒ 不入队、不重写、不重放
     * （调用方回传原失败原因，界面照常有话可说）。
     */
    private fun securePrefsOrNull(context: Context): SharedPreferences? {
        if (!SecurePrefs.isEncrypted(context)) {
            Log.e(TAG, "retry queue refused: secure storage unavailable")
            return null
        }
        return SecurePrefs.get(context)
    }

    /**
     * 入队（NetworkClient 重试耗尽时调用）：去重按 url+recordId，上限 50 保留最新。
     *
     * T241：返回 **true = 已写盘**——调用方（NetworkClient）据此把回传结果改判 QUEUED
     * （「失败已入自动重试队列」而非终态失败）；false（未初始化 / 空 url / 空 payload）时
     * 调用方回传原失败结果，保持诚实。
     */
    fun enqueue(
        url: String,
        payload: String,
        webhookType: WebhookPayloadBuilder.WebhookType,
        secret: String?,
        contentType: String,
        recordId: String,
        extraHeaders: Map<String, String> = emptyMap(),
        appChannelId: String? = null,
        appTypeLabel: String? = null,
        channelId: String? = null,
        method: String = HttpMethods.DEFAULT,
    ): Boolean {
        val context = appContext ?: run {
            Log.w(TAG, "enqueue skipped: queue not initialized")
            return false
        }
        if (url.isEmpty() || payload.isEmpty()) return false
        val now = System.currentTimeMillis()
        val item = RetryItem(
            id = "retry_${now}_${(url.hashCode().toLong() and 0xFFFFL)}",
            url = url,
            payload = payload,
            webhookType = webhookType.name,
            secret = secret ?: "",
            contentType = contentType,
            recordId = recordId,
            attempts = 0,
            // T251：入队即按通道盖重放预算戳（Server酱/PushPlus=1，其余 3）——
            // 重放判据读条目自己的这份，不再读全局常量
            queueReplays = ChannelRegistry.spec(webhookType).retryBudget.queueReplays,
            nextAttemptAt = RetryQueueLogic.nextAttemptAfter(now),
            createdAt = now,
            appChannelId = appChannelId ?: "",
            appType = appTypeLabel ?: webhookType.name,
            channelId = channelId?.takeIf { it.isNotEmpty() } ?: appChannelId ?: "",
            method = method,
            // 入队那一刻就把自定义头抄进来（过了白名单）：重放读的是这一份，不是再看当时的配置。
            //
            // B23④：应用通道的 `Authorization` 是当时的 access_token —— 重放会重算 sendTarget
            // 换新 token，这份用不上，却会随队列落进加密存储。凭据落盘该收紧 ⇒ 入队前剔掉。
            // 通用通道不剔：那是用户自己配的网关凭据，重放必须带着它。
            headers = if (appChannelId.isNullOrEmpty()) {
                HttpHeaders.normalize(extraHeaders)
            } else {
                HttpHeaders.withoutAuthorization(extraHeaders)
            },
        )
        val dropped = synchronized(lock) {
            // B19：加密存储不可用 ⇒ 不入队（载荷含通知正文，落明文违背项目加密原则）。
            val prefs = securePrefsOrNull(context) ?: return false
            val items = RetryQueueLogic.parse(
                prefs.getString(SECURE_KEY, "[]") ?: "[]"
            ).filterNot { it.url == url && it.recordId == recordId } + item
            val capped = RetryQueueLogic.applyCapWithDropped(items)
            // 本文件所有队列写盘一律 commit()：apply() 在进程被强杀时可能整笔丢失，
            // 丢「入队」= 失败推送永不重放，丢「出队」= 同一条被重复推送，都是用户可见错误。
            // 队列体量小（有 applyCap 上限）且写频低，同步落盘的代价可接受。
            prefs.edit().putString(SECURE_KEY, RetryQueueLogic.toJson(capped.kept)).commit()
            capped.dropped
        }
        if (dropped.isNotEmpty()) {
            // R6：被上限挤掉的那几条不再重放 —— 这里至少要说得出丢的是谁（原先这一刀连日志都没有）。
            Log.w(
                TAG,
                "retry queue over cap: dropped ${dropped.size} oldest " +
                    "(record=${dropped.joinToString { it.recordId }})",
            )
            // B6：丢掉要给历史格一个终态说法，否则那一格停在 QUEUED，
            // 要等 Dart 侧 30 分钟超时清扫才变 failed(no-receipt)。
            notifyDropped(context, dropped, I18n.msg("err.retryQueueDroppedCap"))
        }
        Log.i(TAG, "重试入队: ${NetworkClient.sanitizeUrlHost(url)} record=$recordId")
        // T239：入队成功即排重放闹钟（AllowWhileIdle，Doze 官方点名机制；Flyme 不投递
        // 屏事件广播，闹钟是唯一 ROM 无关的到点触发源）
        RetryReplayAlarm.schedule(context)
        return true
    }

    /** T239：最早到期时间（供重放闹钟排程）。无待重放条目返回 0。 */
    fun earliestDueAt(now: Long): Long {
        val context = appContext ?: return 0L
        return synchronized(lock) {
            RetryQueueLogic.parse(
                securePrefsOrNull(context)?.getString(SECURE_KEY, "[]") ?: "[]"
            )
                .filter {
                    it.attempts < it.queueReplays &&
                        now - it.createdAt <= RetryQueueLogic.MAX_AGE_MS
                }
                .minOfOrNull { it.nextAttemptAt } ?: 0L
        }
    }

    /**
     * 启动重放监视：服务 onCreate 调用。幂等（进程内仅注册一次网络回调）。
     * 触发时机：① 服务启动立即试一轮；② 网络恢复（onAvailable）再试一轮。
     */
    fun startWatching(context: Context) {
        init(context)
        replayIfEligible()
        // T243：邮件队列与 webhook 队列共用同一套触发面（启动/网络恢复；T239 补解锁亮屏）
        EmailRetryQueue.init(context)
        EmailRetryQueue.replayIfEligible()
        if (!watching.compareAndSet(false, true)) return
        val cm = appContext?.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        if (cm == null) {
            Log.w(TAG, "ConnectivityManager 不可用，仅启动时重放")
            return
        }
        try {
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    Log.i(TAG, "网络恢复，重放失败队列")
                    replayIfEligible()
                    EmailRetryQueue.replayIfEligible()
                }
            }
            cm.registerDefaultNetworkCallback(callback)
            // 留住引用才关得掉。原先是 `registerDefaultNetworkCallback(object : …)` 直接把
            // 匿名对象交给系统、进程内再无句柄 ⇒ 服务销毁也撤不掉它，系统因此一直持有
            // 这个回调（连带外围类）。T24 补上 stopWatching 收口。
            networkCallback = callback
            Log.i(TAG, "重试队列网络监视已注册")
        } catch (e: Exception) {
            Log.e(TAG, "注册网络回调失败（仅保留启动重放）", e)
        }
    }

    /** 服务 onDestroy 调用：撤掉重放监视（幂等，未注册时是空操作） */
    fun stopWatching() {
        val callback = networkCallback ?: return
        networkCallback = null
        runCatching {
            (
                appContext?.getSystemService(Context.CONNECTIVITY_SERVICE)
                    as? ConnectivityManager
                )?.unregisterNetworkCallback(callback)
        }.onFailure { Log.w(TAG, "注销网络回调失败: ${it.message}") }
    }

    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    /**
     * 重放所有可重放条目：推送暂停时保持队列不动（与「用户主动暂停」语义一致）。
     *
     * T240：深睡（deep Doze）且未豁免电池优化时本轮**延后**——不取出、不 attempts++、
     * 不写盘（E3 实证：那个窗口里重放注定失败，取出即烧次数；豁免用户的窗口网络可用，
     * 照常跑，官方语义由 E5 真机背书）。半途加豁免不解冻（E4），所以这里每次触发都现读
     * 电源态，不缓存。
     */
    fun replayIfEligible() {
        val context = appContext ?: return
        if (ChannelMirrorInvalidator.isPending(context)) return
        if (!PushToggleManager.isPushActive()) {
            Log.d(TAG, "推送暂停中，重试队列保持不动")
            return
        }
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        if (pm != null && RetryIdleGatePolicy.shouldDefer(
                deviceIdle = pm.isDeviceIdleMode,
                batteryExempt = pm.isIgnoringBatteryOptimizations(context.packageName),
            )
        ) {
            Log.i(TAG, "深睡中且未豁免电池优化，重放延后（不烧次数）")
            // T239：门控延后必须有下一颗闹钟兜底，否则延后这一次之后没有任何触发源
            // 会再叫醒队列（屏事件在部分 ROM 上不投递；网络回调依赖连通性变化）
            RetryReplayAlarm.scheduleAfter(context, RetryReplayAlarm.DEFER_RETRY_MS)
            return
        }
        val now = System.currentTimeMillis()
        var purgedDropped: List<RetryItem> = emptyList()
        val (replayable, rest) = synchronized(lock) {
            // B19：加密存储不可用 ⇒ 本轮不重放（读不到队列，也绝不写明文）。
            val prefs = securePrefsOrNull(context) ?: return
            val items = RetryQueueLogic.parse(
                prefs.getString(SECURE_KEY, "[]") ?: "[]"
            )
            val purged = RetryQueueLogic.purgeWithDropped(items, now)
            purgedDropped = purged.dropped
            val cleaned = purged.kept
            if (cleaned.size != items.size) {
                prefs.edit().putString(SECURE_KEY, RetryQueueLogic.toJson(cleaned)).commit()
            }
            val due = cleaned.filter { RetryQueueLogic.isReplayable(it, now) }
            if (due.isNotEmpty()) {
                // 立即记为「本轮已取出」（attempts++ + 冷却重排），防止网络回调风暴下重复重放
                val bumped = cleaned.map { item ->
                    if (RetryQueueLogic.isReplayable(item, now)) {
                        item.copy(attempts = item.attempts + 1, nextAttemptAt = RetryQueueLogic.nextAttemptAfter(now))
                    } else {
                        item
                    }
                }
                prefs.edit().putString(SECURE_KEY, RetryQueueLogic.toJson(bumped)).commit()
            }
            due to cleaned
        }
        if (purgedDropped.isNotEmpty()) {
            // R6：超预算 / 超 24h 被丢掉的那几条不再重放 —— 这里至少要说得出丢的是谁。
            Log.w(
                TAG,
                "retry queue purge: dropped ${purgedDropped.size} " +
                    "(record=${purgedDropped.joinToString { it.recordId }})",
            )
            // B6：同 enqueue 那一刀 —— 丢掉要给终态说法，且是条件回传。
            notifyDropped(context, purgedDropped, I18n.msg("err.retryQueueDroppedStale"))
        }
        if (replayable.isEmpty()) return
        // T239：本轮取出即重排了冷却（attempts++ + nextAttemptAt），排下一颗闹钟兜底
        RetryReplayAlarm.schedule(context)
        Log.i(TAG, "重放失败队列：${replayable.size} 条")
        for (item in replayable) {
            sendOne(context, item)
        }
    }

    /**
     * B6：把被队列**丢掉**（purge 超预算/超期、applyCap 挤出）的条目逐条回传终态。
     *
     * 状态词用 [DeliveryNotifier.STATUS_DROPPED] 而不是 `BIZ_FAIL`：这一发是**条件回传** ——
     * Dart 侧 `applyDelivery(onlyIfUnsettled: true)` 只在那一格仍未终态（`pending` / `queued`，
     * 且不是 202 已受理）时才写。手动补推成功的记录其队列条目可能还在队列里（补推不清队列），
     * 无条件回传失败会把已经送达的格子改回失败。
     *
     * `recordId` 为空的条目没有落点，跳过（与 `sendOne` 重放成功那条分支同一句判据）。
     * 在锁外调用：通知走广播 + 持久化队列，不该占着队列锁。
     */
    private fun notifyDropped(context: Context, dropped: List<RetryItem>, reason: String) {
        for (item in dropped) {
            if (item.recordId.isEmpty()) continue
            DeliveryNotifier.notifyRaw(
                context = context,
                notificationId = item.recordId,
                type = item.webhookType,
                status = DeliveryNotifier.STATUS_DROPPED,
                message = reason,
                channelUrl = item.url,
                channelId = item.channelId.ifEmpty { item.appChannelId },
            )
        }
    }

    /** 单条重放：成功 → 移出队列 + 回传记录状态；失败 → 保留（attempts 已在取出时递增） */
    /** 成功后从队列移除（webhook 与应用通道重放共用） */
    fun removeSuccess(context: Context, itemId: String) {
        // B19：加密存储不可用 ⇒ 队列里本来也读不到条目，无事可做。
        val prefs = securePrefsOrNull(context) ?: return
        synchronized(lock) {
            val items = RetryQueueLogic.parse(
                prefs.getString(SECURE_KEY, "[]") ?: "[]"
            ).filterNot { it.id == itemId }
            prefs.edit().putString(SECURE_KEY, RetryQueueLogic.toJson(items)).commit()
        }
    }

    private fun sendOne(context: Context, item: RetryItem) {
        if (ChannelMirrorInvalidator.isPending(context)) return
        // 应用通道（自建应用）：重放必须重取 token（旧 token 已失效），
        // 载荷与凭据保留，由 AppChannelSender 走两阶段重发
        if (item.appChannelId.isNotEmpty()) {
            appChannelSender?.replayStored(item)
            return
        }
        val type = try {
            WebhookPayloadBuilder.WebhookType.valueOf(item.webhookType)
        } catch (_: Exception) {
            WebhookPayloadBuilder.WebhookType.GENERIC
        }
        NetworkClient.sendWithRetry(
            url = item.url,
            payload = item.payload,
            tag = "notification_retry",
            webhookType = type,
            secret = item.secret.ifEmpty { null },
            contentType = item.contentType,
            // T188 片1：重放必须带原方法，否则"PUT 失败重试变 POST"（见 RetryItem.method 的说明）
            method = item.method,
            // 第②刀：自定义头同理 —— 重放是"把失败那一发再发一遍"，不带就是另一个请求。
            extraHeaders = item.headers,
            force = true,
            recordId = item.recordId,
            channelId = item.channelId.ifEmpty { item.appChannelId },
            onResult = { result ->
                // 幻念端点重放拿到 202 也是「服务端收下了」：要移出队列、挂 /status
                // 轮询并回传 queued，不能当「重放仍失败」留着重放。
                val fnthinkQueued = FnthinkReceiptPoller.shouldSchedule(item.url, result)
                if (result.status == WebhookResponseParser.DeliveryStatus.SUCCESS || fnthinkQueued) {
                    if (result.status == WebhookResponseParser.DeliveryStatus.SUCCESS) {
                        // 重放成功也是"这条通道现在确实通"的发送侧证据：清掉连续失败计数，
                        // 否则计数还停在 ≥3，下一轮主备路由继续把它跳过（重放白做）。
                        ChannelAvailability.resetWebhookFailuresForUrl(context, item.url)
                    }
                    synchronized(lock) {
                        // B19：加密存储不可用 ⇒ 不写盘（写下去就是明文）。
                        val prefs = securePrefsOrNull(context) ?: return@synchronized
                        val items = RetryQueueLogic.parse(
                            prefs.getString(SECURE_KEY, "[]") ?: "[]"
                        ).filterNot { it.id == item.id }
                        prefs.edit().putString(SECURE_KEY, RetryQueueLogic.toJson(items)).commit()
                    }
                    FnthinkReceiptPoller.scheduleIfQueued(
                        context,
                        item.recordId,
                        item.url,
                        result,
                        channelId = item.channelId.ifEmpty { item.appChannelId },
                    )
                    // 重放成功：记录从「推送失败」如实翻转为「推送成功」
                    // T220：`copy` 而不是新造一个 —— 上面那一发已经带着 attempts/elapsedMs，
                    // 新造会把这次重放的取证丢掉（Dart 侧于是留着上一轮的旧读数）。
                    DeliveryNotifier.notify(
                        context,
                        item.recordId,
                        item.webhookType,
                        result.copy(retryable = false),
                        item.url,
                        channelId = item.channelId.ifEmpty { item.appChannelId },
                    )
                    Log.i(TAG, "重放成功: ${NetworkClient.sanitizeUrlHost(item.url)} record=${item.recordId}")
                } else {
                    Log.w(
                        TAG,
                        "重放仍失败（attempts=${item.attempts}）: " +
                            "${NetworkClient.sanitizeUrlHost(item.url)} → ${result.status} ${result.message}"
                    )
                }
            }
        )
    }
}
