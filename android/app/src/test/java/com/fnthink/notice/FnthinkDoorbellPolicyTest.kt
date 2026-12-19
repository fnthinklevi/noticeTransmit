package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 幻念旁路唤醒：门铃纯判据（开关 + 包名 + 可选关键词）的 JVM 单测。 */
class FnthinkDoorbellPolicyTest {

    @Test
    fun switchOffNeverMatches() {
        assertFalse(
            FnthinkDoorbellPolicy.matches(
                enabled = false,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "ping",
                title = "ping",
                content = "ping",
            ),
        )
    }

    @Test
    fun blankConfiguredPackageNeverMatches() {
        assertFalse(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "   ",
                postedPackage = "com.example.doorbell",
                keyword = "",
                title = "",
                content = "",
            ),
        )
    }

    @Test
    fun differentPackageNeverMatches() {
        assertFalse(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.other.app",
                keyword = "",
                title = "",
                content = "",
            ),
        )
    }

    @Test
    fun samePackageWithBlankKeywordMatchesAnyNotification() {
        assertTrue(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "",
                title = "任意标题",
                content = "任意正文",
            ),
        )
    }

    @Test
    fun keywordMatchesTitleOrContent() {
        assertTrue(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "PING",
                title = "pong",
                content = "这是 ping 消息",
            ),
        )
        assertTrue(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "PING",
                title = "Ping from bot",
                content = "pong",
            ),
        )
    }

    @Test
    fun keywordAbsentDoesNotMatch() {
        assertFalse(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "ping",
                title = "普通消息",
                content = "没有那个词",
            ),
        )
    }

    @Test
    fun englishKeywordIsCaseInsensitive() {
        assertTrue(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "Ping",
                title = "PING",
                content = "",
            ),
        )
    }

    @Test
    fun blankKeywordDoesNotMatchEmptyTextByAccident() {
        assertTrue(
            FnthinkDoorbellPolicy.matches(
                enabled = true,
                configuredPackage = "com.example.doorbell",
                postedPackage = "com.example.doorbell",
                keyword = "   ",
                title = "",
                content = "",
            ),
        )
    }
}
