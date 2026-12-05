package com.fnthink.notice

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

class BatteryMonitor(private val context: Context) {
    private var batteryRules = emptyList<BatteryRule>()
    @Volatile private var _enabled = true

    /**
     * 监听开关此刻在不在位。**唯一写入点是服务**（`applyMonitoringState()`）。
     *
     * 轮询的准入必须带它：服务在监听关掉时只 `stopPolling()` 一次，而此后任何一次配置
     * 重载（`loadConfig()` → 各个 update/set）都会再调 [syncPolling]。少了这一枚，
     * "监听关了"只活到下一次改设置 —— 之后电量/温度/设备态告警照旧按 60 秒节拍推出去，
     * 用户看到的是"推送开关关着，插一下充电器却各推一条"。
     */
    @Volatile private var monitoringActive = false
    @Volatile private var deviceName: String = ""
    private var notificationCallback: ((NotificationInfo) -> Unit)? = null

    /** v1.59：温度规则（独立于电量规则，由 TemperatureService 写 prefs 镜像同步） */
    private var temperatureRules = emptyList<BatteryRule>()

    /**
     * T24：亮度与网络规则。两族**共用一条列表**（引擎按 type 路由，不为分组多开一份表、
     * 一份镜像键、一条更新链路）；同样由 Dart 写 prefs 镜像（`device_state_rules`）。
     */
    private var deviceStateRules = emptyList<BatteryRule>()

    /**
     * 各族自己的总开关（T24 补上真正的生效点）。温度那一枚此前只有 Dart 写 prefs、
     * 原生从不读它 ⇒ 用户在页面上关掉开关，温度告警照旧推。默认 true：
     * 没动过这枚开关的老用户行为不变（"升级不改用户设置"）。
     */
    @Volatile private var temperatureEnabled = true
    @Volatile private var deviceStateEnabled = true

    fun setTemperatureEnabled(enabled: Boolean) {
        temperatureEnabled = enabled
        syncPolling()
    }

    fun setDeviceStateEnabled(enabled: Boolean) {
        deviceStateEnabled = enabled
        syncPolling()
    }

    /**
     * T19：判据（阈值 / crossing 迟滞 / 冷却 / 顺序）全在 [NotificationEngine]。
     * 本类只余"读数 + 渲染 + 投递"三件事，状态（prevLevel / prevTemps / 冷却截止）
     * 由引擎自持 —— 两处各存一份迟早一份松一份紧，表现是"某类告警永远不来"。
     */
    private val engine = NotificationEngine()

    companion object {
        private const val TAG = "BatteryMonitor"
        private const val POLLING_INTERVAL_MS = 60000L
    }

    /** 任一族还有启用中的规则才值得花一次电池 syscall（原先只看电量规则，温度族被静默饿死） */
    fun hasRules(): Boolean = engine.hasRules(
        batteryRules,
        if (temperatureEnabled) temperatureRules else emptyList(),
        if (deviceStateEnabled) deviceStateRules else emptyList(),
    )

    private val handler = Handler(Looper.getMainLooper())

    /** 只有规则真的存在时才让这枚闹钟在队列里；否则每分钟醒一次纯属白烧。 */
    @Volatile
    private var polling = false

    private val pollingRunnable = object : Runnable {
        override fun run() {
            if (!polling) return
            if (hasRules()) {
                val batteryInfo = checkBatteryAndNotify()
                if (batteryInfo != null) {
                    notificationCallback?.invoke(batteryInfo)
                    Log.d(TAG, "Battery notification via polling: ${batteryInfo.title}")
                }
            }
            if (polling) handler.postDelayed(this, POLLING_INTERVAL_MS)
        }
    }

    fun setDeviceName(name: String) {
        deviceName = name
    }

    fun setEnabled(enabled: Boolean) {
        _enabled = enabled
        syncPolling()
    }

    /**
     * 监听开关的在位状态（服务在 `applyMonitoringState()` 的两个分支各写一次）。
     *
     * 与 [_enabled]（电量告警族总开关）是两件事：前者是"这一台还要不要转发"，
     * 后者是"这一族规则判不判"。监听关着时后者怎么写都不该让轮询跑起来。
     */
    fun setMonitoringActive(active: Boolean) {
        monitoringActive = active
        syncPolling()
    }

    fun setNotificationCallback(callback: (NotificationInfo) -> Unit) {
        notificationCallback = callback
    }

