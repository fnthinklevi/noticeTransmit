package com.fnthink.notice.channels

import com.fnthink.notice.AppChannelRegistry
import com.fnthink.notice.BackupModeStore
import com.fnthink.notice.ChannelAvailability
import com.fnthink.notice.ChannelRegistry
import com.fnthink.notice.ChannelRouting
import com.fnthink.notice.DiagLog
import com.fnthink.notice.EmailChannelSpec
import com.fnthink.notice.EmailManager
import com.fnthink.notice.HttpMethods
import com.fnthink.notice.I18n
import com.fnthink.notice.MainActivity
import com.fnthink.notice.NotificationMonitorService
import com.fnthink.notice.PrefsHelper
import com.fnthink.notice.TemplateEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 配置域：locale 与桌面别名、崩溃上报开关、Webhook/邮件通道配置与测试、
 * 电池规则/设置、短信监听设置、通知规则、应用过滤与黑白名单关键词、监听服务启停。
 */
internal class ConfigChannelHandler(activity: MainActivity) : ChannelHandler(activity) {
    // MethodChannel 的 arguments 是 Any?，泛型擦除后只能 unchecked cast 出 Map ——
    // 四处 `call.arguments as? Map<String, Any?>` 收成一枚，别每处各写一遍同一句。
    @Suppress("UNCHECKED_CAST")
    private fun configMapOf(call: MethodCall): Map<String, Any?> =
        call.arguments as? Map<String, Any?> ?: emptyMap()

    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "setLocaleLabel" -> {
                val locale = call.arguments as? String ?: "zh"
                activity.prefs.edit().putString("flutter.locale", locale).apply()
                // 同步给 Webhook 推送国际化模块
                I18n.setLocale(locale)
                activity.switchLocaleAlias()
                activity.updateAppLabel()
                result.success(true)
            }
            "initCrashReport" -> {
                // 用户在设置页开启崩溃上报后调用；幂等，未同意时为 no-op
                activity.maybeInitCrashReport()
                result.success(activity.crashReportInitialized)
            }
            "setWebhookUrls" -> {
                val urls = call.argument<List<String>>("urls") ?: emptyList()
                val validUrls = urls.filter { it.isNotEmpty() }
                PrefsHelper.webhookUrls = validUrls
                activity.saveWebhookUrls(validUrls)
                NotificationMonitorService.webhookUrls = validUrls
                activity.notifyServiceConfigChanged()
                result.success(true)
            }
            "getWebhookChannels" -> {
                result.success(activity.getWebhookChannels())
            }
            "setWebhookChannels" -> {
                val channels = call.argument<List<Map<String, Any?>>>("channels") ?: emptyList()
                activity.setWebhookChannels(channels)
                result.success(true)
            }
            "getEmailChannels" -> {
                result.success(EmailManager.loadChannelsAsMap(activity))
            }
            "setEmailChannels" -> {
                val channels = call.argument<List<Map<String, Any?>>>("channels") ?: emptyList()
                // 配置（元数据）照常保存；`secure=false` 是**密码那一半**被 fail-closed
                // 拒绝（加密存储不可用）—— 必须回报，Dart 侧据此在界面上明说，
                // 不能让用户以为授权码已经进加密存储。
                val secure = EmailManager.saveChannels(activity, channels)
                result.success(mapOf("secure" to secure))
            }
            "testEmail" -> {
                val configMap = configMapOf(call)
                activity.testEmail(configMap, result)
            }
            "testWebhook" -> {
                val url = call.argument<String>("url") ?: ""
                val secret = call.argument<String>("secret")
                // 用户在通道上显式选过的类型（'auto'/缺省 = 按 host 识别）。
                // 旧版 App 不传该参数 ⇒ null，行为与之前一致（向后兼容）
                val channelType = call.argument<String>("channelType")
                // 原 `extraConfig` 参数已删（roadmap D4 / ㊷）：Dart 从不传它，接收端也从不使用
                // T188 片1：方法也要传过来。只给 testWebhook 加形参而不在这里取，表现是
                // "测试按钮永远按 POST 发" —— 而 PUT 建档 / POST 追加的网关会给出一个
                // 假成功的测试结论，比不测更糟。老版本 Dart 不传该参数 ⇒ null ⇒ POST（行为不变）。
                val httpMethod = call.argument<String>("httpMethod")
                // T188 片1 第②刀：自定义头。老版本 Dart 不传 ⇒ null ⇒ 空（行为不变）。
                // ⚠ 过 MethodChannel 的是 Map<*, *>：不在这里转成 String 的话，一个数字值
                // 会在 `HttpHeaders` 里以 ClassCastException 现形（而那一发就整条失败）。
                val headers = call.argument<Map<*, *>>("headers")
                    ?.entries
                    ?.associate { (k, v) -> k.toString() to (v?.toString() ?: "") }
                val channelId = call.argument<String>("channelId")
                activity.testWebhook(
                    url, secret, result, channelType = channelType, httpMethod = httpMethod,
                    headers = headers, channelId = channelId,
                )
            }
            "getChannelDescriptors" -> {
                // 通道描述符导出（第 5 步）：身份 + 能力位 + 字段 schema + 消息格式档位。
                // **只读**：载荷/判定/签名算法仍只在原生侧，Dart 不因此获得行为能力。
                result.success(channelDescriptorsPayload())
            }
            "probeChannelHealth" -> {
                // 通道健康探测（P2）：普通 webhook 轻量 HEAD，幻念端点走非侵入 /probe；
                // 由 Dart 触发并持久化结果（每次进入 Webhook 设置页时刷新）
                val url = call.argument<String>("url") ?: ""
                val channelId = call.argument<String>("channelId")
                activity.probeChannelHealth(url, result, channelId)
            }
            "clearChannelFailures" -> {
                // R374：幻念族的探测/测试是纯 Dart 发出的，成功后由 Dart 回调这一发，
                // 按 `family:id` 精确清原生 `channel_send_fails`（不删历史送达日志）。
                val family = call.argument<String>("family") ?: ""
                val channelId = call.argument<String>("channelId") ?: ""
                if (family.isNotEmpty() && channelId.isNotEmpty()) {
                    ChannelAvailability.clearFailures(
                        activity.applicationContext, family, channelId
                    )
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "probeAppChannelToken" -> {
                // 6e 非侵入探测（自建应用族）：只换 token，**不发消息**。
                // 与 testAppChannel 的区别就是这条边界 —— 后者会真发一条测试消息。
                val configMap = configMapOf(call)
                activity.probeAppChannelToken(configMap, result)
            }
            "verifySmtp" -> {
                // 6e 非侵入探测（邮件族）：SMTP 握手 + 认证，**不投递**。
                val configMap = configMapOf(call)
                activity.verifySmtp(configMap, result)
            }
            "getAppChannels" -> {
                // 自建应用通道（应用通道体系，与 webhook 分离）
                result.success(activity.getAppChannels())
            }
            "setAppChannels" -> {
                val channels = call.argument<List<Map<String, Any?>>>("channels") ?: emptyList()
                activity.setAppChannels(channels)
                result.success(true)
            }
            "testAppChannel" -> {
                val configMap = configMapOf(call)
                activity.testAppChannel(configMap, result)
            }
            "setBatterySetting" -> {
                val key = call.argument<String>("key") ?: ""
                val value = call.argument<Boolean>("value") ?: false
                activity.setBatterySetting(key, value)
                result.success(true)
            }
            "setTemperatureSetting" -> {
                val key = call.argument<String>("key") ?: ""
                val value = call.argument<Boolean>("value") ?: false
                activity.setTemperatureSetting(key, value)
                result.success(true)
            }
            // T20：引擎规则改由 Dart 写 prefs 镜像，原生侧不再复制那份 JSON
            // （`setBatteryRules` / `setTemperatureRules` 已删：两处写同一把键、
            //  两套默认值，迟早漂出"界面有规则、告警永远不来"）。
            // 这里只剩"配置变了，重新 loadConfig()"这一件事 —— 两族共用一枚方法。
            "refreshEngineRules" -> {
                activity.notifyServiceConfigChanged()
                result.success(true)
            }
            // ── 备用模式锁存（T12，T135 补自动切回与那枚开关）───────────────
            // 读：状态页要告诉用户"现在其实在推备用通道"，也要说得出上一次是怎么回来的
            //     （`releasedAt`/`releasedAuto`）与自动切回凭什么（`recoveryCount` 取自判据
            //      那一处，不在这里另抄一个数 —— 抄一份就会与判据漂开）。
            // 写：这一枚方法只有"手动切回"；自动那一发由路由落盘（`BackupModeStore.applyDecision`）。
            "getBackupMode" -> {
                val ctx = activity.applicationContext
                val release = BackupModeStore.lastRelease(ctx)
                result.success(
                    mapOf(
                        "engaged" to BackupModeStore.isEngaged(ctx),
                        "releasedAt" to release?.at,
                        "releasedAuto" to release?.auto,
                        "recoveryCount" to ChannelRouting.RECOVERY_SUCCESS_COUNT,
                    ),
                )
            }
            "resetBackupMode" -> {
                BackupModeStore.release(activity.applicationContext, auto = false)
                result.success(true)
            }
            "setSmsSetting" -> {
                // 短信监听配置（总开关/监听卡/验证码开关）。短信与电话链路每次
                // 事件都新建 ConfigManager 实时读取，无需 notifyServiceConfigChanged
                val key = call.argument<String>("key") ?: ""
                val value = call.argument<Any?>("value")
                activity.setSmsSetting(key, value)
                result.success(true)
            }
            "setNotificationRules" -> {
                // 保存通知规则（优先级分级 / 延迟推送等由原生 RuleEngine 执行），并通知服务热更新配置
                val rules = call.argument<List<Map<String, Any?>>>("rules") ?: emptyList()
                activity.setNotificationRules(rules)
                result.success(true)
            }
            "toggleDiagLog" -> {
                // N7 诊断模式产品化：翻转开发者诊断日志（DiagLog），返回切换后的状态，
                // 持久化于原生 prefs（App/Service 启动时 init 恢复）
                result.success(DiagLog.toggle(activity))
            }
            "setEnabledPackages" -> {
                val packages = call.argument<List<String>>("packages") ?: emptyList()
                activity.setEnabledPackages(packages)
                result.success(true)
            }
            "getEnabledPackages" -> {
                result.success(activity.getEnabledPackages())
            }
            "setAppFilter" -> {
                val packages = call.argument<List<String>>("packages") ?: emptyList()
                val mode = call.argument<String>("mode") ?: "allow"
                activity.setAppFilter(packages, mode)
                result.success(true)
            }
            "getAppFilterMode" -> {
                result.success(activity.getAppFilterMode())
            }
            "setBlacklistKeywords" -> {
                val keywords = call.argument<List<String>>("keywords") ?: emptyList()
                activity.setBlacklistKeywords(keywords)
                result.success(true)
            }
            "getBlacklistKeywords" -> {
                result.success(activity.getBlacklistKeywords())
            }
            "setWhitelistKeywords" -> {
                val keywords = call.argument<List<String>>("keywords") ?: emptyList()
                activity.setWhitelistKeywords(keywords)
                result.success(true)
            }
            "getWhitelistKeywords" -> {
                result.success(activity.getWhitelistKeywords())
            }
            "startNotificationListener" -> {
                activity.startNotificationListener()
                result.success(true)
            }
            "stopNotificationListener" -> {
                activity.stopNotificationListener()
                result.success(true)
            }
            else -> return false
        }
        return true
    }
}

