package com.mustafanabil.barq

import android.annotation.SuppressLint
import android.content.Context
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.util.Log
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

/**
 * Draws the dots with the graphics chip, so the processor stays free for the transfer itself.
 * The shader is the one in DotStage.swift, in Android's dialect.
 */
@SuppressLint("ViewConstructor")
class DotSurface(context: Context, private val motion: Motion) : GLSurfaceView(context), GLSurfaceView.Renderer {
    private var program = 0
    private var dots = 0
    private var launches = 0
    private var drawn: Poster? = null
    private var launchVersion = -1
    private var width = 1f
    private var height = 1f
    private val scratch: FloatBuffer = floats(Poster.COLUMNS * Poster.ROWS)
    private val slots = IntArray(NAMES.size)

    init {
        setEGLContextClientVersion(2)
        setEGLConfigChooser(8, 8, 8, 0, 0, 0)
        setRenderer(this)
        renderMode = RENDERMODE_WHEN_DIRTY
    }

    private fun floats(count: Int): FloatBuffer = ByteBuffer.allocateDirect(count * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        // Also runs when Android threw the old surface away: everything is made again.
        drawn = null
        launchVersion = -1
        program = GLES20.glCreateProgram().also {
            GLES20.glAttachShader(it, shader(GLES20.GL_VERTEX_SHADER, VERTEX))
            GLES20.glAttachShader(it, shader(GLES20.GL_FRAGMENT_SHADER, FRAGMENT))
            GLES20.glBindAttribLocation(it, 0, "place")
            GLES20.glBindAttribLocation(it, 1, "order")
            GLES20.glBindAttribLocation(it, 2, "tint")
            GLES20.glBindAttribLocation(it, 3, "launch")
            GLES20.glLinkProgram(it)
        }
        NAMES.forEachIndexed { i, name -> slots[i] = GLES20.glGetUniformLocation(program, name) }
        val buffers = IntArray(2)
        GLES20.glGenBuffers(2, buffers, 0)
        dots = buffers[0]
        launches = buffers[1]
        GLES20.glEnable(GLES20.GL_BLEND)
        GLES20.glBlendFunc(GLES20.GL_ONE, GLES20.GL_ONE_MINUS_SRC_ALPHA)
    }

    private fun shader(kind: Int, text: String): Int {
        val id = GLES20.glCreateShader(kind)
        GLES20.glShaderSource(id, text)
        GLES20.glCompileShader(id)
        val ok = IntArray(1)
        GLES20.glGetShaderiv(id, GLES20.GL_COMPILE_STATUS, ok, 0)
        if (ok[0] == 0) Log.e("Barq", "dots: " + GLES20.glGetShaderInfoLog(id))
        return id
    }

