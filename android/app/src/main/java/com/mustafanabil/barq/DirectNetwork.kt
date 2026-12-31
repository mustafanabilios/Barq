package com.mustafanabil.barq

import com.mustafanabil.barq.engine.Air
import android.annotation.SuppressLint
import android.content.Context
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.ScanResult
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pGroup
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.security.SecureRandom
import kotlin.coroutines.resume

/**
 * A private Wi-Fi network between two phones. One of them makes it. An iPhone joins it like any other network,
 * another Android joins it without a question from the system.
 *
 * It is a Wi-Fi Direct group: one hop, no router, no internet, encrypted. On the 6 GHz band when both phones can
 * (twice as wide, and nobody else there), otherwise on 5 GHz. If the phone can't do that, a local hotspot is the fallback.
 */
@SuppressLint("MissingPermission")
class DirectNetwork(private val context: Context) {
    class Info(val ssid: String, val password: String, val address: String, val fast: Boolean, val frequency: Int = 0, val strong: Boolean = false, val quick: String = "", val old: Boolean = false)

    enum class Problem { WIFI_OFF, LOCATION_OFF, BLUETOOTH_OFF, FAILED }

    class ProblemException(val problem: Problem) : Exception(problem.name)

    private val wifi = context.applicationContext.getSystemService(WifiManager::class.java)
    private val p2p = context.getSystemService(WifiP2pManager::class.java)
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private var channel: WifiP2pManager.Channel? = null
    private var hotspot: WifiManager.LocalOnlyHotspotReservation? = null
    private var groupName: String? = null
    private var groupFrequency = 0

    /** The way in of the network we joined, to come back after it was lost. */
    private var joined: Info? = null
    private var borrowed: ConnectivityManager.NetworkCallback? = null
    private var borrowedLost = false

    /** On a router's network as well, on another channel. The radio then jumps back and forth, and files crawl. */
    val isTornApart: Boolean get() {
        val other = routerFrequency
        if (groupFrequency <= 0 || other <= 0 || other == groupFrequency) return false
        // Two radios: one can stay with the router on 2.4 GHz while the other works for us.
        return !(Build.VERSION.SDK_INT >= 34 && (other < 3000) != (groupFrequency < 3000) && wifi.isDualBandSimultaneousSupported)
    }

    /** One of the two phones has nothing better than 2.4 GHz. */
    private var limited = false
    val isOld: Boolean get() = limited && groupFrequency in 1..4899

    /** In MHz, for people who want to know. 0 when there is no network. */
    val frequency: Int get() = groupFrequency

    /** Wi-Fi Direct on 6 GHz needs Android 16, a radio for it, and the newer WPA3 way of joining. */
    val canSix: Boolean get() = Build.VERSION.SDK_INT >= 36 && wifi.is6GHzBandSupported && p2p?.isWiFiDirectR2Supported == true

    @Suppress("DEPRECATION")
    val routerFrequency: Int get() = try { wifi.connectionInfo?.takeIf { it.networkId != -1 || it.linkSpeed > 0 }?.frequency ?: 0 } catch (_: SecurityException) { 0 }

    /** Only for tests: emulators all have 5 GHz. */
    var likeAnOldPhone = false

    /** What this phone's Wi-Fi can do. Its answer decides which network the two phones meet on. */
    fun radio() = if (likeAnOldPhone) Air.Radio(false, false, 0, 0) else Air.Radio(canSix, hasFive(), routerFrequency, quietChannel())

    /**
     * Some phones forget to tell Android about their 5 GHz. Calling a good phone old would cost it nine tenths of its speed,
     * so any sign of 5 GHz counts, also one from an earlier day.
     */
    private fun hasFive(): Boolean {
        val memory = context.getSharedPreferences("wifi", Context.MODE_PRIVATE)
        if (memory.getBoolean("five", false)) return true
        val five = wifi.is5GHzBandSupported || routerFrequency >= 4900 || groupFrequency >= 4900 ||
            Build.VERSION.SDK_INT >= 30 && (wifi.is6GHzBandSupported || wifi.isWifiStandardSupported(ScanResult.WIFI_STANDARD_11AC)) ||
            try { wifi.scanResults.any { it.frequency >= 4900 } } catch (_: SecurityException) { false }
        if (five) memory.edit().putBoolean("five", true).apply()
        return five
    }

    /** From what the phone has heard lately, without a new search. From Android 13 on Barq has no permission for it, and older phones are the ones that need it. */
    private fun quietChannel(): Int = try {
        Air.quietest(wifi.scanResults.map { intArrayOf(it.frequency, it.level) }.toTypedArray())
    } catch (_: SecurityException) { 0 }