    fun updateRules(rulesJson: String) {
        try {
            val jsonArray = JSONArray(rulesJson)
            batteryRules = parseBatteryRules(jsonArray)
            Log.d(TAG, "Battery rules updated: ${batteryRules.size} rules")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse battery rules", e)
            batteryRules = emptyList()
        }
        syncPolling()
    }

    /**
     * 规则 / 总开关 / 监听开关每变一次就重算一次"要不要轮询"。
     *
     * 温度没有系统广播，只能靠轮询；但**一条规则都没有**时轮询没有意义：
     * 旧实现即使零规则也每 60 秒醒一次、进一次 `hasRules()` 再排下一次。这里把
     * "有没有活干"变成轮询的准入条件，规则恢复时由各个 update/set 入口重新拉起。
     *
     * ⚠ 三个条件缺一不可：`monitoringActive`（监听在位）· `_enabled`（告警族总开关）
     * · `hasRules()`（真有规则）。少了第一枚，用户在监听关掉之后改一次设置就会把轮询
     * 重新拉起来 —— 插拔充电各推一条，而界面上那颗圈还写着"未启动"。
     */
    fun syncPolling() {
        if (monitoringActive && _enabled && hasRules()) startPolling() else stopPolling()
    }

    fun startPolling() {
        if (polling) return
        polling = true
        handler.post(pollingRunnable)
        Log.d(TAG, "Battery polling started (60s interval)")
    }

    fun stopPolling() {
        polling = false
        handler.removeCallbacks(pollingRunnable)
        Log.d(TAG, "Battery polling stopped")
    }

    fun getBatteryInfo(): BatteryInfo? {
        val intent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        return intent?.let { parseBatteryIntent(it) }
    }

    /**
     * 采一次样并交给引擎；命中就把结论渲染成通知，否则返回 null。
     *
     * 分工是 T19 的重点：**读数是 Android 的，判据是纯 Kotlin 的**。判据搬进
     * [NotificationEngine] 之后，阈值 / crossing 迟滞 / 冷却 / 顺序都能在 JVM 上逐条钉住，
     * 不必再造 Robolectric，也不必靠真机"等一次温度波动"来验证。
     *
     * ⚠ 先判 `_enabled` / `hasRules()` 再读电池：与现状一致，总开关关掉或两族都没配规则时
     * 不该每 60s 还去做一次 `registerReceiver` syscall（引擎内部也会判，这里只是不白读）。
     */
    fun checkBatteryAndNotify(): NotificationInfo? {
        if (!_enabled) return null
        // T24：各族的总开关在**这里**生效（不是在页面里藏按钮）。
        // 之前 `temperature_notify_enabled` 只有 Dart 侧写 prefs、原生从没有人读它 ⇒
        // 用户在温度页关掉开关，温度告警照旧推 —— 一枚会撒谎的开关比没有开关更糟。
        // 关掉一族 = 那一族的规则本轮不参与判定（规则本身与库里都还在，打开就恢复）。
        val effectiveTemperatureRules = if (temperatureEnabled) temperatureRules else emptyList()
        val effectiveDeviceStateRules = if (deviceStateEnabled) deviceStateRules else emptyList()
        if (!engine.hasRules(batteryRules, effectiveTemperatureRules, effectiveDeviceStateRules)) {
            return null
        }
        val batteryInfo = getBatteryInfo() ?: return null
        // T24：亮度/网络只在**配了且开着这两类规则时**才读。没配的用户不该因此多出两次
        // Settings/ConnectivityManager 调用（这条链每 60s 跑一次，白读就是白耗电）。
        val wantsDeviceState = effectiveDeviceStateRules.isNotEmpty()
        val reading = EngineReading(
            level = batteryInfo.level,
            charging = batteryInfo.isCharging,

            // 温度与电量同源（一次 ACTION_BATTERY_CHANGED 同时取，避免重复唤醒设备）
            temperatures = readCurrentTemps(batteryInfo.temperatureC),
            brightnessPercent = if (wantsDeviceState) {
                DeviceSnapshot.readBrightnessPercent(context)
            } else {
                null
            },
            networkType = if (wantsDeviceState) {
                DeviceSnapshot.readNetworkType(context)
            } else {
                null
            },
        )
        return when (
            val decision = engine.evaluate(
                enabled = _enabled,
                batteryRules = batteryRules,
                temperatureRules = effectiveTemperatureRules,
                reading = reading,
                now = System.currentTimeMillis(),
                deviceStateRules = effectiveDeviceStateRules,
            )
        ) {
            is EngineDecision.BatteryFire ->
                buildBatteryNotification(decision.rule, decision.level, decision.charging)

            is EngineDecision.TemperatureFire ->
                buildTemperatureNotification(decision.rule, decision.temperatureC)

            is EngineDecision.DeviceStateFire -> buildDeviceStateNotification(
                decision.rule,
                decision.brightnessPercent,
                decision.networkType,
            )

            is EngineDecision.Silent -> {
                // 「未满足」与「首轮基准」是常态，不刷日志；其余（冷却中、未 crossing、
                // 读不到）才是"规则在但没响"的现场，T21 的影子比对也要靠这些原因分诊。
                if (decision.reason != Silence.NOT_TRIGGERED &&
                    decision.reason != Silence.BASELINE
                ) {
                    Log.d(TAG, "引擎本轮不推：${decision.reason}")
                }
                null
            }
        }
    }

