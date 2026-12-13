package com.fnthink.notice

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

// / 邮件通道配置管理器（原生端）
// /
// / 存储策略（C2 加密改造后）：
// /   1. 密码 → 加密存储（SecurePrefs / EncryptedSharedPreferences，key: email_channel_passwords）
// /   2. 非敏感元数据 → SharedPreferences（email_channel_configs）
// /   3. Flutter 端同步时由 MethodChannel 传入完整配置（含密码），此处持久化。
// /   4. 旧版本明文密码（email_channel_passwords）在首次写入时清理；读取时作为迁移兜底。
// /   5. 加密存储不可用时 **fail-closed**：拒绝落明文，并把 secure=false 回报给界面。
object EmailManager {

    private const val TAG = "EmailManager"
    private const val PREFS_NAME = "email_channel_configs"
    private const val PREFS_PASSWORDS = "email_channel_passwords"
    private const val SECURE_KEY_PASSWORDS = "email_channel_passwords"
    private const val KEY_CHANNELS = "channels"
    private const val KEY_PASSWORDS = "passwords"

    // 两种不可用（SecurePrefs 已降级 / 加密写入抛异常）共用一句话：
    // CJK 字面量棘轮只许变薄，新增同一句只写一次。
    private const val MSG_PLAINTEXT_REFUSED = "加密存储不可用，拒绝回退明文"

    /**
     * 保存邮件通道元数据 + 密码。
     *
     * 返回 **false** = 密码没能写进系统加密存储（已 fail-closed：**绝不退化成明文**）。
     * 调用方（`setEmailChannels`）必须把这个结果回报给界面 —— 只写日志等于让用户
     * 以为"授权码已保存"，而实际后台发信拿到的是空密码。
     */
    fun saveChannels(context: Context, channelsData: List<Map<String, Any?>>): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val pwdPrefs = context.getSharedPreferences(PREFS_PASSWORDS, Context.MODE_PRIVATE)

        val metaArray = JSONArray()
        val pwdObj = JSONObject()
        val seenIds = HashSet<String>()

        for (data in channelsData) {
            val id = data["id"]?.toString() ?: ""
            val obj = JSONObject()
            data.forEach { (k, v) ->
                if (k == "password") {
                    // 密码按 id 键控：id 为空或重复会让多个通道命中同一条密码
                    // （发件时用了别的通道的授权码 → 认证失败且极难排查）。宁可不存，
                    // 也不能互相覆盖。
                    when {
                        id.isEmpty() ->
                            Log.w(TAG, "邮件通道缺少 id，跳过其密码存储（避免串通道）")
                        !seenIds.add(id) ->
                            Log.w(TAG, "邮件通道 id 重复（$id），跳过重复密码")
                        else -> pwdObj.put(id, v?.toString() ?: "")
                    }
                } else {
                    obj.put(k, v?.toString() ?: "")
                }
            }
            metaArray.put(obj)
        }

        prefs.edit().putString(KEY_CHANNELS, metaArray.toString()).apply()

