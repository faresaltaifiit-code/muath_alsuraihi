package com.faresaltaifi.mushaf_vector_view

import android.content.Context
import android.util.LruCache
import java.io.ByteArrayOutputStream
import java.security.MessageDigest
import java.util.zip.DataFormatException
import java.util.zip.Inflater

/**
 * Verifies the exact original page bytes and rebuilds the bundled appearances.
 * Same rules as MushafEmeraldDelta.swift: any mismatch yields no page at all.
 */
internal class MushafPages(private val context: Context) {
    private class Original(val size: Int, val hash: String)

    private val originals: Map<String, Original> by lazy {
        table(R.raw.mushaf_originals).associate { it[0] to Original(it[1].toInt(), it[2]) }
    }
    private val appearances: Map<String, String> by lazy {
        table(R.raw.mushaf_appearances).associate { it[0] to it[1] }
    }
    private val cache = object : LruCache<String, ByteArray>(10 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ByteArray) = value.size
    }

    private fun table(id: Int): List<List<String>> =
        context.resources.openRawResource(id).bufferedReader().useLines { lines ->
            lines.filter { it.isNotBlank() }.map { it.trim().split(' ') }.toList()
        }

    fun original(page: String, read: () -> ByteArray?): ByteArray? {
        cache.get(page)?.let { return it }
        val info = originals[page] ?: return null
        val compressed = read() ?: return null
        if (compressed.isEmpty() || compressed.size > LIMIT || info.size !in 1..LIMIT) return null
        val decoded = inflate(compressed, 0, info.size) ?: return null
        if (hex(sha256(decoded)) != info.hash) return null
        cache.put(page, decoded)
        return decoded
    }

    fun appearance(page: String, appearance: String, base: ByteArray, read: () -> ByteArray?): ByteArray? {
        val key = "$appearance-$page"
        val expected = appearances[key] ?: return null
        cache.get(key)?.let { return it }
        val delta = read() ?: return null
        if (delta.size < 76 || String(delta, 0, 4, Charsets.US_ASCII) != "MUD1") return null
        val outputSize = number(delta, 4)
        val patchSize = number(delta, 8)
        if (outputSize !in 1..LIMIT || patchSize !in 1..(1024 * 1024)) return null
        if (!sha256(base).contentEquals(delta.copyOfRange(12, 44))) return null
        if (hex(delta.copyOfRange(44, 76)) != expected) return null
        val patch = inflate(delta, 76, patchSize) ?: return null

        val output = ByteArrayOutputStream(outputSize)
        var position = 0
        while (position < patch.size) {
            when (patch[position++].toInt()) {
                0 -> {
                    if (position > patch.size - 8) return null
                    val offset = number(patch, position)
                    val length = number(patch, position + 4)
                    position += 8
                    if (offset < 0 || length <= 0 || offset > base.size || length > base.size - offset ||
                        length > outputSize - output.size()) return null
                    output.write(base, offset, length)
                }
                1 -> {
                    if (position > patch.size - 4) return null
                    val length = number(patch, position)
                    position += 4
                    if (length <= 0 || length > patch.size - position ||
                        length > outputSize - output.size()) return null
                    output.write(patch, position, length)
                    position += length
                }
                else -> return null
            }
        }
        val result = output.toByteArray()
        if (result.size != outputSize || hex(sha256(result)) != expected) return null
        cache.put(key, result)
        return result
    }

    /** Unsigned values above Int range come out negative and fail the range checks. */
    private fun number(data: ByteArray, offset: Int): Int =
        (0 until 4).fold(0) { value, i -> (value shl 8) or (data[offset + i].toInt() and 0xff) }

    private fun inflate(source: ByteArray, offset: Int, size: Int): ByteArray? {
        val inflater = Inflater()
        return try {
            inflater.setInput(source, offset, source.size - offset)
            val result = ByteArray(size)
            var length = 0
            while (length < size) {
                val read = inflater.inflate(result, length, size - length)
                if (read == 0) return null
                length += read
            }
            // The stream must end exactly here.
            if (!inflater.finished() && inflater.inflate(ByteArray(1)) != 0) return null
            if (inflater.finished()) result else null
        } catch (_: DataFormatException) {
            null
        } finally {
            inflater.end()
        }
    }

    private fun sha256(data: ByteArray) = MessageDigest.getInstance("SHA-256").digest(data)
    private fun hex(data: ByteArray) = data.joinToString("") { "%02x".format(it) }

    private companion object {
        const val LIMIT = 4 * 1024 * 1024
    }
}
