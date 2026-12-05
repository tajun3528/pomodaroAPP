package com.studyfocus.study_pomodoro

import android.app.Activity
import android.app.ActivityOptions
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** The bridge used by lib/services/notification_control.dart. */
class ControlChannel(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    companion object {
        private const val METHODS = "study_pomodoro/control"
        private const val EVENTS = "study_pomodoro/control_events"
        private const val ICON_SIZE = 96

        /** A screen a notification asked to open ("held", "blocked"). */
        @Volatile
        var pendingRoute: String? = null

        private val io = Executors.newSingleThreadExecutor()
    }

    private val ctx: Context = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, METHODS).setMethodCallHandler(this)
        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                ControlEvents.sink = events
            }

            override fun onCancel(arguments: Any?) {
                ControlEvents.sink = null
            }
        })
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "openAccessSettings" -> {
                openAccessSettings()
                result.success(null)
            }
            "openAppInfo" -> {
                runCatching {
                    activity.startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null)),
                    )
                }
                result.success(null)
            }
            "setStudyMode" -> {
                val on = call.arguments as? Boolean ?: false
                ControlLogic.update(ctx) { it.copy(studyMode = on) }
                result.success(null)
            }
            "setBlocked" -> {
                val packages = (call.arguments as? List<*>)?.filterIsInstance<String>()?.toSet() ?: emptySet()
                ControlLogic.update(ctx) { it.copy(blockedPackages = packages) }
                result.success(null)
            }
            "setFocusWindows" -> {
                val windows = (call.arguments as? List<*>)?.mapNotNull { raw ->
                    val pair = raw as? List<*>
                    val start = (pair?.getOrNull(0) as? Number)?.toLong()
                    val end = (pair?.getOrNull(1) as? Number)?.toLong()
                    if (start != null && end != null) FocusWindow(start, end) else null
                } ?: emptyList()
                ControlLogic.update(ctx) { it.copy(focusWindows = windows) }
                result.success(null)
            }
            "installedApps" -> background(result) { installedApps() }
            "appIcon" -> background(result) { appIcon(call.arguments as String) }
            "activeNotifications" -> background(result) { activeNotifications() }
            "heldNotifications" -> background(result) {
                HeldStore.all(ctx).map { it.toMap(canOpen = HeldStore.intent(it.id) != null) }
            }
            "openActive" -> result.success(openActive(call.arguments as String))
            "openHeld" -> result.success(openHeld(call.arguments as String))
            "dismiss" -> {
                StudyNotificationListener.instance?.dismiss(call.arguments as String)
                result.success(null)
            }
            "dismissAll" -> {
                StudyNotificationListener.instance?.dismissAll()
                result.success(null)
            }
            "deleteHeld" -> {
                HeldStore.remove(ctx, call.arguments as String)
                ControlEvents.emit("held")
                result.success(null)
            }
            "clearHeld" -> {
                HeldStore.clear(ctx)
                ControlEvents.emit("held")
                result.success(null)
            }
            "blockedCounts" -> result.success(ControlStore.blockedCounts(ctx))
            "takeLaunchRoute" -> {
                result.success(pendingRoute)
                pendingRoute = null
            }
            else -> result.notImplemented()
        }
    }

    private fun status(): Map<String, Any> {
        val config = ControlStore.config(ctx)
        return mapOf(
            "accessGranted" to accessGranted(),
            "listenerConnected" to (StudyNotificationListener.instance != null),
            "studyMode" to config.studyMode,
            "blockingNow" to BlockingRules.isActive(config, System.currentTimeMillis()),
            "heldCount" to HeldStore.count(ctx),
            "blocked" to config.blockedPackages.toList(),
        )
    }

    private fun accessGranted(): Boolean {
        val component = ComponentName(ctx, StudyNotificationListener::class.java)
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 27 && nm != null) return nm.isNotificationListenerAccessGranted(component)
        val enabled = Settings.Secure.getString(ctx.contentResolver, "enabled_notification_listeners") ?: return false
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == component }
    }

    private fun openAccessSettings() {
        val component = ComponentName(ctx, StudyNotificationListener::class.java)
        val detail = if (Build.VERSION.SDK_INT >= 30) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, component.flattenToString())
        } else {
            null
        }
        for (intent in listOfNotNull(detail, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))) {
            try {
                activity.startActivity(intent)
                return
            } catch (_: ActivityNotFoundException) {
                // Some phones don't have the detail page; try the list.
            }
        }
    }

    private fun installedApps(): List<Map<String, String>> {
        val pm = ctx.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val infos = if (Build.VERSION.SDK_INT >= 33) {
            pm.queryIntentActivities(launcher, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(launcher, 0)
        }
        return infos.asSequence()
            .map { it.activityInfo.packageName to it.loadLabel(pm).toString() }
            .filter { it.first != ctx.packageName }
            .distinctBy { it.first }
            .sortedBy { it.second.lowercase() }
            .map { mapOf("package" to it.first, "name" to it.second) }
            .toList()
    }

    private fun appIcon(packageName: String): ByteArray? {
        val drawable = try {
            ctx.packageManager.getApplicationIcon(packageName)
        } catch (_: PackageManager.NameNotFoundException) {
            return null
        }
        val bitmap = Bitmap.createBitmap(ICON_SIZE, ICON_SIZE, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, ICON_SIZE, ICON_SIZE)
        drawable.draw(Canvas(bitmap))
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    }

    private fun activeNotifications(): List<Map<String, Any>> {
        val listener = StudyNotificationListener.instance ?: return emptyList()
        return listener.visible().map { sbn ->
            mapOf(
                "id" to sbn.key,
                "package" to sbn.packageName,
                "appName" to NotificationText.appName(ctx, sbn),
                "title" to NotificationText.title(sbn.notification),
                "text" to NotificationText.text(sbn.notification),
                "postedAt" to sbn.postTime,
                "clearable" to sbn.isClearable,
            )
        }
    }

    private fun openActive(key: String): Boolean {
        val listener = StudyNotificationListener.instance ?: return false
        val sbn = listener.find(key) ?: return false
        val n = sbn.notification
        val opened = n.contentIntent?.let { send(it) } ?: false
        if (opened && (n.flags and Notification.FLAG_AUTO_CANCEL) != 0) listener.dismiss(key)
        return opened || launchApp(sbn.packageName)
    }

    private fun openHeld(id: String): Boolean {
        val item = HeldStore.get(ctx, id) ?: return false
        val exact = HeldStore.intent(id)?.let { send(it) } ?: false
        val opened = exact || launchApp(item.packageName)
        if (opened) {
            HeldStore.remove(ctx, id)
            ControlEvents.emit("held")
        }
        return opened
    }

    /** Runs another app's tap action. Android 14+ needs our explicit OK to let
     *  it open an activity, which is fine because the user just tapped in our UI. */
    private fun send(intent: PendingIntent): Boolean = try {
        if (Build.VERSION.SDK_INT >= 34) {
            @Suppress("DEPRECATION")
            val options = ActivityOptions.makeBasic()
                .setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                .toBundle()
            intent.send(activity, 0, null, null, null, null, options)
        } else {
            intent.send()
        }
        true
    } catch (_: PendingIntent.CanceledException) {
        false
    }

    private fun launchApp(packageName: String): Boolean {
        val launch = ctx.packageManager.getLaunchIntentForPackage(packageName) ?: return false
        return try {
            activity.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            val outcome = runCatching(work)
            main.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("failed", it.message, null) },
                )
            }
        }
    }
}
