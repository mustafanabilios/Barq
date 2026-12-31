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
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.google.zxing.BarcodeFormat
import com.mustafanabil.barq.engine.Greeting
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

    val Up = icon("M10.5,21h3V9.8l4.4,4.4 2.1,-2.1L12,4l-8,8.1 2.1,2.1 4.4,-4.4z")
    val Back = icon("M15.6,3.6L17.7,5.7 11.4,12l6.3,6.3 -2.1,2.1L7.2,12z")
    val Code = icon("M3,3h8v8H3zM5.4,5.4v3.2h3.2V5.4zM13,3h8v8h-8zM15.4,5.4v3.2h3.2V5.4zM3,13h8v8H3zM5.4,15.4v3.2h3.2v-3.2zM13,13h3v3h-3zM18,13h3v3h-3zM15.5,15.5h3v3h-3zM13,18h3v3h-3zM18,18h3v3h-3z")
    val Gift = icon("M20,6h-2.2c0.1,-0.3 0.2,-0.7 0.2,-1 0,-1.7 -1.3,-3 -3,-3 -1.1,0 -2,0.5 -2.5,1.3L12,4l-0.5,-0.7C11,2.5 10.1,2 9,2 7.3,2 6,3.3 6,5c0,0.3 0.1,0.7 0.2,1H4C2.9,6 2,6.9 2,8v11c0,1.1 0.9,2 2,2h16c1.1,0 2,-0.9 2,-2V8c0,-1.1 -0.9,-2 -2,-2zM15,4c0.6,0 1,0.4 1,1s-0.4,1 -1,1 -1,-0.4 -1,-1 0.4,-1 1,-1zM9,4c0.6,0 1,0.4 1,1s-0.4,1 -1,1 -1,-0.4 -1,-1 0.4,-1 1,-1zM20,19H4v-2h16v2zM20,14H4V8h16v6z")
    val Share = icon("M18,16.1c-0.8,0 -1.4,0.3 -2,0.8l-7.1,-4.2c0,-0.2 0.1,-0.5 0.1,-0.7s0,-0.5 -0.1,-0.7L16,7.2c0.5,0.5 1.2,0.8 2,0.8 1.7,0 3,-1.3 3,-3s-1.3,-3 -3,-3 -3,1.3 -3,3c0,0.2 0,0.5 0.1,0.7L8,9.8C7.5,9.3 6.8,9 6,9c-1.7,0 -3,1.3 -3,3s1.3,3 3,3c0.8,0 1.5,-0.3 2,-0.8l7.1,4.2c0,0.2 -0.1,0.4 -0.1,0.6 0,1.6 1.3,2.9 2.9,2.9s2.9,-1.3 2.9,-2.9 -1.2,-2.9 -2.8,-2.9z")
    val Bluetooth = icon("M17.7,7.7L12,2h-1v7.6L6.4,5 5,6.4l5.6,5.6L5,17.6 6.4,19l4.6,-4.6V22h1l5.7,-5.7 -4.3,-4.3zM13,5.8l1.9,1.9L13,9.6zM14.9,16.3L13,18.2v-3.8z")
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
    val Stack = icon("M3,6L1,6v14c0,1.1 0.9,2 2,2h14v-2L3,20L3,6zM21,2L7,2c-1.1,0 -2,0.9 -2,2v12c0,1.1 0.9,2 2,2h14c1.1,0 2,-0.9 2,-2L23,4c0,-1.1 -0.9,-2 -2,-2zM8.5,14l2.8,-3.6 2,2.4 2.9,-3.8L20,14z")
    val Video = icon("M17,10.5V7c0,-0.6 -0.4,-1 -1,-1H4c-0.6,0 -1,0.4 -1,1v10c0,0.6 0.4,1 1,1h12c0.6,0 1,-0.4 1,-1v-3.5l4,4v-11l-4,4z")
    val Again = icon("M17.65,6.35C16.2,4.9 14.21,4 12,4c-4.42,0 -7.99,3.58 -7.99,8s3.57,8 7.99,8c3.73,0 6.84,-2.55 7.73,-6h-2.08c-0.82,2.33 -3.04,4 -5.65,4 -3.31,0 -6,-2.69 -6,-6s2.69,-6 6,-6c1.66,0 3.14,0.69 4.22,1.78L13,11h7V4l-2.35,2.35z")
    val Star = icon("M12,1.5c1.1,6 4.5,9.4 10.5,10.5 -6,1.1 -9.4,4.5 -10.5,10.5 -1.1,-6 -4.5,-9.4 -10.5,-10.5C7.5,10.9 10.9,7.5 12,1.5z")
    val Plug = icon("M16,7V3h-2v4h-4V3H8v4C6.9,7 6,7.9 6,9v5.5L9.5,18v3h5v-3l3.5,-3.5V9c0,-1.1 -0.9,-2 -2,-2z")
    val On = icon("M12,2C6.5,2 2,6.5 2,12s4.5,10 10,10 10,-4.5 10,-10S17.5,2 12,2zM10,17l-5,-5 1.9,-1.9 3.1,3.1 7.1,-7.1L19,8l-9,9z")
    val Off = icon("M12,2C6.5,2 2,6.5 2,12s4.5,10 10,10 10,-4.5 10,-10S17.5,2 12,2zM12,19.6c-4.2,0 -7.6,-3.4 -7.6,-7.6S7.8,4.4 12,4.4s7.6,3.4 7.6,7.6 -3.4,7.6 -7.6,7.6z")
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

