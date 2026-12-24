package com.mustafanabil.barq

import android.annotation.SuppressLint
import android.content.Context
import android.location.LocationManager
import android.net.wifi.WifiManager
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pGroup
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import java.net.Inet4Address
import java.net.NetworkInterface
import java.security.SecureRandom
import kotlin.coroutines.resume

/**
 * Creates a private Wi-Fi network on this phone that the iPhone joins like any other network.
 *
 * It is a Wi-Fi Direct group on the 5 GHz band: one hop, no router, no internet, WPA2 encrypted.
 * If the phone can't do that, a local hotspot is the fallback.
 */
@SuppressLint("MissingPermission")
class DirectNetwork(private val context: Context) {
    class Info(val ssid: String, val password: String, val address: String, val fast: Boolean)

    enum class Problem { WIFI_OFF, LOCATION_OFF, FAILED }

    class ProblemException(val problem: Problem) : Exception(problem.name)

    private val wifi = context.applicationContext.getSystemService(WifiManager::class.java)
    private val p2p = context.getSystemService(WifiP2pManager::class.java)
    private var channel: WifiP2pManager.Channel? = null
    private var hotspot: WifiManager.LocalOnlyHotspotReservation? = null
    private var groupName: String? = null
    private var groupFrequency = 0

    /** On a router's network as well, on another channel. The radio then jumps back and forth, and files crawl. */
    val isTornApart: Boolean get() { val other = routerFrequency; return groupFrequency > 0 && other > 0 && other != groupFrequency }

    @Suppress("DEPRECATION")
    private val routerFrequency: Int get() = try { wifi.connectionInfo?.takeIf { it.networkId != -1 || it.linkSpeed > 0 }?.frequency ?: 0 } catch (_: SecurityException) { 0 }

    suspend fun start(): Info {
        if (!wifi.isWifiEnabled) throw ProblemException(Problem.WIFI_OFF)
        if (Build.VERSION.SDK_INT < 33 && !context.getSystemService(LocationManager::class.java).isLocationEnabled) {
            throw ProblemException(Problem.LOCATION_OFF)
        }
        stop()
        // Joined to a fast router: its channel is the one place where the radio doesn't have to jump.
        // (Only channels every phone may open a network on.)
        val router = routerFrequency
        if (router in 5180..5240 || router in 5745..5825) {
            createGroup(0, router)?.let { return it }
            removeGroup()
            delay(400)
        }
        // 5 GHz first: several times faster than 2.4 GHz. Try it twice, since the first request
        // after another app used Wi-Fi Direct often comes back "busy".
        for (band in listOf(WifiP2pConfig.GROUP_OWNER_BAND_5GHZ, WifiP2pConfig.GROUP_OWNER_BAND_5GHZ, WifiP2pConfig.GROUP_OWNER_BAND_AUTO)) {
            createGroup(band)?.let { return it }
            removeGroup()
            delay(600)
        }
        startHotspot()?.let { return it }
        throw ProblemException(Problem.FAILED)
    }

    suspend fun stop() {
        removeGroup()
        hotspot?.close()
        hotspot = null
        groupName = null
        groupFrequency = 0
    }

    /** False once Android has taken the network down, for example because Wi-Fi was switched off. */
    suspend fun isUp(): Boolean {
        if (hotspot != null) return true
        val name = groupName ?: return false
        return groupInfo()?.networkName == name
    }

    // Wi-Fi Direct

    private fun openChannel(): WifiP2pManager.Channel? =
        channel ?: p2p?.initialize(context, Looper.getMainLooper()) { channel = null }.also { channel = it }

    private suspend fun createGroup(band: Int, frequency: Int = 0): Info? {
        val manager = p2p ?: return null
        val ch = openChannel() ?: return null
        val name = "DIRECT-" + random(2) + "-Barq"
        val password = random(12)
        val config = try {
            WifiP2pConfig.Builder().setNetworkName(name).setPassphrase(password)
                .apply { if (frequency > 0) setGroupOperatingFrequency(frequency) else setGroupOperatingBand(band) }.build()
        } catch (e: IllegalArgumentException) {
            return null
        }
        val accepted = withTimeoutOrNull(6000) {
            suspendCancellableCoroutine { cont ->
                manager.createGroup(ch, config, object : WifiP2pManager.ActionListener {
                    override fun onSuccess() { if (cont.isActive) cont.resume(true) }
                    override fun onFailure(reason: Int) { if (cont.isActive) cont.resume(false) }
                })
            }
        }
        if (accepted != true) return null
        // "Success" only means the request was taken. Wait for the network itself.
        repeat(40) {
            val group = groupInfo()
            if (group != null && group.isGroupOwner && group.networkName == name) {
                val address = addressOf(group.`interface`) ?: ownerAddress()
                if (address != null) {
                    groupName = name
                    groupFrequency = group.frequency
                    return Info(name, group.passphrase ?: password, address, group.frequency >= 4900)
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
        withTimeoutOrNull(3000) {
            suspendCancellableCoroutine { cont ->
                manager.removeGroup(ch, object : WifiP2pManager.ActionListener {
                    override fun onSuccess() { if (cont.isActive) cont.resume(Unit) }
                    override fun onFailure(reason: Int) { if (cont.isActive) cont.resume(Unit) }
                })
            }
        }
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

    private fun addressOf(name: String?): String? = try {
        name?.let { NetworkInterface.getByName(it) }?.inetAddresses?.toList()?.firstOrNull { it is Inet4Address }?.hostAddress
    } catch (e: java.net.SocketException) {
        null
    }

    companion object {
        private const val LETTERS = "abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        private val secure = SecureRandom()
        fun random(length: Int): String = (1..length).map { LETTERS[secure.nextInt(LETTERS.length)] }.joinToString("")
    }
}
