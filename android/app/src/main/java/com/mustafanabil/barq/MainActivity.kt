package com.mustafanabil.barq

import android.Manifest
import android.app.DownloadManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue

class MainActivity : ComponentActivity() {
    private val model: BarqModel by viewModels()
    private var asked = false
    private var demo = false

    private val permissions: Array<String> =
        if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.NEARBY_WIFI_DEVICES)
        else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

    private val askPermission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { proceed() }
    private var askedLibrary = false
    private val askLibrary = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { if (Library.allowed(this)) model.readLibrary() }
    private val pickPhotos = registerForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { model.share(it) }
    private val pickFiles = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { model.share(it) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (BuildConfig.DEBUG) {
            model.testMode = intent.getBooleanExtra("test", false)
            Motion.off = intent.getBooleanExtra("nodots", false)
            demo = Demo.show(model, intent.getStringExtra("demo"))
        }
        val demoName = if (BuildConfig.DEBUG) intent.getStringExtra("demo") else null
        val splashStop = if (demoName == "splash") intent.getFloatExtra("at", 0.5f).toDouble() else null
        // Not when somebody shared a file: then straight to it.
        val splashAtStart = savedInstanceState == null && (demoName == "splash" || demoName == "splashlive" || (!demo && !model.testMode && intent.action == Intent.ACTION_MAIN))
        if (savedInstanceState == null) takeShared(intent)
        val actions = Actions(
            askPermission = {
                // After two refusals Android stops showing the question, so go to its settings page.
                if (asked && permissions.none { shouldShowRequestPermissionRationale(it) }) openAppSettings() else ask()
            },
            openWifi = { open(Intent(Settings.Panel.ACTION_WIFI)) },
            openLocation = { open(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)) },
            pickPhotos = { pickPhotos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo)) },
            pickFiles = { pickFiles.launch(arrayOf("*/*")) },
            askLibrary = {
                // The second time Android may not show its question any more, or only offers a few photos again.
                if (askedLibrary) openAppSettings() else { askedLibrary = true; askLibrary.launch(Library.permissions) }
            },
            seePhotos = { t -> t.lastPhoto?.let { open(Intent(Intent.ACTION_VIEW, it).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)) } },
            seeFiles = { open(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)) },
        )
        setContent {
            BackHandler(enabled = model.transfer != null || (model.screen is Screen.Linked && !model.showLibrary)) {
                val t = model.transfer
                if (t != null) { if (t.finished) model.dismiss() } else model.disconnect()
            }
            var splash by remember { mutableStateOf(splashAtStart) }
            var news by remember { mutableStateOf(demoName == "news" || isUpdated()) }
            Box {
                BarqScreens(model, isSystemInDarkTheme(), actions, demoName == "tips", news) {
                    news = false
                    getPreferences(MODE_PRIVATE).edit().putString("news", NEWS_VERSION).apply()
                }
                if (splash) Splash(splashStop) { splash = false }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeShared(intent)
    }

    override fun onResume() {
        super.onResume()
        proceed()
    }

    private fun proceed() {
        if (demo) return
        when {
            model.testMode || granted() -> {
                // Coming back from the Wi-Fi panel: a slow network may be able to become a fast one.
                val slow = (model.screen as? Screen.Code)?.fast == false
                model.begin(restart = slow)
            }
            !asked -> ask()
            else -> model.needPermission()
        }
    }

    private fun ask() {
        asked = true
        askPermission.launch(permissions)
    }

    private fun granted() = checkSelfPermission(permissions[0]) == PackageManager.PERMISSION_GRANTED

    /** The first start after an update, but never for somebody who just installed Barq. */
    private fun isUpdated(): Boolean {
        if (demo || model.testMode || intent.action != Intent.ACTION_MAIN) return false
        val info = packageManager.getPackageInfo(packageName, 0)
        return info.lastUpdateTime > info.firstInstallTime && getPreferences(MODE_PRIVATE).getString("news", null) != NEWS_VERSION
    }

    private fun takeShared(intent: Intent) {
        val uris: List<Uri> = when (intent.action) {
            @Suppress("DEPRECATION")
            Intent.ACTION_SEND -> listOfNotNull(intent.getParcelableExtra(Intent.EXTRA_STREAM))
            @Suppress("DEPRECATION")
            Intent.ACTION_SEND_MULTIPLE -> intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
            else -> emptyList()
        }
        model.share(uris)
    }

    private fun openAppSettings() = open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))

    private fun open(intent: Intent) {
        try { startActivity(intent) } catch (_: ActivityNotFoundException) { }
    }
}

