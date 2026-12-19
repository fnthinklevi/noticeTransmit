package com.fnthink.notice

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import androidx.core.util.Consumer
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withTimeoutOrNull
import java.util.Locale

/**
 * 「收到指令后立刻定位并回传当前位置」（T124 片C 的 `location:get`）。
 *
 * 2026-12-19 补：此前只读 `getLastKnownLocation`（最近一次缓存），可能把几小时前的
 * 坐标当成「当前位置」；现在收到指令就主动请求一次当前定位，取不到实时结果时再回退到
 * 最近一次已知定位（并在载荷里用 `live=false` 标明，不把缓存冒充实时）。
 *
 * 四件取舍：
 *  ① **主动发起一次当前定位**：GPS / NETWORK 并发各请求一次，总超时
 *     [CURRENT_FIX_TIMEOUT_MS]；成功返回经纬度、高度（有则带）、精度、来源、地址。
 *  ② **回退不冒充**：实时定位拿不到时回退到最近一次已知定位（FINE/COARSE 任一给了就算），
 *     载荷里的 `live=false` 让发送端和用户看得出这是缓存结果。
 *  ③ **地址尽力而为**：`Geocoder` 反查不到或不支持就写空串，不因地址失败丢掉坐标。
 *  ④ **没权限回 null、一条都没有回空表**：两件事在对面读起来不同
 *     （一个该去给权限，一个只是这台现在定位不可用）。
 *
 * ⚠ 本机开关（默认关）不在这里判：那是 Dart 侧 `fnthink.read.location` 那一枚，
 * 关着时连这个方法都不会被调到 —— 默认值只有一个家。
 */
object LocationFix {
    private const val TAG = "LocationFix"

    /** 单次实时定位的最长等待；GPS 室内没信号时不至于把整轮收货一直挂住。 */
    const val CURRENT_FIX_TIMEOUT_MS = 6000L

    /** 纯数据（JVM 可测的那一半）：从 android Location 摘出来的三件。 */
    data class FixRow(
        val provider: String,
        val timeMillis: Long,
        val accuracyMeters: Float,
    )

    /** 候选里挑**最新**的那一条的下标；空表回 -1。 */
    fun freshestIndex(rows: List<FixRow>): Int {
        var best = -1
        for (i in rows.indices) {
            if (best < 0 || rows[i].timeMillis > rows[best].timeMillis) best = i
        }
        return best
    }

    /** 候选里挑**最新**的那一条；空表回 null。 */
    fun freshest(rows: List<FixRow>): FixRow? =
        if (rows.isEmpty()) null else rows[freshestIndex(rows)]

    /** FINE 或 COARSE 任一给了就算给了（Android 12+ 大致位置给 COARSE）。 */
    fun isGranted(context: Context): Boolean {
        val fine = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    /** 主动请求某一个 provider 的当前定位；超时或失败回 null（不抛）。 */
    private suspend fun currentLocation(
        lm: LocationManager,
        provider: String,
    ): Location? {
        val deferred = CompletableDeferred<Location?>()
        val cancel = CancellationSignal()
        return try {
            LocationManagerCompat.getCurrentLocation(
                lm,
                provider,
                cancel,
                { it.run() },
                Consumer { loc -> deferred.complete(loc) },
            )
            withTimeoutOrNull(CURRENT_FIX_TIMEOUT_MS) { deferred.await() }
        } catch (e: SecurityException) {
            android.util.Log.w(TAG, "current location denied ($provider)", e)
            null
        } catch (e: Exception) {
            android.util.Log.w(TAG, "current location failed ($provider)", e)
            null
        } finally {
            cancel.cancel()
        }
    }

    /** 回退路径：读各 provider 最近一次已知定位并挑最新的一条。 */
    private fun lastKnown(lm: LocationManager): Pair<String, Location>? {
        val rows = mutableListOf<FixRow>()
        val locations = mutableListOf<Location>()
        for (provider in listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER,
        )) {
            // ⚠ 逐个 provider 各自 try：某一家的近况（比如 GPS provider 被整台禁用）
            //   不该把另外两家已经取到的读数一起带下水。
            val loc: Location? = try {
                lm.getLastKnownLocation(provider)
            } catch (e: SecurityException) {
                null
            } catch (e: Exception) {
                null
            }
            if (loc != null) {
                rows.add(FixRow(provider, loc.time, loc.accuracy))
                locations.add(loc)
            }
        }
        val best = freshestIndex(rows)
        if (best < 0) return null
        return rows[best].provider to locations[best]
    }

    /**
     * 收到 `location:get` 后立刻定位。
     * 回 null = **没查成**（没权限 / 查询抛了），回空表 = 有权限但实时定位和最近定位都拿不到。
     * 不抛：一次查询失败不该让整轮收货崩在半路（与 [SmsSearch] / [CallLogSearch] 同一纪律）。
     */
    suspend fun get(context: Context): Map<String, Any?>? {
        if (!isGranted(context)) return null
        return try {
            val lm = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                ?: return emptyMap()
            val active = coroutineScope {
                listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER).map { provider ->
                    async { currentLocation(lm, provider)?.let { provider to it } }
                }.awaitAll()
            }.filterNotNull()
            val fresh = active.maxByOrNull { it.second.time }
            val chosen: Pair<String, Location>
            val live: Boolean
            if (fresh != null) {
                chosen = fresh
                live = true
            } else {
                val fallback = lastKnown(lm) ?: return emptyMap()
                chosen = fallback
                live = false
            }
            val (provider, loc) = chosen
            val timeMs = if (loc.time > 0) loc.time else System.currentTimeMillis()
            mapOf(
                "lat" to loc.latitude,
                "lon" to loc.longitude,
                "altitudeMeters" to if (loc.hasAltitude()) loc.altitude else null,
                "accuracyMeters" to loc.accuracy.toDouble(),
                "provider" to provider,
                "timeMillis" to timeMs,
                "address" to reverseGeocode(context, loc.latitude, loc.longitude).orEmpty(),
                "live" to live,
            )
        } catch (e: SecurityException) {
            android.util.Log.w(TAG, "定位读取权限被拒", e)
            null
        } catch (e: Exception) {
            android.util.Log.e(TAG, "定位读取失败", e)
            null
        }
    }

    /** 地址反查尽力而为；失败/不支持/无结果回 null（坐标照常回传）。 */
    @Suppress("DEPRECATION")
    private fun reverseGeocode(context: Context, lat: Double, lon: Double): String? {
        return try {
            if (!Geocoder.isPresent()) return null
            val geocoder = Geocoder(context, Locale.getDefault())
            val address = geocoder.getFromLocation(lat, lon, 1)?.firstOrNull() ?: return null
            val line = address.getAddressLine(0)?.trim()
            if (!line.isNullOrEmpty()) {
                line
            } else {
                listOfNotNull(
                    address.adminArea,
                    address.locality ?: address.subAdminArea,
                    address.thoroughfare,
                    address.subThoroughfare,
                ).map { it.trim() }
                    .filter { it.isNotEmpty() }
                    .distinct()
                    .joinToString(" ")
                    .ifEmpty { null }
            }
        } catch (e: Exception) {
            android.util.Log.w(TAG, "reverseGeocode failed", e)
            null
        }
    }
}
