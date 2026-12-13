package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 魅族自启动引导的**落点**守卫（7.6）。
 *
 * 这一族的失败形态是"跳得出去、但那一页没有承诺的开关"：应用内那句引导写的是
 * 「请将本应用设为「允许自启动」」，而原来跳过去的 Flyme「权限管理」页（`SHOW_APPSEC`）
 * 连同它的「应用所有权限」子页**整页滚到底都没有这一格**。用户被送进一个没有那个开关的
 * 页面，只会以为自己已经设过了 —— 而通知监听恰恰因此再也起不来。
 *
 * 真机读数（2026-12-13，MEIZU 21 / Flyme 12.7.0.0A / Android 16）：
 *
 * | action | 落点 | 有没有「允许自启动」 |
 * | --- | --- | --- |
 * | `com.meizu.safe.security.autostart_manager_settings` | `com.meizu.safe/.permission.AutoStartActivity`（「自启动管理」） | ✅ 右上角「全部智能启动 / 全部允许自启动 / 全部禁止自启动」，每个应用一档 |
 * | `com.meizu.safe.security.SHOW_APPSEC`（原第一发） | `com.meizu.safe/.newpermission.ui.AdaptLegacyActivity`（「权限管理」） | ❌ 整页滚到底都没有 |
 * | `com.meizu.safe/com.meizu.safe.permission.SmartBGControlActivity`（原第二兜底） | —— | ❌ **这个 Activity 在这一版 ROM 上根本不存在**，那条兜底从来没生效过 |
 *
 * 另外两条同机读数：
 *  - 本应用（通知推送助手）**在**自启动管理页的列表里，当时档位「智能启动（推荐）」；
 *  - 传 `packageName` extra 不会落到本应用那一格（仍从列表顶部起）⇒ 代码里不传。
 *
 * 全部是**剥注释后的源码断言**：这一族只能在真机上量，而量一次要翻三页；守卫把它钉在
 * 仓库里，谁再把 action 改回 `SHOW_APPSEC` 就会在这里红。
 */
class MeizuAutostartJumpGuardTest {

    private val ops: String by lazy {
        stripComments(
            File("src/main/kotlin/com/fnthink/notice/PermissionOps.kt").readText(),
        )
    }

    @Test
    fun `必须跳自启动管理页（那一页才有「允许自启动」）`() {
        val body = fn(ops, "fun requestMeizuBackground()")
        assertTrue(
            "必须发 com.meizu.safe.security.autostart_manager_settings —— 它解析到" +
                "「自启动管理」页，那一页才真的有「智能启动 / 允许自启动 / 禁止自启动」三档",
            body.contains("com.meizu.safe.security.autostart_manager_settings"),
        )
        assertTrue(
            "这一发要带 CATEGORY_DEFAULT —— 目标 Activity 是按 action + DEFAULT 类别注册的，" +
                "少一个类别在部分 ROM 上会解析不到",
            body.contains("Intent.CATEGORY_DEFAULT"),
        )
        assertTrue(
            "从 Service / 弹窗那一路发出去必须带 FLAG_ACTIVITY_NEW_TASK",
            body.contains("Intent.FLAG_ACTIVITY_NEW_TASK"),
        )
    }

    @Test
    fun `不许再退回「权限管理」页（那一页没有引导文案承诺的那一格）`() {
        val body = fn(ops, "fun requestMeizuBackground()")
        assertFalse(
            "SHOW_APPSEC 那一页整页滚到底都没有「允许自启动」—— 引导文案却让用户去设它。" +
                "把用户送过去等于让他以为自己已经设过了（7.6 的 C 档缺口）",
            body.contains("SHOW_APPSEC"),
        )
    }

    @Test
    fun `不许再退回一个不存在的 Activity`() {
        val body = fn(ops, "fun requestMeizuBackground()")
        assertFalse(
            "SmartBGControlActivity 在 Flyme 12.7 上根本不存在（dumpsys 零命中）——" +
                "留着它只是让这条链看起来有两级兜底，实际第二级永远是死代码",
            body.contains("SmartBGControlActivity"),
        )
    }

    @Test
    fun `跳不到时退应用详情页，且只有一级 catch`() {
        val body = fn(ops, "fun requestMeizuBackground()")
        assertTrue(
            "跳不到时必须退到 openAppDetailsSettings() —— 那是唯一不含「承诺了却没有」" +
                "这种谎话的落点",
            body.contains("openAppDetailsSettings()"),
        )
        assertFalse(
            "这条链只该有一级 try/catch：两级 try 会让第二级那条死兜底看起来还在",
            body.contains("catch (e2: Exception)"),
        )
    }

    private fun fn(source: String, signature: String): String {
        val start = source.indexOf(signature)
        assertTrue("未找到：$signature", start >= 0)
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
