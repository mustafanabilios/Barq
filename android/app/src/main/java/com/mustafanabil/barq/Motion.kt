package com.mustafanabil.barq

import android.os.Build
import android.os.PowerManager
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
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * A transfer you can see: the picture falls apart into dots, the dots run to the other phone in the
 * shape of a bolt, and they become the picture again over there. Dots move exactly as fast as the
 * files do. DotStage.swift and TransferMotion.swift are the same thing on the iPhone.
 *
 * The clockwork runs on the drawing thread. The screen only tells it what is going on, through `scene`.
 */
class Motion(private val progress: () -> Double) {
    class Scene(
        val poster: Poster?, val sending: Boolean, val running: Boolean, val done: Boolean, val held: Boolean, val dark: Boolean,
        /** "Remove animations" is on: dots fade where they are and nothing flies. */
        val calm: Boolean,
        /** Skip what has already happened: this screen appeared in the middle of a transfer. */
        val late: Boolean,
        /** Where the picture should sit (left, top, width, height). */
        val place: FloatArray,
    )

    @Volatile var scene: Scene? = null

    var percent by mutableIntStateOf(0)
        private set
    /** The other phone said yes and it happened just now. */
    var struck by mutableStateOf(false)
        private set
    /** The last dot is home: time for the colours, or for the check mark on the sender. */
    var revealed by mutableStateOf(false)
        private set
    @Volatile var over = false
        private set
    /** Time between two pictures. Doubles on a phone that is busy or hot: files come first. */
    @Volatile var pace = 16_000_000L
        private set
    private var usualGap = 1 / 60.0

    // What the drawing needs

    var poster: Poster? = null
        private set
    var launch = FloatArray(0)
        private set
    var launchVersion = 0
        private set
    val picture = FloatArray(4)
    var dark = false
        private set
    var sending = false
        private set
    var calm = false
        private set
    val clock: Float get() = time.toFloat()
    val real: Float get() = (realTime % 1000).toFloat()
    val finishedAt: Float get() = finish.toFloat()
    val held: Float get() = hold.toFloat()
    val waiting: Float get() = if (runningSince >= 0 || calm) 0f else 1f
    val ghosts: Float get() = if (finish < 0) 1f else 1 - part(time - finish, 0.0, 0.35)
    val fade: Float get() = if (finish < 0 || sending) 0f else part(time - finish, 0.75, 1.15)

    private var time = 0.0              // stands still while the link is down
    private var realTime = 0.0
    private var last = 0L
    private var placed = false
    private var runningSince = -1.0
    private var shown = 0.0             // the part of the batch that has left (or arrived) on screen
    private var launched = 0
    private var lastLaunch = 0.0
    private var finish = -1.0
    private var hold = 0.0

    /** Called for every frame, on the drawing thread. */
    fun advance(nanos: Long): Motion {
        val now = scene ?: return this
        val stop = stopAt
        if (stop != null) {
            // A made-up transfer of five seconds, stopped for a screenshot.
            dark = now.dark
            if (now.poster == null || now.place[2] <= 0) return this
            while (realTime < stop) step(1 / 60.0, ((realTime - HEAD_START) / 5).coerceIn(0.0, 1.0), now)
            return this
        }
        val gap = if (last == 0L) 0.0 else (nanos - last) / 1e9
        last = nanos
        if (gap in 0.001..0.2) {
            usualGap += (gap - usualGap) * 0.05
            if (usualGap > 0.024 && pace < 30_000_000L) pace = 33_000_000L
        }
        // The app was away. Files kept moving, the screen did not.
        if (now.running && ((runningSince < 0 && now.late) || gap > 0.7)) catchUp(now)
        step(min(gap, 0.05), progress(), now)
        return this
    }

    private fun load(new: Poster) {
        poster = new
        launch = FloatArray(new.count) { NEVER }
        launched = 0
        launchVersion++
        // The picture came after the first dots should have left: those are gone already.
        release(shown) { time - 10 }
    }

    private inline fun release(upTo: Double, at: () -> Double) {
        val p = poster ?: return
        val order = if (sending) p.leaving else p.landing
        val count = min(order.size, (upTo * order.size).toInt())
        if (count <= launched) return
        for (i in launched until count) launch[order[i]] = at().toFloat()
        launched = count
        launchVersion++
        lastLaunch = time
    }

    /** Shows how things stand without playing what was missed. */
    private fun catchUp(now: Scene) {
        sending = now.sending
        shown = progress().coerceIn(0.0, 1.0)
        runningSince = time - HEAD_START
        release(shown) { time - 10 }
        lastLaunch = time - 10
        percent = (shown * 100).toInt()
    }

