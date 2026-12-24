package com.mustafanabil.barq

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.text.format.Formatter
import androidx.activity.compose.BackHandler
import androidx.annotation.StringRes
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import java.util.Locale
import kotlin.math.ceil

/** Black and white, the same as on the iPhone. */
class Colors(val page: Color, val ink: Color, val card: Color, val muted: Color)

val LightColors = Colors(Color.White, Color.Black, Color(0xFFF2F2F2), Color(0xFF6B6B6B))
val DarkColors = Colors(Color.Black, Color.White, Color(0xFF1C1C1E), Color(0xFF9A9A9A))
val LocalColors = compositionLocalOf { LightColors }

object Icons {
    private fun icon(path: String) = ImageVector.Builder(defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
        .addPath(addPathNodes(path), fill = SolidColor(Color.Black)).build()

    val Down = icon("M10.5,3h3v11.2l4.4,-4.4 2.1,2.1L12,20l-8,-8.1 2.1,-2.1 4.4,4.4z")
    val Photo = icon("M21,19V5c0,-1.1 -0.9,-2 -2,-2H5c-1.1,0 -2,0.9 -2,2v14c0,1.1 0.9,2 2,2h14c1.1,0 2,-0.9 2,-2zM8.5,13.5l2.5,3.01L14.5,12l4.5,6H5l3.5,-4.5z")
    val Folder = icon("M10,4H4c-1.1,0 -2,0.9 -2,2v12c0,1.1 0.9,2 2,2h16c1.1,0 2,-0.9 2,-2V8c0,-1.1 -0.9,-2 -2,-2h-8l-2,-2z")
    val Check = icon("M9,16.2L4.8,12l-2.1,2.1L9,20.4 21.3,8.1 19.2,6z")
    val Close = icon("M19,7.1L16.9,5 12,9.9 7.1,5 5,7.1 9.9,12 5,16.9 7.1,19 12,14.1 16.9,19 19,16.9 14.1,12z")
    val Alert = icon("M10.4,3h3.2v11h-3.2zM10.4,17h3.2v3.4h-3.2z")
    val Bolt = icon("M13.5,2L4,13.5h6.5L9.5,22 20,9.5h-6.6z")
    val Wifi = icon("M1,9l2,2c4.97,-4.97 13.03,-4.97 18,0l2,-2C16.93,2.93 7.08,2.93 1,9zM9,17l3,3 3,-3c-1.65,-1.66 -4.34,-1.66 -6,0zM5,13l2,2c2.76,-2.76 7.24,-2.76 10,0l2,-2C15.14,9.14 8.87,9.14 5,13z")
    val Hotspot = icon("M12,11c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM18,13c0,-3.31 -2.69,-6 -6,-6s-6,2.69 -6,6c0,2.22 1.21,4.15 3,5.19l1,-1.74c-1.19,-0.7 -2,-1.97 -2,-3.45 0,-2.21 1.79,-4 4,-4s4,1.79 4,4c0,1.48 -0.81,2.75 -2,3.45l1,1.74c1.79,-1.04 3,-2.97 3,-5.19zM12,3C6.48,3 2,7.48 2,13c0,3.7 2.01,6.92 4.99,8.65l1,-1.73C5.61,18.53 4,15.96 4,13c0,-4.42 3.58,-8 8,-8s8,3.58 8,8c0,2.96 -1.61,5.53 -4,6.92l1,1.73c2.99,-1.73 5,-4.95 5,-8.65 0,-5.52 -4.48,-10 -10,-10z")
    val Place = icon("M12,2C8.13,2 5,5.13 5,9c0,5.25 7,13 7,13s7,-7.75 7,-13c0,-3.87 -3.13,-7 -7,-7zM12,11.5c-1.38,0 -2.5,-1.12 -2.5,-2.5s1.12,-2.5 2.5,-2.5 2.5,1.12 2.5,2.5 -1.12,2.5 -2.5,2.5z")
    val Phone = icon("M16,1H8C6.3,1 5,2.3 5,4v16c0,1.7 1.3,3 3,3h8c1.7,0 3,-1.3 3,-3V4c0,-1.7 -1.3,-3 -3,-3zM12,21.5c-0.8,0 -1.4,-0.6 -1.4,-1.4s0.6,-1.4 1.4,-1.4 1.4,0.6 1.4,1.4 -0.6,1.4 -1.4,1.4zM17,17H7V4h10v13z")
}

@Composable
fun Words(text: String, size: TextUnit, weight: FontWeight = FontWeight.Bold, color: Color = LocalColors.current.ink, lines: Int = Int.MAX_VALUE, modifier: Modifier = Modifier) {
    Text(text, modifier, color = color, fontSize = size, fontWeight = weight, textAlign = TextAlign.Center, lineHeight = size * 1.25f,
        maxLines = lines, overflow = TextOverflow.Ellipsis)
}

private fun Modifier.press(source: MutableInteractionSource, onClick: () -> Unit) =
    clickable(interactionSource = source, indication = null, role = Role.Button, onClick = onClick)

@Composable
fun BigButton(@StringRes title: Int, icon: ImageVector? = null, filled: Boolean = true, onClick: () -> Unit) {
    val c = LocalColors.current
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val shape = RoundedCornerShape(24.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 68.dp).scale(if (pressed) 0.96f else 1f).clip(shape)
            .then(if (filled) Modifier.background(c.ink) else Modifier.border(2.5.dp, c.ink, shape))
            .press(source, onClick).padding(horizontal = 16.dp, vertical = 12.dp),
        Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
    ) {
        val on = if (filled) c.page else c.ink
        if (icon != null) Icon(icon, null, Modifier.size(26.dp), tint = on)
        Words(stringResource(title), 22.sp, color = on, lines = 1)
    }
}

