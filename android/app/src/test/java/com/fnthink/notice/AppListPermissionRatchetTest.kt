package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * B65：`appListPermissionState()` **不许**把「扫描判出来的 DENIED」记进三态里。
 *
 * 这台机器（MEIZU 21 / Flyme 12.7 / Android 16）的静态信号恒 `UNKNOWN`
 * （`AppOpsManager.permissionToOp(QUERY_ALL_PACKAGES) == null`），所以"拒绝"的唯一证据只可能
 * 来自扫描本身（`lastAppListScanDenied`）。一旦把它并进三态，就是**记死**：用户在 ROM 权限页
 * 里把「读取应用列表」改回允许之后，应用没有任何信号能把那个记忆改回来。
 *
 * 为什么"不记"是可接受的 —— 两次真机实测（2026-09-23 / 2026-12-13）：
 *  - ROM 拒绝后再枚举**不再弹系统框**（`getInstalledApplications` 直接返回 0 条）；
 *  - 把 ROM 里那一项改回「允许」之后**下一次枚举立刻**回到 92 条，不需要重启、不需要清缓存。
 *
 * 所以这条守卫钉的是"决定"，不是"实现细节"：谁要把 `lastAppListScanDenied` 接进
 * [MainActivity.appListPermissionState]，必须先推翻上面两条实测（先给一台"拒绝后会重弹"的机器）。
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
