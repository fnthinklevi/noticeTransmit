package com.fnthink.notice

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.StatFs
import android.os.SystemClock
import android.provider.Settings
import android.telephony.CellInfo
import android.telephony.TelephonyManager
import kotlin.math.roundToInt

/**
 * 设备快照（T17）：**一个**方法一次读全，替代"型号/厂商/版本/电量…各来一发"。
 *
 * 拆成两半是故意的：
 * - [normalize] 与几个换算函数是**纯函数**（不碰 Context），所以能在 JVM 里直测
 *   （仿 `ChannelRouting.kt` / `ChannelDispatch.kt` 的先例）。单位换算正是最容易
 *   悄悄出错的地方：`bytes / 1024 / 1024` 在 Long 上是**整除截断**、亮度是 0-255
 *   不是 0-100、电池温度是**十分之一摄氏度**。这些错不会崩，只会显示成一个
 *   看起来很合理的错数字。
 * - [readRaw] 才碰 Android API，逐字段 try/catch，读不到就放 null。
 *
 * ⚠ **"读不到"必须是 null，不能是 0 / -1**：填 0 会让"存储读不到"显示成"存储已用满"，
 * 那是把未知伪装成已知 —— 比不显示更糟。未知字段一律进 `unavailable` 列表，
 * 界面上要能看出"这一项没读到"（T18 消费）。
 */
object DeviceSnapshot {

    /** 快照里会被读到的字段名（Dart/界面按这个名字查 `unavailable`） */
    private const val KEY_MODEL = "model"
    private const val KEY_BRAND = "brand"
    private const val KEY_MANUFACTURER = "manufacturer"
    private const val KEY_OS_VERSION = "osVersion"
    private const val KEY_SDK_INT = "sdkInt"
    private const val KEY_NETWORK = "network"
    private const val KEY_NETWORK_VALIDATED = "networkValidated"
    private const val KEY_NETWORK_METERED = "networkMetered"
    private const val KEY_NETWORK_DOWN_KBPS = "networkDownKbps"
    private const val KEY_NETWORK_UP_KBPS = "networkUpKbps"
    private const val KEY_CELLULAR_DBM = "cellularSignalDbm"
    private const val KEY_CELLULAR_LEVEL = "cellularSignalLevel"
    private const val KEY_WIFI_RSSI = "wifiRssiDbm"
    private const val KEY_BATTERY_LEVEL = "batteryLevel"
    private const val KEY_BATTERY_CHARGING = "batteryCharging"
    private const val KEY_BATTERY_CHARGING_STATE = "batteryChargingState"
    private const val KEY_BATTERY_TEMP = "batteryTemperatureC"
    private const val KEY_STORAGE_TOTAL = "storageTotalMb"
    private const val KEY_STORAGE_FREE = "storageFreeMb"
    private const val KEY_MEM_TOTAL = "memoryTotalMb"
    private const val KEY_MEM_AVAILABLE = "memoryAvailableMb"
    private const val KEY_BRIGHTNESS = "brightnessPercent"
    private const val KEY_BRIGHTNESS_MODE = "brightnessMode"
    private const val KEY_UPTIME = "uptimeSeconds"
    private const val KEY_CAPTURED_AT = "capturedAtMs"
    private const val KEY_UNAVAILABLE = "unavailable"