        // 密码 → 加密存储。**fail-closed**：加密不可用时拒绝写入，并以返回值回报，
        // 不再把 SMTP 授权码退化成明文 XML（P1-3：那条回退没有任何界面提示，
        // 用户以为已加密保存，实际磁盘上躺着可读的授权码）。
        // 旧明文键无论成败都清掉：留着它，读取侧会拿它当"迁移兜底"，
        // 于是一次失败的保存会静默沿用旧密码，比明说失败更难排查。
        pwdPrefs.edit().remove(KEY_PASSWORDS).apply()
        val secure = writeEncryptedPasswords(context, pwdObj)
        Log.d(TAG, "保存 ${channelsData.size} 个邮件通道配置")
        return secure
    }

    /** 密码写加密存储；成功 true。任何一步不可用都只返回 false，**不落明文**。 */
    private fun writeEncryptedPasswords(context: Context, pwdObj: JSONObject): Boolean {
        if (pwdObj.length() == 0) return true
        // SecurePrefs 在 EncryptedSharedPreferences 构造失败时会降级成普通 prefs；
        // 不先问这一句，putString 会"成功"地写进未加密文件，异常路径根本走不到。
        if (!SecurePrefs.isEncrypted(context)) {
            Log.e(TAG, MSG_PLAINTEXT_REFUSED)
            return false
        }
        return try {
            SecurePrefs.get(context).edit()
                .putString(SECURE_KEY_PASSWORDS, pwdObj.toString())
                .apply()
            true
        } catch (e: Exception) {
            Log.e(TAG, MSG_PLAINTEXT_REFUSED, e)
            false
        }
    }

    /** 返回通道列表（Map 格式，供 Flutter MethodChannel 回传） */
    fun loadChannelsAsMap(context: Context): List<Map<String, String?>> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val json = prefs.getString(KEY_CHANNELS, "[]") ?: "[]"
        val result = mutableListOf<Map<String, String?>>()

        try {
            val jsonArray = JSONArray(json)
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val map = mutableMapOf<String, String?>()
                obj.keys().forEach { key -> map[key] = obj.optString(key) }
                result.add(map)
            }
        } catch (e: Exception) {
            Log.e(TAG, "加载通道列表失败", e)
        }

        return result
    }

    /** 加载启用的通道配置（含密码），供通知分发使用 */
    fun getEnabledConfigs(context: Context): List<EmailSender.EmailConfig> {
        if (ChannelMirrorInvalidator.isPending(context)) return emptyList()
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val pwdPrefs = context.getSharedPreferences(PREFS_PASSWORDS, Context.MODE_PRIVATE)

        val json = prefs.getString(KEY_CHANNELS, "[]") ?: "[]"
        val passwordsJson = readEncryptedPasswords(context)
            ?: pwdPrefs.getString(KEY_PASSWORDS, "{}")
            ?: "{}"

        val passwords = mutableMapOf<String, String>()
        try {
            val pwdObj = JSONObject(passwordsJson)
            pwdObj.keys().forEach { key -> passwords[key] = pwdObj.optString(key) }
        } catch (_: Exception) {}

        val configs = mutableListOf<EmailSender.EmailConfig>()

        try {
            val jsonArray = JSONArray(json)
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val enabled = obj.optBoolean("enabled", true)
                if (!enabled) continue

                val id = obj.optString("id", "")
                // T12：角色为「不参与」的邮件通道不推（与 webhook / 应用通道同一条规则，
                // 判断只放在这个"发送侧唯一入口"里，不在三个 sender 各写一遍）
                val role = ChannelRole.parse(obj.optString("role", ""))
                if (role == ChannelRole.NONE) continue
                configs.add(EmailSender.EmailConfig(
                    id = id,
                    smtpHost = obj.optString("smtpHost", ""),
                    // 缺省值取自描述符（EmailChannelSpec）：以前这里是第二处 465/true，
                    // 与 Dart 表单的默认值各写各的 —— 改一处就出现"存的没这个键时按 A 发、
                    // 界面上显示 B"。
                    smtpPort = obj.optInt("smtpPort", EmailChannelSpec.DEFAULT_PORT),
                    username = obj.optString("username", ""),
                    password = passwords[id] ?: "",
                    fromEmail = obj.optString("fromEmail", ""),
                    toEmails = obj.optString("toEmail", "")
                        .split(",")
                        .map { it.trim() }
                        .filter { it.isNotEmpty() },
                    useSSL = obj.optBoolean("useSSL", EmailChannelSpec.DEFAULT_USE_SSL),
                    subjectTemplate = obj.optString("subjectTemplate", "").ifBlank { null },
                    bodyTemplate = obj.optString("bodyTemplate", "").ifBlank { null },
                    role = role
                ))
            }
        } catch (e: Exception) {
            Log.e(TAG, "获取启用通道失败", e)
        }

        return configs
    }

    /**
     * 从加密存储读取密码 JSON；异常或为空时返回 null（调用方回退明文，迁移兼容）。
     *
     * 与写侧 [writeEncryptedPasswords] 同口径：**先问 isEncrypted**。`SecurePrefs.get`
     * 在 KeyStore 异常时会静默降级成普通 SharedPreferences（同一个文件名），不先问这一句，
     * 读到的就是「普通 prefs 里那个明文 key」—— 降级与「加密存储里没这个键」被混为一谈。
     *
     * 行为等价性：普通 prefs 里**从来不存在**明文 key [SECURE_KEY_PASSWORDS]（唯一写它的
     * [writeEncryptedPasswords] 被 `isEncrypted` 门控），所以降级时这条读恒为 null，
     * 加门控前后走的是同一条迁移兜底 —— 零行为变化，只把语义钉死。
     */
    private fun readEncryptedPasswords(context: Context): String? {
        if (!SecurePrefs.isEncrypted(context)) {
            Log.w(TAG, "secure storage degraded; skip encrypted password read")
            return null
        }
        return try {
            SecurePrefs.get(context)
                .getString(SECURE_KEY_PASSWORDS, null)
                ?.takeIf { it.isNotEmpty() && it != "{}" }
        } catch (e: Exception) {
            Log.e(TAG, "读取加密密码失败", e)
            null
        }
    }

    /**
     * T243 重放用：按 id 取一条**当前启用**的邮件通道配置（含密码）。
     * 返回 null = 已删除 / 已停用 / 改为不参与——调用方（EmailRetryQueue）据此把
     * 排队条目移出并回传失败，而不是拿一条用户已停用的通道继续发信。
     */
    fun findChannelById(context: Context, id: String): EmailSender.EmailConfig? {
        if (id.isEmpty()) return null
        return getEnabledConfigs(context).firstOrNull { it.id == id }
    }
}