    /** What the person has to switch on first, or null. */
    fun trouble(): Problem? = when {
        !wifi.isWifiEnabled -> Problem.WIFI_OFF
        Build.VERSION.SDK_INT < 33 && !context.getSystemService(LocationManager::class.java).isLocationEnabled -> Problem.LOCATION_OFF
        else -> null
    }

    /** How many phones have joined the network made here. */
    suspend fun guests(): Int = groupInfo()?.takeIf { it.isGroupOwner }?.clientList?.size ?: 0

    /** `simple` is a network for a phone we know nothing about: 2.4 GHz, which every phone can see. */
    suspend fun start(guest: Air.Radio? = null, simple: Boolean = false): Info {
        trouble()?.let { throw ProblemException(it) }
        stop()
        if (simple) {
            createGroup(WifiP2pConfig.GROUP_OWNER_BAND_2GHZ)?.let { return it }
            removeGroup()
            delay(600)
        }
        val mine = radio()
        limited = !mine.five || guest?.five == false
        val plan = Air.plan(mine, guest)
        Log.i(TAG, "plan $plan")
        for (next in plan) {
            val info = when {
                next.frequency > 0 -> createGroup(0, next.frequency)
                next.band == Air.BAND_6 -> createGroup(WifiP2pConfig.GROUP_OWNER_BAND_6GHZ, strong = true)
                next.band == Air.BAND_5 -> createGroup(WifiP2pConfig.GROUP_OWNER_BAND_5GHZ)
                next.band == Air.BAND_2 -> createGroup(WifiP2pConfig.GROUP_OWNER_BAND_2GHZ)
                else -> createGroup(WifiP2pConfig.GROUP_OWNER_BAND_AUTO)
            }
            info?.let { return it }
            removeGroup()
            delay(if (next.frequency > 0 || next.band == Air.BAND_6) 400 else 600)
        }
        startHotspot()?.let { return it }
        throw ProblemException(Problem.FAILED)
    }

    suspend fun stop() {
        removeGroup()
        hotspot?.close()
        hotspot = null
        borrowed?.let { giveBack(it) }
        borrowed = null
        joined = null
        groupName = null
        groupFrequency = 0
    }

    // Joining the network of another Android

    /** Without any question on the screen. Returns where the other phone is, or null when it didn't work. */
    suspend fun join(info: Info, port: Int): InetSocketAddress? {
        stop()
        limited = info.old || !hasFive()
        if (Build.VERSION.SDK_INT >= 34 && info.quick.isNotEmpty() && joinGroup(info, quick = true)) {
            quickAddress(info)?.let { address -> if (answers(address, port)) return InetSocketAddress(address, port) }
            Log.w(TAG, "in, but the quick address doesn't answer")
            joined = null
            removeGroup()
            delay(300)
        }
        if (joinGroup(info, quick = false)) return InetSocketAddress(info.address, port)
        Log.w(TAG, "joining the direct way failed, asking Android for the network instead")
        return if (borrow(info)) InetSocketAddress(info.address, port) else null
    }

    /** The network we joined was lost: go back in, the same way, because the addresses have to stay the same. */
    suspend fun joinAgain(): Boolean = joined?.let { joinGroup(it, wasQuick) } ?: false

    private var wasQuick = false

    private suspend fun quickAddress(info: Info): InetAddress? {
        val name = groupInfo()?.`interface` ?: return null
        return try { withContext(Dispatchers.IO) { InetAddress.getByName(info.quick + "%" + name) } } catch (_: java.io.IOException) { null }
    }

    /** Its own new address needs a moment before Android lets anything out. */
    private suspend fun answers(address: InetAddress, port: Int): Boolean = withContext(Dispatchers.IO) {
        for (i in 0 until 12) {
            try {
                Socket().use { it.connect(InetSocketAddress(address, port), 700) }
                return@withContext true
            } catch (_: java.io.IOException) {
                delay(150)
            }
        }
        false
    }

    val isGuest: Boolean get() = joined != null || borrowed != null

