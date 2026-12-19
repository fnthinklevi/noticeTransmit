package com.fnthink.notice

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.app.Service
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import com.fnthink.notice.BuildConfig
import kotlinx.coroutines.*

/**
 * 历史广播里的 `routedChannels`：本轮真正交给发送器的通道类型（跨语言线值）。
 *
 * 为什么必须带：Dart 入库时会给**所有启用通道**预置 `pending`，而主备路由只把其中
 * 一部分交给发送器 —— 没被选中的备用通道永远等不到回执，历史就一直显示「在途」。
 * 带过去的这一份让 Dart 只给真正会发出去的通道建快照。
 *
 * 线值必须与送达回传同源：webhook 取枚举名（`WECHAT_WORK`），应用取 `cfg.type`
 * （`wecom_app`），邮件/幻念各一枚固定值。Dart 侧 `channelDeliveryKey` 负责归一。
 */
internal fun routedDeliveryTypes(
    webhookTypes: List<String>,
    appTypes: List<String>,
    hasEmail: Boolean,
    hasFnthink: Boolean,
): List<String> {
    val out = ArrayList<String>(webhookTypes.size + appTypes.size + 2)
    out.addAll(webhookTypes)
    out.addAll(appTypes)
    if (hasEmail) out.add("EMAIL")
    if (hasFnthink) out.add("fnthink")
    return out.distinct()
}

