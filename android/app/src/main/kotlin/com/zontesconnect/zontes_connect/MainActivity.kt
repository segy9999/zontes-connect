package com.zontesconnect.zontes_connect

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zontes_connect/battery")
            .setMethodCallHandler { call, result ->
                if (call.method != "level") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val flags = if (Build.VERSION.SDK_INT >= 33) Context.RECEIVER_NOT_EXPORTED else 0
                val intent = if (Build.VERSION.SDK_INT >= 33) {
                    registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED), flags)
                } else {
                    registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                }
                val level = intent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                val scale = intent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
                if (level < 0 || scale <= 0) {
                    result.success(null)
                } else {
                    result.success(level * 100 / scale)
                }
            }
    }
}
