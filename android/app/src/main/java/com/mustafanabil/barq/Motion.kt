package com.mustafanabil.barq

import android.graphics.Paint
import android.os.Build
import android.provider.Settings
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * A transfer you can see: the picture falls apart into dots, the dots run to the other phone in the
 * shape of a bolt, and they become the picture again over there. Dots move exactly as fast as the
 * files do. DotStage.swift and TransferMotion.swift are the same thing on the iPhone.
 */
class Motion {
    var percent by mutableIntStateOf(0)
        private set
    /** The last dot is home: time for the colours, or for the check mark on the sender. */
    var revealed by mutableStateOf(false)
        private set
    var flash by mutableStateOf(false)
        private set
    /** Changes with every step, so the drawing follows. */
    var frame by mutableLongStateOf(0L)
        private set

    /** Where the picture should sit (left, top, width, height), decided by the layout. */
    val place = FloatArray(4)
    private val now = FloatArray(4)
    private var placed = false

    private var poster: Poster? = null
    private var launch = FloatArray(0)
    private var clock = 0.0             // stands still while the link is down
    private var real = 0.0
    private var runningSince = -1.0
    private var struckAt = -1.0
    private var shown = 0.0             // the part of the batch that has left (or arrived) on screen
    private var launched = 0
    private var lastLaunch = 0.0
    private var finishedAt = -1.0
    private var held = 0.0
    private var waiting = 1f

    val over: Boolean get() = finishedAt >= 0 && clock - finishedAt > 1.3

    private fun load(new: Poster, sending: Boolean) {
        poster = new
        launch = FloatArray(new.count) { NEVER }
        launched = 0
        // The picture came after the first dots should have left: those are gone already.
        release(shown, sending) { clock - 10 }
    }

    private inline fun release(upTo: Double, sending: Boolean, at: () -> Double) {
        val p = poster ?: return
        val order = if (sending) p.leaving else p.landing
        val count = min(order.size, (upTo * order.size).toInt())
        if (count <= launched) return
        for (i in launched until count) launch[order[i]] = at().toFloat()
        launched = count
        lastLaunch = clock
    }

    /** Shows how things stand without playing what was missed. */
    fun catchUp(goal: Double, sending: Boolean) {
        shown = goal.coerceIn(0.0, 1.0)
        runningSince = clock - HEAD_START
        release(shown, sending) { clock - 10 }
        lastLaunch = clock - 10
        percent = (shown * 100).toInt()
    }

    fun step(dt: Double, goal: Double, picture: Poster?, sending: Boolean, running: Boolean, done: Boolean, hold: Boolean, calm: Boolean) {
        if (picture != null && picture !== poster) load(picture, sending)
        real += dt
        held += ((if (hold) 1.0 else 0.0) - held) * (1 - exp(-8 * dt))
        if (!hold) clock += dt
        waiting = if (running || calm) 0f else 1f
        if (place[2] > 0) {
            val k = if (placed) (1 - exp(-12 * dt)).toFloat() else 1f
            for (i in 0..3) now[i] += (place[i] - now[i]) * k
            placed = true
        }
        if (running && runningSince < 0) {
            runningSince = clock
            if (!calm) struckAt = real
        }
        flash = struckAt >= 0 && real - struckAt > 0.03 && real - struckAt < 0.19
        frame++
        if (runningSince < 0 || hold || clock - runningSince < (if (calm) 0.0 else HEAD_START)) return

        val left = max(0.0, goal - shown)
        // Follows the real number closely, but never faster than the eye can.
        if (left > 0) shown = min(goal, shown + min(max(left * (1 - exp(-6 * dt)), dt * 0.12), dt / QUICKEST))
        if (goal >= 1 && shown > 0.999) shown = 1.0
        release(shown, sending) { clock - Math.random() * dt }
        val p = (shown * 100).toInt()
        if (p != percent) percent = p
        if (done && finishedAt < 0 && shown >= 1 && (poster == null || clock - lastLaunch >= FLIGHT)) {
            finishedAt = clock
            revealed = true
        }
    }

    /** Dots of about the same size are drawn together, which is much cheaper than one by one. */
    private class Batch {
        private val points = Array(LEVELS) { FloatArray(256) }
        private val used = IntArray(LEVELS)
        private var largest = 1f

        fun start(largest: Float) {
            this.largest = largest
            used.fill(0)
        }

