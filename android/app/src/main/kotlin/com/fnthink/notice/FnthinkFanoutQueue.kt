package com.fnthink.notice

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/**
 * 待转发的幻念通知队列（T94 片4）。
 *
 * **为什么先落队再排引擎，而不是当场发**：幻念那一发的签名私钥在 AndroidKeyStore、
 * 载荷与 nonce 全在 Dart（`FnthinkPresenceWorker` 头注释已经把这件事写成结论 ——
 * 「服务活着不等于 Dart isolate 活着」）。所以原生这一侧能做的只有两件：决定**发哪儿**
 * （[ConfigManager.getFnthinkChannelConfigs] + [ChannelRouting]），以及把这一条**留下来**。
 * 真正发出去的那一发由 [FnthinkFanoutWorker] 起后台引擎去做。
 *
 * 存储选 `FlutterSharedPreferences` 而不是文件，理由只有一条、且是这一族独有的：**后台那一侧的
 * Dart isolate 只能靠现成的 `SharedPreferences` 读到它**（见 [PREFS_NAME]）。⚠ 别再引 [HistoryCache]
 * 作"同一套路"的先例 —— T133 量级②之后那条离线交接队列搬到了行文件：它只经 MethodChannel 交付，
 * 不需要 Dart 直接读盘，所以它可以摆脱"每条通知都全量重写整根 JSON 数组"那种形状。
 * 而那上面已经存着同样形状的通知正文 —— 这里不是**第一份**明文正文，只是一份**待发**的。
 * 上限 [MAX_PENDING] 条，满了丢最旧：宁可少转几条，也不要在用户没察觉的情况下无限堆积。
 * ⚠ **丢的那几条必须交回调用方回传送达说法**（T147③）：它们的通知已经在历史里、送达列
 * 停在 `pending`，只打一行日志的表现是那一格永远说「发送中」——静默丢是不许的。
 * ⚠ 这一条上限与 HistoryCache 那枚 4MB 的差别在代价上：这里丢的是"这一发没转出去"，
 * 记录本身照旧在数据库里看得见；那里丢的是**还没交接出去的唯一副本**，所以它不配当存储闸。
 *
 * 一条待发项记的是**这一轮路由判下来的目标集合**，不是"再读一次配置"：
 * 重新读会把"落队之后、发送之前用户改了配置"这件事悄悄改写掉，而送达记录说的是
 * "当时确实要发给这几条"。
 *
 * **取走（读+清）由 Dart 那一侧做**，不在这里给一个 `drain()`：那份队列落在
 * `FlutterSharedPreferences` 就是为了让后台 isolate 用现成的 `SharedPreferences` 读到手，
 * 而"读"与"清"必须由同一侧连着做完 —— 一条发失败的项留在队列里，引擎下一轮会把它再发一遍，
 * 而"这一轮失败了"没有任何人替它记账，于是表现是同一条通知反复转发。
 */
class FnthinkFanoutQueue(private val context: Context) {

