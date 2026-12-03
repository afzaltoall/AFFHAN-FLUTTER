package com.affhan.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The installed version ("2.0.0"), for Settings (lib/core/app_info.dart): one line, not a plugin.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "affhan/app").setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> {
                    @Suppress("DEPRECATION")
                    result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                }
                else -> result.notImplemented()
            }
        }
    }
}