/** Small phones: everything gets a bit smaller, so that each screen fits without scrolling. */
@Composable
private fun fit(size: Dp): Dp = if (LocalConfiguration.current.screenHeightDp < 700) size * 0.7f else size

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

/** As big as there is room for, and never on top of what is around it. */
@Composable
private fun ColumnScope.CodeInTheMiddle(text: String) = BoxWithConstraints(Modifier.weight(1f).fillMaxWidth(), Alignment.Center) {
    QrCode(text, Modifier.size(minOf(maxWidth * 0.88f, maxHeight, 330.dp)))
}

@Composable
fun Page(back: (() -> Unit)? = null, @StringRes title: Int? = null, content: @Composable ColumnScope.() -> Unit) {
    val c = LocalColors.current
    Box(Modifier.fillMaxSize().background(c.page).safeDrawingPadding(), Alignment.TopCenter) {
        Column(Modifier.fillMaxSize().widthIn(max = 560.dp).padding(20.dp), Arrangement.spacedBy(18.dp), Alignment.CenterHorizontally) {
            if (back != null) Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
                val label = stringResource(R.string.back)
                Box(Modifier.size(50.dp).clip(CircleShape).background(c.card).clickable(role = Role.Button, onClick = back).semantics { contentDescription = label }, Alignment.Center) {
                    val turned = LocalLayoutDirection.current == LayoutDirection.Rtl
                    Icon(Icons.Back, null, Modifier.size(24.dp).scale(if (turned) -1f else 1f, 1f), tint = c.ink)
                }
                if (title != null) Text(stringResource(title), color = c.ink, fontSize = 34.sp, fontWeight = FontWeight.Black, lineHeight = 40.sp)
            }
            content()
        }
    }
}

