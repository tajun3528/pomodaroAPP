package com.studyfocus.study_pomodoro

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/** Saved blocking settings and counters. */
object ControlStore {
    private const val PREFS = "notification_control"
    private const val KEY_BLOCKED = "blocked"
    private const val KEY_WINDOWS = "windows"
    private const val KEY_STUDY_MODE = "studyMode"
    private const val KEY_LAST_ACTIVE = "lastActive"
    private const val KEY_ACTIVE_SINCE = "activeSince"
    private const val KEY_HELD_SINCE_START = "heldSinceStart"
    private const val KEY_BLOCKED_COUNTS = "blockedCounts"
    private const val KEEP_COUNT_DAYS = 90L

    private fun prefs(ctx: Context): SharedPreferences =
        ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Synchronized
    fun config(ctx: Context): BlockingConfig {
        val p = prefs(ctx)
        val windows = mutableListOf<FocusWindow>()
        runCatching {
            val arr = JSONArray(p.getString(KEY_WINDOWS, "[]"))
            for (i in 0 until arr.length()) {
                val w = arr.getJSONArray(i)
                windows += FocusWindow(w.getLong(0), w.getLong(1))
            }
        }
        return BlockingConfig(
            blockedPackages = p.getStringSet(KEY_BLOCKED, null)?.toSet() ?: emptySet(),
            focusWindows = windows,
            studyMode = p.getBoolean(KEY_STUDY_MODE, false),
        )
    }

    @Synchronized
    fun saveConfig(ctx: Context, config: BlockingConfig) {
        val arr = JSONArray()
        config.focusWindows.forEach { arr.put(JSONArray().put(it.start).put(it.end)) }
        prefs(ctx).edit()
            .putStringSet(KEY_BLOCKED, HashSet(config.blockedPackages))
            .putString(KEY_WINDOWS, arr.toString())
            .putBoolean(KEY_STUDY_MODE, config.studyMode)
            .apply()
    }

    /** Whether blocking was on the last time we checked. */
    fun lastActive(ctx: Context): Boolean = prefs(ctx).getBoolean(KEY_LAST_ACTIVE, false)

    /** Records a switch on/off; switching on starts a new count of held notifications. */
    @Synchronized
    fun setActive(ctx: Context, active: Boolean, now: Long) {
        val edit = prefs(ctx).edit().putBoolean(KEY_LAST_ACTIVE, active)
        if (active) edit.putLong(KEY_ACTIVE_SINCE, now).putInt(KEY_HELD_SINCE_START, 0)
        edit.apply()
    }

    fun activeSince(ctx: Context): Long = prefs(ctx).getLong(KEY_ACTIVE_SINCE, 0L)

    fun heldSinceStart(ctx: Context): Int = prefs(ctx).getInt(KEY_HELD_SINCE_START, 0)

    /** Counts one held notification (per day, for Stats, and for the summary). */
    @Synchronized
    fun recordHeld(ctx: Context) {
        val p = prefs(ctx)
        val counts = readCounts(p)
        val today = LocalDate.now().toString()
        counts.put(today, counts.optInt(today, 0) + 1)
        val oldest = LocalDate.now().minusDays(KEEP_COUNT_DAYS).toString()
        counts.keys().asSequence().filter { it < oldest }.toList().forEach { counts.remove(it) }
        p.edit()
            .putString(KEY_BLOCKED_COUNTS, counts.toString())
            .putInt(KEY_HELD_SINCE_START, p.getInt(KEY_HELD_SINCE_START, 0) + 1)
            .apply()
    }

    /** "2026-12-01" -> number of notifications blocked that day. */
    @Synchronized
    fun blockedCounts(ctx: Context): Map<String, Int> {
        val counts = readCounts(prefs(ctx))
        return counts.keys().asSequence().associateWith { counts.optInt(it, 0) }
    }

    private fun readCounts(p: SharedPreferences): JSONObject =
        runCatching { JSONObject(p.getString(KEY_BLOCKED_COUNTS, "{}") ?: "{}") }.getOrDefault(JSONObject())
}
