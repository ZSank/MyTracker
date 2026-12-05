package com.example.junk_food_tracker

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "stride_tracker/settings",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openNotificationSettings" -> {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.parse("package:$packageName"))
                    }
                    startActivity(intent)
                    result.success(null)
                }

                "getAppInfo" -> {
                    result.success(
                        mapOf(
                            "appName" to applicationInfo.loadLabel(packageManager).toString(),
                            "packageName" to BuildConfig.APPLICATION_ID,
                            "versionName" to BuildConfig.VERSION_NAME,
                            "versionCode" to BuildConfig.VERSION_CODE,
                            "buildType" to BuildConfig.BUILD_TYPE,
                            "buildTimestamp" to BuildConfig.BUILD_TIMESTAMP,
                        )
                    )
                }

                else -> result.notImplemented()
            }
        }
    }
}
