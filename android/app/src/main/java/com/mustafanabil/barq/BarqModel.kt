package com.mustafanabil.barq

import android.app.Application
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.mustafanabil.barq.engine.BarqException
import com.mustafanabil.barq.engine.Node
import com.mustafanabil.barq.engine.ReceiveSession
import com.mustafanabil.barq.engine.SendSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.UUID

sealed interface Screen {
    data object NeedPermission : Screen
    data object Preparing : Screen
    data class Trouble(val problem: DirectNetwork.Problem) : Screen
    data class Code(val text: String, val fast: Boolean) : Screen
    data class Linked(val name: String, val lost: Boolean = false) : Screen
}

data class Transfer(
    val sending: Boolean,
    val peer: String,
    val count: Int,
    val total: Long,
    val moved: Long = 0,
    val speed: Double = 0.0,
    val reconnecting: Boolean = false,
    val waiting: Boolean = false,
    val done: Boolean = false,
    val error: Int? = null,
    val average: Double = 0.0,
    val photos: Int = 0,
    val files: Int = 0,
    val lastPhoto: Uri? = null,
    /** Slow because this phone is also on a Wi-Fi network, so its radio is shared: say how to fix it. */
    val tip: Boolean = false,
    val id: Long = System.nanoTime(),
) {
    val fraction: Float get() = if (done) 1f else if (total <= 0) 0f else (moved.toDouble() / total).toFloat().coerceIn(0f, 1f)
    val saving: Boolean get() = !done && total > 0 && moved >= total
    val finished: Boolean get() = done || error != null
}

/** Everything the screens show, and the only place that talks to the network and the engine. */
class BarqModel(app: Application) : AndroidViewModel(app) {
    var screen by mutableStateOf<Screen>(Screen.Preparing)
        private set
    var transfer by mutableStateOf<Transfer?>(null)
        private set
    /** The picture shown while the current transfer runs. */
    var poster by mutableStateOf<Poster?>(null)
        private set
    /** The radio is divided between our own network and a router's. Leaving the router's makes files much faster. */
    var tornApart by mutableStateOf(false)
        private set
    /** Shared into Barq from another app, waiting for an iPhone. */
    var waiting by mutableStateOf<List<Uri>>(emptyList())
        private set

