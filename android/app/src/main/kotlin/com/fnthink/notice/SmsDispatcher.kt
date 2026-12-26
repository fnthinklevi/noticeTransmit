package com.fnthink.notice

import android.content.Context
import android.content.Intent
import android.util.Log
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Collections
import java.util.Date
import java.util.LinkedHashMap
import java.util.Locale

/**
 * 短信统一处理入口。
 *
 * 两条链路共用本类，保证过滤、去重、历史缓存与 Webhook 推送行为完全一致：
 *  · SmsReceiver —— SMS_RECEIVED 广播（主链路）
 *  · SmsObserver —— 短信库 ContentObserver（广播丢失时的兜底链路）
 *
 * 去重：广播与 ContentObserver 会对同一条短信各触发一次，按
 * 「发送方 + 正文 + 秒级时间戳」指纹在 DEDUP_WINDOW_MS 内去重，避免重复推送。
 */
object SmsDispatcher {
    private const val TAG = "SmsDispatcher"
    private const val DEDUP_WINDOW_MS = 120_000L
    private const val MAX_DEDUP_KEYS = 200

    private val dedupKeys = Collections.synchronizedMap(
        object : LinkedHashMap<String, Long>(64, 0.75f, true) {
            override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Long>?): Boolean =
                size > MAX_DEDUP_KEYS
        }
    )

    private const val VERIFY_KW =
        "(?:验证码|校验码|动态码|确认码|登录码|安全码|code|verification|otp|passcode)"

    // 主模式：关键词 + 任意非数字间隔 + 4~6 位纯数字。
    // 间隔用 [^0-9]（而非 [^0-9a-zA-Z]）才能跨过 "is" 这类填充词，
    // 命中 "Your verification code is 123456"；只取纯数字可避免把单词 code 当验证码。
    // 右侧 (?!\d) 保证不会从手机号/订单号里截出一段。
    private val codeDigitsAfter =
        Regex("(?i)$VERIFY_KW[^0-9]{0,16}(\\d{4,6})(?!\\d)")
    // 数字在关键词之前：123456 是您的验证码
    private val codeDigitsBefore =
        Regex("(?i)(\\d{4,6})(?!\\d)[^0-9]{0,16}$VERIFY_KW")
    // 次级：紧邻关键词的字母数字混合码（含至少一位数字），如 验证码 aB3d
    private val codeAlnumAfter =
        Regex("(?i)$VERIFY_KW[^0-9a-zA-Z]{0,8}(?=[0-9a-zA-Z]*\\d)([0-9a-zA-Z]{4,8})(?![0-9a-zA-Z])")

    /**
     * 提取验证码。仅在正文出现验证码语义词时提取，且码后不得紧跟字母数字，
     * 避免把手机号、订单号误判为验证码。提取不到返回 null。
     */
    fun extractCode(message: String): String? {
        if (message.isBlank()) return null
        codeDigitsAfter.find(message)?.let { return it.groupValues[1] }
        codeDigitsBefore.find(message)?.let { return it.groupValues[1] }
        codeAlnumAfter.find(message)?.let { return it.groupValues[1] }
        return null
    }

    /**
     * 去重键：仅由「归一化号码 + 正文」组成，**不包含时间戳**。
     * 广播链路用 SmsMessage.timestampMillis（SMSC 时间），观察者链路用短信库 date 列
     * （入库时间），两者可能相差数秒——若把时间戳编进键内，同一条短信会被两条链路各推一次
     * （表现为两条 id 不同的记录，且观察者链路那条缺 SIM 信息）。
     */
    private fun dedupKey(sender: String, message: String): String =
        "${normalizeSender(sender)}|$message"

    /** 归一化号码：广播与短信库的号码格式可能不同（+86 前缀 / 分隔符），统一后再比对 */
    private fun normalizeSender(raw: String): String =
        raw.replace(" ", "").replace("-", "")
            .replace(Regex("^\\+?86"), "").lowercase()

    /**
     * 处理一条短信。
     * @param simInfo 本条短信的 SIM 卡信息；通知兜底链路无法识别 SIM 时为 null
     * @param source 链路标识（broadcast / observer / notification），仅用于日志区分
     * @return true 表示已推送，false 表示被去重、过滤或未配置通道
     */
    fun handle(
        context: Context,
        sender: String,
        message: String,
        timestamp: Long,
        simInfo: SimInfoHelper.SimInfo?,
        source: String
    ): Boolean {
        if (message.isBlank()) {
            // 隐私：不记录发送方号码（通讯录级敏感信息）
            Log.w(TAG, "[$source] 短信正文为空，丢弃")
            return false
        }

        // 监听门控（三条链路汇聚点）：配置每次实时读取，开关秒级生效。
        // 被门控拦截的短信不读取、不推送、不入历史，也不消耗去重指纹。
        //
        // ⚠ 必须走 SmsMonitorGate.shouldProcessSms 统一闸门（而非在此逐条内联判断）：
        // 该纯函数被 SmsMonitorGateTest 覆盖，内联判断会让「测试通过但真实路径未受保护」
        // —— 改动内联逻辑时测试不会报警。
        //
        // 验证码闸门需要先解析出 code，故此处只做「总开关 + 卡槽」两段；
        // 验证码段在下方 extractCode 之后调用 allowCode（同属 SmsMonitorGate）。
        val configManager = ConfigManager(context)
        val monitoringEnabled = ForwardingPrefs.monitoringEnabled(context)
        val callSmsForwarding = ForwardingPrefs.callSmsForwarding(context)
        val smsMonitorEnabled = configManager.getSmsMonitorEnabled()
        val filterSlot = configManager.getSmsSimFilterSlot()
        // T205：监听总开关先于短信子开关；它读盘，不读服务里的 @Volatile 字段。
        // 合成式只有 CallSmsForwardingGate.allowSms 一个作者，新开关不许盖过短信子开关。
        if (!CallSmsForwardingGate.allowSms(
                monitoringEnabled = monitoringEnabled,
                callSmsForwarding = callSmsForwarding,
                smsMonitorEnabled = smsMonitorEnabled,
                filterSlot = filterSlot,
                simSlot = simInfo?.slotIndex,
                // 验证码开关与本次提取结果在下方单独判定，此处不参与
                codeMonitorEnabled = true,
                extractedCode = null
            )
        ) {
            when {
                !CallSmsForwardingGate.allowChain(monitoringEnabled, callSmsForwarding) ->
                    Log.d(TAG, "[$source] 监听已关闭且「仅电话与短信」未开，忽略")
                !smsMonitorEnabled ->
                    Log.d(TAG, "[$source] 短信监听已关闭，忽略")
                else ->
                    Log.d(TAG, "[$source] 短信来自未监听的卡(slot=${simInfo?.slotIndex})，忽略")
            }
            return false
        }
        val simLabel = simInfo?.displayLabel
        val simFooter = SimInfoHelper.footerLabel(simInfo)

        val now = System.currentTimeMillis()
        val key = dedupKey(sender, message)
        synchronized(dedupKeys) {
            val last = dedupKeys[key]
            if (last != null && now - last < DEDUP_WINDOW_MS) {
                Log.d(TAG, "[$source] 短信重复（另一链路已处理），去重")
                return false
            }
            // 跨发送方正文查重：通知栏兜底链路（source=notification）的 sender 是联系人名，
            // 与广播链路的号码指纹不匹配；若窗口内已有同正文记录（任一链路处理过），判重丢弃。
            // 代价：120s 内两个不同人发来完全相同的正文会漏推第二条——概率极低，可接受。
            val bodySuffix = "|$message"
            for ((k, v) in dedupKeys) {
                if (now - v < DEDUP_WINDOW_MS && k.endsWith(bodySuffix)) {
                    Log.d(TAG, "[$source] 短信正文重复（另一链路已处理同内容），去重")
                    return false
                }
            }
            // 不用 removeIf（要求 API 24+），手动迭代清理过期指纹
            val it = dedupKeys.entries.iterator()
            while (it.hasNext()) {
                if (now - it.next().value >= DEDUP_WINDOW_MS) it.remove()
            }
            dedupKeys[key] = now
        }

        return try {
            // 服务 onDestroy 会把 NetworkClient 置为 inactive，而短信广播仍会唤醒本进程。
            // 兜底激活，避免短信被静默丢弃（"NetworkClient inactive"）。
            NetworkClient.activate()

            val channelConfigs = configManager.getWebhookChannelConfigs()
            val deviceName = configManager.getDeviceName().ifEmpty { android.os.Build.MODEL }

            if (channelConfigs.isEmpty()) {
                Log.d(TAG, "[$source] 未配置 Webhook 通道，跳过")
                return false
            }

            Log.d(TAG, "[$source] 收到短信")

            val timeStr = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault())
                .format(Date(timestamp))

            // 短信不走应用过滤（无 packageName 概念），仅按关键词过滤
            val fr = FilterEngine.filter(
                packageName = "com.android.mms",
                title = I18n.smsNotifyTitle(sender, simLabel),
                content = message,
                subText = "",
                whitelistKeywords = configManager.getWhitelistKeywords(),
                enabledPackages = emptySet(),
                blacklistKeywords = configManager.getBlacklistKeywords(),
                filterMode = "allow",
                sourceType = "sms"
            )
            if (!fr.allowed) {
                // 拦截的消息也写入历史（状态=失败，原因=黑名单/应用过滤），不推 webhook。
                // 之前静默丢弃会让用户以为"短信没读到"。
                // 隐私：不记录发送方号码与拦截原因（原因含用户配置的关键词）
                Log.d(TAG, "[$source] 短信被拦截(${fr.source.name})")
                recordBlocked(context, sender, message, timestamp, timeStr, simLabel, deviceName, fr)
                return false
            }

            // 白名单命中：推送与历史记录均带备注标签
            val whitelistTag = fr.whitelistTag()

            val code = extractCode(message)
            if (code != null) {
                // 隐私：验证码明文绝不写日志（等价于密码泄露）
                Log.d(TAG, "[$source] 短信含验证码（已识别，内容不记录）")
            }
            // 验证码监听开关关闭时，验证码短信整条拦截（不推送、不入历史）
            if (!SmsMonitorGate.allowCode(configManager.getSmsCodeMonitorEnabled(), code)) {
                Log.d(TAG, "[$source] 验证码监听已关闭，整条拦截")
                return false
            }

            // T132：这一链原来把**全量** webhook 挨个发一遍 —— 不看角色（主＋备同发）、
            // 不读可用性、也不记失败，于是"主通道完全不可用才切备"这条判据对短信永远不会成立。
            // 现在与通知转发读同一个决策（判据仍只在 ChannelRouting 那一处）。
            val routed = WebhookRouting.routeWebhooks(context, channelConfigs)
            for (cfg in routed.configs) {
                sendWebhook(
                    context = context,
                    sender = sender,
                    message = message,
                    timestamp = timestamp,
                    timeStr = timeStr,
                    channelConfig = cfg,
                    deviceName = deviceName,
                    simInfo = simLabel,
                    simFooter = simFooter,
                    verificationCode = code,
                    whitelistTag = whitelistTag,
                    viaBackup = routed.viaBackup,
                )
            }
            true
        } catch (e: Exception) {
            // 去重指纹是在 try 之前占的，失败必须撤销：否则另外两条链路在 120s 窗口内
            // 全被判重丢弃，这条短信既不推送也不入历史，用户毫无感知。
            synchronized(dedupKeys) { dedupKeys.remove(key) }
            Log.e(TAG, "[$source] 处理短信失败", e)
            false
        }
    }

    private fun sendWebhook(
        context: Context,
        sender: String,
        message: String,
        timestamp: Long,
        timeStr: String,
        channelConfig: ConfigManager.WebhookChannelConfig,
        deviceName: String,
        simInfo: String?,
        simFooter: String? = null,
        verificationCode: String?,
        whitelistTag: String? = null,
        viaBackup: Boolean = false,
    ) {
        // 与 notifyFlutter 中的记录 id 保持一致，供送达结果回传按 id 定位记录
        val notificationId = "sms_${timestamp}_${sender.hashCode()}"
        val displayTitle = "${whitelistTag ?: ""}${I18n.smsNotifyTitle(sender, simInfo)}"
        try {
            val json = JSONObject().apply {
                put("type", "sms")
                put("id", notificationId)
                put("title", displayTitle)
                put("sender", sender)
                put("content", message)
                put("message", message)
                put("packageName", "com.android.mms")
                put("appName", I18n.smsAppName())
                put("postTime", timestamp)
                put("time", timeStr)
                put("deviceName", deviceName)
                put("timestamp", System.currentTimeMillis())
                if (simInfo != null) put("simInfo", simInfo)
                if (verificationCode != null) {
                    put("verificationCode", verificationCode)
                    put("code", verificationCode)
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
            Log.e(TAG, "发送短信广播失败", e)
        }

        val payload = WebhookPayloadBuilder.buildSmsPayload(
            type = channelConfig.type,
            sender = sender,
            message = message,
            time = timeStr,
            deviceName = deviceName,
            simInfo = simInfo,
            simFooter = simFooter,
            chatId = WebhookPayloadBuilder.extractChatIdFromUrl(channelConfig.url),
            titleTag = whitelistTag ?: ""
        )

        // 通过 NetworkClient 发送（含签名 + 送达校验），结果回传 Flutter 逐条显示送达状态
        NetworkClient.sendWithRetry(
            url = channelConfig.url,
            payload = payload,
            tag = "sms",
            webhookType = channelConfig.type,
            secret = channelConfig.secret,
            channelId = channelConfig.id,
            onResult = { result ->
                // 隐私：URL 含平台 secret，只记 host
                Log.d(TAG, "SMS delivery: ${NetworkClient.sanitizeUrlHost(channelConfig.url)} → status=${result.status}")
                // 可用性记账（T132）：这条链以前不记失败 ⇒ "主通道完全可用"永远为真，
                // 判据"主全不可用才切备"对短信永远不会成立。现在与转发链写同一张表。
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
                // 短信转发不走 WebhookSender；202 后同样要把 messageId 交给轮询器，
                // 否则目标设备秒收、历史那一格却永远停在「待目标设备上线」。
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

    /**
     * 被过滤规则拦截（黑名单/应用过滤）的短信：webhook 不发送，但写入推送历史，
     * 送达状态直接置为失败并标注原因，保证"收到的每条消息都能在历史里看到去向"。
     * 送达状态通过 DeliveryNotifier 回传（双写：实时广播 + 持久化队列兜底），
     * Flutter 侧把 "SMS" 与 "FILTER" 归一为同一拦截伪通道（送达键 chan:blocked），
     * 并把该记录**所有**真实通道置为 intercepted，不留「发送中」。
     */
    private fun recordBlocked(
        context: Context,
        sender: String,
        message: String,
        timestamp: Long,
        timeStr: String,
        simInfo: String?,
        deviceName: String,
        fr: FilterResult
    ) {
        val notificationId = "sms_${timestamp}_${sender.hashCode()}"
        try {
            val json = JSONObject().apply {
                put("type", "sms")
                put("id", notificationId)
                put("title", I18n.smsNotifyTitle(sender, simInfo))
                put("sender", sender)
                put("content", message)
                put("message", message)
                put("packageName", "com.android.mms")
                put("appName", I18n.smsAppName())
                put("postTime", timestamp)
                put("time", timeStr)
                put("deviceName", deviceName)
                put("timestamp", System.currentTimeMillis())
                if (simInfo != null) put("simInfo", simInfo)
                // Dart 入库即落 intercepted：不给「先 pending、再等 FILTER 回传」留时序窗口。
                put("suppressSendReason", fr.blockReason())
            }
            HistoryCache.append(context, json)

            val intent = Intent(MainActivity.ACTION_NOTIFICATION_RECEIVED).apply {
                setPackage(context.packageName)
                putExtra(MainActivity.EXTRA_NOTIFICATION_DATA, json.toString())
            }
            context.sendBroadcast(intent)
        } catch (e: Exception) {
            Log.e(TAG, "拦截短信写入历史失败", e)
        }

        DeliveryNotifier.notify(
            context,
            notificationId,
            "SMS",
            WebhookResponseParser.ParseResult(
                WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                0,
                fr.blockReason(),
                false
            )
        )
    }
}
