package dev.riflay.riflay

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean

class HumSearchHost(private val activity: Activity, messenger: BinaryMessenger) {
    private val main = Handler(Looper.getMainLooper())
    private val recording = AtomicBoolean(false)
    private var recognizer: SpeechRecognizer? = null

    init {
        MethodChannel(messenger, "riflay/hum_search").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> {
                    val ok = ContextCompat.checkSelfPermission(
                        activity,
                        Manifest.permission.RECORD_AUDIO,
                    ) == PackageManager.PERMISSION_GRANTED
                    result.success(ok)
                }
                "requestPermission" -> {
                    val ok = ContextCompat.checkSelfPermission(
                        activity,
                        Manifest.permission.RECORD_AUDIO,
                    ) == PackageManager.PERMISSION_GRANTED
                    if (ok) {
                        result.success(true)
                    } else {
                        ActivityCompat.requestPermissions(
                            activity,
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            REQ_MIC,
                        )
                        result.success(false)
                    }
                }
                "recordClip" -> {
                    val seconds = (call.argument<Number>("seconds")?.toInt() ?: 8).coerceIn(3, 15)
                    recordWav(seconds, result)
                }
                "listenSpeech" -> {
                    val locale = call.argument<String>("locale") ?: "id-ID"
                    listenSpeech(locale, result)
                }
                "stop" -> {
                    recording.set(false)
                    main.post {
                        try {
                            recognizer?.stopListening()
                            recognizer?.destroy()
                        } catch (_: Throwable) {}
                        recognizer = null
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun recordWav(seconds: Int, result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(activity, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            result.error("no-permission", "Microphone permission not granted", null)
            return
        }
        if (!recording.compareAndSet(false, true)) {
            result.error("busy", "Already recording", null)
            return
        }
        Thread {
            val sampleRate = 16000
            val channelCfg = AudioFormat.CHANNEL_IN_MONO
            val encoding = AudioFormat.ENCODING_PCM_16BIT
            val minBuf = AudioRecord.getMinBufferSize(sampleRate, channelCfg, encoding).coerceAtLeast(4096)
            var recorder: AudioRecord? = null
            try {
                recorder = AudioRecord(
                    MediaRecorder.AudioSource.MIC,
                    sampleRate,
                    channelCfg,
                    encoding,
                    minBuf * 2,
                )
                if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                    throw IllegalStateException("AudioRecord init failed")
                }
                val pcm = ByteArrayOutputStream()
                val buf = ByteArray(minBuf)
                val targetBytes = sampleRate * 2 * seconds
                recorder.startRecording()
                while (recording.get() && pcm.size() < targetBytes) {
                    val read = recorder.read(buf, 0, buf.size)
                    if (read > 0) pcm.write(buf, 0, read)
                }
                recorder.stop()
                val raw = pcm.toByteArray()
                val outFile = File(activity.cacheDir, "hum_clip_${System.currentTimeMillis()}.wav")
                writeWav(outFile, raw, sampleRate)
                main.post { result.success(outFile.absolutePath) }
            } catch (e: Throwable) {
                main.post { result.error("record-failed", e.message ?: e.toString(), null) }
            } finally {
                recording.set(false)
                try { recorder?.release() } catch (_: Throwable) {}
            }
        }.start()
    }

    private fun writeWav(file: File, pcm: ByteArray, sampleRate: Int) {
        val totalDataLen = pcm.size + 36
        val byteRate = sampleRate * 2
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray())
            putInt(totalDataLen)
            put("WAVE".toByteArray())
            put("fmt ".toByteArray())
            putInt(16)
            putShort(1)
            putShort(1)
            putInt(sampleRate)
            putInt(byteRate)
            putShort(2)
            putShort(16)
            put("data".toByteArray())
            putInt(pcm.size)
        }.array()
        FileOutputStream(file).use {
            it.write(header)
            it.write(pcm)
        }
    }

    private fun listenSpeech(locale: String, result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(activity, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            result.error("no-permission", "Microphone permission not granted", null)
            return
        }
        main.post {
            if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
                result.error("unavailable", "Speech recognition unavailable", null)
                return@post
            }
            var replied = false
            fun finish(value: String?, err: String? = null) {
                if (replied) return
                replied = true
                try { recognizer?.destroy() } catch (_: Throwable) {}
                recognizer = null
                if (err != null) result.error("speech-failed", err, null) else result.success(value)
            }
            try {
                recognizer?.destroy()
                val sr = SpeechRecognizer.createSpeechRecognizer(activity)
                recognizer = sr
                sr.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {}
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(rmsdB: Float) {}
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() {}
                    override fun onPartialResults(partialResults: Bundle?) {}
                    override fun onEvent(eventType: Int, params: Bundle?) {}
                    override fun onError(error: Int) = finish(null, "code $error")
                    override fun onResults(results: Bundle?) {
                        val list = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        finish(list?.firstOrNull())
                    }
                })
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                }
                sr.startListening(intent)
            } catch (e: Throwable) {
                finish(null, e.message ?: e.toString())
            }
        }
    }

    companion object {
        private const val REQ_MIC = 4092
    }
}