    private fun step(dt: Double, goal: Double, now: Scene) {
        sending = now.sending
        dark = now.dark
        calm = now.calm
        if (now.poster != null && now.poster !== poster) load(now.poster)
        realTime += dt
        hold += ((if (now.held) 1.0 else 0.0) - hold) * (1 - exp(-8 * dt))
        if (!now.held) time += dt
        if (now.place[2] > 0) {
            val k = if (placed) (1 - exp(-12 * dt)).toFloat() else 1f
            for (i in 0..3) picture[i] += (now.place[i] - picture[i]) * k
            placed = true
        }
        if (now.running && runningSince < 0) {
            runningSince = time
            if (!calm) struck = true
        }
        if (runningSince < 0 || now.held || time - runningSince < (if (calm) 0.0 else HEAD_START)) return

        val left = max(0.0, goal - shown)
        // Follows the real number closely, but never faster than the eye can.
        if (left > 0) shown = min(goal, shown + min(max(left * (1 - exp(-6 * dt)), dt * 0.12), dt / QUICKEST))
        if (goal >= 1 && shown > 0.999) shown = 1.0
        release(shown) { time - Math.random() * dt }
        val p = (shown * 100).toInt()
        if (p != percent) percent = p
        if (now.done && finish < 0 && shown >= 1 && (poster == null || time - lastLaunch >= FLIGHT)) {
            finish = time
            revealed = true
        }
        if (finish >= 0 && time - finish > 1.3) over = true
    }

    companion object {
        /** Between the strike and the first dot. */
        private const val HEAD_START = 0.3
        const val FLIGHT = 0.475
        /** Even the smallest file takes this long to cross on screen. The file itself never waits for it. */
        private const val QUICKEST = 0.7
        private const val NEVER = 1e9f

        /** Debug only: stop this many seconds after the start, for screenshots. */
        var stopAt: Double? = null
        /** Debug only: no dots at all, to measure what they cost. */
        var off = false
    }
}

private fun lerp(a: Float, b: Float, t: Float) = a + (b - a) * t
private fun part(t: Double, from: Double, to: Double) = ((t - from) / (to - from)).coerceIn(0.0, 1.0).toFloat()
private fun spring(t: Float) = if (t <= 0) 0f else if (t >= 1) 1f else 1 - cos(t * PI.toFloat() * 2.6f) * exp(-5.2f * t)

private val BOLT_Y = floatArrayOf(0f, 0.44f, 0.5f, 1f)
private val BOLT_X = floatArrayOf(0f, -20f, 24f, -32f)
private val BOLT_HALF = floatArrayOf(17f, 15f, 15f, 1f)

/** The bolt between the picture and the top edge. */
private fun DrawScope.strike(colors: Colors, sending: Boolean, time: Double, far: Float) {
    val zoom = size.width / 390f
    val grow = if (sending) part(time, 0.0, 0.09) else part(time, 0.05, 0.16)
    val path = Path()
    for (i in 0..3) {
        val x = size.width / 2 + (BOLT_X[i] + BOLT_HALF[i]) * zoom
        if (i == 0) path.moveTo(x, 0f) else path.lineTo(x, BOLT_Y[i] * far)
    }
    for (i in 3 downTo 0) path.lineTo(size.width / 2 + (BOLT_X[i] - BOLT_HALF[i]) * zoom, BOLT_Y[i] * far)
    path.close()
    clipRect(0f, if (sending) far * (1 - grow) else 0f, size.width, if (sending) far else far * grow) {
        drawPath(path, colors.ink, alpha = 1 - part(time, 0.2, 0.42))
    }
}

/** What the dots leave behind: the picture itself on the receiver, a check mark on the sender. */
private fun DrawScope.result(colors: Colors, poster: Poster?, sending: Boolean, calm: Boolean, time: Double, place: FloatArray) {
    val zoom = size.width / 390f
    val (left, top, wide, high) = place
    val middle = Offset(left + wide / 2, top + high / 2)
    val out = part(time, 0.0, 0.8)
    if (out < 1 && !calm) drawCircle(colors.ink.copy(alpha = 1 - out), (60 + (1 - (1 - out).pow(3)) * 250) * zoom, middle, style = Stroke((1 + 4 * (1 - out)) * zoom))
    if (sending) {
        check(colors, middle, min(74 * zoom, high * 0.3f), if (calm) 9.0 else time)
    } else if (poster != null && Motion.stopAt == null) {
        val corners = Path().apply { addRoundRect(RoundRect(left, top, left + wide, top + high, CornerRadius(26 * zoom))) }
        clipPath(corners) {
            drawImage(poster.image, dstOffset = IntOffset(left.roundToInt(), top.roundToInt()), dstSize = IntSize(wide.roundToInt(), high.roundToInt()), alpha = part(time, 0.5, 1.0))
        }
    }
}

