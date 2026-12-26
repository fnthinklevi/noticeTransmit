package com.fnthink.notice

import android.content.Context
import android.os.Build
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit

/**
 * 自建应用通道发送器（应用通道体系）。
 *
 * 与 WebhookSender（webhook 体系）并列，负责把通知经「凭据换 token → 消息端点」
 * 的两阶段模型推送到各自建应用。管理完善度与 webhook 通道对齐：
 * - 送达结果经 DeliveryNotifier 回传（历史记录逐条徽标）
 * - 失败进入自动重试队列（RetryQueue 按 appChannelId 重放，重取新 token）
 * - 推送暂停开关生效（NetworkClient 层门控）
 * - 送达日志写入 webhook_delivery_log（Flutter updateDelivery 统一落库）
 */
class AppChannelSender(private val context: Context) {

    companion object {
        private const val TAG = "AppChannelSender"
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    /** token 获取专用客户端（与推送重试客户端隔离） */
    private val tokenClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .build()
    }

    fun destroy() {
        Log.d(TAG, "AppChannelSender destroyed")
    }

    /** 与 WebhookSender 对齐：@Volatile copy-on-write 配置注入 */
    @Volatile
    private var channelConfigs: List<AppChannelConfig> = emptyList()

    fun updateConfigs(configs: List<AppChannelConfig>) {
        channelConfigs = configs.filter { it.enabled }
        Log.d(TAG, "App channels updated: ${channelConfigs.size} channels")
    }

    /**
     * 推送一条通知到自建应用通道。
     *
     * @param configs 主备路由（T12）筛出的本轮目标；为 null 时退回全部启用通道
     * @param viaBackup 本轮为降级走备用（见 [ChannelRouting.Decision.engagedBackup]），
     *   随送达结果回传，历史页据此标出"这条是备用通道发的"
     */
    fun sendOnly(
        info: NotificationInfo,
        force: Boolean = false,
        configs: List<AppChannelConfig>? = null,
        viaBackup: Boolean = false,
        onTargetComplete: ((AppChannelConfig, WebhookResponseParser.ParseResult) -> Unit)? = null,
    ) {
        for (cfg in configs ?: channelConfigs) {
            sendSafely(cfg, info, force = force, viaBackup = viaBackup, onTargetComplete = onTargetComplete)
        }
    }

    /**
     * 单通道发送隔离：任一通道的意外异常不得影响其他通道，更不得冒泡导致
     * Service/进程崩溃（多通道场景下「一个通道有问题 = 全部通道失效」不可接受）。
     */
    private fun sendSafely(
        cfg: AppChannelConfig,
        info: NotificationInfo,
        force: Boolean,
        viaBackup: Boolean = false,
        onTargetComplete: ((AppChannelConfig, WebhookResponseParser.ParseResult) -> Unit)? = null,
    ) {
        try {
            sendToSingle(cfg, info, force = force, viaBackup = viaBackup) { result ->
                // 可用性记账（T12）；此前这里恒传 null = 结果就地丢弃
                ChannelAvailability.noteResult(
                    context, "app", cfg.id,
                    status = result.status,
                )
                onTargetComplete?.invoke(cfg, result)
            }
        } catch (e: Exception) {
            Log.e(TAG, "应用通道发送异常 type=${cfg.type} id=${cfg.id}", e)
            // 意外异常也必须回传一个终态：否则历史格停在「发送中」，聚合轮次也永远收不齐。
            val failed = WebhookResponseParser.ParseResult(
                WebhookResponseParser.DeliveryStatus.NETWORK_FAIL,
                0,
                "app channel exception: ${e.message}",
                false,
            )
            ChannelAvailability.noteResult(
                context, "app", cfg.id,
                status = failed.status,
            )
            notifyDeliveryResult(info.id, cfg.type, failed, cfg.baseUrl, viaBackup, cfg.id)
            onTargetComplete?.invoke(cfg, failed)
        }
    }

