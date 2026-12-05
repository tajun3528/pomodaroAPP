package com.studyfocus.study_pomodoro

/** A period when a focus session runs, in epoch milliseconds (end exclusive). */
data class FocusWindow(val start: Long, val end: Long)

/** Everything that decides whether a notification is held. */
data class BlockingConfig(
    val blockedPackages: Set<String> = emptySet(),
    val focusWindows: List<FocusWindow> = emptyList(),
    val studyMode: Boolean = false,
)

/** The facts about a posted notification that matter for blocking. */
data class PostedInfo(
    val packageName: String,
    val clearable: Boolean,
    val ongoing: Boolean,
    val groupSummary: Boolean,
)

enum class Decision {
    /** Leave it alone. */
    SHOW,

    /** Remove it from the shade and keep a copy in the Held list. */
    HOLD,

    /** Remove it without a copy (the group summary of held notifications). */
    DROP,
}

/** Pure blocking rules: no Android types, so they run in JVM unit tests. */
object BlockingRules {
    fun isActive(config: BlockingConfig, now: Long): Boolean =
        config.studyMode || config.focusWindows.any { now >= it.start && now < it.end }

    fun decide(config: BlockingConfig, now: Long, ownPackage: String, info: PostedInfo): Decision =
        when {
            !isActive(config, now) -> Decision.SHOW
            info.packageName == ownPackage -> Decision.SHOW
            info.packageName !in config.blockedPackages -> Decision.SHOW
            // Music players, navigation, calls in progress… can't be swiped away.
            info.ongoing || !info.clearable -> Decision.SHOW
            info.groupSummary -> Decision.DROP
            else -> Decision.HOLD
        }

    /** Future moments when blocking may switch on or off, soonest first. */
    fun upcomingEdges(config: BlockingConfig, now: Long): List<Long> =
        config.focusWindows
            .flatMap { listOf(it.start, it.end) }
            .filter { it > now }
            .distinct()
            .sorted()

    /** Drops windows that are over (or invalid). */
    fun prune(config: BlockingConfig, now: Long): BlockingConfig =
        config.copy(focusWindows = config.focusWindows.filter { it.end > now && it.end > it.start })
}
