package com.mustafanabil.barq

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.ParcelUuid
import android.util.Log
import com.mustafanabil.barq.engine.BarqException
import com.mustafanabil.barq.engine.Greeting
import java.io.IOException
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread

/**
 * How two Android phones find each other: the receiver says its name over Bluetooth, the sender listens.
 * Bluetooth only carries the greeting (see Greeting.java). The files go over a direct Wi-Fi network.
 */
@SuppressLint("MissingPermission")
class Door(private val context: Context) {
    /** A phone nearby that is ready to receive. */
    class Nearby(val id: Int, val name: String, val device: BluetoothDevice?, val channel: Int, var strength: Int, var seen: Long)

    /** Somebody at our door. Answer with [welcome] or [refuse]. */
    class Visit(private val greeting: Greeting, private val socket: BluetoothSocket) {
        val ask: Greeting.Ask get() = greeting.ask
        @Volatile private var answered = false
        private var gone = false
        /** The visitor left before there was an answer. */
        var onGone: () -> Unit = { }
            @Synchronized set(value) { field = value; if (gone) value() }

        /** Nothing more is expected from the visitor, so the end of the stream means that it has left. */
        internal fun wait() {
            try { while (socket.inputStream.read() >= 0) { /* nothing to say */ } } catch (_: IOException) { }
            if (!answered) synchronized(this) { gone = true; onGone() }
            close()
        }

        fun welcome(door: Greeting.Door) { answered = true; greeting.welcome(door) }

        fun refuse(why: String) {
            answered = true
            try { greeting.refuse(why); Thread.sleep(600) } catch (_: IOException) { }
            close()
        }

        private fun close() { try { socket.close() } catch (_: IOException) { } }
    }

    private val adapter: BluetoothAdapter? get() = context.getSystemService(BluetoothManager::class.java)?.adapter
    val isOn: Boolean get() = try { adapter?.isEnabled == true } catch (_: SecurityException) { false }

    // Being found

    private var server: BluetoothServerSocket? = null
    private var saying: AdvertiseCallback? = null
    private val mark = DirectNetwork.number()

    val isOpen: Boolean get() = server != null