    private fun sendToSingle(
        cfg: AppChannelConfig,
        info: NotificationInfo,
        force: Boolean,
        viaBackup: Boolean = false,
        onResultDone: ((WebhookResponseParser.ParseResult) -> Unit)?,
    ) {
        val spec = AppChannelRegistry.spec(cfg.type)
        if (spec == null) {
            Log.e(TAG, "Unknown app channel type: ${cfg.type}")
            val fail = WebhookResponseParser.ParseResult(
                WebhookResponseParser.DeliveryStatus.BIZ_FAIL, 0, I18n.msg("err.unknownAppChannel"), false
            )
            // 与其他失败分支一致：回传终态，避免记录停留在「发送中」且无痕迹
            notifyDeliveryResult(info.id, cfg.type, fail, cfg.baseUrl, viaBackup, cfg.id)
            onResultDone?.invoke(fail)
            return
        }
        val base = try {
            AppChannelTokenHelper.normalizeBase(cfg.baseUrl, spec.officialBase)
        } catch (e: IllegalArgumentException) {
            val fail = WebhookResponseParser.ParseResult(
                WebhookResponseParser.DeliveryStatus.BIZ_FAIL, 0, e.message ?: I18n.msg("err.invalidAddress"), false
            )
            notifyDeliveryResult(info.id, cfg.type, fail, cfg.baseUrl, viaBackup, cfg.id)
            onResultDone?.invoke(fail)
            return
        }

        val content = spec.truncate(
            WebhookPayloadBuilder.buildTextBody(
                title = info.title,
                content = info.content,
                appName = info.appName,
                time = info.time,
                deviceName = PrefsHelper.deviceName.ifEmpty { android.os.Build.MODEL },
                notifyType = info.type,
            )
        )
        val markdown = cfg.messageFormat == "markdown" && spec.type == AppChannelTypes.WECOM_APP
        val payload = try {
            spec.buildPayload(cfg, content, markdown, info.id)
        } catch (e: IllegalArgumentException) {
            val fail = WebhookResponseParser.ParseResult(
                WebhookResponseParser.DeliveryStatus.BIZ_FAIL, 0, e.message ?: I18n.msg("err.payloadBuild"), false
            )
            notifyDeliveryResult(info.id, cfg.type, fail, cfg.baseUrl, viaBackup, cfg.id)
            onResultDone?.invoke(fail)
            return
        }
        val credential = credentialOf(cfg)

        fun deliver(attempt: Int) {
            val token = try {
                runBlocking {
                    AppChannelTokenManager.getToken(
                        cfg.type, credential,
                        SpecTokenFetcher(spec, cfg, base, tokenClient),
                    )
                }
            } catch (e: Exception) {
                // T242：token 阶段的失败要**分诊**，不再一刀切 BIZ_FAIL——
                // 网络类异常（Doze 下 gettoken 连不上）本质是 NETWORK_FAIL，应入自动重试
                // 队列（重放走 replayStored，会重取新 token）；此前任何异常都归业务失败
                // ⇒ 自建应用通道在长锁屏场景零自动恢复（PRD R5，E3 审计坐实）。
                //
                // B23①：业务码里也有一小撮**本可重试**的（企微 errcode=-1 系统繁忙、飞书 55001
                // 内部错误）—— 原来它们和「授权码填错」一样收敛成不可重试的终态，于是厂商一次
                // 偶发抖动就吞掉一条通知且永不自动恢复。判据由各平台解析器给出
                // （TokenFetchException.retryable），不在这里按 type 字符串再猜一遍。
                if (AppChannelFailurePolicy.shouldRetryTokenStage(e)) {
                    val rawMsg = e.message ?: I18n.msg("err.tokenFetch")
                    val enqueued = RetryQueue.enqueue(
                        url = cfg.baseUrl,
                        payload = payload,
                        webhookType = WebhookPayloadBuilder.WebhookType.GENERIC,
                        secret = null,
                        contentType = ChannelDispatch.JSON_CONTENT_TYPE,
                        recordId = info.id,
                        appChannelId = cfg.id,
                        appTypeLabel = cfg.type,
                    )
                    val result = if (enqueued) {
                        WebhookResponseParser.ParseResult(
                            WebhookResponseParser.DeliveryStatus.QUEUED, 0,
                            I18n.msgf("err.tokenQueued", rawMsg), false
                        )
                    } else {
                        // 入队失败（队列没初始化 / 参数空）才走这里：措辞要分清是「网络」
                        // 还是「服务端繁忙」—— 两者排查方向不同。
                        val key = if (e is AppChannelTokenManager.TokenFetchException) {
                            "err.tokenBusy"
                        } else {
                            "err.tokenNetwork"
                        }
                        WebhookResponseParser.ParseResult(
                            WebhookResponseParser.DeliveryStatus.NETWORK_FAIL, 0,
                            I18n.msgf(key, rawMsg), true
                        )
                    }
                    notifyDeliveryResult(info.id, cfg.type, result, cfg.baseUrl, viaBackup, cfg.id)
                    onResultDone?.invoke(result)
                    return
                }
                // 兜底捕获其余异常（TokenFetchException / JSONException / 网络异常等）：
                // 任一异常都统一回传终态失败，避免冒泡导致进程崩溃或通道静默失效
                val msg = (e as? AppChannelTokenManager.TokenFetchException)?.message
                    ?: e.message ?: I18n.msg("err.tokenFetch")
                val fail = WebhookResponseParser.ParseResult(
                    WebhookResponseParser.DeliveryStatus.BIZ_FAIL, 0, msg, false
                )
                notifyDeliveryResult(info.id, cfg.type, fail, cfg.baseUrl, viaBackup, cfg.id)
                onResultDone?.invoke(fail)
                return
            }
            val (url, headers) = spec.sendTarget(cfg, base, token)
            NetworkClient.sendWithRetry(
                url = url,
                payload = payload,
                tag = "notification",
                webhookType = WebhookPayloadBuilder.WebhookType.GENERIC,
                secret = null,
                recordId = info.id,
                force = force,
                extraHeaders = headers,
                appChannelId = cfg.id,
                channelId = cfg.id,
                appTypeLabel = cfg.type,
                onResult = { result ->
                    Log.d(TAG, "Delivery(app:${cfg.type}) ${NetworkClient.sanitizeUrlHost(cfg.baseUrl)} → status=${result.status} msg=${result.message}")
                    if (attempt == 0 &&
                        result.status == WebhookResponseParser.DeliveryStatus.BIZ_FAIL &&
                        AppChannelTokenManager.isTokenErrorMessage(result.message)
                    ) {
                        Log.w(TAG, "App channel token expired, refresh and retry once")
                        AppChannelTokenManager.invalidate(AppChannelTokenManager.cacheKey(cfg.type, credential))
                        deliver(1)
                        return@sendWithRetry
                    }
                    notifyDeliveryResult(info.id, cfg.type, result, cfg.baseUrl, viaBackup, cfg.id)
                    onResultDone?.invoke(result)
                }
            )
        }
        deliver(0)
    }