    override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
        width = w.toFloat()
        height = h.toFloat()
        GLES20.glViewport(0, 0, w, h)
    }

    override fun onDrawFrame(gl: GL10?) {
        val state = motion.advance(System.nanoTime())
        val page = if (state.dark) 0f else 1f
        GLES20.glClearColor(page, page, page, 1f)
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        val poster = state.poster ?: return
        if (state.picture[2] <= 0f) return

        if (poster !== drawn) {
            drawn = poster
            val data = floats(poster.count * STRIDE)
            for (n in 0 until poster.count) {
                val c = poster.color[n]
                data.put(poster.x[n]).put(poster.y[n]).put(poster.light[n]).put(poster.fromMiddle[n]).put(poster.a[n]).put(poster.b[n])
                    .put((c shr 16 and 255) / 255f).put((c shr 8 and 255) / 255f).put((c and 255) / 255f)
            }
            data.position(0)
            GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, dots)
            GLES20.glBufferData(GLES20.GL_ARRAY_BUFFER, poster.count * STRIDE * 4, data, GLES20.GL_STATIC_DRAW)
            launchVersion = -1
        }
        GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, launches)
        if (launchVersion != state.launchVersion) {
            launchVersion = state.launchVersion
            scratch.position(0)
            scratch.put(state.launch, 0, poster.count).position(0)
            GLES20.glBufferData(GLES20.GL_ARRAY_BUFFER, poster.count * 4, scratch, GLES20.GL_DYNAMIC_DRAW)
        }
        GLES20.glVertexAttribPointer(3, 1, GLES20.GL_FLOAT, false, 4, 0)
        GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, dots)
        GLES20.glVertexAttribPointer(0, 4, GLES20.GL_FLOAT, false, STRIDE * 4, 0)
        GLES20.glVertexAttribPointer(1, 2, GLES20.GL_FLOAT, false, STRIDE * 4, 16)
        GLES20.glVertexAttribPointer(2, 3, GLES20.GL_FLOAT, false, STRIDE * 4, 24)
        for (i in 0..3) GLES20.glEnableVertexAttribArray(i)

        GLES20.glUseProgram(program)
        GLES20.glUniform4fv(slots[0], 1, state.picture, 0)
        GLES20.glUniform4f(slots[1], width, height, state.clock, state.real)
        GLES20.glUniform4f(slots[2], state.finishedAt, if (state.dark) 1f else 0f, if (state.sending) 1f else 0f, state.ghosts)
        GLES20.glUniform4f(slots[3], if (state.calm) 1f else 0f, state.held, state.fade, state.waiting)
        GLES20.glUniform1f(slots[4], Motion.FLIGHT.toFloat())
        for (ghost in 1 downTo 0) {
            GLES20.glUniform1f(slots[5], ghost.toFloat())
            GLES20.glDrawArrays(GLES20.GL_POINTS, 0, poster.count)
        }
    }

    private companion object {
        const val STRIDE = 9
        val NAMES = arrayOf("picture", "view", "phase", "mood", "flight", "ghost")

        const val VERTEX = """
            attribute vec4 place;       // x, y, brightness, distance from the middle
            attribute vec2 order;       // two random numbers
            attribute vec3 tint;
            attribute float launch;
            uniform vec4 picture;       // x, y, width, height in pixels
            uniform vec4 view;          // width, height, clock, real time
            uniform vec4 phase;         // reveal start (or -1), dark, sending, strength of the empty places
            uniform vec4 mood;          // calm, held, fade, waiting
            uniform float flight;
            uniform float ghost;
            varying vec4 color;
            varying float radius;
            varying float reach;

            float ease(float t) { t = clamp(t, 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

            float bolt(float y, float top) {
                float v = clamp(y / top, 0.0, 1.0);
                if (v < 0.44) return mix(0.0, -20.0, v / 0.44);
                if (v < 0.50) return mix(-20.0, 24.0, (v - 0.44) / 0.06);
                return mix(24.0, -32.0, (v - 0.50) / 0.50);
            }

            void main() {
                float ink = 1.0 - (1.0 - phase.y);
                float top = picture.y;
                float cell = picture.z / 36.0;
                float zoom = view.x / 390.0;
                bool sending = phase.z > 0.5;
                vec2 home = picture.xy + place.xy * picture.zw;
                float size = max(0.7 * zoom, sqrt(phase.y > 0.5 ? place.z : 1.0 - place.z) * cell * 0.62);
                float speck = (1.5 + order.y * 2.6) * zoom;
                float k = (view.z - launch) / flight;
                bool away = sending ? k > 0.0 : k < 1.0;

                vec2 at = home;
                float r = 0.0;
                float alpha = 1.0;
                vec3 shade = vec3(ink);
                if (ghost > 0.5) {
                    r = away ? 0.9 * zoom : 0.0;
                    alpha = 0.22 * phase.w;
                } else if (mood.x > 0.5) {
                    r = size * (sending ? 1.0 - ease(k) : ease(k));
                } else if (k <= 0.0) {
                    r = sending ? size * (1.0 + 0.17 * mood.w * sin(6.2832 * (view.w * 0.55 + place.y * 1.1))) : 0.0;
                } else if (k >= 1.0) {
                    r = sending ? 0.0 : size;
                } else {
                    float above = -14.0 * zoom;
                    float y = sending ? mix(home.y, above, k * k) : mix(above, home.y, 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k));
                    float path = view.x / 2.0 + bolt(y, top) * zoom + (order.x - 0.5) * mix(20.0, 54.0, clamp(y / top, 0.0, 1.0)) * zoom;
                    float x = sending ? mix(home.x, path, ease(k * 1.7)) : mix(path, home.x, ease((k - 0.25) / 0.75));
                    at = vec2(x, y) + mood.y * zoom * vec2(sin(view.w * 2.1 + order.y * 40.0) * 5.0, cos(view.w * 1.7 + order.y * 31.0) * 4.0);
                    r = sending ? mix(size, speck, ease(k)) : mix(speck, size, ease(k));
                    alpha = 1.0 - 0.45 * mood.y;
                }
                if (!sending && phase.x >= 0.0 && ghost < 0.5) {
                    float spread = ease((view.z - phase.x) / 0.95 * 2.0 - place.w * 1.35);
                    r = mix(r, cell * 0.8, spread);
                    shade = mix(shade, tint, clamp(spread * 4.0, 0.0, 1.0));
                }
                alpha *= 1.0 - mood.z;

                radius = r;
                reach = r > 0.0 ? r + 1.0 : 0.0;
                color = vec4(shade, 1.0) * alpha;
                gl_PointSize = reach * 2.0;
                // Dots that aren't there go out of sight: a point is never smaller than one pixel.
                gl_Position = r > 0.0 ? vec4(at.x / view.x * 2.0 - 1.0, 1.0 - at.y / view.y * 2.0, 0.0, 1.0) : vec4(4.0, 4.0, 0.0, 1.0);
            }
        """

        const val FRAGMENT = """
            precision mediump float;
            varying vec4 color;
            varying float radius;
            varying float reach;
            void main() {
                float far = length(gl_PointCoord * 2.0 - 1.0) * reach;
                gl_FragColor = color * clamp(radius - far + 0.5, 0.0, 1.0);
            }
        """
    }
}
