package com.faresaltaifi.mushaf_vector_view

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import java.nio.ByteBuffer
import java.util.zip.Inflater

/**
 * The letters of one page that have a tajweed colour. Only the ink already
 * printed on the page changes its colour: nothing is added to the page.
 */
internal class MushafTajweed private constructor(private val groups: List<Pair<Int, Path>>) {
    /** A point of the page is drawn at `origin + point * scale`. */
    fun draw(page: Bitmap, originX: Double, originY: Double, scale: Double, dark: Boolean) {
        val canvas = Canvas(page)
        canvas.concat(Matrix().apply {
            setScale(scale.toFloat(), scale.toFloat())
            postTranslate(originX.toFloat(), originY.toFloat())
        })
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL_AND_STROKE
            strokeWidth = .3f
            strokeJoin = Paint.Join.ROUND
            // Dark ink takes the colour and light paper does not, or the reverse.
            xfermode = PorterDuffXfermode(if (dark) PorterDuff.Mode.DARKEN else PorterDuff.Mode.LIGHTEN)
        }
        for ((colour, path) in groups) {
            paint.color = (if (dark) ON_DARK else ON_LIGHT)[colour]
            canvas.drawPath(path, paint)
        }
    }

    companion object {
        /** Same order as tooling/mushaf_lines/export.py. */
        private val ON_LIGHT = intArrayOf(
            Color.rgb(163, 165, 165), Color.rgb(206, 158, 0), Color.rgb(255, 123, 0), Color.rgb(244, 0, 0),
            Color.rgb(181, 0, 0), Color.rgb(9, 176, 0), Color.rgb(47, 173, 255), Color.rgb(63, 72, 230),
        )
        private val ON_DARK = intArrayOf(
            Color.rgb(124, 138, 132), Color.rgb(232, 190, 60), Color.rgb(255, 152, 66), Color.rgb(255, 106, 96),
            Color.rgb(226, 62, 74), Color.rgb(72, 207, 92), Color.rgb(96, 198, 255), Color.rgb(132, 142, 255),
        )

        /** Null when the file is not complete. The page then stays black. */
        fun parse(file: ByteArray): MushafTajweed? = try {
            val data = inflate(file)
            require(String(data, 0, 4, Charsets.US_ASCII) == "TJW1")
            var position = 5
            fun unsigned(): Int {
                var value = 0
                var shift = 0
                while (true) {
                    val byte = data[position++].toInt() and 0xff
                    value = value or ((byte and 127) shl shift)
                    if (byte < 128) return value
                    shift += 7
                }
            }
            fun signed(): Int = unsigned().let { if (it and 1 == 0) it shr 1 else -((it + 1) shr 1) }
            // The file counts in steps of 1/25 of a PDF point.
            val unit = Matrix().apply { setScale(.04f, .04f) }
            val groups = List(data[4].toInt()) {
                val colour = data[position++].toInt()
                require(colour in ON_LIGHT.indices)
                val path = Path()
                var x = 0
                var y = 0
                repeat(unsigned()) {
                    x += signed()
                    y += signed()
                    path.moveTo(x.toFloat(), y.toFloat())
                    repeat(unsigned()) {
                        val cx = x + signed()
                        val cy = y + signed()
                        x = cx + signed()
                        y = cy + signed()
                        path.quadTo(cx.toFloat(), cy.toFloat(), x.toFloat(), y.toFloat())
                    }
                    path.close()
                }
                path.transform(unit)
                colour to path
            }
            require(position == data.size)
            MushafTajweed(groups)
        } catch (_: Exception) {
            null
        }

        private fun inflate(file: ByteArray): ByteArray {
            val size = ByteBuffer.wrap(file).int
            require(size in 6..4 * 1024 * 1024)
            val inflater = Inflater()
            try {
                inflater.setInput(file, 4, file.size - 4)
                val result = ByteArray(size)
                var length = 0
                while (length < size) {
                    val read = inflater.inflate(result, length, size - length)
                    require(read > 0)
                    length += read
                }
                return result
            } finally {
                inflater.end()
            }
        }
    }
}
