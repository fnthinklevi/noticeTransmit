package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B65：`appListPermissionState()` **不许**把「扫描判出来的 DENIED」记进三态里。
 *
 * 两台实测机的静态信号都恒 `UNKNOWN`（`AppOpsManager.permissionToOp(QUERY_ALL_PACKAGES) == null`，
 * 小米上 `appops get … QUERY_ALL_PACKAGES` 直接回 `No operations.`），所以"拒绝"的唯一证据只可能
 * 来自扫描本身（`lastAppListScanDenied`）。一旦把它并进三态，就是**记死**：用户在 ROM 权限页
 * 里把「读取应用列表」改回允许之后，应用没有任何信号能把那个记忆改回来。
 *
 * 为什么"不记"是可接受的 —— 两台真机实测（2026-09-23 魅族 / 2026-12-13 魅族 + 小米）：
 *  - MEIZU 21 / Flyme 12.7 / Android 16：拒绝后再枚举**不再弹系统框**（直接返回 0 条，页面落到
 *    自己的引导态）；把 ROM 里那一项改回「允许」之后**下一次枚举立刻**回到 92 条。
 *  - Xiaomi 2410DPN6CC / HyperOS V816 / Android 17：拒绝后同样**不弹框**，但枚举不返空 —— 现场两次
 *    量到少 11 条（217 → 206），系统只在 logcat 留一行 `MIUILOG- Permission Denied
 *    getInstalledApplications`。**2026-12-13 晚复核把这 11 条差打回去了**：允许/拒绝两态各抓一遍
 *    包名集合，两次都是同样的 209 个包；`com.android.settings` 与桌面应用在拒绝态照常可见；
 *    `dumpsys package` 的 `QUERY_ALL_PACKAGES` install 权限位始终 `granted=true`。⇒ 这条路是
 *    "日志拒绝、数据照给"，应用侧没有可靠信号（B69 已按"不修、留档"收口，别再试哨兵判据）。
 *    改回「允许」后下一次刷新立刻回到 217 条。
 *
 * 所以这条守卫钉的是"决定"，不是"实现细节"：谁要把 `lastAppListScanDenied` 接进
 * [MainActivity.appListPermissionState]，必须先推翻上面这些实测（先给一台"拒绝后既不返回 0 条、
 * 又会重弹系统框"的机器）。
 */
class AppListPermissionRatchetTest {

    private val activitySource: String by lazy {
        stripComments(appFile("src/main/kotlin/com/fnthink/notice/MainActivity.kt").readText())
    }

    @Test
    fun permissionStateMustNotBakeInScanDenial() {
        val body = bodyOf(activitySource, "internal fun appListPermissionState(")
        assertTrue(
            "没取到 appListPermissionState 的正文 ⇒ 这条守卫变瞎（$body）",
            body.contains("AppListVisibility.fromAppOp"),
        )
        assertFalse(
            "三态裁决只能看静态信号（declared + appOpMode）；把 lastAppListScanDenied 并进来 = 记死拒绝，B65",
            body.contains("lastAppListScanDenied"),
        )
    }

    @Test
    fun guardIsSensitiveToTheStickySample() {
        val sticky = """
            internal fun appListPermissionState(): AppListState {
                if (lastAppListScanDenied) return AppListState.DENIED
                return AppListVisibility.fromAppOp(applies, declared, mode)
            }
        """.trimIndent()
        assertFalse(
            "判据对「把扫描结论并进三态」的样本不敏感",
            passesSample(bodyOf(sticky, "internal fun appListPermissionState(")),
        )
    }

    private fun passesSample(body: String): Boolean =
        body.contains("AppListVisibility.fromAppOp") && !body.contains("lastAppListScanDenied")

    /** gradle 跑测试时的 cwd 可能是模块根，也可能是仓库根的上一层：向上找。 */
    private fun appFile(rel: String): File {
        var dir: File? = File("").absoluteFile
        while (dir != null) {
            val candidate = File(dir, rel)
            if (candidate.exists()) return candidate
            dir = dir.parentFile
        }
        throw IllegalStateException("未找到 $rel（cwd=${File("").absolutePath}）")
    }

    /** 取一个函数从签名那一行到与之配对的 `}` 的正文（够钉住调用点，不引解析器）。 */
    private fun bodyOf(source: String, signaturePrefix: String): String {
        val start = source.indexOf(signaturePrefix)
        if (start < 0) return ""
        var depth = 0
        var seenBrace = false
        for (i in start until source.length) {
            when (source[i]) {
                '{' -> {
                    depth++
                    seenBrace = true
                }
                '}' -> {
                    depth--
                    if (seenBrace && depth == 0) return source.substring(start, i + 1)
                }
            }
        }
        return source.substring(start)
    }

    /** 注释里提到 `lastAppListScanDenied` 不算数：先剥掉注释再判。 */
    private fun stripComments(source: String): String {
        val noBlock = Regex("""/\*[\s\S]*?\*/""").replace(source, "")
        return Regex("""//[^\n]*""").replace(noBlock, "")
    }
}