class NotificationMonitorService : NotificationListenerService() {
    companion object {
        private const val TAG = "NotificationMonitorService"

        // 服务实例引用（供 MethodChannel Handler 等跨组件调用 replyToNotification）。
        // @Volatile：服务在主进程（MainActivity）与独立进程（WorkManager）都可能存在实例，
        // Handler 只认主进程这枚。onDestroy 清空，空时 Handler 回 "服务未运行"。
        @Volatile
        internal var instance: NotificationMonitorService? = null

        /**
         * Dart 改完幻念收件开关后叫一次：重读两个开关并重算前台身份。
         *
         * 服务没起来时由调用方先拉起（见 [ensureForegroundForReceive]）—— 这一层只处理已有实例。
         */
        internal fun refreshForegroundFromPrefs() {
            instance?.apply {
                monitoringEnabled = readMonitoringEnabled()
                refreshForegroundVisibility()
            }
        }

        /**
         * 收件开关打开时确保服务活着并拿到前台身份。
         *
         * 为什么这条路上要拉起服务：只开幻念收件、从没开过通知监听的那台设备，服务可能还没被
         * 任何人启动过；没有前台身份就会被 ROM（实测 MIUI Greeze）冻结，SSE 读不到门铃。
         * 调用点在用户翻开关的页面（进程在前台），所以这里可以合法地 startForegroundService。
         */
        internal fun ensureForegroundForReceive(context: Context) {
            if (instance != null) {
                refreshForegroundFromPrefs()
                return
            }
            try {
                val intent = Intent(context, NotificationMonitorService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start foreground service for fnthink receive", e)
            }
        }

        // 常驻通知 id。`internal` 是给 MainActivity.stopNotificationListener 的兜底撤除用：
        // 服务被 ROM 回收时那一发 ACTION 没人收，只剩界面侧还能把残留的通知撤掉。
        internal const val FOREGROUND_ID = 1001
        private const val CHANNEL_ID = "notification_monitor_channel"
        // 渠道名不再只叫"通知监听"：这条常驻通知现在同时服务通知监听与幻念收件
        // （任一开着就显示），名字必须对两件事都成立。
        // 渠道名/描述是用户可见文案，唯一作者在 I18n（英文系统下不能显示中文）。
        const val ACTION_UPDATE_CONFIG = "com.fnthink.notice.UPDATE_CONFIG"
        const val ACTION_SET_MONITORING = "com.fnthink.notice.SET_MONITORING"
        const val EXTRA_MONITORING_ENABLED = "monitoring_enabled"
        const val PREFS_NAME = "FlutterSharedPreferences"
        const val PREF_MONITORING_ENABLED = ForwardingPrefs.MONITORING_ENABLED
        // 服务存活心跳 / 补扫水位（持久化：进程被回收时内存字段会随进程消失，
        // 只有落盘才能判定「服务中断过 → 期间事件可能丢失 → 需补扫」）
        const val PREF_LAST_ALIVE = "flutter.notif_last_alive_at"
        const val PREF_LAST_SCAN = "flutter.notif_last_scan_at"
        // 桌面小部件的存活判据（与上面那枚心跳**分开**：那枚的语义是「补扫水位」，
        // 只在监听连接/来通知/补扫时写，通知稀疏时它天然陈旧 —— 拿它判活会误报「已关闭」。
        // 这一枚由固定节拍写，只代表「服务进程此刻还活着」。）
        const val PREF_SERVICE_RUNNING = "flutter.notif_service_running"
        const val PREF_HEARTBEAT_AT = "flutter.notif_heartbeat_at"
        const val ACTION_BATTERY_CHANGED_NOTIFY = "com.fnthink.notice.BATTERY_CHANGED_NOTIFY"
        const val EXTRA_BATTERY_LEVEL = "battery_level"
        const val EXTRA_BATTERY_CHARGING = "battery_charging"
        // 息屏/Doze 下由精确-允许空闲闹钟唤醒，执行电量阈值检查（修复息屏时不推送）
        const val ACTION_BATTERY_ALARM = "com.fnthink.notice.BATTERY_ALARM"
        private const val BATTERY_ALARM_INTERVAL_MS = 15 * 60 * 1000L
        private const val BATTERY_ALARM_REQUEST_CODE = 2001
        // T185 第三步：划掉任务 / 被系统收走时的自愈链。1 秒是给系统的清理让路；
        // 请求码不与 2001/3001/3002/3101/3201 复用（同码会互相覆盖）。
        private const val SELF_RESTART_REQUEST_CODE = 3202
        private const val SELF_RESTART_DELAY_MS = 1000L
        // 前台通知刷新（推送启停状态变更后由 PushToggleActionReceiver 触发）
        const val ACTION_REFRESH_FOREGROUND = "com.fnthink.notice.REFRESH_FOREGROUND"
        // B67：回到前台时由 MainActivity.onResume 发来，只为现读一次监听绑定态。
        // Flyme 上撤销/恢复通知使用权都不触发框架回调，这一发是常驻通知与补扫跟上
        // 用户动作的唯一时机（另一处是 60 秒心跳）。
        const val ACTION_RECONCILE_LISTENER = "com.fnthink.notice.RECONCILE_LISTENER"
        // 历史记录"现在推送"：由 MainActivity.pushRecordNow 转发，手动补推单条记录
        const val ACTION_PUSH_RECORD_NOW = "com.fnthink.notice.PUSH_RECORD_NOW"
        const val EXTRA_RECORD_DATA = "record_data"
        // 补推范围（T133 片4）：**没带这个 extra** = 不限定（全部启用通道），
        // 带**空列表** = 谁都不发。两种形状不许合并，判据见 [RepushScope]。
        const val EXTRA_REPUSH_SLUGS = "repush_slugs"

        @Volatile var webhookUrls: List<String> = emptyList()
        @Volatile var deviceName: String = ""
        @Volatile var isConnected: Boolean = false
        // 通知监听器是否已与系统建立连接（断开时 onNotificationPosted 不再回调，
        // 前台通知显示"监听已断开"警告，提醒用户重新授权通知使用权）
        @Volatile var listenerConnected: Boolean = true
        @Volatile var monitoringEnabled: Boolean = true
    }

    private lateinit var notificationProcessor: NotificationProcessor
    private lateinit var batteryMonitor: BatteryMonitor
    private lateinit var webhookSender: WebhookSender
    private lateinit var appChannelSender: AppChannelSender
    private lateinit var configManager: ConfigManager
    private lateinit var channelFanout: ChannelFanout
    private lateinit var delayedPushManager: DelayedPushManager
    private lateinit var mergePushManager: MergePushManager
    private var batteryChangedReceiver: android.content.BroadcastReceiver? = null
    private var delayedPushReceiver: android.content.BroadcastReceiver? = null
    private var mergePushReceiver: android.content.BroadcastReceiver? = null
    /**
     * 聚合到点的进程内兜底。
     *
     * AlarmManager 仍是主路（进程被杀后只能靠它）；但国产 ROM 会把 5 秒后的
     * `setExactAndAllowWhileIdle` 往后挪，表现就是「窗口早过了，打开 App 才补发」。
     * 服务活着且持着锁屏唤醒锁时，这颗 Handler 到点直接 drain，不再等闹钟。
     * 与闹钟接收器共用 [MergePushManager.drainDue]（内部 @Synchronized），谁先到谁取。
     */
    private val mergeSweepRunnable = Runnable {
        serviceScope.launch {
            try {
                val groups = mergePushManager.drainDue()
                for (group in groups) flushMergedGroup(group)
                // 一次性闹钟：drain 后重排下一条到期聚合组
                mergePushManager.rescheduleAll()
            } catch (e: Exception) {
                Log.e(TAG, "Error sweeping merged pushes", e)
            }
            scheduleMergeSweep()
        }
    }
    private var fnthinkScreenReceiver: android.content.BroadcastReceiver? = null
    private var fnthinkNetworkCallback: ConnectivityManager.NetworkCallback? = null
    private var batteryAlarmPendingIntent: PendingIntent? = null
    @Volatile private var cachedConfig: ConfigSnapshot? = null
    private val notificationManager by lazy { getSystemService(NotificationManager::class.java) }
    private val serviceScope = CoroutineScope(
        Dispatchers.IO + SupervisorJob() + CoroutineExceptionHandler { _, e ->
            // E2：未捕获协程异常兜底记录，避免静默吞没
            Log.e(TAG, "Unhandled coroutine exception", e)
        }
    )

    override fun onCreate() {
        super.onCreate()
        instance = this
        Log.i(TAG, "Service created")
        FnthinkDiag.markServiceStarted(this)

        monitoringEnabled = readMonitoringEnabled()

        // 初始化国际化（从 SharedPreferences 读取 locale 注入 I18n）
        I18n.init(this)
        // 初始化推送启停状态（从 SharedPreferences 恢复，前台通知一键暂停/恢复）
        PushToggleManager.init(this)
        // N7：恢复开发者诊断日志开关（默认关闭，更多页连点版本号 7 次切换）
        DiagLog.init(this)

        // ⚠ 必须先于 startForegroundService()：buildForegroundNotification 的聚合预览
        // （P2）会访问 mergePushManager（lateinit），延迟初始化会在服务 onCreate 即抛
        // UninitializedPropertyAccessException 导致打开 App 闪退
        delayedPushManager = DelayedPushManager(this)
        mergePushManager = MergePushManager(this)

        createNotificationChannel()
        // 先进入前台，满足 startForegroundService 的 5s 内必须 startForeground 的约束
        startForegroundService()
        // T181 B：服务重启（START_STICKY / 开机）后恢复后台高频轮询的持锁状态。
        FnthinkLiveMode.restore(this)
        // T197 片1：解锁/亮屏/网络恢复时补一轮收货（开关与节流都在 FnthinkPresenceWake 里）。
        startFnthinkWakeTriggers()
        // T197 片2：服务可能在屏幕已灭时才被拉起，先按此刻屏幕状态对一次锁。
        FnthinkScreenLock.refresh(this)
        // 小部件存活证据：一进入前台就落盘，并把节拍跑起来。
        // ⚠ 顺序要紧：划掉应用后服务会被 1s 闹钟拉起，若这里不写，重绘的小部件仍停在「已关闭」。
        writeLiveness(running = true, sync = true)
        mainHandler.removeCallbacks(heartbeatRunnable)
        mainHandler.postDelayed(heartbeatRunnable, WidgetLiveness.HEARTBEAT_INTERVAL_MS)

        notificationProcessor = NotificationProcessor(this)
        batteryMonitor = BatteryMonitor(this)
        webhookSender = WebhookSender(this)
        webhookSender.activate()
        // 幻念端点 202 后的回执轮询：进程被杀/Activity 被回收时补上还没终结的查询。
        FnthinkReceiptPoller.resume(this)
        appChannelSender = AppChannelSender(this)
        configManager = ConfigManager(this)
        // 版本升级后清一次发送失败计数：旧包的「在途/发送中被掐断」会留下 >=3 的陈旧失败，
        // 路由据此永久跳过该通道（界面探测仍显示正常），升级后必须重新给一次机会。
        try {
            val meta = getSharedPreferences("channel_fail_meta", MODE_PRIVATE)
            val clearedVersion = meta.getInt("cleared_version", 0)
            if (clearedVersion != BuildConfig.VERSION_CODE) {
                ChannelAvailability.clearAllFailures(this)
                meta.edit().putInt("cleared_version", BuildConfig.VERSION_CODE).apply()
                Log.w(TAG, "[diag] cleared stale send-failure counts on upgrade: ${BuildConfig.VERSION_CODE}")
            }
        } catch (e: Exception) {
            Log.w(TAG, "[diag] failed to clear stale failure counts", e)
        }
        channelFanout = ChannelFanout(this, configManager, webhookSender, appChannelSender, serviceScope)
        // T197 片3：服务里的常驻幻念引擎。周期 ensure 而不是只在 onCreate 建一次 ——
        // App 首次冷启动前 handle 还不存在，用户也可能中途才开启幻念通道。
        startFnthinkServiceEngineLoop()
        registerDelayedPushReceiver()
        registerMergePushReceiver()

        // 轮询 Handler 绑的是主 Looper（BatteryMonitor.pollingRunnable），回调体就在
        // 主线程执行；而 AppChannelSender 内部 runBlocking 取 token 后再同步发 HTTP，
        // 留在主线程会 ANR。与 batteryChangedReceiver.onReceive 同规，交 IO 协程。
        batteryMonitor.setNotificationCallback { batteryInfo ->
            serviceScope.launch {
                try {
                    dispatchDeviceAlert(batteryInfo)
                    Log.d(TAG, "Battery notification via polling sent: ${batteryInfo.title}")
                } catch (e: Exception) {
                    Log.e(TAG, "Battery polling dispatch failed", e)
                }
            }
        }

        loadConfig()
        applyMonitoringState()
        // T24：亮度与网络是事件，不监听就只能靠 60s 轮询看见（用户已经把屏幕点亮了
        // 才收到"亮度低"）。变化时只做一件事：叫同一条采集判定链再跑一次 ——
        // 与电量广播同构，不另起一套"设备态触发"。
        startDeviceStateWatchers()
        // v1.59：初始化后统一显隐决策（覆盖「通知权限被撤后服务重启」的场景：
        // 权限缺失时这里会撤掉刚 startForeground 的通知，保证显示状态与权限一致）
        refreshForegroundVisibility()
        registerSmsObserver()

        // N4 失败推送自动重试队列：初始化上下文 + 启动重放（服务启动 + 网络恢复触发）
        RetryQueue.startWatching(applicationContext)
        // T243：邮件族失败重放队列与 RetryQueue 同一套触发面（启动 + 网络恢复 + T239 解锁亮屏）
        EmailRetryQueue.init(applicationContext)
        EmailRetryQueue.replayIfEligible()
        // T244/T245：给发送层注入应用上下文（wake lock / 电源态取证位的读数来源）
        NetworkClient.init(applicationContext)

        // N9 漏通知修复：启动补扫 —— 进程被系统回收期间 onNotificationPosted 事件
        // 永久丢失（通知仍驻留通知栏），延迟 1.5 秒（等初始化完成）后按持久化水位
        // 补扫仍驻留的通知（主线程调用，activeNotifications 仅主线程可读）
        mainHandler.postDelayed({ recoverMissedOnStartup() }, 1500L)
    }

    // T197 片3：常驻幻念引擎的 ensure 环。
    //
    // 30 秒一轮而不是只在 onCreate 建一次，理由有三：
    //  - App 首次冷启动前 `fnthink_service_handle` 还不存在；
    //  - 用户可能中途才开启幻念通道（配置读的是当下值）；
    //  - 引擎僵尸由 `FnthinkServiceEngine` 自己按 alive 超时重建，这里只负责叫它。
    // 同一轮顺手对账幻念收件开关：它与通知监听共用同一条常驻通知（见 [foregroundWanted]）。
    private fun startFnthinkServiceEngineLoop() {
        serviceScope.launch {
            var lastReceive: Boolean? = null
            while (isActive) {
                try {
                    val receive =
                        FnthinkPresenceAlarm(this@NotificationMonitorService).receiveEnabled()
                    val wanted =
                        configManager.getFnthinkChannelConfigs().isNotEmpty() || receive
                    FnthinkServiceEngine.ensure(applicationContext, wanted)
                    // 备份恢复等路径会直接改 prefs、不经过 MethodChannel；这里只按变化对账，
                    // 让前台身份跟上（首次不动：onCreate 已按当前值算过一次）。
                    if (lastReceive != null && lastReceive != receive) {
                        refreshForegroundVisibility()
                    }
                    lastReceive = receive
                    // 用户可以把前台服务通知划掉（Android 13+ 允许），服务本身仍在前台。
                    // 每 30 秒对一次账：该有通知却不在时补回去（被划掉后最多 30 秒回来）。
                    // 通知权限被撤时不补（补了也不会显示，只是每半分钟白做一次）。
                    if (foregroundWanted() &&
                        notificationManager.areNotificationsEnabled() &&
                        !hasForegroundNotification()
                    ) {
                        startForegroundService()
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "fnthink-service-engine ensure failed", e)
                }
                delay(30_000L)
            }
        }
    }

    // —— 短信库兜底监听：SMS_RECEIVED 广播丢失时，改从短信库捕获并补推 ——
    private var smsObserver: SmsObserver? = null

    /** T24：亮度 / 网络变化监听（与短信观察器同一套生命周期纪律：成对、幂等、必撤） */
    private var brightnessWatcher: BrightnessWatcher? = null
    private var networkWatcher: NetworkWatcher? = null

    /**
     * 启动两个触发源监听。幂等（重复调用不重复注册）。
     *
     * ⚠ 注册失败只降级不致命：亮度/网络触发源这一次不可用，电量与温度照旧 ——
     * 但不能静默，日志必须留下（用户在界面上看不到"这一族今天不工作"）。
     */
    private fun startDeviceStateWatchers() {
        if (brightnessWatcher == null) {
            val w = BrightnessWatcher(applicationContext) { onDeviceStateChanged() }
            w.start()
            brightnessWatcher = w.takeIf { it.isWatching() }
        }
        if (networkWatcher == null) {
            val w = NetworkWatcher(applicationContext) { onDeviceStateChanged() }
            w.start()
            networkWatcher = w.takeIf { it.isWatching() }
        }
    }

    private fun stopDeviceStateWatchers() {
        brightnessWatcher?.stop()
        brightnessWatcher = null
        networkWatcher?.stop()
        networkWatcher = null
    }

    /**
     * 亮度/网络变了 ⇒ 再采一次并判定。走的是与电量广播**完全同一条**路：
     * `checkBatteryAndNotify()`（唯一读数构造点）+ `dispatchDeviceAlert()`
     * （唯一的设备态出站口，T23 的约束判定就在里面）。
     *
     * onCapabilitiesChanged 可能连发多次（网络切换过程里系统会回调好几轮），而引擎的
     * 跨越判定自带"上一轮已记录就不算事件"，因此重复触发是幂等的；这里再加一层
     * 单飞：一轮判定没跑完时后来的变化直接丢弃，避免在 IO 协程里排队跑好几遍。
     */
    private fun onDeviceStateChanged() {
        if (!monitoringEnabled) return
        if (!deviceStateEvaluating.compareAndSet(false, true)) return
        serviceScope.launch {
            try {
                val info = batteryMonitor.checkBatteryAndNotify()
                if (info != null) dispatchDeviceAlert(info)
            } catch (e: Exception) {
                Log.e(TAG, "Device state alert dispatch failed", e)
            } finally {
                deviceStateEvaluating.set(false)
            }
            // T186 片1：告警与规则两条路径共用同一批触发源，但判据各自独立 ——
            // 没有告警规则命中（info == null）不代表设备态规则也该沉默。
            evaluateDeviceStateRules()
        }
    }

    private val deviceStateEvaluating = java.util.concurrent.atomic.AtomicBoolean(false)

    // ── T186 片1：设备态翻转触发规则引擎（无通知到达的第二条求值路径）──

    /** 上一次求值时的设备态读数；null = 还没有基准（首轮只立基准，不判翻转）。 */
    @Volatile private var lastDeviceStateRuleReading: RuleEngine.DeviceStateReading? = null

    /** 单飞：电池广播与网络回调可能同时到，一轮没跑完时后来的变化直接丢弃（同告警路径）。 */
    private val deviceRuleEvaluating = java.util.concurrent.atomic.AtomicBoolean(false)

    /**
     * 事件入口：只有规则表里真有启用中的设备态规则，才值得为它读一次连通性
     * （电池广播／网络回调都很频繁，白读就是白耗电）。
     */
    private fun evaluateDeviceStateRules() {
        if (!monitoringEnabled) return
        val config = cachedConfig ?: return
        if (!config.hasDeviceStateRules) return
        runDeviceRuleEvaluation(decide = true)
    }

    /**
     * 配置变更（含新增／删除设备态规则）后重新立基准：只记录当前读数，不判翻转、不推送。
     *
     * 不这么做的话，「在充电时新增一条 charging_state 规则」会把当前状态当成一次刚发生的
     * 翻转，下一次电量变化就凭空推一条。
     */
    private fun primeDeviceStateRuleBaseline() {
        val config = cachedConfig ?: return
        if (!config.hasDeviceStateRules) {
            lastDeviceStateRuleReading = null
            return
        }
        runDeviceRuleEvaluation(decide = false)
    }

    /** 读一次当前两枚原值（各自容错：读不到 = 空串，不把未知伪装成某一档）。 */
    private fun readDeviceStateReading(): RuleEngine.DeviceStateReading =
        RuleEngine.DeviceStateReading(
            chargingState = try {
                DeviceSnapshot.readChargingState(this)
            } catch (e: Exception) {
                ""
            },
            networkType = try {
                DeviceSnapshot.readNetworkType(this) ?: ""
            } catch (e: Exception) {
                ""
            },
        )

    private fun runDeviceRuleEvaluation(decide: Boolean) {
        if (!deviceRuleEvaluating.compareAndSet(false, true)) return
        serviceScope.launch {
            try {
                val current = readDeviceStateReading()
                val previous = lastDeviceStateRuleReading
                lastDeviceStateRuleReading = current
                if (!decide) return@launch
                if (!RuleEngine.isDeviceStateFlip(previous, current)) return@launch
                val rulesJson = cachedConfig?.rulesJson ?: return@launch
                val info = buildDeviceStateRuleInfo(current)
                val decision = RuleEngine.decideDeviceState(info, rulesJson) ?: return@launch
                applyRuleDecision(info, decision)
            } catch (e: Exception) {
                Log.e(TAG, "Device-state rule evaluation failed", e)
            } finally {
                deviceRuleEvaluating.set(false)
            }
        }
    }

    /** 状态触发路径的「通知」形状：历史、模板、规则动作都对它一视同仁。 */
    private fun buildDeviceStateRuleInfo(
        reading: RuleEngine.DeviceStateReading,
    ): NotificationInfo {
        val batteryPercent = try {
            DeviceSnapshot.readBatteryPercent(this)
        } catch (e: Exception) {
            null
        }
        val now = System.currentTimeMillis()
        return NotificationInfo(
            id = "device_rule_$now",
            title = I18n.deviceStateChangedTitle(),
            content = I18n.deviceStateRuleContent(
                reading.chargingState,
                reading.networkType,
                batteryPercent,
            ),
            subText = "",
            packageName = "com.fnthink.notice",
            appName = I18n.appName(),
            postTime = now,
            time = java.text.SimpleDateFormat(
                "yyyy-MM-dd HH:mm:ss",
                java.util.Locale.getDefault(),
            ).format(java.util.Date(now)),
            type = "device_state",
            deviceName = deviceName,
            chargingState = reading.chargingState,
            networkType = reading.networkType,
            batteryPercent = batteryPercent,
        )
    }

    private fun registerSmsObserver() {
        if (ContextCompat.checkSelfPermission(
                this, android.Manifest.permission.READ_SMS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            Log.i(TAG, "READ_SMS 未授予，跳过短信库兜底监听")
            return
        }
        try {
            val observer = SmsObserver(this)
            contentResolver.registerContentObserver(
                Uri.parse("content://sms"), true, observer
            )
            smsObserver = observer
            observer.markBaseline()
            Log.i(TAG, "短信库兜底监听已注册")
        } catch (e: Exception) {
            Log.w(TAG, "注册短信库兜底监听失败: ${e.message}")
            smsObserver = null
        }
    }

    private fun unregisterSmsObserver() {
        smsObserver?.let {
            try {
                contentResolver.unregisterContentObserver(it)
            } catch (_: Exception) {
            }
            try {
                it.destroy()
            } catch (_: Exception) {
            }
        }
        smsObserver = null
    }

    // —— 监听断线自恢复（锁屏 / Doze / 内存压力下系统可能解绑监听连接）——
    // 断开时间戳：用于重连后补扫断线期间新发布的活跃通知（0 = 无断线发生）
    @Volatile private var disconnectedAt: Long = 0L
    private val mainHandler = Handler(Looper.getMainLooper())
    private var rebindRetry: Runnable? = null

    /**
     * 挂着等补的冷启动下界（P1-3）。0 = 没有欠账。
     *
     * 冷启动 1.5 秒后那次补扫常常跑在监听器还没接上的时候（`activeNotifications` 是
     * null）—— 那一段通知就永远补不回来，因为水位已经跨过去了。现在那种情况下水位
     * **不推进**，把这个下界挂在这里，等 `onListenerConnected` 到了再补一次。
     *
     * ⚠ 它替代了**不能**替代的东西：`disconnectedAt` 记的是"这一次进程里断开过"，
     * 冷启动时它必然是 0（进程都换了），所以原来那条 `recoverMissedNotifications`
     * 在冷启动场景永远不会被触发。这两个标记必须分开。
     */
    @Volatile private var pendingColdStartScan: Long = 0L

    override fun onListenerConnected() {
        super.onListenerConnected()
        handleListenerConnected("system")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        handleListenerDisconnected("system")
    }

    /**
     * 「监听接上了」的全部动作。
     *
     * ⚠ 框架回调与心跳对账（B67，见 [reconcileListenerBinding]）**共用这一份**，不许
     * 各自抄一遍：对账判出 RECOVER 时必须一字不差地走完置位、撤退避、刷新常驻通知
     * 与两个补扫 —— 少一步就等于「界面说恢复了、漏的没补」。
     */
    private fun handleListenerConnected(source: String) {
        isConnected = true
        listenerConnected = true
        touchAlive()
        // 监听真的接上了才认为"在转发"：写心跳并让小部件重绘（幂等，一秒内多次也无害）
        writeLiveness(running = true, sync = false)
        refreshWidgetsQuietly()
        cancelRebindRetry()
        // 恢复连接后立即刷新前台通知，撤掉"监听已断开"警告
        try { refreshForegroundVisibility() } catch (_: Exception) {}
        Log.i(TAG, "Notification listener connected (source=$source)")
        recoverMissedNotifications()
        // P1-3：冷启动那次补扫如果因为"监听器还没接上"没扫成，在这里补上。
        // 它必须排在断线补扫之后（两者用的是两个不同的下界，互不覆盖）。
        recoverPendingColdStartScan()
    }

    /**
     * 「监听断了」的全部动作。与 [handleListenerConnected] 同理：框架回调与心跳对账共用。
     */
    private fun handleListenerDisconnected(source: String) {
        isConnected = false
        listenerConnected = false
        disconnectedAt = System.currentTimeMillis()
        // 监听断开后 onNotificationPosted 不再回调，通知会静默漏读。
        // 走统一显隐入口：通知权限若也已被撤则直接隐藏，否则切换为
        // 「未授予通知读取权限，通知监听已暂停」警告文案，并主动重新请求绑定。
        try { refreshForegroundVisibility() } catch (_: Exception) {}
        Log.i(TAG, "Notification listener disconnected, requesting rebind (source=$source)")
        requestRebindCompat()
    }

    /**
     * 重新请求绑定监听连接，**持续退避直到连上**（P1-2）。
     *
     * 官方文档明确：requestRebind(ComponentName) 是 onListenerDisconnected 之后
     * 唯一安全的恢复调用。但它可能被系统节流或静默忽略 —— 原实现 15 秒后再试
     * 一次就收手，若系统那两次都没答应（国产 ROM 后台限制、权限页还开着、Doze
     * 刚醒），监听器就一直不回来而 `onNotificationPosted` 不再回调 ⇒ 那段通知
     * 静默漏读。现在按 [RebindBackoff] 一直试到 [onListenerConnected] 或服务销毁。
     *
     * 每次尝试都打一行日志（含第几次与间隔），真机上"到底试没试、多久试一次"
     * 才查得出来 —— 这是本条审计的验收要求之一。
     */
    private fun requestRebindCompat() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        requestRebindOnce()
        scheduleRebindRetry(attempt = 0)
    }

    /** 发一次重绑请求。失败只记日志：下一次由退避闹钟再来。 */
    private fun requestRebindOnce() {
        try {
            NotificationListenerService.requestRebind(
                ComponentName(this, NotificationMonitorService::class.java)
            )
        } catch (e: Exception) {
            Log.e(TAG, "requestRebind failed", e)
        }
    }

    /**
     * 排下一次重试。[attempt] 是本轮断连里的第几次重试（0 = 断开后的第一次等待）。
     *
     * ⚠ 先判 `isConnected` 再排：已经连上就什么都不做（否则会留下一个必然空转的 Runnable，
     * 而 `onDestroy` 的 removeCallbacksAndMessages 之前它还可能先跑一次）。
     * ⚠ 这里**不**判 `monitoringEnabled`：监听总开关管的是"要不要转发"，而监听器本身
     * 断开之后即使当前没在转发，也要保持能收（用户随时可能再打开）。
     */
    private fun scheduleRebindRetry(attempt: Int) {
        if (isConnected) return
        rebindRetry?.let { mainHandler.removeCallbacks(it) }
        val delay = RebindBackoff.delayFor(attempt)
        val retry = Runnable {
            if (!isConnected) {
                Log.w(
                    TAG,
                    "Still disconnected after rebind, retrying (attempt ${attempt + 1}, " +
                        "every ${delay}ms)"
                )
                requestRebindOnce()
                scheduleRebindRetry(attempt + 1)
            }
        }
        rebindRetry = retry
        mainHandler.postDelayed(retry, delay)
    }

    private fun cancelRebindRetry() {
        rebindRetry?.let { mainHandler.removeCallbacks(it) }
        rebindRetry = null
    }

    // —— 绑定态对账（B67）——
    // Flyme 12.7 上撤销/恢复通知使用权两个方向都不触发框架回调（真机两条撤销路径都验过：
    // adb cmd notification disallow_listener 与 ROM 设置页手动关闭），所以心跳里主动
    // 现读一次。连续落在「授权在但绑定没起来」上的次数，防抖用，见 ListenerBindingReconciler。
    @Volatile private var reconcileAmbiguousStreak: Int = 0

    /**
     * 现读一次绑定态并与 `listenerConnected` 对账（B67）。
     *
     * 时点两处：60 秒一次的心跳（[heartbeatRunnable]），以及回到前台时由
     * `MainActivity.onResume` 发来的 [ACTION_RECONCILE_LISTENER]。判出 NONE 就直接返回，
     * 不碰盘、不重排任何东西。
     *
     * ⚠ 不判 `monitoringEnabled`：监听总开关管的是「要不要转发」，而绑定本身断了之后
     * 即使当前没在转发也要保持能收（用户随时可能再打开）—— 与 [scheduleRebindRetry] 同规。
     * ⚠ 整体包在 try 里：这一发只是**补**回调的账，抛了不能把服务带崩。
     */
    private fun reconcileListenerBinding(source: String) {
        try {
            val reading = ListenerBindingReconciler.Reading(
                granted = isListenerGrantedNow(),
                // 绑定真的死了时 activeNotifications 会抛或回 null，两种都算「没绑定」
                bound = try {
                    activeNotifications != null
                } catch (_: Exception) {
                    false
                },
            )
            val outcome = ListenerBindingReconciler.judge(
                reading = reading,
                flagConnected = listenerConnected,
                ambiguousStreak = reconcileAmbiguousStreak,
            )
            reconcileAmbiguousStreak = outcome.ambiguousStreak
            when (outcome.verdict) {
                ListenerBindingReconciler.Verdict.NONE -> return
                ListenerBindingReconciler.Verdict.RECOVER ->
                    handleListenerConnected("reconcile:$source")
                ListenerBindingReconciler.Verdict.LOSE ->
                    handleListenerDisconnected("reconcile:$source")
            }
        } catch (e: Exception) {
            Log.w(TAG, "listener binding reconcile failed (source=$source)", e)
        }
    }

    /**
     * 授权此刻还在不在：现读 `Settings.Secure`，不看任何缓存。
     *
     * 口径与 [PermissionOps.isNotificationListenerPermissionGranted] 保持一致（同一份
     * `enabled_notification_listeners` + `contains(packageName)`），**不另立第二套判据**
     * —— 否则权限页说「已开启」而对账说「已撤销」，两处会互相打架。
     */
    private fun isListenerGrantedNow(): Boolean {
        val flat = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return flat.contains(packageName)
    }

    /**
     * 重连补漏：断线期间新发布且仍驻留在通知栏的通知不会触发 onNotificationPosted，
     * 从系统活跃通知快照中按 postTime 过滤出断线之后发布的条目，走同一处理管道补推，
     * 避免静默漏读。常驻通知由 processNotification 内 dedupKey 去重跳过；
     * 断线之前发布的普通通知（postTime < disconnectedAt）不回放，防止重复推送。
     */
    private fun recoverMissedNotifications() {
        val since = disconnectedAt
        if (since <= 0L) return
        disconnectedAt = 0L
        touchAlive()
        scanActiveSince(since, tag = "断线重连补漏")
    }

    /**
     * 补做冷启动那次没扫成的补扫（P1-3）。
     *
     * 触发条件只有 `pendingColdStartScan > 0`：那是 `recoverMissedOnStartup()` 在
     * "需要补扫但拿不到 activeNotifications"时挂下的欠账。与 [recoverMissedNotifications]
     * 的区别是**下界来源不同**：那里是"这一次进程里断开过"，这里是"上一次进程死之前
     * 到现在这一段还没扫过"。
     *
     * 扫完之后**才**推进水位 —— 仍然是 P1-3 那条：没扫成就别跨过去。
     */
    private fun recoverPendingColdStartScan() {
        val since = pendingColdStartScan
        if (since <= 0L) return
        val scanned = scanActiveSince(since, tag = "cold-start rescan (after listener connected)")
        if (!scanned) {
            Log.w(TAG, "cold-start rescan still failed (snapshot unreadable); keeping debt: since=$since")
            return
        }
        pendingColdStartScan = 0L
        val now = System.currentTimeMillis()
        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putLong(PREF_LAST_SCAN, now)
            .putLong(PREF_LAST_ALIVE, now)
            .apply()
        Log.i(TAG, "cold-start rescan done; watermark advanced to $now")
    }

    /**
     * **服务启动补扫**（N9 漏通知修复核心）：覆盖「进程被系统回收 → 系统延迟/未重新绑定
     * 监听器 → 期间 `onNotificationPosted` 事件永久丢失，但通知仍驻留通知栏」的漏读。
     *
     * 原实现只在 `onListenerDisconnected → onListenerConnected` 路径补扫，而进程被回收时
     * 该回调不触发、`disconnectedAt` 随进程消失（重建后为 0）→ 冷启动**永不补扫**。
     *
     * 判定依据（`RecoveryWatermark`）：持久化的服务存活心跳 `PREF_LAST_ALIVE`——
     * - 首次安装（无心跳）→ 不补扫（避免回放通知栏既有历史通知）；
     * - 心跳新鲜（服务未中断）→ 不补扫（事件不会丢）；
     * - 心跳陈旧（中断过）→ 以 `max(心跳, 上次补扫水位)` 为下界补扫，双水位防重复回放。
     */
    private fun recoverMissedOnStartup() {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val lastAlive = prefs.getLong(PREF_LAST_ALIVE, 0L)
        val lastScan = prefs.getLong(PREF_LAST_SCAN, 0L)
        val since = RecoveryWatermark.scanSinceOrNull(lastAlive, lastScan, now)
        if (since == null) {
            // 不需要补扫：水位照常推进（这一段本来就没漏，不推进下次启动会重算同一段）
            prefs.edit()
                .putLong(PREF_LAST_SCAN, now)
                .putLong(PREF_LAST_ALIVE, now)
                .apply()
            Log.d(TAG, "启动补扫跳过（首次安装或服务未中断）")
            return
        }
        touchAlive()
        val scanned = scanActiveSince(since, tag = "启动补扫")
        // P1-3：只有**真的扫完**才推进水位。没拿到 activeNotifications（监听器尚未接上）
        // 时把这一段挂成 pending，等 onListenerConnected 再补一次 —— 否则那一段通知
        // 会因为"水位已经跨过去、而扫描静默 return"永远补不回来。
        val settle = RecoveryWatermark.settleStartupScan(since, scanned)
        if (settle.advanceWatermark) {
            prefs.edit()
                .putLong(PREF_LAST_SCAN, now)
                .putLong(PREF_LAST_ALIVE, now)
                .apply()
        } else {
            pendingColdStartScan = settle.pendingSince ?: since
            Log.w(
                TAG,
                "startup rescan could not read active notifications (listener not " +
                    "connected yet); watermark NOT advanced, will rescan once connected: " +
                    "since=$pendingColdStartScan"
            )
        }
    }

    /**
     * 「这一轮冷启动补扫真的扫完了」（P1-3）。
     *
     * 返回 false 的那一半（`activeNotifications` 还是 null）必须让调用方**别推进水位**，
     * 否则那一段通知就永远补不回来。返回 true 也包括"快照读得到但里面没有要补的条"——
     * 那是"扫过了、确实没有"，与"没扫成"是两件事。
     */
    private fun scanActiveSince(since: Long, tag: String): Boolean {
        try {
            val active = activeNotifications ?: return false
            val missed = active.filter { it.postTime >= since }
            if (missed.isEmpty()) return true
            Log.i(TAG, "$tag: ${missed.size} notification(s) (postTime >= $since)")
            for (sbn in missed) {
                dispatchPosted(sbn)
            }
            return true
        } catch (e: Exception) {
            Log.e(TAG, "$tag 失败", e)
            return false
        }
    }

    /** 服务存活心跳：持久化到 prefs，供冷启动补扫判定「服务中断时长 */
    @Volatile
    private var lastAliveWritten: Long = 0L

    private fun touchAlive() {
        try {
            val now = System.currentTimeMillis()
            // 心跳的语义是「只有落盘才能判定服务是否中断过」（见补扫注释）：apply() 在
            // 进程被强杀时可能整笔丢失 → 冷启动读到陈旧心跳 → 补扫 → 重复推送。
            // 但逐条 commit() 会把同步磁盘 IO 压在通知风暴的主线程上。折中：节流到
            // 30 秒一次 commit()（本方法只在主线程回调里被调用，无并发）。
            if (now - lastAliveWritten < 30_000L) return
            lastAliveWritten = now
            getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putLong(PREF_LAST_ALIVE, now)
                .commit()
        } catch (_: Exception) {}
    }

    // ── 桌面小部件的存活证据 ─────────────────────────────────────
    // 只信落盘的东西：小部件很可能跑在一个被广播冷启动的进程里，那时内存字段是默认值。
    @Volatile private var lastHeartbeatWritten: Long = 0L
    private val heartbeatRunnable = object : Runnable {
        override fun run() {
            touchHeartbeat()
            // B67：同一拍顺手对账监听绑定态 —— 框架回调在 Flyme 上两个方向都不触发，
            // 这一拍是常驻通知 / 重绑 / 补扫跟上「授权被撤」的常驻时机。不新增定时器。
            reconcileListenerBinding("heartbeat")
            mainHandler.postDelayed(this, WidgetLiveness.HEARTBEAT_INTERVAL_MS)
        }
    }

    /**
     * 心跳写盘。同步 `commit()` 但**只在生命周期点**（启动/连接/销毁/划任务）调用，
     * 节拍版走 IO 协程 —— 热路径上的同步磁盘 IO 本仓库付过 ANR 的学费。
     */
    private fun writeLiveness(running: Boolean, sync: Boolean) {
        val now = System.currentTimeMillis()
        lastHeartbeatWritten = now
        val write = Runnable {
            try {
                // KTX 的 edit(commit = true)：链式 .edit().putX().commit() 会被 lint 记 UseKtx 新账
                getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit(commit = true) {
                    putBoolean(PREF_SERVICE_RUNNING, running)
                    putLong(PREF_HEARTBEAT_AT, now)
                }
            } catch (_: Exception) {}
        }
        if (sync) {
            write.run()
        } else {
            serviceScope.launch { write.run() }
        }
    }

    /** 节拍心跳：不改变 running 标记，只刷新时间戳。 */
    private fun touchHeartbeat() {
        val now = System.currentTimeMillis()
        if (now - lastHeartbeatWritten < WidgetLiveness.HEARTBEAT_INTERVAL_MS / 2) return
        writeLiveness(running = true, sync = false)
    }

    /** 状态可能变了 → 让已存在的小部件重绘（没有小部件时零开销）。 */
    private fun refreshWidgetsQuietly() {
        try {
            PushToggleWidgetProvider.updateAllWidgetsIfExists(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "widget refresh failed: ${e.message}")
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent != null) {
            when (intent.action) {
                ACTION_UPDATE_CONFIG -> {
                    DiagLog.w(TAG, "Config update received")
                    loadConfig()
                }
                ACTION_SET_MONITORING -> {
                    val enabled = intent.getBooleanExtra(EXTRA_MONITORING_ENABLED, true)
                    monitoringEnabled = enabled
                    Log.i(TAG, "Monitoring set to $enabled")
                    applyMonitoringState()
                }
                ACTION_REFRESH_FOREGROUND -> {
                    // 推送启停状态变更后刷新前台通知（按钮文案 / 状态文案）
                    Log.d(TAG, "Refresh foreground notification (push toggle)")
                    updateForegroundNotification()
                }
                ACTION_RECONCILE_LISTENER -> {
                    // B67：回到前台时现读一次绑定态（判据与动作见 reconcileListenerBinding）
                    reconcileListenerBinding("resume")
                }
                ACTION_PUSH_RECORD_NOW -> {
                    // 历史记录"现在推送"：手动补推单条记录（忽略暂停开关），范围由 Dart 给定
                    val data = intent.getStringExtra(EXTRA_RECORD_DATA)
                    if (!data.isNullOrEmpty()) {
                        pushRecordNow(data, intent.getStringArrayListExtra(EXTRA_REPUSH_SLUGS))
                    }
                }
            }
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? {
        return super.onBind(intent)
    }

    // 把"1 秒后重启自己"排给 AlarmManager（T185 第三步）。
    //
    // 只在监听开着时排：用户已经关掉监听就让它安静地停，不要再把人叫起来。
    // `getForegroundService`（API 26+）而不是 `getService`：Android 12+ 从后台起
    // 普通服务会被直接拒，而起前台服务是被允许的那一档（电池优化豁免下）。
    private fun scheduleSelfRestart() {
        if (!monitoringEnabled) return
        try {
            val intent = Intent(this, NotificationMonitorService::class.java)
            val flags = PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE
            val pending = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                PendingIntent.getForegroundService(
                    this,
                    SELF_RESTART_REQUEST_CODE,
                    intent,
                    flags,
                )
            } else {
                PendingIntent.getService(this, SELF_RESTART_REQUEST_CODE, intent, flags)
            }
            val alarmManager = getSystemService(ALARM_SERVICE) as? AlarmManager ?: return
            alarmManager.set(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + SELF_RESTART_DELAY_MS,
                pending,
            )
            Log.i(TAG, "Self-restart scheduled in ${SELF_RESTART_DELAY_MS}ms")
        } catch (e: Exception) {
            // 失败只留日志：这是兜底链，主路（START_STICKY / 系统重新绑定监听器）还在。
            Log.w(TAG, "Self-restart scheduling failed", e)
        }
    }

    /**
     * T197 片1：解锁/亮屏/网络恢复 ⇒ 让 [FnthinkPresenceWorker] 去跑一轮。
     *
     * 只做"触发"：不在这里拼 poll、不自己算节奏。开关与 5 秒节流都在
     * [FnthinkPresenceWake] 一处，服务这一层只负责注册与注销系统监听。
     */
    private fun startFnthinkWakeTriggers() {
        if (fnthinkScreenReceiver == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    val action = intent?.action ?: return
                    when (action) {
                        Intent.ACTION_SCREEN_OFF -> {
                            FnthinkScreenLock.onScreenOff(
                                this@NotificationMonitorService,
                            )
                        }
                        Intent.ACTION_SCREEN_ON,
                        Intent.ACTION_USER_PRESENT,
                        -> {
                            FnthinkScreenLock.onScreenOn(
                                this@NotificationMonitorService,
                            )
                            FnthinkPresenceWake.enqueueRound(
                                this@NotificationMonitorService,
                                "screen",
                            )
                            // T239：同一份屏上事件再喂给失败队列重放（E2 实证：解锁/亮屏
                            // 原本不在 RetryQueue 的触发面里，长锁屏后排队的推送无人叫醒）
                            RetryQueueWake.wake(action)
                        }
                    }
                }
            }
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    registerReceiver(receiver, filter)
                }
                fnthinkScreenReceiver = receiver
            } catch (e: Exception) {
                Log.w(TAG, "Fnthink screen trigger registration failed", e)
            }
        }
        if (fnthinkNetworkCallback == null) {
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    FnthinkPresenceWake.enqueueRound(
                        this@NotificationMonitorService,
                        "network",
                    )
                }
            }
            try {
                getSystemService(ConnectivityManager::class.java)
                    ?.registerDefaultNetworkCallback(callback)
                fnthinkNetworkCallback = callback
            } catch (e: Exception) {
                Log.w(TAG, "Fnthink network trigger registration failed", e)
            }
        }
    }

    private fun stopFnthinkWakeTriggers() {
        fnthinkScreenReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {}
        }
        fnthinkScreenReceiver = null
        fnthinkNetworkCallback?.let {
            try {
                getSystemService(ConnectivityManager::class.java)
                    ?.unregisterNetworkCallback(it)
            } catch (_: Exception) {}
        }
        fnthinkNetworkCallback = null
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
        // T185 第三步：被系统收走时也补一条自愈链（用户关掉监听时不排 —— 见上）。
        if (monitoringEnabled) scheduleSelfRestart()
        // 服务走了就不该再持锁：START_STICKY 重建时会由 onCreate 的 restore 重新拿。
        FnthinkLiveMode.release()
        batteryChangedReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {}
        }
        delayedPushReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {}
        }
        // 聚合到点接收器同样必须注销：只注册不注销会让系统持有本 Service 引用
        // （连带 MergePushManager / NotificationProcessor / Handler）直到进程结束。
        mergePushReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {}
        }
        mergePushReceiver = null
        delayedPushReceiver = null
        batteryMonitor.stopPolling()
        cancelRebindRetry()
        mainHandler.removeCallbacksAndMessages(null)
        cancelBatteryAlarm()
        webhookSender.destroy()
        appChannelSender.destroy()
        unregisterSmsObserver()
        // T24：两个触发源监听必须撤 —— 系统持有回调对象就等于持有整个 Service
        // （连带 NotificationProcessor / Handler），"只注册不注销"这条本仓库已付过学费。
        stopDeviceStateWatchers()
        RetryQueue.stopWatching()
        FnthinkScreenLock.release()
        FnthinkServiceEngine.stop()
        stopFnthinkWakeTriggers()
        // 小部件存活证据：进程还在的最后一刻把"我停了"写下去并重绘 —— 这是划掉应用后
        // 能**立刻**变灰的唯一时机（serviceScope 已 cancel，故走同步 commit）。
        try {
            writeLiveness(running = false, sync = true)
        } catch (_: Exception) {}
        try {
            PushToggleWidgetProvider.updateAllWidgetsIfExists(applicationContext)
        } catch (_: Exception) {}
        serviceScope.cancel()
        // v1.59：服务销毁时显式撤掉常驻通知（场景「进程终止不得残留」）。
        // 系统在服务销毁时会自动移除 FGS 通知，此处显式 cancel 双保险，
        // 覆盖厂商 ROM 上 stopForeground 被延迟/吞掉的极端情况。
        try {
            stopForegroundCompat()
        } catch (_: Exception) {}
        notificationManager.cancel(FOREGROUND_ID)
        Log.i(TAG, "Service destroyed")
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        super.onNotificationPosted(sbn)
        // N9：存活心跳（持久化）——供冷启动补扫判定「服务中断时长」
        touchAlive()
        dispatchPosted(sbn)
    }

    // 单条通知完整处理管道：提取 → 过滤 → 规则决策 → 分发
    // （onNotificationPosted 与重连补漏 recoverMissedNotifications 共用）
    private fun dispatchPosted(sbn: StatusBarNotification) {
        // 旁路门铃：匹配就触发一轮叫醒并吞掉，不进转发 / 过滤 / 规则 / 历史任何一路；
        // 必须放在 monitoringEnabled 之前——关转发不代表关幻念收件，门铃与转发开关独立。
        if (FnthinkDoorbell.handle(this, sbn)) return
        if (!monitoringEnabled) return
        // 1.9 亮屏不转发：只在「解锁且亮屏」时不转发普通通知（锁屏亮屏不算亮屏，
        // 判据见 NotificationScreenGate）；仍须提取并写入历史，由历史标成「未推送 · 亮屏」，
        // 不再在入口早退导致历史里完全看不到这条（维护者 2026-12-19 修正口径）。
        // 来电/短信独立广播链路不走这里；短信的通知栏兜底第三链路与来电缺权限时的
        // 通知回落仍会进 dispatchPosted，按唯一分类器豁免亮屏闸门，继续遵守原
        // 「仅转发电话与短信」与短信监听口径。
        val screenSkipped = NotificationScreenGate.shouldSkipNotification(
            ForwardingPrefs.unlockedScreenNoForward(this),
            this,
        ) && !notificationProcessor.isCallOrSmsNotification(sbn)
        Log.d(TAG, "Notification posted: ${sbn.packageName}")

        // PackageManager 查询、多轮包名反查、历史缓存全量 JSON 读与 commit() 同步写盘
        // 均为重活，通知风暴下在主线程执行是 NotificationListenerService 的典型 ANR 隐患。
        // 全部下沉到 IO 协程（serviceScope 在 onDestroy 时 cancel，随服务销毁而停止）。
        serviceScope.launch {
            try {
                // P2-5：提取阶段（processNotification）异常**不再等于这条通知消失**。
                // 这里只兜提取这一段：此时过滤/规则都还没跑，拿 sbn 原文降级分发是
                // 安全的（没有绕过用户设置）。下游阶段抛异常仍走外层 catch 的占位历史
                // —— 那时规则/过滤状态未知，宁可不推也不越过用户。
                val rawInfo = try {
                    notificationProcessor.processNotification(sbn)
                } catch (e: Exception) {
                    Log.e(TAG, "Error extracting notification", e)
                    if (screenSkipped) {
                        // 亮屏时不转发但仍要留痕：能读多少算多少，落「未推送 · 亮屏」。
                        val degraded = buildDegradedInfo(sbn)
                        if (degraded != null) {
                            recordScreenOnNotForwarded(degraded)
                        } else {
                            recordScreenOnPlaceholder(sbn)
                        }
                    } else {
                        dispatchDegradedFallback(sbn)
                    }
                    return@launch
                }
                if (rawInfo != null) {
                    val config = cachedConfig ?: ConfigSnapshot()
                    rawInfo.deviceName = config.deviceName

                    val filterResult = notificationProcessor.filter(
                        rawInfo.packageName,
                        rawInfo.title,
                        rawInfo.content,
                        rawInfo.subText,
                        config.whitelistKeywords,
                        config.enabledPackages,
                        config.blacklistKeywords,
                        config.appFilterMode
                    )
                    if (!filterResult.allowed) {
                        // 被过滤（黑名单/应用过滤）的也写入历史，送达状态=失败+原因。
                        // 之前静默丢弃会让用户以为"通知没读到"。
                        // 隐私：不记录通知标题与命中关键词（可能含验证码/余额等敏感内容）
                        Log.d(TAG, "Notification filtered out (${filterResult.source.name}): ${rawInfo.appName}")
                        webhookSender.sendBroadcast(
                            rawInfo,
                            suppressSendReason = filterResult.blockReason(),
                        )
                        DeliveryNotifier.notify(
                            this@NotificationMonitorService,
                            rawInfo.id,
                            "FILTER",
                            WebhookResponseParser.ParseResult(
                                WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                                0, filterResult.blockReason(), false
                            )
                        )
                    } else if (screenSkipped) {
                        // 已通过过滤、但因解锁亮屏不转发：读到了也要进历史，
                        // 各启用通道落「未推送」，原因写「亮屏」。
                        recordScreenOnNotForwarded(rawInfo)
                        Log.d(TAG, "Notification recorded as not pushed: screen unlocked and on")
                    } else {
                        // 白名单命中：标题加备注标签，推送与历史均可见
                        val info = filterResult.whitelistTag()?.let { tag ->
                            rawInfo.copy(title = "$tag${rawInfo.title}")
                        } ?: rawInfo
                        // 规则引擎决策：立即推送 / 延迟推送 / 仅记录 / 静默忽略
                        val decision = RuleEngine.decide(info, config.rulesJson)
                        // 白名单通知触发远程执行那一路（契约 sources.L1 的第二条来源）。
                        // ⚠ 放在**规则引擎之后**：Block 是用户明说"这条别动"，
                        //   而远程执行是这条通知的副作用，不该比推送走得更远 ——
                        //   顺序反过来就等于"规则拦得住推送、拦不住动手"。
                        // ⚠ 只判 filterResult.source，不看 whitelistTag()：那只是给标题加了个
                        //   备注标签，读它等于"标题里有没有『[白名单]』三个字"。
                        if (decision !is RuleEngine.Decision.Block &&
                            filterResult.source == FilterSource.WHITELIST &&
                            LocalRemoteCommandInbox.offer(
                                info.content,
                                info.packageName,
                            )
                        ) {
                            DiagLog.w(TAG, "Local remote command offered from ${info.appName}")
                        }
                        applyRuleDecision(info, decision)
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error processing notification", e)
                // 下游阶段（过滤/规则/分发）抛异常：规则/过滤状态未知，不拿原文重推
                // （那等于绕过用户设置），只写一条明确的占位历史。
                recordFailurePlaceholder(sbn, I18n.processFailedBody())
            }
        }
    }

    /**
     * 提取阶段异常的降级分发（P2-5）。
     *
     * 只从 `sbn` 直接可得的字段取原文（不再调 PackageManager / RuleEngine：
     * 引发异常的可能正是它们）。拿到原文就以「【降级】+原标题 / 原正文」走正常
     * 扇出 —— 过滤与规则**没跑过**是已知代价，用标题前缀说清楚；
     * 连原文都读不到则写占位历史，并在送达原因里写"未取到原文正文"。
     */
    private fun dispatchDegradedFallback(sbn: StatusBarNotification) {
        val info = buildDegradedInfo(sbn)
        if (info == null) {
            Log.w(TAG, "Degraded dispatch: original text unreadable; placeholder history only")
            recordFailurePlaceholder(sbn, I18n.processDegradedNoContent())
            return
        }
        try {
            dispatchToChannels(info)
            Log.d(TAG, "Degraded dispatch: forwarded original text (package ${sbn.packageName})")
        } catch (e: Exception) {
            Log.e(TAG, "Degraded dispatch failed", e)
            recordFailurePlaceholder(sbn, I18n.processFailedBody())
        }
    }

    /** 从 sbn 的可读字段拼一条降级 NotificationInfo；标题与正文都没有则返回 null。 */
    private fun buildDegradedInfo(sbn: StatusBarNotification): NotificationInfo? {
        val notification = sbn.notification ?: return null
        val extras = notification.extras
        val rawTitle = extras.getCharSequence(android.app.Notification.EXTRA_TITLE)
            ?.toString()?.trim().orEmpty()
        val textLines = extras.getCharSequenceArray(android.app.Notification.EXTRA_TEXT_LINES)
            ?.joinToString("\n") { it.toString() }?.trim().orEmpty()
        val rawBody = sequenceOf(
            extras.getCharSequence(android.app.Notification.EXTRA_BIG_TEXT),
            extras.getCharSequence(android.app.Notification.EXTRA_TEXT),
            textLines,
            extras.getCharSequence(android.app.Notification.EXTRA_SUMMARY_TEXT),
            notification.tickerText,
            extras.getCharSequence(android.app.Notification.EXTRA_SUB_TEXT),
        ).mapNotNull { it?.toString()?.trim() }
            .firstOrNull { it.isNotEmpty() }
            .orEmpty()
        if (rawTitle.isEmpty() && rawBody.isEmpty()) return null

        val now = System.currentTimeMillis()
        return NotificationInfo(
            id = "${sbn.packageName}:${sbn.tag}:${sbn.id}:$now",
            // 前缀让"降级"在微信/邮件/历史三个面都可见；没有标题时用包名占位，
            // 也不让正文单独出现而失去归属。
            title = I18n.processDegradedPrefix() + rawTitle.ifEmpty { sbn.packageName },
            content = rawBody.ifEmpty { I18n.processDegradedNoContent() },
            subText = "",
            packageName = sbn.packageName ?: "",
            appName = sbn.packageName ?: "",
            postTime = sbn.postTime,
            time = formatNotificationTime(sbn.postTime),
            type = "notification",
            deviceName = PrefsHelper.deviceName,
            // T189：降级占位的正文是提示语，但**那条通知本身仍驻留在栏里** ——
            // 用户看到「内容已隐藏」也可能想回一句，键照带。
            sbnKey = sbn.key,
        )
    }

    /**
     * 亮屏闸门留痕：通知已读到，但不交给任何发送器，历史各启用通道直接落
     * `intercepted`（界面文案「未推送」）+ 原因「亮屏」。
     *
     * 与过滤拦截/按规则仅记录复用同一条「拦截伪通道」语义：`suppressSendReason`
     * 让 Dart 入库即写终态（不等回传，避免停在「发送中」），FILTER 回传兜底同步
     * 已入库记录；两者原因必须一致，否则两条路径会写出不同的理由。
     */
    private fun recordScreenOnNotForwarded(info: NotificationInfo) {
        val reason = I18n.screenOnNotForwardedReason()
        webhookSender.sendBroadcast(
            info,
            suppressSendReason = reason,
        )
        DeliveryNotifier.notify(
            this@NotificationMonitorService,
            info.id,
            "FILTER",
            WebhookResponseParser.ParseResult(
                WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                0,
                reason,
                false,
            ),
        )
    }

    /**
     * 亮屏且提取失败、连降级原文也读不到时的占位历史：只留「未推送 · 亮屏」，
     * 不伪造通知正文；与 [recordFailurePlaceholder] 分离，避免把亮屏留痕误当成
     * 提取异常兜底（P2-5 要求正常情况下必须降级分发原文）。
     */
    private fun recordScreenOnPlaceholder(sbn: StatusBarNotification) {
        val now = System.currentTimeMillis()
        val info = NotificationInfo(
            id = "${sbn.packageName}:${sbn.tag}:${sbn.id}:$now",
            title = I18n.processFailedTitle(),
            content = I18n.processFailedBody(),
            subText = "",
            packageName = sbn.packageName ?: "",
            appName = sbn.packageName ?: "",
            postTime = sbn.postTime,
            time = formatNotificationTime(sbn.postTime),
            type = "notification",
            deviceName = PrefsHelper.deviceName,
        )
        recordScreenOnNotForwarded(info)
    }

    /** 处理失败占位历史：不含通知内容、不含异常细节（与日志脱敏同规）。 */
    private fun recordFailurePlaceholder(sbn: StatusBarNotification, reason: String) {
        try {
            val now = System.currentTimeMillis()
            val info = NotificationInfo(
                id = "${sbn.packageName}:${sbn.tag}:${sbn.id}:$now",
                title = I18n.processFailedTitle(),
                content = I18n.processFailedBody(),
                subText = "",
                packageName = sbn.packageName ?: "",
                appName = sbn.packageName ?: "",
                postTime = sbn.postTime,
                time = formatNotificationTime(sbn.postTime),
                type = "notification",
                deviceName = PrefsHelper.deviceName,
            )
            webhookSender.sendBroadcast(
                info,
                suppressSendReason = reason,
            )
            // 这条历史没有任何发送器会碰它；不打这一发就会永远停在「发送中」。
            // 用拦截伪通道 + 原因，把"为什么没发出去/原文在不在"写进送达列。
            DeliveryNotifier.notify(
                this@NotificationMonitorService,
                info.id,
                "FILTER",
                WebhookResponseParser.ParseResult(
                    WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                    0,
                    reason,
                    false,
                ),
            )
        } catch (e: Exception) {
            Log.e(TAG, "降级历史记录也失败", e)
        }
    }

    /** 历史里与处理器同格式的时间串（yyyy-MM-dd HH:mm:ss）。 */
    private fun formatNotificationTime(postTime: Long): String =
        java.text.SimpleDateFormat(
            "yyyy-MM-dd HH:mm:ss",
            java.util.Locale.getDefault(),
        ).format(java.util.Date(postTime))

    /**
     * T186 片1：规则决策的**唯一执行体**。
     *
     * 抽出来不是为整洁，而是因为设备态翻转路径要在「没有通知到达」时走**同一套动作语义**
     * （Block／Record／Delay／Merge／Push 的每一种副作用）。两条路径各写一份的话，
     * 「规则拦得住通知、拦不住状态触发」这类分叉迟早出现。
     */
    private fun applyRuleDecision(info: NotificationInfo, decision: RuleEngine.Decision) {
        when (decision) {
            RuleEngine.Decision.Block -> {
                Log.d(TAG, "Notification blocked by rule: ${info.appName}")
            }
            RuleEngine.Decision.Record -> {
                webhookSender.sendBroadcast(
                    info,
                    suppressSendReason = I18n.ruleRecordOnlyReason(),
                )
                // T150 片2（维护者 2026-10-12 第 6 条）：这一档**没有任何发送器会碰它**，
                // 于是那条历史的送达列全部停在初值 `pending` ⇒ 界面替本机说「发送中」。
                // 补一发拦截伪通道（与"被黑名单/应用过滤拦下"答的是同一个问题：
                // 这条怎么没出去），落的是 `intercepted` + 那句理由。
                // ⚠ 不许改成"静默 return"或写 `success`：前者是那三颗字的病根，
                //    后者替本机说"发出去了"—— 比"发送中"更坏。
                DeliveryNotifier.notify(
                    this@NotificationMonitorService,
                    info.id,
                    "FILTER",
                    WebhookResponseParser.ParseResult(
                        WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                        0,
                        I18n.ruleRecordOnlyReason(),
                        false,
                    ),
                )
                Log.d(TAG, "Notification recorded only: ${info.appName}")
            }
            is RuleEngine.Decision.Delay -> {
                // 立即写入历史（pending 状态），到点后补推 webhook。
                // 同一 fireAt 的延迟推送在历史里是同一批（T147② 组行）。
                webhookSender.sendBroadcast(
                    info,
                    "delay:${decision.fireAt}",
                    "delay",
                )
                // T150 片2：上限挤出来的那几条**不是垃圾**，它们同样是"还没发的通知"。
                // 旧写法在写盘时把它们筛掉（静默丢），于是那一行永远停在「发送中」；
                // 现在交回这里，走与到点同一条推送路径（回执会自己把它推离 pending）。
                for (spilled in delayedPushManager.enqueue(info, decision.fireAt)) {
                    dispatchToChannels(spilled, alsoBroadcastRecord = false)
                }
                DiagLog.w(TAG, "Notification delayed push at ${decision.fireAt}: ${info.appName}")
            }
            is RuleEngine.Decision.Merge -> {
                // P2 聚合推送：成员先各自记录历史（独立可见），窗口结束时
                // 由 MergePushManager 合并为一条聚合推送；成员的送达结果
                // 到点以 MERGE 伪通道补标（见 MergePushManager 风险标注 3）
                // append 返回「需立即推送的组」（队列超限移出的最旧组 /
                // F3 达到 maxItems 提前触发的当前组），需在**锁外**推送。
                // 不能在 MergePushManager 内部自行推送：那里处于 @Synchronized
                // 临界区且是每条通知的热路径，网络 IO 会长时间占用对象锁
                // （阻塞前台通知刷新）并有跨线程死锁风险。
                val appendResult = mergePushManager.append(
                    info,
                    decision.windowMs,
                    decision.maxItems,
                    decision.groupByTitle,
                )
                // ⚠ 必须 append 之后才广播：组 id 由 append 决定（新开窗还是并入
                //   已有组）。广播在 flush 之前，成员行先落历史，聚合推送再发。
                webhookSender.sendBroadcast(
                    info,
                    appendResult.memberGroupId,
                    "merge",
                )
                for (group in appendResult.toFlush) {
                    flushMergedGroup(group)
                }
                // T150 片2：被摘出聚合的那条成员**不会随聚合发出去**，所以它也有一个
                // 送达说法要拿 —— 旧写法让它带着初值 `pending` 留在历史里，界面上
                // 一直说「发送中」。报 failed 而不是 intercepted：这不是"规则说不发"，
                // 用户仍该能手动补这一条（intercepted 会被重推资格筛掉，等于替他把门关死）。
                for (member in appendResult.droppedMembers) {
                    DeliveryNotifier.notify(
                        this@NotificationMonitorService,
                        member.id,
                        "MERGE",
                        WebhookResponseParser.ParseResult(
                            WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                            0,
                            I18n.mergeMemberDroppedReason(),
                            false,
                        ),
                    )
                    DiagLog.w(TAG, "聚合成员被摘出，已回传未送达: ${member.appName}")
                }
                scheduleMergeSweep()
                updateForegroundNotification()
                DiagLog.w(TAG, "Notification merged (window ${decision.windowMs}ms): ${info.appName}")
            }
            RuleEngine.Decision.Push -> {
                dispatchToChannels(info)
                updateForegroundNotification()
                DiagLog.w(TAG, "Notification sent: ${info.appName}")
            }
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        super.onNotificationRemoved(sbn)
        notificationProcessor.removeNotification(sbn)
        Log.d(TAG, "Notification removed: ${sbn.packageName}")
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        // 用户划掉最近任务：系统可能回收进程。START_STICKY 会重启服务但延迟不确定；
        // 主动排程 1 秒后拉起，减小「监听 + 前台服务」的空窗期（漏通知窗口）。
        // T185 第三步：与 onDestroy 共用同一条自愈链（新请求码 3202、API 26+ 走前台服务）。
        try {
            // 划掉任务 = UI isolate 已经交班：先让服务引擎立刻拿到收货权，
            // 再走自愈链。旧实现要等 UI 心跳过期（最多 30 秒）才接管。
            FnthinkServiceEngine.setUiReceiveActive(false)
            val wanted =
                configManager.getFnthinkChannelConfigs().isNotEmpty() ||
                    FnthinkPresenceAlarm(this).receiveEnabled()
            FnthinkServiceEngine.ensure(applicationContext, wanted)
            scheduleSelfRestart()
            // 划掉任务：先按"已停止"落盘并重绘小部件，让用户立刻看到真实状态；
            // 若 1s 后服务真的被拉起，onCreate 会把它翻回「推送中」—— 反馈跟着事实走，不粉饰。
            writeLiveness(running = false, sync = true)
            refreshWidgetsQuietly()
            Log.i(TAG, "Task removed: service restart scheduled in 1s")
        } catch (e: Exception) {
            Log.w(TAG, "onTaskRemoved: restart scheduling failed", e)
        }
    }

    private fun loadConfig() {
        val loadedDeviceName = configManager.getDeviceName()
        deviceName = loadedDeviceName
        batteryMonitor.setDeviceName(loadedDeviceName)
        webhookSender.setDeviceName(loadedDeviceName)

        // 加载完整通道配置（含 secret 与 type，启用签名与送达校验）
        val loadedConfigs = configManager.getWebhookChannelConfigs()
        webhookUrls = loadedConfigs.map { it.url }
        webhookSender.updateChannelConfigs(loadedConfigs)

        // 自建应用通道（应用通道体系，与 webhook 并行推送）
        val loadedAppConfigs = configManager.getAppChannelConfigs()
        appChannelSender.updateConfigs(loadedAppConfigs)

        batteryMonitor.setEnabled(configManager.getBatteryNotifyEnabled())
        batteryMonitor.updateRules(configManager.getBatteryRules())
        batteryMonitor.setTemperatureEnabled(configManager.getTemperatureNotifyEnabled())
        batteryMonitor.updateTemperatureRules(configManager.getTemperatureRules())
        // T24：亮度/网络规则与族开关（同一族镜像键）
        batteryMonitor.setDeviceStateEnabled(configManager.getDeviceStateNotifyEnabled())
        batteryMonitor.updateDeviceStateRules(configManager.getDeviceStateRules())

        cachedConfig = ConfigSnapshot()
        // T186 片1：配置变更后重新立设备态基准（规则新增时不许把"当前状态"当成一次翻转）
        primeDeviceStateRuleBaseline()
        // 服务重启后恢复未到期的延迟推送闹钟（进程被杀 → START_STICKY 重建场景）
        delayedPushManager.rescheduleAll()
        // 聚合组恢复：过期组不丢弃（与延迟队列不同），重排闹钟尽快补推
        mergePushManager.rescheduleAll()
        // 进程内准点器：服务活着时不必等系统闹钟
        scheduleMergeSweep()

        Log.d(TAG, "Config loaded: ${loadedConfigs.size} webhook channels (signed)")
    }

    private fun readMonitoringEnabled(): Boolean {
        return try {
            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            // 缺失兜底取 true：服务已存活说明用户在用，宁可多推也不静默停推。
            // 首页状态查询的兜底不同（按监听器实际绑定态），见 MainActivity.isMonitoringEnabled
            prefs.getBoolean(PREF_MONITORING_ENABLED, true)
        } catch (e: Exception) {
            true
        }
    }

    /** Dart 写的那份幻念收件总开关（`flutter.fnthink.receive_enabled`）。读不到按关。 */
    private fun fnthinkReceiveEnabled(): Boolean = try {
        FnthinkPresenceAlarm(this).receiveEnabled()
    } catch (_: Exception) {
        false
    }

    /**
     * 前台身份的需求：通知监听**或**幻念收件任一开着。
     *
     * 两个功能共用这一颗服务与同一条常驻通知，不各自再起一条。收件也要前台身份，是因为
     * ROM（实测 MIUI Greeze，日志 `reason: UidFrozen`）会冻结后台 UID：冻结期间 SSE 字节
     * 读不到、门铃不响，只剩 300s 兜底闹钟 ⇒ 最长 5 分钟延迟。前台服务是系统不冻结的那一档。
     */
    private fun foregroundWanted(): Boolean {
        return monitoringEnabled || fnthinkReceiveEnabled()
    }

    private fun applyMonitoringState() {
        if (monitoringEnabled) {
            startForegroundService()
            if (batteryChangedReceiver == null) {
                startBatteryMonitoring()
            }
            // ⚠ 必须是 setMonitoringActive 而不是 syncPolling：后者只看"规则/族开关"，
            //   `loadConfig()` 那批 update/set 会把它在监听关掉之后重新拉起来（见
            //   BatteryMonitor.syncPolling 的注释）。这一枚是轮询的第四个准入条件。
            batteryMonitor.setMonitoringActive(true)
            writeLiveness(running = true, sync = true)
            refreshWidgetsQuietly()
            Log.i(TAG, "Monitoring enabled")
        } else {
            batteryMonitor.setMonitoringActive(false)
            cancelBatteryAlarm()
            batteryChangedReceiver?.let {
                try {
                    unregisterReceiver(it)
                } catch (_: Exception) {}
            }
            batteryChangedReceiver = null
            // 监听停了，但前台身份还要看幻念收件：两者共用同一条通知。走统一显隐入口，
            // 文案会从"正在监听…"换成"幻念收件运行中"；两个都关才撤通知。
            refreshForegroundVisibility()
            refreshWidgetsQuietly()
            Log.i(TAG, "Monitoring disabled")
        }
    }

    /**
     * 自己那条常驻通知还在不在（用户划掉、系统清理都会让它不在）。
     *
     * Android 13+ 允许用户划掉前台服务通知，而服务仍留在前台 —— 补回机制靠这一枚判断。
     * 读不到 `activeNotifications`（个别 ROM 会抛）时按"在"处理：宁可漏补一次，
     * 不要每 30 秒把通知重新贴一遍。
     */
    private fun hasForegroundNotification(): Boolean = try {
        notificationManager.activeNotifications.any { it.id == FOREGROUND_ID }
    } catch (_: Exception) {
        true
    }

    /**
     * 常驻通知显隐与内容的统一决策入口（v1.59，场景 5 权限缺失处理）：
     *
     * 1. 通知权限（POST_NOTIFICATIONS）未授予 → 直接隐藏（cancel，含清理权限被撤
     *    前显示过的残留；此后 startForeground 仍会调用以满足 5s 约束，但系统不会
     *    展示任何通知，且此处会继续 cancel 防残留）。
     * 2. 已授予 → 按 [foregroundWanted]（监听或幻念收件任一开着）显示或隐藏；
     *    内容文案由 buildForegroundNotification 依监听状态 / pushActive / 收件开关决定。
     *
     * 所有显隐变化（开始/停止/使用权断开重连/初始化）都经此入口，保证各场景
     * 的显示与消失及时准确。
     */
    private fun refreshForegroundVisibility() {
        val postAllowed = notificationManager.areNotificationsEnabled()
        if (!postAllowed) {
            // 场景 5b：通知权限缺失 → 直接隐藏
            notificationManager.cancel(FOREGROUND_ID)
            Log.i(TAG, "Foreground notification hidden: POST_NOTIFICATIONS not granted")
            return
        }
        if (foregroundWanted()) {
            // 场景 1 / 4 / 5a：显示（内容随 listenerConnected / pushActive / 收件开关变化）
            startForegroundService()
        } else {
            // 场景 2：监听与收件都关着 → 立即消失
            stopForegroundCompat()
        }
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (e: Exception) {
            Log.e(TAG, "stopForeground failed", e)
        }
        // 双保险：部分 ROM 对 REMOVE 的处理有延迟，显式 cancel 确保立即消失（v1.59）
        try {
            notificationManager.cancel(FOREGROUND_ID)
        } catch (_: Exception) {}
    }

    /**
     * 注册延迟推送闹钟接收器：到点后取出队列中已到期的通知并补推 webhook + 邮件。
     * 应用内广播（ACTION_PUSH_DUE 由 AlarmManager 触发），无需对外导出。
     */
    private fun registerDelayedPushReceiver() {
        val filter = IntentFilter(DelayedPushManager.ACTION_PUSH_DUE)
        delayedPushReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != DelayedPushManager.ACTION_PUSH_DUE) return
                Log.d(TAG, "Delayed push alarm fired")
                serviceScope.launch {
                    try {
                        val due = delayedPushManager.drainDue()
                        for (info in due) {
                            dispatchToChannels(info, alsoBroadcastRecord = false)
                            updateForegroundNotification()
                            Log.d(TAG, "Delayed notification sent: ${info.appName}")
                        }
                        // 闹钟是一次性的（setAndAllowWhileIdle）：drain 后必须重排下一条到期推送，
                        // 否则队列中多条延迟推送只有第一条会按时触发，其余要等新入队/服务重启才补推
                        delayedPushManager.rescheduleAll()
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sending delayed pushes", e)
                    }
                }
            }
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(delayedPushReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(delayedPushReceiver, filter)
            }
            Log.d(TAG, "Delayed push receiver registered")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to register delayed push receiver", e)
        }
    }

    /**
     * R3：补回「已入队、未落历史」的聚合成员。
     *
     * `append` 把组写进持久化队列之后、成员那条历史广播发出之前进程被杀（或广播抛异常被
     * `sendBroadcast` 自己吞掉）⇒ 队列里还在、历史里没有：这条通知在历史页彻底消失，
     * `markMembersDelivered` 回传时也找不到行。按成员 id **幂等补写**一次即可收敛：
     *  - 原生 `HistoryCache`：`resolve` 对同 id 是**就地更新**，不会多出一行；
     *  - Dart/DB：`_saveRecordIfNew` 先查库，同 id 已存在就 ack 且**不覆盖已有送达状态**；
     *  - `sendBroadcast` 不累加当日计数（T131），补写不会污染「当日已推送」。
     *
     * ⚠ 必须先于 dispatch 与 `markMembersDelivered` 调用：补写只负责把行找回来，
     *   送达终态仍由回传决定。
     *
     * ⚠ 已知边角（未做对账）：用户在组尚未 flush 时清空历史，补写会把成员行重新写回去。
     *   窗口只有「组还在队列里」这一段，且这条通知确实会被推出去，见 docs 附录 B。
     */
    private fun backfillMemberHistory(group: MergePushManager.MergeGroup) {
        val groupId = group.mergedId()
        for (member in group.items) {
            webhookSender.sendBroadcast(member, groupId, "merge")
        }
        DiagLog.w(TAG, "merge member history backfilled: ${group.key} (${group.items.size})")
    }

    /**
     * 推送一个聚合组（**唯一实现**，到点推送与超限兜底共用）。
     *
     * ⚠ 两处调用点必须共用本方法：历史上兜底推送曾自己 `WebhookSender(context)` 新建实例
     * 直接推送，而通道配置只注入到本 Service 持有的实例上（`updateChannelConfigs`），
     * 新建实例的 `channelConfigs` 恒为空 → **兜底推送从未真正发出**。
     * 统一走本方法即可保证「通道配置已注入」且行为不分叉。
     *
     * ⚠ 必须在**锁外**调用（`MergePushManager` 的 `@Synchronized` 方法内不得触发网络 IO）。
     *
     * ⚠ 送达状态必须回传**真实结果**，不能写死 SUCCESS：否则推送失败时成员记录显示
     * 「已合并推送」，用户以为送达而内容实际丢失（历史缺陷，见 MergePushManager 标注 3）。
     */
    private fun flushMergedGroup(group: MergePushManager.MergeGroup) {
        // R3：先把「已入队、未落历史」的成员行补回来，再推送（幂等，见 backfillMemberHistory）。
        backfillMemberHistory(group)
        // P1：窗口期内只收到一条通知 → 不做合并推送，按普通单条推送处理
        // （标题为消息原文、逐通道回传真实送达结果，不出现「已合并推送 (1 条)」）。
        // 成员记录早已在入组时写好历史（pending），sendToSingleUrl 会按通道真实结果
        // notifyDeliveryResult 补终态，与普通推送语义完全一致。
        if (group.items.size == 1) {
            try {
                val single = group.items[0]
                dispatchToChannels(single, alsoBroadcastRecord = false)
                updateForegroundNotification()
                DiagLog.w(TAG, "聚合组仅 1 条，按单条推送: ${group.key}")
            } catch (e: Exception) {
                Log.e(TAG, "Error flushing single-member group: ${group.key}", e)
            }
            return
        }
        try {
            val merged = group.buildMergedInfo()
            dispatchToChannels(merged, alsoBroadcastRecord = false, onReportComplete = { result, viaBackup ->
                // R377（todo 1.11）：result 是四族实际选中目标的完整报告（含每个通道的
                // 真实结果与未路由通道终态），逐成员、按真实通道类型回写历史格；不再让
                // webhook 族的 err.noWebhook 冒充整条/其他族的失败原因。
                mergePushManager.markMembersDelivered(group, result, viaBackup)
                val worst = result.worst
                if (worst == null) {
                    DiagLog.w(
                        TAG,
                        "Merged push no routed targets: ${group.key} (${group.items.size} items) " +
                            "unrouted=${result.unrouted.size}",
                    )
                } else if (worst.status == WebhookResponseParser.DeliveryStatus.SUCCESS) {
                    DiagLog.w(TAG, "Merged push sent: ${group.key} (${group.items.size} 条) id=${merged.id}")
                } else if (worst.status == WebhookResponseParser.DeliveryStatus.PAUSED) {
                    DiagLog.w(TAG, "Merged push paused: ${group.key} (${group.items.size} items)")
                } else {
                    Log.w(TAG, "Merged push FAILED: ${group.key} status=${worst.status} msg=${worst.message}")
                }
            })
            updateForegroundNotification()
        } catch (e: Exception) {
            Log.e(TAG, "Error flushing merged group: ${group.key}", e)
        }
    }

    /**
     * 按最近一个聚合组的 windowEnd 排一次进程内 drain。没有活跃组时撤掉。
     *
     * 与 [MergePushManager.scheduleNext] 的区别：那边排的是**能唤醒进程的系统闹钟**，
     * 这边只是服务活着时的准点器；两边都调用 [MergePushManager.drainDue]，
     * 重复也无害（第二次拿到空列表）。
     */
    private fun scheduleMergeSweep() {
        mainHandler.removeCallbacks(mergeSweepRunnable)
        val groups = try {
            mergePushManager.activeGroups()
        } catch (e: Exception) {
            Log.w(TAG, "failed to read active merge groups", e)
            return
        }
        if (groups.isEmpty()) return
        val dueAt = groups.minOf { it.windowEnd }
        val delayMs = (dueAt - System.currentTimeMillis()).coerceAtLeast(25L)
        mainHandler.postDelayed(mergeSweepRunnable, delayMs)
    }

    /**
     * 注册聚合推送闹钟接收器（P2）：到点取出到期聚合组，合并为一条聚合通知
     * 统一推送 webhook + 邮件，并对成员逐条回传 MERGE 伪通道送达结果补标历史。
     */
    private fun registerMergePushReceiver() {
        val filter = IntentFilter(MergePushManager.ACTION_MERGE_DUE)
        mergePushReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != MergePushManager.ACTION_MERGE_DUE) return
                Log.d(TAG, "Merge push alarm fired")
                serviceScope.launch {
                    try {
                        val groups = mergePushManager.drainDue()
                        for (group in groups) {
                            flushMergedGroup(group)
                        }
                        // 一次性闹钟：drain 后重排下一条到期聚合组
                        mergePushManager.rescheduleAll()
                        scheduleMergeSweep()
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sending merged pushes", e)
                    }
                }
            }
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(mergePushReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(mergePushReceiver, filter)
            }
            Log.d(TAG, "Merge push receiver registered")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to register merge push receiver", e)
        }
    }

    private fun startBatteryMonitoring() {
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_BATTERY_CHANGED)
            // 插拔充电专用广播：息屏/Doze 下仍可靠投递，是修复“锁屏插电无反应”的关键
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_POWER_DISCONNECTED)
            // 息屏/Doze 下由允许空闲闹钟唤醒，执行电量阈值检查（修复息屏时不推送）
            addAction(ACTION_BATTERY_ALARM)
        }
        batteryChangedReceiver = object : android.content.BroadcastReceiver() {
            private val wakeLockTag = "BatteryMonitor::PowerWakeLock"
            override fun onReceive(context: Context?, intent: Intent?) {
                // 关键：onReceive 内的任何未捕获异常都会让系统直接杀掉整个进程
                // （表现为“打开即闪退”），因此整段必须包在 try/catch 中。
                var wakeLock: PowerManager.WakeLock? = null
                try {
                    val action = intent?.action

                    // 闹钟唤醒时重新排程下一次检查，保证息屏期间持续轮询
                    if (action == ACTION_BATTERY_ALARM) {
                        scheduleBatteryAlarm()
                    }

                    // 息屏插入/拔出充电、或闹钟唤醒时，短暂持锁确保电量读取与 webhook 发送完成
                    if (action == Intent.ACTION_POWER_CONNECTED ||
                        action == Intent.ACTION_POWER_DISCONNECTED ||
                        action == ACTION_BATTERY_ALARM
                    ) {
                        try {
                            val pm = context?.getSystemService(Context.POWER_SERVICE) as? PowerManager
                            wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, wakeLockTag)
                            wakeLock?.acquire(5000L)
                        } catch (_: Exception) {
                            wakeLock = null
                        }
                    }

                    val batteryInfo = batteryMonitor.checkBatteryAndNotify()
                    if (batteryInfo != null) {
                        // onReceive 在主线程：推送必须交 IO 协程。AppChannelSender 内部
                        // runBlocking 取 token 后再同步发 HTTP，留在主线程会 ANR。
                        serviceScope.launch {
                            try {
                                dispatchDeviceAlert(batteryInfo)
                                Log.d(TAG, "Battery notification sent: ${batteryInfo.title}")
                            } catch (e: Exception) {
                                Log.e(TAG, "Battery alert dispatch failed", e)
                            }
                        }
                    }

                    // T186 片1：充电/断网翻转要走规则引擎（与电量/温度告警并存，互不等待）。
                    // 即使上面没有告警规则命中，这里仍要判一次"翻转"。
                    evaluateDeviceStateRules()

                    val level = intent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                    val scale = intent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
                    val status = intent?.getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN)
                    val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                        status == BatteryManager.BATTERY_STATUS_FULL
                    val actualLevel = if (level >= 0) (level * 100 / scale).coerceIn(0, 100) else -1

                    val notifyIntent = Intent(ACTION_BATTERY_CHANGED_NOTIFY).apply {
                        setPackage(context?.packageName)
                        putExtra(EXTRA_BATTERY_LEVEL, actualLevel)
                        putExtra(EXTRA_BATTERY_CHARGING, isCharging)
                    }
                    context?.sendBroadcast(notifyIntent)
                } catch (e: Exception) {
                    Log.e(TAG, "Error in battery receiver onReceive", e)
                } finally {
                    // 延迟释放唤醒锁，确保异步 webhook 发送有机会完成
                    wakeLock?.let { wl ->
                        Handler(Looper.getMainLooper()).postDelayed({
                            try { wl.release() } catch (_: Exception) {}
                        }, 3000L)
                    }
                }
            }
        }
        try {
            // Android 13+ (targetSdk 34+) 动态注册必须显式声明 exported 标志，
            // 否则混入自定义 action（ACTION_BATTERY_ALARM）的 filter 不再满足"仅系统广播"豁免，
            // 会抛 SecurityException 导致电量监听与息屏闹钟整体失效。
            // 该 receiver 只接收系统广播与应用内闹钟广播，无需对外导出。
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(
                    batteryChangedReceiver,
                    filter,
                    Context.RECEIVER_NOT_EXPORTED
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                registerReceiver(batteryChangedReceiver, filter, 0)
            } else {
                @Suppress("DEPRECATION")
                registerReceiver(batteryChangedReceiver, filter)
            }
            // 立即排程首次空闲闹钟（Handler 轮询在 Doze 下会被节流，此处为息屏兜底）
            scheduleBatteryAlarm()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start battery monitoring", e)
        }
    }

    /**
     * 安排一次「允许在空闲（Doze）时触发」的唤醒闹钟。
     * 使用 setAndAllowWhileIdle（非精确闹钟），无需 SCHEDULE_EXACT_ALARM 权限，
     * 设备进入 Doze 后会在维护窗口被唤醒执行电量检查；闹钟触发时自身会再次排程。
     */
    private fun scheduleBatteryAlarm() {
        try {
            val am = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(ACTION_BATTERY_ALARM).apply { setPackage(packageName) }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getBroadcast(this, BATTERY_ALARM_REQUEST_CODE, intent, flags)
            batteryAlarmPendingIntent = pi
            val triggerAt = System.currentTimeMillis() + BATTERY_ALARM_INTERVAL_MS
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
            } else {
                @Suppress("DEPRECATION")
                am.setRepeating(AlarmManager.RTC_WAKEUP, triggerAt, BATTERY_ALARM_INTERVAL_MS, pi)
            }
            Log.d(TAG, "Battery idle alarm scheduled (15min)")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to schedule battery alarm", e)
        }
    }

    private fun cancelBatteryAlarm() {
        try {
            val pi = batteryAlarmPendingIntent ?: return
            val am = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            am.cancel(pi)
            batteryAlarmPendingIntent = null
            Log.d(TAG, "Battery idle alarm cancelled")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to cancel battery alarm", e)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    I18n.msg("notif.channelName"),
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = I18n.msg("notif.channelDesc")
                    setShowBadge(false)
                    enableVibration(false)
                    enableLights(false)
                }
                val notificationManager = getSystemService(NotificationManager::class.java)
                notificationManager.createNotificationChannel(channel)
                Log.i(TAG, "Notification channel created")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to create notification channel", e)
            }
        }
    }

    private fun startForegroundService() {
        val notification = buildForegroundNotification()

        // 注意：不请求 EXTRA_REQUEST_PROMOTED_ONGOING（Android 16 Live Update 提升）。
        // 该标志会让常驻通知被提升为实时更新，在小米 HyperOS 上表现为「超级岛」常驻胶囊。
        // 我们的前台通知仅需在通知栏展示，不参与系统胶囊/灵动岛。

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(FOREGROUND_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(FOREGROUND_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(FOREGROUND_ID, notification)
        }
        Log.i(TAG, "Foreground service started")
        // v1.59：通知权限未授予时系统不会展示任何通知；显式 cancel 防止
        // 权限被撤前显示过的旧通知残留（场景 5b：权限缺失直接隐藏）
        if (!notificationManager.areNotificationsEnabled()) {
            notificationManager.cancel(FOREGROUND_ID)
        }
    }

    // / 更新前台通知显示当前已推送数量与推送启停状态
    private fun updateForegroundNotification() {
        // T222②：停止监听之后**不许**再"更新"出一条常驻通知。
        //
        // 旧写法只判通知权限，于是这几条路都会把「正在监听通知」重新贴回状态栏：
        // 停止那一刻还在途的 dispatchToChannels 回调、已排期的延时/聚合推送、
        // 以及按钮触发的 refresh。用户已经点了停止，界面却说在监听 —— 这正是真机
        // 现象。这里统一按 [foregroundWanted] 收口：两个功能都关着才撤，否则 notify
        // 会按当前状态重建文案（只开收件时不会再把"正在监听"贴回去）。
        if (!foregroundWanted()) {
            stopForegroundCompat()
            return
        }
        // v1.59：通知权限已撤时不再 notify，并撤掉可能残留的旧通知
        if (!notificationManager.areNotificationsEnabled()) {
            notificationManager.cancel(FOREGROUND_ID)
            return
        }
        val notification = buildForegroundNotification()
        notificationManager.notify(FOREGROUND_ID, notification)
    }

    /**
     * 构建前台通知（含推送启停 Action 按钮，文案随 push 状态切换）。
     * - 推送激活：显示「暂停推送」按钮 + 「正在监听通知…」
     * - 推送暂停：显示「恢复推送」按钮 + 「推送已暂停…」
     * - 有活跃聚合组（P2）：InboxStyle 逐组展示待合并通知（应用 ×条数 + 剩余秒数），
     *   聚合窗口结束后自动恢复常规样式
     */
    private fun buildForegroundNotification(): Notification {
        val contentIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, contentIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val pushActive = PushToggleManager.isPushActive()
        val title = I18n.serviceTitle()
        val receiveActive = fnthinkReceiveEnabled()
        val count = DailyPushCounter.todayCount(this)
        // 文案四态：监听断开（只在监听开着时才算警告）/ 监听+收件 / 只监听 / 只收件。
        // 监听关着而收件开着时，"断开/暂停"这些句子都不成立。
        val contentText = when {
            monitoringEnabled && !listenerConnected ->
                // 监听断开优先显示警告（此时既收不到通知也不推送），避免用户误以为服务正常
                I18n.serviceListenerDisconnected()
            monitoringEnabled && receiveActive ->
                if (pushActive) I18n.serviceListeningWithFnthink(count)
                else I18n.servicePushPausedWithFnthink(count)
            monitoringEnabled ->
                if (pushActive) I18n.serviceListening(count)
                else I18n.servicePushPaused(count)
            else -> I18n.serviceFnthinkReceiving()
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(contentText)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            // 归类为服务通知：系统（含各品牌灵动岛/超级岛）对服务类常驻通知默认不上岛
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setOngoing(true)
            .setStyle(NotificationCompat.BigTextStyle().bigText(contentText))

        // P2 聚合预览：推送激活且存在待合并通知时，InboxStyle 逐组展示。
        // isInitialized 防御：本方法在 startForegroundService() 极早期被调用，
        // 若未来初始化顺序再被调整，未初始化时静默跳过聚合预览，绝不允许崩服务
        val mergeActive =
            this::mergePushManager.isInitialized && pushActive && listenerConnected
        if (mergeActive) {
            val groups = mergePushManager.activeGroups()
            if (groups.isNotEmpty()) {
                val now = System.currentTimeMillis()
                val totalItems = groups.sumOf { it.items.size }
                val inbox = NotificationCompat.InboxStyle()
                    .setSummaryText(contentText)
                for (group in groups) {
                    val etaSec = maxOf(0L, (group.windowEnd - now) / 1000)
                    val latest = group.items.last()
                    val line = if (group.items.size > 1) {
                        "${group.items.first().appName} ×${group.items.size} · ${latest.title} · ${I18n.mergeEta(etaSec)}"
                    } else {
                        "${latest.title} · ${I18n.mergeEta(etaSec)}"
                    }
                    inbox.addLine(line)
                }
                builder
                    .setContentText(I18n.mergePendingSummary(totalItems))
                    .setStyle(inbox)
            }
        }

        // 推送启停 Action 按钮（点击触发 PushToggleActionReceiver）。
        // 只在监听功能开着时给：只开幻念收件时，这枚按钮按下去不影响任何东西。
        if (monitoringEnabled) {
            val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            if (pushActive) {
                val pauseIntent = Intent(this, PushToggleActionReceiver::class.java).apply {
                    action = PushToggleActionReceiver.ACTION_PAUSE_PUSH
                }
                val pausePi = PendingIntent.getBroadcast(this, 1, pauseIntent, piFlags)
                builder.addAction(0, I18n.actionPausePush(), pausePi)
            } else {
                val resumeIntent = Intent(this, PushToggleActionReceiver::class.java).apply {
                    action = PushToggleActionReceiver.ACTION_RESUME_PUSH
                }
                val resumePi = PendingIntent.getBroadcast(this, 2, resumeIntent, piFlags)
                builder.addAction(0, I18n.actionResumePush(), resumePi)
            }
        }

        return builder.build()
    }

    private inner class ConfigSnapshot {
        val whitelistKeywords = configManager.getWhitelistKeywords()
        val enabledPackages = configManager.getEnabledPackages()
        val blacklistKeywords = configManager.getBlacklistKeywords()
        val deviceName = configManager.getDeviceName()
        val appFilterMode = configManager.getAppFilterMode()
        val rulesJson = configManager.getNotificationRules()
        /** T186 片1：规则表里有没有启用中的设备态规则（决定状态触发源要不要读连通性） */
        val hasDeviceStateRules = RuleEngine.hasAnyDeviceStateRule(rulesJson)
        /** T23：设备态告警是否也过关键词约束（默认关） */
        val deviceAlertConstraint = configManager.getDeviceAlertConstraintEnabled()
    }

    /**
     * 设备态告警（电量 / 温度）的**唯一**出站口。
     *
     * 为什么要有这一处：这两条路原先各自直接 `dispatchToChannels`，把「已到达的通知要不要转」
     * 那套约束整个绕过了 —— 用户拉黑了某个关键词，电量告警里出现照样照推。
     * 判定不重写一份：走的就是 [NotificationProcessor.filter] → `FilterEngine` 那一个点。
     *
     * `sourceType = "device"` 是刻意的：应用黑白名单只作用于 `notification`（设备态告警是
     * 本机自己产生的，"只转发这些应用"对它没有意义），关键词黑白名单照常生效。
     *
     * 开关默认关 ⇒ 行为与今天逐字节一致；拦下时必须留痕（历史 + 送达状态），
     * 否则用户只会看到"今天没响"，分不清是没触发还是被约束拦了。
     */
    private fun dispatchDeviceAlert(info: NotificationInfo) {
        // 监听关着就一律不出站。三条上游（轮询 / 电量广播 / 亮度网络）里前两条各判过一次
        // （广播靠"监听关就 unregister"，亮度网络在 onDeviceStateChanged 里判），
        // 只有轮询那条回调（onCreate 的 setNotificationCallback）没地方判 ——
        // 闸门放在唯一出口上，将来谁再拉起轮询也出不去。
        if (!monitoringEnabled) return
        val config = cachedConfig ?: ConfigSnapshot()
        if (config.deviceAlertConstraint) {
            val result = notificationProcessor.filter(
                info.packageName,
                info.title,
                info.content,
                info.subText,
                config.whitelistKeywords,
                config.enabledPackages,
                config.blacklistKeywords,
                config.appFilterMode,
                sourceType = "device",
            )
            if (!result.allowed) {
                Log.d(
                    TAG,
                    "Device alert filtered (${result.source.name}): ${info.appName}",
                )
                webhookSender.sendBroadcast(
                    info,
                    suppressSendReason = result.blockReason(),
                )
                DeliveryNotifier.notify(
                    this,
                    info.id,
                    "FILTER",
                    WebhookResponseParser.ParseResult(
                        WebhookResponseParser.DeliveryStatus.BIZ_FAIL,
                        0,
                        result.blockReason(),
                        false,
                    ),
                )
                return
            }
        }
        dispatchToChannels(info)
    }

    /**
     * 历史记录"现在推送"：把单条记录按当前配置立即补推（webhook + 邮件）。
     * 绕过推送暂停开关（用户明确点击了"现在推送"）。
     *
     * @param onlySlugs 补推范围，见 [RepushScope]（null = 不限定，空列表 = 谁都不发）。
     *   范围只传给扇出口，**不在这之前判** —— "这一条到底有几族可再发"是 Dart 那一份判据的活。
     */
    private fun pushRecordNow(data: String, onlySlugs: List<String>? = null) {
        serviceScope.launch {
            try {
                val record = org.json.JSONObject(data)
                val info = NotificationInfo.fromJson(record)
                if (info.title.isEmpty() && info.content.isEmpty()) {
                    Log.w(TAG, "Push record now skipped: empty title/content")
                    return@launch
                }
                dispatchToChannels(
                    info,
                    alsoBroadcastRecord = false,
                    force = true,
                    onlySlugs = onlySlugs,
                )
                updateForegroundNotification()
                Log.d(TAG, "Manual push now: ${info.appName}")
            } catch (e: Exception) {
                Log.e(TAG, "Error pushing record now", e)
            }
        }
    }

    /**
     * 四族扇出的唯一入口（T12）。P1-2：实现搬进 [ChannelFanout]；这里保留同一签名的薄壳，
     * Service 内 7 个调用点与「扇出只有一个入口」的计数守卫都保持原样。
     */
    private fun dispatchToChannels(
        info: NotificationInfo,
        alsoBroadcastRecord: Boolean = true,
        force: Boolean = false,
        onlySlugs: List<String>? = null,
        onWebhooksComplete: ((WebhookResponseParser.ParseResult, Boolean) -> Unit)? = null,
        onReportComplete: ((ChannelDispatchReport, Boolean) -> Unit)? = null,
    ) {
        channelFanout.dispatch(
            info,
            alsoBroadcastRecord,
            force,
            onlySlugs,
            onWebhooksComplete,
            onReportComplete,
        )
    }

    // ── T189 片1：RemoteInput 通知回复（幻念 L3 指令 notification:reply 的执行侧） ──

    /**
     * 对仍驻留在通知栏的一条系统通知注入 RemoteInput 回复。
     *
     * @param sbnKey Android StatusBarNotification.key（= pkg:id，系统级唯一标识）
     * @param text   要注入的回复文本
     * @return 执行结果 —— ok / no_active_notification / no_reply_action / send_failed
     */
    internal fun replyToNotification(sbnKey: String, text: String): ReplyResult {
        val active = try {
            getActiveNotifications()
        } catch (_: Exception) {
            Log.w(TAG, "replyToNotification: getActiveNotifications threw")
            null
        }
        if (active.isNullOrEmpty()) {
            Log.d(TAG, "replyToNotification: active notifications list empty")
            return ReplyResult(ok = false, reason = "no_active_notification", sbnKey = sbnKey)
        }

        val target = active.firstOrNull { it.key == sbnKey }
        if (target == null) {
            Log.d(TAG, "replyToNotification: key '$sbnKey' not in active list (${active.size} total)")
            return ReplyResult(ok = false, reason = "no_active_notification", sbnKey = sbnKey)
        }

        val notif = target.notification
        val actions = notif.actions
        if (actions == null || actions.isEmpty()) {
            Log.d(TAG, "replyToNotification: target has no actions")
            return ReplyResult(ok = false, reason = "no_reply_action", sbnKey = sbnKey)
        }

        // 遍历 actions，找带 RemoteInput 的那一枚
        for (action in actions) {
            val remoteInputs = action.remoteInputs
            if (remoteInputs == null || remoteInputs.isEmpty()) continue

            val remoteInput = remoteInputs[0]
            Log.d(TAG, "replyToNotification: injecting RemoteInput '${remoteInput.resultKey}' on action")

            val intent = Intent()
            val extras = Bundle().apply {
                putCharSequence(remoteInput.resultKey, text)
            }
            RemoteInput.addResultsToIntent(arrayOf(remoteInput), intent, extras)

            return try {
                action.actionIntent.send(
                    this,
                    PendingIntent.FLAG_UPDATE_CURRENT,
                    intent,
                )
                Log.d(TAG, "replyToNotification: PendingIntent sent OK")
                ReplyResult(ok = true, reason = "ok")
            } catch (e: Exception) {
                Log.e(TAG, "replyToNotification: PendingIntent.send failed", e)
                ReplyResult(
                    ok = false,
                    reason = "send_failed",
                    sbnKey = sbnKey,
                    message = e.message,
                )
            }
        }

        Log.d(TAG, "replyToNotification: none of ${actions.size} actions have RemoteInput")
        return ReplyResult(ok = false, reason = "no_reply_action", sbnKey = sbnKey)
    }

    /**
     * T189 sbnKey 传递链：列出当前仍在通知栏驻留且**带 RemoteInput reply action** 的通知。
     *
     * 幻念发起端（设备 A）要远程回复接收端（设备 B）的某条通知，A 需要知道 B 上哪些通知可回复
     * 以及它们的 sbnKey。这条读口就是干这件事——它只读 B 自己的通知栏（不走幻念网络），
     * 返回 shape：{key, pkg, title, subText?, postTimeMs}[]。
     *
     * ⚠ **这条读口要能被 MethodChannel 调到**（见 RemoteExecChannelHandler.fnthinkListReplyableNotifications）。
     *   调用方是**本机**的 Flutter engine（幻念发起端 UI），不是远程设备——安全边界靠 MethodChannel 已有的进程隔离。
     */
    internal fun listReplyableNotifications(): List<Map<String, Any?>> {
        val active = try {
            getActiveNotifications()
        } catch (_: Exception) {
            Log.w(TAG, "listReplyableNotifications: getActiveNotifications threw")
            return emptyList()
        }
        val out = mutableListOf<Map<String, Any?>>()
        for (sbn in active) {
            val notif = sbn.notification
            val actions = notif.actions ?: continue
            val hasReply = actions.any { it.remoteInputs?.isNotEmpty() == true }
            if (!hasReply) continue
            // 标题：优先 extras[Notification.EXTRA_TITLE]，降级到 extras[Notification.EXTRA_TEXT] 首行
            val extras = notif.extras
            val title = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString()
                ?: extras?.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.lines()?.firstOrNull()
                ?: I18n.msg("notif.noTitle")
            val sub = extras?.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()
            out += mapOf(
                "key" to sbn.key,
                "pkg" to sbn.packageName,
                "title" to title,
                "subText" to sub,
                "postTimeMs" to sbn.postTime,
            )
        }
        return out
    }
}

// ── T189 片1 结果类型 ────────────────────────────────────────────────────────

/**
 * notification:reply 执行结果。
 *
 * ok=true → 注入成功（PendingIntent 正常发送），不代表目标 App 一定回了消息——
 *   那是"目标 App 是否决定处理 RemoteInput"的事，不是我们的职责。
 * ok=false + reason 分档：
 *   no_active_notification  — sbnKey 不存在于当前 active 列表
 *   no_reply_action         — 这条通知没 RemoteInput（微信/短信大多有，广告通知没有）
 *   send_failed             — PendingIntent.send() 抛了异常
 */
internal data class ReplyResult(
    val ok: Boolean,
    val reason: String,
    val sbnKey: String? = null,
    val message: String? = null,
) {
    /** 给 MethodChannel / 日志用的 Map 表示。 */
    fun toMap(): Map<String, Any?> = mapOf(
        "ok" to ok,
        "reason" to reason,
        "sbnKey" to sbnKey,
        "message" to message,
    ).filterValues { it != null }
}

data class NotificationInfo(
    val id: String,
    val title: String,
    val content: String,
    val subText: String,
    val packageName: String,
    val appName: String,
    val postTime: Long,
    val time: String,
    val type: String,
    var deviceName: String,
    // 优先级分级：0=低 1=中 2=高（来自系统通知优先级，规则引擎据此评估「通知优先级」条件）
    val priority: Int = 1,
    // F3 聚合深化：聚合推送专用模板变量（普通单条通知恒为 0/""，模板可用 %count% / %titles%）
    val mergeCount: Int = 0,
    val mergeTitles: String = "",
    // T186 片1：设备态条件（`charging_state`／`network_type`）的读数，**通知到达那一刻**取的。
    // 空串 = 读不到 ⇒ 那一型条件一律不匹配（不把未知伪装成某一档）。
    // ⚠ 刻意**不进** toJson／fromJson：设备态是"那一刻"的事实，延迟队列恢复出来时它已经变了；
    // 把陈旧读数持久化并顺着 webhook 正文带出去，比读不到更容易骗人。
    val chargingState: String = "",
    val networkType: String = "",
    // T186 片1：模板变量 %battery% 的读数（0-100；null = 读不到 ⇒ 渲染空串）。
    // 与上面两枚同一条纪律：不进 toJson／fromJson，延迟推送不拿陈旧电量冒充"此刻"。
    val batteryPercent: Int? = null,
    // T189：这条通知的系统级标识（`StatusBarNotification.key` = pkg:id），回复源通知时对端拿它
    // 定位仍驻留的那一条。空串 = 不是通知栏来的（电量/温度告警、合并推送、失败占位）⇒ 收件端
    // 不出现「回复源通知」，不拿包名或自增 id 拼一个假的。
    // ⚠ 与设备态那两枚**相反**，它要进 toJson／fromJson：延迟队列恢复出来时这条通知若还在栏里，
    //   键仍然是同一个（它是系统给的稳定标识，不是"那一刻的读数"）。
    val sbnKey: String = ""
) {
    /** 序列化为 JSON（与 WebhookSender.sendBroadcast 字段保持一致，用于延迟推送队列持久化） */
    fun toJson(): org.json.JSONObject = org.json.JSONObject().apply {
        put("id", id)
        put("title", title)
        put("content", content)
        put("subText", subText)
        put("packageName", packageName)
        put("appName", appName)
        put("postTime", postTime)
        put("time", time)
        put("type", type)
        put("deviceName", deviceName)
        put("priority", priority)
        if (mergeCount > 0) put("mergeCount", mergeCount)
        if (mergeTitles.isNotEmpty()) put("mergeTitles", mergeTitles)
        // T189：空串不写键 —— 旧队列项与新写盘项在解析那一侧都读成空串（同 appName 那条口径）。
        if (sbnKey.isNotEmpty()) put("sbnKey", sbnKey)
    }

    companion object {
        /** 从 JSON 还原（兼容旧数据缺失 priority 字段） */
        fun fromJson(json: org.json.JSONObject): NotificationInfo = NotificationInfo(
            id = json.optString("id", ""),
            title = json.optString("title", ""),
            content = json.optString("content", ""),
            subText = json.optString("subText", ""),
            packageName = json.optString("packageName", ""),
            appName = json.optString("appName", ""),
            postTime = json.optLong("postTime", 0L),
            time = json.optString("time", ""),
            type = json.optString("type", "other"),
            deviceName = json.optString("deviceName", ""),
            priority = json.optInt("priority", 1),
            mergeCount = json.optInt("mergeCount", 0),
            mergeTitles = json.optString("mergeTitles", ""),
            sbnKey = json.optString("sbnKey", "")
        )
    }
}
