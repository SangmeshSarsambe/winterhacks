package com.dhundhkavach.dhundh_kavach

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Keeps a trip running in the background, real or demo, and shows it as a notification.
 * The trip itself runs in the app. This only stops Android from pausing it.
 */
class TripService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == END_TRIP) {
            onEndTrip?.invoke() ?: stopSelf()
            return START_NOT_STICKY
        }
        val notification = build(this, intent?.getStringExtra("title"), intent?.getStringExtra("text"))
        when {
            // A demo drive also works without location access, which the location type needs.
            Build.VERSION.SDK_INT >= 34 -> startForeground(
                NOTIFICATION_ID,
                notification,
                if (hasLocationAccess()) ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
                else ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
            Build.VERSION.SDK_INT >= 29 ->
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            else -> startForeground(NOTIFICATION_ID, notification)
        }
        if (wakeLock == null) {
            // Held until the trip ends, so warnings arrive with the screen off.
            wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "DhundhKavach:trip")
                .apply { acquire() }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        wakeLock?.release()
        wakeLock = null
        super.onDestroy()
    }

    private fun hasLocationAccess() =
        listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
            .any { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    companion object {
        private const val CHANNEL_ID = "trip"
        private const val NOTIFICATION_ID = 112
        private const val END_TRIP = "end_trip"

        /** Set while the app is alive. Called by the notification's End trip button. */
        var onEndTrip: (() -> Unit)? = null

        fun start(context: Context, title: String?, text: String?) {
            val intent = Intent(context, TripService::class.java).putExtra("title", title).putExtra("text", text)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        }

        fun update(context: Context, title: String?, text: String?) =
            manager(context).notify(NOTIFICATION_ID, build(context, title, text))

        fun stop(context: Context) {
            context.stopService(Intent(context, TripService::class.java))
        }

        private fun manager(context: Context) =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        private fun build(context: Context, title: String?, text: String?): Notification {
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                // Quiet: the alarm makes the noise.
                manager(context).createNotificationChannel(
                    NotificationChannel(CHANNEL_ID, "Trip", NotificationManager.IMPORTANCE_LOW),
                )
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val open = PendingIntent.getActivity(
                context, 0, context.packageManager.getLaunchIntentForPackage(context.packageName), PENDING_FLAGS,
            )
            val end = PendingIntent.getService(
                context, 1, Intent(context, TripService::class.java).setAction(END_TRIP), PENDING_FLAGS,
            )
            @Suppress("DEPRECATION")
            builder
                .setSmallIcon(R.drawable.ic_trip)
                .setColor(0xFF1450C8.toInt())
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(open)
                .addAction(R.drawable.ic_trip, "End trip", end)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen(false)
                .setCategory(Notification.CATEGORY_NAVIGATION)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
            // Otherwise Android may wait 10 seconds before showing it.
            if (Build.VERSION.SDK_INT >= 31) {
                builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return builder.build()
        }

        private const val PENDING_FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    }
}