@Composable
fun BigTile(@StringRes title: Int, icon: ImageVector, filled: Boolean, enabled: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val c = LocalColors.current
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val shape = RoundedCornerShape(36.dp)
    Column(
        modifier.fillMaxWidth().scale(if (pressed) 0.97f else 1f).alpha(if (enabled) 1f else 0.4f).clip(shape)
            .then(if (filled) Modifier.background(c.ink) else Modifier.border(3.dp, c.ink, shape))
            .clickable(source, null, enabled, role = Role.Button, onClick = onClick),
        Arrangement.spacedBy(10.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
    ) {
        val on = if (filled) c.page else c.ink
        Icon(icon, null, Modifier.size(84.dp), tint = on)
        Words(stringResource(title), 34.sp, FontWeight.Black, on, 1)
    }
}

@Composable
fun Avatar(name: String, size: Dp) {
    val c = LocalColors.current
    Box(Modifier.size(size).background(c.ink, CircleShape), Alignment.Center) {
        Words(name.trim().take(1).uppercase(), (size.value * 0.42f).sp, FontWeight.Black, c.page, 1)
    }
}

@Composable
fun Hint(icon: ImageVector, text: String, onClick: (() -> Unit)? = null) {
    val c = LocalColors.current
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.card)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(14.dp),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically,
    ) {
        Box(Modifier.size(48.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(icon, null, Modifier.size(26.dp), tint = c.page) }
        Text(text, color = c.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, lineHeight = 23.sp)
    }
}

@Composable
fun Pulse(size: Dp, center: @Composable () -> Unit) {
    val ink = LocalColors.current.ink
    val time by rememberInfiniteTransition(label = "pulse").animateFloat(0f, 1f, infiniteRepeatable(tween(2800, easing = LinearEasing), RepeatMode.Restart), label = "pulse")
    Box(Modifier.size(size), Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            for (i in 0..2) {
                val phase = (time + i / 3f) % 1f
                drawCircle(ink.copy(alpha = 0.35f * (1 - phase)), radius = this.size.minDimension / 2 * (0.38f + 0.62f * phase) - 3f, style = Stroke(2.5.dp.toPx()))
            }
        }
        center()
    }
}

