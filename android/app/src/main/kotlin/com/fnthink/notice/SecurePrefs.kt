package com.fnthink.notice

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.security.KeyStore

/**
 * 原生端加密存储访问器（C2）。
 *
 * 原生侧自己维护一份 androidx EncryptedSharedPreferences 加密存储：
 * - 文件：`FlutterSecureStorage`
 * - 主密钥：AndroidKeyStore 中 alias 为 [MasterKey.DEFAULT_MASTER_KEY_ALIAS]
 * - 加密方案：PrefKey AES256_SIV + PrefValue AES256_GCM
 *
 * Dart 侧 flutter_secure_storage 10/11 使用自定义 cipher，以带默认前缀的原始键写入
 * 同一文件；两边键空间隔离、各自维护同逻辑键的副本。原生端通过 `setWebhookChannels`
 * / `setAppChannels` 收到 Dart 同步的值后写这里，后台发送读这里。
 *
 * ⚠️ 低版本系统（API < 23）不支持 EncryptedSharedPreferences，
 * 构造失败时回退普通 SharedPreferences（此时无加密保护，保持旧行为）。
 */
object SecurePrefs {
    private const val TAG = "SecurePrefs"
    private const val FILE_NAME = "FlutterSecureStorage"
    private const val PLUGIN_CONFIG_FILE = "FlutterSecureStorageConfiguration:$FILE_NAME"
    private const val PLUGIN_ESP_MIGRATED_KEY = "ENCRYPTED_PREFERENCES_MIGRATED"
    private const val ANDROID_KEYSTORE = "AndroidKeyStore"
    private const val ESP_KEYSET_KEY_PREFIX = "__androidx_security_crypto_encrypted_prefs_"

    // flutter_secure_storage 10.x 自定义 cipher 写进同一份 prefs 的键前缀（默认配置），
    // 完整形状是 `<prefix>_<原键名>`。它不是旧 ESP 数据。
    private const val PLUGIN_DATA_KEY_PREFIX = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg"

    // 每进程只探测一次：Application 与 Activity 都会调，而正常设备上插件标记不会被写
    // （旧 ESP 可读 ⇒ 不写），之前会每次冷启动重复跑两遍 ESP 初始化。
    @Volatile private var legacyEspChecked = false

    // 该访问器会被 IO 线程（WebhookSender / AppChannelSender / 协程）与主线程并发调用，
    // 裸 HashMap 并发读写会丢条目甚至抛 ConcurrentModificationException——
    // 表现为偶发「读到空通道配置」。构建可能重复一次，但返回值一律取已入表的那个。
    private val cache = java.util.concurrent.ConcurrentHashMap<Context, SharedPreferences>()
    private val encryptedCache = java.util.concurrent.ConcurrentHashMap<Context, Boolean>()

