package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** T197 片2：锁屏持锁的纯判据（接收开 + 高可靠开关开）。 */
class FnthinkScreenLockPolicyTest {

    @Test
    fun holdsWhenReceiveAndKeepalive() {
        assertTrue(
            FnthinkScreenLockPolicy.shouldHold(
                receiveEnabled = true,
                keepaliveEnabled = true,
                screenOn = false,
            ),
        )
    }

    @Test
    fun holdsEvenWhenScreenOnSoScreenOffBroadcastCannotLoseTheLock() {
        // MEIZU 21 上 ACTION_SCREEN_OFF 的运行时接收器漏过：旧判据会在这里返回
        // false，整段锁屏就没有唤醒锁。屏幕亮着时本来就 CPU 常醒，多持一把
        // PARTIAL_WAKE_LOCK 的额外耗电可忽略，所以判据必须与屏幕状态解耦。
        assertTrue(
            FnthinkScreenLockPolicy.shouldHold(
                receiveEnabled = true,
                keepaliveEnabled = true,
                screenOn = true,
            ),
        )
    }

    @Test
    fun receiveOffNeverHolds() {
        assertFalse(
            FnthinkScreenLockPolicy.shouldHold(
                receiveEnabled = false,
                keepaliveEnabled = true,
                screenOn = false,
            ),
        )
    }

    @Test
    fun keepaliveOffNeverHolds() {
        assertFalse(
            FnthinkScreenLockPolicy.shouldHold(
                receiveEnabled = true,
                keepaliveEnabled = false,
                screenOn = false,
            ),
        )
    }

    @Test
    fun renewWindowIsShorterThanWakeTimeout() {
        assertTrue(
            "续期必须早于过期，否则锁会在两次续期之间掉",
            FnthinkScreenLock.RENEW_MS < FnthinkScreenLock.WAKE_TIMEOUT_MS,
        )
        assertEquals(10 * 60 * 1000L, FnthinkScreenLock.WAKE_TIMEOUT_MS)
        assertEquals(5 * 60 * 1000L, FnthinkScreenLock.RENEW_MS)
    }
}