        fun add(x: Float, y: Float, radius: Float) {
            if (radius <= 0f) return
            val level = (radius / largest * LEVELS).toInt().coerceIn(0, LEVELS - 1)
            if (used[level] + 2 > points[level].size) points[level] = points[level].copyOf(points[level].size * 2)
            points[level][used[level]++] = x
            points[level][used[level]++] = y
        }

        fun draw(canvas: android.graphics.Canvas, paint: Paint) {
            for (level in 0 until LEVELS) {
                if (used[level] == 0) continue
                paint.strokeWidth = (level + 0.5f) / LEVELS * largest * 2
                canvas.drawPoints(points[level], 0, used[level], paint)
            }
        }
    }

    private val still = Batch()
    private val air = Batch()
    private val ghosts = Batch()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeCap = Paint.Cap.ROUND; style = Paint.Style.STROKE }
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)

    fun draw(scope: DrawScope, colors: Colors, sending: Boolean, calm: Boolean, showPicture: Boolean) {
        // Read so that every step draws again.
        if (frame < 0 || !placed) return
        scope.dots(colors, sending, calm, showPicture)
    }

    private fun DrawScope.dots(colors: Colors, sending: Boolean, calm: Boolean, showPicture: Boolean) {
        val p = poster
        val zoom = size.width / 390f
        val dark = colors.page == Color.Black
        val (left, top, wide, high) = now
        val cell = wide / Poster.COLUMNS
        val middle = size.width / 2
        val sinceEnd = if (finishedAt < 0) -1.0 else clock - finishedAt
        val canvas = drawContext.canvas.nativeCanvas
        val full = part(sinceEnd, 0.5, 1.0)

        if (p != null && !(sinceEnd > 0 && full >= 1f && !sending && showPicture)) {
            val largest = max(cell * 0.62f * 1.2f, 4.2f * zoom)
            still.start(largest); air.start(largest); ghosts.start(largest)
            val ghostAlpha = if (sinceEnd < 0) 1f else 1f - part(sinceEnd, 0.0, 0.35)
            for (n in 0 until p.count) {
                val hx = left + p.x[n] * wide
                val hy = top + p.y[n] * high
                val home = max(0.7f * zoom, sqrt(if (dark) p.light[n] else 1 - p.light[n]) * cell * 0.62f)
                val speck = (1.5f + p.b[n] * 2.6f) * zoom
                val k = ((clock - launch[n]) / FLIGHT).toFloat()
                if (if (sending) k > 0 else k < 1) ghosts.add(hx, hy, 0.9f * zoom)
                when {
                    calm -> still.add(hx, hy, home * if (sending) 1 - ease(k) else ease(k))
                    k <= 0 -> if (sending) still.add(hx, hy, home * (1 + 0.17f * waiting * sin(2 * PI.toFloat() * (real * 0.55 + p.y[n] * 1.1).toFloat())))
                    k >= 1 -> if (!sending) {
                        if (sinceEnd < 0) still.add(hx, hy, home) else {
                            val spread = ease((sinceEnd / 0.95 * 2).toFloat() - p.fromMiddle[n] * 1.35f)
                            fill.color = mix(colors.ink.toArgb(), p.color[n], min(1f, spread * 4))
                            fill.alpha = ((1 - part(sinceEnd, 0.75, 1.15)) * 255).roundToInt()
                            canvas.drawCircle(hx, hy, home + (cell * 0.8f - home) * spread, fill)
                        }
                    }
                    else -> {
                        val above = -14f * zoom
                        val y = if (sending) lerp(hy, above, k * k) else lerp(above, hy, 1 - (1 - k).pow(3))
                        val path = middle + bolt(y, top) * zoom + (p.a[n] - 0.5f) * lerp(20f, 54f, (y / top).coerceIn(0f, 1f)) * zoom
                        val x = if (sending) lerp(hx, path, ease(k * 1.7f)) else lerp(path, hx, ease((k - 0.25f) / 0.75f))
                        val drift = held.toFloat() * zoom
                        air.add(x + sin(real * 2.1 + p.b[n] * 40).toFloat() * 5 * drift, y + cos(real * 1.7 + p.b[n] * 31).toFloat() * 4 * drift,
                            if (sending) lerp(home, speck, ease(k)) else lerp(speck, home, ease(k)))
                    }
                }
            }
            paint.color = colors.ink.toArgb()
            paint.alpha = (255 * 0.22f * ghostAlpha).roundToInt()
            ghosts.draw(canvas, paint)
            paint.alpha = 255
            still.draw(canvas, paint)
            paint.alpha = (255 * (1 - 0.45 * held)).roundToInt()
            air.draw(canvas, paint)
        }

        if (sinceEnd >= 0 && !calm) {
            val out = part(sinceEnd, 0.0, 0.8)
            if (out < 1) drawCircle(colors.ink.copy(alpha = 1 - out), (60 + (1 - (1 - out).pow(3)) * 250) * zoom, Offset(middle, top + high / 2), style = Stroke((1 + 4 * (1 - out)) * zoom))
        }
        if (sinceEnd >= 0 && sending) check(colors, Offset(middle, top + high / 2), min(74 * zoom, high * 0.3f), if (calm) 9.0 else sinceEnd)
        if (p != null && !sending && full > 0 && showPicture) {
            val corners = Path().apply { addRoundRect(RoundRect(left, top, left + wide, top + high, CornerRadius(26 * zoom))) }
            clipPath(corners) {
                drawImage(p.bitmap.asImageBitmap(), dstOffset = IntOffset(left.roundToInt(), top.roundToInt()), dstSize = IntSize(wide.roundToInt(), high.roundToInt()), alpha = full)
            }
        }
        if (struckAt >= 0 && real - struckAt < 0.42) strike(colors, sending, real - struckAt, top, zoom)
    }

    private fun DrawScope.check(colors: Colors, at: Offset, size: Float, time: Double) {
        val radius = size * spring(part(time, 0.0, 0.9))
        drawCircle(colors.ink, radius, at)
        val drawn = part(time, 0.25, 0.55)
        if (drawn <= 0) return
        val a = at + Offset(-0.40f, 0.04f) * size
        val b = at + Offset(-0.12f, 0.32f) * size
        val c = at + Offset(0.43f, -0.29f) * size
        val tick = Path().apply {
            moveTo(a.x, a.y)
            val first = min(1f, drawn * 2.4f)
            lineTo(lerp(a.x, b.x, first), lerp(a.y, b.y, first))
            val second = ((drawn * 2.4f - 1) / 1.4f).coerceIn(0f, 1f)
            if (second > 0) lineTo(lerp(b.x, c.x, second), lerp(b.y, c.y, second))
        }
        drawPath(tick, colors.page, style = Stroke(size * 0.19f, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }

    /** The bolt between the picture and the top edge. */
    private fun DrawScope.strike(colors: Colors, sending: Boolean, time: Double, far: Float, zoom: Float) {
        val grow = if (sending) part(time, 0.0, 0.09) else part(time, 0.05, 0.16)
        val path = Path()
        for (i in 0..3) {
            val x = size.width / 2 + (BOLT_X[i] + HALF[i]) * zoom
            if (i == 0) path.moveTo(x, 0f) else path.lineTo(x, BOLT_Y[i] * far)
        }
        for (i in 3 downTo 0) path.lineTo(size.width / 2 + (BOLT_X[i] - HALF[i]) * zoom, BOLT_Y[i] * far)
        path.close()
        clipRect(0f, if (sending) far * (1 - grow) else 0f, size.width, if (sending) far else far * grow) {
            drawPath(path, colors.ink, alpha = 1 - part(time, 0.2, 0.42))
        }
    }

    companion object {
        /** Between the strike and the first dot. */
        private const val HEAD_START = 0.3
        private const val FLIGHT = 0.475
        /** Even the smallest file takes this long to cross on screen. The file itself never waits for it. */
        private const val QUICKEST = 0.7
        private const val NEVER = 1e9f
        private const val LEVELS = 20
        private val BOLT_Y = floatArrayOf(0f, 0.44f, 0.5f, 1f)
        private val BOLT_X = floatArrayOf(0f, -20f, 24f, -32f)
        private val HALF = floatArrayOf(17f, 15f, 15f, 1f)

        /** Debug only: stop this many seconds after the start, for screenshots. */
        var stopAt: Double? = null

        private fun lerp(a: Float, b: Float, t: Float) = a + (b - a) * t
        private fun ease(t: Float): Float { val v = t.coerceIn(0f, 1f); return v * v * (3 - 2 * v) }
        private fun part(t: Double, from: Double, to: Double) = ((t - from) / (to - from)).coerceIn(0.0, 1.0).toFloat()
        private fun spring(t: Float) = if (t <= 0) 0f else if (t >= 1) 1f else 1 - cos(t * PI.toFloat() * 2.6f) * exp(-5.2f * t)

        private fun bolt(y: Float, top: Float): Float {
            val v = (y / top).coerceIn(0f, 1f)
            for (i in 1..3) if (v <= BOLT_Y[i]) return lerp(BOLT_X[i - 1], BOLT_X[i], (v - BOLT_Y[i - 1]) / (BOLT_Y[i] - BOLT_Y[i - 1]))
            return BOLT_X[3]
        }

        private fun mix(a: Int, b: Int, t: Float): Int {
            fun part(shift: Int) = lerp((a shr shift and 255).toFloat(), (b shr shift and 255).toFloat(), t).roundToInt() shl shift
            return 0xFF000000.toInt() or part(16) or part(8) or part(0)
        }
    }
}

/** The transfer screen: the moving picture, words under it, buttons at the bottom. */
@Composable
fun MotionPage(t: Transfer, model: BarqModel, words: @Composable (Motion) -> Unit, buttons: @Composable ColumnScope.() -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val motion = remember { Motion() }
    val latest by rememberUpdatedState(t)
    val stopAt = Motion.stopAt
    // "Remove animations" in Android's settings.
    val calm = remember { stopAt == null && Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }

    LaunchedEffect(Unit) {
        if (stopAt != null) {
            // A made-up transfer of five seconds.
            withFrameNanos { }
            withFrameNanos { }
            var time = 0.0
            while (time < stopAt) {
                motion.step(1 / 60.0, ((time - 0.3) / 5).coerceIn(0.0, 1.0), model.poster, latest.sending, !latest.waiting, latest.done, false, false)
                time += 1 / 60.0
            }
            return@LaunchedEffect
        }
        var last = 0L
        var first = true
        while (!motion.over) {
            withFrameNanos { time ->
                val gap = if (last == 0L) 0.0 else (time - last) / 1e9
                // 60 steps a second are enough, also on faster screens.
                if (last != 0L && gap < 0.012) return@withFrameNanos
                last = time
                val now = latest
                val goal = model.liveFraction()
                // This screen appeared in the middle of a transfer, or the app was away.
                if (!now.waiting && ((first && (now.moved > 0 || now.done)) || gap > 0.7)) motion.catchUp(goal, now.sending)
                first = false
                motion.step(min(gap, 0.05), goal, model.poster, now.sending, !now.waiting, now.done, now.reconnecting, calm)
            }
        }
    }
    LaunchedEffect(motion.revealed) {
        if (motion.revealed && Build.VERSION.SDK_INT >= 30) view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
    }

    val normal = LocalColors.current
    val colors = if (!motion.flash) normal else if (normal === DarkColors) LightColors else DarkColors
    CompositionLocalProvider(LocalColors provides colors) {
        Box(Modifier.fillMaxSize().background(colors.page)) {
            Canvas(Modifier.fillMaxSize()) { motion.draw(this, colors, t.sending, calm, stopAt == null) }
            val safe = WindowInsets.safeDrawing
            Layout(
                modifier = Modifier.fillMaxSize(),
                content = {
                    Column(Modifier.fillMaxWidth().heightIn(min = 118.dp), Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { words(motion) }
                    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally, buttons)
                },
            ) { parts, limits ->
                val width = limits.maxWidth
                val height = limits.maxHeight
                val side = max(20.dp.roundToPx(), (width - 560.dp.roundToPx()) / 2)
                val inside = Constraints(maxWidth = width - 2 * side, maxHeight = height)
                val (text, bottom) = parts.map { it.measure(inside) }
                val gap = max(safe.getTop(this) + 52.dp.roundToPx(), (height * 0.178f).toInt())
                val end = height - safe.getBottom(this) - 20.dp.roundToPx() - bottom.height
                val space = 12.dp.roundToPx()
                val tall = minOf(end - gap - text.height - 2 * space, (height * 0.42f).toInt(), 372.dp.roundToPx()).coerceAtLeast(1)
                val wide = min(tall * Poster.WIDTH / Poster.HEIGHT, width - 2 * side)
                motion.place[0] = (width - wide) / 2f
                motion.place[1] = gap.toFloat()
                motion.place[2] = wide.toFloat()
                motion.place[3] = wide * Poster.HEIGHT / Poster.WIDTH.toFloat()
                layout(width, height) {
                    val under = gap + motion.place[3].toInt()
                    text.place((width - text.width) / 2, under + (end - under - text.height) / 2)
                    bottom.place((width - bottom.width) / 2, end)
                }
            }
        }
    }
}
