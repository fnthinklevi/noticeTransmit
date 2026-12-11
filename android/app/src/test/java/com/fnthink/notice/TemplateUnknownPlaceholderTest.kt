package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 名单外占位符的清理口径（2026-12-11 维护者拍板：**清成空串**）。
 *
 * 改之前的既成事实是"原样留着"——用户手打一个界面没列的变量，或某个变量改名后旧模板还在用，
 * 正文里就留下一个字面量，表现是"我明明设置了却没生效"，而且用户分不清是模板写错还是变量不存在。
 *
 * ⚠ 但清理**必须保守**：宁可漏清（维持现状），也不误删用户自己的正文。本类把三条边界钉死：
 * 1. URL 编码片段（`%E4%B8%AD` 里的 `%E4%`）不是变量，不许动；
 * 2. 紧贴数字 / 字母的百分号文案（`50%off%`、`abc%foo%def`）不是变量，不许动；
 * 3. 名单里的变量照常替换，替换后不得残留 `%`。
 */
class TemplateUnknownPlaceholderTest {

    private val vars = TemplateEngine.Vars(
        appName = "应用",
        title = "标题",
        content = "正文",
    )

    @Test
    fun unknownPlaceholderIsCleanedToEmptyString() {
        assertEquals("编号：", TemplateEngine.render("编号：%orderId%", vars))
        // 只删 token 本身，两侧的空格原样留着（不做"顺手 trim"，那会改坏用户的排版）。
        val out = TemplateEngine.render("前 %foo% 后", vars)
        assertFalse("名单外占位符没清掉：$out", out.contains("%foo%"))
        assertEquals("前  后", out)
    }

    @Test
    fun knownPlaceholdersAreStillReplacedAndLeaveNoPercent() {
        val out = TemplateEngine.render("%appName%|%title%|%content%", vars)
        assertEquals("应用|标题|正文", out)
        assertFalse("已替换的模板不该残留百分号：$out", out.contains("%"))
    }

    @Test
    fun urlEncodedSequenceSurvives() {
        // `%E4%` 形态上就是「% + 两位十六进制 + %」，与变量名撞车 ⇒ 必须放行，
        // 否则一个带中文的 URL 会被清成乱码。
        val out = TemplateEngine.render("https://x.com/%E4%B8%AD?a=1", vars)
        assertEquals("https://x.com/%E4%B8%AD?a=1", out)
    }

    @Test
    fun percentTextGluedToDigitsSurvives() {
        // 折扣文案 `50%off%`：前一个字符是数字 ⇒ 不是占位符，一个字都不许动。
        assertEquals("立减 50%off% 结束", TemplateEngine.render("立减 50%off% 结束", vars))
        // 单个百分号（`100% 完成`）本来就不构成 `%xxx%`。
        assertEquals("100% 完成", TemplateEngine.render("100% 完成", vars))
    }

    @Test
    fun placeholderGluedToLettersIsLeftAlone() {
        // 保守口径的代价：紧贴字母的 `%foo%` **漏清**（维持原状），换取不误删用户正文。
        // 谁把这条约束放宽（改成不看出前一个字符），这里会红 —— 请连同误删风险一起重估。
        assertEquals("abc%foo%def", TemplateEngine.render("abc%foo%def", vars))
    }

    @Test
    fun stripResultReportsRemovedTokensDedupedInOrder() {
        val result = TemplateEngine.stripUnknownPlaceholders("%a% %b% %a%")
        assertEquals("  ", result.text)
        assertEquals(listOf("%a%", "%b%"), result.removed)
    }

    @Test
    fun stripResultIsNoopWhenNothingToClean() {
        val result = TemplateEngine.stripUnknownPlaceholders("普通文本，没有占位符")
        assertEquals("普通文本，没有占位符", result.text)
        assertTrue(result.removed.isEmpty())
    }

    @Test
    fun bothRenderExitsClean() {
        // `render` 是 webhook 两条出口（buildGenericBody / buildPlatformPayload）的唯一渲染入口，
        // 这里从出口侧再钉一次，避免有人绕过 render 自己拼模板。
        val generic = TemplateEngine.buildGenericBody("text", "未知 %foo% 尾", vars)
        assertFalse("通用 webhook body 没清理：$generic", generic!!.first.contains("%foo%"))

        val platform = TemplateEngine.buildPlatformPayload(
            WebhookPayloadBuilder.WebhookType.WECHAT_WORK,
            "text",
            "未知 %foo% 尾",
            vars,
        )
        assertFalse("平台 payload 没清理：$platform", platform!!.contains("%foo%"))
    }
}
