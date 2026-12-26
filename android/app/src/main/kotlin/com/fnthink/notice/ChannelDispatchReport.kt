package com.fnthink.notice

import com.fnthink.notice.WebhookResponseParser.DeliveryStatus
import com.fnthink.notice.WebhookResponseParser.ParseResult

/**
 * 单个实际选中通道（按配置粒度）的送达结果。
 *
 * [wireType] 必须与 [DeliveryNotifier] 回传的线值同源：webhook 用枚举名
 * （`FEISHU`）、自建应用用 `cfg.type`（`feishu_app`）、邮件 `EMAIL`、幻念 `fnthink`。
 * Dart 侧按 [channelDeliveryKey] 归一成 `chan:<slug>`，一条记录里每个类型只有一格。
 */
internal data class ChannelDeliveryOutcome(
    val wireType: String,
    val result: ParseResult,
    val channelUrl: String = "",
    /** v32：通道行 id；同类型多条配置时，失败摘要按它归属到真正失败的那一条。 */
    val channelId: String = "",
)

/**
 * 一次扇出里**所有实际选中发送族**的真实结果，以及本轮未参与路由的通道类型。
 *
 * [worst] 为 null 表示本轮一个实际目标都没有（例如全部通道都是未选中的备用）。
 * 这时绝不能凭空构造 `err.noWebhook` 之类的失败：没有 targets 不是任何一族失败。
 */
internal data class ChannelDispatchReport(
    val outcomes: List<ChannelDeliveryOutcome>,
    val unrouted: List<UnroutedDeliveryChannel>,
) {
    /** 本轮实际发出且有回执的最差结果；无目标时为 null（不是失败）。 */
    val worst: ParseResult?
        get() = outcomes.maxByOrNull { deliverySeverity(it.result.status) }?.result

    /**
     * 同一线值类型可能配置了多条（如两个飞书 webhook），Dart 侧共用 `chan:feishu` 一格。
     * 逐格回写前按类型归并、仍取最差优先：任一配置失败该格就不能显示成功/已合并推送。
     */
    fun outcomesByWireType(): List<ChannelDeliveryOutcome> {
        val grouped = LinkedHashMap<String, ChannelDeliveryOutcome>()
        for (outcome in outcomes) {
            val key = outcome.wireType.lowercase()
            val prev = grouped[key]
            if (prev == null ||
                deliverySeverity(outcome.result.status) > deliverySeverity(prev.result.status)
            ) {
                grouped[key] = outcome
            }
        }
        return grouped.values.toList()
    }
}

/**
 * 聚合轮次的结果汇总器：等待 [expectedWireTypes] 里所有实际选中目标各自回执一次，
 * 全部到齐后只回调一次完整报告。
 *
 * - 目标键唯一（`webhook:<id>` / `app:<id>` / `email:<id>` / `fnthink-hook:<id>` /
 *   `fnthink-devices`），重复回调不会提前完成；未知键忽略。
 * - 没有任何实际目标时不等待、不伪造失败，直接回调空 outcomes + unrouted。
 */
internal class ChannelDispatchCollector(
    private val expectedWireTypes: Map<String, String>,
    private val unrouted: List<UnroutedDeliveryChannel>,
    private val onComplete: (ChannelDispatchReport) -> Unit,
) {
    private val lock = Any()
    private val seen = LinkedHashSet<String>()
    private val outcomes = ArrayList<ChannelDeliveryOutcome>(expectedWireTypes.size)
    private var completed = false

    init {
        if (expectedWireTypes.isEmpty()) {
            completed = true
            onComplete(ChannelDispatchReport(emptyList(), unrouted))
        }
    }

    fun record(
        key: String,
        result: ParseResult,
        channelUrl: String = "",
        channelId: String = "",
    ) {
        val report = synchronized(lock) {
            if (completed || key !in expectedWireTypes) return@synchronized null
            if (!seen.add(key)) return@synchronized null
            val wireType = expectedWireTypes.getValue(key)
            val resolvedChannelId = channelId.ifEmpty {
                when {
                    key.startsWith("webhook:") -> key.removePrefix("webhook:")
                    key.startsWith("app:") -> key.removePrefix("app:")
                    key.startsWith("email:") -> key.removePrefix("email:")
                    key.startsWith("fnthink-hook:") -> key.removePrefix("fnthink-hook:")
                    else -> ""
                }
            }
            outcomes.add(ChannelDeliveryOutcome(wireType, result, channelUrl, resolvedChannelId))
            if (seen.size >= expectedWireTypes.size) {
                completed = true
                ChannelDispatchReport(outcomes.toList(), unrouted)
            } else {
                null
            }
        }
        if (report != null) onComplete(report)
    }

    /** 某族派发前就抛异常时的兜底：把该族尚未回执的目标全部记为同一失败，避免聚合永不收尾。 */
    fun failMissing(
        keys: Collection<String>,
        result: ParseResult,
    ) {
        for (key in keys) record(key, result)
    }
}

/**
 * 推送暂停时的聚合报告：暂停分支不参与主备路由，四族按**全部启用配置**各回一条
 * `PAUSED`；聚合成员也必须逐通道类型落终态，否则它们会一直停在「发送中」。
 * 同类型多条配置在 [ChannelDispatchReport.outcomesByWireType] 里合并成一格。
 */
internal fun pausedAggregateReport(
    webhookTypes: List<String>,
    appTypes: List<String>,
    hasEmail: Boolean,
    hasFnthink: Boolean,
): ChannelDispatchReport {
    val paused = ParseResult(DeliveryStatus.PAUSED, 0, "Push paused (skipped)", false)
    val outcomes = ArrayList<ChannelDeliveryOutcome>()
    webhookTypes.forEach { outcomes.add(ChannelDeliveryOutcome(it, paused)) }
    appTypes.forEach { outcomes.add(ChannelDeliveryOutcome(it, paused)) }
    if (hasEmail) outcomes.add(ChannelDeliveryOutcome("EMAIL", paused))
    if (hasFnthink) outcomes.add(ChannelDeliveryOutcome("fnthink", paused))
    return ChannelDispatchReport(outcomes, emptyList())
}

/** 结果严重度（与 WebhookSender.severity / MergeDeliveryResultTest 镜像一致）：数值越大越严重。 */
internal fun deliverySeverity(status: DeliveryStatus): Int = when (status) {
    DeliveryStatus.SUCCESS -> 0
    DeliveryStatus.QUEUED -> 1
    DeliveryStatus.PAUSED -> 2
    DeliveryStatus.BIZ_FAIL -> 3
    DeliveryStatus.HTTP_FAIL -> 4
    DeliveryStatus.RATE_LIMITED -> 5
    DeliveryStatus.NETWORK_FAIL -> 6
}
