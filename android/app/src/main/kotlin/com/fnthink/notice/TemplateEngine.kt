package com.fnthink.notice

import android.util.Log
import org.json.JSONObject

/**
 * 推送模板引擎
 *
 * 解决问题：原 WebhookPayloadBuilder 对每种平台只能输出固定格式，用户无法自定义消息样式。
 *
 * 支持的 message_format：
 * - default：回退到平台默认 payload（企微/钉钉/飞书走 buildXxx，不应用模板）
 * - text：纯文本，模板变量替换后的字符串作为 text 内容（平台兼容）
 * - markdown：Markdown 格式（企微/钉钉/飞书走 markdown msgtype，通用 webhook 走 markdown 字段）
 * - json：自定义 JSON 模板，模板中变量被替换后作为 JSON body 发送
 * - xml：XML 格式，作为 application/xml 发送
 *
 * 变量占位符：%appName% %title% %content% %subText% %time% %deviceName%
 *             %packageName% %notifyType% %simInfo% %sender% %phoneNumber%
 *             %timestamp% %durationStr% %callState%
 *             %count% %titles%（F3 聚合推送专用：聚合条数与成员标题摘要；
 *             非聚合推送渲染为空串）
 *             %battery% %network%（T186 片1 设备态读数：电量 0-100；网络为
 *             none/vpn/wifi/ethernet/cellular/other 六枚原值；读不到渲染为空串）
 *
 * 平台兼容性：
 * - 企微/钉钉/飞书：text/markdown 生效（修改 msgtype），其他格式回退默认
 * - 通用 webhook：所有格式均生效（修改 body 或 Content-Type）
 */
object TemplateEngine {
    private const val TAG = "TemplateEngine"

    /**
     * 用户可选的消息格式档位（**唯一定义处**）。
     *
     * T08-B 之前这份名单在 Dart 侧还有一份枚举副本（`WebhookMessageFormat`），
     * 加一个格式要改两处，漏一处就是"原生能发但界面上选不到"；而且 Dart 那份
     * 遇到不认识的存量值会**静默回退成 default** —— 用户只是打开设置页看了一眼，
     * 存着的格式就被改了。现在 Dart 只渲染原生给的档位（`getChannelDescriptors`
     * 一并导出），不认识的值原样留着显示。
     *
     * `default` = 不覆写平台包装；其余每一项都必须在 [presetTemplate] 里有预置模板
     * （约束由 `TemplateEngineTest` 钉住：选了档位却拿不到模板 = 选了个没用的东西）。
     */
    val formatOptions: List<String> =
        listOf("default", "text", "markdown", "json", "xml")

    /**
     * 变量集合（值已格式化为字符串，null → 空串）
     */
    data class Vars(
        val appName: String = "",
        val title: String = "",
        val content: String = "",
        val subText: String = "",
        val time: String = "",
        val deviceName: String = "",
        val packageName: String = "",
        val notifyType: String = "",
        val simInfo: String? = null,
        val sender: String? = null,
        val phoneNumber: String? = null,
        val durationStr: String? = null,
        val callState: String? = null,
        val timestamp: Long = System.currentTimeMillis(),
        /** F3 聚合推送：%count% 聚合条数（0 表示非聚合推送，占位符渲染为空） */
        val mergeCount: Int = 0,
        /** F3 聚合推送：%titles% 成员标题摘要（空表示非聚合推送） */
        val mergeTitles: String = "",
        /**
         * T186 片1：%battery% 电量（0-100）；null = 读不到 ⇒ 渲染空串（不拿 0 冒充）。
         */
        val batteryPercent: Int? = null,
        /** T186 片1：%network% 网络类型（六枚原值）；空串 = 读不到 */
        val networkType: String = ""
    )

    /**
     * 预置模板（用户 message_template 为空时使用）。
     * key = message_format，value = 模板字符串。
     */
    fun presetTemplate(format: String): String? = when (format) {
        // 预置模板跟随应用语言（I18n），避免英文模式下输出中文标签
        "text" -> "[%appName%] %title%\n%content%\n${I18n.timeLabel()}: %time% · ${I18n.deviceLabel()}: %deviceName%"
        "markdown" -> "## %title%\n> **%appName%** · %time%\n\n%content%\n\n---\n📱 ${I18n.deviceLabel()}: %deviceName%"
        "json" -> """{"title":"%title%","content":"%content%","appName":"%appName%","time":"%time%","deviceName":"%deviceName%","type":"%notifyType%","timestamp":%timestamp%}"""
        "xml" -> "<notification>\n  <title>%title%</title>\n  <content>%content%</content>\n  <appName>%appName%</appName>\n  <time>%time%</time>\n  <deviceName>%deviceName%</deviceName>\n  <type>%notifyType%</type>\n</notification>"
        else -> null
    }

