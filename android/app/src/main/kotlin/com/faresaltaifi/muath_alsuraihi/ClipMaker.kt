package com.faresaltaifi.muath_alsuraihi

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLExt
import android.opengl.GLES20
import android.opengl.GLUtils
import android.os.Handler
import android.os.Looper
import android.view.Surface
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/**
 * Makes the video of a recitation on the phone itself, with its own encoders.
 * Dart decides what is seen and when; this only draws and packs it:
 * `decode` turns the recording into plain samples, which Dart measures, and
 * `make` joins the pictures, the moving bars and those samples into an MP4.
 */
class ClipMaker(private val channel: MethodChannel) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var stopped = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "decode" -> run(result) { decode(call.argument("from")!!, call.argument("to")!!) }
            "make" -> run(result) { make(call) }
            "stop" -> {
                stopped = true
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun close() {
        stopped = true
        worker.shutdown()
    }

    private class Stopped : Exception()

    private fun checkStopped() {
        if (stopped) throw Stopped()
    }

    private fun run(result: MethodChannel.Result, work: () -> Any?) {
        stopped = false
        worker.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (_: Stopped) {
                main.post { result.error("stopped", null, null) }
            } catch (error: Throwable) {
                main.post { result.error("clip_failed", "${error.javaClass.simpleName}: ${error.message}", null) }
            }
        }
    }

    private fun decode(from: String, to: String): Map<String, Int> {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(from)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)!!.startsWith("audio/")
            }
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()
            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            val info = MediaCodec.BufferInfo()
            var fed = false
            BufferedOutputStream(FileOutputStream(to), 1 shl 16).use { out ->
                while (true) {
                    checkStopped()
                    // All it takes at once, so that the only wait is for what comes out.
                    while (!fed) {
                        val index = decoder.dequeueInputBuffer(0)
                        if (index < 0) break
                        val size = extractor.readSampleData(decoder.getInputBuffer(index)!!, 0)
                        if (size < 0) {
                            decoder.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            fed = true
                        } else {
                            decoder.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                    val index = decoder.dequeueOutputBuffer(info, SHORT)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        rate = decoder.outputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = decoder.outputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    } else if (index >= 0) {
                        val bytes = ByteArray(info.size)
                        decoder.getOutputBuffer(index)!!.apply { position(info.offset) }.get(bytes)
                        out.write(bytes)
                        decoder.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
            }
            return mapOf("rate" to rate, "channels" to channels)
        } finally {
            codec?.release()
            extractor.release()
        }
    }

    private class Sample(val data: ByteArray, val time: Long, val flags: Int)
    private class Track(val format: MediaFormat, val samples: List<Sample>)

    /** The sound is small once packed, so it waits in memory for the pictures. */
    private fun packSound(pcm: File, rate: Int, channels: Int): Track {
        val wanted = MediaFormat.createAudioFormat(AAC, rate, channels).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 128000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 1 shl 15)
        }
        val encoder = MediaCodec.createEncoderByType(AAC)
        try {
            encoder.configure(wanted, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            encoder.start()
            val samples = ArrayList<Sample>()
            val info = MediaCodec.BufferInfo()
            var format: MediaFormat? = null
            var read = 0L
            var fed = false
            FileInputStream(pcm).use { input ->
                val chunk = ByteArray(4096 * channels)
                while (true) {
                    checkStopped()
                    while (!fed) {
                        val index = encoder.dequeueInputBuffer(0)
                        if (index < 0) break
                        val buffer = encoder.getInputBuffer(index)!!
                        val size = input.read(chunk, 0, minOf(chunk.size, buffer.capacity() / (2 * channels) * (2 * channels)))
                        val time = read / (2 * channels) * 1_000_000 / rate
                        if (size <= 0) {
                            encoder.queueInputBuffer(index, 0, 0, time, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            fed = true
                        } else {
                            buffer.clear()
                            buffer.put(chunk, 0, size)
                            encoder.queueInputBuffer(index, 0, size, time, 0)
                            read += size
                        }
                    }
                    val index = encoder.dequeueOutputBuffer(info, SHORT)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        format = encoder.outputFormat
                    } else if (index >= 0) {
                        if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                            val bytes = ByteArray(info.size)
                            encoder.getOutputBuffer(index)!!.apply { position(info.offset) }.get(bytes)
                            samples.add(Sample(bytes, info.presentationTimeUs, info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME))
                        }
                        encoder.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
            }
            return Track(format!!, samples)
        } finally {
            encoder.release()
        }
    }

    private fun make(call: MethodCall): String {
        val target = File(call.argument<String>("to")!!)
        val frames = call.argument<Int>("frames")!!
        val rate = call.argument<Int>("fps")!!
        val shows = call.argument<IntArray>("shows")!! // For each frame, the picture on it, how much of it and how much of the bars, 0 to 255.
        val levels = call.argument<ByteArray>("levels")!!
        val bars = call.argument<List<Double>>("bars")!! // Left, top, width, height, radius; as parts of the width.
        val color = call.argument<Number>("color")!!.toInt()
        val verses = call.argument<List<String>>("verses")!!
        val count = levels.size / frames

        val sound = packSound(File(call.argument<String>("pcm")!!), call.argument("rate")!!, call.argument("channels")!!)
        val video = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
        val full = video.any { codec ->
            codec.isEncoder && codec.supportedTypes.any { it.equals(AVC, true) } &&
                codec.getCapabilitiesForType(AVC).videoCapabilities.areSizeAndRateSupported(1080, 1920, rate.toDouble())
        }
        val width = if (full) 1080 else 720
        val height = width * 16 / 9
        val wanted = MediaFormat.createVideoFormat(AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, if (full) 700_000 else 450_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, rate)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 4)
        }
        val encoder = MediaCodec.createEncoderByType(AVC)
        // Left to itself, Android spends several times the rate asked for.
        val steady = MediaCodecInfo.EncoderCapabilities.BITRATE_MODE_CBR
        if (encoder.codecInfo.getCapabilitiesForType(AVC).encoderCapabilities.isBitrateModeSupported(steady)) {
            wanted.setInteger(MediaFormat.KEY_BITRATE_MODE, steady)
        }
        var screen: Screen? = null
        var muxer: MediaMuxer? = null
        var done = false
        try {
            encoder.configure(wanted, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            screen = Screen(encoder.createInputSurface(), width, height, bars, color, count)
            encoder.start()
            screen.setBase(call.argument("base")!!)
            val packed = MediaMuxer(target.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = packed
            val info = MediaCodec.BufferInfo()
            var pictures = -1
            var sounds = -1
            var next = 0
            fun drain(end: Boolean) {
                while (true) {
                    val index = encoder.dequeueOutputBuffer(info, if (end) WAIT else 0)
                    if (index == MediaCodec.INFO_TRY_AGAIN_LATER) {
                        if (end) checkStopped() else return
                    } else if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        pictures = packed.addTrack(encoder.outputFormat)
                        sounds = packed.addTrack(sound.format)
                        packed.start()
                    } else if (index >= 0) {
                        if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                            // The two go in side by side, so that a player finds both at once.
                            while (next < sound.samples.size && sound.samples[next].time <= info.presentationTimeUs) {
                                writeSound(packed, sounds, sound.samples[next++])
                            }
                            packed.writeSampleData(pictures, encoder.getOutputBuffer(index)!!, info)
                        }
                        encoder.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                    }
                }
            }
            var shown = -1
            var told = 0
            for (frame in 0 until frames) {
                checkStopped()
                val verse = shows[frame * 3]
                if (verse != shown && verse >= 0) {
                    screen.setVerse(verses[verse])
                    shown = verse
                }
                screen.draw(shows[frame * 3 + 1] / 255f, shows[frame * 3 + 2] / 255f, levels, frame * count, frame * 1_000_000_000L / rate)
                drain(false)
                val percent = (frame + 1) * 100 / frames
                if (percent != told) {
                    told = percent
                    main.post { channel.invokeMethod("progress", percent) }
                }
            }
            encoder.signalEndOfInputStream()
            drain(true)
            while (next < sound.samples.size) writeSound(packed, sounds, sound.samples[next++])
            packed.stop()
            done = true
            return target.path
        } finally {
            encoder.release()
            screen?.release()
            try {
                muxer?.release()
            } catch (_: IllegalStateException) {
                // Stopped before anything was written.
            }
            if (!done) target.delete()
        }
    }

    private fun writeSound(muxer: MediaMuxer, track: Int, sample: Sample) {
        val info = MediaCodec.BufferInfo().apply { set(0, sample.data.size, sample.time, sample.flags) }
        muxer.writeSampleData(track, ByteBuffer.wrap(sample.data), info)
    }

    /** The encoder's own surface, drawn on by the graphics chip. */
    private class Screen(
        private val surface: Surface, width: Int, height: Int, bars: List<Double>, color: Int, private val count: Int,
    ) {
        private val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        private val context: android.opengl.EGLContext
        private val window: android.opengl.EGLSurface
        private val program: Int
        private val textures = IntArray(2)
        private val heights = FloatArray(count)
        private val alphaAt: Int
        private val barsAt: Int
        private val heightsAt: Int

        init {
            val version = IntArray(2)
            check(EGL14.eglInitialize(display, version, 0, version, 1)) { "display" }
            val configs = arrayOfNulls<EGLConfig>(1)
            val found = IntArray(1)
            check(
                EGL14.eglChooseConfig(
                    display,
                    intArrayOf(
                        EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
                        EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL_RECORDABLE, 1, EGL14.EGL_NONE,
                    ),
                    0, configs, 0, 1, found, 0,
                ) && found[0] > 0,
            ) { "config" }
            context = EGL14.eglCreateContext(
                display, configs[0], EGL14.EGL_NO_CONTEXT,
                intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0,
            )
            window = EGL14.eglCreateWindowSurface(display, configs[0], surface, intArrayOf(EGL14.EGL_NONE), 0)
            check(EGL14.eglMakeCurrent(display, window, window, context)) { "surface" }

            program = GLES20.glCreateProgram()
            for ((kind, source) in listOf(
                GLES20.GL_VERTEX_SHADER to VERTEX,
                GLES20.GL_FRAGMENT_SHADER to FRAGMENT.replace("COUNT", "$count"),
            )) {
                val shader = GLES20.glCreateShader(kind)
                GLES20.glShaderSource(shader, source)
                GLES20.glCompileShader(shader)
                val fine = IntArray(1)
                GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, fine, 0)
                check(fine[0] != 0) { GLES20.glGetShaderInfoLog(shader) }
                GLES20.glAttachShader(program, shader)
            }
            GLES20.glLinkProgram(program)
            GLES20.glUseProgram(program)
            GLES20.glViewport(0, 0, width, height)
            GLES20.glGenTextures(2, textures, 0)
            for (unit in 0..1) {
                GLES20.glActiveTexture(GLES20.GL_TEXTURE0 + unit)
                GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, textures[unit])
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
                GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
            }
            GLES20.glUniform1i(at("base"), 0)
            GLES20.glUniform1i(at("verse"), 1)
            val w = width.toFloat()
            GLES20.glUniform2f(at("size"), w, height.toFloat())
            GLES20.glUniform4f(at("bars"), bars[0].toFloat() * w, bars[1].toFloat() * w, bars[2].toFloat() * w, bars[3].toFloat() * w)
            GLES20.glUniform1f(at("radius"), bars[4].toFloat() * w)
            GLES20.glUniform3f(at("ink"), (color shr 16 and 255) / 255f, (color shr 8 and 255) / 255f, (color and 255) / 255f)
            alphaAt = at("alpha")
            barsAt = at("presence")
            heightsAt = at("heights")
            val corners = ByteBuffer.allocateDirect(32).order(ByteOrder.nativeOrder()).asFloatBuffer()
            corners.put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)).position(0)
            // Handed over to the chip: it would go on reading memory that the
            // garbage collector has long given to something else.
            val held = IntArray(1)
            GLES20.glGenBuffers(1, held, 0)
            GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, held[0])
            GLES20.glBufferData(GLES20.GL_ARRAY_BUFFER, 32, corners, GLES20.GL_STATIC_DRAW)
            val corner = GLES20.glGetAttribLocation(program, "corner")
            GLES20.glEnableVertexAttribArray(corner)
            GLES20.glVertexAttribPointer(corner, 2, GLES20.GL_FLOAT, false, 0, 0)
        }

        private fun at(name: String) = GLES20.glGetUniformLocation(program, name)

        fun setBase(path: String) = load(0, path)
        fun setVerse(path: String) = load(1, path)

        private fun load(unit: Int, path: String) {
            val bitmap: Bitmap = BitmapFactory.decodeFile(path) ?: error("picture")
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0 + unit)
            GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bitmap, 0)
            bitmap.recycle()
        }

        fun draw(alpha: Float, presence: Float, levels: ByteArray, from: Int, time: Long) {
            for (i in 0 until count) heights[i] = (levels[from + i].toInt() and 255) / 255f
            GLES20.glUniform1f(alphaAt, alpha)
            GLES20.glUniform1f(barsAt, presence)
            GLES20.glUniform1fv(heightsAt, count, heights, 0)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            EGLExt.eglPresentationTimeANDROID(display, window, time)
            check(EGL14.eglSwapBuffers(display, window)) { "frame" }
        }

        fun release() {
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(display, window)
            EGL14.eglDestroyContext(display, context)
            EGL14.eglReleaseThread()
            surface.release()
        }
    }

    private companion object {
        const val AAC = MediaFormat.MIMETYPE_AUDIO_AAC
        const val AVC = MediaFormat.MIMETYPE_VIDEO_AVC
        const val WAIT = 10_000L
        const val SHORT = 1_000L
        const val EGL_RECORDABLE = 0x3142

        const val VERTEX = """
            attribute vec2 corner;
            varying vec2 spot;
            void main() {
              spot = vec2(corner.x * .5 + .5, .5 - corner.y * .5);
              gl_Position = vec4(corner, 0., 1.);
            }"""

        // The verse comes with its colours already dimmed by its own alpha.
        const val FRAGMENT = """
            precision highp float;
            uniform sampler2D base, verse;
            uniform vec2 size;
            uniform vec4 bars;
            uniform vec3 ink;
            uniform float radius, alpha, presence;
            uniform float heights[COUNT];
            varying vec2 spot;
            void main() {
              vec4 over = texture2D(verse, spot) * alpha;
              vec3 seen = over.rgb + texture2D(base, spot).rgb * (1. - over.a);
              vec2 p = spot * size - bars.xy;
              if (p.x > 0. && p.x < bars.z && p.y > 0. && p.y < bars.w) {
                float gap = bars.z / float(COUNT);
                float which = floor(p.x / gap);
                float half_ = radius;
                for (int i = 0; i < COUNT; i++) {
                  if (float(i) == which) half_ = max(radius, heights[i] * bars.w * .5);
                }
                vec2 d = vec2(p.x - (which + .5) * gap, max(abs(p.y - bars.w * .5) - (half_ - radius), 0.));
                seen = mix(seen, ink, clamp(radius + .5 - length(d), 0., 1.) * presence);
              }
              gl_FragColor = vec4(seen, 1.);
            }"""
    }
}
