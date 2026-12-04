package com.affhan.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        notificationChannels()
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
                // Whether one channel can show anything: notifications on for AFFHAN, and that channel not turned off.
                "channelEnabled" -> {
                    val id = call.argument<String>("channel") ?: "requests"
                    val manager = NotificationManagerCompat.from(this)
                    val on = manager.areNotificationsEnabled() && (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        (manager.getNotificationChannel(id)?.importance ?: NotificationManager.IMPORTANCE_NONE) != NotificationManager.IMPORTANCE_NONE)
                    result.success(on)
                }
                // One channel's own settings ("Products for you"), to turn it off or on alone.
                "channelSettings" -> {
                    val id = call.argument<String>("channel") ?: "requests"
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            .putExtra(Settings.EXTRA_CHANNEL_ID, id)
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
     * The two notification channels, made before the first notification can arrive (one sent to a channel that does
     * not exist lands in Android's "Miscellaneous"); making them again changes nothing the person has set:
     * - "Your requests" (the manifest names it Firebase's default): the team's news about a request, heads-up;
     * - "Products for you": the product suggestions (the website's lib/server/product-news.ts), on their own so they
     *   can be turned off alone, without the request updates going with them.
     */
    private fun notificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel("requests", "Your requests", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "When our team checks, confirms or closes one of your requests, or writes to you about it."
            },
        )
        manager.createNotificationChannel(
            NotificationChannel("products", "Products for you", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Now and then, a product from the categories you have looked at, saved or asked about."
            },
        )
    }
}