@Composable
fun QrCode(text: String, modifier: Modifier) {
    val matrix = remember(text) {
        QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, mapOf(EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M, EncodeHintType.MARGIN to 0))
    }
    Box(modifier.aspectRatio(1f).clip(RoundedCornerShape(32.dp)).background(Color.White).border(1.dp, Color(0x22000000), RoundedCornerShape(32.dp)).padding(26.dp)) {
        Canvas(Modifier.fillMaxSize().semantics { contentDescription = "QR" }) {
            val cell = size.width / matrix.width
            for (y in 0 until matrix.height) for (x in 0 until matrix.width) {
                if (matrix.get(x, y)) drawRect(Color.Black, Offset(x * cell, y * cell), Size(ceil(cell), ceil(cell)))
            }
        }
    }
}

@Composable
fun Page(content: @Composable ColumnScope.() -> Unit) {
    val c = LocalColors.current
    Box(Modifier.fillMaxSize().background(c.page).safeDrawingPadding(), Alignment.TopCenter) {
        Column(Modifier.fillMaxSize().widthIn(max = 560.dp).padding(20.dp), Arrangement.spacedBy(18.dp), Alignment.CenterHorizontally, content)
    }
}

@Composable
fun BarqScreens(model: BarqModel, dark: Boolean, actions: Actions, startWithTips: Boolean = false) {
    CompositionLocalProvider(LocalColors provides if (dark) DarkColors else LightColors) {
        val transfer = model.transfer
        var tips by rememberSaveable { mutableStateOf(startWithTips) }
        if (transfer != null) TransferPage(transfer, model, actions) else if (tips) {
            BackHandler { tips = false }
            TipsPage(actions) { tips = false }
        } else when (val s = model.screen) {
            Screen.NeedPermission -> AskPage(R.string.permission_text, R.string.allow, actions.askPermission)
            Screen.Preparing -> Page {
                Spacer(Modifier.weight(1f))
                Pulse(260.dp) { Avatar(model.name, 110.dp) }
                Words(stringResource(R.string.getting_ready), 26.sp, FontWeight.Black)
                Spacer(Modifier.weight(1f))
            }
            is Screen.Trouble -> when (s.problem) {
                DirectNetwork.Problem.WIFI_OFF -> AskPage(R.string.wifi_off, R.string.turn_on_wifi, actions.openWifi)
                DirectNetwork.Problem.LOCATION_OFF -> AskPage(R.string.location_off, R.string.turn_on_location, actions.openLocation)
                DirectNetwork.Problem.FAILED -> AskPage(R.string.network_failed, R.string.try_again) { model.begin(restart = true) }
            }
            is Screen.Code -> CodePage(s, model, actions) { tips = true }
            is Screen.Linked -> LinkedPage(s, model, actions)
        }
    }
}

class Actions(
    val askPermission: () -> Unit,
    val openWifi: () -> Unit,
    val openLocation: () -> Unit,
    val pickPhotos: () -> Unit,
    val pickFiles: () -> Unit,
    val seePhotos: (Transfer) -> Unit,
    val seeFiles: () -> Unit,
)

@Composable
private fun AskPage(@StringRes text: Int, @StringRes button: Int, onClick: () -> Unit) = Page {
    val c = LocalColors.current
    Spacer(Modifier.weight(1f))
    Box(Modifier.size(140.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(Icons.Bolt, null, Modifier.size(76.dp), tint = c.page) }
    Words(stringResource(text), 24.sp)
    Spacer(Modifier.weight(1f))
    BigButton(button, onClick = onClick)
}

@Composable
private fun CodePage(screen: Screen.Code, model: BarqModel, actions: Actions, showTips: () -> Unit) = Page {
    Words(stringResource(R.string.show_code), 32.sp, FontWeight.Black)
    Spacer(Modifier.weight(1f))
    QrCode(screen.text, Modifier.widthIn(max = 330.dp).fillMaxWidth(0.88f))
    if (model.waiting.isNotEmpty()) Words(stringResource(R.string.files_waiting, model.waiting.size), 20.sp)
    Spacer(Modifier.weight(1f))
    if (!screen.fast || model.tornApart) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi)
    Hint(Icons.Phone, stringResource(R.string.show_code_hint))
    val c = LocalColors.current
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(CircleShape).background(c.card).clickable(role = Role.Button, onClick = showTips).padding(horizontal = 20.dp),
        Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
    ) {
        Icon(Icons.Bolt, null, Modifier.size(22.dp), tint = c.ink)
        Words(stringResource(R.string.top_speed), 18.sp, lines = 1)
    }
}