@Composable
fun BarqScreens(model: BarqModel, dark: Boolean, actions: Actions, startWithTips: Boolean = false, news: Boolean = false, newsSeen: () -> Unit = {}) {
    CompositionLocalProvider(LocalColors provides if (dark) DarkColors else LightColors) {
        val transfer = model.transfer
        var tips by rememberSaveable { mutableStateOf(startWithTips) }
        if (transfer != null) {
            if (transfer.move != null) MovePage(transfer, transfer.move, model, actions) else TransferPage(transfer, model, actions)
        } else if (news) {
            BackHandler(onBack = newsSeen)
            NewsPage(newsSeen)
        } else if (model.question != null) {
            QuestionPage(model.question!!, model)
        } else if (model.showLibrary && (model.screen is Screen.Linked || model.screen == Screen.SendWhat)) {
            LibraryPage(model, actions)
        } else if (tips) {
            BackHandler { tips = false }
            TipsPage(actions) { tips = false }
        } else when (val s = model.screen) {
            Screen.Home -> HomePage(model) { tips = true }
            Screen.SendWhat -> Page(model::back, R.string.what_to_send) {
                BigTile(R.string.photos, Icons.Photo, true, true, Modifier.weight(1f), actions.pickPhotos)
                BigTile(R.string.files, Icons.Folder, false, true, Modifier.weight(1f), actions.pickFiles)
                SmallPill(R.string.all_photos, Icons.Stack) { model.showLibrary = true }
            }
            Screen.SendWho -> WhoPage(model, actions)
            Screen.Receive -> ReceivePage(model, actions)
            is Screen.Joining -> JoiningPage(s, model)
            Screen.Preparing -> if (!model.allowed) PermissionPage(model::back, actions) else Page(model::back) {
                Spacer(Modifier.weight(1f))
                Pulse(fit(260.dp)) { Avatar(model.name, fit(110.dp)) }
                Words(stringResource(R.string.getting_ready), 26.sp, FontWeight.Black)
                Spacer(Modifier.weight(1f))
            }
            is Screen.Gift -> GiftPage(s, model, actions)
            is Screen.Trouble -> Page(model::back) { TroubleWords(s.problem, actions, model::tryAgain) }
            is Screen.Code -> CodePage(s, model, actions) { tips = true }
            is Screen.Linked -> LinkedPage(s, model, actions)
        }
    }
}

class Actions(
    val askPermission: () -> Unit,
    val openWifi: () -> Unit,
    val openLocation: () -> Unit,
    val openBluetooth: () -> Unit,
    /** Android's question, unless the person has already answered it. */
    val askOnce: () -> Unit,
    val pickPhotos: () -> Unit,
    val pickFiles: () -> Unit,
    val askLibrary: () -> Unit,
    val shareBarq: () -> Unit,
    val seePhotos: (Transfer) -> Unit,
    val seeFiles: () -> Unit,
)