    /**
     * 单位换算与"未知"记账。输入是 [readRaw] 的原始值（可为 null），
     * 输出是给 Flutter 的扁平 Map + `unavailable` 列表。
     */
    fun normalize(raw: Map<String, Any?>, capturedAt: Long): Map<String, Any?> {
        val unavailable = mutableListOf<String>()

        fun put(map: MutableMap<String, Any?>, key: String, value: Any?) {
            if (value == null) unavailable.add(key) else map[key] = value
        }

        val out = LinkedHashMap<String, Any?>()
        put(out, KEY_MODEL, nonBlank(raw[KEY_MODEL] as? String))
        put(out, KEY_BRAND, nonBlank(raw[KEY_BRAND] as? String))
        put(out, KEY_MANUFACTURER, nonBlank(raw[KEY_MANUFACTURER] as? String))
        put(out, KEY_OS_VERSION, nonBlank(raw[KEY_OS_VERSION] as? String))
        put(out, KEY_SDK_INT, (raw[KEY_SDK_INT] as? Int)?.takeIf { it > 0 })
        put(out, KEY_NETWORK, nonBlank(raw[KEY_NETWORK] as? String))
        put(out, KEY_NETWORK_VALIDATED, raw[KEY_NETWORK_VALIDATED] as? Boolean)
        put(out, KEY_NETWORK_METERED, raw[KEY_NETWORK_METERED] as? Boolean)
        put(
            out,
            KEY_NETWORK_DOWN_KBPS,
            (raw[KEY_NETWORK_DOWN_KBPS] as? Int)?.takeIf { it > 0 },
        )
        put(
            out,
            KEY_NETWORK_UP_KBPS,
            (raw[KEY_NETWORK_UP_KBPS] as? Int)?.takeIf { it > 0 },
        )
        put(
            out,
            KEY_CELLULAR_DBM,
            (raw[KEY_CELLULAR_DBM] as? Int)?.takeIf { it in -140..-20 },
        )
        put(
            out,
            KEY_CELLULAR_LEVEL,
            (raw[KEY_CELLULAR_LEVEL] as? Int)?.takeIf { it in 0..4 },
        )
        put(
            out,
            KEY_WIFI_RSSI,
            (raw[KEY_WIFI_RSSI] as? Int)?.takeIf { it in -120..-1 },
        )

        put(out, KEY_BATTERY_LEVEL, (raw[KEY_BATTERY_LEVEL] as? Int)?.takeIf { it in 0..100 })
        put(out, KEY_BATTERY_CHARGING, raw[KEY_BATTERY_CHARGING] as? Boolean)
        put(
            out,
            KEY_BATTERY_CHARGING_STATE,
            nonBlank(raw[KEY_BATTERY_CHARGING_STATE] as? String),
        )
        put(out, KEY_BATTERY_TEMP, temperatureC(raw[KEY_BATTERY_TEMP] as? Int))

        put(out, KEY_STORAGE_TOTAL, toMb(raw[KEY_STORAGE_TOTAL] as? Long))
        put(out, KEY_STORAGE_FREE, toMb(raw[KEY_STORAGE_FREE] as? Long))
        put(out, KEY_MEM_TOTAL, toMb(raw[KEY_MEM_TOTAL] as? Long))
        put(out, KEY_MEM_AVAILABLE, toMb(raw[KEY_MEM_AVAILABLE] as? Long))

        put(out, KEY_BRIGHTNESS, brightnessPercent(raw[KEY_BRIGHTNESS] as? Int))
        put(out, KEY_BRIGHTNESS_MODE, brightnessMode(raw[KEY_BRIGHTNESS_MODE] as? Int))

        val uptime = (raw[KEY_UPTIME] as? Long)?.takeIf { it >= 0L }
        put(out, KEY_UPTIME, uptime?.let { it / 1000L })

        out[KEY_CAPTURED_AT] = capturedAt
        out[KEY_UNAVAILABLE] = unavailable
        return out
    }

    /** 空串与全空白都算"没读到"（Build 字段在个别 ROM 上会返回 ""） */
    private fun nonBlank(v: String?): String? = v?.trim()?.takeIf { it.isNotEmpty() }

    /**
     * 字节 → MB，保留 1 位小数。
     *
     * ⚠ 不能写 `bytes / 1024 / 1024`：Long 整除会把 1.6GB 显示成 1GB。
     * 0 与负数都按"没读到"处理（0 字节的分区不是快照想要的信息）。
     */
    internal fun toMb(bytes: Long?): Double? {
        if (bytes == null || bytes <= 0L) return null
        return (bytes * 10.0 / 1048576.0).roundToInt() / 10.0
    }

