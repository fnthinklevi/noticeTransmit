package com.fnthink.notice

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 常驻通知（前台服务通知）显隐状态机契约守卫（v1.59）。
 *
 * 背景：通知栏常驻通知的显示与消失横跨 5 个场景（开始监听 / 停止监听 /
 * 进程终止 / 自启动保活 / 权限缺失），各场景的实现点分散在
 * `NotificationMonitorService`（onDestroy / stopForegroundCompat /
 * refreshForegroundVisibility / startForegroundService /
 * updateForegroundNotification / onTaskRemoved）与 `I18n`（断开文案）——
 * 任何一处被"顺手清理"都会导致通知残留或英文/错误文案回归。
 *
 * 本守卫把关键实现点固化为静态源码断言（**注释已剥离**），
 * 覆盖 base.md v1.59 ⑪ 的状态机：
 *
 * | 场景 | 期望 | 关键实现 |
 * |---|---|---|
 * | 开始监听 | 显示（内容随状态） | applyMonitoringState → startForegroundService |
 * | 停止监听 | 立即消失 | stopForegroundCompat（REMOVE + cancel 双保险） |
 * | 进程终止 | 不得残留 | onDestroy 显式 stopForegroundCompat + cancel |
 * | 自启动保活（划任务被杀） | 保持/1s 内恢复且内容一致 | onTaskRemoved 重启排程 + stopWithTask=false |
 * | 权限缺失（使用权✗/通知权限✗） | 显示暂停文案 / 直接隐藏 | refreshForegroundVisibility + areNotificationsEnabled 守卫 |
 */
class ForegroundNotificationContractTest {

    private val serviceSource: String by lazy {
        stripComments(
            File(
                "src/main/kotlin/com/fnthink/notice/NotificationMonitorService.kt",
            ).readText(),
        )
    }