/** What to switch on and off for the best speed. Whatever Barq can see for itself gets a check mark. */
@Composable
private fun TipsPage(actions: Actions, close: () -> Unit) = Page {
    val c = LocalColors.current
    val context = LocalContext.current
    // Looked up again every time the person comes back from the settings.
    var looked by remember { mutableIntStateOf(0) }
    LifecycleResumeEffect(Unit) { looked++; onPauseOrDispose { } }
    val on = remember(looked) { context.getSystemService(WifiManager::class.java).isWifiEnabled }
    val joined = remember(looked) { onRouter(context) }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Text(stringResource(R.string.top_speed), Modifier.weight(1f), color = c.ink, fontSize = 32.sp, fontWeight = FontWeight.Black, lineHeight = 38.sp)
        val label = stringResource(R.string.close)
        Box(Modifier.size(50.dp).clip(CircleShape).background(c.card).clickable(role = Role.Button, onClick = close).semantics { contentDescription = label }, Alignment.Center) {
            Icon(Icons.Close, null, Modifier.size(24.dp), tint = c.ink)
        }
    }
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), Arrangement.spacedBy(12.dp)) {
        Tip(Icons.Wifi, R.string.turn_on_wifi, R.string.tip_wifi, on, actions.openWifi.takeIf { !on })
        Tip(Icons.Bolt, R.string.tip_leave, R.string.tip_leave_text, !joined, actions.openWifi.takeIf { joined })
        Tip(Icons.Hotspot, R.string.tip_hotspot, R.string.tip_hotspot_text)
        Tip(Icons.Phone, R.string.tip_close, R.string.tip_close_text)
        if (Build.VERSION.SDK_INT < 33) Tip(Icons.Place, R.string.turn_on_location, R.string.tip_location_text)
    }
}

@Composable
private fun Tip(icon: ImageVector, @StringRes title: Int, @StringRes detail: Int, done: Boolean = false, onClick: (() -> Unit)? = null) {
    val c = LocalColors.current
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.card)
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier).padding(16.dp),
        Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(48.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(if (done) Icons.Check else icon, null, Modifier.size(26.dp), tint = c.page) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Text(stringResource(title), color = c.ink, fontSize = 19.sp, fontWeight = FontWeight.Bold, lineHeight = 25.sp)
            Text(stringResource(detail), color = c.muted, fontSize = 16.sp, fontWeight = FontWeight.Medium, lineHeight = 22.sp)
        }
    }
}

/** Joined to a router, as opposed to only our own direct network. */
@Suppress("DEPRECATION")
private fun onRouter(context: Context): Boolean {
    val manager = context.getSystemService(ConnectivityManager::class.java)
    return manager.allNetworks.any {
        val caps = manager.getNetworkCapabilities(it)
        caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }
}

@Composable
private fun LinkedPage(screen: Screen.Linked, model: BarqModel, actions: Actions) = Page {
    val c = LocalColors.current
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Avatar(screen.name, 60.dp)
        Column(Modifier.weight(1f)) {
            Text(screen.name, color = c.ink, fontSize = 24.sp, fontWeight = FontWeight.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(stringResource(if (screen.lost) R.string.reconnecting else R.string.connected), color = c.muted, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
        }
        val label = stringResource(R.string.disconnect)
        Box(Modifier.size(50.dp).clip(CircleShape).background(c.card).clickable(role = Role.Button) { model.disconnect() }.semantics { contentDescription = label }, Alignment.Center) {
            Icon(Icons.Close, null, Modifier.size(24.dp), tint = c.ink)
        }
    }
    BigTile(R.string.photos, Icons.Photo, true, !screen.lost, Modifier.weight(1f), actions.pickPhotos)
    BigTile(R.string.files, Icons.Folder, false, !screen.lost, Modifier.weight(1f), actions.pickFiles)
    if (model.tornApart) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi)
    else Hint(Icons.Down, stringResource(R.string.receive_hint))
}

