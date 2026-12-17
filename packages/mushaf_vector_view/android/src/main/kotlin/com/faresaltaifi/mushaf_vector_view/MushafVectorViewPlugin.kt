package com.faresaltaifi.mushaf_vector_view

import android.content.Context
import android.util.LruCache
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** Renders a verified Mushaf page to pixels. Flutter shows them as an image. */
class MushafVectorViewPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var assets: FlutterPlugin.FlutterAssets
    private lateinit var pages: MushafPages
    private lateinit var renderer: MushafPageRenderer
    private lateinit var queue: ExecutorService

    /** The page in view is drawn before the nearby ones. */
    private val visible = ConcurrentLinkedQueue<Runnable>()
    private val nearby = ConcurrentLinkedQueue<Runnable>()

    /** The newest request of each page view. Older ones are skipped. */
    private val latest = ConcurrentHashMap<Int, Int>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        assets = binding.flutterAssets
        pages = MushafPages(context)
        renderer = MushafPageRenderer(context)
        queue = Executors.newSingleThreadExecutor()
        // A picture has millions of bytes. They never pass through the main thread.
        channel = MethodChannel(
            binding.binaryMessenger, "mushaf_vector_view/render", StandardMethodCodec.INSTANCE,
            binding.binaryMessenger.makeBackgroundTaskQueue(),
        )
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        latest.clear()
        queue.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "render" -> {
                val view = call.argument<Int>("view")!!
                val revision = call.argument<Int>("revision")!!
                latest[view] = revision
                val first = call.argument<Boolean>("visible") ?: false
                (if (first) visible else nearby).add(Runnable {
                    val reply: () -> Unit = try {
                        if (latest[view] != revision) {
                            { result.success(null) }
                        } else {
                            val pixels = render(call)
                            if (pixels == null) {
                                { result.error("page_unavailable", "The page did not pass verification", null) }
                            } else {
                                { result.success(pixels) }
                            }
                        }
                    } catch (error: Throwable) {
                        // Includes OutOfMemoryError: a failed zoom must not close the app.
                        { result.error("render_failed", error.toString(), null) }
                    }
                    reply()
                })
                queue.execute { (visible.poll() ?: nearby.poll())?.run() }
            }
            "release" -> {
                latest.remove(call.arguments as Int)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun render(call: MethodCall): Map<String, Any>? {
        val asset = call.argument<String>("asset")!!
        val width = call.argument<Int>("width")!!
        val height = call.argument<Int>("height")!!
        require(width > 0 && height > 0 && width.toLong() * height <= MAX_PIXELS) { "Invalid size" }
        val requested = call.argument<String>("appearance") ?: "daytime"
        val strict = call.argument<Boolean>("strictRemoteFiles") ?: false
        val originalPath = call.argument<String>("localOriginalPath")
        val appearancePath = call.argument<String>("localAppearancePath")
        val page = asset.substringAfterLast('/').substringBeforeLast('.')

        val original = pages.original(page) {
            if (originalPath != null) File(originalPath).readBytes() else if (strict) null else bundled(asset)
        } ?: return null
        var shown = "daytime"
        var pdf = original
        if (requested != "daytime") {
            val changed = pages.appearance(page, requested, original) {
                if (strict) appearancePath?.let { File(it).readBytes() }
                else bundled(asset.removeSuffix(".aiz") + ".$requested.mud")
            }
            if (changed != null) {
                pdf = changed
                shown = requested
            } else if (strict) {
                return null
            }
        }
        val bounds = call.argument<List<Double>>("readingBounds")
            ?.takeIf { it.size == 4 && it.all(Double::isFinite) && it[2] > it[0] && it[3] > it[1] }
            ?.let { PdfRect(it[0], it[1], it[2] - it[0], it[3] - it[1]) }
        val lines = call.argument<List<List<Double>>>("lineCuts")?.takeIf { it.isNotEmpty() }
            ?.let { MushafLineSpread(it, call.argument<List<Double>>("frameSides")) }
        val colours = if (call.argument<Boolean>("tajweed") == true) tajweed(asset, page) else null
        val picture = renderer.render(pdf, page.toInt(), shown, bounds, width, height, lines, colours)
        val bitmap = picture.bitmap
        try {
            val buffer = ByteBuffer.allocate(bitmap.byteCount)
            bitmap.copyPixelsToBuffer(buffer)
            return mapOf(
                "pixels" to buffer.array(),
                "canvas" to listOf(picture.canvasWidth, picture.canvasHeight),
            )
        } finally {
            bitmap.recycle()
        }
    }

    /** The colours of the pages opened last. Used on the drawing thread only. */
    private val tajweedPages = LruCache<String, MushafTajweed>(8)

    private fun tajweed(asset: String, page: String): MushafTajweed? {
        tajweedPages.get(page)?.let { return it }
        val file = bundled(asset.replace("mushaf-vector/", "mushaf-tajweed/").removeSuffix(".aiz") + ".tjw")
        return file?.let(MushafTajweed::parse)?.also { tajweedPages.put(page, it) }
    }

    private fun bundled(asset: String): ByteArray? = try {
        context.assets.open(assets.getAssetFilePathByName(asset)).use { it.readBytes() }
    } catch (_: java.io.IOException) {
        null
    }

    private companion object {
        const val MAX_PIXELS = 12_000_000L
    }
}
