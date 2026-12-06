package com.fnthink.notice

import android.app.Application

/**
 * 进程级入口：只做一件事 —— 在任何 FlutterEngine/插件初始化之前，把
 * flutter_secure_storage 的「旧 ESP 已不可读」标记写下去。
 *
 * 为什么不能放在 MainActivity：后台引擎（WorkManager / 常驻服务）可能先于 Activity
 * 创建并注册插件，等 Activity.onCreate 再写就晚了 —— 那一次仍会打出
 * `E/FlutterSecureStorage: Could not decrypt key`。Application.onCreate 是进程里
 * 最早能跑业务代码的位置。
 */
class NoticeApplication : Application() {
    override fun onCreate() {
        SecurePrefs.ensurePluginSkipsLegacyEsp(this)
        super.onCreate()
    }
}
