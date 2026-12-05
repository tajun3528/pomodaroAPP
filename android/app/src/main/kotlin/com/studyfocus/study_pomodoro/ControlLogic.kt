package com.studyfocus.study_pomodoro

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/** Applies configuration changes and reacts when blocking switches on or off. */
object ControlLogic {
    private val lock = Any()

    /** Saves a changed configuration (from the app or the Turn off button). */
    fun update(ctx: Context, change: (BlockingConfig) -> BlockingConfig) {
        val app = ctx.applicationContext
        val now = System.currentTimeMillis()
        val config = synchronized(lock) {
            BlockingRules.prune(change(ControlStore.config(app)), now).also { ControlStore.saveConfig(app, it) }
        }
        settle(app, config, now)
    }

    /** A focus window started or ended, or the phone rebooted. */
    fun onAlarm(ctx: Context) = update(ctx) { it }

    private fun settle(ctx: Context, config: BlockingConfig, now: Long) {
        val wasActive = ControlStore.lastActive(ctx)
        val isActive = BlockingRules.isActive(config, now)
        if (isActive != wasActive) {
            ControlStore.setActive(ctx, isActive, now)
            if (isActive) StudyNotificationListener.instance?.sweep() else onBlockingEnded(ctx)
        }
        BlockingAlarms.rearm(ctx, config, now)
        NativeNotifications.refreshStudyMode(ctx)
        ControlEvents.emit("status")
    }

    private fun onBlockingEnded(ctx: Context) {
        val held = ControlStore.heldSinceStart(ctx)
        if (held <= 0) return
        if (AppVisibility.foreground) {
            ControlEvents.emit("held_summary", mapOf("count" to held))
        } else {
            NativeNotifications.postSummary(ctx, held, HeldStore.heldSince(ctx, ControlStore.activeSince(ctx)))
        }
    }
}

/** Exact alarms at each focus-window start and end, so blocking switches on
 *  time even when the app is closed. */
object BlockingAlarms {
    const val ACTION_EDGE = "com.studyfocus.study_pomodoro.BLOCKING_EDGE"
    private const val MAX = 16
    private const val REQUEST_BASE = 4100

    fun rearm(ctx: Context, config: BlockingConfig, now: Long) {
        val am = ctx.getSystemService(AlarmManager::class.java) ?: return
        for (i in 0 until MAX) {
            pending(ctx, i, PendingIntent.FLAG_NO_CREATE)?.let {
                am.cancel(it)
                it.cancel()
            }
        }
        val exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
        BlockingRules.upcomingEdges(config, now).take(MAX).forEachIndexed { i, at ->
            val pi = pending(ctx, i, PendingIntent.FLAG_UPDATE_CURRENT) ?: return@forEachIndexed
            // Half a second after the edge, so "now" is clearly on the new side.
            val time = at + 500
            try {
                if (exact) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pi)
                }
            } catch (_: SecurityException) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pi)
            }
        }
    }

    private fun pending(ctx: Context, index: Int, flags: Int): PendingIntent? = PendingIntent.getBroadcast(
        ctx,
        REQUEST_BASE + index,
        Intent(ctx, BlockingAlarmReceiver::class.java).setAction(ACTION_EDGE),
        flags or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** The notifications posted by the native side. */
object NativeNotifications {
    const val ACTION_STUDY_OFF = "com.studyfocus.study_pomodoro.STUDY_MODE_OFF"
    const val EXTRA_ROUTE = "route"
    private const val CHANNEL_STUDY = "study_mode"
    private const val CHANNEL_SUMMARY = "held_summary"
    private const val ID_STUDY = 7001
    private const val ID_SUMMARY = 7002

    private fun manager(ctx: Context): NotificationManager? = ctx.getSystemService(NotificationManager::class.java)

    private fun canPost(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun ensureChannels(nm: NotificationManager) {
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_STUDY, "Study mode", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shows that Study mode is blocking notifications, with a Turn off button."
                setShowBadge(false)
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_SUMMARY, "Held notifications", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Tells you how many notifications were held while you studied."
            },
        )
    }

    /** Shows (or removes) the pinned "Study mode is on" notification. */
    fun refreshStudyMode(ctx: Context) {
        val nm = manager(ctx) ?: return
        val config = ControlStore.config(ctx)
        if (!config.studyMode || !canPost(ctx)) {
            nm.cancel(ID_STUDY)
            return
        }
        ensureChannels(nm)
        val held = ControlStore.heldSinceStart(ctx)
        val apps = config.blockedPackages.size
        val text = when {
            apps == 0 -> "No apps are blocked yet. Tap to choose apps."
            held == 0 -> "Blocking notifications from $apps ${plural(apps, "app")}"
            else -> "$held held · blocking $apps ${plural(apps, "app")}"
        }
        val turnOff = PendingIntent.getBroadcast(
            ctx,
            4001,
            Intent(ctx, BlockingAlarmReceiver::class.java).setAction(ACTION_STUDY_OFF),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = Notification.Builder(ctx, CHANNEL_STUDY)
            .setSmallIcon(R.drawable.ic_stat_timer)
            .setContentTitle("Study mode is on")
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_STATUS)
            .setContentIntent(openApp(ctx, if (apps == 0) "blocked" else "held"))
            .addAction(Notification.Action.Builder(null as Icon?, "Turn off", turnOff).build())
            .build()
        nm.notify(ID_STUDY, notification)
    }

    /** "7 notifications held while you studied", posted when blocking ends. */
    fun postSummary(ctx: Context, count: Int, items: List<HeldItem>) {
        val nm = manager(ctx) ?: return
        if (!canPost(ctx)) return
        ensureChannels(nm)
        val names = items.map { it.appName }.filter { it.isNotBlank() }.distinct()
        val from = when (names.size) {
            0 -> ""
            1 -> "From ${names[0]}. "
            2 -> "From ${names[0]} and ${names[1]}. "
            else -> "From ${names[0]}, ${names[1]} and ${names.size - 2} more. "
        }
        val notification = Notification.Builder(ctx, CHANNEL_SUMMARY)
            .setSmallIcon(R.drawable.ic_stat_timer)
            .setContentTitle("$count ${plural(count, "notification")} held while you studied")
            .setContentText("${from}Tap to see them.")
            .setAutoCancel(true)
            .setContentIntent(openApp(ctx, "held"))
            .build()
        nm.notify(ID_SUMMARY, notification)
    }

    private fun openApp(ctx: Context, route: String): PendingIntent = PendingIntent.getActivity(
        ctx,
        if (route == "held") 4002 else 4003,
        Intent(ctx, MainActivity::class.java)
            .putExtra(EXTRA_ROUTE, route)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun plural(n: Int, word: String) = if (n == 1) word else "${word}s"
}

/** Whether the app's screen is in front (to show a banner instead of a notification). */
object AppVisibility {
    @Volatile
    var foreground = false
}

/** Sends small events to Dart while the app's UI is running. */
object ControlEvents {
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    var sink: EventChannel.EventSink? = null

    fun emit(type: String, extra: Map<String, Any?> = emptyMap()) {
        main.post { runCatching { sink?.success(mapOf("type" to type) + extra) } }
    }
}
