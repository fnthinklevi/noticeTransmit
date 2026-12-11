package com.fnthink.notice

/**
 * T205：来电与短信两条链共用的放行判据（纯函数，JVM 可测）。
 *
 * 只有一个作者：`allowChain` 决定这两条链在监听关闭时是否还能走；
 * `allowSms` 再把短信自己的子开关/卡槽/验证码并进去。来电链没有这些子开关，
 * 只读 `allowChain`。
 *
 * 三句话：
 *  - 监听开着 ⇒ 与今天完全一样（零行为变化）；
 *  - 监听关掉、独立开关开着 ⇒ 只有电话/短信继续走，通知管道仍被服务那道闸挡住；
 *  - 两个都关 ⇒ 两条链都不发、也不落历史。
 */
object CallSmsForwardingGate {

    /** Android 9（API 28）：CALL_LOG 权限组与「读号码要 READ_CALL_LOG」的起点。 */
    const val ANDROID_9_SDK_INT = 28

    fun allowChain(
        monitoringEnabled: Boolean,
        callSmsForwarding: Boolean,
    ): Boolean = monitoringEnabled || callSmsForwarding

    /**
     * 短信的合成式：`(monitoringEnabled || callSmsForwarding) && smsMonitorEnabled`
     * 再把卡槽与验证码子闸并进来。新开关**不许盖过** `smsMonitorEnabled` ——
     * 「监听关、只转电话」是合法的一格，「监听关、只转短信」也一样。
     */
    fun allowSms(
        monitoringEnabled: Boolean,
        callSmsForwarding: Boolean,
        smsMonitorEnabled: Boolean,
        filterSlot: Int?,
        simSlot: Int?,
        codeMonitorEnabled: Boolean,
        extractedCode: String?,
    ): Boolean =
        allowChain(monitoringEnabled, callSmsForwarding) &&
            SmsMonitorGate.shouldProcessSms(
                smsMonitorEnabled = smsMonitorEnabled,
                filterSlot = filterSlot,
                simSlot = simSlot,
                codeMonitorEnabled = codeMonitorEnabled,
                extractedCode = extractedCode,
            )

    /**
     * 电话链能不能把**号码**带回来（P2-4 给短信做过回落，电话这侧的对称缺口）。
     *
     * Android 9 起，从 `PHONE_STATE` 广播里读号码要 **READ_CALL_LOG + READ_PHONE_STATE 两枚**：
     * 官方行为变更写明「要读 PHONE_STATE intent 里的号码，需要同时拥有这两枚权限」，缺
     * READ_CALL_LOG 时广播里的号码字段为空。
     *
     * 而 [PhoneCallReceiver] 三个状态分支都判 `incomingNumber.isNotEmpty()`，号码为空 ⇒
     * 一条都不推；通知链那头又把 `Kind.CALL` 直接 `return null`（电话链独占），于是来电
     * 既不走电话链也不走通知链，**彻底不留痕**。这个函数是「能不能独占」的唯一判据：
     * 不能独占时通知链必须回落到普通路径，至少留下历史与诊断。
     *
     * @param hasReadPhoneState 是否已授 READ_PHONE_STATE（所有版本都要）
     * @param hasReadCallLog 是否已授 READ_CALL_LOG（API 28 起才要）
     * @param sdkInt 运行版本（`Build.VERSION.SDK_INT`）
     */
    fun phoneChainCanDeliverNumber(
        hasReadPhoneState: Boolean,
        hasReadCallLog: Boolean,
        sdkInt: Int,
    ): Boolean = hasReadPhoneState && (sdkInt < ANDROID_9_SDK_INT || hasReadCallLog)
}
