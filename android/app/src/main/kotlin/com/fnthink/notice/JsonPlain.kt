package com.fnthink.notice

import org.json.JSONArray
import org.json.JSONObject

/**
 * org.json 对象 → MethodChannel 可编码的纯 Kotlin 结构（**递归到底**）。
 *
 * ⚠ 为什么必须递归：`StandardMessageCodec.writeValue` 只认
 * `Boolean / Number / CharSequence / byte[] / int[] / long[] / double[] / float[] / java.util.List / java.util.Map`，
 * 其余一律抛 `IllegalArgumentException("Unsupported value: …")`。而 `org.json.JSONArray`
 * **不是** `java.util.List` —— 直接把 `JSONObject.get(k)` 的原值塞进 Map，等于把一颗定时炸弹
 * 交给编码器。
 *
 * 2026-12-11 的现场（"转发历史未存入通知转发历史"）：离线交接那条路
 * （`HistoryCache.drainAll`）自己带了一份**不递归**的 `toMap()`，而主链路的每条记录都带
 * `routedChannels`（`JSONArray`，见 `WebhookSender.sendBroadcast`）⇒ 交付那一发在编码时抛，
 * 又被 `ChannelScope.postSuccess` 的 `catch (_: Exception)` 吞掉 ⇒ Dart 侧
 * `drainOfflineCache` **永远等不到回包**（不是报错，是挂死）⇒ App 关闭期间到达的通知
 * 永远进不了 `notifications` 表。
 *
 * 所以这一份是**唯一作者**：`HistoryCache` 与 `MainActivity` 都走它，
 * 不许再出现第三份写法（`NativeJsonSerializationContractTest` 钉的是另一头
 * `toNativeJson`，那一头管"写进 org.json"，这一头管"从 org.json 读出来交给通道"）。
 */
internal object JsonPlain {

    /** 任意 org.json 值 → 可编码结构。嵌套任意深度都要转换；`JSONObject.NULL` 退化成 null。 */
    fun of(value: Any?): Any? = when (value) {
        JSONObject.NULL -> null
        is JSONObject -> {
            val map = LinkedHashMap<String, Any?>()
            val keys = value.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                map[key] = of(value.get(key))
            }
            map
        }
        is JSONArray -> {
            val list = ArrayList<Any?>(value.length())
            for (i in 0 until value.length()) {
                list.add(of(value.get(i)))
            }
            list
        }
        else -> value
    }

    /** 一条记录（`JSONObject`）→ 可编码的 `Map`。 */
    fun record(obj: JSONObject): Map<String, Any?> {
        val map = LinkedHashMap<String, Any?>()
        val keys = obj.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            map[key] = of(obj.get(key))
        }
        return map
    }
}
