package com.fnthink.notice

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.AppOpsManager
import android.app.DownloadManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Process
import android.provider.Settings
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.util.Log
import androidx.core.content.FileProvider
import com.fnthink.notice.channels.ChannelDispatcher
import com.fnthink.notice.channels.ChannelMirrorInvalidationHandler
import com.fnthink.notice.channels.ConfigChannelHandler
import com.fnthink.notice.channels.DeviceChannelHandler
import com.fnthink.notice.channels.FileChannelHandler
import com.fnthink.notice.channels.FnthinkChannelHandler
import com.fnthink.notice.channels.PermissionChannelHandler
import com.fnthink.notice.channels.RemoteActionChannelHandler
import com.fnthink.notice.channels.RemoteExecChannelHandler
import com.fnthink.notice.channels.StatsChannelHandler
import com.tencent.bugly.crashreport.CrashReport
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

class MainActivity : FlutterActivity() {

    companion object {
        const val ACTION_NOTIFICATION_RECEIVED = "com.fnthink.notice.NOTIFICATION_RECEIVED"
        const val EXTRA_NOTIFICATION_DATA = "notification_data"
        // webhook 送达结果广播：WebhookSender 发送后异步回传，Flutter 用于逐条记录显示送达状态
        const val ACTION_DELIVERY_RESULT = "com.fnthink.notice.DELIVERY_RESULT"

        // 回退版本号：getAppVersion 原生获取失败时使用。
        // 发版时须与 lib/update_manager.dart 中的 _fallbackVersion / _fallbackBuild 同步更新。
        const val FALLBACK_VERSION = "1.6.13"
        const val FALLBACK_BUILD = 230

        // 推送历史自动归档目录（SAF treeUri），持久化在 FlutterSharedPreferences
        const val KEY_ARCHIVE_DIR_URI = "archive_dir_uri"

        /** 应用列表缓存有效期（24h）：避免每次进筛选页都全量扫描，见 isInstalledAppsCacheFresh */
        const val INSTALLED_APPS_CACHE_TTL_MS = 24L * 60 * 60 * 1000
    }

    private val channel = "com.fnthink.notice/notification"
    private var methodChannel: MethodChannel? = null

    /** 离线待发队列的 flush 只允许一发在跑（onResume 可能连续触发）。 */
    @Volatile
    private var flushRunning = false
    private val activityJob = SupervisorJob()
    private val activityScope = CoroutineScope(activityJob + Dispatchers.Main)

    /**
     * 「用户点了一下、正在等回话」以及「探测那一发在等回话」都跑在这里，**不**跟着 Activity
     * 一起死（T112 ①；R15-A 把应用/邮件两族的测试与三个探测方法也搬了上来）。
     *
     * 为什么必须另开一个：`activityJob` 一被取消（离开前台／系统回收／重建），飞行中的请求连同
     * `MethodChannel.Result` 一起消失，回包一个都发不出去 —— 而 Dart 的 `await` 既不完成也不抛，
     * 界面就永远停在「发送中」。引擎此时若已 detach，回包会被 `FlutterJNI` 就地丢弃并只写一条日志
     * （不是崩溃），那一发由 Dart 侧的 `kTestWebhookBudget` / `kProbeBudget` 上限复位。
     *
     * 探测为什么也在这一档：它的结论要写进 Dart 的健康单点（首页徽标读它），而 Dart 侧的调度
     * 是「同一时刻只跑一轮」（`ChannelProbeService._running`）—— 回包丢了不只是少一条读数，
     * 那一轮永远不结束，此后所有探测被静默跳过。
     *
     * ⚠ 刻意不在 `onDestroy` 里 cancel：请求的寿命由网络层超时决定（探测 ≤45s、测试 ≤50s 上界），
     * 不由屏幕决定。需要随 UI 取消的那些仍在 [activityScope] 上，两者不许混用。
     */
    private val requestScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    internal val prefs: SharedPreferences by lazy {
        getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    }

    /** P1-2：权限与系统设置跳转的单一实现（见 [PermissionOps]）。 */
    internal val permissionOps: PermissionOps = PermissionOps(this)

    /** Bugly 是否已在本进程内完成初始化（initCrashReport 幂等保护） */
    internal var crashReportInitialized = false

    private val okHttpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .writeTimeout(10, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .retryOnConnectionFailure(false)
            // SSL 证书固定：防止中间人攻击。取消注释并填入证书 SHA256 base64 哈希即可启用。
            // .certificatePinner(
            //     CertificatePinner.Builder()
            //         .add("notice.fnthink.top", CERT_PINS)
            //         .build()
            // )
            .build()
    }