    private val i18nSource: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/I18n.kt").readText(),
        )
    }

    private val manifestSource: String by lazy {
        stripComments(
            File("src/main/AndroidManifest.xml").readText(),
        )
    }

    private val activitySource: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/MainActivity.kt").readText(),
        )
    }

    @Test
    fun `onDestroy 显式清理常驻通知（进程终止不得残留）`() {
        val onDestroyBlock = extractFunction(serviceSource, "override fun onDestroy()")
        assertTrue(
            "onDestroy 缺少 stopForegroundCompat —— 常驻通知可能残留",
            onDestroyBlock.contains("stopForegroundCompat()"),
        )
        assertTrue(
            "onDestroy 缺少 notificationManager.cancel(FOREGROUND_ID) 双保险",
            onDestroyBlock.contains("notificationManager.cancel(FOREGROUND_ID)"),
        )
    }

    @Test
    fun `stopForegroundCompat 含 cancel 双保险（停止监听立即消失）`() {
        val block = extractFunction(serviceSource, "private fun stopForegroundCompat()")
        assertTrue(
            "stopForegroundCompat 应使用 STOP_FOREGROUND_REMOVE（立即移除通知）",
            block.contains("STOP_FOREGROUND_REMOVE"),
        )
        assertTrue(
            "stopForegroundCompat 缺少 notificationManager.cancel(FOREGROUND_ID) 双保险",
            block.contains("notificationManager.cancel(FOREGROUND_ID)"),
        )
    }

    @Test
    fun `refreshForegroundVisibility 统一显隐入口且含通知权限守卫`() {
        val block = extractFunction(serviceSource, "private fun refreshForegroundVisibility()")
        assertTrue(
            "refreshForegroundVisibility 缺少 areNotificationsEnabled 守卫（场景 5b）",
            block.contains("areNotificationsEnabled()"),
        )
        assertTrue(
            "通知权限缺失时应 cancel 常驻通知（直接隐藏）",
            block.contains("notificationManager.cancel(FOREGROUND_ID)"),
        )
        assertTrue(
            "refreshForegroundVisibility 应按 foregroundWanted 决定显隐（监听或收件任一开着）",
            block.contains("foregroundWanted()"),
        )
    }

    @Test
    fun `通知权限缺失时 start 与 update 均有守卫（防残留）`() {
        val startBlock = extractFunction(serviceSource, "private fun startForegroundService()")
        assertTrue(
            "startForegroundService 缺少通知权限守卫（cancel 防残留）",
            startBlock.contains("areNotificationsEnabled()") &&
                startBlock.contains("notificationManager.cancel(FOREGROUND_ID)"),
        )
        val updateBlock = extractFunction(serviceSource, "private fun updateForegroundNotification()")
        assertTrue(
            "updateForegroundNotification 缺少通知权限守卫",
            updateBlock.contains("areNotificationsEnabled()") &&
                updateBlock.contains("notificationManager.cancel(FOREGROUND_ID)"),
        )
    }

    @Test
    fun `停止监听之后 update 不许重新张贴常驻通知`() {
        val block = extractFunction(
            serviceSource,
            "private fun updateForegroundNotification()",
        )
        assertTrue(
            "updateForegroundNotification 缺少 foregroundWanted 守卫 —— 两个功能都关着后，" +
                "在途推送/延时聚合会把「正在监听通知」重新贴回状态栏",
            block.contains("!foregroundWanted()"),
        )
        assertTrue(
            "停着时应走 stopForegroundCompat（撤掉通知），不是 notify",
            block.contains("stopForegroundCompat()"),
        )
    }

    @Test
    fun `前台身份由监听或幻念收件任一开关决定（共用同一条通知）`() {
        val block = extractFunction(serviceSource, "private fun foregroundWanted()")
        assertTrue(
            "foregroundWanted 必须同时读 monitoringEnabled 与幻念收件开关 —— " +
                "只开收件的那台设备也要有前台身份，否则会被 ROM 按 UID 冻结",
            block.contains("monitoringEnabled") &&
                block.contains("fnthinkReceiveEnabled()"),
        )
        val receiveBlock = extractFunction(serviceSource, "private fun fnthinkReceiveEnabled()")
        assertTrue(
            "收件开关必须读 Dart 落盘的那一份（FnthinkPresenceAlarm.receiveEnabled）",
            receiveBlock.contains("FnthinkPresenceAlarm(this).receiveEnabled()"),
        )
        assertTrue(
            "refreshForegroundFromPrefs / ensureForegroundForReceive 是 Dart 开关翻完后的对账入口",
            serviceSource.contains("internal fun refreshForegroundFromPrefs()") &&
                serviceSource.contains("internal fun ensureForegroundForReceive(context: Context)"),
        )
    }

    @Test
    fun `只开幻念收件时通知不给推送按钮、也不贴监听断开警告`() {
        val block = extractFunction(serviceSource, "private fun buildForegroundNotification()")
        assertTrue(
            "监听断开警告必须挂在 monitoringEnabled 下 —— 只开收件时那条警告不成立",
            block.contains("monitoringEnabled && !listenerConnected"),
        )
        assertTrue(
            "只开收件时应使用 serviceFnthinkReceiving 文案",
            block.contains("I18n.serviceFnthinkReceiving()"),
        )
        assertTrue(
            "两个都开时文案应说清两件事都在跑",
            block.contains("serviceListeningWithFnthink") &&
                block.contains("servicePushPausedWithFnthink"),
        )
        assertTrue(
            "推送启停按钮只在监听开着时才给（只开收件时按了不生效）",
            block.contains("if (monitoringEnabled) {"),
        )
    }

    @Test
    fun `常驻通知被用户划掉后由 ensure 环补回（最多 30 秒）`() {
        val block = extractFunction(serviceSource, "private fun startFnthinkServiceEngineLoop()")
        assertTrue(
            "ensure 环缺少补回判断 —— 用户划掉前台通知后不会再回来",
            block.contains("hasForegroundNotification()") &&
                block.contains("startForegroundService()"),
        )
        assertTrue(
            "补回前必须看通知权限（撤了补也不会显示，只是每半分钟白做一次）",
            block.contains("areNotificationsEnabled()"),
        )
        val helper = extractFunction(serviceSource, "private fun hasForegroundNotification()")
        assertTrue(
            "补回判据必须读 activeNotifications（划掉后那条会从列表里消失）",
            helper.contains("activeNotifications") && helper.contains("FOREGROUND_ID"),
        )
    }

    @Test
    fun `收件态的前台通知文案中英齐备`() {
        for (text in listOf("幻念收件运行中", "Fnthink inbox receiving")) {
            assertTrue("I18n 缺少收件态文案：$text", i18nSource.contains(text))
        }
        assertTrue(
            "两种功能并存时的文案应包含收件态（中文）",
            i18nSource.contains("幻念收件运行中 · 当日已推送"),
        )
        assertTrue(
            "两种功能并存时的文案应包含收件态（英文）",
            i18nSource.contains("Fnthink inbox receiving · "),
        )
    }

    @Test
    fun `停止监听时界面侧按同一 id 兜底撤掉残留通知`() {
        val block = extractFunction(
            activitySource,
            "internal fun stopNotificationListener()",
        )
        assertTrue(
            "stopNotificationListener 缺少 notificationManager.cancel(FOREGROUND_ID) 兜底 —— " +
                "服务被 ROM 回收时那枚「正在监听通知」会永远留在状态栏",
            block.contains("cancel(NotificationMonitorService.FOREGROUND_ID)"),
        )
    }

    @Test
    fun `监听断开文案对齐 v1_59 措辞（场景 5a）`() {
        assertTrue(
            "serviceListenerDisconnected 文案应为「未授予通知读取权限，通知监听已暂停」",
            i18nSource.contains("未授予通知读取权限，通知监听已暂停"),
        )
        assertTrue(
            "英文文案应同步（listening paused）",
            i18nSource.contains("listening paused"),
        )
    }

    @Test
    fun `onTaskRemoved 保留保活重启排程（自启动场景 4）`() {
        val block = extractFunction(serviceSource, "override fun onTaskRemoved(")
        assertTrue(
            "onTaskRemoved 不再调自愈链（T185 第三步之后两条入口共用 scheduleSelfRestart）",
            block.contains("scheduleSelfRestart()"),
        )
        // 排程本身收在 helper 里：onTaskRemoved 与 onDestroy 共用同一份，
        // 所以 AlarmManager/PendingIntent 这两样要在 helper 里判，不是从 onTaskRemoved 里删掉。
        val helper = extractFunction(serviceSource, "private fun scheduleSelfRestart(")
        assertTrue(
            "scheduleSelfRestart 缺少重启排程（AlarmManager 1s 拉起，保活恢复链）",
            helper.contains("AlarmManager") && helper.contains("PendingIntent"),
        )
    }

    @Test
    fun `Manifest 声明 stopWithTask=false（划任务不随任务停止，保活基础）`() {
        assertTrue(
            "NotificationMonitorService 应声明 android:stopWithTask=\"false\"",
            manifestSource.contains("android:stopWithTask=\"false\""),
        )
    }

    @Test
    fun `onCreate 无条件进入前台（满足 startForegroundService 的 5 秒约束）`() {
        // 2026-12-12（组 7・7.3 判据①）补：开机广播与自愈排程都用 startForegroundService 拉起服务，
        // 系统要求 5 秒内必须 startForeground —— 而那一刻两个开关可能都是关的。
        // 若这一发被 foregroundWanted() 包住，onCreate 里就不会有 startForeground，
        // 现场表现是开机后 5 秒 ForegroundServiceDidNotStartInTimeException（进程直接崩）。
        val onCreate = extractFunction(serviceSource, "override fun onCreate()")
        val startAt = onCreate.indexOf("startForegroundService()")
        assertTrue("onCreate 里找不到 startForegroundService()", startAt >= 0)
        val bodyStart = onCreate.indexOf('{')
        var depth = 0
        for (i in bodyStart until startAt) {
            when (onCreate[i]) {
                '{' -> depth++
                '}' -> depth--
            }
        }
        assertTrue(
            "startForegroundService() 必须直接写在 onCreate 的函数体里（花括号深度 1），" +
                "不能被任何 if 包住（实测深度 $depth）",
            depth == 1,
        )
        val refreshAt = onCreate.indexOf("refreshForegroundVisibility()")
        assertTrue(
            "必须先进入前台、再对账显隐（对账才可能把它撤掉）",
            refreshAt < 0 || startAt < refreshAt,
        )
    }

    @Test
    fun `前台服务类型：清单声明的必须盖住代码按版本选的那两档`() {
        // 2026-12-12（组 7・7.1 判据④）补：代码按 SDK 在 specialUse（34+）/ dataSync（29+）
        // 两档里选，清单必须同时声明这两档 + 三个权限 + specialUse 的子类型说明；
        // 少任何一样，Android 14+ 会在 startForeground 当场抛（服务起不来）。
        val startBlock = extractFunction(serviceSource, "private fun startForegroundService()")
        for (needle in listOf(
            "ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE",
            "ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC",
            "Build.VERSION_CODES.UPSIDE_DOWN_CAKE",
            "Build.VERSION_CODES.Q",
        )) {
            assertTrue("startForegroundService 缺少 $needle", startBlock.contains(needle))
        }
        assertTrue(
            "清单必须声明 dataSync|specialUse（代码按版本在这两档里选）",
            manifestSource.contains("android:foregroundServiceType=\"dataSync|specialUse\""),
        )
        for (perm in listOf(
            "android.permission.FOREGROUND_SERVICE",
            "android.permission.FOREGROUND_SERVICE_DATA_SYNC",
            "android.permission.FOREGROUND_SERVICE_SPECIAL_USE",
        )) {
            assertTrue("清单缺少权限 $perm", manifestSource.contains(perm))
        }
        assertTrue(
            "specialUse 在 Android 14+ 必须带 PROPERTY_SPECIAL_USE_FGS_SUBTYPE 说明",
            manifestSource.contains("android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"),
        )
    }

    private fun extractFunction(source: String, signature: String): String {
        val start = source.indexOf(signature)
        assertTrue("未找到函数：$signature", start >= 0)
        val bodyStart = source.indexOf('{', start)
        var depth = 0
        var i = bodyStart
        while (i < source.length) {
            when (source[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return source.substring(start, i + 1)
                }
            }
            i++
        }
        return source.substring(start)
    }
}