    companion object {
        private const val TAG = "FnthinkFanoutQueue"

        /**
         * 落进 **FlutterSharedPreferences**（不是另开一个 prefs 文件）：后台引擎那一侧读的是
         * Dart 的 `SharedPreferences` 实例，它只看得到这一个文件（键名带 `flutter.` 前缀）。
         * 另开一个文件的话，Dart 侧就得再要一扇原生→Dart 的读口，而那扇门只在引擎起起来之后
         * 才存在 —— 于是"怎么把待发项交下去"要么多一条协议，要么只能靠入口参数
         * （本工程的 `DartExecutor.DartCallback` 只有三个构造参数，没有入口参数位）。
         */
        private const val PREFS_NAME = ConfigManager.FLUTTER_PREFS_NAME
        private const val KEY_PENDING = "flutter.fnthink_fanout_pending"

        /**
         * 待发上限。引擎起一次要几秒，几秒里进来的通知会堆在一起；50 条足够把一轮
         * 突发装下，又不至于让"引擎起不来"时的丢弃量变成用户看得见的损失。
         */
        const val MAX_PENDING = 50

        /**
         * 一次落队的回执：**被挤掉的那几条**。
         *
         * ⚠ 计数不够：拿不到 id 就给不了送达说法，而那几条的通知已经在历史里
         * （T147③）。与 `DelayedPushManager.enqueue` 回 `List<NotificationInfo>` 同一条纪律。
         */
        data class EnqueueResult(val dropped: List<DroppedItem>)

        /** 被挤掉的待发项：回传只需要 id 与给人看的应用名。 */
        data class DroppedItem(val id: String, val appName: String)

        /**
         * 纯函数：把一条并进数组，返回**被挤掉的那几条**（超出 [maxPending] 从**头部**丢最旧）。
         *
         * ⚠ 返回值从「丢了多少条」改成「丢的是哪几条」（T147③）：计数只能写日志，
         * 而回传送达说法需要 id —— 那才是历史里对得上那一行的东西。
         */
        internal fun mergeIntoArray(
            arr: JSONArray,
            item: JSONObject,
            maxPending: Int,
        ): List<JSONObject> {
            arr.put(item)
            val dropped = ArrayList<JSONObject>()
            while (arr.length() > maxPending) {
                arr.optJSONObject(0)?.let { dropped.add(it) }
                arr.remove(0)
            }
            return dropped
        }

        /** 纯函数：坏 JSON 一律退化成空数组（抛在这里等于整个待发队列失效）。 */
        internal fun parseArray(raw: String?): JSONArray = try {
            JSONArray(raw ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }

        /**
         * 纯函数：把一条通知与本轮目标并成一项待发。
         *
         * 目标为空的项直接返回 null —— 「不落队」比「落一条没有目标的项」好：
         * 后者会让引擎空跑一轮，而空跑的理由（这一轮路由没选中任何幻念通道）在
         * 队列里看不出来。
         */
        internal fun buildItem(
            info: NotificationInfo,
            targets: List<FnthinkChannelConfig>,
            viaBackup: Boolean,
        ): JSONObject? {
            if (targets.isEmpty()) return null
            val arr = JSONArray()
            for (t in targets) {
                arr.put(
                    JSONObject().apply {
                        put("channel_id", t.id)
                        put("target_kind", t.targetKind)
                        put("target", t.target)
                    }
                )
            }
            return JSONObject().apply {
                put("id", info.id)
                put("title", info.title)
                put("content", info.content)
                put("appName", info.appName)
                // T189：源通知的 sbnKey 跟着这一项走 —— 收件端靠它回「回复源通知」。
                // 空串照写：读盘那一侧按缺键=空串处理，这里写不写都一样，写出来更好排查。
                put("sbnKey", info.sbnKey)
                put("time", info.time)
                put("deviceName", info.deviceName)
                put("viaBackup", viaBackup)
                put("targets", arr)
            }
        }
    }

    private val lock = Any()

    private fun prefs() = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /**
     * 落一条。返回**被挤掉的那几条**（empty = 没丢）。
     *
     * ⚠ 被挤掉的那几条不是垃圾：调用方必须逐条回传送达说法（T147③），
     * 只打一行日志的表现是那一行永远停在「发送中」。
     */
    fun enqueue(
        info: NotificationInfo,
        targets: List<FnthinkChannelConfig>,
        viaBackup: Boolean,
    ): EnqueueResult {
        val item = buildItem(info, targets, viaBackup) ?: return EnqueueResult(emptyList())
        return synchronized(lock) {
            try {
                val p = prefs()
                val arr = parseArray(p.getString(KEY_PENDING, null))
                val droppedJson = mergeIntoArray(arr, item, MAX_PENDING)
                // 队列与丢弃项来自同一次数组操作：分两次写会出现"队列写成功、丢弃项对不上"
                p.edit().putString(KEY_PENDING, arr.toString()).apply()
                DiagLog.w(
                    TAG,
                    "enqueue id=${info.id} channelKey=chan:fnthink " +
                        "targets=${targets.size} queue=${arr.length()}",
                )
                if (droppedJson.isNotEmpty()) {
                    Log.w(TAG, "待发队列已满，丢弃最旧 ${droppedJson.size} 条")
                }
                val dropped = droppedJson.mapNotNull { json ->
                    val id = json.optString("id")
                    if (id.isEmpty()) {
                        Log.e(TAG, "被丢弃的待发项没有 id，无法回传送达状态")
                        null
                    } else {
                        DroppedItem(id, json.optString("appName"))
                    }
                }
                EnqueueResult(dropped)
            } catch (e: Exception) {
                Log.e(TAG, "落队失败", e)
                EnqueueResult(emptyList())
            }
        }
    }

    /** 待发条数（诊断与守卫用）。 */
    fun pendingCount(): Int = synchronized(lock) {
        parseArray(prefs().getString(KEY_PENDING, null)).length()
    }
}