    /**
     * 告警族（电量／温度／设备态）的模板变量读数。
     *
     * 这三条构造链不经过 `NotificationProcessor`，`%battery%`/`%network%` 曾因此在
     * 告警推送里恒为空串。两枚读数各读一次；告警有冷却、不是 60s 轮询热路径，这次读值得。
     * 读不到保持 null/空串 —— 与通知链路「不拿 0% 冒充」同一条纪律。
     */
    private fun readBatteryPercentForTemplate(): Int? = try {
        DeviceSnapshot.readBatteryPercent(context)
    } catch (e: Exception) {
        null
    }

    private fun readNetworkTypeForTemplate(): String = try {
        DeviceSnapshot.readNetworkType(context) ?: ""
    } catch (e: Exception) {
        ""
    }

    /** 温度规则触发通知：标题含维度与阈值，正文为当前温度读数 */
    private fun buildTemperatureNotification(
        rule: BatteryRule,
        currentTempC: Double,
    ): NotificationInfo {
        val dimLabel = I18n.temperatureDimLabel(rule.type)
        val defaultTitle = I18n.temperatureRuleTitle(dimLabel, rule.threshold)
        val title = NotificationEngine.titleOf(rule, defaultTitle)
        val content = I18n.temperatureContent(dimLabel, currentTempC)
        return NotificationInfo(
            id = "battery_${System.currentTimeMillis()}",
            title = title,
            content = content,
            subText = "",
            packageName = "com.fnthink.notice",
            appName = I18n.appName(),
            postTime = System.currentTimeMillis(),
            time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault()).format(Date()),
            type = "battery",
            deviceName = deviceName,
            batteryPercent = readBatteryPercentForTemplate(),
            networkType = readNetworkTypeForTemplate(),
        )
    }

    /**
     * T25：温度规则的**只读试跑**（页右上与规则动作菜单里的「试一次」）。
     *
     * 判据不在 Dart 复制第二份（T21 的结论就是"抄两份迟早分叉"），所以整次求值在原生跑，
     * 走的是 [NotificationEngine.previewTemperature] 那三步；本函数只负责两件这里才做的事：
     * **读当前三锥温度**（sysfs + 电池粘性广播）与**渲染**（[buildTemperatureNotification]
     * 同一条抄本 ⇒ 预览里看到的标题/正文就是真会推出去的那一份）。
     *
     * ⚠ 不发送、不落历史、不写任何 prefs。
     */
    fun previewTemperatureRules(rulesJson: String): Map<String, Any?> {
        val rules = try {
            parseBatteryRules(JSONArray(rulesJson))
        } catch (e: Exception) {
            Log.w(TAG, "温度试跑：规则解析失败", e)
            emptyList()
        }
        val temps = readCurrentTemps(getBatteryInfo()?.temperatureC)
        val preview = NotificationEngine.previewTemperature(rules, temps)
        val fired = preview.rule
        val rendered = fired?.let { buildTemperatureNotification(it, preview.temperatureC ?: 0.0) }
        return mapOf(
            "ok" to true,
            "temps" to temps,
            "steps" to preview.steps.map {
                mapOf("phase" to it.first, "outcome" to it.second)
            },
            "ruleCount" to rules.size,
            "fired" to (fired != null),
            "ruleId" to fired?.id,
            "type" to fired?.type,
            "threshold" to fired?.threshold,
            "temperatureC" to preview.temperatureC,
            "title" to rendered?.title,
            "content" to rendered?.content,
            "silence" to preview.silence?.name,
        )
    }

    /** v1.59：更新温度规则列表（独立于电量规则，由 TemperatureService 写 prefs 镜像同步） */
    fun updateTemperatureRules(rulesJson: String) {
        try {
            val jsonArray = org.json.JSONArray(rulesJson)
            temperatureRules = parseBatteryRules(jsonArray)
            Log.d(TAG, "Temperature rules updated: ${temperatureRules.size} rules")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse temperature rules", e)
        }
        syncPolling()
    }

    /**
     * T24：更新亮度/网络规则（同一族 `device_state`，由 Dart 的 DeviceStateService 写镜像）。
     *
     * ⚠ 解析失败**保持旧值**不置空：这是监听服务里的一份内存态，把它清空等于"用户配过
     * 的告警在界面上还在、实际全不生效"（镜像与内存分叉，界面上完全看不出来）。
     */
    fun updateDeviceStateRules(rulesJson: String) {
        try {
            val jsonArray = org.json.JSONArray(rulesJson)
            deviceStateRules = parseBatteryRules(jsonArray)
            Log.d(TAG, "Device-state rules updated: ${deviceStateRules.size} rules")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse device-state rules", e)
        }
        syncPolling()
    }

    /**
     * T24：亮度 / 网络告警的渲染。放在本类而不是新起一个 builder，是因为历史上"设备态告警"
     * 只有 [NotificationInfo] 这一个形状 —— 多开一种结构，历史记录、已读标记、手动重推
     * 每条链都要再判一次"这是哪一种告警"（同 T19 判据分叉那一类错法）。
     */
    private fun buildDeviceStateNotification(
        rule: BatteryRule,
        brightnessPercent: Int?,
        networkType: String?,
    ): NotificationInfo {
        val defaultTitle = when (rule.type) {
            "brightness_below" -> I18n.brightnessBelowTitle(rule.threshold)
            "brightness_above" -> I18n.brightnessAboveTitle(rule.threshold)
            "network_disconnected" -> I18n.networkLostTitle()
            else -> I18n.networkRestoredTitle()
        }
        val title = NotificationEngine.titleOf(rule, defaultTitle)
        val content = if (brightnessPercent != null) {
            I18n.brightnessContent(brightnessPercent)
        } else if (networkType == "none") {
            I18n.networkLostContent()
        } else {
            I18n.networkRestoredContent(networkType.orEmpty())
        }
        return NotificationInfo(
            id = "device_${System.currentTimeMillis()}",
            title = title,
            content = content,
            subText = "",
            packageName = "com.fnthink.notice",
            appName = I18n.appName(),
            postTime = System.currentTimeMillis(),
            time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault()).format(Date()),
            type = "battery",
            deviceName = deviceName,
            batteryPercent = readBatteryPercentForTemplate(),
            // 网络规则那一支已经有读数；亮度规则那一支现读（只在告警时读一次，不进 60s 轮询）
            networkType = networkType ?: readNetworkTypeForTemplate(),
        )
    }

    /**
     * 当前各温度维度的读数（℃）。与电量采样同源（一次 ACTION_BATTERY_CHANGED
     * 同时取电量与电池温度，避免重复唤醒设备），设备/屏幕维度来自 thermal_zone
     * sysfs 探测（部分机型不可得 → 该维度不参与判定）。
     */
    private fun readCurrentTemps(batteryTempC: Double?): Map<String, Double> { val temps = mutableMapOf<String, Double>()
        if (batteryTempC != null) temps["battery_temp_above"] = batteryTempC
        val zones = DeviceThermalReader.readZones()
        // 设备整体：取最热温区（CPU/GPU/电池等温区中的最高者，代表整机热状态）
        DeviceThermalReader.hottest(zones)?.let { temps["device_temp_above"] = it }
        // 屏幕：type 含 display/lcd/tsd 的温区（部分机型存在，探测式支持）
        DeviceThermalReader.byTypeFragments(zones, listOf("display", "lcd", "tsd", "screen"))
            ?.let { temps["screen_temp_above"] = it }
        return temps
    }

    private fun buildBatteryNotification(
        rule: BatteryRule,
        currentLevel: Int,
        isCharging: Boolean
    ): NotificationInfo {
        // 中英双语（跟随应用语言设置），避免英文模式下推送内容仍为中文
        val defaultTitle = I18n.batteryRuleTitle(rule.type, rule.threshold)
        val title = NotificationEngine.titleOf(rule, defaultTitle)
        val content = I18n.batteryLevelText(currentLevel, isCharging)
        return NotificationInfo(
            id = "battery_${System.currentTimeMillis()}",
            title = title,
            content = content,
            subText = "",
            packageName = "com.fnthink.notice",
            appName = I18n.appName(),
            postTime = System.currentTimeMillis(),
            time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault()).format(Date()),
            type = "battery",
            deviceName = deviceName,
            batteryPercent = currentLevel,
            networkType = readNetworkTypeForTemplate(),
        )
    }

    private fun parseBatteryRules(jsonArray: JSONArray): List<BatteryRule> {
        val rules = mutableListOf<BatteryRule>()
        for (i in 0 until jsonArray.length()) {
            try {
                val obj = jsonArray.getJSONObject(i)
                rules.add(BatteryRule(
                    id = obj.optString("id", ""),
                    type = obj.optString("type", "level_below"),
                    threshold = obj.optInt("value", 20),
                    enabled = obj.optBoolean("enabled", true),
                    title = obj.optString("title", "")
                ))
            } catch (e: Exception) {
                Log.w(TAG, "Failed to parse battery rule at index $i", e)
            }
        }
        return rules.filter { it.enabled }
    }

    private fun parseBatteryIntent(intent: Intent): BatteryInfo {
        val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, 0)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
        val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN)
        val voltage = intent.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0)
        // v1.59：电池温度。换算规则只此一份 —— 复用 `DeviceSnapshot.temperatureC`，
        // 与设备快照那条链共用"缺失 / ≤0 一律算读不到"的口径（0℃ 是合法读数，
        // 但传感器给 0 时是"不可用"，两者在 EXTRA_TEMPERATURE 上无法区分，宁可判缺失）。
        val temperatureC = DeviceSnapshot.temperatureC(
            intent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, -1).takeIf { it > 0 },
        )

        return BatteryInfo(
            level = (level * 100 / scale).coerceIn(0, 100),
            isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                status == BatteryManager.BATTERY_STATUS_FULL,
            voltage = voltage,
            // T19 修掉的缺陷：这个值原先算出来了却没塞进 BatteryInfo ⇒
            // `readCurrentTemps(null)` 里永没有 battery_temp_above，
            // 用户配的「电池温度高于 X」规则**永远不响**，而界面上看不出任何异常。
            temperatureC = temperatureC,
        )
    }
}

