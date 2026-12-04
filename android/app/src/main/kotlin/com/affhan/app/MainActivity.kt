package com.affhan.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        requestsChannel()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "affhan/app").setMethodCallHandler { call, result ->
            when (call.method) {
                // The installed version ("2.0.0"), for Settings (lib/core/app_info.dart): one line, not a plugin.
                "version" -> {
                    @Suppress("DEPRECATION")
                    result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                }
                // The phone's own notification settings for AFFHAN, where someone who said no can say yes, or turn
                // them off (lib/core/push.dart).
                "notificationSettings" -> {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(android.net.Uri.fromParts("package", packageName, null))
                    }
                    startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * The one notification channel, "Your requests" (the manifest names it as Firebase's default): made before the
     * first notification can arrive, since one sent to a channel that does not exist lands in Android's
     * "Miscellaneous". Making it again changes nothing the person has set.
     */
    private fun requestsChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel("requests", "Your requests", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "When our team checks, confirms or closes one of your requests, or writes to you about it."
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