    val name: String = (Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() } ?: Build.MODEL).take(30)
    private val id: String = app.getSharedPreferences("barq", Context.MODE_PRIVATE).let { prefs ->
        prefs.getString("id", null) ?: UUID.randomUUID().toString().also { prefs.edit().putString("id", it).apply() }
    }

    private val network = DirectNetwork(app)
    private var node: Node? = null
    /** Only a phone that scanned our code knows this. */
    private var token = ""
    private var peer: Node.Peer? = null
    private var starting: Job? = null
    private var watching: Job? = null
    private var ticking: Job? = null
    private var sending: SendSession? = null
    private var receiving: ReceiveSession? = null
    private var lastUris: List<Uri> = emptyList()
    private val lock = app.getSystemService(WifiManager::class.java)
        .createWifiLock(@Suppress("DEPRECATION") WifiManager.WIFI_MODE_FULL_HIGH_PERF, "barq").apply { setReferenceCounted(false) }

    /** Debug only: a made-up transfer of 20 seconds that began at this moment. */
    var demoSince: Long? = null

    /** Set by the emulator test: no real Wi-Fi there, so listen on the loopback address and send files back. */
    var testMode = false

    // Getting the network ready

    fun needPermission() { if (node == null) screen = Screen.NeedPermission }

    /** Safe to call any time: does nothing if the network is already up. */
    fun begin(restart: Boolean = false) {
        if (starting?.isActive == true) return
        if (screen is Screen.Linked) return
        starting = viewModelScope.launch {
            if (!restart && node != null && (testMode || network.isUp())) return@launch
            teardown()
            screen = Screen.Preparing
            try {
                token = if (testMode) "interop-token" else DirectNetwork.random(10)
                val fresh = Node(token, id, name, handler)
                val port = withContext(Dispatchers.IO) { fresh.start(47800) }
                node = fresh
                val info = if (testMode) DirectNetwork.Info("DIRECT-ab-Barq", "abcdefghjkmn", "192.168.49.1", true) else network.start()
                val text = Uri.Builder().scheme("barq").authority("l")
                    .appendQueryParameter("s", info.ssid).appendQueryParameter("p", info.password)
                    .appendQueryParameter("a", info.address).appendQueryParameter("o", port.toString())
                    .appendQueryParameter("k", token).appendQueryParameter("n", name).build().toString()
                if (screen !is Screen.Linked) screen = Screen.Code(text, info.fast)
                watch()
            } catch (e: DirectNetwork.ProblemException) {
                teardown()
                screen = Screen.Trouble(e.problem)
            } catch (e: Exception) {
                teardown()
                screen = Screen.Trouble(DirectNetwork.Problem.FAILED)
            }
        }
    }

    /** Android may take the network down on its own. Notice, and make a new one. */
    private fun watch() {
        watching?.cancel()
        if (testMode) return
        watching = viewModelScope.launch {
            while (true) {
                tornApart = network.isTornApart
                delay(3000)
                if (transfer == null && !network.isUp()) {
                    peer = null
                    screen = Screen.Preparing
                    begin(restart = true)
                    return@launch
                }
            }
        }
    }

    private suspend fun teardown() {
        watching?.cancel()
        node?.stop()
        node = null
        peer = null
        if (!testMode) network.stop()
    }

    override fun onCleared() {
        node?.stop()
        sending?.cancel()
        receiving?.cancel()
        // The scope is gone, so ask Android directly to drop the network.
        kotlinx.coroutines.CoroutineScope(Dispatchers.Main).launch { network.stop() }
    }

    // The iPhone

    private val handler = object : Node.Handler {
        override fun onLinked(peer: Node.Peer) = main {
            this@BarqModel.peer = peer
            screen = Screen.Linked(peer.name)
            if (waiting.isNotEmpty() && transfer == null) {
                val uris = waiting
                waiting = emptyList()
                send(uris)
            }
        }

        override fun onUnlinked(peer: Node.Peer, goodbye: Boolean) = main {
            if (this@BarqModel.peer !== peer) return@main
            this@BarqModel.peer = null
            if (goodbye) {
                screen = Screen.Preparing
                begin(restart = true)
                return@main
            }
            screen = Screen.Linked(peer.name, lost = true)
            // Give the iPhone time to come back by itself.
            viewModelScope.launch {
                delay(45_000)
                if (this@BarqModel.peer == null && transfer == null && screen is Screen.Linked) {
                    screen = Screen.Preparing
                    begin(restart = true)
                }
            }
        }

        override fun onOffer(session: ReceiveSession) = main { receive(session) }
    }

    private fun main(block: () -> Unit) { viewModelScope.launch(Dispatchers.Main) { block() } }

    fun disconnect() {
        node?.unlink()
        peer = null
        screen = Screen.Preparing
        viewModelScope.launch {
            delay(500)
            begin(restart = true)
        }
    }

    // Sending

    fun share(uris: List<Uri>) {
        if (uris.isEmpty()) return
        if (peer != null && transfer == null) send(uris) else waiting = uris
    }

    fun send(uris: List<Uri>) {
        val to = peer ?: return
        if (uris.isEmpty() || transfer?.finished == false) return
        lastUris = uris
        transfer = Transfer(sending = true, peer = to.name, count = uris.size, total = 0, waiting = true)
        poster = null
        viewModelScope.launch(Dispatchers.IO) {
            val sources = Picked.sources(getApplication(), uris)
            val picture = viewModelScope.async(Dispatchers.IO) { Poster.make(getApplication(), uris, sources.map { it.name() }).let { it to it.encoded() } }
            if (sources.isEmpty()) {
                main { transfer = transfer?.copy(error = R.string.err_file) }
                return@launch
            }
            val session = SendSession(to.address, sources, id, name, token)
            sending = session
            receiving = null
            viewModelScope.launch {
                val made = picture.await().first
                if (sending === session) poster = made
            }
            // The files wait for the picture a moment, never longer.
            session.picture = withTimeoutOrNull(400) { picture.await().second }.orEmpty()
            main {
                transfer = transfer?.copy(count = sources.size, total = session.total())
                start { session.transferred() }
            }
            val began = System.nanoTime()
            try {
                val result = session.run(object : SendSession.Listener {
                    override fun onAccepted() = main { transfer = transfer?.copy(waiting = false) }
                    override fun onReconnecting(reconnecting: Boolean) = main { transfer = transfer?.copy(reconnecting = reconnecting) }
                })
                main { if (sending === session) finish(session.total(), began, result.photos, result.files, null) }
            } catch (e: BarqException) {
                main { if (sending === session) fail(e) }
            }
        }
    }

    fun retry() {
        val uris = lastUris
        transfer = null
        send(uris)
    }

    // Receiving

    private fun receive(session: ReceiveSession) {
        if (transfer?.finished == false) {
            io { session.decline("busy") }
            return
        }
        val free = StatFs(Environment.getExternalStorageDirectory().path).availableBytes
        if (session.total() + 100_000_000L > free) {
            io { session.decline("space") }
            transfer = Transfer(sending = false, peer = session.senderName, count = session.items.size, total = session.total(), error = R.string.full)
            return
        }
        receiving = session
        sending = null
        transfer = Transfer(sending = false, peer = session.senderName, count = session.items.size, total = session.total())
        poster = null
        viewModelScope.launch {
            val made = withContext(Dispatchers.Default) { Poster.received(session.picture, session.items.firstOrNull()?.name.orEmpty()) }
            if (receiving === session) poster = made
        }
        start { session.transferred() }
        val sink = MediaSink(getApplication())
        val began = System.nanoTime()
        io {
            try {
                session.accept(sink, object : ReceiveSession.Listener {
                    override fun onReconnecting(reconnecting: Boolean) = main { transfer = transfer?.copy(reconnecting = reconnecting) }
                    override fun onFinished(photos: Int, files: Int) = main {
                        if (receiving !== session) return@main
                        finish(session.total(), began, photos, files, sink.saved.firstOrNull { it.toString().contains("/images/") || it.toString().contains("/video/") })
                        if (testMode) {
                            android.util.Log.i("BarqTest", "%.1f s, ".format((System.nanoTime() - began) / 1e9) + sink.timings())
                            transfer = null
                            send(sink.saved.toList())
                        }
                    }
                    override fun onFailed(error: BarqException) = main { if (receiving === session) fail(error) }
                })
            } catch (e: java.io.IOException) {
                session.cancel()
                main { fail(BarqException(BarqException.Kind.FILE)) }
            }
        }
    }

    private fun io(block: () -> Unit) { viewModelScope.launch(Dispatchers.IO) { block() } }

    // Progress

    /** How far the current transfer is right now, for the screen. Cheap enough to ask for every frame. */
    fun liveFraction(): Double {
        demoSince?.let { return ((System.nanoTime() - it) / 20e9).coerceIn(0.0, 1.0) }
        val t = transfer ?: return 0.0
        if (t.done) return 1.0
        if (t.total <= 0) return 0.0
        return (maxOf(t.moved, sending?.transferred() ?: receiving?.transferred() ?: 0L).toDouble() / t.total).coerceIn(0.0, 1.0)
    }

    private fun start(moved: () -> Long) {
        lock.acquire()
        TransferService.set(getApplication(), true)
        ticking?.cancel()
        ticking = viewModelScope.launch {
            var last = 0L
            var at = System.nanoTime()
            var speed = 0.0
            var slowTicks = 0
            while (true) {
                delay(250)
                val now = System.nanoTime()
                val bytes = moved()
                val instant = (bytes - last) / ((now - at) / 1e9)
                speed = if (speed == 0.0) instant else speed * 0.7 + instant * 0.3
                last = bytes
                at = now
                transfer = transfer?.let { if (it.finished) it else it.copy(moved = maxOf(it.moved, bytes), speed = maxOf(0.0, speed)) }
                val t = transfer ?: continue
                slowTicks = if (!t.waiting && !t.reconnecting && !t.finished && t.moved > 0 && speed < 50e6) slowTicks + 1 else 0
                if (slowTicks >= 20) {
                    val left = (t.total - t.moved) / maxOf(speed, 1e5)
                    val shared = onWifiNetwork()
                    if (shared != t.tip && (left > 15 || !shared)) transfer = t.copy(tip = shared)
                }
            }
        }
    }

    /** Joined to a router, as opposed to only our own direct network. */
    @Suppress("DEPRECATION")
    private fun onWifiNetwork(): Boolean {
        val manager = getApplication<Application>().getSystemService(ConnectivityManager::class.java)
        return manager.allNetworks.any {
            val caps = manager.getNetworkCapabilities(it)
            caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        }
    }

    private fun stopProgress() {
        ticking?.cancel()
        TransferService.set(getApplication(), false)
        if (lock.isHeld) lock.release()
    }

    private fun finish(total: Long, began: Long, photos: Int, files: Int, lastPhoto: Uri?) {
        stopProgress()
        val seconds = maxOf(0.001, (System.nanoTime() - began) / 1e9)
        transfer = transfer?.copy(done = true, moved = total, average = total / seconds, photos = photos, files = files, lastPhoto = lastPhoto, reconnecting = false)
    }

    private fun fail(e: BarqException) {
        stopProgress()
        if (transfer == null) return
        val message = when (e.kind) {
            BarqException.Kind.CANCELLED -> { transfer = null; return }
            BarqException.Kind.REMOTE_CANCELLED -> R.string.err_stopped
            BarqException.Kind.DECLINED -> R.string.err_declined
            BarqException.Kind.BUSY -> R.string.err_busy
            BarqException.Kind.SPACE -> R.string.err_space
            BarqException.Kind.UPDATE -> R.string.err_update
            BarqException.Kind.NO_ROUTE, BarqException.Kind.LOST -> R.string.err_lost
            BarqException.Kind.FILE -> R.string.err_file
            BarqException.Kind.PROTOCOL -> R.string.err_other
        }
        transfer = transfer?.copy(error = message, reconnecting = false)
    }

    fun stop() {
        val (s, r) = sending to receiving
        sending = null
        receiving = null
        stopProgress()
        transfer = null
        s?.cancel()
        r?.let { io { it.cancel() } }
    }

    fun dismiss() {
        if (transfer?.finished == false) return
        transfer = null
        sending = null
        receiving = null
    }

    fun demo(screen: Screen, transfer: Transfer?, waiting: List<Uri> = emptyList(), poster: Poster? = null, tornApart: Boolean = false) {
        this.tornApart = tornApart
        this.screen = screen
        this.poster = poster
        this.transfer = transfer
        this.waiting = waiting
    }
}