/** One thing the person has to do first: a sign, one sentence, one button. */
@Composable
private fun ColumnScope.Ask(@StringRes text: Int, @StringRes button: Int, icon: ImageVector = Icons.Bolt, onClick: () -> Unit) {
    val c = LocalColors.current
    Spacer(Modifier.weight(1f))
    Box(Modifier.size(140.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(icon, null, Modifier.size(76.dp), tint = c.page) }
    Words(stringResource(text), 24.sp)
    Spacer(Modifier.weight(1f))
    BigButton(button, onClick = onClick)
}

@Composable
private fun ColumnScope.TroubleWords(problem: DirectNetwork.Problem, actions: Actions, tryAgain: () -> Unit) = when (problem) {
    DirectNetwork.Problem.WIFI_OFF -> Ask(R.string.wifi_off, R.string.turn_on_wifi, Icons.Wifi, actions.openWifi)
    DirectNetwork.Problem.LOCATION_OFF -> Ask(R.string.location_off, R.string.turn_on_location, Icons.Place, actions.openLocation)
    DirectNetwork.Problem.BLUETOOTH_OFF -> Ask(R.string.bluetooth_off, R.string.turn_on_bluetooth, Icons.Bluetooth, actions.openBluetooth)
    DirectNetwork.Problem.FAILED -> Ask(R.string.network_failed, R.string.try_again, onClick = tryAgain)
}

@Composable
private fun PermissionPage(back: () -> Unit, actions: Actions) = Page(back) {
    LaunchedEffect(Unit) { actions.askOnce() }
    Ask(R.string.permission_text, R.string.allow, onClick = actions.askPermission)
}

/** Two giant buttons, the same as on the iPhone. */
@Composable
private fun HomePage(model: BarqModel, showTips: () -> Unit) = Page {
    val c = LocalColors.current
    Row(Modifier.heightIn(min = 44.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        Icon(Icons.Bolt, null, Modifier.size(26.dp), tint = c.ink)
        Words(stringResource(R.string.app_name), 24.sp, FontWeight.Black)
    }
    model.notice?.let { Hint(Icons.Alert, stringResource(it)) }
    BigTile(R.string.send, Icons.Up, true, true, Modifier.weight(1f)) { model.chooseWhat() }
    BigTile(R.string.receive, Icons.Down, false, true, Modifier.weight(1f)) { model.openReceive() }
    BigButton(R.string.with_iphone, Icons.Code, false) { model.showCode() }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
        SmallPill(R.string.give_barq, Icons.Gift, modifier = Modifier.weight(1f), small = true) { model.give() }
        SmallPill(R.string.top_speed, Icons.Bolt, modifier = Modifier.weight(1f), small = true, onClick = showTips)
    }
}

/** Two codes for the camera of a phone that doesn't have Barq: the first lets it in, the second hands Barq over. */
@Composable
private fun GiftPage(gift: Screen.Gift, model: BarqModel, actions: Actions) = Page(model::back) {
    val c = LocalColors.current
    if (gift.step == 3) {
        Spacer(Modifier.weight(1f))
        Box(Modifier.size(fit(170.dp)).background(c.ink, CircleShape), Alignment.Center) { Icon(Icons.Check, null, Modifier.size(fit(100.dp)), tint = c.page) }
        Words(stringResource(R.string.give_3), 34.sp, FontWeight.Black)
        Words(stringResource(R.string.give_3_text), 21.sp, FontWeight.SemiBold, c.muted)
        Spacer(Modifier.weight(1f))
        BigButton(R.string.ok) { model.endGift() }
        return@Page
    }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Box(Modifier.size(52.dp).background(c.ink, CircleShape), Alignment.Center) { Words(number(gift.step), 26.sp, FontWeight.Black, c.page, 1) }
        Text(stringResource(if (gift.step == 1) R.string.give_1 else R.string.give_2), Modifier.weight(1f), color = c.ink, fontSize = 23.sp, fontWeight = FontWeight.Black, lineHeight = 29.sp)
    }
    CodeInTheMiddle(if (gift.step == 1) gift.wifi else gift.page)
    if (gift.step == 1) {
        BigButton(R.string.next, filled = false) { model.nextGiftStep() }
        SmallPill(R.string.other_way, Icons.Share, onClick = actions.shareBarq)
    } else {
        if (gift.part > 0f) Box(Modifier.fillMaxWidth().heightIn(min = 16.dp).clip(CircleShape).background(c.card)) {
            Box(Modifier.fillMaxWidth(gift.part.coerceIn(0.02f, 1f)).heightIn(min = 16.dp).clip(CircleShape).background(c.ink))
        } else Words("\u2066" + gift.page.removePrefix("http://") + "\u2069", 20.sp, lines = 1)
        Hint(Icons.Phone, stringResource(R.string.give_2_hint))
    }
}

/** What is about to be sent, in one short line. */
@Composable
private fun Load(files: Int, bytes: Long, everything: Boolean) {
    val c = LocalColors.current
    val size = if (bytes > 0) " · " + Formatter.formatShortFileSize(LocalContext.current, bytes) else ""
    Row(Modifier.clip(CircleShape).background(c.card).padding(horizontal = 18.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Icon(if (everything) Icons.Stack else Icons.Folder, null, Modifier.size(20.dp), tint = c.ink)
        Words(when {
            everything -> stringResource(R.string.n_photos, number(files))
            files == 1 -> stringResource(R.string.one_file)
            else -> stringResource(R.string.n_files, files)
        } + size, 17.sp, lines = 1)
    }
}

/** The phones nearby that are ready. One tap, and it goes. */
@Composable
private fun WhoPage(model: BarqModel, actions: Actions) {
    if (!model.allowed) return PermissionPage(model::back, actions)
    Page(model::back, R.string.who_gets_it) {
        val trouble = model.doorTrouble
        if (trouble != null) return@Page TroubleWords(trouble, actions, model::look)
        val all = model.everything
        val library = model.library
        if (all != null && library != null) {
            val chosen = remember(library, all) { library.filter { if (it.video) all.second else all.first } }
            Load(chosen.size, chosen.sumOf { it.size }, true)
        } else {
            Load(model.waiting.size, 0, false)
        }
        if (model.nearby.isEmpty()) {
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth(), Alignment.Center) {
                val size = minOf(250.dp, maxHeight)
                Pulse(size) { Icon(Icons.Phone, null, Modifier.size(size * 0.32f), tint = LocalColors.current.ink) }
            }
            Words(stringResource(R.string.open_receive), 22.sp)
            if (model.notice == null) Hint(Icons.Gift, stringResource(R.string.no_barq)) { model.give() }
        } else {
            LazyVerticalGrid(GridCells.Adaptive(140.dp), Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(24.dp)) {
                items(model.nearby, key = { it.id }) { phone ->
                    val source = remember { MutableInteractionSource() }
                    val pressed by source.collectIsPressedAsState()
                    Column(Modifier.scale(if (pressed) 0.94f else 1f).press(source) { model.choose(phone) }.padding(vertical = 8.dp),
                        Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                        Avatar(phone.name, fit(120.dp))
                        Words(phone.name, 21.sp, lines = 2)
                    }
                }
            }
            Words(stringResource(R.string.tap_person), 22.sp)
        }
        model.notice?.let { Hint(Icons.Alert, stringResource(it)) }
        BigButton(R.string.with_iphone, Icons.Code, false) { model.showCode() }
    }
}

