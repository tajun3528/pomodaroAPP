package com.studyfocus.study_pomodoro

import android.app.Notification
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.concurrent.ConcurrentHashMap

/**
 * Sees every notification posted on the phone (once the user grants
 * "Notification access") and holds the ones from blocked apps while blocking
 * is on. Android keeps this service running, so blocking works even when the
 * app's screen is closed.
 */
class StudyNotificationListener : NotificationListenerService() {
    companion object {
        @Volatile
        var instance: StudyNotificationListener? = null
            private set
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        // After a restart or update the listener usually connects well before
        // Android delivers BOOT_COMPLETED: bring alarms, the Study mode
        // notification and the on/off state up to date right away.
        ControlLogic.onAlarm(this)
        if (BlockingRules.isActive(ControlStore.config(this), System.currentTimeMillis())) sweep()
        ControlEvents.emit("status")
        ControlEvents.emit("active")
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
        ControlEvents.emit("status")
        super.onListenerDisconnected()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        process(sbn)
        // In Doze, Android lets an app fire only one exact alarm every few
        // minutes, so our own focus-end alarm can push the blocking-end alarm
        // back. That alarm's notification (and any other) arrives on time,
        // though: use it to notice that blocking switched on or off.
        val config = ControlStore.config(this)
        if (BlockingRules.isActive(config, System.currentTimeMillis()) != ControlStore.lastActive(this)) {
            ControlLogic.onAlarm(this)
        }
        ControlEvents.emit("active")
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        ControlEvents.emit("active")
    }

    /** Holds [sbn] if blocking applies to it. */
    fun process(sbn: StatusBarNotification) {
        val n = sbn.notification ?: return
        val info = PostedInfo(
            packageName = sbn.packageName,
            clearable = sbn.isClearable,
            ongoing = sbn.isOngoing,
            groupSummary = (n.flags and Notification.FLAG_GROUP_SUMMARY) != 0,
        )
        when (BlockingRules.decide(ControlStore.config(this), System.currentTimeMillis(), packageName, info)) {
            Decision.SHOW -> Unit
            Decision.DROP -> runCatching { cancelNotification(sbn.key) }
            Decision.HOLD -> {
                runCatching { cancelNotification(sbn.key) }
                HeldStore.add(
                    ctx = this,
                    key = sbn.key,
                    packageName = sbn.packageName,
                    appName = NotificationText.appName(this, sbn),
                    title = NotificationText.title(n),
                    text = NotificationText.text(n),
                    postedAt = sbn.postTime,
                    contentIntent = n.contentIntent,
                )
                ControlStore.recordHeld(this)
                NativeNotifications.refreshStudyMode(this)
                ControlEvents.emit("held")
            }
        }
    }

    /** Holds blocked notifications that are already in the shade. */
    fun sweep() {
        current().forEach { process(it) }
    }

    /** Other apps' notifications on the phone now, newest first. */
    fun visible(): List<StatusBarNotification> = current()
        .filter { it.packageName != packageName && (it.notification.flags and Notification.FLAG_GROUP_SUMMARY) == 0 }
        .sortedByDescending { it.postTime }

    fun find(key: String): StatusBarNotification? = current().firstOrNull { it.key == key }

    fun dismiss(key: String) {
        runCatching { cancelNotification(key) }
    }

    fun dismissAll() {
        runCatching { cancelAllNotifications() }
    }

    private fun current(): List<StatusBarNotification> =
        runCatching { activeNotifications?.toList() }.getOrNull() ?: emptyList()
}

/** Reads the human-readable parts of a notification. */
object NotificationText {
    private val appNames = ConcurrentHashMap<String, String>()

    fun title(n: Notification): String {
        val e = n.extras ?: return ""
        return (e.getCharSequence(Notification.EXTRA_TITLE) ?: e.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE))
            ?.toString()?.trim() ?: ""
    }

    fun text(n: Notification): String {
        val e = n.extras ?: return ""
        listOf(Notification.EXTRA_BIG_TEXT, Notification.EXTRA_TEXT).forEach { key ->
            e.getCharSequence(key)?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        }
        e.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.lastOrNull()?.toString()?.trim()
            ?.takeIf { it.isNotEmpty() }?.let { return it }
        return e.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim() ?: ""
    }

    fun appName(ctx: Context, sbn: StatusBarNotification): String = appNames.getOrPut(sbn.packageName) {
        val pm = ctx.packageManager
        val installed = runCatching {
            val info = if (Build.VERSION.SDK_INT >= 33) {
                pm.getApplicationInfo(sbn.packageName, PackageManager.ApplicationInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getApplicationInfo(sbn.packageName, 0)
            }
            pm.getApplicationLabel(info).toString()
        }.getOrNull()
        // Apps hidden by package-visibility rules still carry their app info
        // inside the notification ("android.appInfo").
        installed ?: runCatching {
            val extras = sbn.notification.extras
            val info = if (Build.VERSION.SDK_INT >= 33) {
                extras.getParcelable(EXTRA_APP_INFO, ApplicationInfo::class.java)
            } else {
                @Suppress("DEPRECATION")
                extras.getParcelable(EXTRA_APP_INFO) as? ApplicationInfo
            }
            info?.let { pm.getApplicationLabel(it).toString() }
        }.getOrNull() ?: sbn.packageName
    }

    private const val EXTRA_APP_INFO = "android.appInfo"
}
