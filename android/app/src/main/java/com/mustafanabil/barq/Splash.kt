package com.mustafanabil.barq

import android.provider.Settings
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * The first second and a half: lightning strikes from the top edge, burns the bolt into the dark, and the
 * bolt opens like a window onto the app. A tap skips it. SplashView.swift is the same on the iPhone.
 */
@Composable
fun Splash(stopAt: Double?, done: () -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val calm = remember { stopAt == null && Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var time by remember { mutableDoubleStateOf(stopAt ?: 0.0) }
    if (stopAt == null) LaunchedEffect(Unit) {
        var last = 0L
        var struck = false
        while (time < if (calm) 0.9 else At.END) withFrameNanos { now ->
            // Only time that was really shown counts, so a slow start doesn't swallow the lightning.
            if (last != 0L) time += min(1 / 30.0, (now - last) / 1e9)
            last = now
            if (!struck && !calm && time >= At.STRIKE) {
                struck = true
                view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
            }
        }
        done()
    }
    Canvas(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClick = done)) {
        if (calm) quiet(time) else strike(time)
    }
}

/** Seconds. The strike lands, both halves of the outline meet, the bolt is full, the window opens. */
private object At {
    const val LEADER = 0.12
    const val STRIKE = 0.27
    const val TRACED = 0.70
    const val FULL = 0.86
    const val OPEN = 1.16
    const val END = 1.55
}

private val BOLT = floatArrayOf(13.5f, 2f, 4f, 13.5f, 10.5f, 13.5f, 9.5f, 22f, 20f, 9.5f, 13.4f, 9.5f)

private fun random(seed: Int): Double { val x = sin(seed * 91.7 + 3.1) * 24634.6345; return x - floor(x) }
private fun part(time: Double, from: Double, to: Double) = ((time - from) / (to - from)).coerceIn(0.0, 1.0)
private fun ease(t: Double) = t * t * (3 - 2 * t)

private fun DrawScope.box(): Rect {
    val side = min(size.width * 0.74f, 320.dp.toPx())
    return Rect(Offset(size.width / 2 - side / 2, size.height * 0.46f - side / 2), androidx.compose.ui.geometry.Size(side, side))
}

private fun corners(box: Rect) = List(6) { Offset(box.left + BOLT[it * 2] / 24 * box.width, box.top + BOLT[it * 2 + 1] / 24 * box.height) }

private fun shape(points: List<Offset>, into: Path = Path()): Path = into.apply {
    points.forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
    close()
}

private fun grown(points: List<Offset>, middle: Offset, scale: Float) = points.map { middle + (it - middle) * scale }

private fun DrawScope.quiet(time: Double) {
    val night = 1 - part(time, 0.65, 0.9).toFloat()
    drawRect(Color.Black.copy(alpha = night))
    drawPath(shape(corners(box())), Color.White.copy(alpha = night * part(time, 0.05, 0.3).toFloat()))
}

/** The first part of a line, and where it ends. */
private fun trimmed(points: List<Offset>, part: Double): List<Offset> {
    val lengths = points.zipWithNext { a, b -> (b - a).getDistance() }
    var left = lengths.sum() * part.toFloat()
    val out = mutableListOf(points[0])
    for ((i, length) in lengths.withIndex()) {
        if (left <= 0) break
        out += points[i] + (points[i + 1] - points[i]) * min(1f, left / length)
        left -= length
    }
    return out
}