    /** `BatteryManager.EXTRA_TEMPERATURE` 的单位是**十分之一摄氏度**，不做取整 */
    internal fun temperatureC(tenths: Int?): Double? {
        if (tenths == null || tenths <= 0) return null
        return tenths / 10.0
    }

    /**
     * 系统亮度值域通常是 0-255（不是 0-100），部分 ROM 在自动亮度下返回 -1，
     * 也有 ROM（含模拟器）直接用 0-100。
     * 0 是合法值（屏幕最暗），不能与"读不到"混为一谈 ⇒ 判的是负数，不是 `<= 0`。
     */
    internal fun brightnessPercent(raw: Int?): Int? {
        if (raw == null || raw < 0) return null
        if (raw <= 100) return raw
        return (raw.coerceAtMost(255) * 100.0 / 255.0).roundToInt()
    }

    internal fun brightnessMode(raw: Int?): String? = when (raw) {
        Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC -> "auto"
        Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL -> "manual"
        else -> null
    }

    /**
     * 网络类型的判定顺序是刻意的：**先 VPN/以太网/WiFi，最后才蜂窝**。
     * VPN 之下跑的仍是蜂窝时，用户看到的应该是"走 VPN"——那才是他关心的事实。
     */
    internal fun networkTypeOf(hasNetwork: Boolean, transports: Set<Int>): String {
        if (!hasNetwork) return "none"
        if (transports.contains(NetworkCapabilities.TRANSPORT_VPN)) return "vpn"
        if (transports.contains(NetworkCapabilities.TRANSPORT_WIFI)) return "wifi"
        if (transports.contains(NetworkCapabilities.TRANSPORT_ETHERNET)) return "ethernet"
        if (transports.contains(NetworkCapabilities.TRANSPORT_CELLULAR)) return "cellular"
        return "other"
    }

