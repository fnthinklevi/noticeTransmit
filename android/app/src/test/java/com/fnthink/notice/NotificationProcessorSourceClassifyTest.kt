package com.fnthink.notice

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * P2-4 的装配面：`NotificationProcessor` 不许再自己判短信/电话包名，
 * 且短信链路内容不足时必须能回落（返回 false），不能静默吞掉。
 *
 * 为什么是源码守卫：`StatusBarNotification` / `Telephony` / `TelecomManager` 都是
 * Android 框架类，JVM 单测拿不到实例。判据表本身由 [NotificationSourceClassifierTest] 真跑。
 */
class NotificationProcessorSourceClassifyTest {
    private val source = stripComments(
        File("src/main/kotlin/com/fnthink/notice/NotificationProcessor.kt").readText(),
    )

    @Test
    fun `短信电话判定只走唯一分类器`() {
        assertTrue(source.contains("NotificationSourceClassifier.classify("))
        assertFalse("旧的 isSmsPackage 又回来了", source.contains("private fun isSmsPackage("))
        assertFalse("旧的 isCallPackage 又回来了", source.contains("private fun isCallPackage("))
        val helper = source.substring(
            source.indexOf("fun isCallOrSmsNotification("),
            source.indexOf("private fun isMaskedContent("),
        )
        assertTrue(
            "亮屏豁免判据必须复用唯一分类器（只放行 SMS / CALL，不看包名猜）",
            helper.contains("NotificationSourceClassifier.classify(") &&
                helper.contains("NotificationSourceClassifier.Kind.OTHER"),
        )
        // 只看**路由那一段**：`detectNotificationType` 里的 contains("sms") 只给历史行
        // 打类型标签、不决定去向，不属这条判据。
        val routing = source.substring(
            source.indexOf("if (packageName == context.packageName)"),
            source.indexOf("val isOngoing"),
        )
        assertFalse("路由段又按包名 contains 判短信", routing.contains("contains(\"sms\")"))
        assertFalse("路由段又按包名 contains 判短信", routing.contains("contains(\".mms\")"))
        assertFalse("路由段又按包名 contains 判电话", routing.contains("contains(\"dialer\")"))
        assertFalse("路由段又按包名 contains 判电话", routing.contains("contains(\"incallui\")"))
    }

    @Test
    fun `常驻与低重要性静默渠道通知按内容指纹去重，内容变化仍放行`() {
        // 小米蓝牙耳机卡片不带任何常驻 flag，仅靠渠道 MIN 命中；旧判据只看
        // FLAG_ONGOING_EVENT 会每几十秒转发一次相同卡片。
        assertTrue(
            "常驻判定必须走 DedupGate.isPersistentFlags",
            source.contains("DedupGate.isPersistentFlags(notification.flags)"),
        )
        assertTrue(
            "低重要性静默通知必须叠加进常驻判定",
            source.contains("isQuietChannel(sbn)"),
        )
        assertTrue(
            "监听服务必须从 RankingMap 读有效重要度（不能误用同签名双参 getNotificationChannel）",
            source.contains("rankingMap.getRanking(sbn.key, ranking)") &&
                source.contains("ranking.importance"),
        )
        assertFalse(
            "跨包 getNotificationChannel(packageName, channelId) 实际是 conversationId 重载，恒 null",
            source.contains("getNotificationChannel(packageName"),
        )
        assertTrue(
            "静默范围应为 IMPORTANCE_MIN..IMPORTANCE_LOW",
            source.contains("NotificationManager.IMPORTANCE_MIN..NotificationManager.IMPORTANCE_LOW"),
        )
        val emptyAt = source.indexOf("dedupGate.isEmptyContent(title, content)")
        val fpAt = source.indexOf("val fingerprint = dedupGate.buildFingerprint(title, content, subText)")
        val skipAt = source.indexOf("if (isOngoing && dedupGate.isUnchanged(dedupKey, fingerprint))")
        val skipReturn = source.indexOf("return null", skipAt)
        val writeAt = source.indexOf("dedupGate.markNotified(dedupKey, fingerprint)")
        assertTrue("内容指纹必须在空正文判定之后构造", fpAt > emptyAt && emptyAt >= 0)
        assertTrue("同 key 同内容必须判为重复并拦截", skipAt > fpAt && skipReturn > skipAt)
        assertTrue("写入指纹必须在判重之后", writeAt > skipReturn)
    }

