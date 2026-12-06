package com.fnthink.notice

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * 原生端加密存储访问器（C2）。
 *
 * 与 flutter_secure_storage 9.2.4（encryptedSharedPreferences: true）保持完全同源：
 * - 同一文件：`FlutterSecureStorage`
 * - 同一主密钥：AndroidKeyStore 中 alias 为 [MasterKey.DEFAULT_MASTER_KEY_ALIAS]
 * - 同一加密方案：PrefKey AES256_SIV + PrefValue AES256_GCM
 *
 * 因此 Flutter 端经 flutter_secure_storage 写入的 `secure_webhook_channels` 等键，
 * 原生端可在此直接读取；原生端写入的键 Flutter 端同样可读。
 *
 * ⚠️ 低版本系统（API < 23）不支持 EncryptedSharedPreferences，
 * 构造失败时回退普通 SharedPreferences（此时无加密保护，保持旧行为）。
 */
object SecurePrefs {
    private const val TAG = "SecurePrefs"
    private const val FILE_NAME = "FlutterSecureStorage"
    private const val PLUGIN_CONFIG_FILE = "FlutterSecureStorageConfiguration:$FILE_NAME"
    private const val PLUGIN_ESP_MIGRATED_KEY = "ENCRYPTED_PREFERENCES_MIGRATED"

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
     * 让 flutter_secure_storage 10.x 跳过旧 EncryptedSharedPreferences（ESP）迁移。
     *
     * 现场：插件初始化时看到 `FlutterSecureStorage` 里还有旧 ESP 的数据，于是尝试
     * `EncryptedSharedPreferences.create(...).all` 去迁移；但旧主密钥已经失效，读就抛
     * `SecurityException: Could not decrypt key`。插件捕获后**回退到旧 ESP**，下一次
     * 冷启动又重试，日志里每次启动都出现两次 `E/FlutterSecureStorage`。
     *
     * 实际上 Dart 侧已经在用 v10 的自定义 cipher（DB 加密钥读得出来、功能正常），
     * 旧 ESP 里的密文本来就已经不可解密。这里在 Flutter 引擎初始化**之前**探测一次：
     * 旧 ESP 读不出来就把插件的 `ENCRYPTED_PREFERENCES_MIGRATED` 标记写为 true，
     * 插件下一行 `if (!isAlreadyMigrated ...)` 直接跳过旧 ESP，走自定义 cipher。
     *
     * 只标记、不删数据：旧文件原样保留，日后若拿到旧密钥仍可人工恢复；标记只影响
     * 插件是否还去尝试迁移。
     */
    @Synchronized
    fun ensurePluginSkipsLegacyEsp(context: Context) {
        val app = context.applicationContext
        val config = app.getSharedPreferences(PLUGIN_CONFIG_FILE, Context.MODE_PRIVATE)
        if (config.getBoolean(PLUGIN_ESP_MIGRATED_KEY, false)) return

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
            // commit 而不是 apply：下一次 Flutter 引擎初始化马上读这个标记，必须同步落盘。
            config.edit().putBoolean(PLUGIN_ESP_MIGRATED_KEY, true).commit()
            Log.w(TAG, "wrote $PLUGIN_ESP_MIGRATED_KEY=true")
        }
    }
}
