package com.mustafanabil.barq

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.net.Uri
import android.util.Base64
import android.util.Size
import androidx.compose.ui.graphics.asImageBitmap
import java.io.ByteArrayOutputStream
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The picture that crosses from one phone to the other while files are being sent: the first photo of
 * the batch, or a page when there are no photos. It also comes as dots. The iPhone has the same class.
 */
class Poster(val bitmap: Bitmap) {
    val image = bitmap.asImageBitmap()
    val count = COLUMNS * ROWS
    /** Inside the picture, 0 to 1. */
    val x = FloatArray(count)
    val y = FloatArray(count)
    val light = FloatArray(count)
    val fromMiddle = FloatArray(count)
    val a = FloatArray(count)
    val b = FloatArray(count)
    val color = IntArray(count)
    /** The order in which dots leave the sender (top ones first) and land on the receiver (bottom ones first). */
    val leaving: IntArray
    val landing: IntArray

    init {
        val small = Bitmap.createScaledBitmap(bitmap, COLUMNS * 3, ROWS * 3, true).let { Bitmap.createScaledBitmap(it, COLUMNS, ROWS, true) }
        small.getPixels(color, 0, COLUMNS, 0, 0, COLUMNS, ROWS)
        var low = 1f
        var high = 0f
        for (n in 0 until count) {
            val row = n / COLUMNS
            x[n] = (n % COLUMNS + if (row % 2 == 0) 0.25f else 0.75f) / COLUMNS
            y[n] = (row + 0.5f) / ROWS
            color[n] = color[n] or 0xFF000000.toInt()
            light[n] = (Color.red(color[n]) * 0.3f + Color.green(color[n]) * 0.59f + Color.blue(color[n]) * 0.11f) / 255f
            low = minOf(low, light[n])
            high = maxOf(high, light[n])
            fromMiddle[n] = sqrt((x[n] - 0.5f) * (x[n] - 0.5f) + (y[n] - 0.5f) * (y[n] - 0.5f) * 1.5625f)
            a[n] = random(n)
            b[n] = random(n + 5000)
        }
        // Use the whole range, so pale and dark pictures are as clear as the rest.
        if (high - low > 0.02f) for (n in 0 until count) light[n] = (light[n] - low) / (high - low)
        leaving = (0 until count).sortedBy { y[it] + a[it] * 0.16f }.toIntArray()
        landing = (0 until count).sortedBy { -y[it] - b[it] * 0.16f }.toIntArray()
    }

    /** Small enough to travel with the question: about 50 KB. */
    fun encoded(): String {
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 70, out)
        return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }

    companion object {
        const val COLUMNS = 36
        const val ROWS = 45
        const val WIDTH = 480
        const val HEIGHT = 600

        private fun random(seed: Int): Float {
            val v = sin(seed * 127.1 + 11.7) * 43758.5453
            return (v - floor(v)).toFloat()
        }

        /** `names` go with `uris`. */
        fun make(context: Context, uris: List<Uri>, names: List<String>): Poster {
            val resolver = context.contentResolver
            for (uri in uris.take(20)) {
                val type = resolver.getType(uri).orEmpty()
                try {
                    // Android usually has a small copy at hand, which is much faster than opening the photo.
                    if (type.startsWith("image/") || type.startsWith("video/")) return Poster(cover(resolver.loadThumbnail(uri, Size(960, 960), null)))
                } catch (_: Exception) {
                    if (!type.startsWith("image/")) break
                    try {
                        return Poster(cover(decode(ImageDecoder.createSource(resolver, uri))))
                    } catch (_: Exception) {
                        break
                    }
                }
            }
            return page(names.firstOrNull().orEmpty())
        }

        private fun decode(source: ImageDecoder.Source): Bitmap = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            val scale = max(WIDTH.toFloat() / info.size.width, HEIGHT.toFloat() / info.size.height)
            if (scale < 1) decoder.setTargetSize(max(1, (info.size.width * scale).toInt()), max(1, (info.size.height * scale).toInt()))
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }

        /** The picture that came with the files. It is somebody else's data, so odd ones are refused. */
        fun received(text: String, firstFile: String): Poster {
            if (text.isNotEmpty() && text.length < 1_500_000) {
                try {
                    val data = Base64.decode(text, Base64.DEFAULT)
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
                    if (bounds.outWidth in 1..2000 && bounds.outHeight in 1..2000) {
                        BitmapFactory.decodeByteArray(data, 0, data.size)?.let { return Poster(cover(it)) }
                    }
                } catch (_: IllegalArgumentException) { }
            }
            return page(firstFile)
        }

        private inline fun draw(actions: (Canvas) -> Unit): Bitmap =
            Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888).also { actions(Canvas(it)) }

        private fun cover(picture: Bitmap): Bitmap = draw { canvas ->
            val scale = max(WIDTH.toFloat() / picture.width, HEIGHT.toFloat() / picture.height)
            val (w, h) = picture.width * scale to picture.height * scale
            canvas.drawBitmap(picture, null, RectF((WIDTH - w) / 2, (HEIGHT - h) / 2, (WIDTH + w) / 2, (HEIGHT + h) / 2), Paint(Paint.FILTER_BITMAP_FLAG))
        }

        /** A sheet of paper with the kind of file on it. */
        fun page(name: String): Poster = Poster(draw { canvas ->
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            canvas.drawColor(Color.rgb(140, 140, 140))
            fun shape(color: Int, vararg points: Float) {
                val path = Path()
                path.moveTo(points[0], points[1])
                for (i in 2 until points.size step 2) path.lineTo(points[i], points[i + 1])
                path.close()
                paint.color = color
                canvas.drawPath(path, paint)
            }
            shape(Color.WHITE, 80f, 58f, 310f, 58f, 400f, 148f, 400f, 542f, 80f, 542f)
            shape(Color.rgb(201, 201, 201), 310f, 58f, 400f, 148f, 310f, 148f)
            paint.color = Color.BLACK
            floatArrayOf(236f, 208f, 236f, 175f, 236f).forEachIndexed { i, width -> canvas.drawRect(122f, 200f + i * 38, 122f + width, 214f + i * 38, paint) }
            paint.textSize = 74f
            paint.typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            canvas.drawText(name.substringAfterLast('.', "").uppercase().take(5), 118f, 486f, paint)
        })
    }
}
