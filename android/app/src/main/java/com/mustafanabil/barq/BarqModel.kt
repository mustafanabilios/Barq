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
import com.mustafanabil.barq.engine.Dialer
import com.mustafanabil.barq.engine.Gift
import com.mustafanabil.barq.engine.Greeting
import com.mustafanabil.barq.engine.MoveSender
import com.mustafanabil.barq.engine.Node
import com.mustafanabil.barq.engine.ReceiveSession
import com.mustafanabil.barq.engine.SendSession
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.util.UUID

sealed interface Screen {
    data object Home : Screen
    data object SendWhat : Screen
    /** Phones nearby that are ready to receive. */
    data object SendWho : Screen
    data object Receive : Screen
    /** On the way to the phone with this name. First its person is asked, then the two phones connect. */
    data class Joining(val name: String, val asking: Boolean) : Screen
    /** Getting the code for an iPhone ready. */
    data object Preparing : Screen
    /** Barq for a phone that doesn't have it. Step 1: join (`wifi` is a code any camera knows). Step 2: open the page. Step 3: it is there. */
    data class Gift(val step: Int, val wifi: String, val page: String, val part: Float = 0f) : Screen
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
    /** "5 GHz": which radio band the files went over. Empty when we don't know. */
    val band: String = "",
    /** Slow because this phone is also on a Wi-Fi network, so its radio is shared: say how to fix it. */
    val tip: Boolean = false,
    /** Set when a whole photo library moves. */
    val move: Move? = null,
    /** Nothing moves, because the receiving photo library is still busy. */
    val busy: Boolean = false,
    val id: Long = System.nanoTime(),
) {
    /** `left` stayed on the old phone. */
    data class Move(val items: Int, val done: Int = 0, val fraction: Double = 0.0, val left: Int = 0)

    /** Seconds left, or null when it is too early to say. */
    val eta: Double? get() = when {
        speed < 50_000 -> null
        move == null -> (total - moved) / speed
        move.fraction < 0.004 || moved <= 0 -> null
        else -> moved / move.fraction * (1 - move.fraction) / speed
    }

    val fraction: Float get() = if (done) 1f else if (move != null) move.fraction.toFloat() else if (total <= 0) 0f else (moved.toDouble() / total).toFloat().coerceIn(0f, 1f)
    val saving: Boolean get() = !done && if (move == null) total > 0 && moved >= total else busy
    val finished: Boolean get() = done || error != null
}

/** Everything the screens show, and the only place that talks to the network and the engine. */
class BarqModel(app: Application) : AndroidViewModel(app) {
    var screen by mutableStateOf<Screen>(Screen.Home)
        private set
    var transfer by mutableStateOf<Transfer?>(null)
        private set
    /** The picture shown while the current transfer runs. */
    var poster by mutableStateOf<Poster?>(null)
        private set
    /** The radio is divided between our own network and a router's. Leaving the router's makes files much faster. */
    var tornApart by mutableStateOf(false)
        private set
    /** On 2.4 GHz, because one of the phones has nothing better. That is slow, and nothing the person does changes it. */
    var oldRadio by mutableStateOf(false)
        private set
    /** Picked here or shared into Barq from another app, waiting for somebody to get them. */
    var waiting by mutableStateOf<List<Uri>>(emptyList())
        private set
    /** The whole gallery is waiting for somebody: photos, videos, only what is new there. */
    var everything by mutableStateOf<Triple<Boolean, Boolean, Boolean>?>(null)
        private set
    var nearby by mutableStateOf<List<Door.Nearby>>(emptyList())
        private set
    /** Somebody wants to send something. The question is on the screen. */
    var question by mutableStateOf<Greeting.Ask?>(null)
        private set
    /** What has to be switched on before phones can find each other. */
    var doorTrouble by mutableStateOf<DirectNetwork.Problem?>(null)
        private set
    /** Android's permissions for finding and connecting. The activity keeps this up to date. */
    var allowed by mutableStateOf(false)
    /** Why the last try to connect didn't work. */
    var notice by mutableStateOf<Int?>(null)
        private set