data class BatteryInfo(
    val level: Int,
    val isCharging: Boolean,
    val voltage: Int,
    val temperatureC: Double? = null,
)

// ═══════════════════════════════════════════════════════════════════
// v1.59 温度维度：通知构建 + 热区读取器
// ═══════════════════════════════════════════════════════════════════

/**
 * thermal_zone sysfs 读取器（v1.59 温度维度数据源）。
 *
 * Android 无统一的「屏幕/SoC 温度」公开 API；`/sys/class/thermal/thermal_zone *
 * 的 type/temp 是各机型暴露温区的通用途径（Android 10+ 部分机型限制读取，
 * 读取失败/为空时该维度自然不可用，温度规则不触发——不会误报）。
 */
object DeviceThermalReader {

    private var cachedAt = 0L
    private var cachedZones: List<Pair<String, Double>> = emptyList()

    /** 温区列表：type → ℃（读取失败或非法值跳过；30s 缓存避免频繁 IO） */
    fun readZones(): List<Pair<String, Double>> {
        val now = System.currentTimeMillis()
        if (now - cachedAt < 30_000L) return cachedZones
        val zones = mutableListOf<Pair<String, Double>>()
        try {
            val dir = java.io.File("/sys/class/thermal")
            val zoneFiles = dir.listFiles { f -> f.name.startsWith("thermal_zone") } ?: emptyArray()
            for (zone in zoneFiles) {
                try {
                    val type = java.io.File(zone, "type").readText().trim()
                    val raw = java.io.File(zone, "temp").readText().trim().toIntOrNull()
                        ?: continue
                    if (raw <= 0) continue // 空温区（0 或 -）跳过
                    zones.add(type to raw / 1000.0)
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
        cachedAt = now
        cachedZones = zones
        return zones
    }

    /** 最热温区的温度（设备整体热状态的代理指标） */
    fun hottest(zones: List<Pair<String, Double>>): Double? =
        zones.maxByOrNull { it.second }?.second

    /** type 含任一片段（lcd/display/screen 等）的温区温度（屏幕维度，探测式） */
    fun byTypeFragments(
        zones: List<Pair<String, Double>>,
        fragments: List<String>,
    ): Double? = zones
        .filter { (type, _) -> fragments.any { type.lowercase().contains(it) } }
        .maxByOrNull { it.second }?.second
}
