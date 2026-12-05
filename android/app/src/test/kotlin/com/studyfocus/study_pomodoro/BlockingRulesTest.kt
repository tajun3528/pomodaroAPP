package com.studyfocus.study_pomodoro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BlockingRulesTest {
    private val own = "com.studyfocus.study_pomodoro"
    private val chat = PostedInfo("com.chat", clearable = true, ongoing = false, groupSummary = false)
    private val focus = FocusWindow(1_000, 2_000)
    private val config = BlockingConfig(blockedPackages = setOf("com.chat"), focusWindows = listOf(focus))

    @Test
    fun activeOnlyInsideFocusWindow() {
        assertFalse(BlockingRules.isActive(config, 999))
        assertTrue(BlockingRules.isActive(config, 1_000))
        assertTrue(BlockingRules.isActive(config, 1_999))
        assertFalse(BlockingRules.isActive(config, 2_000)) // end is exclusive
    }

    @Test
    fun studyModeIsActiveAnyTime() {
        val study = config.copy(focusWindows = emptyList(), studyMode = true)
        assertTrue(BlockingRules.isActive(study, 0))
        assertTrue(BlockingRules.isActive(study, 50_000))
    }

    @Test
    fun holdsBlockedAppWhileActive() {
        assertEquals(Decision.HOLD, BlockingRules.decide(config, 1_500, own, chat))
    }

    @Test
    fun showsEverythingWhenNotActive() {
        assertEquals(Decision.SHOW, BlockingRules.decide(config, 2_500, own, chat))
    }

    @Test
    fun showsAppsThatAreNotBlocked() {
        val mail = chat.copy(packageName = "com.mail")
        assertEquals(Decision.SHOW, BlockingRules.decide(config, 1_500, own, mail))
    }

    @Test
    fun neverBlocksItsOwnNotifications() {
        val withSelf = config.copy(blockedPackages = setOf(own))
        assertEquals(Decision.SHOW, BlockingRules.decide(withSelf, 1_500, own, chat.copy(packageName = own)))
    }

    @Test
    fun leavesOngoingAndUnclearableNotificationsAlone() {
        assertEquals(Decision.SHOW, BlockingRules.decide(config, 1_500, own, chat.copy(ongoing = true)))
        assertEquals(Decision.SHOW, BlockingRules.decide(config, 1_500, own, chat.copy(clearable = false)))
    }

    @Test
    fun dropsGroupSummariesWithoutHoldingThem() {
        assertEquals(Decision.DROP, BlockingRules.decide(config, 1_500, own, chat.copy(groupSummary = true)))
    }

    @Test
    fun upcomingEdgesAreInTheFutureSortedAndUnique() {
        val windows = config.copy(focusWindows = listOf(FocusWindow(3_000, 4_000), FocusWindow(1_000, 3_000)))
        assertEquals(listOf(3_000L, 4_000L), BlockingRules.upcomingEdges(windows, 1_500))
    }

    @Test
    fun pruneDropsFinishedAndInvalidWindows() {
        val windows = config.copy(
            focusWindows = listOf(FocusWindow(0, 500), FocusWindow(1_000, 2_000), FocusWindow(3_000, 3_000)),
        )
        assertEquals(listOf(FocusWindow(1_000, 2_000)), BlockingRules.prune(windows, 600).focusWindows)
    }
}
