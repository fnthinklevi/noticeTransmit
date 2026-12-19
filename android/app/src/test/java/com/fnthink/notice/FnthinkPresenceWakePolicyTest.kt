package com.fnthink.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** T197 片1：解锁/亮屏/网络补收的纯判据（开关 + 5 秒节流）。 */
class FnthinkPresenceWakePolicyTest {

    @Test
    fun switchOffNeverWakes() {
        assertFalse(
            FnthinkPresenceWakePolicy.shouldWake(
                receiveEnabled = false,
                lastEnqueueAtMs = 0L,
                nowMs = 10_000L,
            ),
        )
    }

    @Test
    fun firstTriggerPasses() {
        assertTrue(
            FnthinkPresenceWakePolicy.shouldWake(
                receiveEnabled = true,
                lastEnqueueAtMs = 0L,
                nowMs = 10_000L,
            ),
        )
    }

    @Test
    fun withinFiveSecondsIsSuppressed() {
        assertFalse(
            FnthinkPresenceWakePolicy.shouldWake(
                receiveEnabled = true,
                lastEnqueueAtMs = 10_000L,
                nowMs = 14_999L,
            ),
        )
    }

    @Test
    fun afterFiveSecondsPasses() {
        assertTrue(
            FnthinkPresenceWakePolicy.shouldWake(
                receiveEnabled = true,
                lastEnqueueAtMs = 10_000L,
                nowMs = 15_000L,
            ),
        )
    }

    @Test
    fun outcomeSeparatesReceiveOffFromThrottledAndEnqueued() {
        assertEquals(
            FnthinkWakeOutcome.RECEIVE_OFF,
            FnthinkPresenceWakePolicy.outcome(
                receiveEnabled = false,
                lastEnqueueAtMs = 0L,
                nowMs = 10_000L,
            ),
        )
        assertEquals(
            FnthinkWakeOutcome.THROTTLED,
            FnthinkPresenceWakePolicy.outcome(
                receiveEnabled = true,
                lastEnqueueAtMs = 10_000L,
                nowMs = 14_999L,
            ),
        )
        assertEquals(
            FnthinkWakeOutcome.ENQUEUED,
            FnthinkPresenceWakePolicy.outcome(
                receiveEnabled = true,
                lastEnqueueAtMs = 10_000L,
                nowMs = 15_000L,
            ),
        )
    }

    @Test
    fun outcomeWireValuesStayStableForDiagSnapshot() {
        assertEquals("enqueued", FnthinkWakeOutcome.ENQUEUED.wire)
        assertEquals("receive_off", FnthinkWakeOutcome.RECEIVE_OFF.wire)
        assertEquals("throttled", FnthinkWakeOutcome.THROTTLED.wire)
        assertEquals("enqueue_failed", FnthinkWakeOutcome.FAILED.wire)
    }
}
