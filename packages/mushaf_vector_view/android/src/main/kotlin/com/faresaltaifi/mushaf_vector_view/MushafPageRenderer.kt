package com.faresaltaifi.mushaf_vector_view

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.File
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/** A rectangle in PDF space: the origin is the bottom left corner. */
internal class PdfRect(val x: Double, val y: Double, val width: Double, val height: Double) {
    val maxX get() = x + width
    val maxY get() = y + height
    val isEmpty get() = !(width > 0 && height > 0)

    fun intersection(other: PdfRect): PdfRect {
        val left = max(x, other.x)
        val bottom = max(y, other.y)
        return PdfRect(left, bottom, min(maxX, other.maxX) - left, min(maxY, other.maxY) - bottom)
    }
}

/** A drawn page, and the size in PDF units that was fitted inside it. */
internal class Picture(val bitmap: Bitmap, val canvasWidth: Double, val canvasHeight: Double)

/** Draws one page with the same geometry as PDFDrawingView on iOS. */
internal class MushafPageRenderer(private val context: Context) {
    private fun box(text: String, name: String): PdfRect? {
        val values = Regex("/$name\\s*\\[([^\\]]+)\\]").find(text)?.groupValues?.get(1)
            ?.trim()?.split(Regex("\\s+"))?.mapNotNull { it.toDoubleOrNull() } ?: return null
        if (values.size != 4) return null
        return PdfRect(values[0], values[1], values[2] - values[0], values[3] - values[1])
    }

    fun render(
        pdf: ByteArray, page: Int, appearance: String, reading: PdfRect?, width: Int, height: Int,
        lines: MushafLineSpread?, tajweed: MushafTajweed?,
    ): Picture {
        val text = String(pdf, Charsets.ISO_8859_1)
        val media = requireNotNull(box(text, "MediaBox")) { "No MediaBox" }
        val crop = box(text, "CropBox")?.intersection(media) ?: media
        val art = box(text, "ArtBox") ?: media

        // PdfRenderer needs a real file. It stays readable after its name is removed.
        val file = File.createTempFile("mushaf", ".pdf", context.cacheDir)
        val descriptor = try {
            file.writeBytes(pdf)
            ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        } finally {
            file.delete()
        }
        PdfRenderer(descriptor).use { renderer ->
            check(renderer.pageCount == 1) { "Unexpected page count" }
            renderer.openPage(0).use { source ->
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                // The source has transparent areas. Fill the page for the appearance shown.
                bitmap.eraseColor(background(appearance))
                fun piece(rect: PdfRect, left: Double, top: Double, scale: Double) {
                    if (rect.isEmpty || !(scale > 0)) return
                    val matrix = Matrix().apply {
                        setTranslate((crop.x - rect.x).toFloat(), (rect.maxY - crop.maxY).toFloat())
                        postScale(scale.toFloat(), scale.toFloat())
                        postTranslate(left.toFloat(), top.toFloat())
                    }
                    val clip = Rect(
                        max(0, floor(left).toInt()), max(0, floor(top).toInt()),
                        min(width, ceil(left + rect.width * scale).toInt()),
                        min(height, ceil(top + rect.height * scale).toInt()),
                    )
                    if (!clip.isEmpty) source.render(bitmap, clip, matrix, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                }

                /** The top left corner of the PDF page is at [originX], [originY]. */
                fun finish(
                    drawn: Bitmap, canvasWidth: Double, canvasHeight: Double, scale: Double,
                    originX: Double, originY: Double,
                ): Picture {
                    tajweed?.draw(drawn, originX, originY, scale, appearance == "emerald" || appearance == "black")
                    val spread = if (reading == null) null else lines
                    val extra = spread?.extra(height, scale, canvasHeight) ?: 0.0
                    if (spread == null || extra <= 0) return Picture(drawn, canvasWidth, canvasHeight)
                    val moved = spread.apply(drawn, background(appearance), originX, originY, scale, extra)
                    drawn.recycle()
                    return Picture(moved, canvasWidth, canvasHeight)
                }

                val full = PdfRect(art.x - 2, art.y - 2, art.width + 4, art.height + 4).intersection(media)
                val rect = reading?.intersection(full)?.takeUnless { it.isEmpty } ?: full
                var canvasWidth = rect.width
                var canvasHeight = rect.height
                if (reading == null && page > 2) {
                    canvasWidth = max(canvasWidth, 340.0)
                    canvasHeight = max(canvasHeight, 493.0)
                }
                val scale = min(width / canvasWidth, height / canvasHeight)
                val left = (width - rect.width * scale) / 2
                val top = (height - rect.height * scale) / 2
                piece(rect, left, top, scale)
                if (reading != null && page <= 2) surround(bitmap, left, top, rect.width * scale, rect.height * scale, scale)
                return finish(
                    bitmap, canvasWidth, canvasHeight, scale,
                    (width - rect.width * scale) / 2 - rect.x * scale,
                    (height - rect.height * scale) / 2 - (media.maxY - rect.maxY) * scale,
                )
            }
        }
    }

    /**
     * The two opening pages are a title and a circle on a coloured panel. Its
     * colour, taken from the page itself, goes on to the edges of the view.
     */
    private fun surround(bitmap: Bitmap, left: Double, top: Double, width: Double, height: Double, scale: Double) {
        val edge = 2 * scale
        val panel = Rect(
            ceil(left + edge).toInt(), ceil(top + edge).toInt(),
            floor(left + width - edge).toInt(), floor(top + height - edge).toInt(),
        )
        if (panel.isEmpty || !panel.intersect(0, 0, bitmap.width, bitmap.height)) return
        val paint = Paint().apply { color = bitmap.getPixel(panel.left, panel.top) }
        val canvas = Canvas(bitmap)
        val right = bitmap.width.toFloat()
        val bottom = bitmap.height.toFloat()
        canvas.drawRect(0f, 0f, right, panel.top.toFloat(), paint)
        canvas.drawRect(0f, panel.bottom.toFloat(), right, bottom, paint)
        canvas.drawRect(0f, 0f, panel.left.toFloat(), bottom, paint)
        canvas.drawRect(panel.right.toFloat(), 0f, right, bottom, paint)
    }

    private fun background(appearance: String) = when (appearance) {
        "emerald" -> Color.rgb(13, 33, 26)
        "black" -> Color.rgb(8, 8, 8)
        "white" -> Color.WHITE
        "ivory" -> Color.rgb(229, 211, 175)
        else -> Color.rgb(242, 237, 225)
    }
}
