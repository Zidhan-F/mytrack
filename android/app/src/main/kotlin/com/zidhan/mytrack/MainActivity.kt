package com.zidhan.mytrack

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isMapsConfigured" -> result.success(mapsApiKey().isNotBlank())
                else -> result.notImplemented()
            }
        }
    }

    /** Reads the Maps key injected into the manifest at build time (empty when not configured). */
    private fun mapsApiKey(): String =
        try {
            val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            info.metaData?.getString("com.google.android.geo.API_KEY").orEmpty()
        } catch (_: Exception) {
            ""
        }

    private companion object {
        const val CHANNEL = "mytrack/config"
    }
}