    private suspend fun joinGroup(info: Info, quick: Boolean): Boolean {
        val manager = p2p ?: return false
        val ch = openChannel() ?: return false
        for (attempt in 0..(if (quick) 0 else 2)) {
            val config = try {
                WifiP2pConfig.Builder().setNetworkName(info.ssid).setPassphrase(info.password).apply {
                    // Without waiting for an address: it takes the other phone a second or more to hand one out.
                    if (quick && Build.VERSION.SDK_INT >= 34) setGroupClientIpProvisioningMode(WifiP2pConfig.GROUP_CLIENT_IP_PROVISIONING_MODE_IPV6_LINK_LOCAL)
                    // Looking on one channel only takes a moment. The last time everywhere, in case that was wrong.
                    if (info.frequency > 0 && attempt < 2) setGroupOperatingFrequency(info.frequency)
                    if (info.strong && Build.VERSION.SDK_INT >= 36) setPccModeConnectionType(WifiP2pConfig.PCC_MODE_CONNECTION_TYPE_R2_ONLY)
                }.build()
            } catch (e: RuntimeException) {
                return false
            }
            val accepted = asked(6000) { manager.connect(ch, config, it) }
            if (accepted) {
                repeat(if (attempt == 2) 75 else 45) {
                    val group = groupInfo()
                    if (group != null && !group.isGroupOwner && group.networkName == info.ssid && (quick || addressOf(group.`interface`) != null)) {
                        joined = info
                        wasQuick = quick
                        groupName = info.ssid
                        groupFrequency = if (group.frequency > 0) group.frequency else info.frequency
                        Log.i(TAG, "joined on $groupFrequency MHz, attempt $attempt" + if (quick) ", the quick way" else "")
                        return true
                    }
                    delay(200)
                }
            }
            asked(2000) { manager.cancelConnect(ch, it) }
            removeGroup()
            delay(400)
        }
        return false
    }

