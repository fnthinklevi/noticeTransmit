package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 附录 B / B19：加密存储降级时，webhook / 自建应用两族的**六个读写口**一律 fail-closed。
 *
 * 旧行为：六处直接拿 `SecurePrefs.get(...)`，而 `SecurePrefs.get` 在
 * `EncryptedSharedPreferences.create` 抛异常（KeyStore 异常）时会**降级成普通
 * SharedPreferences**（同一个文件名 `FlutterSecureStorage`），`putString` 在那条路上照样
 * "成功" —— 于是 webhook 签名密钥（`secret`）与通知正文落成明文。
 *
 * 项目对邮件授权码（`EmailManager.writeEncryptedPasswords` 先问 `isEncrypted`）与邮件重试
 * 队列（R21 `EmailRetryQueue.securePrefsOrNull`）早已 fail-closed；这六处是同一件事的第二个
 * 口径。`minSdk = 24`，所以 `SecurePrefs` 注释里的「API < 23」那条降级路在真机上不存在，
 * 降级只由 KeyStore 异常触发（偶发）—— fail-closed 的代价是「那台机器那一小段时间不发」。
 *
 * **取证更正**：附录 B 原写「明文落盘 + **覆盖密文那份**」—— 覆盖不成立。加密 prefs 存的 key
 * 是 AES-SIV 加密后的 base64 串，普通 prefs 存明文 key，两者**并存**于同一文件。危害仍是
 * 「secret 以明文落在加密存储那个文件里」。
 *
 * 判据收在一个 `violations` 里，真实源码与反证样本共用同一把尺。
 */
class SecureStoreFailClosedContractTest {
    private fun src(rel: String): String =
        stripComments(File("src/main/kotlin/com/fnthink/notice/$rel").readText(Charsets.UTF_8))

    private fun stripComments(s: String): String =
        s.replace(Regex("(?s)/\\*.*?\\*/"), "")
            .lines()
            .filterNot { it.trimStart().startsWith("//") }
            .joinToString("\n")

    private val retryQueue = src("RetryQueue.kt")
    private val configManager = src("ConfigManager.kt")
    private val mainActivity = src("MainActivity.kt")

    /** 取一个方法体：从签名到下一个 4 空格缩进的成员（守卫用，不必完美）。 */
    private fun functionBody(text: String, signature: String): String {
        val start = text.indexOf(signature)
        if (start < 0) return ""
        val anchors = listOf("\n    fun ", "\n    private fun ", "\n    internal fun ", "\n}")
            .mapNotNull { anchor ->
                val i = text.indexOf(anchor, start + 1)
                if (i > start) i else null
            }
        val end = anchors.minOrNull() ?: text.length
        return text.substring(start, end)
    }

    private fun count(text: String, needle: String): Int =
        Regex(Regex.escape(needle)).findAll(text).count()