private fun DrawScope.check(colors: Colors, at: Offset, size: Float, time: Double) {
    drawCircle(colors.ink, size * spring(part(time, 0.0, 0.9)), at)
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

/** Seconds since `start` became true, counted for `length` seconds. Before that: -1. */
@Composable
private fun secondsSince(start: Boolean, length: Double): Double {
    var seconds by remember { mutableDoubleStateOf(-1.0) }
    LaunchedEffect(start) {
        if (!start) return@LaunchedEffect
        var began = 0L
        while (seconds < length) withFrameNanos { now ->
            if (began == 0L) began = now
            seconds = (now - began) / 1e9
        }
    }
    return seconds
}

/** The transfer screen: the moving picture, words under it, buttons at the bottom. */
@Composable
fun MotionPage(t: Transfer, model: BarqModel, words: @Composable (Motion) -> Unit, buttons: @Composable ColumnScope.() -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val motion = remember { Motion(model::liveFraction) }
    val frozen = Motion.stopAt
    val calm = remember { frozen == null && Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    val late = remember { t.moved > 0 || t.done }
    var place by remember { mutableStateOf(FloatArray(4)) }
    val strikeTime = frozen ?: secondsSince(motion.struck, 0.42)
    val resultTime = secondsSince(motion.revealed, 1.2)

    val normal = LocalColors.current
    val flash = motion.struck && strikeTime in 0.03..0.19
    val colors = if (!flash) normal else if (normal === DarkColors) LightColors else DarkColors
    val scene = Motion.Scene(model.poster, t.sending, !t.waiting, t.done, t.reconnecting, colors === DarkColors, calm, late, place)
    if (motion.scene == null) motion.scene = scene
    SideEffect { motion.scene = scene }
    LaunchedEffect(motion.revealed) {
        if (motion.revealed && !late && Build.VERSION.SDK_INT >= 30) view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
    }

    CompositionLocalProvider(LocalColors provides colors) {
        Box(Modifier.fillMaxSize().background(colors.page)) {
            val safe = WindowInsets.safeDrawing
            Layout(
                modifier = Modifier.fillMaxSize(),
                content = {
                    Dots(motion)
                    Canvas(Modifier.fillMaxSize()) {
                        if (motion.struck && strikeTime in 0.0..0.42) strike(colors, t.sending, strikeTime, place[1])
                        if (motion.revealed && place[2] > 0) result(colors, model.poster, t.sending, calm, max(0.0, resultTime), place)
                    }
                    Column(Modifier.fillMaxWidth().heightIn(min = 118.dp), Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { words(motion) }
                    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally, buttons)
                },
            ) { (dots, over, wordsPart, buttonsPart), limits ->
                val width = limits.maxWidth
                val height = limits.maxHeight
                val side = max(20.dp.roundToPx(), (width - 560.dp.roundToPx()) / 2)
                val inside = Constraints(maxWidth = width - 2 * side, maxHeight = height)
                val text = wordsPart.measure(inside)
                val bottom = buttonsPart.measure(inside)
                val gap = max(safe.getTop(this) + 52.dp.roundToPx(), (height * 0.178f).toInt())
                val largest = min((height * 0.42f).toInt(), 372.dp.roundToPx())
                val end = height - safe.getBottom(this) - 20.dp.roundToPx() - bottom.height
                val tall = min(end - gap - text.height - 24.dp.roundToPx(), largest).coerceAtLeast(1)
                val wide = min(tall * Poster.WIDTH / Poster.HEIGHT, width - 2 * side)
                val spot = floatArrayOf((width - wide) / 2f, gap.toFloat(), wide.toFloat(), wide * Poster.HEIGHT / Poster.WIDTH.toFloat())
                if (!spot.contentEquals(place)) place = spot
                // Always the same size, so Android never has to replace the surface half way.
                val stage = dots.measure(Constraints.fixed(width, min(height, gap + largest + 40.dp.roundToPx())))
                val cover = over.measure(Constraints.fixed(width, height))
                layout(width, height) {
                    val under = gap + spot[3].toInt()
                    stage.place(0, 0)
                    cover.place(0, 0)
                    text.place((width - text.width) / 2, under + (end - under - text.height) / 2)
                    bottom.place((width - bottom.width) / 2, end)
                }
            }
        }
    }
}

@Composable
private fun Dots(motion: Motion) {
    if (Motion.off) {
        Box(Modifier)
        LaunchedEffect(Unit) { while (!motion.over) withFrameNanos { motion.advance(it) } }
        return
    }
    val context = LocalContext.current
    val surface = remember { DotSurface(context, motion) }
    val power = remember { context.getSystemService(PowerManager::class.java) }
    AndroidView({ surface }, Modifier.fillMaxSize())
    LaunchedEffect(Unit) {
        var last = 0L
        while (!motion.over) withFrameNanos { now ->
            // Never more than 60 pictures a second, also on faster screens.
            val pace = if (power.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE) 33_000_000L else motion.pace
            if (now - last < pace - 4_000_000) return@withFrameNanos
            last = now
            surface.requestRender()
        }
        surface.requestRender()
    }
}