    /** 与 flutter_secure_storage 的 initializeEncryptedSharedPreferencesManager 参数一致 */
    private fun buildMasterKey(context: Context): MasterKey {
        return MasterKey.Builder(context)
            .setKeyGenParameterSpec(
                KeyGenParameterSpec.Builder(
                    MasterKey.DEFAULT_MASTER_KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setKeySize(256)
                    .build(),
            )
            .build()
    }

    fun get(context: Context): SharedPreferences {
        cache[context.applicationContext]?.let { return it }
        val prefs = try {
            val created = EncryptedSharedPreferences.create(
                context.applicationContext,
                FILE_NAME,
                buildMasterKey(context.applicationContext),
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
            )
            encryptedCache[context.applicationContext] = true
            created
        } catch (e: Exception) {
            // API < 23 或 KeyStore 异常时降级为明文，避免功能不可用
            Log.w(TAG, "EncryptedSharedPreferences 不可用，降级明文", e)
            encryptedCache[context.applicationContext] = false
            context.applicationContext.getSharedPreferences(FILE_NAME, Context.MODE_PRIVATE)
        }
        cache[context.applicationContext] = prefs
        return prefs
    }

    fun isEncrypted(context: Context): Boolean {
        get(context)
        return encryptedCache[context.applicationContext] == true
    }

    /**
     * 旧 ESP 文件里是否真存着**用户数据**。
     *
     * 不算旧 ESP 数据的键：① AndroidX ESP 自己的两枚 keyset 元数据键；
     * ② flutter_secure_storage 10.x 自定义 cipher 写在同一文件里的条目（前缀见
     * [PLUGIN_DATA_KEY_PREFIX]）。只有剩下的加密键名才是旧 ESP 留下的用户条目。
     */
    internal fun legacyEspHasUserData(keys: Set<String>): Boolean = keys.any { key ->
        !key.startsWith(ESP_KEYSET_KEY_PREFIX) && !key.startsWith("${PLUGIN_DATA_KEY_PREFIX}_")
    }

    private fun markPluginEspMigrated(
        config: SharedPreferences,
        reason: String,
    ) {
        // commit 而不是 apply：下一次 Flutter 引擎初始化马上读这个标记，必须同步落盘。
        config.edit().putBoolean(PLUGIN_ESP_MIGRATED_KEY, true).commit()
        Log.i(TAG, "wrote $PLUGIN_ESP_MIGRATED_KEY=true ($reason)")
    }

    /**
     * 没有任何旧 ESP 用户数据时，把之前版本在首启时顺手留下的东西清干净：
     * keyset 元数据键 + `_androidx_security_master_key_` 主密钥。
     *
     * 顺序与安全性：先确认文件里只剩元数据/插件 10.x 条目，才删主密钥；否则旧 ESP 用户
     * 数据会永久解不开。主密钥删掉后 ESP 下次真被 [get] 用到会重建 keyset，所以文件里的
     * 元数据键也要一起清掉，免得 Tink 拿着旧 keyset 找不到主密钥而整条 ESP 初始化失败。
     */
    private fun cleanupOrphanLegacyEsp(
        app: Context,
        config: SharedPreferences,
    ) {
        val raw = app.getSharedPreferences(FILE_NAME, Context.MODE_PRIVATE)
        val staleKeysetKeys = raw.all.keys.filter { it.startsWith(ESP_KEYSET_KEY_PREFIX) }
        if (staleKeysetKeys.isNotEmpty()) {
            val editor = raw.edit()
            for (key in staleKeysetKeys) editor.remove(key)
            editor.commit()
        }
        runCatching {
            val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            if (ks.containsAlias(MasterKey.DEFAULT_MASTER_KEY_ALIAS)) {
                ks.deleteEntry(MasterKey.DEFAULT_MASTER_KEY_ALIAS)
                Log.i(TAG, "deleted orphan legacy ESP master key ${MasterKey.DEFAULT_MASTER_KEY_ALIAS}")
            }
        }.onFailure { e ->
            Log.w(TAG, "failed to delete orphan legacy ESP master key", e)
        }
        markPluginEspMigrated(config, "no legacy ESP user data")
    }

    /**
     * 让 flutter_secure_storage 10.x 跳过旧 EncryptedSharedPreferences（ESP）迁移。
     *
     * 现场（插件仍在 10.x 时）：插件初始化时看到 `FlutterSecureStorage` 里还有旧 ESP 的数据，
     * 于是尝试 `EncryptedSharedPreferences.create(...).all` 去迁移；但旧主密钥已经失效，读就抛
     * `SecurityException: Could not decrypt key`。插件捕获后**回退到旧 ESP**，下一次
     * 冷启动又重试，日志里每次启动都出现两次 `E/FlutterSecureStorage`。
     *
     * 实际上 Dart 侧已经在用 v10 的自定义 cipher（DB 加密钥读得出来、功能正常），
     * 旧 ESP 里的密文本来就已经不可解密。这里在 Flutter 引擎初始化**之前**探测一次：
     * 旧 ESP 读不出来就把插件的 `ENCRYPTED_PREFERENCES_MIGRATED` 标记写为 true，
     * 插件下一行 `if (!isAlreadyMigrated ...)` 直接跳过旧 ESP，走自定义 cipher。
     *
     * v11 插件已彻底移除 ESP 后端与迁移流程，不再读取本标记；但这里对旧 keyset 元数据与
     * 孤立主密钥的清理、以及"绝不在探测阶段补建主密钥"的边界仍保留。
     *
     * 口径（2026-12-18 收紧）：不再为了"探测"去 `buildMasterKey` ——
     * `MasterKey.Builder.build()` 内部 `MasterKeys.getOrCreate` 会**当场生成**主密钥，
     * 于是新装应用首启就在系统密钥库里留下一把 `_androidx_security_master_key_`。
     * 现在先看原始 prefs 有没有旧 ESP 用户数据；没有就只清痕迹并写跳过标记，不碰 KeyStore。
     * 有旧数据时也要先确认主密钥已存在才尝试解密；主密钥不在就直接标记跳过，绝不补建。
     *
     * 只标记、不删旧 ESP 用户数据：旧密文原样保留，日后若拿到旧密钥仍可人工恢复。
     */
    @Synchronized
    fun ensurePluginSkipsLegacyEsp(context: Context) {
        if (legacyEspChecked) return
        val app = context.applicationContext
        val config = app.getSharedPreferences(PLUGIN_CONFIG_FILE, Context.MODE_PRIVATE)
        if (config.getBoolean(PLUGIN_ESP_MIGRATED_KEY, false)) {
            legacyEspChecked = true
            return
        }

        val rawKeys = app.getSharedPreferences(FILE_NAME, Context.MODE_PRIVATE).all.keys
        if (!legacyEspHasUserData(rawKeys)) {
            cleanupOrphanLegacyEsp(app, config)
            legacyEspChecked = true
            return
        }

        // 有旧 ESP 用户数据：先查主密钥是否已经存在（只读，不生成）。主密钥不在 ⇒
        // 旧数据本来就解不开，直接写跳过标记，绝不让 getOrCreate 顺手造一把新钥。
        val masterKeyExists = runCatching {
            KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
                .containsAlias(MasterKey.DEFAULT_MASTER_KEY_ALIAS)
        }.getOrDefault(false)
        if (!masterKeyExists) {
            markPluginEspMigrated(config, "legacy ESP data exists but master key is absent")
            legacyEspChecked = true
            return
        }

        val legacyReadable = try {
            // 与插件初始化走同一条路：create 本身不一定报错，getAll 才会触发 keyset 解密。
            EncryptedSharedPreferences.create(
                app,
                FILE_NAME,
                buildMasterKey(app),
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
            ).all
            true
        } catch (e: Exception) {
            Log.w(
                TAG,
                "legacy EncryptedSharedPreferences is not decryptable; marking plugin to skip ESP migration (avoids 'Could not decrypt key' on every cold start)",
                e,
            )
            false
        }

        if (!legacyReadable) {
            markPluginEspMigrated(config, "legacy ESP data is not decryptable")
        }
        legacyEspChecked = true
    }
}
