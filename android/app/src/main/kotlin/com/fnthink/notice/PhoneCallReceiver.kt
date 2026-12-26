package com.fnthink.notice

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.telephony.TelephonyManager
import android.util.Log
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class PhoneCallReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "PhoneCallReceiver"
        @Volatile private var lastState = TelephonyManager.CALL_STATE_IDLE
        @Volatile private var lastIncomingNumber: String = ""
        @Volatile private var callStartTime: Long = 0
    }

    override fun onReceive(context: Context?, intent: Intent?) {
        context ?: return
        intent ?: return

        if (intent.action != TelephonyManager.ACTION_PHONE_STATE_CHANGED) return

        // 冷启动入口：先恢复推送暂停状态，否则已暂停仍会推来电通知
        PushToggleManager.ensureInit(context)

        // T205：监听总开关管不到这条广播链（它不依赖服务活着、也不依赖通知使用权）。
        // 判据读盘：广播冷启动时服务里的 @Volatile 字段还是默认 true，用它判就是本行的病根。
        // 闸必须在任何发送/留痕之前 —— 放在发送口会造出“历史落了、对面没收到”的第三种形状。
        val monitoringEnabled = ForwardingPrefs.monitoringEnabled(context)
        val callSmsForwarding = ForwardingPrefs.callSmsForwarding(context)
        if (!CallSmsForwardingGate.allowChain(monitoringEnabled, callSmsForwarding)) {
            Log.d(TAG, "监听已关闭且「仅电话与短信」未开，忽略来电")
            lastState = TelephonyManager.CALL_STATE_IDLE
            lastIncomingNumber = ""
            callStartTime = 0L
            return
        }

        try {
            val configManager = ConfigManager(context)
            val channelConfigs = configManager.getWebhookChannelConfigs()
            val deviceName = configManager.getDeviceName().ifEmpty { android.os.Build.MODEL }

            if (channelConfigs.isEmpty()) return

            val stateStr = intent.getStringExtra(TelephonyManager.EXTRA_STATE)
            // API 29 起 EXTRA_INCOMING_NUMBER 弃用（要号码得 READ_CALL_LOG / 特权权限）。
            // 取不到时是空串，后续逻辑本来就按「没有号码」处理。
            @Suppress("DEPRECATION")
            val incomingNumber = intent.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER) ?: ""

            // 统一通过 SimInfoHelper.getSimInfoFromIntent 入口识别 SIM 卡
            // 兼容多 key（subscription / EXTRA_SUBSCRIPTION_ID）+ 多策略降级（subId→单卡→slotId→占位）
            val sim = SimInfoHelper.getSimInfoFromIntent(context, intent)
            val simInfo: String? = sim?.displayLabel
            val simFooter: String? = SimInfoHelper.footerLabel(sim)

            // 卡槽过滤（用户设置"仅监听卡1/卡2"，同时作用于短信和电话）：
            // 识别出且不属于所选卡的来电直接忽略（含状态机，避免跨卡状态串扰）；
            // 无法识别 SIM 时放行，与短信通知兜底链路同一取舍
            //
            // B9：推断出来的归属（双卡 + PHONE_STATE 不带 subId ⇒ 退到默认语音卡）
            // **不能拿来拦截** —— 被叫卡 ≠ 默认语音卡时，这通来电会被按错的卡静默丢掉，
            // 连历史都不留痕。推断那一格按「无法识别」放行（SimInfoHelper.slotForFilter）。
            val slotForFilter = SimInfoHelper.slotForFilter(sim)
            if (sim?.inferred == true) {
                Log.d(TAG, "call SIM slot inferred from default voice SIM; slot filter not applied")
            }
            if (!SmsMonitorGate.allowSim(configManager.getSmsSimFilterSlot(), slotForFilter)) {
                // 隐私：不记录来电号码（通讯录级敏感信息）
                Log.d(TAG, "来电来自未监听的卡(slot=${sim?.slotIndex})，忽略")
                return
            }

            val state = when (stateStr) {
                TelephonyManager.EXTRA_STATE_RINGING -> TelephonyManager.CALL_STATE_RINGING
                TelephonyManager.EXTRA_STATE_OFFHOOK -> TelephonyManager.CALL_STATE_OFFHOOK
                TelephonyManager.EXTRA_STATE_IDLE -> TelephonyManager.CALL_STATE_IDLE
                else -> TelephonyManager.CALL_STATE_IDLE
            }

            if (state == lastState && incomingNumber == lastIncomingNumber) return

            Log.d(TAG, "电话状态变化: $stateStr")

            // 接入统一过滤引擎：来电链路与通知链路共用同一套黑白名单
            // 注意：call 不走应用过滤，仅按关键词过滤；只在响铃阶段过滤，避免多次重复判定
            if (state == TelephonyManager.CALL_STATE_RINGING && incomingNumber.isNotEmpty()) {
                val titleForFilter = I18n.callNotifyTitle("ringing", incomingNumber, simInfo)
                val contentForFilter = I18n.callStateContent("ringing", incomingNumber, simInfo)
                val allowed = FilterEngine.shouldNotify(
                    packageName = "com.android.dialer",
                    title = titleForFilter,
                    content = contentForFilter,
                    subText = "",
                    whitelistKeywords = configManager.getWhitelistKeywords(),
                    enabledPackages = emptySet(),
                    blacklistKeywords = configManager.getBlacklistKeywords(),
                    filterMode = "allow",
                    sourceType = "call"
                )
                if (!allowed) {
                    Log.d(TAG, "来电被过滤拦截")
                    // 标记状态防止后续 answered/ended 仍触发推送
                    lastIncomingNumber = ""
                    return
                }
            }

            // T132：来电这一链以前把**全量** webhook 挨个发一遍（主＋备同发、不看可用性、
            // 不记失败）⇒ "默认只发主通道"在这条链上不成立。三个状态分支共用**一次**决策，
            // 免得振铃推了主、挂断又推一遍全量（那是同一条通知重复 N 次的另一种形状）。
            val routed = WebhookRouting.routeWebhooks(context, channelConfigs)

            when (state) {
                TelephonyManager.CALL_STATE_RINGING -> {
                    lastIncomingNumber = incomingNumber
                    if (incomingNumber.isNotEmpty()) {
                        for (cfg in routed.configs) {
                            sendCallWebhook(
                                context = context,
                                phoneNumber = incomingNumber,
                                callState = "ringing",
                                duration = 0L,
                                channelConfig = cfg,
                                deviceName = deviceName,
                                simInfo = simInfo,
                                simFooter = simFooter,
                                viaBackup = routed.viaBackup
                            )
                        }
                    }
                }
                TelephonyManager.CALL_STATE_OFFHOOK -> {
                    if (lastState == TelephonyManager.CALL_STATE_RINGING) {
                        // 从「接听」时刻起计算通话时长，振铃段不计入（避免时长统计偏大）
                        callStartTime = System.currentTimeMillis()
                        if (lastIncomingNumber.isNotEmpty()) {
                            for (cfg in routed.configs) {
                                sendCallWebhook(
                                    context = context,
                                    phoneNumber = lastIncomingNumber,
                                    callState = "answered",
                                    duration = 0L,
                                    channelConfig = cfg,
                                    deviceName = deviceName,
                                    simInfo = simInfo,
                                    viaBackup = routed.viaBackup
                                )
                            }
                        }
                    }
                }
                TelephonyManager.CALL_STATE_IDLE -> {
                    if (lastState == TelephonyManager.CALL_STATE_RINGING || lastState == TelephonyManager.CALL_STATE_OFFHOOK) {
                        if (lastIncomingNumber.isNotEmpty()) {
                            val duration = if (callStartTime > 0) {
                                System.currentTimeMillis() - callStartTime
                            } else 0L
                            for (cfg in routed.configs) {
                                sendCallWebhook(
                                    context = context,
                                    phoneNumber = lastIncomingNumber,
                                    callState = "ended",
                                    duration = duration,
                                    channelConfig = cfg,
                                    deviceName = deviceName,
                                    simInfo = simInfo,
                                    viaBackup = routed.viaBackup
                                )
                            }
                        }
                        callStartTime = 0
                        lastIncomingNumber = ""
                    }
                }
            }

            lastState = state
        } catch (e: Exception) {
            Log.e(TAG, "处理电话状态失败", e)
        }
    }

    private fun sendCallWebhook(
        context: Context,
        phoneNumber: String,
        channelConfig: ConfigManager.WebhookChannelConfig,
        deviceName: String,
        callState: String,
        duration: Long = 0L,
        simInfo: String? = null,
        simFooter: String? = null,
        viaBackup: Boolean = false,
    ) {
        val now = System.currentTimeMillis()
        val timeStr = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault())
            .format(Date(now))
        val durationSec = duration / 1000
        val durationStr = if (duration > 0) I18n.formatDuration(durationSec) else ""

        val notifyType = when (callState) {
            "ringing" -> "call_incoming"
            "answered" -> "call_answered"
            "ended" -> "call_ended"
            else -> "call_unknown"
        }

        val title = I18n.callNotifyTitle(callState, phoneNumber, simInfo)
        val content = I18n.callStateContent(callState, phoneNumber, simInfo) +
            (if (callState == "ended" && durationStr.isNotEmpty())
                (if (I18n.getLocale() == "en") ", Duration: $durationStr" else ", 时长: $durationStr")
            else "")

        // 与 notifyFlutter 中的记录 id 保持一致，供送达结果回传按 id 定位记录
        val notificationId = "call_${notifyType}_${now}_${title.hashCode()}"

        val extra = mutableMapOf<String, Any>(
            "phoneNumber" to phoneNumber,
            "callState" to callState
        ).apply {
            if (duration > 0) {
                put("duration", duration)
                put("durationStr", durationStr)
            }
            if (simInfo != null) put("simInfo", simInfo)
        }

        notifyFlutter(
            context = context,
            notificationId = notificationId,
            type = notifyType,
            title = title,
            content = content,
            appName = I18n.callAppName(),
            packageName = "com.android.dialer",
            postTime = now,
            time = timeStr,
            extra = extra,
            deviceName = deviceName
        )

        val payload = WebhookPayloadBuilder.buildCallPayload(
            type = channelConfig.type,
            state = callState,
            phoneNumber = phoneNumber,
            time = timeStr,
            durationStr = durationStr,
            deviceName = deviceName,
            simInfo = simInfo,
            simFooter = simFooter,
            chatId = WebhookPayloadBuilder.extractChatIdFromUrl(channelConfig.url)
        )

        val tag = when (callState) {
            "ringing" -> "来电通知"
            "answered" -> "接听通知"
            "ended" -> "挂断通知"
            else -> "电话通知"
        }

        // 通过 NetworkClient 发送（含签名 + 送达校验），结果回传 Flutter 逐条显示送达状态
        NetworkClient.sendWithRetry(
            url = channelConfig.url,
            payload = payload,
            tag = tag,
            webhookType = channelConfig.type,
            secret = channelConfig.secret,
            channelId = channelConfig.id,
            onResult = { result ->
                // 隐私：URL 含平台 secret，只记 host
                Log.d(TAG, "Call delivery: ${NetworkClient.sanitizeUrlHost(channelConfig.url)} → status=${result.status}")
                // 可用性记账（T132）：以前这条链不记失败 ⇒ 判据里"主通道全不可用"永不成立
                ChannelAvailability.noteResult(
                    context, "webhook", channelConfig.id,
                    status = result.status,
                )
                DeliveryNotifier.notify(
                    context,
                    notificationId,
                    channelConfig.type,
                    result,
                    channelConfig.url,
                    viaBackup = viaBackup,
                    channelId = channelConfig.id,
                )
                // 来电转发同样绕开 WebhookSender：端点 202 的 messageId 也要挂回执轮询。
                FnthinkReceiptPoller.scheduleIfQueued(
                    context,
                    notificationId,
                    channelConfig.url,
                    result,
                    channelId = channelConfig.id,
                )
            }
        )
    }

    private fun notifyFlutter(
        context: Context,
        notificationId: String,
        type: String,
        title: String,
        content: String,
        appName: String,
        packageName: String,
        postTime: Long,
        time: String,
        extra: Map<String, Any> = emptyMap(),
        deviceName: String
    ) {
        try {
            val json = org.json.JSONObject().apply {
                put("type", type)
                put("id", notificationId)
                put("title", title)
                put("content", content)
                put("appName", appName)
                put("packageName", packageName)
                put("postTime", postTime)
                put("time", time)
                put("deviceName", deviceName)
                put("timestamp", System.currentTimeMillis())
                for ((k, v) in extra) {
                    put(k, v)
                }
            }
            // 同步写入离线缓存，避免 Flutter 引擎未就绪时丢失
            HistoryCache.append(context, json)

            val intent = Intent(MainActivity.ACTION_NOTIFICATION_RECEIVED).apply {
                setPackage(context.packageName)
                putExtra(MainActivity.EXTRA_NOTIFICATION_DATA, json.toString())
            }
            context.sendBroadcast(intent)
        } catch (e: Exception) {
            Log.e(TAG, "发送电话通知广播失败", e)
        }
    }
}