    /**
     * 渲染模板：替换所有变量占位符。
     * @param template 模板字符串（含 %var% 占位符）
     * @param vars 变量集合
     * @return 替换后的字符串；若 template 为空，返回空串
     */
    fun render(template: String, vars: Vars): String {
        if (template.isEmpty()) return ""
        val map = buildMap {
            put("appName", vars.appName)
            put("title", vars.title)
            put("content", vars.content)
            put("subText", vars.subText)
            put("time", vars.time)
            put("deviceName", vars.deviceName)
            put("packageName", vars.packageName)
            put("notifyType", vars.notifyType)
            put("simInfo", vars.simInfo ?: "")
            put("sender", vars.sender ?: "")
            put("phoneNumber", vars.phoneNumber ?: "")
            put("durationStr", vars.durationStr ?: "")
            put("callState", vars.callState ?: "")
            put("timestamp", vars.timestamp.toString())
            // F3 聚合变量：非聚合推送（mergeCount=0）渲染为空串，便于模板条件性使用
            put("count", if (vars.mergeCount > 0) vars.mergeCount.toString() else "")
            put("titles", vars.mergeTitles)
            // T186 片1 设备态变量：读不到渲染空串（模板里用了也不会留下垃圾字面量）
            put("battery", vars.batteryPercent?.toString() ?: "")
            put("network", vars.networkType)
        }
        var result = template
        for ((k, v) in map) {
            result = result.replace("%$k%", escape(v, template))
        }
        // 名单外的占位符（用户手打 / 变量改名后遗留）不得原样留在正文里：留着就是
        // "我明明设置了却没生效"，用户分不清是模板写错还是变量不存在。
        val stripped = stripUnknownPlaceholders(result)
        if (stripped.removed.isNotEmpty()) {
            Log.w(TAG, "template has unknown placeholders, cleaned: ${stripped.removed.joinToString()}")
        }
        return stripped.text
    }

    /**
     * 名单外占位符的匹配式。
     *
     * ⚠ 三条保守约束都是为了**不误删用户自己的正文**：
     * - 前后不许紧贴字母数字或 `%`：`50%off%` 这类折扣文案不会被当成占位符；
     * - 内容必须是标识符形态（字母 / 下划线开头）：`%20%` 这类数字片段不匹配；
     * - 内容恰为两位十六进制的整段（`%E4%`，即 `%E4%B8%AD` 这种 URL 编码串里的片段）
     *   在 [stripUnknownPlaceholders] 里单独放行。
     */
    private val UNKNOWN_PLACEHOLDER =
        Regex("(?<![A-Za-z0-9%])%[A-Za-z_][A-Za-z0-9_]*%(?![A-Za-z0-9%])")

    /** URL 编码片段（`%E4%` 这种两位十六进制）—— 与变量名形态撞车，必须放行。 */
    private val URL_ENCODED_TOKEN = Regex("^%[0-9A-Fa-f]{2}%$")

    /** 清理结果：文本 + 被清掉的占位符（去重，保持出现顺序）。 */
    internal data class StripResult(val text: String, val removed: List<String>)

    /**
     * 把名单外的 `%xxx%` 清成空串，并返回被清掉的那些 token（供调用方记日志）。
     *
     * ⚠ 宁可漏清也不误删：漏清的代价是维持现状（字面量留着），误删的代价是**改坏用户正文**。
     */
    internal fun stripUnknownPlaceholders(text: String): StripResult {
        if (!text.contains('%')) return StripResult(text, emptyList())
        val removed = LinkedHashSet<String>()
        val out = UNKNOWN_PLACEHOLDER.replace(text) { m ->
            val token = m.value
            if (URL_ENCODED_TOKEN.matches(token)) {
                token
            } else {
                removed.add(token)
                ""
            }
        }
        return StripResult(out, removed.toList())
    }

    /**
     * 根据变量值转义：JSON 模板中字符串需转义引号/反斜杠；
     * XML 模板中转义 < > &；其他格式原样返回。
     */
    private fun escape(value: String, template: String): String {
        val trimmed = template.trimStart()
        return when {
            trimmed.startsWith("{") || trimmed.startsWith("[") ->
                value.replace("\\", "\\\\").replace("\"", "\\\"")
            trimmed.startsWith("<") ->
                value
                    .replace("&", "&amp;")
                    .replace("<", "&lt;")
                    .replace(">", "&gt;")
            else -> value
        }
    }

    /**
     * 判断该格式是否为平台原生支持（企微/钉钉/飞书）。
     * - default/text/markdown：平台原生支持（修改 msgtype）
     * - json/xml：平台不支持（回退默认 payload）
     */
    fun isPlatformSupported(format: String): Boolean = when (format) {
        "default", "text", "markdown" -> true
        else -> false
    }

    /**
     * 构造发送给通用 webhook 的 body 与 Content-Type。
     * @return Pair(body, contentType)；format=default 时返回 null（由调用方走默认逻辑）
     */
    fun buildGenericBody(
        format: String,
        template: String,
        vars: Vars
    ): Pair<String, String>? {
        val tpl = if (template.isEmpty()) presetTemplate(format) ?: return null else template
        val rendered = render(tpl, vars)
        val contentType = when (format) {
            "json" -> "application/json; charset=utf-8"
            "xml" -> "application/xml; charset=utf-8"
            else -> "text/plain; charset=utf-8"
        }
        // json/xml 直接发送；text/markdown 走纯文本 body
        return Pair(rendered, contentType)
    }

    /**
     * 构造企微/钉钉/飞书的 payload（包裹在平台 msgtype 结构中）。
     * @param type webhook 平台类型
     * @param format 消息格式（default/text/markdown）
     * @param template 自定义模板
     * @param vars 变量集合
     * @return 平台 payload JSON 字符串；format=default 时返回 null（走默认 buildXxx）
     */
    fun buildPlatformPayload(
        type: WebhookPayloadBuilder.WebhookType,
        format: String,
        template: String,
        vars: Vars,
        chatId: String = ""
    ): String? {
        if (format == "default") return null
        if (!isPlatformSupported(format)) return null

        val tpl = if (template.isEmpty()) presetTemplate(format) ?: return null else template
        val rendered = render(tpl, vars)

        // 分派经 ChannelRegistry 描述符表；未登记 platformPayload 的通道（GENERIC /
        // Server酱 / PushPlus）返回 null，走文本或独立发送路径（与原行为一致）
        return ChannelRegistry.spec(type).platformPayload
            ?.invoke(vars, rendered, format, chatId)
    }
}