/** This phone is ready. Nothing to do here but wait. */
@Composable
private fun ReceivePage(model: BarqModel, actions: Actions) {
    if (!model.allowed) return PermissionPage(model::back, actions)
    Page(model::back, R.string.ready) {
        val trouble = model.doorTrouble
        if (trouble != null) {
            TroubleWords(trouble, actions, model::look)
        } else {
            Spacer(Modifier.weight(1f))
            Pulse(fit(280.dp)) { Avatar(model.name, fit(116.dp)) }
            Words(model.name, 26.sp, FontWeight.Black, lines = 1)
            Words(stringResource(R.string.open_send), 22.sp, color = LocalColors.current.muted)
            Spacer(Modifier.weight(1f))
        }
        model.notice?.let { Hint(Icons.Alert, stringResource(it)) }
        BigButton(R.string.with_iphone, Icons.Code, false) { model.showCode() }
    }
}

@Composable
private fun JoiningPage(screen: Screen.Joining, model: BarqModel) = Page {
    Spacer(Modifier.weight(1f))
    Pulse(fit(280.dp)) { Avatar(screen.name, fit(116.dp)) }
    Words(screen.name, 28.sp, FontWeight.Black, lines = 1)
    Words(if (screen.asking) stringResource(R.string.waiting_yes, screen.name) else stringResource(R.string.connecting), 22.sp, color = LocalColors.current.muted)
    Spacer(Modifier.weight(1f))
    BigButton(R.string.stop, Icons.Close, false) { model.stopJoining() }
}

/** "Sara wants to send you 12 files." Yes or no. */
@Composable
private fun QuestionPage(ask: Greeting.Ask, model: BarqModel) = Page {
    val c = LocalColors.current
    Spacer(Modifier.weight(1f))
    Avatar(ask.name, fit(150.dp))
    Words(ask.name, 34.sp, FontWeight.Black, lines = 2)
    Words(stringResource(if (ask.everything) R.string.wants_to_move else R.string.wants_to_send), 22.sp, FontWeight.SemiBold, c.muted)
    Load(ask.files, ask.bytes, ask.everything)
    Spacer(Modifier.weight(1f))
    BigButton(R.string.yes_get_it, Icons.Check) { model.answer(true) }
    BigButton(R.string.no, filled = false) { model.answer(false) }
}

@Composable
private fun CodePage(screen: Screen.Code, model: BarqModel, actions: Actions, showTips: () -> Unit) = Page(model::back) {
    Words(stringResource(R.string.show_code), 32.sp, FontWeight.Black)
    CodeInTheMiddle(screen.text)
    if (model.waiting.isNotEmpty()) Words(stringResource(R.string.files_waiting, model.waiting.size), 20.sp)
    if (model.oldRadio) Hint(Icons.Bolt, stringResource(R.string.old_wifi))
    else if (!screen.fast || model.tornApart) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi)
    Hint(Icons.Phone, stringResource(R.string.show_code_hint))
    SmallPill(R.string.top_speed, Icons.Bolt, onClick = showTips)
}

