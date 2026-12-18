package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * AndroidKeyStore 卫生（2026-12-18）：新装应用首启不许再在系统密钥库留下
 * `_androidx_security_master_key_`；没有旧 ESP 用户数据时，把旧版本顺手留下的 keyset
 * 元数据与孤立主密钥一起清掉；有旧用户数据时只标记跳过、不删数据、不补建主密钥。
 *
 * 两类断言：
 *  ① 纯函数：`legacyEspHasUserData` 对四种键集合的判定；
 *  ② 源码守卫：`ensurePluginSkipsLegacyEsp` 里任何会建钥的调用都必须排在
 *     "查旧数据 / 查主密钥是否存在"之后，且无用户数据分支真的清了 keyset 与主密钥。
 */
class SecurePrefsKeystoreHygieneTest {
    private val source = File("src/main/kotlin/com/fnthink/notice/SecurePrefs.kt")
        .readText(Charsets.UTF_8)

    private fun functionBody(signature: String): String {
        val start = source.indexOf(signature)
        if (start < 0) return ""
        val anchors = listOf("\n    fun ", "\n    private fun ", "\n    internal fun ", "\n    @Synchronized", "\n}")
            .mapNotNull { anchor ->
                val i = source.indexOf(anchor, start + 1)
                if (i > start) i else null
            }
        return source.substring(start, anchors.minOrNull() ?: source.length)
    }

    private val ensureBody = functionBody("fun ensurePluginSkipsLegacyEsp")
    private val cleanupBody = functionBody("fun cleanupOrphanLegacyEsp")

    @Test
    fun legacyEspHasUserData_onlyCountsRealUserKeys() {
        // 空文件 / 只有 ESP keyset 元数据 / 只有插件 v10 自定义 cipher 条目 ⇒ 没有旧用户数据
        assertFalse(SecurePrefs.legacyEspHasUserData(emptySet()))
        assertFalse(
            SecurePrefs.legacyEspHasUserData(
                setOf(
                    "__androidx_security_crypto_encrypted_prefs_key_keyset__",
                    "__androidx_security_crypto_encrypted_prefs_value_keyset__",
                ),
            ),
        )
        assertFalse(
            SecurePrefs.legacyEspHasUserData(
                setOf("VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg_db_encryption_key"),
            ),
        )
        // 任何别的键（旧 ESP 加密后的键名）⇒ 算旧用户数据，绝不许清
        assertTrue(
            SecurePrefs.legacyEspHasUserData(
                setOf("__androidx_security_crypto_encrypted_prefs_key_keyset__", "AES_SIV_ENCRYPTED_KEY_BLOB"),
            ),
        )
    }

    @Test
    fun ensureBody_neverCreatesMasterKeyBeforeCheckingLegacyData() {
        assertTrue("ensurePluginSkipsLegacyEsp 必须存在且按每进程一次守卫", ensureBody.contains("legacyEspChecked"))
        val firstBuild = ensureBody.indexOf("buildMasterKey")
        assertTrue("ensure 里只应在旧 ESP 用户数据可读时（最后一段）才 buildMasterKey", firstBuild > 0)
        val firstLegacyCheck = ensureBody.indexOf("legacyEspHasUserData")
        val firstAliasCheck = ensureBody.indexOf("containsAlias(MasterKey.DEFAULT_MASTER_KEY_ALIAS)")
        assertTrue("必须先查旧用户数据", firstLegacyCheck in 0 until firstBuild)
        assertTrue("必须先只读查主密钥是否存在", firstAliasCheck in 0 until firstBuild)
        assertTrue(
            "无用户数据分支必须调用 cleanupOrphanLegacyEsp",
            ensureBody.contains("cleanupOrphanLegacyEsp(app, config)"),
        )
    }

    @Test
    fun cleanup_removesStaleKeysetMetadataAndOrphanMasterKey() {
        assertTrue(cleanupBody.contains("remove(key)"))
        assertTrue(cleanupBody.contains("deleteEntry(MasterKey.DEFAULT_MASTER_KEY_ALIAS)"))
        assertTrue("清理后必须写插件跳过标记", cleanupBody.contains("markPluginEspMigrated"))
    }
}
