package com.studyfocus.study_pomodoro

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ControlChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        takeRoute(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        takeRoute(intent)
    }

    override fun onResume() {
        super.onResume()
        AppVisibility.foreground = true
    }

    override fun onPause() {
        AppVisibility.foreground = false
        super.onPause()
    }

    /** Notifications from the native side can ask to open a screen. */
    private fun takeRoute(intent: Intent?) {
        val route = intent?.getStringExtra(NativeNotifications.EXTRA_ROUTE) ?: return
        intent.removeExtra(NativeNotifications.EXTRA_ROUTE)
        ControlChannel.pendingRoute = route
        ControlEvents.emit("route")
    }
}