@Composable
private fun SmallPill(@StringRes title: Int, icon: ImageVector, enabled: Boolean = true, modifier: Modifier = Modifier, small: Boolean = false, onClick: () -> Unit) {
    val c = LocalColors.current
    Row(
        modifier.fillMaxWidth().heightIn(min = 52.dp).alpha(if (enabled) 1f else 0.4f).clip(CircleShape).background(c.card)
            .clickable(enabled, role = Role.Button, onClick = onClick).padding(horizontal = if (small) 12.dp else 20.dp),
        Arrangement.spacedBy(if (small) 7.dp else 10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
    ) {
        Icon(icon, null, Modifier.size(22.dp), tint = c.ink)
        Words(stringResource(title), if (small) 15.sp else 18.sp, lines = if (small) 2 else 1)
    }
}

@Composable
private fun Head(@StringRes title: Int, close: () -> Unit) {
    val c = LocalColors.current
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Text(stringResource(title), Modifier.weight(1f), color = c.ink, fontSize = 32.sp, fontWeight = FontWeight.Black, lineHeight = 38.sp)
        val label = stringResource(R.string.close)
        Box(Modifier.size(50.dp).clip(CircleShape).background(c.card).clickable(role = Role.Button, onClick = close).semantics { contentDescription = label }, Alignment.Center) {
            Icon(Icons.Close, null, Modifier.size(24.dp), tint = c.ink)
        }
    }
}

/** The version [NewsPage] is about. Rewritten for each version; scripts/strings.py compares it with the app's. */
const val NEWS_VERSION = "1.4"

/** What changed, once after every update. */
@Composable
private fun NewsPage(close: () -> Unit) = Page {
    val c = LocalColors.current
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), Arrangement.spacedBy(22.dp), Alignment.CenterHorizontally) {
        Box(Modifier.padding(top = 14.dp).size(96.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(Icons.Bolt, null, Modifier.size(50.dp), tint = c.page) }
        Words(stringResource(R.string.whats_new), 40.sp, FontWeight.Black)
        Words("Barq $NEWS_VERSION", 18.sp, FontWeight.SemiBold, c.muted)
        NewsRow(Icons.Bolt, R.string.news_1, R.string.news_1_text)
        NewsRow(Icons.Stack, R.string.news_2, R.string.news_2_text)
        NewsRow(Icons.Gift, R.string.news_4, R.string.news_4_text)
        NewsRow(Icons.Star, R.string.news_3, R.string.news_3_text)
    }
    BigButton(R.string.lets_go, onClick = close)
}

@Composable
private fun NewsRow(icon: ImageVector, @StringRes title: Int, @StringRes text: Int) {
    val c = LocalColors.current
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(16.dp), Alignment.Top) {
        Box(Modifier.size(50.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(icon, null, Modifier.size(26.dp), tint = c.page) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Text(stringResource(title), color = c.ink, fontSize = 20.sp, fontWeight = FontWeight.Bold, lineHeight = 26.sp)
            Text(stringResource(text), color = c.muted, fontSize = 17.sp, fontWeight = FontWeight.Medium, lineHeight = 23.sp)
        }
    }
}

