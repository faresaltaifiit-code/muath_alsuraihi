package com.faresaltaifi.mushaf_vector_view

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Rect
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Moves the lines of a page apart so that the text fills a tall screen.
 * Letters keep their size and shape. Same rule as lib/line_spread.dart.
 *
 * Each cut is a staircase of x, y pairs between two lines, in PDF points from
 * the top left of the page. No cut touches any ink except the upright sides of
 * the page frame, whose inner edges are in [frame]: left, then right.
 */
internal class MushafLineSpread(private val cuts: List<List<Double>>, private val frame: List<Double>?) {
    /** The free height, in PDF points, that is shared between the lines. */
    fun extra(height: Int, scale: Double, canvasHeight: Double): Double =
        max(0.0, min(height / scale - canvasHeight - 8, cuts.size * 10.0))

    private fun heightOf(cut: List<Double>, x: Double): Double {
        var y = cut[1]
        var i = 2
        while (i < cut.size && cut[i] <= x) {
            y = cut[i + 1]
            i += 2
        }
        return y
    }

    /** [page] holds the page drawn at `origin + point * scale`. */
    fun apply(
        page: Bitmap, paper: Int, originX: Double, originY: Double, scale: Double, extra: Double,
    ): Bitmap {
        val result = Bitmap.createBitmap(page.width, page.height, Bitmap.Config.ARGB_8888)
        result.eraseColor(paper)
        val canvas = Canvas(result)
        for (line in 0..cuts.size) {
            val above = cuts.getOrNull(line - 1)
            val below = cuts.getOrNull(line)
            val steps = sortedSetOf<Double>()
            for (cut in listOfNotNull(above, below)) for (i in 2 until cut.size step 2) steps.add(cut[i])
            val inner = steps.toList()
            val shift = (extra * (line.toDouble() / cuts.size - .5) * scale).roundToInt()
            for (i in 0..inner.size) {
                val x = if (i == 0) Double.NEGATIVE_INFINITY else inner[i - 1]
                val left = if (i == 0) 0 else (originX + x * scale).roundToInt()
                val right = if (i == inner.size) page.width else (originX + inner[i] * scale).roundToInt()
                val top = if (above == null) 0 else (originY + heightOf(above, x) * scale).roundToInt()
                val bottom = if (below == null) page.height else (originY + heightOf(below, x) * scale).roundToInt()
                val source = Rect(max(0, left), max(0, top), min(page.width, right), min(page.height, bottom))
                if (source.isEmpty) continue
                canvas.drawBitmap(page, source, Rect(source).apply { offset(0, shift) }, null)
            }
        }
        frame?.forEachIndexed { side, edge ->
            if (edge < 0) return@forEachIndexed
            val left = if (side == 0) 0 else (originX + (edge - .4) * scale).toInt().coerceIn(0, page.width)
            val right = if (side == 0) (originX + (edge + .4) * scale).toInt().coerceIn(0, page.width) else page.width
            if (right <= left) return@forEachIndexed
            for (line in cuts.indices) {
                // The row of pixels above the cut holds only the frame. It fills the gap.
                val y = (originY + heightOf(cuts[line], edge) * scale).roundToInt()
                if (y < 1 || y > page.height) continue
                val top = y + (extra * (line.toDouble() / cuts.size - .5) * scale).roundToInt()
                val bottom = y + (extra * ((line + 1.0) / cuts.size - .5) * scale).roundToInt()
                if (bottom > top) {
                    canvas.drawBitmap(page, Rect(left, y - 1, right, y), Rect(left, top, right, bottom), null)
                }
            }
        }
        return result
    }
}