    @Test
    fun `默认短信应用与默认拨号器都读了系统答案`() {
        assertTrue(source.contains("Telephony.Sms.getDefaultSmsPackage(context)"))
        assertTrue(source.contains("TelecomManager"))
        assertTrue(source.contains("defaultDialerPackage"))
    }

    @Test
    fun `短信链路内容不足会回落到普通路径`() {
        assertTrue(
            "dispatchSmsFromNotification 必须回 Boolean（true=已交给短信链路）",
            source.contains(
                "private fun dispatchSmsFromNotification(sbn: StatusBarNotification): Boolean",
            ),
        )
        assertTrue("没有 return true 的成功分支", source.contains("return true"))
        assertTrue("内容不足时没有 return false", source.contains("if (sender.isEmpty() || body.isEmpty()) return false"))
        assertTrue(
            "回落没有留日志",
            source.contains("SMS content insufficient; falling back to normal notification path"),
        )
        // 分类结果 SMS 时必须判返回值，不能像旧版那样调完就 return null。
        val block = source.substring(
            source.indexOf("NotificationSourceClassifier.Kind.SMS ->"),
            source.indexOf("NotificationSourceClassifier.Kind.OTHER ->"),
        )
        assertTrue("短信分支没有按返回值决定是否回落", block.contains("if (dispatchSmsFromNotification(sbn)) return null"))
    }

    @Test
    fun `短信分组汇总通知直接跳过且不回落普通路径`() {
        val block = source.substring(
            source.indexOf("NotificationSourceClassifier.Kind.SMS ->"),
            source.indexOf("NotificationSourceClassifier.Kind.OTHER ->"),
        )
        val dispatchAt = block.indexOf("if (dispatchSmsFromNotification(sbn)) return null")
        val summaryAt = block.indexOf("if (NotificationSourceClassifier.isGroupSummary(notification.flags))")
        assertTrue("短信分支没有识别 FLAG_GROUP_SUMMARY 汇总通知", summaryAt >= 0)
        assertTrue("dispatch 调用点不见了", dispatchAt > summaryAt)
        val guardBody = block.substring(summaryAt, dispatchAt)
        assertTrue("汇总通知必须直接 return null，不能落普通通知路径", guardBody.contains("return null"))
        assertTrue("跳过汇总通知没留日志", guardBody.contains("Skip SMS group summary"))
        // 非汇总短信内容不足仍须保留 P2-4 回落（见上一条用例）。
        assertTrue(
            "内容不足回落守卫丢了",
            source.contains("if (sender.isEmpty() || body.isEmpty()) return false"),
        )
    }

    @Test
    fun `电话分支在电话链拿不到号码时回落`() {
        // 与短信那条回落同形：Android 9 起读号码要 READ_CALL_LOG + READ_PHONE_STATE 两枚，
        // 缺一枚时来电链一条都不推，这里再无条件 return null 就等于来电彻底不留痕。
        assertTrue(
            "电话分支必须判 phoneChainCanDeliverNumber，不能无条件 return null",
            source.contains("if (phoneChainCanDeliverNumber()) return null"),
        )
        assertTrue(
            "回落没有留日志",
            source.contains("Call chain cannot deliver number"),
        )
        assertTrue(
            "判据必须只有 CallSmsForwardingGate 一位作者",
            source.contains("CallSmsForwardingGate.phoneChainCanDeliverNumber("),
        )
    }
}