/** Everything in the gallery, with two switches and one button. */
@Composable
private fun LibraryPage(model: BarqModel, actions: Actions) = Page {
    val context = LocalContext.current
    var allowed by remember { mutableStateOf(model.library != null || Library.allowed(context)) }
    // Again every time the person comes back from Android's question or the settings.
    LifecycleResumeEffect(Unit) {
        if (Library.allowed(context)) { allowed = true; model.readLibrary() }
        onPauseOrDispose { }
    }
    var photos by rememberSaveable { mutableStateOf(true) }
    var videos by rememberSaveable { mutableStateOf(true) }
    var onlyNew by rememberSaveable { mutableStateOf(true) }
    Head(R.string.all_photos) { model.showLibrary = false }
    val all = model.library
    when {
        !allowed -> {
            Spacer(Modifier.weight(1f))
            Hint(Icons.Stack, stringResource(R.string.photos_permission))
            Spacer(Modifier.weight(1f))
            BigButton(R.string.allow, onClick = actions.askLibrary)
        }
        all == null -> {
            Spacer(Modifier.weight(1f))
            Pulse(250.dp) { Icon(Icons.Stack, null, Modifier.size(80.dp), tint = LocalColors.current.ink) }
            Words(stringResource(R.string.looking), 24.sp)
            Spacer(Modifier.weight(1f))
        }
        model.nothingNew || model.oldPhone -> {
            Spacer(Modifier.weight(1f))
            Hint(if (model.oldPhone) Icons.Alert else Icons.Check, stringResource(if (model.oldPhone) R.string.err_update else R.string.nothing_new))
            Spacer(Modifier.weight(1f))
            if (model.nothingNew) BigButton(R.string.send_again, filled = false) { model.nothingNew = false; model.moveAll(photos, videos, onlyNew = false) }
            BigButton(R.string.ok) { model.nothingNew = false; model.oldPhone = false; model.showLibrary = false }
        }
        else -> {
            val counts = remember(all) { all.count { !it.video } to all.count { it.video } }
            val units = remember(all, photos, videos) { all.sumOf { if (if (it.video) videos else photos) it.size else 0L } }
            CountTile(counts.first, R.string.photos, Icons.Photo, photos, Modifier.weight(1f)) { photos = !photos }
            CountTile(counts.second, R.string.videos, Icons.Video, videos, Modifier.weight(1f)) { videos = !videos }
            if (units > 0) Words(Formatter.formatShortFileSize(context, units) + " · ≈ " + minutes(units / 38e6), 18.sp, FontWeight.SemiBold)
            Hint(Icons.Plug, stringResource(R.string.plug_in))
            if (model.hasMovedBefore) Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(role = Role.Checkbox) { onlyNew = !onlyNew }.padding(8.dp),
                Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
            ) {
                Icon(if (onlyNew) Icons.On else Icons.Off, null, Modifier.size(28.dp), tint = LocalColors.current.ink)
                Text(stringResource(R.string.only_new), color = LocalColors.current.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            }
            if (units > 0) BigButton(R.string.send) { model.shareAll(photos, videos, onlyNew) }
        }
    }
}