    val name: String = (Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() } ?: Build.MODEL).take(30)
    private val id: String = app.getSharedPreferences("barq", Context.MODE_PRIVATE).let { prefs ->
        prefs.getString("id", null) ?: UUID.randomUUID().toString().also { prefs.edit().putString("id", it).apply() }
    }

    private val network = DirectNetwork(app)
    private val door = Door(app)
    private var tending: Job? = null
    /** The network for a visitor, made while the person is still reading the question. */
    private var hosting: Deferred<Greeting.Door>? = null
    private var joining: Job? = null
    /** Who asked the question that is on the screen. */
    private var visitor: Door.Visit? = null
        set(value) { field = value; question = value?.ask }
    private var dialer: Dialer? = null
    /** Showing a code for an iPhone, as opposed to talking to another Android. */
    private var codeMode = false
    /** Handing Barq over to a phone that doesn't have it. */
    private var giving = false
    private var gift: Gift? = null
    /** Networks are made and taken down one after the other, never at the same time. */
    private val oneAtATime = Mutex()
    private var node: Node? = null
    /** Only a phone that scanned our code, or was let in, knows this. */
    private var token = ""
    private var peer: Node.Peer? = null
    private var starting: Job? = null
    private var watching: Job? = null
    private var ticking: Job? = null
    private var sending: SendSession? = null
    private var receiving: ReceiveSession? = null
    private var lastUris: List<Uri> = emptyList()
    private var mover: MoveSender? = null
    private var moveIn: MoveIn? = null
    /** The last send was the whole gallery, so "try again" means that. */
    private var movedLast = false

    /** The gallery, once the person has asked to move it. */
    var library by mutableStateOf<List<Shot>?>(null)
        private set
    var showLibrary by mutableStateOf(false)
    /** Everything is on the other phone already. */
    var nothingNew by mutableStateOf(false)
    var oldPhone by mutableStateOf(false)
    val hasMovedBefore: Boolean get() = Ledger.any(getApplication())
    private val lock = app.getSystemService(WifiManager::class.java)
        .createWifiLock(@Suppress("DEPRECATION") WifiManager.WIFI_MODE_FULL_HIGH_PERF, "barq").apply { setReferenceCounted(false) }

    /** Debug only: a made-up transfer of 20 seconds that began at this moment. */
    var demoSince: Long? = null

    /** Set by the emulator test with a pretend iPhone: no real Wi-Fi there, so listen on the loopback address and send files back. */
    var testMode = false

    /** Set by the test with two emulators: "receive" says yes to everybody, "send" sends to the first phone it finds. */
    var auto: String? = null

    // Where the person is

    /** Back to the two big buttons. Whatever was going on with another phone ends. */
    fun home(why: Int? = null) {
        leave(Screen.Home)
        waiting = emptyList()
        everything = null
        notice = why
    }

    /** Ends everything with other phones, and shows `next`. */
    private fun leave(next: Screen) {
        codeMode = false
        giving = false
        showLibrary = false
        nothingNew = false
        oldPhone = false
        starting?.cancel()
        joining?.cancel()
        door.hangUp()
        visitor?.let { v -> io { v.refuse("declined") } }
        visitor = null
        hosting?.cancel()
        hosting = null
        notice = null
        screen = next
        tend()
        viewModelScope.launch { oneAtATime.withLock { teardown() } }
    }

    fun chooseWhat() {
        notice = null
        screen = Screen.SendWhat
    }

    fun openReceive() {
        notice = null
        screen = Screen.Receive
        tend()
    }

    private fun chooseWho() {
        notice = null
        screen = Screen.SendWho
        tend()
    }

    /** For an iPhone: a private network, and a code that lets it in. */
    fun showCode() {
        leave(Screen.Preparing)
        codeMode = true
        if (allowed) begin(restart = true)
    }

    /** The app is in front again, or permissions have changed. */
    fun look() {
        if (codeMode && allowed) {
            // Coming back from the Wi-Fi panel: a slow network may be able to become a fast one.
            begin(restart = (screen as? Screen.Code)?.fast == false)
        }
        if (giving && allowed && gift == null && screen == Screen.Preparing) beginGift()
        if (screen == Screen.SendWho || screen == Screen.Receive) tend()
    }

    // Barq for a phone that doesn't have it

    fun give() {
        leave(Screen.Preparing)
        giving = true
        if (allowed) beginGift()
    }

    private fun beginGift() {
        if (starting?.isActive == true) return
        starting = viewModelScope.launch { oneAtATime.withLock {
            teardown()
            screen = Screen.Preparing
            try {
                val app = getApplication<Application>()
                val page = withContext(Dispatchers.IO) { app.assets.open("give.html").use { it.readBytes().decodeToString() } }
                val info = network.start(simple = true)
                val fresh = Gift(File(app.applicationInfo.sourceDir), page, name, taking)
                val port = withContext(Dispatchers.IO) { fresh.start(8080) }
                gift = fresh
                val wifi = "WIFI:T:WPA;S:${plain(info.ssid)};P:${plain(info.password)};;"
                val address = "http://${info.address}:$port"
                screen = Screen.Gift(1, wifi, address)
                if (auto == "give") android.util.Log.i("BarqTest", "gift ${info.ssid} ${info.password} $address")
                watchGift()
            } catch (e: DirectNetwork.ProblemException) {
                teardown()
                screen = Screen.Trouble(e.problem)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                teardown()
                screen = Screen.Trouble(DirectNetwork.Problem.FAILED)
            }
        } }
    }

    /** These have a meaning of their own in the code for a Wi-Fi network. */
    private fun plain(text: String) = text.replace(Regex("([\\\\;,:\"])"), "\\\\$1")

    /** Goes on to the next code by itself as soon as the other phone is in. */
    private fun watchGift() {
        watching?.cancel()
        watching = viewModelScope.launch {
            while (true) {
                delay(700)
                val now = screen as? Screen.Gift ?: return@launch
                if (now.step == 1 && network.guests() > 0) screen = now.copy(step = 2)
                if (now.step < 3 && !network.isUp()) {
                    screen = Screen.Trouble(DirectNetwork.Problem.FAILED)
                    return@launch
                }
            }
        }
    }

    fun nextGiftStep() { (screen as? Screen.Gift)?.let { screen = it.copy(step = 2) } }

    /** Back to where the files are still waiting for somebody, or to the two big buttons. */
    fun endGift() {
        if (waiting.isEmpty() && everything == null) return home()
        val (files, all) = waiting to everything
        leave(Screen.SendWho)
        waiting = files
        everything = all
    }

    private val taking = object : Gift.Handler {
        private fun step(change: (Screen.Gift) -> Screen.Gift) = main { (screen as? Screen.Gift)?.let { screen = change(it) } }
        override fun onVisit() = step { it.copy(step = maxOf(it.step, 2)) }
        override fun onProgress(sent: Long, total: Long) {
            val part = sent.toFloat() / total
            if (part - lastPart > 0.02f || part < lastPart) { lastPart = part; step { it.copy(step = maxOf(it.step, 2), part = part) } }
        }
        @Volatile private var lastPart = 0f
        override fun onTaken() = step { it.copy(step = 3, part = 1f) }
    }

    /** What the back gesture does on each screen. */
    fun back() {
        when {
            transfer != null -> dismiss()
            question != null -> answer(false)
            showLibrary -> showLibrary = false
            screen == Screen.SendWho -> {
                leave(Screen.SendWhat)
                waiting = emptyList()
                everything = null
            }
            screen is Screen.Joining -> stopJoining()
            giving -> endGift()
            else -> home()
        }
    }

    // Finding each other

    /** Keeps Bluetooth doing what the current screen needs, also after it was switched off and on again. */
    private fun tend() {
        tending?.cancel()
        tending = viewModelScope.launch {
            while (true) {
                val now = screen
                val sending = now == Screen.SendWho && allowed
                val receiving = now == Screen.Receive && allowed && visitor == null
                if (sending || receiving) {
                    doorTrouble = network.trouble() ?: if (door.isOn) null else DirectNetwork.Problem.BLUETOOTH_OFF
                    if (doorTrouble == null) {
                        if (sending) door.look()
                        if (receiving && !door.open(name, ::knocked)) doorTrouble = DirectNetwork.Problem.FAILED
                    }
                }
                if (!sending || doorTrouble != null) door.stopLooking()
                if (now != Screen.Receive || doorTrouble != null) door.close()
                nearby = door.nearby()
                if (auto?.startsWith("send") == true && sending) nearby.firstOrNull()?.let { choose(it) }
                if (now != Screen.SendWho && now != Screen.Receive) return@launch
                delay(400)
            }
        }
    }

    // Sending to another Android

    fun choose(to: Door.Nearby) {
        if (screen != Screen.SendWho) return
        notice = null
        screen = Screen.Joining(to.name, asking = true)
        tend() // looking around gets in the way of connecting
        joining = viewModelScope.launch {
            try {
                val began = System.nanoTime()
                val files = waiting
                val all = everything
                val way = withContext(Dispatchers.IO) {
                    val bytes = if (all != null) library.orEmpty().sumOf { if (if (it.video) all.second else all.first) it.size else 0L } else Picked.bytes(getApplication(), files)
                    val count = if (all != null) library.orEmpty().count { if (it.video) all.second else all.first } else files.size
                    door.knock(to, Greeting.Ask(id, name, count, bytes, all != null, network.radio())) { }
                }
                screen = Screen.Joining(to.name, asking = false)
                android.util.Log.i("BarqTest", "said yes after %.1f s".format((System.nanoTime() - began) / 1e9))
                val yes = System.nanoTime()
                oneAtATime.withLock {
                    teardown()
                    val host = network.join(DirectNetwork.Info(way.ssid, way.password, way.address, true, way.frequency, way.strong, way.quick, way.old), way.port)
                        ?: throw BarqException(BarqException.Kind.NO_ROUTE)
                    token = way.token
                    val fresh = Node(token, id, name, handler)
                    val port = withContext(Dispatchers.IO) { fresh.start(47800) }
                    node = fresh
                    dialer = Dialer(host, token, id, name, port, dialing).also { it.start() }
                }
                android.util.Log.i("BarqTest", "joined after %.1f s".format((System.nanoTime() - yes) / 1e9))
                watch()
            } catch (e: BarqException) {
                giveUp(when (e.kind) {
                    BarqException.Kind.DECLINED -> R.string.err_declined
                    BarqException.Kind.BUSY -> R.string.err_busy
                    BarqException.Kind.UPDATE -> R.string.err_update
                    else -> R.string.err_connect
                })
            } catch (e: java.io.IOException) {
                giveUp(R.string.err_connect)
            }
        }
    }

    /** Back to the phones nearby, with the files still in hand. */
    private fun giveUp(why: Int) {
        val (files, all) = waiting to everything
        leave(Screen.SendWho)
        waiting = files
        everything = all
        notice = why
    }

    /** The person doesn't want to wait for the other phone any more. */
    fun stopJoining() {
        val wasHost = hosting != null
        if (wasHost) leave(Screen.Receive) else {
            val (files, all) = waiting to everything
            leave(Screen.SendWho)
            waiting = files
            everything = all
        }
    }

    // Receiving from another Android

    private fun knocked(visit: Door.Visit) = main {
        if (screen != Screen.Receive || visitor != null || transfer?.finished == false) {
            io { visit.refuse("busy") }
            return@main
        }
        visitor = visit
        visit.onGone = { main { if (visitor === visit) leave(Screen.Receive) } }
        // Making the network takes a second or two. The person needs that long to read the question.
        hosting = viewModelScope.async { oneAtATime.withLock { host(visit.ask) } }
        if (auto == "receive") viewModelScope.launch {
            delay(1500)
            answer(true)
        }
    }

    private suspend fun host(ask: Greeting.Ask): Greeting.Door {
        teardown()
        val began = System.nanoTime()
        token = DirectNetwork.random(16)
        val fresh = Node(token, id, name, handler)
        val port = withContext(Dispatchers.IO) { fresh.start(47800) }
        node = fresh
        val info = network.start(ask.radio)
        android.util.Log.i("BarqTest", "network ready after %.1f s".format((System.nanoTime() - began) / 1e9))
        return Greeting.Door(info.ssid, info.password, info.address, info.quick, port, token, info.frequency, info.strong, network.isOld)
    }

    fun answer(yes: Boolean) {
        val visit = visitor ?: return
        if (!yes) return leave(Screen.Receive)
        visitor = null
        screen = Screen.Joining(visit.ask.name, asking = false)
        tend()
        joining = viewModelScope.launch {
            try {
                val way = hosting?.await() ?: return@launch
                withContext(Dispatchers.IO) { visit.welcome(way) }
                watch()
                delay(60_000)
                if (screen is Screen.Joining) {
                    leave(Screen.Receive)
                    notice = R.string.err_connect
                }
            } catch (e: DirectNetwork.ProblemException) {
                io { visit.refuse("trouble") }
                leave(Screen.Receive)
                notice = R.string.network_failed
            } catch (e: java.io.IOException) {
                leave(Screen.Receive)
                notice = R.string.err_connect
            }
        }
    }

    private val dialing = object : Dialer.Handler {
        override fun onLinked(peer: Node.Peer) = handler.onLinked(peer)
        override fun onUnlinked(peer: Node.Peer, goodbye: Boolean) = handler.onUnlinked(peer, goodbye)
        override fun onFailed(error: BarqException) = main {
            if (dialer == null || transfer != null) return@main
            if (screen is Screen.Joining) giveUp(if (error.kind == BarqException.Kind.UPDATE) R.string.err_update else R.string.err_connect)
            else if (screen is Screen.Linked) home(R.string.err_lost)
        }
    }

    // Getting the network ready for an iPhone

    /** Safe to call any time: does nothing if the network is already up. */
    private fun begin(restart: Boolean = false) {
        if (!codeMode) return
        if (starting?.isActive == true && !restart) return
        if (screen is Screen.Linked) return
        starting?.cancel()
        starting = viewModelScope.launch { oneAtATime.withLock {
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
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                teardown()
                screen = Screen.Trouble(DirectNetwork.Problem.FAILED)
            }
        } }
    }

    fun tryAgain() = if (giving) beginGift() else begin(restart = true)

    /** Android may take the network down on its own. Notice, and make a new one. */
    private fun watch() {
        watching?.cancel()
        if (testMode) return
        watching = viewModelScope.launch {
            while (true) {
                tornApart = network.isTornApart
                oldRadio = network.isOld && !tornApart
                delay(if (network.isGuest) 1000 else 3000)
                if (network.isUp()) continue
                if (network.isGuest) {
                    // The host's network is still there. The transfer waits for us to come back.
                    oneAtATime.withLock { network.joinAgain() }
                } else if (transfer == null) {
                    peer = null
                    if (!codeMode) {
                        home(R.string.err_lost)
                        return@launch
                    }
                    screen = Screen.Preparing
                    begin(restart = true)
                    return@launch
                }
            }
        }
    }

    private suspend fun teardown() {
        watching?.cancel()
        dialer?.stop()
        dialer = null
        node?.let {
            it.unlink()
            // The goodbye still has to go over the network that is taken down below.
            if (peer != null) delay(400)
            it.stop()
        }
        node = null
        peer = null
        gift?.stop()
        gift = null
        if (!testMode) network.stop()
    }

    override fun onCleared() {
        door.close()
        door.stopLooking()
        door.hangUp()
        dialer?.stop()
        gift?.stop()
        node?.stop()
        sending?.cancel()
        receiving?.cancel()
        mover?.cancel()
        moveIn?.sessions?.forEach { it.cancel() }
        // The scope is gone, so ask Android directly to drop the network.
        kotlinx.coroutines.CoroutineScope(Dispatchers.Main).launch { network.stop() }
    }

    // The other phone

    private val handler = object : Node.Handler {
        override fun onLinked(peer: Node.Peer) = main {
            if (screen == Screen.Home) return@main
            this@BarqModel.peer = peer
            sending?.moveTo(peer.address)
            mover?.moveTo(peer.address)
            screen = Screen.Linked(peer.name)
            val all = everything
            if (transfer != null) return@main
            if (all != null) {
                everything = null
                moveAll(all.first, all.second, all.third)
            } else if (waiting.isNotEmpty()) {
                val uris = waiting
                waiting = emptyList()
                send(uris)
            }
        }

        override fun onUnlinked(peer: Node.Peer, goodbye: Boolean) = main {
            if (this@BarqModel.peer !== peer) return@main
            this@BarqModel.peer = null
            if (goodbye && !codeMode) return@main home()
            if (goodbye) {
                screen = Screen.Preparing
                begin(restart = true)
                return@main
            }
            screen = Screen.Linked(peer.name, lost = true)
            // Give it time to come back by itself.
            viewModelScope.launch {
                delay(45_000)
                if (this@BarqModel.peer == null && transfer == null && screen is Screen.Linked) {
                    if (!codeMode) return@launch home(R.string.err_lost)
                    screen = Screen.Preparing
                    begin(restart = true)
                }
            }
        }

        override fun onOffer(session: ReceiveSession) = main { receive(session) }
    }

    private fun main(block: () -> Unit) { viewModelScope.launch(Dispatchers.Main) { block() } }

    fun disconnect() = home()

    // Sending

    fun share(uris: List<Uri>) {
        if (uris.isEmpty()) return
        if (peer != null && transfer == null) return send(uris)
        waiting = uris
        everything = null
        // Somebody shared files into Barq while a code for an iPhone was on the screen: they go there.
        if (!codeMode && transfer == null) chooseWho()
    }

    /** The whole gallery, for whoever is chosen next. */
    fun shareAll(photos: Boolean, videos: Boolean, onlyNew: Boolean) {
        if (peer != null) return moveAll(photos, videos, onlyNew)
        everything = Triple(photos, videos, onlyNew)
        waiting = emptyList()
        showLibrary = false
        chooseWho()
    }

    fun send(uris: List<Uri>) {
        val to = peer ?: return
        if (uris.isEmpty() || transfer?.finished == false) return
        notice = null
        lastUris = uris
        movedLast = false
        mover = null
        moveIn = null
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
        if (movedLast) moveAll(lastChoice.first, lastChoice.second, lastChoice.third) else send(uris)
    }

    // Moving everything

    private var lastChoice = Triple(true, true, true)

    private var pretend = false // a made-up gallery, for pictures of the screen

    fun readLibrary(then: () -> Unit = { }) {
        if (pretend) return
        viewModelScope.launch {
            val all = withContext(Dispatchers.IO) { try { Library.read(getApplication()) } catch (_: RuntimeException) { emptyList() } }
            library = all
            then()
        }
    }

    fun moveAll(photos: Boolean, videos: Boolean, onlyNew: Boolean) {
        val to = peer ?: return
        val all = library ?: return
        if (transfer?.finished == false) return
        if (!to.canMove) {
            oldPhone = true
            return
        }
        lastChoice = Triple(photos, videos, true) // trying again means going on
        viewModelScope.launch(Dispatchers.IO) {
            val ledger = Ledger(getApplication(), to.id)
            val wanted = all.filter { (if (it.video) videos else photos) && !(onlyNew && ledger.has(it.id)) }
            if (wanted.isEmpty()) {
                main { nothingNew = true }
                return@launch
            }
            if (!onlyNew) ledger.forget(wanted.map { it.id })
            val source = LibrarySource(getApplication(), wanted, ledger)
            val sender = MoveSender(to.address, source, id, name, token)
            sender.again = !onlyNew
            withContext(Dispatchers.Main) {
                mover = sender
                sending = null
                receiving = null
                moveIn = null
                movedLast = true
                poster = null
                showLibrary = false
                transfer = Transfer(sending = true, peer = to.name, count = wanted.size, total = source.units(), waiting = true, move = Transfer.Move(wanted.size))
                start { sender.bytes() }
            }
            val began = System.nanoTime()
            try {
                val left = sender.run(object : SendSession.Listener {
                    override fun onAccepted() = main { if (mover === sender) transfer = transfer?.copy(waiting = false) }
                    override fun onReconnecting(reconnecting: Boolean) = main { if (mover === sender) transfer = transfer?.copy(reconnecting = reconnecting) }
                })
                main { if (mover === sender) finishMove(sender.bytes(), began, wanted.size - left, 0, left, null) }
            } catch (e: BarqException) {
                main { if (mover === sender) fail(e) }
            }
        }
    }

    /** The receiving end of a move: many transfers, one after the other. */
    private class MoveIn(val id: String, val senderId: String, val sink: MediaSink) {
        val sessions = java.util.concurrent.CopyOnWriteArrayList<ReceiveSession>()
        val began = System.nanoTime()
        var photos = 0
        var files = 0
        @Volatile var finishedBytes = 0L
        @Volatile var heardAt = System.nanoTime()

        fun bytes() = finishedBytes + sessions.sumOf { it.transferred() }
        private fun part(s: ReceiveSession) = if (s.total() > 0) s.transferred().toDouble() / s.total() else 0.0
        fun fraction() = sessions.maxOfOrNull { it.move.fraction(part(it)) } ?: 0.0
        fun saving() = sessions.any { it.total() > 0 } && sessions.all { it.transferred() >= it.total() }
        fun items() = sessions.maxOfOrNull { it.move.itemsDone(part(it)) } ?: 0
    }

    private fun takeStep(session: ReceiveSession, moving: MoveIn) {
        moving.heardAt = System.nanoTime()
        val free = StatFs(Environment.getExternalStorageDirectory().path).availableBytes
        if (session.total() + 100_000_000L > free) {
            io { session.decline("space") }
            endMove(moving)
            stopProgress()
            transfer = transfer?.copy(error = R.string.full, reconnecting = false)
            return
        }
        moving.sessions += session
        io {
            try {
                session.accept(moving.sink, object : ReceiveSession.Listener {
                    override fun onReconnecting(reconnecting: Boolean) = main { if (moveIn === moving) transfer = transfer?.copy(reconnecting = reconnecting) }
                    override fun onFinished(photos: Int, files: Int) = main {
                        if (moveIn !== moving) return@main
                        moving.heardAt = System.nanoTime()
                        moving.finishedBytes += session.total()
                        moving.sessions -= session
                        moving.photos += photos
                        moving.files += files
                        if (session.move.last) {
                            finishMove(moving.bytes(), moving.began, moving.photos, moving.files, session.move.left, moving.sink.saved.lastOrNull())
                            if (testMode) {
                                transfer = null
                                viewModelScope.launch {
                                    kotlinx.coroutines.delay(4000) // the gallery looks at new files on its own time
                                    library = withContext(Dispatchers.IO) { Library.read(getApplication()) }
                                    moveAll(photos = true, videos = true, onlyNew = true)
                                }
                            }
                        }
                    }
                    override fun onFailed(error: BarqException) = main {
                        if (moveIn !== moving) return@main
                        endMove(moving)
                        fail(error)
                    }
                })
            } catch (e: java.io.IOException) {
                session.cancel()
                main { if (moveIn === moving) { endMove(moving); fail(BarqException(BarqException.Kind.FILE)) } }
            }
        }
    }

    private fun endMove(moving: MoveIn) {
        if (moveIn === moving) moveIn = null
        io { moving.sessions.forEach { it.cancel() } }
    }

    private fun finishMove(bytes: Long, began: Long, photos: Int, files: Int, left: Int, lastPhoto: Uri?) {
        val items = transfer?.move?.items ?: return
        transfer = transfer?.copy(count = items - left, total = bytes, move = Transfer.Move(items, items - left, 1.0, left))
        finish(bytes, began, photos, files, lastPhoto)
    }

    // Receiving

    private fun receive(session: ReceiveSession) {
        val step = session.move
        moveIn?.let { if (step != null && it.id == step.id && it.senderId == session.senderId) return takeStep(session, it) }
        // A move that was stopped here. The iPhone hasn't noticed yet.
        if (step != null && step.step > 0) return io { session.decline("declined") }
        // The same iPhone starts over, for example after its app was closed: what it was sending is never coming back.
        val old = receiving
        val oldMove = moveIn
        if (transfer?.finished == false && (old?.senderId == session.senderId || oldMove?.senderId == session.senderId)) {
            receiving = null
            moveIn = null
            stopProgress()
            transfer = null
            io { old?.supersede(); oldMove?.sessions?.forEach { it.supersede() } }
        }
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
        if (step != null) {
            val ledger = Ledger.received(getApplication(), session.senderId)
            if (step.again) io { ledger.forget() }
            val moving = MoveIn(step.id, session.senderId, MediaSink(getApplication(), ledger))
            moveIn = moving
            receiving = null
            sending = null
            mover = null
            poster = null
            transfer = Transfer(sending = false, peer = session.senderName, count = step.items, total = step.units, move = Transfer.Move(step.items))
            start { moving.bytes() }
            return takeStep(session, moving)
        }
        receiving = session
        moveIn = null
        mover = null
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
            var stillTicks = 0
            while (true) {
                delay(250)
                val now = System.nanoTime()
                val bytes = moved()
                val instant = (bytes - last) / ((now - at) / 1e9)
                speed = if (speed == 0.0) instant else speed * 0.7 + instant * 0.3
                stillTicks = if (bytes > last) 0 else stillTicks + 1
                last = bytes
                at = now
                transfer = transfer?.let { if (it.finished) it else it.copy(moved = maxOf(it.moved, bytes), speed = maxOf(0.0, speed)) }
                val (out, into) = mover to moveIn
                transfer?.let { t ->
                    val m = t.move ?: return@let
                    if (!t.finished) transfer = t.copy(busy = stillTicks >= 16 && (out?.saving() ?: into?.saving() ?: false), move = m.copy(
                        done = maxOf(m.done, out?.itemsDone() ?: into?.items() ?: 0),
                        fraction = maxOf(m.fraction, out?.fraction() ?: into?.fraction() ?: 0.0)))
                }
                if (into != null && into.sessions.isEmpty() && now - into.heardAt > 75_000_000_000L) {
                    endMove(into)
                    fail(BarqException(BarqException.Kind.LOST))
                }
                val t = transfer ?: continue
                slowTicks = if (!t.waiting && !t.reconnecting && !t.finished && !t.saving && stillTicks < 16 && t.moved > 0 && speed < 50e6) slowTicks + 1 else 0
                if (slowTicks >= 20) {
                    val left = t.eta ?: ((t.total - t.moved) / maxOf(speed, 1e5))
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
        if (auto != null) android.util.Log.i("BarqTest", "finished: %d photos, %d files, %d bytes, %.0f MB/s on %d MHz".format(photos, files, total, total / seconds / 1e6, network.frequency))
        transfer = transfer?.copy(done = true, moved = total, average = total / seconds, band = bandOf(network.frequency), photos = photos, files = files, lastPhoto = lastPhoto, reconnecting = false)
    }

    private fun bandOf(mhz: Int) = when { mhz >= 5925 -> "6 GHz"; mhz >= 4900 -> "5 GHz"; mhz > 0 -> "2.4 GHz"; else -> "" }

    private fun fail(e: BarqException) {
        stopProgress()
        if (transfer == null) return
        if (auto != null) android.util.Log.w("BarqTest", "failed: $e")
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
        val (out, into) = mover to moveIn
        sending = null
        receiving = null
        mover = null
        moveIn = null
        out?.let { io { it.cancel() } }
        into?.let { io { it.sessions.forEach { s -> s.cancel() } } }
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
        mover = null
        moveIn = null
    }

    fun demoLibrary(shots: List<Shot>) {
        pretend = true
        library = shots
        showLibrary = true
    }

    fun demoDoor(nearby: List<Door.Nearby> = emptyList(), question: Greeting.Ask? = null, trouble: DirectNetwork.Problem? = null, notice: Int? = null) {
        this.nearby = nearby
        this.question = question
        doorTrouble = trouble
        this.notice = notice
        allowed = true
    }

    fun demoOld() { oldRadio = true }

    fun likeAnOldPhone() { network.likeAnOldPhone = true }

    fun demo(screen: Screen, transfer: Transfer?, waiting: List<Uri> = emptyList(), poster: Poster? = null, tornApart: Boolean = false, oldRadio: Boolean = false) {
        this.tornApart = tornApart
        this.oldRadio = oldRadio
        this.screen = screen
        this.poster = poster
        this.transfer = transfer
        this.waiting = waiting
    }
}
