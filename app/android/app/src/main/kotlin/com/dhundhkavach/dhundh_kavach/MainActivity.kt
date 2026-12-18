package com.dhundhkavach.dhundh_kavach

import android.content.Context
import android.media.AudioManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // A crash warning must be heard even when the phone's volume is low:
    // the alert turns the alarm and media (voice) volume up to full, then puts them back.
    private val streams = listOf(AudioManager.STREAM_ALARM, AudioManager.STREAM_MUSIC)
    private val savedVolumes = mutableMapOf<Int, Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
}
