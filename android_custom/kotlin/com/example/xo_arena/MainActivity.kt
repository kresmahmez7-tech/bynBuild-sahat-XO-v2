package com.example.xo_arena

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val aliases by lazy {
        mapOf(
            "neon" to "$packageName.IconNeon",
            "hacker" to "$packageName.IconHacker",
            "water" to "$packageName.IconWater",
            "space" to "$packageName.IconSpace"
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "xo_arena/launcher")
            .setMethodCallHandler { call, result ->
                if (call.method != "setIcon") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val selected = aliases[call.argument<String>("icon")]
                if (selected == null) {
                    result.error("INVALID_ICON", "Unknown launcher icon", null)
                    return@setMethodCallHandler
                }
                try {
                    aliases.values.forEach { className ->
                        packageManager.setComponentEnabledSetting(
                            ComponentName(this, className),
                            if (className == selected) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            PackageManager.DONT_KILL_APP
                        )
                    }
                    result.success(true)
                } catch (error: Exception) {
                    result.error("ICON_CHANGE_FAILED", error.message, null)
                }
            }
    }
}