    /** Safe to call again and again. Returns false when this phone can't be found by Bluetooth. */
    fun open(name: String, knocked: (Visit) -> Unit): Boolean {
        if (server != null) return true
        val teller = adapter?.bluetoothLeAdvertiser ?: return false
        val socket = try { adapter?.listenUsingInsecureL2capChannel() } catch (e: Exception) { Log.w(TAG, "listen", e); null } ?: return false
        server = socket
        thread(name = "barq-door", isDaemon = true) {
            while (server === socket) {
                val guest = try { socket.accept() } catch (_: IOException) { break }
                thread(name = "barq-visit", isDaemon = true) {
                    try {
                        val visit = Visit(Greeting.hear(guest.inputStream, guest.outputStream), guest)
                        knocked(visit)
                        visit.wait()
                    } catch (e: IOException) {
                        Log.w(TAG, "greeting", e)
                        try { guest.close() } catch (_: IOException) { }
                    }
                }
            }
        }
        val callback = object : AdvertiseCallback() {
            override fun onStartFailure(code: Int) {
                Log.w(TAG, "advertise $code")
                if (code != ADVERTISE_FAILED_ALREADY_STARTED && saying === this) close()
            }
        }
        saying = callback
        val settings = AdvertiseSettings.Builder().setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_MEDIUM).setConnectable(true).build()
        val card = AdvertiseData.Builder().setIncludeDeviceName(false).addServiceUuid(SERVICE).build()
        val more = AdvertiseData.Builder().setIncludeDeviceName(false).addManufacturerData(MAKER, pack(mark, socket.psm, name)).build()
        try { teller.startAdvertising(settings, card, more, callback) } catch (e: RuntimeException) { Log.w(TAG, "advertise", e); close(); return false }
        return true
    }

    fun close() {
        saying?.let { try { adapter?.bluetoothLeAdvertiser?.stopAdvertising(it) } catch (_: RuntimeException) { } }
        saying = null
        val socket = server
        server = null
        try { socket?.close() } catch (_: IOException) { }
    }

    // Finding

    private val found = ConcurrentHashMap<Int, Nearby>()
    private var looking: ScanCallback? = null

    /** Who is there now, the nearest first when two appear together. Nobody jumps around afterwards. */
    fun nearby(): List<Nearby> {
        val now = System.nanoTime()
        found.values.removeAll { now - it.seen > 7_000_000_000L }
        return order.mapNotNull { found[it] } + found.values.filter { it.id !in order }.sortedByDescending { it.strength }.also { fresh -> order += fresh.map { it.id } }
    }

    private val order = ArrayList<Int>()

    /** Safe to call again and again. */
    fun look(): Boolean {
        if (looking != null) return true
        val scanner = adapter?.bluetoothLeScanner ?: return false
        val callback = object : ScanCallback() {
            override fun onScanResult(type: Int, result: ScanResult) {
                val (id, channel, name) = unpack(result.scanRecord?.getManufacturerSpecificData(MAKER) ?: return) ?: return
                val known = found[id]
                if (known == null || known.device?.address != result.device.address || known.channel != channel) {
                    found[id] = Nearby(id, name, result.device, channel, result.rssi, System.nanoTime())
                } else {
                    known.seen = System.nanoTime()
                }
            }

            override fun onBatchScanResults(results: MutableList<ScanResult>) = results.forEach { onScanResult(0, it) }

            override fun onScanFailed(code: Int) {
                Log.w(TAG, "scan $code")
                if (looking === this) looking = null
            }
        }
        looking = callback
        val filter = ScanFilter.Builder().setServiceUuid(SERVICE).build()
        try {
            scanner.startScan(listOf(filter), ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(), callback)
        } catch (e: RuntimeException) {
            Log.w(TAG, "scan", e)
            looking = null
            return false
        }
        return true
    }

    fun stopLooking() {
        looking?.let { try { adapter?.bluetoothLeScanner?.stopScan(it) } catch (_: RuntimeException) { } }
        looking = null
        found.clear()
        order.clear()
    }

    // Knocking

    @Volatile private var line: BluetoothSocket? = null

    /** Blocks until the other person has said yes or no. */
    fun knock(to: Nearby, ask: Greeting.Ask, heard: () -> Unit): Greeting.Door {
        var last: IOException? = null
        for (attempt in 0..2) {
            val socket = to.device?.createInsecureL2capChannel(to.channel) ?: throw IOException("no device")
            line = socket
            var spoke = false
            try {
                socket.connect()
                return Greeting.knock(socket.inputStream, socket.outputStream, ask) { spoke = true; heard() }
            } catch (e: BarqException) {
                throw e
            } catch (e: IOException) {
                Log.w(TAG, "knock $attempt", e)
                last = e
                // Somebody was already being asked: don't ask twice. Or we hung up ourselves.
                if (spoke || line !== socket) break
                Thread.sleep(300)
            } finally {
                try { socket.close() } catch (_: IOException) { }
            }
        }
        throw last ?: IOException("knock")
    }

    /** The person changed their mind. */
    fun hangUp() {
        val socket = line
        line = null
        thread(isDaemon = true) { try { socket?.close() } catch (_: IOException) { } }
    }

    companion object {
        private const val TAG = "BarqDoor"
        private val SERVICE = ParcelUuid.fromString("8f3b0001-6b1e-4e0b-9d1a-62617271b421")
        private const val MAKER = 0xFFFF // for whoever has no number of their own

        /** What fits next to the name in one small Bluetooth packet: [mark u32][channel u16][name, up to 21 bytes]. */
        fun pack(mark: Int, channel: Int, name: String): ByteArray {
            var short = name.trim()
            while (short.toByteArray().size > 21) short = short.substring(0, short.offsetByCodePoints(short.length, -1))
            val text = short.toByteArray()
            return ByteBuffer.allocate(6 + text.size).putInt(mark).putShort(channel.toShort()).put(text).array()
        }

        fun unpack(data: ByteArray): Triple<Int, Int, String>? {
            if (data.size < 7) return null
            val b = ByteBuffer.wrap(data)
            return Triple(b.int, b.short.toInt() and 0xFFFF, String(data, 6, data.size - 6))
        }
    }
}