/** Fixed states for screenshots: `am start ... --es demo <name>` on a debug build. */
private object Demo {
    fun show(model: BarqModel, name: String?): Boolean {
        val code = Screen.Code("barq://l?s=DIRECT-x7-Barq&p=Kq3mZ8tPw2Hd&a=192.168.49.1&o=47800&k=aB3dE5fG7h&n=Galaxy%20S24", true)
        val linked = Screen.Linked("Mustafa")
        val moving = Transfer(sending = false, peer = "Mustafa", count = 12, total = 340_800_000, moved = 218_000_000, speed = 41_300_000.0)
        when (name) {
            "code", "tips", "news", "splash", "splashlive" -> model.demo(code, null)
            "torn" -> model.demo(linked, null, tornApart = true)
            "library" -> {
                model.demo(linked, null)
                model.demoLibrary(List(9120) { Shot(Uri.EMPTY, "", if (it % 27 == 0) 96_000_000 else 3_400_000, 0, false, it % 27 == 0) })
            }
            "moving", "moved", "movestopped" -> model.demo(linked, Transfer(sending = name != "moved", peer = "Mustafa", count = 9120, total = 62_300_000_000, moved = 39_200_000_000,
                speed = 41_300_000.0, done = name == "moved", error = if (name == "movestopped") R.string.err_lost else null, average = 40_700_000.0, photos = 9120,
                move = Transfer.Move(9120, if (name == "moved") 9120 else 5745, 0.63, if (name == "moved") 14 else 0)))
            "slow" -> model.demo(code.copy(fast = false), null)
            "linked" -> model.demo(linked, null)
            "progress" -> moving(model, linked, moving, 3.62)
            "sending" -> moving(model, linked, moving.copy(sending = true), 3.62)
            "strike" -> moving(model, linked, moving.copy(sending = true), 0.12)
            "tip" -> moving(model, linked, moving.copy(speed = 4_200_000.0, tip = true), 3.62)
            "reveal" -> moving(model, linked, moving.copy(done = true, average = 39_000_000.0, photos = 12), 6.35)
            "slowly" -> {
                model.demoSince = System.nanoTime()
                model.demo(linked, moving.copy(moved = 0), poster = art)
            }
            "done" -> model.demo(linked, moving.copy(done = true, average = 39_000_000.0, photos = 12), poster = art)
            "sent" -> model.demo(linked, moving.copy(sending = true, done = true, average = 39_000_000.0), poster = Poster.page("Report.pdf"))
            "failed" -> model.demo(linked, moving.copy(sending = true, error = R.string.err_lost))
            "permission" -> model.demo(Screen.NeedPermission, null)
            else -> return false
        }
        return true
    }

    private fun moving(model: BarqModel, screen: Screen, transfer: Transfer, stopAt: Double) {
        Motion.stopAt = stopAt
        model.demo(screen, transfer, poster = art)
    }

    /** A sunset, so that no real photo is needed. */
    private val art: Poster get() {
        val bitmap = Bitmap.createBitmap(Poster.WIDTH, Poster.HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.shader = LinearGradient(0f, 0f, 0f, 385f, intArrayOf(0xFF1B3A78.toInt(), 0xFFD9647A.toInt(), 0xFFFFB35C.toInt(), 0xFFFFE2A0.toInt()), floatArrayOf(0f, 0.45f, 0.85f, 1f), Shader.TileMode.CLAMP)
        canvas.drawRect(0f, 0f, 480f, 385f, paint)
        paint.shader = null
        paint.color = 0xFFFFF6D8.toInt()
        canvas.drawCircle(320f, 330f, 58f, paint)
        paint.shader = LinearGradient(0f, 385f, 0f, 600f, intArrayOf(0xFFE58A5E.toInt(), 0xFF3F6F97.toInt(), 0xFF12325C.toInt()), floatArrayOf(0f, 0.3f, 1f), Shader.TileMode.CLAMP)
        canvas.drawRect(0f, 385f, 480f, 600f, paint)
        paint.shader = null
        paint.color = 0xFF0D1A30.toInt()
        canvas.drawOval(-120f, 520f, 420f, 760f, paint)
        return Poster(bitmap)
    }
}
