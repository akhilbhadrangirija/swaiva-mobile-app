package com.swaiva.swaiva_app

import android.app.KeyguardManager
import android.content.Context
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Whether the phone has a screen lock (PIN, pattern, password, or a
        // biometric backed by one). Without it the app lock cannot unlock.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "swaiva/device_security")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isDeviceSecure" -> {
                        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        result.success(keyguard.isDeviceSecure)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
