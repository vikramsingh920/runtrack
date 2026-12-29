package com.runtrack.runtrack

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Connects lib/tracking/run_service.dart to [RunTrackingService]. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var backupChannel: MethodChannel? = null
    private var shareChannel: MethodChannel? = null
    private var widgetChannel: MethodChannel? = null
    private var backupFiles: BackupFiles? = null
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "runtrack/run_service")
            .also { it.setMethodCallHandler(::onCall) }
        val files = BackupFiles(this).also { backupFiles = it }
        backupChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "runtrack/backup")
            .also { it.setMethodCallHandler(files) }
        shareChannel = channel(flutterEngine, "runtrack/share") { ShareCard.share(this, it as ByteArray) }
        widgetChannel = channel(flutterEngine, "runtrack/widget") { StreakWidget.update(this, it as String) }
        RunTrackingService.onToggle = { channel?.invokeMethod("toggle", null) }
        RunTrackingService.onFailed = { channel?.invokeMethod("failed", null) }
    }

    /** A channel with a single method, which only takes a value. */
    private fun channel(engine: FlutterEngine, name: String, action: (Any?) -> Unit) =
        MethodChannel(engine.dartExecutor.binaryMessenger, name).also {
            it.setMethodCallHandler { call, result ->
                try {
                    action(call.arguments)
                    result.success(null)
                } catch (e: Exception) {
                    result.error(name, e.message, null)
                }
            }
        }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RunTrackingService.onToggle = null
        RunTrackingService.onFailed = null
        stopService(Intent(this, RunTrackingService::class.java))
        channel?.setMethodCallHandler(null)
        channel = null
        backupChannel?.setMethodCallHandler(null)
        backupChannel = null
        shareChannel?.setMethodCallHandler(null)
        shareChannel = null
        widgetChannel?.setMethodCallHandler(null)
        widgetChannel = null
        backupFiles?.close()
        backupFiles = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (backupFiles?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "start" -> {
                    val intent = content(call).into(Intent(this, RunTrackingService::class.java))
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(true)
                }
                "update" -> {
                    RunTrackingService.instance?.show(content(call))
                    result.success(null)
                }
                "stop" -> {
                    stopService(Intent(this, RunTrackingService::class.java))
                    result.success(null)
                }
                "requestNotifications" -> requestNotifications(result)
                "batteryRestricted" -> result.success(
                    !getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName),
                )
                "allowBackground" -> {
                    allowBackground()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("run_service", e.message, null)
        }
    }

    private fun content(call: MethodCall) = RunTrackingService.Content(
        call.argument<String>("title")!!,
        call.argument<String>("text")!!,
        call.argument<Boolean>("paused")!!,
        call.argument<Number>("elapsedMs")!!.toLong(),
    )

    private fun requestNotifications(result: MethodChannel.Result) {
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
        } else if (permissionResult != null) {
            result.success(false)
        } else {
            permissionResult = result
            requestPermissions(arrayOf(permission), REQUEST_NOTIFICATIONS)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_NOTIFICATIONS) return
        permissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        permissionResult = null
    }

    // Allowed for a personal app; the Play Store restricts this request.
    @SuppressLint("BatteryLife")
    private fun allowBackground() {
        startActivity(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")),
        )
    }

    private companion object {
        const val REQUEST_NOTIFICATIONS = 4101
    }
}
