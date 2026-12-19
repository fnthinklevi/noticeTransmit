package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * R369：主备路由没选中的启用通道必须收到真实终态，否则历史快照里的 `pending`
 * 会永远停在「发送中」。
 *
 * 这里锁的是分类纯函数：同线值类型共用 Dart 侧同一格，只要有一条被选中就不标未参与；
 * 全为 BACKUP 的未选中类型归「备份渠道未启用」，其余归「本轮未发送」。
 */
class UnroutedDeliveryChannelTest {

    @Test
    fun `手推与合成记录路径必须把未路由终态回传给 Dart`() {
        val repoRoot = listOf(File("../.."), File("."), File("..")).firstOrNull {
            File(it, "android/app/src/main/kotlin/com/fnthink/notice").isDirectory
        } ?: error("无法定位仓库根目录")
        val src = File(
            repoRoot,
            "android/app/src/main/kotlin/com/fnthink/notice/ChannelFanout.kt",
        ).readText()
        assertTrue(
            "alsoBroadcastRecord=false 的路径必须调用 notifyUnroutedChannels(info.id, routed.unrouted)",
            src.contains("notifyUnroutedChannels(info.id, routed.unrouted)"),
        )
        assertTrue(
            "notifyUnroutedChannels 必须映射 BACKUP_DISABLED/NOT_ROUTED 两个常量",
            src.contains("DeliveryNotifier.STATUS_BACKUP_DISABLED") &&
                src.contains("DeliveryNotifier.STATUS_NOT_ROUTED"),
        )
    }

    @Test
    fun `只给未被路由选中的线值类型补终态`() {
        val out = classifyUnroutedDeliveryChannels(
            listOf(
                "FEISHU_APP" to ChannelRole.PRIMARY,
                "FEISHU" to ChannelRole.BACKUP,
                "fnthink" to ChannelRole.BACKUP,
            ),
            setOf("FEISHU_APP"),
        )
        assertEquals(
            listOf(
                UnroutedDeliveryChannel("FEISHU", UnroutedChannelKind.BACKUP_DISABLED),
                UnroutedDeliveryChannel("fnthink", UnroutedChannelKind.BACKUP_DISABLED),
            ),
            out,
        )
    }

    @Test
    fun `同类型里只要有一条被路由选中就不判未参与`() {
        val out = classifyUnroutedDeliveryChannels(
            listOf(
                "FEISHU" to ChannelRole.PRIMARY,
                "FEISHU" to ChannelRole.BACKUP,
            ),
            setOf("feishu"),
        )
        assertEquals(emptyList<UnroutedDeliveryChannel>(), out)
    }

    @Test
    fun `非纯备份的未选中类型归本轮未发送`() {
        val out = classifyUnroutedDeliveryChannels(
            listOf(
                "WECHAT_WORK" to ChannelRole.PRIMARY,
                "EMAIL" to ChannelRole.UNSET,
            ),
            setOf("fnthink"),
        )
        assertEquals(
            listOf(
                UnroutedDeliveryChannel("WECHAT_WORK", UnroutedChannelKind.NOT_ROUTED),
                UnroutedDeliveryChannel("EMAIL", UnroutedChannelKind.NOT_ROUTED),
            ),
            out,
        )
    }
}