    private val notificationReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == ACTION_NOTIFICATION_RECEIVED) {
                val data = intent.getStringExtra(EXTRA_NOTIFICATION_DATA)
                if (data != null) {
                    try {
                        val json = JSONObject(data)
                        val map = json.toMap()
                        val channel = methodChannel
                        if (channel != null) {
                            // ⚠ 确认制：Dart 回 true（已落库）才从离线队列删。旧写法在
                            // `invokeMethod` 一发出去就 remove —— 落库失败/进程被杀时，
                            // 这条通知两边都没有了（"关闭软件再进少一部分历史"的来源）。
                            channel.invokeMethod(
                                "onNotificationReceived",
                                map,
                                object : MethodChannel.Result {
                                    override fun success(result: Any?) {
                                        if (result != true) return
                                        val id = json.optString("id", "")
                                        if (id.isNotEmpty()) {
                                            HistoryCache.remove(applicationContext, id)
                                        }
                                    }

                                    override fun error(
                                        errorCode: String,
                                        errorMessage: String?,
                                        errorDetails: Any?,
                                    ) {
                                        // Dart 落库失败 ⇒ 留在队列，下次启动再交
                                    }

                                    override fun notImplemented() {
                                        // 同上：没有确认就不删
                                    }
                                },
                            )
                        } else {
                            // Flutter 引擎未就绪 → 缓存到 SP 待批量导入
                            cacheNotificationRecord(data)
                        }
                    } catch (e: Exception) {
                        // invokeMethod 异常时也缓存
                        try { cacheNotificationRecord(data) } catch (_: Exception) {}
                    }
                }
            }
        }
    }

    private val deliveryReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == ACTION_DELIVERY_RESULT) {
                val notificationId = intent.getStringExtra("notification_id") ?: return
                val data = mapOf(
                    "notificationId" to notificationId,
                    "webhookType" to (intent.getStringExtra("webhook_type") ?: ""),
                    "status" to (intent.getStringExtra("status") ?: ""),
                    "message" to (intent.getStringExtra("message") ?: ""),
                    "httpCode" to (intent.getIntExtra("http_code", 0)),
                    "channelUrl" to (intent.getStringExtra("channel_url") ?: ""),
                    "channelId" to (intent.getStringExtra("channel_id") ?: ""),
                    "viaBackup" to intent.getBooleanExtra("via_backup", false),
                    // T220：与 DeliveryResultStore 的同名键成对（两条路径给同一组读数）。
                    "attempts" to intent.getIntExtra("attempts", 0),
                    "elapsedMs" to intent.getIntExtra("elapsed_ms", 0),
                )
                try {
                    methodChannel?.invokeMethod("onDeliveryResult", data)
                } catch (e: Exception) {
                    e.printStackTrace()
                }
            }
        }
    }

    private val batteryReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == NotificationMonitorService.ACTION_BATTERY_CHANGED_NOTIFY) {
                val level = intent.getIntExtra(NotificationMonitorService.EXTRA_BATTERY_LEVEL, -1)
                val isCharging = intent.getBooleanExtra(NotificationMonitorService.EXTRA_BATTERY_CHARGING, false)
                try {
                    methodChannel?.invokeMethod(
                        "onBatteryChanged",
                        mapOf(
                            "level" to level,
                            "isCharging" to isCharging
                        )
                    )
                } catch (e: Exception) {
                    e.printStackTrace()
                }
            }
        }
    }

    /**
     * org.json 对象 → MethodChannel 可编码的纯 Kotlin 结构。
     *
     * ⚠ 嵌套的 `JSONObject`/`JSONArray` 必须递归转成 Map/List：直接塞进
     * `StandardMessageCodec.writeValue` 会抛"Unsupported value"，而这条链上的
     * 记录（`routedChannels` 之类）就带嵌套数组 —— 失败一次这条记录会被一直留在队列里。
     */
    internal fun JSONObject.toMap(): Map<String, Any?> {
        val map = mutableMapOf<String, Any?>()
        val keys = keys()
        while (keys.hasNext()) {
            val key = keys.next()
            map[key] = jsonToPlain(get(key))
        }
        return map
    }

    override fun onResume() {
        super.onResume()
        // receiver 已在 onCreate() 注册，这里仅回放缓存
        flushCachedNotificationRecords()
        // P2：每次回到前台自愈一次最近任务页应用名与桌面别名，
        // 覆盖「后台期间系统语言变化」「flutter.locale 尚未由 Dart 侧写入」等场景。
        updateAppLabel()
        switchLocaleAlias()
        // B67：回到前台时现读一次监听绑定态。Flyme 12.7 上撤销/恢复通知使用权两个方向
        // 都不触发框架回调，用户从 ROM 设置页撤完再回应用时，只有这一发能让常驻通知、
        // 重绑与补扫立刻跟上（否则要等最多一个 60 秒心跳）。
        // ⚠ 只在服务本进程里活着时才发：绝不能因为「打开 App」把用户停掉的服务拉起来。
        if (NotificationMonitorService.instance != null) {
            try {
                startService(
                    Intent(this, NotificationMonitorService::class.java).apply {
                        action = NotificationMonitorService.ACTION_RECONCILE_LISTENER
                    }
                )
            } catch (e: Exception) {
                Log.w("MainActivity", "request listener reconcile failed: ${e.message}")
            }
        }
    }

    override fun onStop() {
        super.onStop()
        // 首启从旧 alias 启动时，切换只启用了目标 alias；现在应用已不可见，
        // 再把其余 alias 收敛掉不会把用户送回桌面（见 applyLauncherAliasSafely）。
        if (!pendingAliasSweep) return
        pendingAliasSweep = false
        appliedLauncherAlias?.let { applyLauncherAlias(it) }
    }

    /**
     * P2：系统语言变化时同步最近任务页应用名与桌面图标别名。
     * 仅当应用处于“跟随系统语言”提示场景时才会真正改变显示，
     * 显式选择了中/英文时 flutter.locale 已固定，updateAppLabel 结果不变（幂等）。
     */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        updateAppLabel()
        switchLocaleAlias()
    }

    /**
     * 合规：崩溃上报默认关闭，仅在用户同意（设置页「崩溃上报」开关写入
     * flutter.crash_report_enabled=true）后才初始化 Bugly。
     * 关闭不反初始化（SDK 无此能力），下次冷启动不再加载。
     */
    internal fun maybeInitCrashReport() {
        if (crashReportInitialized) return
        if (!prefs.getBoolean("flutter.crash_report_enabled", false)) return
        CrashReport.initCrashReport(applicationContext)
        crashReportInitialized = true
    }

    /**
     * 注册应用内私有广播。
     *
     * 两个约束叠在一起，必须按版本分支（与 NotificationMonitorService.startBatteryMonitoring 同构）：
     * - targetSdk 34 起，API 33+ 上注册**非受保护**广播若不带导出标志会抛 SecurityException
     *   （接收器从此静默失效）；`RECEIVER_NOT_EXPORTED` 常量本身自 API 33 起（编译期内联，无运行期查找）。
     * - 三参重载 `registerReceiver(BroadcastReceiver, IntentFilter, int)` 自 API 26 起才有，
     *   minSdk 24/25 上直接调用抛 NoSuchMethodError——它是 Error，不被 catch (Exception) 兜住，
     *   表现为「打开即闪退」。
     * 故 33+ 走三参 + NOT_EXPORTED，以下走两参（两参在 <33 合法且无需标志）。
     */
    private fun registerInternalReceiver(receiver: BroadcastReceiver, filter: IntentFilter) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // 必须先于 super.onCreate：super 会建 FlutterEngine 并注册 flutter_secure_storage 插件，
        // 插件一初始化就会去读旧 EncryptedSharedPreferences。先把「旧 ESP 已不可读」这个事实
        // 写进插件自己的配置，它才会直接走自定义 cipher，不再每次冷启动打 Could not decrypt key。
        SecurePrefs.ensurePluginSkipsLegacyEsp(applicationContext)
        super.onCreate(savedInstanceState)
        // N7：恢复开发者诊断日志开关（默认关闭，更多页连点版本号 7 次切换）
        DiagLog.init(this)
        // T83：冷启动（含进程被杀之后从通知进来）先接住那枚 messageId。
        // 这里**只记不推**：configureFlutterEngine 比 Dart 侧装 handler 早，那一刻 invokeMethod
        // 会掉进"没人接"里静默丢掉 —— 于是冷启动由 Dart 自己来取（`takeFnthinkOpenTarget`）。
        consumeOpenTargetFrom(intent)
        // #176 片4：冷启动从配对链接进来（点开链接 → 系统直接起这个 Activity）。同一条纪律：只记不推。
        consumePairLinkFrom(intent)
        maybeInitCrashReport()
        // 修复历史版本可能禁用了监听组件的情况，确保组件启用以便系统能重新绑定通知监听器
        try {
            toggleNotificationListenerService()
        } catch (e: Exception) {
            e.printStackTrace()
        }
        // 注册 receiver 在全生命周期（onCreate→onDestroy），避免锁屏 onPause 后丢失通知广播
        registerInternalReceiver(
            notificationReceiver,
            IntentFilter(ACTION_NOTIFICATION_RECEIVED)
        )
        registerInternalReceiver(
            deliveryReceiver,
            IntentFilter(ACTION_DELIVERY_RESULT)
        )
        registerInternalReceiver(
            batteryReceiver,
            IntentFilter(NotificationMonitorService.ACTION_BATTERY_CHANGED_NOTIFY)
        )

        // S3：进程被强杀（滑掉最近任务等）后，系统对 NotificationListenerService 的自动重绑
        // 可能被 ROM 拦截（小米未授予自启动权限时尤甚），表现为重开 App 后收不到任何通知。
        // 启动 5 秒后（留出系统正常重绑窗口）检查连接状态：已授权但未连接 → 组件
        // disable→enable 强制系统重绑。isConnected 为 companion @Volatile，进程重建后
        // 只有系统真正完成绑定（onListenerConnected）才会置 true，判断可靠。
        activityScope.launch {
            kotlinx.coroutines.delay(5_000L)
            try {
                val listenerEnabled = androidx.core.app.NotificationManagerCompat
                    .getEnabledListenerPackages(this@MainActivity)
                    .contains(packageName)
                if (listenerEnabled && !NotificationMonitorService.isConnected) {
                    android.util.Log.w(
                        "MainActivity",
                        "Notification listener not connected after start, force rebinding"
                    )
                    toggleNotificationListenerService(force = true)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    /**
     * T83 的第二、三种进入形状：App 还活着时点通知。
     *
     * `launchMode="singleTask"`（清单里写死的）⇒ 系统不新建实例，而是把新的 Intent 交给现存的那个，
     * 回调就是这个 `onNewIntent`。**不接它就只有冷启动那一次能跳**，而用户恰恰是"第二次点通知
     * 还是只打开软件"里的那个第二次。
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // 必须先 setIntent：不写这一行，`getIntent()` 一直停在第一条上，
        // 之后任何一次 recreate（配置变化、语言切换）都会重新读到**旧的那枚** id ——
        // 用户看到的就是"点了第二条、展开的第一条"。
        setIntent(intent)
        // #176 片4：配对链接那一支**先判且先Return**。它不是通知：记成了还继续往下走的话，
        // 下面那一发讯号会让 Dart 去取一枚从不存在的 messageId，表现是"点开配对链接、
        // 结果跳到收件列表"——而这正是本片要修的那条链的邻居。
        if (consumePairLinkFrom(intent)) {
            // 引擎这时候一定在（Activity 活着），所以这一发是推；冷启动那一路只记不推。
            methodChannel?.invokeMethod("onFnthinkPairLinkReceived", null)
            return
        }
        // T125：**只有真的接走了一枚 messageId 才推这一发**。`onNewIntent` 在
        // `launchMode="singleTask"` 下会被每一种进入形状走到 —— 从最近任务恢复、点桌面图标、
        // 点小组件、点任何一条（不限于收件的）通知都会到这里；无条件推等于把每一次进入
        // 都说成"他点了一条收件通知"，表现就是"没有新通知也被送进收件历史页"。
        // ⚠ 不许反过来改成"Dart 侧取不到 id 就不跳"——"点了通知却什么都没发生"是这条链的
        // 原始缺陷（T83 判据③）；两个方向靠"原生说清是哪一种"分开，不是靠 Dart 猜。
        if (consumeOpenTargetFrom(intent)) {
            // 引擎这时候一定在（Activity 活着），所以这一发是推。冷启动那一路不推，见 onCreate 的注释。
            methodChannel?.invokeMethod("onFnthinkNotificationOpened", null)
        }
    }

    /**
     * 从 Intent 上接走那条配对链接（#176 片4）。返回**是否记了**。
     *
     * 只有真的记了才 `intent.data = null`：Intent 跟着 Activity 实例留下，不清的话下一次
     * recreate 会把**已经弹过一次的那条链接**再记一遍，而链接里带着一次性口令 ——
     * 重复弹层的代价不是难看，是把一枚 singleUse 的口令往"被人再看一眼"的方向推。
     * 判据（载荷名单、版本、口令形状、档位）全在 Dart 侧那一份契约读口里，这里不重判。
     */
    private fun consumePairLinkFrom(intent: Intent?): Boolean {
        val raw = intent?.dataString ?: return false
        if (!FnthinkPairLink.record(raw)) return false
        intent.data = null
        return true
    }

    /**
     * 从 Intent 上接走那枚 messageId（T83）。
     *
     * 接走之后立刻 `removeExtra`：Intent 是跟着 Activity 实例留下的，不清的话
     * 下一次 recreate 会把**已经跳过的那一条**再记一遍 —— 那副表现是"从桌面图标进来也跳到某条通知"。
     * 读的是 [FnthinkInboxDisplay.EXTRA_MESSAGE_ID] 这一个常量，不在这里重打字符串（两处字面量
     * 可以朝同一个方向写错，而那时测试仍然全绿）。
     *
     * ⚠ T125：回**是否真的接走了一枚 id**。`onNewIntent` 只在这为 true 时才推那一发讯号 ——
     * 每一个 Intent 都推的话，"从最近任务回来""点桌面图标"也会被 Dart 当成"他点了一条收件通知"。
     */
    private fun consumeOpenTargetFrom(intent: Intent?): Boolean {
        val messageId = intent?.getStringExtra(FnthinkInboxDisplay.EXTRA_MESSAGE_ID) ?: return false
        intent.removeExtra(FnthinkInboxDisplay.EXTRA_MESSAGE_ID)
        FnthinkOpenTarget.record(messageId)
        return true
    }

    override fun onDestroy() {
        // 用户真正结束任务时 UI isolate 即将消失：把收货权交给服务引擎。
        // 只认 isFinishing，配置变更（旋转/分屏重建）不算交班 —— 新 Activity 会重新起 UI 循环。
        if (isFinishing) FnthinkServiceEngine.setUiReceiveActive(false)
        try { unregisterReceiver(notificationReceiver) } catch (_: Exception) {}
        try { unregisterReceiver(deliveryReceiver) } catch (_: Exception) {}
        try { unregisterReceiver(batteryReceiver) } catch (_: Exception) {}
        activityJob.cancel()
        super.onDestroy()
    }

    /**
     * 根据当前语言偏好更新桌面应用名（最近任务）：
     * 中文 → 通知推送助手 | English → NoticeTransmit
     *
     * P2 加固：除 cold start 与手动切语言外，也会在 [onResume] 调用。
     * 原因是最近任务页（Recents）在部分 ROM 上使用 TaskDescription 快照，
     * 若语言在后台期间发生变化（系统语言跟随模式），仅冷启动更新会残留旧名称。
     */
    // 单参 TaskDescription(String) 从 API 33 起弃用；三参版本要同时给图标与色值，
    // 换了会改变最近任务卡片的观感 ⇒ 这里保留原行为，不为了消警告去改视觉。
    @Suppress("DEPRECATION")
    internal fun updateAppLabel() {
        val locale = prefs.getString("flutter.locale", defaultLocaleCode()) ?: defaultLocaleCode()
        val label = if (locale == "en") "NoticeTransmit" else "通知推送助手"
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                setTaskDescription(ActivityManager.TaskDescription(label))
            }
        } catch (_: Exception) {}
    }

    /**
     * P2：flutter.locale 缺失时的兜底语言。
     * 不再硬编码 "zh"，而是按系统语言推断，避免「系统英文 + flutter.locale 未写入」时
     * 最近任务页显示中文名。中文（含 zh-Hans/zh-Hant 等变体）→ zh，其余 → en。
     */
    internal fun defaultLocaleCode(): String {
        return try {
            val sysLang = resources.configuration.locales.get(0).language
            if (sysLang.equals("zh", ignoreCase = true)) "zh" else "en"
        } catch (_: Exception) {
            "zh"
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 冷启动时更新桌面应用名为当前语言
        updateAppLabel()
        // 校正桌面图标别名（zh/en），避免历史残留的英文别名导致最近任务页显示旧名称
        switchLocaleAlias()

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
        // 旧单 when（74 分支）已按域拆分至 channels/ 包，由 ChannelDispatcher 依序分发：
        // Permission（权限与系统跳转）→ Config（通道/规则/过滤/服务开关）→ Device（设备与桌面）
        // → File（导出/下载/安装）→ Stats（历史/计数/应用列表）→ Fnthink（幻念推送身份）。
        // 未消费方法回 notImplemented，与拆分前 else 分支行为一致。
        val dispatcher = ChannelDispatcher(
            listOf(
                PermissionChannelHandler(this),
                ConfigChannelHandler(this),
                ChannelMirrorInvalidationHandler(applicationContext),
                DeviceChannelHandler(this),
                FileChannelHandler(this),
                StatsChannelHandler(this),
                FnthinkChannelHandler(this),
                // 远程执行（片3c-5）：状态栏通知的显示/清理 + 那一格"被原生记下撤销"的读口。
                // ⚠ 放在**最后**：它是新加的一格，而未消费方法回 notImplemented 与拆分前一致 ——
                //   顺序只影响"谁先认领"，不影响别的域。
                RemoteExecChannelHandler(this),
                RemoteActionChannelHandler(applicationContext),
            )
        )
        methodChannel?.setMethodCallHandler { call, result ->
            if (!dispatcher.handle(call, result)) {
                result.notImplemented()
            }
        }

        // 白名单通知触发那一路：引擎在的时候原生能直接推一个「去问一次」的讯号，
        // 不在的时候那一条已经躺在队列里，等 Dart 装配好时自己取。
        // ⚠ 这里复用的是同一个 methodChannel（同一个 channel 名的**另一个方向**：
        //   上面那个 handler 是 Dart→原生，这个 invokeMethod 是原生→Dart，两侧互不冲突）。
        LocalRemoteCommandInbox.attach(methodChannel)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        // ⚠ 必须注销：静态槽持着一个已销毁的 engine 引用，之后每一次 offer 都会
        //   对着死引擎 invokeMethod。异常被 catch 住不崩，但那是每次通知白付一次开销。
        LocalRemoteCommandInbox.attach(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            PermissionOps.REQUEST_SMS_PERMISSION -> {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                methodChannel?.invokeMethod(
                    "onSmsPermissionResult",
                    mapOf("granted" to granted)
                )
            }
            PermissionOps.REQUEST_PHONE_PERMISSION -> {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                if (granted) {
                    // 授权后立即使 SIM 缓存失效，避免最长 60 秒内 SIM 识别仍为空
                    SimInfoHelper.invalidateCache()
                }
                methodChannel?.invokeMethod(
                    "onPhonePermissionResult",
                    mapOf("granted" to granted)
                )
            }
        }
    }

    // ── 自建应用通道（应用通道体系，与 webhook 分离）──

    /** 读取全部自建应用通道（明文镜像，secret 已脱敏），供设置页渲染 */
    /**
     * org.json 值 → MethodChannel 可编码的纯 Kotlin 结构。
     *
     * 直接把 `JSONObject`/`JSONArray` 交给 `result.success` 会让 StandardMessageCodec
     * 抛 `IllegalArgumentException("Unsupported value...")`（它只认 Map/List/基本类型），
     * 且异常发生在平台线程上。`toNativeJson` 的反向配套，成对维护。
     *
     * ⚠ 递归转换的**唯一作者**是 [JsonPlain]：这里只做转发。
     * 离线交接那条路（`HistoryCache.drainAll`）曾经自带一份不递归的写法，
     * 于是 `routedChannels` 那一格把交付整发打挂 —— 两份写法迟早再漂一次。
     */
    private fun jsonToPlain(value: Any?): Any? = JsonPlain.of(value)

    internal fun getAppChannels(): List<Map<String, Any?>> {
        val rows = mutableListOf<Map<String, Any?>>()
        val json = prefs.getString("flutter.app_channels", null)
        if (json.isNullOrEmpty()) return rows
        return try {
            val arr = org.json.JSONArray(json)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                val map = mutableMapOf<String, Any?>()
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    // 嵌套 config 必须转纯 Map，否则 codec 抛 Unsupported value
                    map[key] = jsonToPlain(obj.get(key))
                }
                rows.add(map)
            }
            rows
        } catch (e: Exception) {
            e.printStackTrace()
            rows
        }
    }

    /** 保存自建应用通道：加密全量（含 secret）+ 明文脱敏镜像，并通知服务刷新 */
    internal fun setAppChannels(channels: List<Map<String, Any?>>) {
        val arr = org.json.JSONArray()
        for (channel in channels) {
            // 递归转换嵌套 Map/List（config 内嵌对象），与 setNotificationRules 同规
            arr.put(toNativeJson(channel))
        }
        // B19：加密存储不可用 ⇒ 不写加密那份（写下去就是把 secret 落成明文）。
        if (SecurePrefs.isEncrypted(this)) {
            try {
                SecurePrefs.get(this).edit()
                    .putString("secure_app_channels", arr.toString())
                    .apply()
            } catch (e: Exception) {
                Log.e("MainActivity", "写入加密自建应用通道失败", e)
            }
        } else {
            Log.e("MainActivity", "refused to write app channels: secure storage unavailable")
        }
        val sanitized = org.json.JSONArray()
        for (i in 0 until arr.length()) {
            val obj = arr.getJSONObject(i)
            if (obj.has("secret")) obj.remove("secret")
            sanitized.put(obj)
        }
        prefs.edit()
            .putString("flutter.app_channels", sanitized.toString())
            .commit()
        notifyServiceConfigChanged()
    }

    /**
     * 从 MethodChannel 载荷还原「类型 + 运行时配置」。
     * `testAppChannel`（真发一条测试消息）与 6e 的 `probeAppChannelToken`（只换 token）
     * 必须还原出**同一个** cfg：两条路的凭据口径一旦分叉，探测说通而实发失败
     * （或反之）就没有可比性。返回 null = 未知的 app_type。
     */
    private fun appChannelTarget(
        configMap: Map<String, Any?>
    ): Pair<AppChannelSpec, AppChannelConfig>? {
        val appType = configMap["appType"]?.toString() ?: ""
        val spec = AppChannelRegistry.spec(appType) ?: return null
        val configObj = JSONObject()
        val rawConfig = configMap["config"]
        if (rawConfig is Map<*, *>) {
            for ((k, v) in rawConfig) if (v != null) configObj.put(k.toString(), v)
        }
        val base = AppChannelTokenHelper.normalizeBase(
            configMap["baseUrl"]?.toString() ?: "", spec.officialBase
        )
        val cfg = AppChannelConfig(
            id = "test", name = "test", type = appType,
            baseUrl = base, secret = configMap["secret"]?.toString() ?: "",
            config = configObj, messageFormat = "default", enabled = true,
        )
        return spec to cfg
    }

    /**
     * R374：测试/探测载荷里的通道归属 id。
     *
     * 空/缺省 = 未保存的新配置或老调用方：此时**不许**清任何连续失败计数（更不能按 URL 猜），
     * 否则在新建表单里「仅测试」一个和已存通道同 URL 的草稿会把那条通道的计数清零。
     */
    private fun channelIdOf(configMap: Map<String, Any?>): String =
        configMap["channelId"]?.toString()?.trim().orEmpty()

    /**
     * 6e 自建应用通道的**非侵入**健康探测：只走第一阶段（换 token），
     * 不向消息端点发任何东西。这样"进页面自动刷新通道状态"才不需要
     * 每次给全公司群发一条测试消息。
     *
     * ⚠ 故意**不查 `AppChannelTokenManager` 的缓存**：命中缓存的 token 只能证明
     * 曾经配对成功过，证明不了这组凭据现在还有效（企微/飞书都会在后台改 Secret、
     * 应用下架、IP 白名单变更）。代价是每次探测一个 gettoken 请求 —— 频控由
     * Dart 侧的 staleness（6h）与"仅启用通道"两道门挡着，不做轮询。
     */
    internal fun probeAppChannelToken(
        configMap: Map<String, Any?>,
        result: MethodChannel.Result
    ) {
        requestScope.launch(Dispatchers.IO) {
            val start = System.currentTimeMillis()
            val channelId = channelIdOf(configMap)
            val target = appChannelTarget(configMap)
            // 空串 = 探测通过；非空 = 失败原因（与 verifySmtp 同一口径）
            val reason = if (target == null) {
                I18n.msg("err.unknownAppChannel")
            } else {
                val (spec, cfg) = target
                try {
                    spec.fetchToken(cfg, cfg.baseUrl, okHttpClient)
                    ""
                } catch (e: AppChannelTokenManager.TokenFetchException) {
                    e.message ?: I18n.msg("err.tokenFetch")
                } catch (e: Exception) {
                    e.message ?: e.javaClass.simpleName
                }
            }
            // 换 token 成功（countsAsSendEvidence=true）⇒ 按 family:id 清发送侧连续失败计数。
            if (reason.isEmpty() && channelId.isNotEmpty()) {
                ChannelAvailability.clearFailures(applicationContext, "app", channelId)
            }
            withContext(Dispatchers.Main) {
                result.success(
                    mapOf(
                        "reachable" to reason.isEmpty(),
                        "latencyMs" to (System.currentTimeMillis() - start).toInt(),
                        "reason" to reason,
                        // B15：换 token 成功已经真认证过一次，可达本身就是发送侧证据
                        // （自动切回判据读的就是这个布尔，见 `ChannelHealthStore.record`）。
                        "countsAsSendEvidence" to reason.isEmpty(),
                    )
                )
            }
        }
    }

    /**
     * 自建应用通道测试发送（两阶段：token → 消息端点）。
     * configMap：base_url/secret/config{...}/appType（wecom_app|feishu_app）
     *
     * ⚠ 结论回主线程再 success：`MethodChannel.Result` 不是线程安全的，从 IO 线程直接
     * 回复会让这一次调用的结论**静默丢失**（Dart 侧一直等在 await 上，表现是"点了测试
     * 没反应"）。原先四个出口各自 success、且都在 IO 线程上，现收敛成一个出口一次回复。
     */
    internal fun testAppChannel(configMap: Map<String, Any?>, result: MethodChannel.Result) {
        requestScope.launch(Dispatchers.IO) {
            val channelId = channelIdOf(configMap)
            val outcome = try {
                val target = appChannelTarget(configMap)
                if (target == null) {
                    false to I18n.msg("err.unknownAppChannel")
                } else {
                    val (spec, cfg) = target
                    val base = cfg.baseUrl
                    val content = I18n.msg("test.appChannelMessage") +
                        "\n\n" + I18n.msgf(
                            "test.deviceLine",
                            PrefsHelper.deviceName.ifEmpty { android.os.Build.MODEL },
                        )
                    val token = runBlocking {
                        AppChannelTokenManager.getToken(
                            cfg.type,
                            cfg.type + "+" + cfg.secret,
                            AppChannelTokenManager.TokenFetcher {
                                spec.fetchToken(cfg, base, okHttpClient)
                            },
                        )
                    }
                    val (url, headers) = spec.sendTarget(cfg, base, token)
                    // T247：uuid 用当下时间派生——同一发「仅测试」连点两次由服务端 1 小时窗口去重
                    val payload = spec.buildPayload(cfg, content, false, "test_${System.currentTimeMillis()}".take(50))
                    val request = Request.Builder()
                        .url(url)
                        .post(payload.toRequestBody("application/json; charset=utf-8".toMediaType()))
                    for ((k, v) in headers) request.addHeader(k, v)
                    RedirectPolicy.execute(okHttpClient, request.build()).use { response ->
                        // 响应按 host 解析：qyapi→errcode 语义、open.feishu.cn→code 语义
                        val parseResult = parseTestResponse(WebhookPayloadBuilder.detectType(url), response)
                        (WebhookResponseParser.isTestSuccess(parseResult.status)) to
                            parseResult.message
                    }
                }
            } catch (e: RedirectPolicy.Refused) {
                // B14 续：测试与真实推送同一套重定向裁决 —— 拒跟直接回原因，别套成「测试异常」
                false to (e.message ?: I18n.msg("err.redirectNoLocation"))
            } catch (e: AppChannelTokenManager.TokenFetchException) {
                false to (e.message ?: I18n.msg("err.tokenFetch"))
            } catch (e: Exception) {
                false to I18n.msgf("test.exception", e.message)
            }
            // 测试发送成功 = 这条通道当前确实通 ⇒ 按 family:id 重置原生连续失败计数。
            if (outcome.first && channelId.isNotEmpty()) {
                ChannelAvailability.clearFailures(applicationContext, "app", channelId)
            }
            withContext(Dispatchers.Main) {
                result.success(
                    mapOf("success" to outcome.first, "message" to outcome.second)
                )
            }
        }
    }

    internal fun saveWebhookUrls(urls: List<String>) {
        val jsonArray = org.json.JSONArray(urls)
        prefs.edit().putString("flutter.webhook_urls", jsonArray.toString()).apply()
    }

    internal fun getWebhookChannels(): List<Map<String, Any?>> {
        val channelsJson = prefs.getString("flutter.webhook_channels", null)
        val result = mutableListOf<Map<String, Any?>>()

        if (!channelsJson.isNullOrEmpty()) {
            try {
                val jsonArray = org.json.JSONArray(channelsJson)
                for (i in 0 until jsonArray.length()) {
                    val obj = jsonArray.getJSONObject(i)
                    val map = mutableMapOf<String, Any?>()
                    val keys = obj.keys()
                    while (keys.hasNext()) {
                        val key = keys.next()
                        map[key] = obj.get(key)
                    }
                    result.add(map)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        if (result.isEmpty()) {
            val urlsJson = prefs.getString("flutter.webhook_urls", null)
            if (!urlsJson.isNullOrEmpty()) {
                try {
                    val jsonArray = org.json.JSONArray(urlsJson)
                    for (i in 0 until jsonArray.length()) {
                        val url = jsonArray.getString(i)
                        if (url.isNotEmpty()) {
                            result.add(mapOf("url" to url, "enabled" to true))
                        }
                    }
                } catch (_: Exception) {}
            }
        }

        if (result.isEmpty()) {
            val singleUrl = prefs.getString("flutter.webhook_url", "") ?: ""
            if (singleUrl.isNotEmpty()) {
                result.add(mapOf("url" to singleUrl, "enabled" to true))
            }
        }

        return result
    }

    internal fun setWebhookChannels(channels: List<Map<String, Any?>>) {
        val jsonArray = org.json.JSONArray()
        val enabledUrls = mutableListOf<String>()
        for (channel in channels) {
            // 注意：JSONObject(Map) 会把 null 值序列化为字符串 "null"，
            // 导致原生端把未设置的 secret / message_template 误读为非空值（签名错误、模板异常）。
            // 因此显式过滤 null 字段后再序列化。
            val obj = org.json.JSONObject()
            for ((k, v) in channel) {
                if (v != null) obj.put(k, v)
            }
            jsonArray.put(obj)
            val url = channel["url"]?.toString() ?: ""
            val enabled = channel["enabled"] as? Boolean ?: true
            if (enabled && url.isNotEmpty()) {
                enabledUrls.add(url)
            }
        }

        // 完整通道配置（含 secret / message_template）→ 加密存储（C2）。
        // 与 flutter_secure_storage 同文件同密钥，Flutter 端亦可读取。
        // B19：加密存储不可用 ⇒ 不写加密那份（写下去就是把 secret 落成明文）。
        if (SecurePrefs.isEncrypted(this)) {
            try {
                SecurePrefs.get(this).edit()
                    .putString("secure_webhook_channels", jsonArray.toString())
                    .apply()
            } catch (e: Exception) {
                Log.e("MainActivity", "写入加密 webhook 通道失败", e)
            }
        } else {
            Log.e("MainActivity", "refused to write webhook channels: secure storage unavailable")
        }

        // 明文副本仅存脱敏数据（剔除 secret），供 URL 同步与低版本原生端兜底，
        // 不再让 Webhook 签名密钥以明文 XML 持久化。
        val sanitized = org.json.JSONArray()
        for (i in 0 until jsonArray.length()) {
            val obj = jsonArray.getJSONObject(i)
            if (obj.has("secret")) obj.remove("secret")
            sanitized.put(obj)
        }
        prefs.edit()
            .putString("flutter.webhook_channels", sanitized.toString())
            .putString("flutter.webhook_urls", org.json.JSONArray(enabledUrls).toString())
            .commit()
        PrefsHelper.webhookUrls = enabledUrls
        NotificationMonitorService.webhookUrls = enabledUrls
        notifyServiceConfigChanged()
    }

    internal fun saveDeviceName(name: String) {
        prefs.edit().putString("flutter.device_name", name).apply()
        try {
            val file = java.io.File(filesDir, "device_name.txt")
            file.writeText(name)
        } catch (_: Exception) {}
    }

    internal fun readDeviceNameFromFile(): String {
        return try {
            val file = java.io.File(filesDir, "device_name.txt")
            if (file.exists()) file.readText().trim() else ""
        } catch (_: Exception) {
            ""
        }
    }

    /**
     * 全量扫描已安装应用（包名 / 显示名 / 是否系统应用）。
     *
     * ⚠️ **必须在后台线程调用**：`getInstalledApplications` + 逐应用 `getApplicationLabel`
     * 在 300+ 应用的设备上耗时可达 2 秒，放到 UI 线程会直接卡死界面。
     * 调用方（[StatsChannelHandler]）已改用 `Dispatchers.IO` 并回主线程回调。
     */
    /**
     * 上一次扫描是否"因权限被拒而返回空"（供调用方决定是否清缓存，与瞬时失败区分）。
     *
     * ⚠ **只用于清缓存，不许并进 [appListPermissionState]** —— 记死拒绝会让「用户后来在 ROM
     * 权限页里给的权限」永远不生效（本机静态信号恒 `UNKNOWN`，没有任何信号能纠回来）。
     * 推导与两台真机实测见 [appListPermissionState] 的 KDoc（B65）。
     */
    @Volatile
    internal var lastAppListScanDenied = false
        private set

    internal fun getInstalledApps(): List<Map<String, Any?>> {
        lastAppListScanDenied = false
        // 明确的拒绝态：不枚举、不补足。国产 ROM 会在首次真实枚举时弹系统授权框，
        // 而这里已经拿到拒绝信号，没有任何理由再去触发它。
        if (!AppListVisibility.shouldScan(appListPermissionState())) {
            lastAppListScanDenied = true
            return emptyList()
        }
        val pm = packageManager
        val apps = pm.getInstalledApplications(0)
        val primary = mutableListOf<Map<String, Any?>>()
        for (appInfo in apps) {
            try {
                val appName = pm.getApplicationLabel(appInfo).toString()
                val packageName = appInfo.packageName
                val isSystemApp = (appInfo.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0
                primary.add(
                    mapOf(
                        "packageName" to packageName,
                        "appName" to appName,
                        "isSystemApp" to isSystemApp
                    )
                )
            } catch (_: Exception) {
            }
        }
        // 桌面 Activity 查询：Flyme 等机型的「读取应用列表」限制**只过滤枚举接口**，
        // 这里仍能拿到 100+ 条 —— 所以它只能作为"已确认可读后的标签补全"，
        // 绝不可当作可读证据或拒绝态的兜底数据源（见下方 fromScan 与 ㊸ 的实测记录）。
        var launcherCount = 0
        val secondary = mutableListOf<Map<String, Any?>>()
        try {
            val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(intent, 0)
            }
            launcherCount = list.size
            for (ri in list) {
                try {
                    val ai = ri.activityInfo ?: continue
                    val appInfo = ai.applicationInfo
                    secondary.add(
                        mapOf(
                            "packageName" to ai.packageName,
                            "appName" to ri.loadLabel(pm).toString(),
                            "isSystemApp" to (((appInfo?.flags ?: 0) and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0)
                        )
                    )
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
        // ⚠ 定论只看**枚举**计数：Flyme 拒绝态下 getInstalledApplications=0，而桌面 Activity
        // 仍有 121 条（真机实测）。旧代码在这里直接把桌面结果 merge 回来，等于绕过系统的
        // "拒绝"，用户看到的正是那 121 个桌面应用 —— 这是本次修复的核心一刀。
        if (AppListVisibility.fromScan(primary.size) == AppListState.DENIED) {
            lastAppListScanDenied = true
            return emptyList()
        }
        // 已确认可读：桌面查询此时只用于补全标签/条目（正常设备枚举已全量，不会进这分支）
        return if (primary.size >= launcherCount) {
            primary.sortedBy { it["appName"].toString().lowercase() }
        } else {
            InstalledAppsMerger.merge(primary, secondary)
        }
    }

    /** 清空应用列表缓存。权限被拒时必须调用：缓存里可能留着拒前采到的全量清单。 */
    internal fun clearInstalledAppsCache() {
        prefs.edit()
            .remove("flutter.installed_apps_cache")
            .remove("flutter.installed_apps_cache_time")
            .apply()
    }

    internal fun saveInstalledAppsCache(apps: List<Map<String, Any?>>) {
        try {
            val jsonArray = org.json.JSONArray()
            for (app in apps) {
                val obj = JSONObject(app)
                jsonArray.put(obj)
            }
            prefs.edit()
                .putString("flutter.installed_apps_cache", jsonArray.toString())
                .putLong("flutter.installed_apps_cache_time", System.currentTimeMillis())
                .apply()
        } catch (e: Exception) {
            Log.e("MainActivity", "保存应用列表缓存失败", e)
        }
    }

    /**
     * 应用列表缓存是否仍然新鲜（默认 24 小时）。
     *
     * 应用增删是低频事件，进筛选页时优先复用缓存可避免每次全量扫描（300+ 应用约 2 秒）；
     * 用户主动下拉刷新时传 `force=true` 绕过本判断。
     */
    internal fun isInstalledAppsCacheFresh(): Boolean {
        val cachedAt = prefs.getLong("flutter.installed_apps_cache_time", 0L)
        if (cachedAt <= 0L) return false
        val hasData = !prefs.getString("flutter.installed_apps_cache", null).isNullOrEmpty()
        return hasData && (System.currentTimeMillis() - cachedAt) < INSTALLED_APPS_CACHE_TTL_MS
    }

    internal fun getCachedInstalledApps(): List<Map<String, Any?>> {
        val json = prefs.getString("flutter.installed_apps_cache", null) ?: return emptyList()
        val list = mutableListOf<Map<String, Any?>>()
        try {
            val jsonArray = org.json.JSONArray(json)
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val map = mutableMapOf<String, Any?>()
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    map[key] = obj.get(key)
                }
                list.add(map)
            }
        } catch (_: Exception) {
        }
        return list
    }

    internal fun getAppNameByPackage(packageName: String): String {
        return try {
            val pm = packageManager
            val appInfo = pm.getApplicationInfo(packageName, 0)
            pm.getApplicationLabel(appInfo).toString()
        } catch (e: Exception) {
            packageName
        }
    }

    /**
     * 「读取已安装应用列表」的三态权限状态。**必须无副作用**：启动期权限检查链路会调用它，
     * 而国产 ROM（MIUI/澎湃OS）会在首次真实枚举时弹系统授权框，所以这里只读静态信号、不扫描。
     *
     * ⚠️ 2026-09-23 真机实测（MEIZU 21 / Android 16，探针 `AppListPermissionProbeTest`）
     * 推翻了旧实现的两条前提，故整体重写：
     *  1. `AppOpsManager.permissionToOp(QUERY_ALL_PACKAGES)` 返回 **null**（AOSP 未给它建 appop
     *     映射），而旧代码在此 `?: return true`（取不到 AppOps 服务时也是）⇒ 权限页在**所有**
     *     Android 11+ 设备上恒显"已授予"，与系统的拒绝无关。这就是维护者报的假阳性主因，
     *     而且与同函数 catch 里那句"检查失败保守判为未授予"自相矛盾。
     *  2. 旧探测 `hasQueryAllPackagesEffective()` 以"桌面 Activity 可见数 ≥ 20"为判据，而拒绝态下
     *     实测 `getInstalledApplications=0` / `queryIntentActivities(LAUNCHER)=121` ⇒ 它在拒绝态下
     *     照样判"已授予"，其数据源还被 `getInstalledApps()` 当"补足"用，于是"系统明确拒绝、
     *     应用仍列出 121 个桌面应用"。该函数已删除；裁决改由纯函数 [AppListVisibility] 负责。
     *
     * ⚠️ **这里刻意不读 [lastAppListScanDenied]（B65 的结论，2026-12-13 两台真机实测）**：
     *  两台机的 `permissionToOp` 都是 null（小米上 `appops get … QUERY_ALL_PACKAGES` 直接回
     *  `No operations.`）⇒ 静态信号永远 `UNKNOWN`，唯一的拒绝证据只可能来自扫描本身。把它并进来
     *  就等于「记死」：用户在 ROM 权限页里把「读取应用列表」改回允许之后，应用没有任何信号能把
     *  那个记忆改回来（Flutter 侧缓存清不掉、进程重启才恢复）。
     *  现行做法是**每次都重新问一次系统**；实测两台机都**不会重弹系统框**（不存在"每进一次页就弹
     *  一次框"的死循环），所以这次白枚举的代价可以忽略，换来的是"用户给权限后立刻生效"：
     *   - MEIZU 21 / Flyme 12.7 / Android 16：拒绝后再枚举 ⇒ 返回 0 条，页面落到自己的引导态
     *     （点引导按钮跳「通知推送助手」应用详情页，不是系统框）；改回允许 ⇒ 下一次枚举立刻回到 92 条。
     *   - Xiaomi 2410DPN6CC / HyperOS V816 / Android 17：拒绝后再枚举同样**不弹框**，但枚举**不是
     *     返回空** —— 现场两次量到列表少 11 条（217 → 206），系统只在 logcat 留一行
     *     `MIUILOG- Permission Denied getInstalledApplications`，**数据照给**。列表非空 ⇒ Dart 侧
     *     `newApps.isEmpty` 的判据不成立 ⇒ **不进引导态**（这是 B69 登记的已知限制）。
     *     ⚠️ 2026-12-13 晚复核：**那 11 条差复现不了也归因不了** —— 允许态与拒绝态各抓一遍包名集合，
     *     两次得到的 209 个包**完全相同**；`com.android.settings`、桌面应用在拒绝态都照常可见；
     *     `dumpsys package` 里 `QUERY_ALL_PACKAGES` 的 install 权限位始终 `granted=true`，
     *     `checkSelfPermission` 这条路也读不到拒绝。⇒ **任何"必有应用缺席"的哨兵判据都不成立**，
     *     B69 不做代码修复（别再试），只留档：这台 ROM 的拒绝是"日志拒绝、数据照给"，
     *     应用侧没有可靠信号。改回允许 ⇒ 下一次刷新立刻回到 217 条（不需要重启）。
     *  代价与收益对比如下，别把这条改回"记住拒绝"：
     *   - 记住 ⇒ 少一次白枚举，但用户后来给的那次权限永远不生效（本机无任何信号可纠）；
     *   - 不记 ⇒ 拒绝期间每次进页白枚举一次（本地系统调用，不弹框不联网），换来自愈。
     *  守卫：`AppListPermissionRatchetTest` 钉住本函数正文不许出现 `lastAppListScanDenied`。
     */
    internal fun appListPermissionState(): AppListState {
        val applies = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
        // 只查自身包的声明，不触发应用列表枚举（任何状态下都成功，安全）
        val declared = try {
            packageManager
                .getPackageInfo(packageName, PackageManager.GET_PERMISSIONS)
                .requestedPermissions
                ?.contains(android.Manifest.permission.QUERY_ALL_PACKAGES) == true
        } catch (e: Exception) {
            false
        }
        @Suppress("DEPRECATION")
        val mode: Int? = try {
            val appOps = getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager
            val op = AppOpsManager.permissionToOp(
                android.Manifest.permission.QUERY_ALL_PACKAGES
            )
            if (appOps == null || op == null) {
                null // 没有映射 / 没有服务：是"不知道"，不是"已授予"
            } else {
                appOps.checkOpNoThrow(op, Process.myUid(), packageName)
            }
        } catch (e: Exception) {
            null // 读数失败同样退回 UNKNOWN，由扫描定论；绝不默认放行
        }
        return AppListVisibility.fromAppOp(applies, declared, mode)
    }

    /**
     * 布尔视图，供 `canQueryAllPackages` 通道方法使用（应用筛选页据此决定"要不要去枚举"）。
     *
     * ⚠ 它的语义是"**允许去扫描**"，不是"已授予"：只有明确拒绝才拦下来，UNKNOWN 必须放行一次
     * 扫描才能定论（扫描只发生在用户主动进入筛选页时，正是该弹系统框的位置）。
     * 权限页要显示"是否已授予"请用 [appListPermissionState] / `getAppListPermissionState`。
     */
    internal fun canQueryAllPackages(): Boolean =
        AppListVisibility.shouldScan(appListPermissionState())

    /** 跨端契约（通道方法 `getAppListPermissionState`）：granted / denied / unknown。 */
    internal fun getAppListPermissionState(): String = appListPermissionState().wire()

    internal fun setEnabledPackages(packages: List<String>) {
        val jsonArray = org.json.JSONArray(packages)
        prefs.edit().putString("flutter.enabled_packages", jsonArray.toString()).apply()
        notifyServiceConfigChanged()
    }

    internal fun getEnabledPackages(): List<String> {
        val json = prefs.getString("flutter.enabled_packages", null) ?: return emptyList()
        val list = mutableListOf<String>()
        try {
            val jsonArray = org.json.JSONArray(json)
            for (i in 0 until jsonArray.length()) {
                list.add(jsonArray.getString(i))
            }
        } catch (_: Exception) {
        }
        return list
    }

    internal fun setAppFilter(packages: List<String>, mode: String) {
        val jsonArray = org.json.JSONArray(packages)
        prefs.edit().putString("flutter.enabled_packages", jsonArray.toString()).apply()
        prefs.edit().putString("flutter.app_filter_mode", mode).apply()
        notifyServiceConfigChanged()
    }

    internal fun getAppFilterMode(): String {
        return prefs.getString("flutter.app_filter_mode", "allow") ?: "allow"
    }

    internal fun setBlacklistKeywords(keywords: List<String>) {
        val jsonArray = org.json.JSONArray(keywords)
        prefs.edit().putString("flutter.blacklist_keywords", jsonArray.toString()).apply()
        notifyServiceConfigChanged()
    }

    internal fun getBlacklistKeywords(): List<String> {
        val json = prefs.getString("flutter.blacklist_keywords", null) ?: return emptyList()
        val list = mutableListOf<String>()
        try {
            val jsonArray = org.json.JSONArray(json)
            for (i in 0 until jsonArray.length()) {
                list.add(jsonArray.getString(i))
            }
        } catch (_: Exception) {
        }
        return list
    }

    internal fun setWhitelistKeywords(keywords: List<String>) {
        val jsonArray = org.json.JSONArray(keywords)
        prefs.edit().putString("flutter.whitelist_keywords", jsonArray.toString()).apply()
        notifyServiceConfigChanged()
    }

    /**
     * 把 MethodChannel 解码出的 Map/List 递归转换为 org.json 结构。
     *
     * ⚠ JSONObject.put(String, Object) 不会把 Collection/Map 自动转成 JSONArray/JSONObject：
     * 嵌套的 List<Map> 会被当作原始对象存入，序列化时走 toString() 变成带引号的
     * Java 字符串（如 "[{id=..., type=...}]"），原生端 optJSONArray() 读回恒为 null。
     * 历史教训：setNotificationRules 曾因此丢失 conditions/actions，
     * 导致原生规则引擎永远匹配不到任何规则（聚合推送等全部规则动作失效）。
     */
    private fun toNativeJson(v: Any?): Any? = when (v) {
        null -> null
        is Map<*, *> -> org.json.JSONObject().apply {
            for ((k, value) in v) {
                val key = k as? String ?: continue
                val converted = toNativeJson(value)
                if (converted != null) put(key, converted)
            }
        }
        is List<*> -> org.json.JSONArray().apply {
            for (item in v) {
                toNativeJson(item)?.let { put(it) }
            }
        }
        else -> v
    }

    internal fun setNotificationRules(rules: List<Map<String, Any?>>) {
        try {
            val jsonArray = org.json.JSONArray()
            for (rule in rules) {
                // 必须经 toNativeJson 递归转换：规则含嵌套 conditions/actions，
                // 直接 put 解码出的 List<Map> 会让条件在序列化后不可解析（见函数注释）。
                jsonArray.put(toNativeJson(rule))
            }
            prefs.edit()
                .putString("flutter.notification_rules", jsonArray.toString())
                .apply()
            notifyServiceConfigChanged()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    internal fun getWhitelistKeywords(): List<String> {
        val json = prefs.getString("flutter.whitelist_keywords", null) ?: return emptyList()
        val list = mutableListOf<String>()
        try {
            val jsonArray = org.json.JSONArray(json)
            for (i in 0 until jsonArray.length()) {
                list.add(jsonArray.getString(i))
            }
        } catch (_: Exception) {
        }
        return list
    }

    internal fun clearNotificationRecords() {
        prefs.edit().remove("flutter.notification_records").apply()
        // ⚠ 这里**不**重置当日计数（T131）：那一句话说的是"今天推出去几发"，
        //   与历史页上还留着几行是两件事。把删记录当成"今天没推过"来抹平，
        //   就是让一个作者替另一个口径撒谎。
    }

    internal fun getBatteryStatus(): Map<String, Any?> {
        return try {
            val batteryManager = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
            val level = batteryManager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            val chargingStatus = batteryManager.getIntProperty(BatteryManager.BATTERY_PROPERTY_STATUS)
            val isCharging = chargingStatus == BatteryManager.BATTERY_STATUS_CHARGING ||
                chargingStatus == BatteryManager.BATTERY_STATUS_FULL
            mapOf(
                "level" to level,
                "isCharging" to isCharging,
                "status" to chargingStatus
            )
        } catch (e: Exception) {
            mapOf(
                "level" to -1,
                "isCharging" to false,
                "status" to -1,
                "error" to e.message
            )
        }
    }

    internal fun setBatterySetting(key: String, value: Boolean) {
        val prefsKey = "flutter.$key"
        prefs.edit().putBoolean(prefsKey, value).apply()
        notifyServiceConfigChanged()
    }

    fun setTemperatureSetting(key: String, value: Boolean) {
        prefs.edit().putBoolean("flutter.$key", value).apply()
        notifyServiceConfigChanged()
    }

    /** 短信监听配置写入（key 已含类型语义：sms_monitor_enabled/sms_code_monitor_enabled 为布尔，sms_sim_filter 为字符串） */
    internal fun setSmsSetting(key: String, value: Any?) {
        val prefsKey = "flutter.$key"
        when (value) {
            is Boolean -> prefs.edit().putBoolean(prefsKey, value).apply()
            is String -> prefs.edit().putString(prefsKey, value).apply()
            else -> Log.w("MainActivity", "setSmsSetting 不支持的值类型: $value")
        }
    }

    /**
     * 当前可用的 SIM 卡数量（用于"监听卡"选项是否置灰）。
     * 优先读已插入的活跃订阅数（需 READ_PHONE_STATE）；无权限/异常/读不到时
     * 回退硬件卡槽数（无需权限），保证单卡设备总能被识别。
     */
    internal fun getSimCardCount(): Int {
        // 已插入的活跃卡
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
            try {
                val sm = getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                val list = sm?.activeSubscriptionInfoList
                if (!list.isNullOrEmpty()) return list.size
            } catch (_: SecurityException) {
            } catch (_: Exception) {
            }
        }
        // 回退：硬件卡槽数
        return try {
            val tm = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            when {
                tm == null -> 1
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> tm.activeModemCount
                else ->
                    @Suppress("DEPRECATION")
                    tm.phoneCount
            }
        } catch (_: Exception) {
            1
        }
    }

    internal fun startNotificationListener() {
        try {
            // 开启监听：仅置位持久化开关并通知服务，绝不禁用组件（避免系统撤销通知访问权限）
            setMonitoringEnabledPref(true)
            val intent = Intent(this, NotificationMonitorService::class.java)
            intent.action = NotificationMonitorService.ACTION_SET_MONITORING
            intent.putExtra(NotificationMonitorService.EXTRA_MONITORING_ENABLED, true)
            startService(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    internal fun stopNotificationListener() {
        try {
            // 关闭监听：只关闭转发/前台，保留组件启用以不丢失通知访问权限
            setMonitoringEnabledPref(false)
            val intent = Intent(this, NotificationMonitorService::class.java)
            intent.action = NotificationMonitorService.ACTION_SET_MONITORING
            intent.putExtra(NotificationMonitorService.EXTRA_MONITORING_ENABLED, false)
            startService(intent)
            Log.i("MainActivity", "Notification monitoring disabled (component kept enabled)")
        } catch (e: Exception) {
            Log.e("MainActivity", "stopNotificationListener failed", e)
        }
        // 真机现象：点了停止，状态栏那枚「正在监听通知」还在。两条来路都要堵：
        // ① 服务已被 ROM 回收 ⇒ 上面那一发 ACTION 没人收，stopForeground 永远不会发生；
        // ② 停止那一刻还有在途推送（见 NotificationMonitorService.updateForegroundNotification 的守卫）。
        // 这里按同一个 id 直接撤一次 —— 服务还活着时 applyMonitoringState(false) 本来也会撤，
        // 这只是一枚双保险，不改变「监听组件保持启用」的语义。
        // ⚠ 幻念收件还开着时这条通知归它用（两个功能共用同一条常驻通知）——
        //   此时撤掉会在前台服务还活着的情况下抹掉它的通知，所以只让服务自己按
        //   foregroundWanted 重算（上面那一发 ACTION 会做）。
        try {
            if (!FnthinkPresenceAlarm(this).receiveEnabled()) {
                (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                    ?.cancel(NotificationMonitorService.FOREGROUND_ID)
            }
        } catch (e: Exception) {
            Log.w("MainActivity", "cancel foreground notification failed", e)
        }
    }

    internal fun setMonitoringEnabledPref(enabled: Boolean) {
        try {
            val prefs = getSharedPreferences(
                NotificationMonitorService.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            prefs.edit().putBoolean(
                NotificationMonitorService.PREF_MONITORING_ENABLED,
                enabled
            ).apply()
        } catch (e: Exception) {
            e.printStackTrace()
        }
        NotificationMonitorService.monitoringEnabled = enabled
    }

    internal fun isMonitoringEnabled(): Boolean {
        return try {
            val prefs = getSharedPreferences(
                NotificationMonitorService.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            if (prefs.contains(NotificationMonitorService.PREF_MONITORING_ENABLED)) {
                prefs.getBoolean(NotificationMonitorService.PREF_MONITORING_ENABLED, false)
            } else {
                // 键缺失 = 用户从未手动开关过监听（新装 / 数据恢复 / 清过 pref）。
                // 此时以监听器是否真的绑定为准，否则服务在正常转发而首页显示「未运行」。
                // 注意：服务侧 readMonitoringEnabled() 的缺失兜底刻意取 true（保投递），
                // 两处默认值语义不同且都必须保留，故此处不做统一常量。
                NotificationMonitorService.isConnected
            }
        } catch (e: Exception) {
            false
        }
    }

    internal fun notifyServiceConfigChanged() {
        try {
            val intent = Intent(this, NotificationMonitorService::class.java)
            intent.action = NotificationMonitorService.ACTION_UPDATE_CONFIG
            startService(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    internal fun getDownloadDirectory(): String {
        val downloadsDir = android.os.Environment.getExternalStoragePublicDirectory(
            android.os.Environment.DIRECTORY_DOWNLOADS
        )
        val appDir = java.io.File(downloadsDir, "FnthinkNotice")
        if (!appDir.exists()) {
            appDir.mkdirs()
        }
        return appDir.absolutePath
    }

    // 文件选择器保存
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveContent: String = ""
    private val SAVE_FILE_REQUEST_CODE = 9001

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SAVE_FILE_REQUEST_CODE) {
            val uri = data?.data
            if (resultCode == RESULT_OK && uri != null) {
                try {
                    contentResolver.openOutputStream(uri)?.use { outputStream ->
                        outputStream.write(pendingSaveContent.toByteArray(Charsets.UTF_8))
                        outputStream.flush()
                    }
                    pendingSaveResult?.success(mapOf("success" to true, "message" to I18n.msg("export.success")))
                } catch (e: Exception) {
                    pendingSaveResult?.success(mapOf("success" to false, "message" to I18n.msgf("export.writeFailed", e.message)))
                }
            } else {
                pendingSaveResult?.success(mapOf("success" to false, "message" to I18n.msg("export.canceled")))
            }
        }
        if (requestCode == PICK_DIR_REQUEST_CODE) {
            val uri = data?.data
            if (resultCode == RESULT_OK && uri != null) {
                try {
                    // 持久化读写授权：跨进程重启后仍可写入该目录。
                    // 只申请读/写这两位——其余授权位传给 takePersistableUriPermission
                    // 会抛 IllegalArgumentException。
                    val granted = data.flags
                    if (granted and Intent.FLAG_GRANT_WRITE_URI_PERMISSION != 0) {
                        contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                        )
                    } else if (granted and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0) {
                        contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    } else {
                        // 两位都没授（部分 SAF 实现如此）按失败处理，否则会留下
                        // 「本次能写、重启后失效」的静默降级
                        error("SAF 未授予读写权限")
                    }
                    prefs.edit().putString(KEY_ARCHIVE_DIR_URI, uri.toString()).apply()
                    pendingPickDirResult?.success(uri.toString())
                } catch (e: Exception) {
                    pendingPickDirResult?.success(null)
                }
            } else {
                pendingPickDirResult?.success(null)
            }
            pendingPickDirResult = null
        }
    }

    internal fun saveFileWithPicker(fileName: String, content: String, result: MethodChannel.Result) {
        pendingSaveResult = result
        pendingSaveContent = content
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        startActivityForResult(intent, SAVE_FILE_REQUEST_CODE)
    }

    // ===== 推送历史自动归档目录（P1）：SAF 目录选择 + 持久化授权 + 归档文件写入 =====

    private var pendingPickDirResult: MethodChannel.Result? = null
    private val PICK_DIR_REQUEST_CODE = 9002

    /** 弹出系统目录选择器（ACTION_OPEN_DOCUMENT_TREE），选择后持久化读写授权 */
    internal fun pickArchiveDirectory(result: MethodChannel.Result) {
        pendingPickDirResult = result
        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), PICK_DIR_REQUEST_CODE)
    }

    /** 当前持久化的归档目录 treeUri（未设置返回 null） */
    internal fun getPersistedArchiveDir(): String? =
        prefs.getString(KEY_ARCHIVE_DIR_URI, null)

    /** 恢复默认：清除持久化目录与授权 */
    internal fun clearArchiveDir() {
        val saved = prefs.getString(KEY_ARCHIVE_DIR_URI, null) ?: return
        try {
            contentResolver.releasePersistableUriPermission(
                Uri.parse(saved),
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
        } catch (_: Exception) {
        }
        prefs.edit().remove(KEY_ARCHIVE_DIR_URI).apply()
    }

    /**
     * 向持久化目录写入归档 JSON（存在同名文件则覆盖）。
     * 归档实际内容较大，Flutter 前台归档路径调用；后台 WorkManager isolate
     * 无该 MethodChannel handler，调用方需自行回退应用专属目录。
     */
    internal fun writeArchiveFile(fileName: String, content: String): Map<String, Any> {
        val saved = prefs.getString(KEY_ARCHIVE_DIR_URI, null)
            ?: return mapOf("success" to false, "message" to I18n.msg("export.noArchiveDir"))
        return try {
            val treeUri = Uri.parse(saved)
            val docId = android.provider.DocumentsContract.getTreeDocumentId(treeUri)
            val dirUri = android.provider.DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
            // 先查找同名文件，存在则直接覆盖写入
            var targetUri: Uri? = null
            val childrenUri =
                android.provider.DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)
            contentResolver.query(
                childrenUri,
                arrayOf(
                    android.provider.DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    android.provider.DocumentsContract.Document.COLUMN_DISPLAY_NAME
                ),
                null, null, null
            )?.use { c ->
                while (c.moveToNext()) {
                    if (c.getString(1) == fileName) {
                        targetUri =
                            android.provider.DocumentsContract.buildDocumentUriUsingTree(treeUri, c.getString(0))
                        break
                    }
                }
            }
            val fileUri = targetUri ?: android.provider.DocumentsContract.createDocument(
                contentResolver, dirUri, "application/json", fileName
            )
            if (fileUri == null) {
                return mapOf("success" to false, "message" to I18n.msg("export.createFileFailed"))
            }
            contentResolver.openOutputStream(fileUri, "wt")?.use { os ->
                os.write(content.toByteArray(Charsets.UTF_8))
                os.flush()
            } ?: return mapOf("success" to false, "message" to I18n.msg("export.openStreamFailed"))
            mapOf("success" to true, "message" to "OK")
        } catch (e: Exception) {
            mapOf("success" to false, "message" to I18n.msgf("export.writeFailed", e.message))
        }
    }

    internal fun toggleNotificationListenerService(force: Boolean = false) {
        val pm = packageManager
        val component = ComponentName(this, NotificationMonitorService::class.java)
        if (force) {
            // S3：先禁用再启用——组件已处于 ENABLED 时单纯 set ENABLED 是无操作，
            // 系统不会重新绑定；disable→enable 状态变化才会触发 NotificationManagerService
            // 重新绑定监听器（进程被强杀后系统可能不自动重绑，小米等 ROM 未授予自启动时
            // 会拦截系统的自动拉起，表现为重开 App 也读不到任何通知）。
            pm.setComponentEnabledSetting(
                component,
                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                android.content.pm.PackageManager.DONT_KILL_APP
            )
        }
        // 确保组件处于启用状态（历史版本可能曾被禁用），以便系统能重新绑定通知监听器
        pm.setComponentEnabledSetting(
            component,
            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            android.content.pm.PackageManager.DONT_KILL_APP
        )
    }

    // 可选应用图标：17 图标 × 2 语言 = 34 个别名
    // key 格式: "iconKey_locale" 例如 "blue_zh"、"default_en"
    internal fun getIconAliases(): Map<String, ComponentName> = mapOf(
        "default_zh" to ComponentName(packageName, "$packageName.LauncherDefaultZh"),
        "default_en" to ComponentName(packageName, "$packageName.LauncherDefaultEn"),
        "blue_zh" to ComponentName(packageName, "$packageName.LauncherBlueZh"),
        "blue_en" to ComponentName(packageName, "$packageName.LauncherBlueEn"),
        "cyan_zh" to ComponentName(packageName, "$packageName.LauncherCyanZh"),
        "cyan_en" to ComponentName(packageName, "$packageName.LauncherCyanEn"),
        "teal_zh" to ComponentName(packageName, "$packageName.LauncherTealZh"),
        "teal_en" to ComponentName(packageName, "$packageName.LauncherTealEn"),
        "mint_zh" to ComponentName(packageName, "$packageName.LauncherMintZh"),
        "mint_en" to ComponentName(packageName, "$packageName.LauncherMintEn"),
        "green_zh" to ComponentName(packageName, "$packageName.LauncherGreenZh"),
        "green_en" to ComponentName(packageName, "$packageName.LauncherGreenEn"),
        "yellow_zh" to ComponentName(packageName, "$packageName.LauncherYellowZh"),
        "yellow_en" to ComponentName(packageName, "$packageName.LauncherYellowEn"),
        "orange_zh" to ComponentName(packageName, "$packageName.LauncherOrangeZh"),
        "orange_en" to ComponentName(packageName, "$packageName.LauncherOrangeEn"),
        "red_zh" to ComponentName(packageName, "$packageName.LauncherRedZh"),
        "red_en" to ComponentName(packageName, "$packageName.LauncherRedEn"),
        "pink_zh" to ComponentName(packageName, "$packageName.LauncherPinkZh"),
        "pink_en" to ComponentName(packageName, "$packageName.LauncherPinkEn"),
        "rose_zh" to ComponentName(packageName, "$packageName.LauncherRoseZh"),
        "rose_en" to ComponentName(packageName, "$packageName.LauncherRoseEn"),
        "purple_zh" to ComponentName(packageName, "$packageName.LauncherPurpleZh"),
        "purple_en" to ComponentName(packageName, "$packageName.LauncherPurpleEn"),
        "indigo_zh" to ComponentName(packageName, "$packageName.LauncherIndigoZh"),
        "indigo_en" to ComponentName(packageName, "$packageName.LauncherIndigoEn"),
        "brown_zh" to ComponentName(packageName, "$packageName.LauncherBrownZh"),
        "brown_en" to ComponentName(packageName, "$packageName.LauncherBrownEn"),
        "gray_zh" to ComponentName(packageName, "$packageName.LauncherGrayZh"),
        "gray_en" to ComponentName(packageName, "$packageName.LauncherGrayEn"),
        "graphite_zh" to ComponentName(packageName, "$packageName.LauncherGraphiteZh"),
        "graphite_en" to ComponentName(packageName, "$packageName.LauncherGraphiteEn"),
        "black_zh" to ComponentName(packageName, "$packageName.LauncherBlackZh"),
        "black_en" to ComponentName(packageName, "$packageName.LauncherBlackEn"),
    )

    internal fun getAliasKey(icon: String): String {
        val locale = prefs.getString("flutter.locale", defaultLocaleCode()) ?: defaultLocaleCode()
        return "${icon}_${if (locale == "en") "en" else "zh"}"
    }

    /** 上一次实际生效的桌面启动器别名（供 onResume 跳过重复的 34 次 binder 调用） */
    @Volatile
    private var appliedLauncherAlias: android.content.ComponentName? = null

    /**
     * 从旧 alias 启动、目标 alias 不同时，不能当场禁用旧的那一枚
     * （会把承载当前任务的那枚组件干掉，系统把用户送回桌面）。
     * 这里记一笔，等 onStop（应用已不可见）再做全量收敛。
     */
    @Volatile
    private var pendingAliasSweep = false

    /** 当前任务的启动组件——只有本应用的 activity-alias 才算数。 */
    private fun launchAliasFlatten(): String? {
        val component = intent?.component ?: return null
        return if (getIconAliases().values.any { it == component }) {
            component.flattenToString()
        } else {
            null
        }
    }

    /**
     * 安全切换：从旧 alias 启动的那一程只启用目标，把「禁用其余」延迟到 onStop。
     * 其余形状（应用内跳转 / 已从目标 alias 启动）仍走原来的全量收敛。
     */
    private fun applyLauncherAliasSafely(target: android.content.ComponentName) {
        if (
            LauncherAliasPolicy.mustDeferDisable(
                launchAliasFlatten(),
                target.flattenToString(),
            )
        ) {
            try {
                packageManager.setComponentEnabledSetting(
                    target,
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
                appliedLauncherAlias = target
                pendingAliasSweep = true
                return
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
        applyLauncherAlias(target)
    }

    /** 切换启动器别名：34 个 activity-alias（17 图标 × 2 语言）逐个改启用态 */
    private fun applyLauncherAlias(target: android.content.ComponentName) {
        val pm = packageManager
        for (comp in getIconAliases().values) {
            pm.setComponentEnabledSetting(
                comp,
                if (comp == target) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                } else {
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                },
                PackageManager.DONT_KILL_APP
            )
        }
        appliedLauncherAlias = target
    }

    internal fun changeLauncherIcon(icon: String) {
        try {
            val key = getAliasKey(icon)
            val aliases = getIconAliases()
            applyLauncherAliasSafely(aliases[key] ?: aliases["default_zh"]!!)
            prefs.edit().putString("flutter.selected_icon", icon).apply()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    internal fun switchLocaleAlias() {
        try {
            val icon = prefs.getString("flutter.selected_icon", "default") ?: "default"
            val key = getAliasKey(icon)
            val aliases = getIconAliases()
            val target = aliases[key] ?: aliases["default_zh"]!!
            // 别名未变则整段跳过：本方法每次 onResume 都会跑，逐次发 34 个
            // setComponentEnabledSetting binder 调用会明显拖慢回前台
            if (appliedLauncherAlias == target) return
            applyLauncherAliasSafely(target)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    internal fun getLauncherIcon(): String {
        return prefs.getString("flutter.selected_icon", "default") ?: "default"
    }

    /**
     * 一键添加桌面小部件（Android 8.0+ 通过 requestPinAppWidget 弹出系统确认框）。
     * 先预检 isRequestPinAppWidgetSupported：不支持的桌面（部分厂商 Launcher）直接返回
     * false，Flutter 侧据此转入当前品牌的分步引导，而不是无反馈失败。
     * @param wide true 请求 4×2 宽规格，false 请求 2×2 规格。
     * @return 是否成功发起请求（Android < 8.0 或 Launcher 不支持时返回 false）
     */
    internal fun requestPinWidget(wide: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val manager = android.appwidget.AppWidgetManager.getInstance(this)
            val clazz = if (wide) PushToggleWidgetWideProvider::class.java
            else PushToggleWidgetProvider::class.java
            val component = android.content.ComponentName(this, clazz)
            if (!manager.isRequestPinAppWidgetSupported()) return false
            val callback = PendingIntent.getBroadcast(
                this,
                0,
                Intent(this, clazz)
                    .setAction(PushToggleWidgetProvider.ACTION_UPDATE_WIDGET),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            manager.requestPinAppWidget(component, null, callback)
        } catch (e: Exception) {
            Log.e("MainActivity", "requestPinWidget 失败", e)
            false
        }
    }

    /**
     * 当前桌面是否支持"一键添加小部件"（requestPinAppWidget）。
     * Android < 8.0 或 Launcher 不支持时返回 false，供 Flutter 侧决定展示品牌引导。
     * 注意：该预检与具体规格无关（无参 API），wide 参数仅为 channel 契约对称保留。
     */
    internal fun isPinWidgetSupported(wide: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            android.appwidget.AppWidgetManager.getInstance(this)
                .isRequestPinAppWidgetSupported()
        } catch (_: Exception) {
            false
        }
    }

    /**
     * 使用系统下载器（DownloadManager）下载更新 APK。
     * 下载到公共 Download/FnthinkNotice 目录，无需存储权限；进度在通知栏可见，
     * 应用内通过 getSystemDownloadProgress 轮询同步进度条。
     * @return downloadId（String，MethodChannel 避免 Long 精度丢失），失败返回 null
     */
    internal fun startSystemDownload(url: String, fileName: String, title: String): String? {
        if (url.isEmpty()) return null
        return try {
            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val request = DownloadManager.Request(Uri.parse(url)).apply {
                setTitle(title)
                setDescription(fileName)
                setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                )
                setMimeType("application/vnd.android.package-archive")
                setAllowedOverMetered(true)
                setAllowedOverRoaming(true)
                setDestinationInExternalPublicDir(
                    Environment.DIRECTORY_DOWNLOADS,
                    "FnthinkNotice/$fileName"
                )
            }
            dm.enqueue(request).toString()
        } catch (e: Exception) {
            Log.e("MainActivity", "startSystemDownload failed", e)
            null
        }
    }

    /** 查询系统下载器任务状态与进度（Flutter 侧轮询，用于应用内进度条）。 */
    internal fun querySystemDownloadProgress(id: Long): Map<String, Any?> {
        if (id < 0) return mapOf("status" to -1, "progress" to 0.0)
        return try {
            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val cursor = dm.query(DownloadManager.Query().setFilterById(id))
            if (cursor != null && cursor.moveToFirst()) {
                val status = cursor.getInt(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)
                )
                val bytes = cursor.getLong(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
                )
                val total = cursor.getLong(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
                )
                val reason = if (status == DownloadManager.STATUS_FAILED) {
                    cursor.getInt(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_REASON))
                } else {
                    0
                }
                cursor.close()
                mapOf(
                    "status" to status,
                    "bytesDownloaded" to bytes,
                    "totalBytes" to total,
                    "progress" to if (total > 0) bytes.toDouble() / total else 0.0,
                    "reason" to reason,
                    "reasonText" to downloadErrorReasonText(reason),
                )
            } else {
                cursor?.close()
                mapOf("status" to -1, "progress" to 0.0)
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "querySystemDownloadProgress failed", e)
            mapOf("status" to -1, "progress" to 0.0)
        }
    }

    /** DownloadManager.COLUMN_REASON 失败码 → 可读文案（用于诊断下载失败原因）。 */
    internal fun downloadErrorReasonText(reason: Int): String = when (reason) {
        DownloadManager.ERROR_UNKNOWN -> I18n.msg("download.unknown")
        DownloadManager.ERROR_FILE_ERROR -> I18n.msg("download.fileError")
        DownloadManager.ERROR_UNHANDLED_HTTP_CODE -> I18n.msg("download.httpStatus")
        DownloadManager.ERROR_HTTP_DATA_ERROR -> I18n.msg("download.dataError")
        DownloadManager.ERROR_TOO_MANY_REDIRECTS -> I18n.msg("download.redirects")
        DownloadManager.ERROR_INSUFFICIENT_SPACE -> I18n.msg("download.space")
        DownloadManager.ERROR_DEVICE_NOT_FOUND -> I18n.msg("download.deviceNotFound")
        DownloadManager.ERROR_CANNOT_RESUME -> I18n.msg("download.cannotResume")
        DownloadManager.ERROR_FILE_ALREADY_EXISTS -> I18n.msg("download.exists")
        // 以下常量在部分 SDK 的 android.jar 中缺失，直接使用官方稳定数值
        1010 -> I18n.msg("download.blocked")
        1011 -> I18n.msg("download.cannotOverwrite")
        1012 -> I18n.msg("download.notFound")
        else -> "reason=$reason"
    }

    /** 获取系统下载器已下载 APK 的本地文件路径（用于 open_filex 打开安装）。 */
    internal fun getDownloadedApkPath(id: Long): String? {
        if (id < 0) return null
        return try {
            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val cursor = dm.query(DownloadManager.Query().setFilterById(id))
            if (cursor != null && cursor.moveToFirst()) {
                val status = cursor.getInt(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)
                )
                val localUri = cursor.getString(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI)
                )
                cursor.close()
                if (status == DownloadManager.STATUS_SUCCESSFUL && !localUri.isNullOrEmpty()) {
                    val uri = Uri.parse(localUri)
                    if (uri.scheme == "file") uri.path else localUri
                } else {
                    null
                }
            } else {
                cursor?.close()
                null
            }
        } catch (e: Exception) {
            null
        }
    }

    // ========== 更新包完整性校验（P0 安全加固，决策逻辑见 ApkSignatureVerifier） ==========

    /**
     * 把下载文件暂存到应用私有目录，返回**将被校验并安装的同一份文件**。
     *
     * 校验与安装必须是同一份：若校验原始 uri、安装 uri，二者之间存在文件被替换的
     * TOCTOU 窗口；暂存到应用私有目录（其他应用不可写）后二者合一，彻底消除该窗口。
     */
    private fun stageVerifiedCopy(id: Long, uri: Uri): File? {
        return try {
            val dir = File(filesDir, "update").apply { mkdirs() }
            val out = File(dir, "verified_$id.apk")
            if (out.exists()) out.delete()
            contentResolver.openInputStream(uri)?.use { input ->
                out.outputStream().use { output -> input.copyTo(output) }
            } ?: return null
            if (out.length() <= 0L) {
                out.delete()
                null
            } else out
        } catch (e: Exception) {
            Log.e("MainActivity", "暂存更新包用于校验失败", e)
            null
        }
    }

    /** 校验 APK 完整性（签名一致 + 非降级版本）。供 Dart 侧安装前调用。 */
    internal fun verifyApkSignature(apkPath: String): ApkSignatureVerifier.VerifyResult =
        ApkSignatureVerifier.verify(this, apkPath)

    /**
     * 通过系统安装器安装系统下载器下载的 APK。
     * Android 10+ 优先使用 content uri（MediaStore），旧版本回退 file uri。
     * @return (是否成功启动安装流程, 失败原因) —— 失败原因用 I18n 双语文案，
     *         供 Dart 侧透传到 UI（原生文案随 App 语言切换）。
     */
    internal fun installSystemDownload(id: Long): Pair<Boolean, String?> {
        if (id < 0) return false to I18n.updateInstallFailed()
        // 安装未知来源应用权限（Android 8.0+），缺失时引导用户去开启
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName")
                    )
                )
            } catch (e: Exception) {
                // 部分厂商缺少该设置入口，直接放行尝试安装
            }
            return false to I18n.updateInstallPermissionNeeded()
        }
        return try {
            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val cursor = dm.query(DownloadManager.Query().setFilterById(id))
            if (cursor != null && cursor.moveToFirst()) {
                val status = cursor.getInt(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)
                )
                if (status != DownloadManager.STATUS_SUCCESSFUL) {
                    cursor.close()
                    return false to I18n.updateDownloadNotReady()
                }
                val mediaUri = try {
                    cursor.getString(
                        cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_MEDIAPROVIDER_URI)
                    )
                } catch (e: Exception) {
                    null
                }
                val localUri = cursor.getString(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI)
                )
                cursor.close()
                val uri: Uri = when {
                    !mediaUri.isNullOrEmpty() -> Uri.parse(mediaUri)
                    !localUri.isNullOrEmpty() -> Uri.parse(localUri)
                    else -> return false to I18n.updateDownloadNotReady()
                }
                // 暂存到应用私有目录：后续【校验与安装同一份文件】，消除 TOCTOU 窗口
                val staged = stageVerifiedCopy(id, uri)
                if (staged == null) {
                    Log.e("MainActivity", "系统下载器安装被拦截：${I18n.updateSigUnverifiable()}")
                    return false to I18n.updateSigUnverifiable()
                }
                val result = ApkSignatureVerifier.verify(this, staged.absolutePath)
                if (!result.valid) {
                    Log.e("MainActivity", "系统下载器安装被拦截：${result.detail}")
                    // 校验失败的安装包可能是被篡改的，删除暂存副本以防误装
                    try {
                        staged.delete()
                    } catch (_: Exception) {
                    }
                    return false to result.detail
                }
                // 安装已校验的暂存副本（FileProvider 授权，避免 Android 7+ file:// 暴露异常）
                val installUri = FileProvider.getUriForFile(
                    this, "$packageName.fileprovider", staged
                )
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(installUri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivity(intent)
                true to null
            } else {
                cursor?.close()
                false to I18n.updateDownloadNotReady()
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "系统下载器安装异常", e)
            false to I18n.updateInstallFailed()
        }
    }

    /**
     * 通道健康探测（P2）：普通 webhook 走轻量 HEAD（任何 HTTP 响应 = 连通；网络失败 =
     * 不可达）；幻念端点 URL 由 [ChannelHealthProbe] 改打非侵入 `/probe`（POST + Bearer），
     * 避免 POST-only 端点上 HEAD 永远 405、清不掉发送侧失败计数。
     */
    internal fun probeChannelHealth(
        url: String,
        result: MethodChannel.Result,
        channelId: String? = null,
    ) {
        requestScope.launch(Dispatchers.IO) {
            val probe = ChannelHealthProbe.probe(url)
            // 探测能不能当**发送侧**的救免证据，判据在 `ProbeResult.countsAsSendEvidence()`
            // 一处（B15）。原来这里只判 `reachable`，而 `reachable` 把 401/405 这类
            // 「端点活着、这一发过不去」也算成功 ⇒ 凭据填错的通道每次自动探测都被救回主通道：
            // 主备锁存失效、推送继续失败、徽标却显示正常。
            // 徽标仍然用 `reachable`（那是"连不连得上"，与"这一发过不过得了"是两个问题）。
            // R374：按通道 `family:id` 精确清计数，不再按 URL 扫。未保存的新配置没有
            // channelId（空）⇒ 不清，免得拿同一个 URL 的测试把已保存通道的计数清掉。
            if (probe.countsAsSendEvidence()) {
                val id = channelId?.trim().orEmpty()
                if (id.isNotEmpty()) {
                    ChannelAvailability.clearFailures(applicationContext, "webhook", id)
                }
            }
            withContext(Dispatchers.Main) {
                result.success(
                    mapOf(
                        "reachable" to probe.reachable,
                        "latencyMs" to probe.latencyMs,
                        "httpCode" to probe.httpCode,
                        // B15 的第二出口：徽标读 `reachable`（连不连得上），自动切回判据读
                        // 这个布尔（这一发过不过得了）。判据只有一处，Dart 不再自己从
                        // httpCode 反推一份 2xx/3xx —— 两处写法迟早漂开。
                        "countsAsSendEvidence" to probe.countsAsSendEvidence(),
                        // 失败原因分类（ASCII wire 值，Dart 侧翻成人话）；可达时为 null。
                        "failureKind" to probe.failureKind?.wire,
                    )
                )
            }
        }
    }

    /**
     * 手动测试路径读响应体的**唯一**入口（R16）。
     *
     * R10 只给真实推送那一路（`NetworkClient.sendOnce`）加了封顶读取；「测试这条通道」
     * 这一路原先是 `response.body.string()` —— OkHttp 会把**整份**响应体读进一个 String。
     * 端点地址是用户自己配的：一个回 200 + 几百 MB 的端点（或被反代 / 认证门户接管后回
     * 一整页错误 HTML）就能在点一下测试按钮时把进程撑爆，而且界面在那之前不会有任何提示。
     *
     * 这里与真实推送同口径：封顶读 1 MiB（[ResponseBodyReader.readCapped]），并把
     * 「被截断」如实交给解析器（2xx 被截断 ⇒ 无法确认送达，不再判成功）。
     * 六个调用点（`testWebhook` 5 处 + `testAppChannel` 1 处）都走这一份，不各自读体。
     */
    private fun parseTestResponse(
        type: WebhookPayloadBuilder.WebhookType,
        response: Response,
    ): WebhookResponseParser.ParseResult {
        val (body, bodyTruncated) = ResponseBodyReader.readCapped(response.body)
        return WebhookResponseParser.parse(
            type, response.code, body, bodyTruncated = bodyTruncated
        )
    }

    internal fun testWebhook(
        url: String,
        secret: String?,
        result: MethodChannel.Result,
        // 原 extraConfig 形参已删（roadmap D4 / ㊷）：Dart 侧只传 url/secret/channelType，
        // 它永远收到 null，且发送层也从不需要它。
        channelType: String? = null,
        /** T188 片1：通道上存着的请求方法（缺省/词表外 ⇒ POST，与真实推送同一裁决口径）。 */
        httpMethod: String? = null,
        /** T188 片1 第②刀：通道上存着的自定义请求头（同样按描述符与白名单裁决）。 */
        headers: Map<String, String>? = null,
        /** R374：通道归属 id；空/缺省（未保存的新配置）不清任何连续失败计数。 */
        channelId: String? = null,
    ) {
        requestScope.launch(Dispatchers.IO) {
            val (success, message, signed) = try {
                val deviceName = PrefsHelper.deviceName.ifEmpty { Build.MODEL }
                // 身份由调用方贯穿（第 4 步）：用户在通道里显式选过类型时必须按该类型判定，
                // 只有"自动识别"(空/auto) 才回退 host 猜测。此前这里无条件 detectType(url)，
                // 自建 Gotify / 私有 ntfy（host 不在表内）会被降级成 GENERIC ⇒ 业务码规则失效，
                // 于是「测试按钮说成功、真实推送却按错的平台判定」。
                val webhookType = channelType
                    ?.takeUnless { it.isBlank() || it == "auto" }
                    ?.let { ChannelRegistry.typeByStoredToken(it) }
                    ?: WebhookPayloadBuilder.detectType(url)
                val chatId = WebhookPayloadBuilder.extractChatIdFromUrl(url)

                // 标签取自 I18n（双语）：此前这里是 12 臂中文字面量，
                // 与 I18n.channelName 构成"同一个名字两处真相"
                val typeLabel = I18n.channelName(webhookType)

                if (webhookType == WebhookPayloadBuilder.WebhookType.NTFY) {
                    // ntfy：header 模式——body 为纯文本，标题/鉴权走 HTTP header
                    val payload = WebhookPayloadBuilder.buildTestPayload(webhookType, deviceName)
                    val requestBuilder = Request.Builder()
                        .url(url)
                        .post(payload.toRequestBody("text/plain; charset=utf-8".toMediaType()))
                        .addHeader("Title", I18n.testTitle())
                    if (!secret.isNullOrEmpty()) {
                        requestBuilder.addHeader("Authorization", "Bearer $secret")
                    }
                    val request = requestBuilder.build()
                    RedirectPolicy.execute(okHttpClient, request).use { response ->
                        val parseResult = parseTestResponse(webhookType, response)
                        Triple(
                            WebhookResponseParser.isTestSuccess(parseResult.status),
                            parseResult.message,
                            false
                        )
                    }
                } else if (webhookType == WebhookPayloadBuilder.WebhookType.GOTIFY) {
                    // Gotify：POST {server}/message?token=...（token 走测试页 secret 输入框）
                    val payload = WebhookPayloadBuilder.buildTestPayload(webhookType, deviceName)
                    val targetUrl = url.trimEnd('/') + "/message" +
                        if (!secret.isNullOrEmpty()) "?token=" + java.net.URLEncoder.encode(secret, "UTF-8") else ""
                    val request = Request.Builder()
                        .url(targetUrl)
                        .post(payload.toRequestBody("application/json; charset=utf-8".toMediaType()))
                        .build()
                    RedirectPolicy.execute(okHttpClient, request).use { response ->
                        val parseResult = parseTestResponse(webhookType, response)
                        Triple(
                            WebhookResponseParser.isTestSuccess(parseResult.status),
                            parseResult.message,
                            false
                        )
                    }
                } else if (webhookType == WebhookPayloadBuilder.WebhookType.SERVER_CHAN) {
                    // Server酱：POST form（application/x-www-form-urlencoded），内容不进 URL
                    val formBody = WebhookPayloadBuilder.buildServerChanFormBody(
                        title = I18n.testTitle(),
                        content = I18n.testContent(),
                        deviceName = deviceName
                    )
                    val request = Request.Builder()
                        .url(url)
                        .post(formBody.toRequestBody("application/x-www-form-urlencoded; charset=utf-8".toMediaType()))
                        .addHeader("User-Agent", "NotificationMonitor/1.0")
                        .build()
                    RedirectPolicy.execute(okHttpClient, request).use { response ->
                        val parseResult = parseTestResponse(webhookType, response)
                        Triple(
                            WebhookResponseParser.isTestSuccess(parseResult.status),
                            parseResult.message,
                            false
                        )
                    }
                } else if (webhookType == WebhookPayloadBuilder.WebhookType.PUSH_PLUS) {
                    // PushPlus：POST JSON，token 注入 body
                    val token = WebhookPayloadBuilder.extractTokenFromUrl(url)
                    if (token.isEmpty()) {
                        Triple(false, I18n.pushPlusTokenMissing(), false)
                    } else {
                        val payload = WebhookPayloadBuilder.buildPushPlusPayload(
                            title = I18n.testTitle(),
                            content = I18n.testContent(),
                            deviceName = deviceName,
                            time = "",
                            token = token
                        )
                        val request = Request.Builder()
                            .url(url)
                            .post(payload.toRequestBody("application/json; charset=utf-8".toMediaType()))
                            .addHeader("User-Agent", "NotificationMonitor/1.0")
                            .build()
                        RedirectPolicy.execute(okHttpClient, request).use { response ->
                            val parseResult = parseTestResponse(webhookType, response)
                            Triple(
                                WebhookResponseParser.isTestSuccess(parseResult.status),
                                parseResult.message,
                                false
                            )
                        }
                    }
                } else {
                    val payload = WebhookPayloadBuilder.buildTestPayload(webhookType, deviceName, chatId)

                    // 调用签名器（与正式推送走同一套签名逻辑）
                    val signedReq = WebhookSigner.sign(webhookType, url, payload, secret)

                    val body = signedReq.payload.toRequestBody("application/json; charset=utf-8".toMediaType())
                    // 方法按描述符裁决，口径与 `ChannelDispatch.plan` 一致：这一档只对通用
                    // webhook 开放，平台通道即便存着怪值也照 POST 发 —— 测试按钮与真实推送
                    // 必须同口径，否则"测试说成功、真发是另一种形状"（T188 片1）。
                    val resolvedMethod = HttpMethods.normalize(httpMethod).let { normalized ->
                        if (ChannelRegistry.spec(webhookType).transport.httpMethodOptions
                                .contains(normalized)
                        ) normalized else HttpMethods.DEFAULT
                    }
                    val requestBuilder = Request.Builder()
                        .url(signedReq.url)
                        .addHeader("User-Agent", "NotificationMonitor/1.0")
                    // GET/HEAD 不能带请求体（OkHttp 直接抛）：正文仍照常签名，只是不进请求
                    if (HttpMethods.isBodyless(resolvedMethod)) {
                        requestBuilder.method(resolvedMethod, null)
                    } else {
                        requestBuilder.method(resolvedMethod, body)
                    }
                    for ((k, v) in signedReq.headers) {
                        requestBuilder.addHeader(k, v)
                    }
                    // T188 片1 第②刀：自定义头——只有描述符给这一档的通道才带，且已过白名单；
                    // 与真实推送同一口径，否则"测试按钮说成功、真发被网关拒"。
                    if (ChannelRegistry.spec(webhookType).transport.customHeaders) {
                        for ((k, v) in HttpHeaders.normalize(headers)) {
                            requestBuilder.addHeader(k, v)
                        }
                    }
                    val request = requestBuilder.build()

                    RedirectPolicy.execute(okHttpClient, request).use { response ->
                        val parseResult = parseTestResponse(webhookType, response)

                        val signedLabel = if (!secret.isNullOrEmpty()) I18n.msg("test.signedLabel") else ""
                        val detail = "$typeLabel$signedLabel HTTP ${response.code} · ${parseResult.status.name}"
                        val fullMessage = "$detail\n${parseResult.message.take(300)}"

                        Triple(
                            WebhookResponseParser.isTestSuccess(parseResult.status),
                            fullMessage,
                            !secret.isNullOrEmpty()
                        )
                    }
                }
            } catch (e: RedirectPolicy.Refused) {
                // B14 续：测试与真实推送同一套重定向裁决。测试原来吃 OkHttp 缺省跟随，
                // 302 会跟到 200 报成功 —— 测试绿、推送红，方向相反的假绿。
                Triple(false, e.message ?: I18n.msg("err.redirectNoLocation"), !secret.isNullOrEmpty())
            } catch (e: Exception) {
                Triple(
                    false,
                    I18n.msgf("err.pushException", e.message ?: e.javaClass.simpleName),
                    !secret.isNullOrEmpty(),
                )
            }

            // 手动测试成功是"这条通道现在确实通"的直接证据：按 family:id 精确清掉原生
            // 连续失败计数，让下一次自动转发重新参与路由。没有 channelId（未保存的草稿）
            // 不清 —— 不能按 URL 猜，同 URL 的另一条已存通道不该被草稿的测试救回来。
            if (success) {
                val id = channelId?.trim().orEmpty()
                if (id.isNotEmpty()) {
                    ChannelAvailability.clearFailures(applicationContext, "webhook", id)
                }
            }

            withContext(Dispatchers.Main) {
                try {
                    result.success(mapOf(
                        "success" to success,
                        "message" to message,
                        "signed" to signed
                    ))
                } catch (e: Exception) {
                    result.error("TEST_ERROR", message, null)
                }
            }
        }
    }

    /** MethodChannel 载荷 → `EmailSender.EmailConfig`（测试与探测共用一份解析，键名漂移只此一处） */
    private fun emailConfigOf(configMap: Map<String, Any?>): EmailSender.EmailConfig =
        EmailSender.EmailConfig(
            smtpHost = configMap["smtpHost"]?.toString() ?: "",
            // 缺省端口 / 传输方式取自描述符（EmailChannelSpec）：此前这里是第三处写死的
            // 465 / true（另两处是描述符与 Dart 模型的兜底常量），改一处就出现
            // "测试按 A 发、实发按 B 发"。
            smtpPort = (configMap["smtpPort"] as? Number)?.toInt() ?: EmailChannelSpec.DEFAULT_PORT,
            username = configMap["username"]?.toString() ?: "",
            password = configMap["password"]?.toString() ?: "",
            fromEmail = configMap["fromEmail"]?.toString() ?: "",
            toEmails = (configMap["toEmail"]?.toString() ?: "")
                .split(",")
                .map { it.trim() }
                .filter { it.isNotEmpty() },
            useSSL = configMap["useSSL"]?.let { it != false } ?: EmailChannelSpec.DEFAULT_USE_SSL
        )

    /**
     * 6e 邮件通道的**非侵入**健康探测：SMTP 握手 + 认证，不投递。
     * 触发约束见 [EmailSender.verifyConnection]：**不得做成轮询**。
     * 允许的三个触发点（T115 决定二拍的）：用户进页面 / 回到前台那一轮（stale-only，
     * 只有过了时效的才发）/ 用户显式下拉或点「测试」。认证失败之后 Dart 侧还会再挡一道
     * 冷却（`ChannelProbeService.authCooldown`），免得密码错着被反复前后台撞到厂商封禁。
     */
    internal fun verifySmtp(configMap: Map<String, Any?>, result: MethodChannel.Result) {
        requestScope.launch(Dispatchers.IO) {
            val config = emailConfigOf(configMap)
            val start = System.currentTimeMillis()
            val outcome = EmailSender.verifyConnection(config)
            // SMTP 握手 + 认证成功（countsAsSendEvidence=true）⇒ 按 family:id 清计数。
            val channelId = channelIdOf(configMap)
            if (outcome.ok && channelId.isNotEmpty()) {
                ChannelAvailability.clearFailures(applicationContext, "email", channelId)
            }
            withContext(Dispatchers.Main) {
                result.success(
                    mapOf(
                        "reachable" to outcome.ok,
                        "latencyMs" to (System.currentTimeMillis() - start).toInt(),
                        "reason" to outcome.message,
                        // B15：SMTP 握手 + 认证成功同样是发送侧证据（这一族没有 HTTP 码）。
                        "countsAsSendEvidence" to outcome.ok,
                        // T115 护栏②：这一族只有认证失败会引来厂商临时封禁，而 Dart 侧
                        // 看不见异常类型，所以由这里明说一个布尔，而不是让它去猜那句中文。
                        "authFailure" to outcome.authFailure,
                    )
                )
            }
        }
    }

    internal fun testEmail(configMap: Map<String, Any?>, result: MethodChannel.Result) {
        requestScope.launch(Dispatchers.IO) {
            val channelId = channelIdOf(configMap)
            try {
                val config = emailConfigOf(configMap)

                val (success, message) = EmailSender.sendTestEmail(config)
                // 测试邮件成功 ⇒ 按 family:id 清掉原生连续失败计数。
                if (success && channelId.isNotEmpty()) {
                    ChannelAvailability.clearFailures(applicationContext, "email", channelId)
                }
                withContext(Dispatchers.Main) {
                    result.success(mapOf("success" to success, "message" to message))
                }
            } catch (e: Exception) {
                withContext(Dispatchers.Main) {
                    result.success(mapOf("success" to false, "message" to I18n.msgf("err.testEmailException", e.message)))
                }
            }
        }
    }

    /**
     * 缓存未送达的通知记录（Flutter 引擎未就绪时使用）。
     *
     * T133 量级②尾巴：旧写法把记录塞在一份 SP 数组里，上限 200、满了丢最旧、
     * 每条通知全量重写整根数组 —— 队列里躺的是这些记录的唯一副本，"满了丢最旧"
     * 就是静默销毁还没交付的历史。现走 [PendingRecordCache]（行文件 + 资源字节闸 +
     * 丢弃计数并入 #94-A 同一条横幅出口），与 [HistoryCache] 同一口径。
     */
    internal fun cacheNotificationRecord(data: String) {
        try {
            PendingRecordCache.append(
                applicationContext,
                org.json.JSONObject(data),
            )
        } catch (e: Exception) {
            Log.w("MainActivity", "缓存未送达通知记录失败", e)
        }
    }

    /**
     * 批量导入缓存的未送达通知记录。
     *
     * ⚠ 确认制：**Dart 回 true（已落库）才算交付**。`invokeMethod` 一发出去就当成功
     * （旧写法）有两个丢失面：Dart 侧写库失败、以及"引擎回包之前进程被杀"——
     * 两种情况下记录都已从队列删掉，而库里没有，通知内容就永久消失。
     *
     * 逐条投递，第一条失败就停手：库被锁时后面每条都要等满 busy_timeout，
     * 继续跑只会把 onResume 拖长；没交付的原样留在队列里，下次 resume 再交。
     */
    internal fun flushCachedNotificationRecords() {
        if (flushRunning) return
        flushRunning = true
        requestScope.launch {
            try {
                // 读队列文件是 IO；invokeMethod 必须在主线程（requestScope 就是 Main）。
                val records = withContext(Dispatchers.IO) {
                    PendingRecordCache.readAll(applicationContext)
                }
                val deliveredIds = mutableListOf<String>()
                for (json in records) {
                    val channel = methodChannel ?: break
                    if (!invokeDartAndAwait(channel, json.toMap())) break
                    deliveredIds.add(json.optString("id"))
                }
                // 只把**已确认落库**的那些从队里排除：交付期间新 append 进来的记录不能被顺手抹掉
                withContext(Dispatchers.IO) {
                    PendingRecordCache.writeBack(applicationContext, deliveredIds)
                }
            } catch (e: Exception) {
                // 整体失败时不动文件：留待人工排查，避免静默丢数据
                Log.w("MainActivity", "flushCachedNotificationRecords 异常", e)
            } finally {
                flushRunning = false
            }
        }
    }

    /**
     * 把一条待发记录交给 Dart，并等它回"落库成功没有"。
     *
     * 5 秒上界：Dart 侧写库的 busy_timeout 是 1 秒；一个永远等不到的
     * `Result`（引擎已 detach / isolate 被冻结）不能把整条 flush 挂死。
     */
    private suspend fun invokeDartAndAwait(
        channel: MethodChannel,
        map: Map<String, Any?>,
    ): Boolean {
        val answer = CompletableDeferred<Boolean>()
        try {
            channel.invokeMethod(
                "onNotificationReceived",
                map,
                object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        answer.complete(result == true)
                    }

                    override fun error(
                        errorCode: String,
                        errorMessage: String?,
                        errorDetails: Any?,
                    ) {
                        answer.complete(false)
                    }

                    override fun notImplemented() {
                        answer.complete(false)
                    }
                },
            )
        } catch (e: Exception) {
            Log.w("MainActivity", "离线缓存记录投递失败，保留待下次", e)
            return false
        }
        return withTimeoutOrNull(5_000) { answer.await() } ?: false
    }
}

object PrefsHelper {
    @Volatile var webhookUrls: List<String> = emptyList()
    @Volatile var deviceName: String = ""
}