/**
 * `getChannelDescriptors` 的载荷（T08-B 起是**一个对象**，不再是裸列表）。
 *
 * 为什么单独成函数：这条载荷有三个消费者 —— 原生 handler、JVM 导出快照
 * （`ChannelDescriptorExportTest`，它同时是 Dart widget 测试的 fixture 来源）、
 * 设备侧 codec 闸门。三处各自 `mapOf(...)` 的话，handler 少写一个键也没人红 ——
 * 现在只有这一个构造点，删掉 `messageFormats` 会立刻让快照对不上。
 *
 * ⚠ 换键形状就是协议变更，两侧同包发布；Dart 只认这个形状，不给旧形状留兼容分支
 * （兼容分支会把真正的错配藏成"表单只剩当前值"）。
 */
internal fun channelDescriptorsPayload(): Map<String, Any?> = mapOf(
    "descriptors" to (
        ChannelRegistry.descriptors() +
            AppChannelRegistry.descriptors() +
            EmailChannelSpec.descriptors()
        ),
    "messageFormats" to TemplateEngine.formatOptions,
    // T188 片1：方法档位名单与 messageFormats 同一条纪律 —— 只在原生定义一次，随这份载荷导出。
    // Dart 不存第二份：两处各写一份的表现是"界面能选 PUT、发送层不认"，而没有任何一条守卫会红。
    "httpMethods" to HttpMethods.configurable,
)