    /**
     * 失败重试队列重放入口（RetryQueue 对 app 通道的重放走此方法）：
     * 用重放时新鲜的 token 重新发送队列中保存的载荷。
     *
     * ⚠ 整个重放挪到工作线程：调用方是闹钟到点的 BroadcastReceiver（主线程），
     * token 的 runBlocking + OkHttp 在主线程就是 NetworkOnMainThreadException——
     * 且异常被 catch 吞成一行 Log.w，整轮重放就静默消失（2026-11-07 真机实证）。
     */
    fun replayStored(item: RetryItem) {
        if (ChannelMirrorInvalidator.isPending(context)) return
        Log.i(TAG, "重放应用通道: id=${item.id} channel=${item.appChannelId} record=${item.recordId}")
        Thread { replayStoredInternal(item) }.start()
    }

    private fun replayStoredInternal(item: RetryItem) {
        val cfg = ConfigManager(context).findAppChannelById(item.appChannelId)
        if (cfg == null) {
            Log.w(TAG, "重放跳过：应用通道已删除 id=${item.appChannelId}")
            RetryQueue.removeSuccess(context, item.id)
            return
        }
        val spec = AppChannelRegistry.spec(cfg.type)
        if (spec == null) {
            RetryQueue.removeSuccess(context, item.id)
            return
        }
        val base = try {
            AppChannelTokenHelper.normalizeBase(cfg.baseUrl, spec.officialBase)
        } catch (_: IllegalArgumentException) {
            RetryQueue.removeSuccess(context, item.id)
            return
        }
        val credential = credentialOf(cfg)
        val token = try {
            runBlocking {
                AppChannelTokenManager.getToken(
                    cfg.type, credential,
                    SpecTokenFetcher(spec, cfg, base, tokenClient),
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "重放获取 token 失败: ${e.message}")
            return
        }
        val (url, headers) = spec.sendTarget(cfg, base, token)
        NetworkClient.sendWithRetry(
            url = url,
            payload = item.payload,
            tag = "notification_retry",
            webhookType = WebhookPayloadBuilder.WebhookType.GENERIC,
            secret = null,
            contentType = item.contentType,
            force = true,
            channelId = cfg.id,
            extraHeaders = headers,
            onResult = { result ->
                if (result.status == WebhookResponseParser.DeliveryStatus.SUCCESS) {
                    // 重放成功清掉发送侧连续失败计数（同 webhook 重放）：
                    // 否则计数停在阈值以上，下一轮路由仍跳过这条通道。
                    ChannelAvailability.clearFailures(context, "app", cfg.id)
                    RetryQueue.removeSuccess(context, item.id)
                    DeliveryNotifier.notify(
                        context, item.recordId, item.appType,
                        WebhookResponseParser.ParseResult(
                            WebhookResponseParser.DeliveryStatus.SUCCESS,
                            result.httpCode, result.message, false
                        ),
                        item.url,
                        channelId = cfg.id,
                    )
                    Log.i(TAG, "应用通道重放成功 record=${item.recordId}")
                }
            }
        )
    }

    /** 凭据摘要源：wecom=corpid+corpsecret；feishu=app_id+app_secret */
    private fun credentialOf(cfg: AppChannelConfig): String =
        cfg.config.optString("corpid", cfg.config.optString("app_id", "")) +
            "+" + cfg.secret

    private fun notifyDeliveryResult(
        notificationId: String,
        type: String,
        result: WebhookResponseParser.ParseResult,
        channelUrl: String,
        viaBackup: Boolean = false,
        channelId: String = "",
    ) {
        DeliveryNotifier.notify(
            context, notificationId, type, result, channelUrl, viaBackup,
            channelId = channelId,
        )
    }
}

/** Spec 的 token 获取实现适配（OkHttp 实例由持有方注入） */
private class SpecTokenFetcher(
    private val spec: AppChannelSpec,
    private val cfg: AppChannelConfig,
    private val base: String,
    private val client: OkHttpClient,
) : AppChannelTokenManager.TokenFetcher {
    override suspend fun fetch(): Pair<String, Int> = spec.fetchToken(cfg, base, client)
}

/**
 * T242 token 失败分诊的**纯判据**（JVM 可测）：
 * 网络类异常 ⇒ 改判 NETWORK_FAIL 并入自动重试队列（重放会重取 token）；
 * [AppChannelTokenManager.TokenFetchException]（端点回了业务错误码）⇒ 凭据/配置问题，
 * 重试无意义，保持 BIZ_FAIL；其余（JSON 解析等编程类）同样 BIZ_FAIL。
 *
 * B23① 补一个口子：业务码里有一小撮**本可重试**的（企微 `errcode=-1` 系统繁忙、飞书
 * `55001` 内部错误）。判据不在这里按 type 字符串猜 —— 各平台解析器把它写进
 * [AppChannelTokenManager.TokenFetchException.retryable]，这里只认那个布尔。
 */
internal object AppChannelFailurePolicy {
    fun isNetworkFailure(e: Exception): Boolean = when (e) {
        is AppChannelTokenManager.TokenFetchException -> false
        is java.net.UnknownHostException -> true
        is java.net.ConnectException -> true
        is java.net.SocketTimeoutException -> true
        is java.net.SocketException -> true
        is javax.net.ssl.SSLException -> true
        is java.io.IOException -> true
        else -> false
    }

    /** token 阶段这一发该不该进自动重试（网络类 **或** 业务码标了可重试）。 */
    fun shouldRetryTokenStage(e: Exception): Boolean =
        isNetworkFailure(e) ||
            (e is AppChannelTokenManager.TokenFetchException && e.retryable)
}