@Composable
private fun TransferPage(t: Transfer, model: BarqModel, actions: Actions) {
    if (t.error == null) {
        key(t.id) {
            MotionPage(t, model, { TransferWords(t, it) }) {
                if (t.tip && !t.finished) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi)
                TransferButtons(t, model, actions)
            }
        }
        return
    }
    Page {
        val c = LocalColors.current
        Avatar(t.peer, 58.dp)
        Words(t.peer, 17.sp, FontWeight.SemiBold, lines = 1)
        Spacer(Modifier.weight(1f))
        Box(Modifier.size(170.dp).border(6.dp, c.ink, CircleShape), Alignment.Center) { Icon(Icons.Alert, null, Modifier.size(90.dp), tint = c.ink) }
        Words(stringResource(t.error), 24.sp)
        Spacer(Modifier.weight(1f))
        TransferButtons(t, model, actions)
    }
}

@Composable
private fun TransferWords(t: Transfer, motion: Motion) {
    val c = LocalColors.current
    val context = LocalContext.current
    when {
        t.waiting -> Words(stringResource(R.string.starting), 26.sp, FontWeight.Black)
        motion.revealed -> {
            val count = if (t.count == 1) stringResource(R.string.one_file) else stringResource(R.string.n_files, t.count)
            Words(stringResource(if (t.sending) R.string.done else R.string.its_here), 42.sp, FontWeight.Black, lines = 1)
            Words(stringResource(if (t.sending) R.string.to_name else R.string.from_name, t.peer), 19.sp, FontWeight.SemiBold, c.muted, 1)
            Words(count + " · " + Formatter.formatShortFileSize(context, t.total) + " · " + speed(t.average), 18.sp, FontWeight.SemiBold)
        }
        else -> {
            Words("${motion.percent}%", 64.sp, FontWeight.Black, lines = 1)
            when {
                t.reconnecting -> Words(stringResource(R.string.hold_on), 20.sp)
                t.saving -> Words(stringResource(R.string.saving), 20.sp)
                t.done -> Words(stringResource(R.string.almost_done), 20.sp, FontWeight.SemiBold, c.muted, 1)
                t.speed < 50_000 -> Words(stringResource(R.string.starting), 20.sp, FontWeight.SemiBold, c.muted, 1)
                else -> Words(speed(t.speed) + "  ·  " + timeLeft((t.total - t.moved) / t.speed), 20.sp, FontWeight.SemiBold, c.muted, 1)
            }
        }
    }
}

@Composable
private fun TransferButtons(t: Transfer, model: BarqModel, actions: Actions) {
    when {
        t.done -> {
            if (!t.sending && t.photos > 0) BigButton(R.string.see_photos, Icons.Photo, false) { actions.seePhotos(t) }
            if (!t.sending && t.files > 0) BigButton(R.string.see_files, Icons.Folder, false, actions.seeFiles)
            BigButton(R.string.ok) { model.dismiss() }
        }
        t.error != null -> {
            if (t.sending) {
                BigButton(R.string.try_again) { model.retry() }
                BigButton(R.string.close, filled = false) { model.dismiss() }
            } else {
                BigButton(R.string.ok) { model.dismiss() }
            }
        }
        else -> BigButton(R.string.stop, Icons.Close, false) { model.stop() }
    }
}

private fun speed(bytesPerSecond: Double): String {
    val mb = bytesPerSecond / 1e6
    // Kept left to right so the unit doesn't jump around in Arabic.
    return "\u2066" + (if (mb >= 1) String.format(Locale.US, if (mb >= 100) "%.0f MB/s" else "%.1f MB/s", mb) else String.format(Locale.US, "%.0f KB/s", maxOf(0.0, bytesPerSecond / 1e3))) + "\u2069"
}

@Composable
private fun timeLeft(seconds: Double): String = when {
    seconds < 5 -> stringResource(R.string.almost_done)
    seconds < 60 -> stringResource(R.string.seconds_left, (ceil(seconds / 5) * 5).toInt())
    seconds <= 60 -> stringResource(R.string.one_minute_left)
    else -> stringResource(R.string.minutes_left, ceil(seconds / 60).toInt())
}
