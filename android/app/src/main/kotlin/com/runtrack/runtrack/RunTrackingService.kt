package com.runtrack.runtrack

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Keeps the app running and allowed to use GPS while the phone is locked.
 * The run itself is calculated in Dart; this only shows the notification.
 */
class RunTrackingService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_TOGGLE) {
            val listener = onToggle
            // Without the app there is no run to pause.
            if (listener == null) stopSelf() else listener()
            return START_NOT_STICKY
        }
        val content = intent?.let { Content.from(it) }
        if (content == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            val notification = build(content)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            } else {
                startForeground(ID, notification)
            }
            instance = this
            keepProcessorAwake()
        } catch (e: Exception) {
            android.util.Log.e("RunTrack", "Could not start tracking service", e)
            onFailed?.invoke()
            stopSelf()
        }
        return START_NOT_STICKY
    }

    fun show(content: Content) {
        getSystemService(NotificationManager::class.java).notify(ID, build(content))
    }

    // The user swiped the app away, which ends the run.
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
    }

    override fun onDestroy() {
        instance = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    private fun keepProcessorAwake() {
        if (wakeLock != null) return
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "RunTrack:run")
            .apply {
                setReferenceCounted(false)
                // A safety limit, far longer than any run.
                acquire(12 * 60 * 60 * 1000L)
            }
    }

    private fun build(content: Content): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            createChannel()
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val open = PendingIntent.getActivity(
            this, 0,
            packageManager.getLaunchIntentForPackage(packageName),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val toggle = PendingIntent.getService(
            this, 1,
            Intent(this, RunTrackingService::class.java).setAction(ACTION_TOGGLE),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        builder
            .setSmallIcon(R.drawable.ic_stat_run)
            .setContentTitle(content.title)
            .setContentText(content.text)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, R.drawable.ic_stat_run),
                    if (content.paused) "Resume" else "Pause",
                    toggle,
                ).build(),
            )
        // Android counts the running time itself, so it needs no updates.
        builder
            .setShowWhen(!content.paused)
            .setUsesChronometer(!content.paused)
            .setWhen(System.currentTimeMillis() - content.elapsedMs)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // Default importance so it shows on the lock screen, but silent.
        val channel = NotificationChannel(CHANNEL, "Run in progress", NotificationManager.IMPORTANCE_DEFAULT)
        channel.setSound(null, null)
        channel.enableVibration(false)
        channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    data class Content(
        val title: String,
        val text: String,
        val paused: Boolean,
        val elapsedMs: Long,
    ) {
        fun into(intent: Intent): Intent = intent
            .putExtra("title", title)
            .putExtra("text", text)
            .putExtra("paused", paused)
            .putExtra("elapsedMs", elapsedMs)

        companion object {
            fun from(intent: Intent): Content? {
                return Content(
                    intent.getStringExtra("title") ?: return null,
                    intent.getStringExtra("text") ?: return null,
                    intent.getBooleanExtra("paused", false),
                    intent.getLongExtra("elapsedMs", 0),
                )
            }
        }
    }

    companion object {
        private const val ID = 1
        private const val CHANNEL = "run"
        private const val ACTION_TOGGLE = "com.runtrack.runtrack.TOGGLE"

        /** The running service, if any. */
        var instance: RunTrackingService? = null
            private set

        /** Called when the notification's Pause or Resume button is tapped. */
        var onToggle: (() -> Unit)? = null

        /** Called if Android refuses to start the service. */
        var onFailed: (() -> Unit)? = null
    }
}
