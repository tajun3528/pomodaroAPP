package com.studyfocus.study_pomodoro

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Wakes up at focus-window starts/ends, after a reboot or app update, and when
 * "Turn off" is tapped on the Study mode notification. Runs without the app's UI.
 */
class BlockingAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            NativeNotifications.ACTION_STUDY_OFF -> ControlLogic.update(context) { it.copy(studyMode = false) }
            BlockingAlarms.ACTION_EDGE,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            -> ControlLogic.onAlarm(context)
        }
    }
}
