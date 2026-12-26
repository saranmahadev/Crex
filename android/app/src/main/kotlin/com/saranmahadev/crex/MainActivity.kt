package com.saranmahadev.crex

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A fragment activity, which the fingerprint prompt needs.
class MainActivity : FlutterFragmentActivity() {
    private var askedForHeadsets = false

    // Bluetooth headsets need this from Android 12. Without it the call still works.
    private fun askForHeadsets() {
        if (Build.VERSION.SDK_INT < 31 || askedForHeadsets) return
        askedForHeadsets = true
        val permission = Manifest.permission.BLUETOOTH_CONNECT
        if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(permission), 41)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "crex/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "securitySettings" -> {
                        startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
                        result.success(null)
                    }
                    "hidePreview" -> {
                        if (call.arguments == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    "callService" -> {
                        val service = Intent(this, CallService::class.java)
                        if (call.argument<Boolean>("on") == true) {
                            askForHeadsets()
                            service.putExtra("camera", call.argument<Boolean>("camera") == true)
                            try {
                                if (Build.VERSION.SDK_INT >= 26) {
                                    startForegroundService(service)
                                } else {
                                    startService(service)
                                }
                            } catch (e: Exception) {
                                // Not allowed from the background; the call still runs in front.
                            }
                        } else {
                            stopService(service)
                        }
                        result.success(null)
                    }
                    "appSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ),
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
