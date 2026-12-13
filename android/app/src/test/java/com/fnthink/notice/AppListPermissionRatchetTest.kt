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
 *  - Xiaomi 2410DPN6CC / HyperOS V816 / Android 17：拒绝后同样**不弹框**，但枚举给的是**半截列表**
 *    （217 → 206 条，系统只在 logcat 留一行 `MIUILOG- Permission Denied getInstalledApplications`）；
 *    改回「允许」后下一次刷新立刻回到 217 条。半截列表让 Dart 侧 `newApps.isEmpty` 判据失效、
 *    页面不进引导态 —— 这是已知限制（无法从条数反推"被拒绝还是卸载"），不是"该记住拒绝"的理由：
 *    记住只会把"少几个应用"冻进缓存，用户后来给的权限永远不生效。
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