    /** The way any phone joins any network. Android asks the person, and it takes longer, but it works nearly everywhere. */
    private suspend fun borrow(info: Info): Boolean {
        val specifier = WifiNetworkSpecifier.Builder().setSsid(info.ssid)
            .apply { if (info.strong) setWpa3Passphrase(info.password) else setWpa2Passphrase(info.password) }.build()
        val request = NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).setNetworkSpecifier(specifier).build()
        borrowedLost = false
        val got = withTimeoutOrNull(45_000) {
            suspendCancellableCoroutine { cont ->
                val callback = object : ConnectivityManager.NetworkCallback() {
                    override fun onAvailable(network: Network) {
                        connectivity.bindProcessToNetwork(network)
                        borrowedLost = false
                        if (cont.isActive) cont.resume(true)
                    }
                    override fun onUnavailable() { if (cont.isActive) cont.resume(false) }
                    override fun onLost(network: Network) { borrowedLost = true }
                }
                borrowed = callback
                try { connectivity.requestNetwork(request, callback, 40_000) } catch (_: RuntimeException) { cont.resume(false) }
            }
        } == true
        if (!got) {
            borrowed?.let { giveBack(it) }
            borrowed = null
        }
        return got
    }

    private fun giveBack(callback: ConnectivityManager.NetworkCallback) {
        connectivity.bindProcessToNetwork(null)
        try { connectivity.unregisterNetworkCallback(callback) } catch (_: IllegalArgumentException) { }
    }

    private suspend fun asked(limit: Long, ask: (WifiP2pManager.ActionListener) -> Unit): Boolean = withTimeoutOrNull(limit) {
        suspendCancellableCoroutine { cont ->
            ask(object : WifiP2pManager.ActionListener {
                override fun onSuccess() { if (cont.isActive) cont.resume(true) }
                override fun onFailure(reason: Int) { Log.w(TAG, "refused: $reason"); if (cont.isActive) cont.resume(false) }
            })
        }
    } == true

    /** False once Android has taken the network down, for example because Wi-Fi was switched off. */
    suspend fun isUp(): Boolean {
        if (hotspot != null) return true
        if (borrowed != null) return !borrowedLost
        val name = groupName ?: return false
        return groupInfo()?.networkName == name
    }

    // Wi-Fi Direct

    private fun openChannel(): WifiP2pManager.Channel? =
        channel ?: p2p?.initialize(context, Looper.getMainLooper()) { channel = null }.also { channel = it }

    private suspend fun createGroup(band: Int, frequency: Int = 0, strong: Boolean = false): Info? {
        val manager = p2p ?: return null
        val ch = openChannel() ?: return null
        val name = "DIRECT-" + random(2) + "-Barq"
        val password = random(12)
        val config = try {
            WifiP2pConfig.Builder().setNetworkName(name).setPassphrase(password)
                .apply {
                    if (frequency > 0) setGroupOperatingFrequency(frequency) else setGroupOperatingBand(band)
                    if (strong && Build.VERSION.SDK_INT >= 36) setPccModeConnectionType(WifiP2pConfig.PCC_MODE_CONNECTION_TYPE_R2_ONLY)
                }.build()
        } catch (e: IllegalArgumentException) {
            return null
        }
        if (!asked(6000) { manager.createGroup(ch, config, it) }) return null
        // "Success" only means the request was taken. Wait for the network itself.
        repeat(40) {
            val group = groupInfo()
            if (group != null && group.isGroupOwner && group.networkName == name) {
                val address = addressOf(group.`interface`) ?: ownerAddress()
                if (address != null) {
                    groupName = name
                    groupFrequency = group.frequency
                    if (groupFrequency >= 4900) hasFive()
                    Log.i(TAG, "made a network on $groupFrequency MHz")
                    return Info(name, group.passphrase ?: password, address, group.frequency >= 4900, group.frequency, strong, quickOf(group.`interface`))
                }
            }
            delay(200)
        }
        return null
    }

    private suspend fun groupInfo(): WifiP2pGroup? {
        val manager = p2p ?: return null
        val ch = openChannel() ?: return null
        return withTimeoutOrNull(3000) {
            suspendCancellableCoroutine { cont -> manager.requestGroupInfo(ch) { if (cont.isActive) cont.resume(it) } }
        }
    }

    private suspend fun ownerAddress(): String? {
        val manager = p2p ?: return null
        val ch = openChannel() ?: return null
        return withTimeoutOrNull(3000) {
            suspendCancellableCoroutine { cont ->
                manager.requestConnectionInfo(ch) { info -> if (cont.isActive) cont.resume(info?.groupOwnerAddress?.hostAddress) }
            }
        }
    }

    private suspend fun removeGroup() {
        val manager = p2p ?: return
        val ch = openChannel() ?: return
        if (groupInfo() == null) return
        asked(3000) { manager.removeGroup(ch, it) }
    }

    // Fallback: a hotspot that only this app's visitors use

    private suspend fun startHotspot(): Info? {
        val before = addresses()
        val reservation: WifiManager.LocalOnlyHotspotReservation = withTimeoutOrNull(12_000) {
            suspendCancellableCoroutine<WifiManager.LocalOnlyHotspotReservation?> { cont ->
                try {
                    wifi.startLocalOnlyHotspot(object : WifiManager.LocalOnlyHotspotCallback() {
                        override fun onStarted(r: WifiManager.LocalOnlyHotspotReservation) { if (cont.isActive) cont.resume(r) else r.close() }
                        override fun onFailed(reason: Int) { if (cont.isActive) cont.resume(null) }
                    }, Handler(Looper.getMainLooper()))
                } catch (e: RuntimeException) {
                    cont.resume(null)
                }
            }
        } ?: return null
        val ssid: String?
        val password: String?
        if (Build.VERSION.SDK_INT >= 30) {
            val config = reservation.softApConfiguration
            @Suppress("DEPRECATION")
            ssid = config.ssid
            password = config.passphrase
        } else {
            @Suppress("DEPRECATION")
            val config = reservation.wifiConfiguration
            @Suppress("DEPRECATION")
            ssid = config?.SSID
            @Suppress("DEPRECATION")
            password = config?.preSharedKey
        }
        repeat(20) {
            val address = (addresses() - before).firstOrNull()
            if (address != null && ssid != null && password != null) {
                hotspot = reservation
                return Info(ssid.trim('"'), password.trim('"'), address, false)
            }
            delay(200)
        }
        reservation.close()
        return null
    }

    private fun addresses(): Set<String> = try {
        NetworkInterface.getNetworkInterfaces().toList().filter { it.isUp && !it.isLoopback }
            .flatMap { it.inetAddresses.toList() }.filter { it is Inet4Address && it.isSiteLocalAddress }.mapNotNull { it.hostAddress }.toSet()
    } catch (e: java.net.SocketException) {
        emptySet()
    }

    /** This phone's own address on a network, the kind that needs nobody to hand it out. */
    private fun quickOf(name: String?): String = try {
        name?.let { NetworkInterface.getByName(it) }?.inetAddresses?.toList()?.firstOrNull { it is Inet6Address && it.isLinkLocalAddress }?.hostAddress?.substringBefore('%').orEmpty()
    } catch (e: java.net.SocketException) {
        ""
    }

    private fun addressOf(name: String?): String? = try {
        name?.let { NetworkInterface.getByName(it) }?.inetAddresses?.toList()?.firstOrNull { it is Inet4Address }?.hostAddress
    } catch (e: java.net.SocketException) {
        null
    }

    companion object {
        private const val LETTERS = "abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        private const val TAG = "BarqNet"
        private val secure = SecureRandom()
        fun number(): Int = secure.nextInt()
        fun random(length: Int): String = (1..length).map { LETTERS[secure.nextInt(LETTERS.length)] }.joinToString("")
    }
}