private fun DrawScope.line(points: List<Offset>, width: Float, alpha: Double) {
    val path = Path().apply { points.forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) } }
    drawPath(path, Color.White.copy(alpha = alpha.toFloat().coerceIn(0f, 1f)), style = Stroke(width.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
}

/** Breaks a straight line in the middle, again and again. */
private fun jagged(a: Offset, b: Offset, steps: Int, sway: Double, seed: Int): List<Offset> {
    var points = listOf(a, b)
    var swing = sway * hypot(b.x - a.x, b.y - a.y)
    var n = seed
    repeat(steps) {
        val next = mutableListOf(points[0])
        for ((p, q) in points.zipWithNext()) {
            n++
            val length = max(1f, (q - p).getDistance())
            val off = ((random(n) - 0.5) * 2 * swing).toFloat()
            next += Offset((p.x + q.x) / 2 - (q.y - p.y) / length * off, (p.y + q.y) / 2 + (q.x - p.x) / length * off)
            next += q
        }
        points = next
        swing *= 0.52
    }
    return points
}

/** The main bolt first, then what splits off from it. */
private fun DrawScope.branches(tip: Offset): List<List<Offset>> {
    val main = jagged(Offset(size.width * 0.70f, -20.dp.toPx()), tip, 5, 0.17, 7)
    fun split(at: Int, across: Float, down: Float, seed: Int) = jagged(main[at], main[at] + Offset(size.width * across, tip.y * down), 4, 0.2, seed)
    return listOf(main, split(10, 0.27f, 0.42f, 23), split(16, -0.38f, 0.30f, 41), split(22, 0.20f, 0.34f, 59))
}

private fun DrawScope.strike(time: Double) {
    val box = box()
    val points = corners(box)
    val opening = part(time, At.OPEN, At.END)
    if (opening > 0) {
        // The bolt is a hole in the night. Slow at first, then very fast, until it is wider than the screen.
        val middle = Offset(box.left + box.width * 0.49f, box.top + box.height * 0.485f)
        val window = grown(points, middle, (1 + opening.pow(3) * 34).toFloat())
        val night = Path().apply { fillType = PathFillType.EvenOdd; addRect(Rect(Offset.Zero, size)) }
        drawPath(shape(window, night), Color.Black)
        drawPath(shape(window), Color.White.copy(alpha = (1 - ease(part(opening, 0.05, 0.6))).toFloat()))
        return
    }
    drawRect(Color.Black)

    // The lightning, from the top edge to the tip of the bolt.
    val reach = part(time, At.LEADER, At.STRIKE)
    val glow = 1 - part(time, At.STRIKE + 0.05, At.STRIKE + 0.42)
    if (reach > 0 && glow > 0) branches(points[0]).forEachIndexed { i, branch ->
        val flicker = if (time < At.STRIKE) 1.0 else 0.55 + 0.45 * abs(cos((time - At.STRIKE) * 46))
        val strength = glow * flicker * if (i == 0) 1.0 else 0.7
        // A branch starts when the main bolt gets to where it splits off.
        val drawn = trimmed(branch, if (i == 0) reach else part(reach, doubleArrayOf(0.31, 0.5, 0.69)[i - 1], 1.0))
        val width = if (i == 0) 1f else 0.5f
        line(drawn, 26 * width, 0.10 * strength)
        line(drawn, 12 * width, 0.22 * strength)
        line(drawn, 5 * width, 0.6 * strength)
        line(drawn, 2.2f * width, strength)
    }

    // It lands: light runs down both sides of the bolt and meets at the bottom.
    val trace = ease(part(time, At.STRIKE, At.TRACED))
    if (trace > 0) {
        val fill = ease(part(time, At.TRACED - 0.08, At.FULL))
        listOf(listOf(0, 1, 2, 3), listOf(0, 5, 4, 3)).forEachIndexed { i, order ->
            val drawn = trimmed(order.map { points[it] }, trace)
            line(drawn, 16f, 0.12 * (1 - fill * 0.9))
            line(drawn, 8f, 0.3 * (1 - fill * 0.9))
            line(drawn, 4f, 1 - fill * 0.9)
            if (trace < 1) sparks(drawn.last(), time, i * 40)
        }
        if (fill > 0) {
            val pop = 1 + 0.10 * sin(part(time, At.TRACED - 0.08, At.FULL + 0.12) * PI)
            drawPath(shape(grown(points, box.center, pop.toFloat())), Color.White.copy(alpha = fill.toFloat()))
        }
    }

    // Barq's dots fly out of the bolt when it is complete.
    val life = part(time, At.TRACED - 0.04, At.OPEN + 0.02)
    if (life > 0 && life < 1) for (n in 0 until 84) {
        val angle = n / 84.0 * 2 * PI + random(n) * 0.3
        val speed = 0.55 + random(n + 300) * 0.9
        val far = box.width * (0.22 + random(n + 900) * 0.16 + (1 - (1 - life).pow(3)) * 0.5 * speed)
        drawCircle(Color.White, ((1.6 + random(n + 600) * 3.4) * (1 - life)).toFloat().dp.toPx(), box.center + Offset((cos(angle) * far).toFloat(), (sin(angle) * far).toFloat()))
    }

    // One flash, at the moment it lands.
    val flash = if (time < At.STRIKE) 0.0 else (1 - part(time, At.STRIKE, At.STRIKE + 0.2)).pow(2) * 0.85
    if (flash > 0) drawRect(Color.White.copy(alpha = flash.toFloat()))
}

private fun DrawScope.sparks(head: Offset, time: Double, seed: Int) {
    drawCircle(Color.White, 6.dp.toPx(), head)
    for (n in 0 until 9) {
        val life = (time * 5 + random(n + seed)) % 1
        val angle = random(n + seed + 100) * 2 * PI
        val far = 8 + 34 * life
        drawCircle(Color.White, (2.6 * (1 - life)).toFloat().dp.toPx(), head + Offset((cos(angle) * far).toFloat().dp.toPx(), (sin(angle) * far + 14 * life * life).toFloat().dp.toPx()))
    }
}