    /** 判据：返回违规清单（空 = 合格）。真实源码与反证样本共用。 */
    private fun violations(rq: String, cm: String, ma: String): List<String> {
        val bad = mutableListOf<String>()

        // ── ① RetryQueue：唯一落盘入口 + 五个口各自早退 ──────────────────
        if (!rq.contains("private fun securePrefsOrNull(context: Context): SharedPreferences?")) {
            bad += "RetryQueue 没有 securePrefsOrNull 这个唯一落盘入口"
        }
        if (!rq.contains("if (!SecurePrefs.isEncrypted(context)) {")) {
            bad += "RetryQueue 落盘前没有问 SecurePrefs.isEncrypted（try/catch 挡不住静默降级）"
        }
        if (count(rq, "SecurePrefs.get(") != 1) {
            bad += "RetryQueue 裸 SecurePrefs.get( 出现 ${count(rq, "SecurePrefs.get(")} 处（只允许 helper 里那 1 处）"
        }
        if (rq.contains("prefs(context)")) {
            bad += "RetryQueue 里还留着旧的裸 helper prefs(context)"
        }
        val rqGates = mapOf(
            "fun enqueue(" to "securePrefsOrNull(context) ?: return false",
            "fun earliestDueAt(" to "securePrefsOrNull(context)?.getString(SECURE_KEY, \"[]\")",
            "fun replayIfEligible(" to "securePrefsOrNull(context) ?: return",
            "fun removeSuccess(" to "securePrefsOrNull(context) ?: return",
            "private fun sendOne(" to "securePrefsOrNull(context) ?: return@synchronized",
        )
        for ((signature, expected) in rqGates) {
            val body = functionBody(rq, signature)
            if (body.isEmpty()) {
                bad += "RetryQueue 找不到 $signature（签名改了 ⇒ 守卫口径要跟着改）"
            } else if (!body.contains(expected)) {
                bad += "RetryQueue $signature 没有「拿不到加密存储就早退」（缺 $expected）"
            }
        }

        // ── ② ConfigManager：读 2 + 写 1 ────────────────────────────────
        val app = functionBody(cm, "private fun parseAppChannelConfigs(")
        if (app.isEmpty()) {
            bad += "ConfigManager 找不到 parseAppChannelConfigs"
        } else if (!app.contains("if (!SecurePrefs.isEncrypted(context)) return emptyList()")) {
            bad += "ConfigManager 读 secure_app_channels 前没有先问 isEncrypted"
        }
        val webhook = functionBody(cm, "private fun getEncryptedWebhookChannels(")
        if (webhook.isEmpty()) {
            bad += "ConfigManager 找不到 getEncryptedWebhookChannels"
        } else if (!webhook.contains("if (!SecurePrefs.isEncrypted(context)) return null")) {
            bad += "ConfigManager 读 secure_webhook_channels 前没有先问 isEncrypted"
        }
        val cmWrite = functionBody(cm, "fun setAppChannels(")
        if (cmWrite.isEmpty()) {
            bad += "ConfigManager 找不到 setAppChannels"
        } else if (!cmWrite.contains("if (SecurePrefs.isEncrypted(context)) {")) {
            bad += "ConfigManager 写 secure_app_channels（含 secret）没有被 isEncrypted 门控"
        }
        if (count(cm, "SecurePrefs.get(") != 3) {
            bad += "ConfigManager 裸 SecurePrefs.get( 应恰好 3 处（读 2 + 写 1），实得 ${count(cm, "SecurePrefs.get(")}"
        }

        // ── ③ MainActivity：写 2 ────────────────────────────────────────
        if (count(ma, "SecurePrefs.get(") != 2) {
            bad += "MainActivity 裸 SecurePrefs.get( 应恰好 2 处，实得 ${count(ma, "SecurePrefs.get(")}"
        }
        if (count(ma, "SecurePrefs.isEncrypted(this)") != 2) {
            bad += "MainActivity 必须两处都问 isEncrypted，实得 ${count(ma, "SecurePrefs.isEncrypted(this)")}"
        }
        val maApp = functionBody(ma, "internal fun setAppChannels(")
        if (maApp.isEmpty() || !maApp.contains("if (SecurePrefs.isEncrypted(this)) {")) {
            bad += "MainActivity.setAppChannels 写 secure_app_channels 没有被 isEncrypted 门控"
        }

        // ── ④ 跨端耦合点：两份作者写的键名必须一致 ───────────────────────
        for (key in listOf("secure_app_channels", "secure_webhook_channels")) {
            if (!cm.contains("\"$key\"") || !ma.contains("\"$key\"")) {
                bad += "ConfigManager 与 MainActivity 必须写同一把键 $key（各写各的 ⇒ 守卫只护住一半）"
            }
        }

        return bad
    }

    @Test
    fun sixPortsAllRefuseDegradedSecureStorage() {
        val bad = violations(retryQueue, configManager, mainActivity)
        assertTrue("B19 守卫被破坏：\n" + bad.joinToString("\n"), bad.isEmpty())
    }

    @Test
    fun retryQueueStillCommitsItsWrites() {
        val body = functionBody(retryQueue, "fun replayIfEligible(")
        assertTrue("找不到 replayIfEligible", body.isNotEmpty())
        // 取出的那把 prefs 既用于读，也用于写回 —— 中途换成别的句柄就可能写回明文存储。
        assertTrue(
            "replayIfEligible 里出现了第二把 prefs 句柄",
            count(body, "prefs.edit()") == 2,
        )
        assertTrue(
            "replayIfEligible 必须仍然 commit()（apply 在进程被杀时可能整笔丢失）",
            body.contains(".commit()"),
        )
    }

    @Test
    fun plaintextMirrorsStillWritten() {
        // 明文脱敏镜像（剔除 secret）是既有设计，不该被 fail-closed 一起收掉 ——
        // 收掉会让「低版本原生端兜底」与 URL 同步一起失效。
        val maApp = functionBody(mainActivity, "internal fun setAppChannels(")
        assertTrue(
            "MainActivity.setAppChannels 必须仍然写 flutter.app_channels 脱敏镜像",
            maApp.contains("\"flutter.app_channels\""),
        )
        val cmApp = functionBody(configManager, "fun setAppChannels(")
        assertTrue(
            "ConfigManager.setAppChannels 必须仍然写 flutter.app_channels 脱敏镜像",
            cmApp.contains("\"flutter.app_channels\""),
        )
    }

    // ── 反证自检：换回裸取 / 去掉询问，判据必须报红 ────────────────────────

    @Test
    fun revertingRetryQueueToBareGetIsCaught() {
        val mutated = retryQueue.replace(
            "val prefs = securePrefsOrNull(context) ?: return false",
            "val prefs = SecurePrefs.get(context)",
        )
        assertTrue("反证样本没有真的改掉 enqueue 的取法", mutated != retryQueue)
        val bad = violations(mutated, configManager, mainActivity)
        assertTrue(
            "判据放过了「裸 SecurePrefs.get 多出一处」",
            bad.any { it.contains("RetryQueue 裸 SecurePrefs.get(") },
        )
        assertTrue(
            "判据放过了「enqueue 没有早退」",
            bad.any { it.contains("fun enqueue( 没有「拿不到加密存储就早退」") },
        )
    }

    @Test
    fun droppingIsEncryptedQuestionIsCaught() {
        val mutated = retryQueue.replace(
            "if (!SecurePrefs.isEncrypted(context)) {",
            "if (false) {",
        )
        assertTrue("反证样本没有真的去掉 isEncrypted", mutated != retryQueue)
        val bad = violations(mutated, configManager, mainActivity)
        assertTrue(
            "判据放过了「没问 isEncrypted」",
            bad.any { it.contains("RetryQueue 落盘前没有问 SecurePrefs.isEncrypted") },
        )
    }

    @Test
    fun ungatingConfigManagerWriteIsCaught() {
        val mutated = configManager.replace(
            "if (SecurePrefs.isEncrypted(context)) {",
            "if (true) {",
        )
        assertTrue("反证样本没有真的摘掉写侧门控", mutated != configManager)
        val bad = violations(retryQueue, mutated, mainActivity)
        assertTrue(
            "判据放过了「写侧没有门控」",
            bad.any { it.contains("写 secure_app_channels（含 secret）没有被 isEncrypted 门控") },
        )
    }

    @Test
    fun ungatingMainActivityWriteIsCaught() {
        val mutated = mainActivity.replace(
            "if (SecurePrefs.isEncrypted(this)) {",
            "if (true) {",
        )
        assertTrue("反证样本没有真的摘掉 MainActivity 门控", mutated != mainActivity)
        val bad = violations(retryQueue, configManager, mutated)
        assertTrue(
            "判据放过了「MainActivity 没问 isEncrypted」",
            bad.any { it.contains("MainActivity 必须两处都问 isEncrypted") },
        )
    }
}
