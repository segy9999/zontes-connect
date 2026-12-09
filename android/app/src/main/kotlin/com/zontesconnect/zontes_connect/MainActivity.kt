package com.zontesconnect.zontes_connect

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.os.BatteryManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.InetAddress

class MainActivity : FlutterActivity() {
    private var shareChannel: MethodChannel? = null
    private var pendingShare: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zontes_connect/lan")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "gateway" -> result.success(dashGateway()?.second)
                    "bind" -> result.success(bindDash())
                    "unbind" -> {
                        connectivity()?.bindProcessToNetwork(null)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zontes_connect/battery")
            .setMethodCallHandler { call, result ->
                if (call.method == "alert") {
                    val title = call.argument<String>("title") ?: ""
                    val body = call.argument<String>("body") ?: ""
                    val manager = getSystemService(NotificationManager::class.java)
                    if (Build.VERSION.SDK_INT >= 26) {
                        manager.createNotificationChannel(
                            NotificationChannel("scooter", "Scooter", NotificationManager.IMPORTANCE_HIGH),
                        )
                    }
                    val notification = if (Build.VERSION.SDK_INT >= 26) {
                        android.app.Notification.Builder(this, "scooter")
                    } else {
                        @Suppress("DEPRECATION")
                        android.app.Notification.Builder(this)
                    }
                        .setContentTitle(title)
                        .setContentText(body)
                        .setSmallIcon(android.R.drawable.stat_sys_warning)
                        .setAutoCancel(true)
                        .build()
                    manager.notify(7, notification)
                    result.success(null)
                    return@setMethodCallHandler
                }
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
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zontes_connect/share").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> {
                        val text = pendingShare
                        pendingShare = null
                        result.success(text)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        captureShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureShare(intent)
    }

    private fun captureShare(intent: Intent?) {
        if (intent == null) return
        val text = when (intent.action) {
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_VIEW -> intent.dataString
            else -> null
        }?.trim().orEmpty()
        if (text.isEmpty()) return
        pendingShare = text
        shareChannel?.invokeMethod("maps", text)
    }

    private fun connectivity(): ConnectivityManager? = getSystemService(ConnectivityManager::class.java)

    private fun bindDash(): String? {
        val found = dashGateway() ?: return null
        connectivity()?.bindProcessToNetwork(found.first)
        return found.second
    }

    /// نفس `C5006j91.m9468q`: بوابة مسار الواي فاي، ومش مسح لعناوين.
    private fun dashGateway(): Pair<Network, String>? {
        val manager = connectivity() ?: return null
        val prefixes = listOf(
            "192.168.3.",
            "192.168.2.",
            "192.168.49.",
            "192.168.43.",
            "192.168.10.",
            "192.168.4.",
            "192.72.1.",
        )
        var offline: Pair<Network, String>? = null
        for (network in manager.allNetworks) {
            val caps = manager.getNetworkCapabilities(network) ?: continue
            if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue
            val link = manager.getLinkProperties(network) ?: continue
            val gateway = routeGateway(link) ?: continue
            if (prefixes.any { gateway.startsWith(it) }) return network to gateway
            val noInternet = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
            if (noInternet && offline == null) offline = network to gateway
        }
        return offline
    }

    private fun routeGateway(link: LinkProperties): String? {
        val routed = link.routes.firstNotNullOfOrNull { route ->
            val gateway = route.gateway as? Inet4Address
            if (gateway == null || gateway.isAnyLocalAddress) null else gateway.hostAddress
        }
        if (routed != null) return routed
        val local = link.linkAddresses.firstNotNullOfOrNull { it.address as? Inet4Address } ?: return null
        val bytes = local.address
        if (bytes.size != 4) return null
        return InetAddress.getByAddress(byteArrayOf(bytes[0], bytes[1], bytes[2], 1)).hostAddress
    }
}