    /**
     * 逐字段读 Android 状态。**每个字段单独容错**：任一读失败只让那一项进
     * `unavailable`，不换默认值、也不让整次快照失败。
     */
    fun readRaw(context: Context): Map<String, Any?> {
        val raw = LinkedHashMap<String, Any?>()
        fun grab(key: String, block: () -> Any?) {
            raw[key] = try {
                block()
            } catch (e: Exception) {
                null
            }
        }

        grab(KEY_MODEL) { Build.MODEL }
        grab(KEY_BRAND) { Build.BRAND }
        grab(KEY_MANUFACTURER) { Build.MANUFACTURER }
        grab(KEY_OS_VERSION) { Build.VERSION.RELEASE }
        grab(KEY_SDK_INT) { Build.VERSION.SDK_INT }
        grab(KEY_NETWORK) { readNetworkType(context) }
        val net = try {
            readNetworkDetails(context)
        } catch (e: Exception) {
            null
        }
        grab(KEY_NETWORK_VALIDATED) { net?.validated }
        grab(KEY_NETWORK_METERED) { net?.metered }
        grab(KEY_NETWORK_DOWN_KBPS) { net?.downKbps }
        grab(KEY_NETWORK_UP_KBPS) { net?.upKbps }
        val cellular = try {
            readCellularSignal(context)
        } catch (e: Exception) {
            null
        }
        grab(KEY_CELLULAR_DBM) { cellular?.first }
        grab(KEY_CELLULAR_LEVEL) { cellular?.second }
        grab(KEY_WIFI_RSSI) { readWifiRssi(context) }

        val sticky = try {
            context.registerReceiver(
                null,
                IntentFilter(Intent.ACTION_BATTERY_CHANGED),
            )
        } catch (e: Exception) {
            null
        }
        grab(KEY_BATTERY_LEVEL) {
            (context.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager)
                ?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        }
        grab(KEY_BATTERY_CHARGING) {
            sticky?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)?.let {
                it == BatteryManager.BATTERY_STATUS_CHARGING ||
                    it == BatteryManager.BATTERY_STATUS_FULL
            }
        }
        // T186 片1：告警那一路只要"在不在充电"，规则要能分开 charging/full/not_charging
        // ⇒ 同一份 sticky 里再带一档串。读不到（或 status=UNKNOWN）时是空串，
        // 交给下面的 normalize 记进 `unavailable`，不兜成某一档。
        grab(KEY_BATTERY_CHARGING_STATE) {
            sticky?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)?.let {
                chargingStateOf(it).ifEmpty { null }
            }
        }
        grab(KEY_BATTERY_TEMP) { sticky?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, -1) }

        grab(KEY_STORAGE_TOTAL) { stat(context).totalBytes }
        grab(KEY_STORAGE_FREE) { stat(context).availableBytes }
        // 这次取值本身也要容错：它在两个 grab 之外，抛出会让整个协程失败、
        // result 永不回复 ⇒ Flutter 侧那个 await 永远挂着（比读不到更糟）。
        val mem = try {
            memoryInfo(context)
        } catch (e: Exception) {
            null
        }
        grab(KEY_MEM_TOTAL) { mem?.totalMem }
        grab(KEY_MEM_AVAILABLE) { mem?.availMem }

        grab(KEY_BRIGHTNESS) { readBrightnessRaw(context) }
        grab(KEY_BRIGHTNESS_MODE) {
            Settings.System.getInt(
                context.contentResolver,
                Settings.System.SCREEN_BRIGHTNESS_MODE,
            )
        }
        grab(KEY_UPTIME) { SystemClock.elapsedRealtime() }
        return raw
    }

    private fun stat(context: Context): StatFs = StatFs(context.applicationContext.dataDir.path)

    /**
     * 内存信息：Android 只有**填充式**的 `getMemoryInfo(out)`（android.jar 里没有无参
     * 重载），所以在这里读一次、两个字段共用同一份快照 —— 分两次读会出现
     * "可用内存比总内存还大"的错乱组合。
     */
    private fun memoryInfo(context: Context): ActivityManager.MemoryInfo? {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            ?: return null
        return ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
    }

    /** 系统亮度原值（0-255 或 0-100，随 ROM）；读不到返回 null，交给 [brightnessPercent] 归一。 */
    private fun readBrightnessRaw(context: Context): Int? = try {
        Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS)
    } catch (_: Exception) {
        null
    }

    /**
     * T24：只读亮度（百分比）。给**变化监听**用 —— 监听器只负责"变了"这件事，
     * 值仍从这一处取，避免换算口径出现第二份（0-255 / 0-100 / 自动亮度 -1 那套）。
     */
    fun readBrightnessPercent(context: Context): Int? =
        brightnessPercent(readBrightnessRaw(context))

    /** T24：只读当前网络类型（wifi/cellular/vpn/ethernet/other/none；null=拿不到系统服务）。 */
    fun readNetworkType(context: Context): String? {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return null
        val network = cm.activeNetwork ?: return networkTypeOf(false, emptySet())
        val caps = cm.getNetworkCapabilities(network) ?: return networkTypeOf(false, emptySet())
        val transports = setOf(
            NetworkCapabilities.TRANSPORT_VPN,
            NetworkCapabilities.TRANSPORT_WIFI,
            NetworkCapabilities.TRANSPORT_ETHERNET,
            NetworkCapabilities.TRANSPORT_CELLULAR,
        ).filter { caps.hasTransport(it) }.toSet()
        return networkTypeOf(true, transports)
    }

    /** 当前活动网络的验证/计费/带宽详情；读不到或没有活动网络返回 null，不猜默认值。 */
    private data class NetworkDetails(
        val validated: Boolean?,
        val metered: Boolean?,
        val downKbps: Int?,
        val upKbps: Int?,
    )

    private fun readNetworkDetails(context: Context): NetworkDetails? {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return null
        val network = cm.activeNetwork ?: return null
        val caps = cm.getNetworkCapabilities(network) ?: return null
        return NetworkDetails(
            validated = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED),
            metered = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED),
            downKbps = caps.linkDownstreamBandwidthKbps.takeIf { it > 0 },
            upKbps = caps.linkUpstreamBandwidthKbps.takeIf { it > 0 },
        )
    }

    /**
     * 蜂窝信号强度：`TelephonyManager.signalStrength` 需 API 28+，dBm 从 API 29 的
     * `cellSignalStrengths` 读第一枚有效值；读不到（无 SIM / 权限 / 旧系统）返回 null。
     * 每个字段各自保持 null 语义 —— 不拿 0 格伪装成「信号极差」。
     */
    private fun readCellularSignal(context: Context): Pair<Int?, Int?>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return null
        val tm = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            ?: return null
        val ss = try {
            tm.signalStrength
        } catch (_: Exception) {
            null
        } ?: return null
        val level = ss.level.takeIf { it in 0..4 }
        var dbm: Int? = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            dbm = try {
                ss.cellSignalStrengths
                    .firstOrNull { it.dbm != CellInfo.UNAVAILABLE && it.dbm in -140..-20 }
                    ?.dbm
            } catch (_: Exception) {
                null
            }
        }
        if (dbm == null && level == null) return null
        return dbm to level
    }

    /** Wi-Fi 当前连接 RSSI（dBm）；无 Wi-Fi 或读不到返回 null。 */
    private fun readWifiRssi(context: Context): Int? {
        val wm = context.getSystemService(Context.WIFI_SERVICE) as? WifiManager ?: return null
        val info = try {
            @Suppress("DEPRECATION")
            wm.connectionInfo
        } catch (_: Exception) {
            null
        } ?: return null
        @Suppress("DEPRECATION")
        val rssi = info.rssi
        return rssi.takeIf { it in -120..-1 }
    }

    /**
     * T186 片1：系统电池 status → 规则条件 `charging_state` 用的那一档串。
     *
     * **换算只此一处**。`BatteryMonitor` 那边把 CHARGING／FULL 折成一枚布尔是给"在不在充电"
     * 那类告警用的；规则要能分开"正在充"与"已充满"（充满后就不再转发是常见诉求），所以这里
     * 保留三档。UNKNOWN ／读不到 ⇒ 空串，与 `RuleEngine` 的相等比较恒不匹配 ——
     * 不把未知伪装成某一档（与设备快照"缺字段 + 记进 unavailable"那条既有纪律同向）。
     * ⚠ 这三档串与 Dart 侧 `chargingStateValues` 各写一份，由
     * `test/architecture/device_state_condition_guard_test.dart` 现取两端逐名比对钉住。
     */
    internal fun chargingStateOf(status: Int): String = when (status) {
        BatteryManager.BATTERY_STATUS_CHARGING -> "charging"
        BatteryManager.BATTERY_STATUS_FULL -> "full"
        // 拔掉充电器时系统报的是 DISCHARGING（在电池上放电），语义上与
        // NOT_CHARGING（接了电源但没在充）同属"未充电"这一档。此前只映射了后者，
        // 真机拔线会读成空串 ⇒ `not_charging` 条件永远匹配不上、翻转也检测不到。
        BatteryManager.BATTERY_STATUS_DISCHARGING,
        BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "not_charging"
        else -> ""
    }

    /**
     * 只读当前充电状态（sticky 电池广播，不注册 receiver）。
     * 读不到返回**空串**而不是 null：调用方是通知到达那一条链路，拿不到就当"不匹配任何档"。
     */
    fun readChargingState(context: Context): String {
        val sticky = try {
            context.registerReceiver(
                null,
                IntentFilter(Intent.ACTION_BATTERY_CHANGED),
            )
        } catch (e: Exception) {
            null
        } ?: return ""
        return chargingStateOf(sticky.getIntExtra(BatteryManager.EXTRA_STATUS, -1))
    }

    /**
     * T186 片1：模板变量 `%battery%` 的读数（0-100）；读不到返回 null。
     *
     * 这里的"读不到"必须是 null 而不是 0：模板会把 null 渲染成空串，而 0 会被
     * 用户读成"没电了"—— 与快照那一侧"缺字段不许填 0"是同一条纪律。
     */
    fun readBatteryPercent(context: Context): Int? = try {
        (context.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager)
            ?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            ?.takeIf { it in 0..100 }
    } catch (e: Exception) {
        null
    }
}
