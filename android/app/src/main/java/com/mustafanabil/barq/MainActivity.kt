package com.mustafanabil.barq

import android.Manifest
import android.app.DownloadManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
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

class MainActivity : ComponentActivity() {
    private val model: BarqModel by viewModels()
    private var asked = false
    private var demo = false

    private val permissions: Array<String> =
        if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.NEARBY_WIFI_DEVICES)
        else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

    private val askPermission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { proceed() }
    private val pickPhotos = registerForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { model.share(it) }
    private val pickFiles = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { model.share(it) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (BuildConfig.DEBUG) {
            model.testMode = intent.getBooleanExtra("test", false)
            demo = Demo.show(model, intent.getStringExtra("demo"))
        }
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
            seePhotos = { t -> t.lastPhoto?.let { open(Intent(Intent.ACTION_VIEW, it).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)) } },
            seeFiles = { open(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)) },
        )
        setContent {
            BackHandler(enabled = model.transfer != null || model.screen is Screen.Linked) {
                val t = model.transfer
                if (t != null) { if (t.finished) model.dismiss() } else model.disconnect()
            }
            BarqScreens(model, isSystemInDarkTheme(), actions)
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
            "code" -> model.demo(code, null)
            "slow" -> model.demo(code.copy(fast = false), null)
            "linked" -> model.demo(linked, null)
            "progress" -> model.demo(linked, moving)
            "tip" -> model.demo(linked, moving.copy(speed = 4_200_000.0, tip = true))
            "done" -> model.demo(linked, moving.copy(done = true, average = 39_000_000.0, photos = 12))
            "failed" -> model.demo(linked, moving.copy(sending = true, error = R.string.err_lost))
            "permission" -> model.demo(Screen.NeedPermission, null)
            else -> return false
        }
        return true
    }
}
