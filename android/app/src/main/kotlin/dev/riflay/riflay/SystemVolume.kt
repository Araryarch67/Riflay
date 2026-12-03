package dev.riflay.riflay

import android.content.Context
import android.database.ContentObserver
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

/// The phone's media volume for the player's slider: read it (0 to 1, in the phone's own steps), set it, and
/// hear it change when the volume keys or the system panel move it.
class SystemVolume(context: Context, messenger: BinaryMessenger) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val resolver = context.contentResolver
    private var observer: ContentObserver? = null

    private fun level(): Double {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        return if (max <= 0) 1.0 else audio.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
    }

    init {
        MethodChannel(messenger, "riflay/system_volume").setMethodCallHandler { call, result ->
            when (call.method) {
                // A fixed-volume device (some TVs, some DAC setups) has no volume to follow.
                "read" -> result.success(mapOf("level" to level(), "fixed" to audio.isVolumeFixed))
                "set" -> {
                    val wanted = (call.arguments as? Number)?.toDouble()?.coerceIn(0.0, 1.0)
                    if (wanted == null) {
                        result.error("bad_level", "A level from 0 to 1", null)
                    } else {
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                        // No flags: the player's slider is the panel, so Android's own does not pop up over it.
                        audio.setStreamVolume(AudioManager.STREAM_MUSIC, (wanted * max).roundToInt(), 0)
                        result.success(level())
                    }
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "riflay/system_volume/changes").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                var last = level()
                // Volume changes land in the system settings; any change there is checked against the last level.
                observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
                    override fun onChange(selfChange: Boolean) {
                        val now = level()
                        if (now != last) {
                            last = now
                            events.success(now)
                        }
                    }
                }.also { resolver.registerContentObserver(Settings.System.CONTENT_URI, true, it) }
            }

            override fun onCancel(arguments: Any?) {
                observer?.let(resolver::unregisterContentObserver)
                observer = null
            }
        })
    }
}
