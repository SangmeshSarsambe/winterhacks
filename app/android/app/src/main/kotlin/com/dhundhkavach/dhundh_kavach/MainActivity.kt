package com.dhundhkavach.dhundh_kavach

import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.media.AudioManager
import android.os.Build
import android.util.Rational
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // A crash warning must be heard even when the phone's volume is low:
    // the alert turns the alarm and media (voice) volume up to full, then puts them back.
    private val streams = listOf(AudioManager.STREAM_ALARM, AudioManager.STREAM_MUSIC)
    private val savedVolumes = mutableMapOf<Int, Int>()

    private var trip: MethodChannel? = null
    private var tripActive = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setUpTrip(flutterEngine)
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dhundh_kavach/alert_volume")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "raise" -> streams.forEach { stream ->
                            savedVolumes.getOrPut(stream) { audio.getStreamVolume(stream) }
                            audio.setStreamVolume(stream, audio.getStreamMaxVolume(stream), 0)
                        }
                        "restore" -> {
                            savedVolumes.forEach { (stream, volume) -> audio.setStreamVolume(stream, volume, 0) }
                            savedVolumes.clear()
                        }
                        else -> return@setMethodCallHandler result.notImplemented()
                    }
                    result.success(null)
                } catch (problem: SecurityException) {
                    // Do Not Disturb can block volume changes; the alert still plays at the current volume.
                    result.success(null)
                }
            }
    }

    // During a trip the app keeps running behind other apps: a service with a notification keeps it
    // alive, and leaving the app shrinks the map into a small floating window.
    private fun setUpTrip(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dhundh_kavach/trip")
        trip = channel
        TripService.onEndTrip = { channel.invokeMethod("endTrip", null) }
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        setTripActive(true)
                        TripService.start(this, call.argument("title"), call.argument("text"))
                    }
                    "update" -> TripService.update(this, call.argument("title"), call.argument("text"))
                    "stop" -> {
                        setTripActive(false)
                        TripService.stop(this)
                    }
                    "leave" -> if (!enterFloatingWindow()) moveTaskToBack(true)
                    "open" -> startActivity(packageManager.getLaunchIntentForPackage(packageName))
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (problem: RuntimeException) {
                result.error("trip", problem.message, null)
            }
        }
    }

    private fun setTripActive(active: Boolean) {
        tripActive = active
        // From Android 12 the system opens the floating window by itself when the driver goes home.
        if (Build.VERSION.SDK_INT >= 31 && canFloat()) setPictureInPictureParams(floatingWindow())
    }

    private fun canFloat() = packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    @RequiresApi(26)
    private fun floatingWindow() = PictureInPictureParams.Builder()
        .setAspectRatio(Rational(3, 4))
        .apply { if (Build.VERSION.SDK_INT >= 31) setAutoEnterEnabled(tripActive) }
        .build()

    /** Returns false if the phone cannot do it, or the driver turned it off in settings. */
    private fun enterFloatingWindow(): Boolean {
        if (Build.VERSION.SDK_INT < 26 || !canFloat()) return false
        return try {
            enterPictureInPictureMode(floatingWindow())
        } catch (problem: IllegalStateException) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (tripActive && Build.VERSION.SDK_INT < 31) enterFloatingWindow()
    }

    override fun onPictureInPictureModeChanged(isFloating: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isFloating, newConfig)
        trip?.invokeMethod("floating", isFloating)
    }

    override fun onDestroy() {
        // The trip runs in this activity, so it ends here too, such as after a swipe in recent apps.
        TripService.onEndTrip = null
        TripService.stop(this)
        super.onDestroy()
    }
}
