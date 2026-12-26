package com.fnthink.notice

import android.content.Context
import android.content.Intent

/**
 * 送达结果统一回传 Flutter。
 *
 * 链路：ACTION_DELIVERY_RESULT 广播 → MainActivity.deliveryReceiver → onDeliveryResult MethodChannel
 * 通知 / 短信 / 电话 / 邮件四条推送链路共用，保证首页推送记录逐条送达状态一致。
 */
object DeliveryNotifier {
    /**
     * B6：重试队列把条目**丢掉**（purge 超预算/超期、applyCap 挤出）时的条件回传状态词。
     *
     * 它不是 [WebhookResponseParser.DeliveryStatus] 里的任何一档 —— 那一族说的是"这一发
     * 试过了、结果如何"，而这一发说的是"本机队列不再补发这一条"。两者的区别是能不能
     * 无条件覆盖历史格：手动补推成功的记录其队列条目可能还在队列里（补推不清队列），
     * 无条件回传失败会把一条已经送达的格子改回失败。
     *
     * Dart 侧 `updateDelivery` 认这个词并落到 `failed`，但走 `applyDelivery(onlyIfUnsettled: true)`
     * ——**只在那一格仍未终态时才写**（见 `lib/services/notification_service.dart`）。
     */
    const val STATUS_DROPPED = "DROPPED"

    /**
     * 主备路由的**未参与**终态（同样不是一次投递尝试，不写送达日志）：
     * - [STATUS_BACKUP_DISABLED]：备用通道因本轮未启用备用路由而没有参与（如未开启主备自动切换，
     *   主通道存在时只推主通道）；
     * - [STATUS_NOT_ROUTED]：其他未参与路由的启用通道（例如降级走备用时的原主通道）。
     *
     * 手推/合成记录/延迟到点等路径的送达快照会先给全部启用通道写 `pending`，但原生路由
     * 只把通知交给子集——不回传这两个终态，没被选中的那一格就永远停在「发送中」。
     */
    const val STATUS_BACKUP_DISABLED = "BACKUP_DISABLED"
    const val STATUS_NOT_ROUTED = "NOT_ROUTED"

    fun notify(
        context: Context,
        notificationId: String,
        type: WebhookPayloadBuilder.WebhookType,
        result: WebhookResponseParser.ParseResult,
        channelUrl: String = "",
        viaBackup: Boolean = false,
        channelId: String = "",
    ) {
        notify(
            context, notificationId, type.name, result, channelUrl, viaBackup,
            channelId = channelId,
        )
    }

    /**
     * 支持任意通道标识（如 "EMAIL"），邮件链路与 webhook 共用同一回传链路。
     * channelUrl 用于 webhook_delivery_log 落库（Flutter 侧 updateDelivery 写入），无 URL 的链路传空。
     * channelId 是通道**行 id**（同类型多条通道靠它区分失败归属；无 id 的旧链路传空）。
     *
     * @param viaBackup 本轮该通道是**降级后**被选中的（主通道全不可用或已锁存备用模式），
     *   由 [ChannelRouting] 的决策给出，不在这里重新判断。Flutter 侧把它记到该通道的送达
     *   条目上，历史页据此显示「备用」标记 —— 用户需要知道这条消息走的是平时不看的通道。
     */
    fun notify(
        context: Context,
        notificationId: String,
        type: String,
        result: WebhookResponseParser.ParseResult,
        channelUrl: String = "",
        viaBackup: Boolean = false,
        channelId: String = "",
    ) {
        notifyRaw(
            context = context,
            notificationId = notificationId,
            type = type,
            status = result.status.name,
            message = result.message,
            httpCode = result.httpCode,
            channelUrl = channelUrl,
            viaBackup = viaBackup,
            attempts = result.attempts,
            elapsedMs = result.elapsedMs,
            channelId = channelId,
        )
    }

    /**
     * 直接回传一个原生状态词（不经 [WebhookResponseParser.DeliveryStatus]）。
     *
     * 幻念端点 202 之后的回执轮询用这一条：服务端终态是 `delivered/displayed`，
     * 与发送层的 `SUCCESS` 不是同一个主语（后者只说「本机交给通道成功」）。
     * Dart 侧 `updateDelivery` 认 `DELIVERED/DISPLAYED` 并落到对应那一格。
     */
    fun notifyRaw(
        context: Context,
        notificationId: String,
        type: String,
        status: String,
        message: String,
        httpCode: Int = 0,
        channelUrl: String = "",
        viaBackup: Boolean = false,
        attempts: Int = 0,
        elapsedMs: Int = 0,
        channelId: String = "",
    ) {
        try {
            // 双写：广播走实时链路（MainActivity 存活时），持久化队列兜底
            // （Activity 被销毁期间的结果，Flutter 下次 loadRecords / resume 时 drain 补更新）
            DeliveryResultStore.push(
                context,
                notificationId,
                type,
                status,
                message,
                httpCode,
                channelUrl,
                viaBackup,
                attempts,
                elapsedMs,
                channelId,
            )
            val intent = Intent(MainActivity.ACTION_DELIVERY_RESULT).apply {
                setPackage(context.packageName)
                putExtra("notification_id", notificationId)
                putExtra("webhook_type", type)
                putExtra("status", status)
                putExtra("message", message)
                putExtra("http_code", httpCode)
                putExtra("channel_url", channelUrl)
                putExtra("channel_id", channelId)
                putExtra("via_backup", viaBackup)
                // T220：这两枚与 http_code 同一条回传链（广播与持久化队列都得带上，
                // 两条路径读的是同一组键 —— 只补一边会让"实时"与"补拉"给出两套读数）。
                putExtra("attempts", attempts)
                putExtra("elapsed_ms", elapsedMs)
            }
            context.sendBroadcast(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
