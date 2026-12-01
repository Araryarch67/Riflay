package dev.riflay.riflay

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import kotlin.math.min

/**
 * Native Android MP4 (H.264 + AAC) encoder for Share Lyrics & Live Poster videos.
 * Uses built-in MediaCodec + MediaExtractor + MediaMuxer (zero native binary bloat).
 */
class AndroidVideoEncoder(messenger: BinaryMessenger) {
    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, "riflay/video_encoder").setMethodCallHandler { call, result ->
            if (call.method != "encode") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            @Suppress("UNCHECKED_CAST")
            val frames = call.argument<List<String>>("frames")
            @Suppress("UNCHECKED_CAST")
            val durationsMs = call.argument<List<Number>>("durationsMs")
            val audioPath = call.argument<String>("audioPath")
            val startMs = call.argument<Number>("startMs")?.toLong() ?: 0L
            val lengthMs = call.argument<Number>("lengthMs")?.toLong() ?: 0L
            val outPath = call.argument<String>("outPath")

            if (frames.isNullOrEmpty() || durationsMs == null || frames.size != durationsMs.size ||
                outPath.isNullOrEmpty() || lengthMs <= 0L
            ) {
                result.error("bad-args", "Missing or invalid encode arguments", null)
                return@setMethodCallHandler
            }

            Thread {
                try {
                    encodeMp4(
                        framePaths = frames,
                        durationsMs = durationsMs.map { it.toLong() },
                        audioPath = audioPath?.takeIf { it.isNotEmpty() },
                        startUs = startMs * 1000L,
                        lengthUs = lengthMs * 1000L,
                        outPath = outPath,
                    )
                    main.post { result.success(outPath) }
                } catch (e: Throwable) {
                    File(outPath).delete()
                    main.post { result.error("encode-failed", e.message ?: e.toString(), null) }
                }
            }.start()
        }
    }

    private fun encodeMp4(
        framePaths: List<String>,
        durationsMs: List<Long>,
        audioPath: String?,
        startUs: Long,
        lengthUs: Long,
        outPath: String,
    ) {
        val firstBmp = BitmapFactory.decodeFile(framePaths.first())
            ?: throw IllegalStateException("Could not decode first frame")
        val maxDim = 1920
        val scale = min(1.0, maxDim.toDouble() / maxOf(firstBmp.width, firstBmp.height).toDouble())
        val width = ((firstBmp.width * scale).toInt() and 1.inv()).coerceAtLeast(16)
        val height = ((firstBmp.height * scale).toInt() and 1.inv()).coerceAtLeast(16)
        firstBmp.recycle()

        val fps = 24
        val frameStepUs = 1_000_000L / fps

        // Prepare optional audio source (direct AAC passthrough or transcode to AAC).
        val extractor: MediaExtractor? = if (audioPath != null && File(audioPath).exists()) {
            MediaExtractor().apply { setDataSource(audioPath) }
        } else {
            null
        }
        var audioTrackIdx = -1
        var audioFormat: MediaFormat? = null
        if (extractor != null) {
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIdx = i
                    audioFormat = fmt
                    break
                }
            }
        }
        val audioMime = audioFormat?.getString(MediaFormat.KEY_MIME) ?: ""
        val passthroughAudio = extractor != null && audioTrackIdx >= 0 && audioMime == MediaFormat.MIMETYPE_AUDIO_AAC
        val transcodedAudio = if (extractor != null && audioTrackIdx >= 0 && !passthroughAudio && audioFormat != null) {
            transcodeAudioToAac(extractor, audioTrackIdx, audioFormat, startUs, lengthUs)
        } else {
            null
        }

        val videoFormat = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE, 8_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }

        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        val muxer = MediaMuxer(outPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var muxerStarted = false
        var videoMuxTrack = -1
        var audioMuxTrack = -1

        try {
            encoder.configure(videoFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            encoder.start()

            val bufferInfo = MediaCodec.BufferInfo()
            val argb = IntArray(width * height)
            val yPlane = ByteArray(width * height)
            val uPlane = ByteArray((width / 2) * (height / 2))
            val vPlane = ByteArray((width / 2) * (height / 2))

            fun drainEncoder(endOfStream: Boolean) {
                if (endOfStream) {
                    val inIdx = encoder.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        encoder.queueInputBuffer(inIdx, 0, 0, lengthUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    }
                }
                while (true) {
                    val outIdx = encoder.dequeueOutputBuffer(bufferInfo, if (endOfStream) 10_000 else 0)
                    if (outIdx == MediaCodec.INFO_TRY_AGAIN_LATER) {
                        if (!endOfStream) break
                    } else if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (muxerStarted) throw IllegalStateException("Format changed twice")
                        videoMuxTrack = muxer.addTrack(encoder.outputFormat)
                        if (passthroughAudio && audioFormat != null) {
                            audioMuxTrack = muxer.addTrack(audioFormat)
                        } else if (transcodedAudio != null) {
                            audioMuxTrack = muxer.addTrack(transcodedAudio.format)
                        }
                        muxer.start()
                        muxerStarted = true
                    } else if (outIdx >= 0) {
                        val outBuf = encoder.getOutputBuffer(outIdx)
                        if (outBuf != null && (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 && bufferInfo.size > 0) {
                            if (muxerStarted) {
                                outBuf.position(bufferInfo.offset)
                                outBuf.limit(bufferInfo.offset + bufferInfo.size)
                                muxer.writeSampleData(videoMuxTrack, outBuf, bufferInfo)
                            }
                        }
                        encoder.releaseOutputBuffer(outIdx, false)
                        if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                    }
                }
            }

            var ptsUs = 0L
            for (fIdx in framePaths.indices) {
                val raw = BitmapFactory.decodeFile(framePaths[fIdx])
                    ?: throw IllegalStateException("Could not decode frame $fIdx")
                val scaled = if (raw.width == width && raw.height == height) {
                    raw
                } else {
                    Bitmap.createScaledBitmap(raw, width, height, true).also { raw.recycle() }
                }
                scaled.getPixels(argb, 0, width, 0, 0, width, height)
                scaled.recycle()
                argbToYuv420(argb, width, height, yPlane, uPlane, vPlane)

                val targetEndUs = min(lengthUs, ptsUs + durationsMs[fIdx] * 1000L)
                var wroteAtLeastOne = false
                while (ptsUs < targetEndUs || (!wroteAtLeastOne && ptsUs <= lengthUs)) {
                    val inIdx = encoder.dequeueInputBuffer(20_000)
                    if (inIdx >= 0) {
                        val img = encoder.getInputImage(inIdx)
                        if (img != null) {
                            writeYuvToImage(img, width, height, yPlane, uPlane, vPlane)
                            img.close()
                        }
                        encoder.queueInputBuffer(inIdx, 0, width * height * 3 / 2, ptsUs, 0)
                        ptsUs += frameStepUs
                        wroteAtLeastOne = true
                    }
                    drainEncoder(false)
                }
            }
            drainEncoder(true)

            // Mux audio track now that muxer is started.
            if (muxerStarted && audioMuxTrack >= 0) {
                if (passthroughAudio && extractor != null) {
                    extractor.selectTrack(audioTrackIdx)
                    extractor.seekTo(startUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    val sampleBuf = ByteBuffer.allocate(256 * 1024)
                    val info = MediaCodec.BufferInfo()
                    var firstPts = -1L
                    while (true) {
                        sampleBuf.clear()
                        val size = extractor.readSampleData(sampleBuf, 0)
                        if (size < 0) break
                        val sampleTime = extractor.sampleTime
                        if (firstPts < 0) firstPts = sampleTime
                        val relPts = sampleTime - firstPts
                        if (relPts > lengthUs) break
                        info.offset = 0
                        info.size = size
                        info.presentationTimeUs = relPts.coerceAtLeast(0L)
                        info.flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                            MediaCodec.BUFFER_FLAG_KEY_FRAME
                        } else {
                            0
                        }
                        muxer.writeSampleData(audioMuxTrack, sampleBuf, info)
                        extractor.advance()
                    }
                } else if (transcodedAudio != null) {
                    val info = MediaCodec.BufferInfo()
                    for (pkt in transcodedAudio.packets) {
                        if (pkt.ptsUs > lengthUs) break
                        info.offset = 0
                        info.size = pkt.data.size
                        info.presentationTimeUs = pkt.ptsUs
                        info.flags = pkt.flags
                        muxer.writeSampleData(audioMuxTrack, ByteBuffer.wrap(pkt.data), info)
                    }
                }
            }
        } finally {
            try { encoder.stop() } catch (_: Throwable) {}
            try { encoder.release() } catch (_: Throwable) {}
            try { if (muxerStarted) muxer.stop() } catch (_: Throwable) {}
            try { muxer.release() } catch (_: Throwable) {}
            try { extractor?.release() } catch (_: Throwable) {}
        }
    }

    private data class AudioPacket(val data: ByteArray, val ptsUs: Long, val flags: Int)
    private data class TranscodedAudio(val format: MediaFormat, val packets: List<AudioPacket>)

    private fun transcodeAudioToAac(
        extractor: MediaExtractor,
        trackIdx: Int,
        inputFormat: MediaFormat,
        startUs: Long,
        lengthUs: Long,
    ): TranscodedAudio? {
        val mime = inputFormat.getString(MediaFormat.KEY_MIME) ?: return null
        val sampleRate = inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        val channels = inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)

        extractor.selectTrack(trackIdx)
        extractor.seekTo(startUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

        val decoder = MediaCodec.createDecoderByType(mime)
        val aacFormat = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, channels).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 192_000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 64 * 1024)
        }
        val aacEncoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        val packets = ArrayList<AudioPacket>()
        var outFormat: MediaFormat? = null

        try {
            decoder.configure(inputFormat, null, null, 0)
            decoder.start()
            aacEncoder.configure(aacFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            aacEncoder.start()

            val decInfo = MediaCodec.BufferInfo()
            val encInfo = MediaCodec.BufferInfo()
            var decInputDone = false
            var decOutputDone = false
            var encOutputDone = false
            var firstPcmPts = -1L
            var totalSamplesWritten = 0L

            while (!encOutputDone) {
                if (!decInputDone) {
                    val inIdx = decoder.dequeueInputBuffer(5_000)
                    if (inIdx >= 0) {
                        val inBuf = decoder.getInputBuffer(inIdx)!!
                        val size = extractor.readSampleData(inBuf, 0)
                        val sampleTime = extractor.sampleTime
                        if (size < 0 || sampleTime > startUs + lengthUs + 500_000L) {
                            decoder.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            decInputDone = true
                        } else {
                            decoder.queueInputBuffer(inIdx, 0, size, sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }

                if (!decOutputDone) {
                    val outIdx = decoder.dequeueOutputBuffer(decInfo, 5_000)
                    if (outIdx >= 0) {
                        val pcmBuf = decoder.getOutputBuffer(outIdx)
                        val isEos = (decInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
                        if (pcmBuf != null && decInfo.size > 0 && decInfo.presentationTimeUs >= startUs) {
                            if (firstPcmPts < 0) firstPcmPts = decInfo.presentationTimeUs
                            pcmBuf.position(decInfo.offset)
                            pcmBuf.limit(decInfo.offset + decInfo.size)
                            val chunk = ByteArray(decInfo.size)
                            pcmBuf.get(chunk)
                            var offset = 0
                            while (offset < chunk.size) {
                                val encIn = aacEncoder.dequeueInputBuffer(10_000)
                                if (encIn >= 0) {
                                    val encBuf = aacEncoder.getInputBuffer(encIn)!!
                                    encBuf.clear()
                                    val take = min(encBuf.remaining(), chunk.size - offset)
                                    encBuf.put(chunk, offset, take)
                                    val pts = (totalSamplesWritten * 1_000_000L) / sampleRate
                                    aacEncoder.queueInputBuffer(encIn, 0, take, pts, 0)
                                    totalSamplesWritten += take / (2L * channels)
                                    offset += take
                                }
                            }
                        }
                        decoder.releaseOutputBuffer(outIdx, false)
                        if (isEos || (totalSamplesWritten * 1_000_000L) / sampleRate >= lengthUs) {
                            decOutputDone = true
                            val encIn = aacEncoder.dequeueInputBuffer(10_000)
                            if (encIn >= 0) {
                                aacEncoder.queueInputBuffer(encIn, 0, 0, lengthUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            }
                        }
                    }
                }

                while (true) {
                    val encOut = aacEncoder.dequeueOutputBuffer(encInfo, 0)
                    if (encOut == MediaCodec.INFO_TRY_AGAIN_LATER) break
                    if (encOut == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outFormat = aacEncoder.outputFormat
                    } else if (encOut >= 0) {
                        val outBuf = aacEncoder.getOutputBuffer(encOut)
                        if (outBuf != null && (encInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 && encInfo.size > 0) {
                            outBuf.position(encInfo.offset)
                            outBuf.limit(encInfo.offset + encInfo.size)
                            val data = ByteArray(encInfo.size)
                            outBuf.get(data)
                            packets.add(AudioPacket(data, encInfo.presentationTimeUs, encInfo.flags))
                        }
                        aacEncoder.releaseOutputBuffer(encOut, false)
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            encOutputDone = true
                            break
                        }
                    }
                }
            }
        } catch (_: Throwable) {
            return null
        } finally {
            try { decoder.stop() } catch (_: Throwable) {}
            try { decoder.release() } catch (_: Throwable) {}
            try { aacEncoder.stop() } catch (_: Throwable) {}
            try { aacEncoder.release() } catch (_: Throwable) {}
        }
        val fmt = outFormat ?: return null
        return if (packets.isEmpty()) null else TranscodedAudio(fmt, packets)
    }

    private fun argbToYuv420(argb: IntArray, width: Int, height: Int, y: ByteArray, u: ByteArray, v: ByteArray) {
        var yIdx = 0
        var uvIdx = 0
        for (j in 0 until height) {
            for (i in 0 until width) {
                val c = argb[j * width + i]
                val r = (c shr 16) and 0xFF
                val g = (c shr 8) and 0xFF
                val b = c and 0xFF
                val yv = ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16
                y[yIdx++] = yv.coerceIn(0, 255).toByte()
                if ((j and 1) == 0 && (i and 1) == 0) {
                    val uv = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
                    val vv = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
                    u[uvIdx] = uv.coerceIn(0, 255).toByte()
                    v[uvIdx] = vv.coerceIn(0, 255).toByte()
                    uvIdx++
                }
            }
        }
    }

    private fun writeYuvToImage(image: Image, width: Int, height: Int, y: ByteArray, u: ByteArray, v: ByteArray) {
        val planes = image.planes
        // Y plane
        val yBuf = planes[0].buffer
        val yRowStride = planes[0].rowStride
        val yPixelStride = planes[0].pixelStride
        for (row in 0 until height) {
            if (yPixelStride == 1) {
                yBuf.position(row * yRowStride)
                yBuf.put(y, row * width, width)
            } else {
                for (col in 0 until width) {
                    yBuf.put(row * yRowStride + col * yPixelStride, y[row * width + col])
                }
            }
        }
        // U and V planes
        val halfW = width / 2
        val halfH = height / 2
        for (pIdx in 1..2) {
            val buf = planes[pIdx].buffer
            val rowStride = planes[pIdx].rowStride
            val pixelStride = planes[pIdx].pixelStride
            val src = if (pIdx == 1) u else v
            for (row in 0 until halfH) {
                if (pixelStride == 1) {
                    buf.position(row * rowStride)
                    buf.put(src, row * halfW, halfW)
                } else {
                    for (col in 0 until halfW) {
                        buf.put(row * rowStride + col * pixelStride, src[row * halfW + col])
                    }
                }
            }
        }
    }
}