@Composable
private fun CountTile(count: Int, @StringRes title: Int, icon: ImageVector, on: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val c = LocalColors.current
    val shape = RoundedCornerShape(36.dp)
    Row(
        modifier.fillMaxWidth().alpha(if (on) 1f else 0.35f).clip(shape).border(3.dp, c.ink, shape).clickable(role = Role.Checkbox, onClick = onClick).padding(horizontal = 22.dp),
        Arrangement.spacedBy(16.dp), Alignment.CenterVertically,
    ) {
        Icon(icon, null, Modifier.size(52.dp), tint = c.ink)
        Column(Modifier.weight(1f)) {
            Text(number(count), color = c.ink, fontSize = 42.sp, fontWeight = FontWeight.Black, maxLines = 1)
            Text(stringResource(title), color = c.muted, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        }
        Icon(if (on) Icons.On else Icons.Off, null, Modifier.size(36.dp), tint = c.ink)
    }
}

/** "18 min", in the language of the app. */
private fun minutes(seconds: Double): String =
    android.icu.text.MeasureFormat.getInstance(Locale.getDefault(), android.icu.text.MeasureFormat.FormatWidth.SHORT)
        .format(android.icu.util.Measure(maxOf(1, ceil(seconds / 60).toInt()), android.icu.util.MeasureUnit.MINUTE))

private fun number(n: Int): String = java.text.NumberFormat.getIntegerInstance().format(n)

/** A move can take an hour, so its screen is quiet: a ring, how many, how long. The phone stays cooler, and so faster. */
@Composable
private fun MovePage(t: Transfer, move: Transfer.Move, model: BarqModel, actions: Actions) = Page {
    val c = LocalColors.current
    Avatar(t.peer, 58.dp)
    Words(t.peer, 17.sp, FontWeight.SemiBold, lines = 1)
    Spacer(Modifier.weight(1f))
    when {
        t.error != null -> {
            Box(Modifier.size(150.dp).border(6.dp, c.ink, CircleShape), Alignment.Center) { Icon(Icons.Alert, null, Modifier.size(80.dp), tint = c.ink) }
            Words(stringResource(t.error), 24.sp)
            if (move.done > 0) Hint(Icons.Check, stringResource(R.string.already_there, number(move.done)))
        }
        t.done -> {
            Box(Modifier.size(170.dp).background(c.ink, CircleShape), Alignment.Center) { Icon(Icons.Check, null, Modifier.size(100.dp), tint = c.page) }
            Words(stringResource(if (t.sending) R.string.done else R.string.its_here), 42.sp, FontWeight.Black, lines = 1)
            Words(stringResource(R.string.n_photos, number(t.count)) + " · " + Formatter.formatShortFileSize(LocalContext.current, t.total) + " · " + speed(t.average, t.band), 18.sp, FontWeight.SemiBold)
            if (move.left > 0) Hint(Icons.Alert, stringResource(if (t.sending) R.string.not_read else R.string.stayed, number(move.left)))
        }
        else -> {
            Box(Modifier.size(270.dp).alpha(if (t.reconnecting) 0.35f else 1f), Alignment.Center) {
                Canvas(Modifier.fillMaxSize().padding(12.dp)) {
                    drawArc(c.card, 0f, 360f, false, style = Stroke(24.dp.toPx()))
                    drawArc(c.ink, -90f, 360f * maxOf(0.004f, t.fraction), false, style = Stroke(24.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round))
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Words("${(t.fraction * 100).toInt()}%", 60.sp, FontWeight.Black, lines = 1)
                    Words(stringResource(R.string.x_of_y, number(move.done), number(move.items)), 18.sp, lines = 1)
                    if (!t.reconnecting) Words(speed(t.speed), 18.sp, color = c.muted, lines = 1)
                }
            }
            val eta = t.eta
            Words(when {
                t.reconnecting -> stringResource(R.string.hold_on)
                t.saving -> stringResource(R.string.saving)
                eta == null -> stringResource(R.string.starting)
                else -> timeLeft(eta)
            }, 26.sp, FontWeight.Black)
            if (t.tip && !t.saving) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi) else if (model.oldRadio && !t.saving) Hint(Icons.Bolt, stringResource(R.string.old_wifi)) else Hint(Icons.Plug, stringResource(R.string.plug_in))
        }
    }
    Spacer(Modifier.weight(1f))
    TransferButtons(t, model, actions)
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
    Head(R.string.top_speed, close)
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
    SmallPill(R.string.all_photos, Icons.Stack, !screen.lost) { model.showLibrary = true }
    if (model.tornApart) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi)
    else if (model.oldRadio) Hint(Icons.Bolt, stringResource(R.string.old_wifi))
    else Hint(Icons.Down, stringResource(R.string.receive_hint))
}

@Composable
private fun TransferPage(t: Transfer, model: BarqModel, actions: Actions) {
    if (t.error == null) {
        key(t.id) {
            MotionPage(t, model, { TransferWords(t, it) }) {
                if (t.tip && !t.finished && !t.reconnecting) Hint(Icons.Bolt, stringResource(R.string.faster_hint), actions.openWifi)
                else if (model.oldRadio && !t.finished && !t.reconnecting) Hint(Icons.Bolt, stringResource(R.string.old_wifi))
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
            Words(count + " · " + Formatter.formatShortFileSize(context, t.total) + " · " + speed(t.average, t.band), 18.sp, FontWeight.SemiBold)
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

private fun speed(bytesPerSecond: Double, band: String = ""): String {
    val mb = bytesPerSecond / 1e6
    // Kept left to right so the unit doesn't jump around in Arabic.
    return "\u2066" + (if (mb >= 1) String.format(Locale.US, if (mb >= 100) "%.0f MB/s" else "%.1f MB/s", mb) else String.format(Locale.US, "%.0f KB/s", maxOf(0.0, bytesPerSecond / 1e3))) + (if (band.isEmpty()) "" else " · $band") + "\u2069"
}

@Composable
private fun timeLeft(seconds: Double): String = when {
    seconds < 5 -> stringResource(R.string.almost_done)
    seconds < 60 -> stringResource(R.string.seconds_left, (ceil(seconds / 5) * 5).toInt())
    seconds <= 60 -> stringResource(R.string.one_minute_left)
    else -> stringResource(R.string.minutes_left, ceil(seconds / 60).toInt())
}
