package com.mustafanabil.barq

import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.util.Log
import android.webkit.MimeTypeMap
import com.mustafanabil.barq.engine.ReceiveSession
import com.mustafanabil.barq.engine.SendSession
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.nio.channels.FileChannel
import java.util.Collections
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import kotlin.concurrent.thread

/** Saves incoming files where people look for them: photos in the gallery, the rest in Downloads. */
class MediaSink(context: Context, private val ledger: Ledger? = null) : ReceiveSession.Sink {
    private val resolver: ContentResolver = context.contentResolver
    val saved: MutableList<Uri> = Collections.synchronizedList(mutableListOf())
    /** Time spent in Android's media database, for the speed test. */
    private val createTime = AtomicLong()
    private val commitTime = AtomicLong()
    fun timings() = "create ${createTime.get() / 1_000_000} ms, publish ${commitTime.get() / 1_000_000} ms, ${saved.size} files"

    private inline fun <T> timed(total: AtomicLong, block: () -> T): T {
        val start = System.nanoTime()
        try { return block() } finally { total.addAndGet(System.nanoTime() - start) }
    }

    /** Where one file goes. */
    private class Place(val collection: Uri, val folder: String, val name: String, val mime: String, val isMedia: Boolean, val item: ReceiveSession.Item) {
        val key: String get() = "$folder/$name".lowercase()

        fun values() = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            if (item.date > 0 && isMedia) put(MediaStore.MediaColumns.DATE_TAKEN, item.date)
        }
    }

    private val downloads = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)

    private fun place(item: ReceiveSession.Item): Place {
        val ext = item.name.substringAfterLast('.', "").lowercase()
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
        // A photo from another Android goes where it was over there, so that the camera's photos are the camera's photos here too.
        val album = item.folder.takeIf { it.isNotEmpty() && !(it.startsWith("Movies/") && mime.startsWith("image/")) }
        return when {
            mime.startsWith("image/") -> claim(Place(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), album ?: "Pictures/Barq", item.name, mime, true, item))
            mime.startsWith("video/") -> claim(Place(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), album ?: "Movies/Barq", item.name, mime, true, item))
            else -> claim(Place(downloads, "Download/Barq", item.name, mime, false, item))
        }
    }

    /** Two photos that are still arriving can have the same name. Android only sorts that out for files that are finished. */
    private fun claim(p: Place): Place {
        val base = p.name.substringBeforeLast('.')
        val end = if (p.name.contains('.')) "." + p.name.substringAfterLast('.') else ""
        var now = p
        var n = 1
        while (!busy.add(now.key)) now = Place(p.collection, p.folder, "$base (${n++})$end", p.mime, p.isMedia, p.item)
        return now
    }

    // Android's media database takes long for each new file, and much less for many at once. So the files that come next
    // are entered ahead of time, while the ones before them are still travelling.

    private class Ready(val place: Place, val uri: Uri)

    private var groups: List<CompletableFuture<Map<Int, Ready>>> = emptyList()
    @Volatile private var furthest = 0
    @Volatile private var over = false
    private val unused = ConcurrentHashMap<Int, Ready>()

    override fun begin(items: List<ReceiveSession.Item>) {
        if (items.size < 4) return
        groups = List((items.size + GROUP - 1) / GROUP) { CompletableFuture() }
        thread(name = "barq-prepare", isDaemon = true) {
            for ((g, group) in groups.withIndex()) {
                while (!over && g * GROUP > furthest + 2 * GROUP) Thread.sleep(15)
                if (over) { group.complete(emptyMap()); continue }
                group.complete(try { timed(createTime) { enter(items, g * GROUP) } } catch (e: Exception) { Log.w("BarqSave", "group $g", e); emptyMap() })
            }
        }
    }

    private fun enter(items: List<ReceiveSession.Item>, first: Int): Map<Int, Ready> {
        val places = (first until minOf(items.size, first + GROUP)).associateWith { place(items[it]) }
        try {
            val work = ArrayList(places.values.map { ContentProviderOperation.newInsert(it.collection).withValues(it.values()).build() })
            val results = resolver.applyBatch(MediaStore.AUTHORITY, work)
            val ready = places.entries.mapIndexedNotNull { i, (index, place) -> results[i].uri?.let { index to Ready(place, it) } }.toMap()
            unused.putAll(ready)
            return ready
        } catch (e: Exception) {
            // One of them is a kind the gallery doesn't take. Then each on its own.
            places.values.forEach { busy.remove(it.key) }
            throw e
        }
    }

    override fun end() {
        if (over) return
        over = true
        val left = unused.values.toList()
        unused.clear()
        if (left.isNotEmpty()) thread(isDaemon = true) {
            for (r in left) { try { resolver.delete(r.uri, null, null) } catch (_: RuntimeException) { }; busy.remove(r.place.key) }
        }
    }

    override fun create(index: Int, item: ReceiveSession.Item): ReceiveSession.Target {
        furthest = maxOf(furthest, index)
        val ready = groups.getOrNull(index / GROUP)?.get()?.get(index)
        if (ready != null && unused.remove(index) != null) {
            try { return open(ready.place, ready.uri) } catch (e: Exception) { Log.w("BarqSave", "open ${item.name}", e) }
        }
        val place = place(item)
        return try {
            timed(createTime) { open(place, insert(place)) }
        } catch (e: Exception) {
            busy.remove(place.key)
            // The gallery doesn't take every format, nor every folder. Its own folder first, then Downloads.
            if (!place.isMedia) throw IOException("${item.name}: ${e.message}", e)
            val second = claim(Place(place.collection, if (place.mime.startsWith("image/")) "Pictures/Barq" else "Movies/Barq", item.name, place.mime, true, item))
            try { open(second, insert(second)) } catch (_: Exception) {
                busy.remove(second.key)
                val last = claim(Place(downloads, "Download/Barq", item.name, place.mime, false, item))
                open(last, insert(last))
            }
        }
    }

    private fun insert(p: Place): Uri = resolver.insert(p.collection, p.values()) ?: throw IOException("insert ${p.name}")

    private fun open(place: Place, uri: Uri): ReceiveSession.Target {
        val item = place.item
        val isMedia = place.isMedia
        val date = item.date
        val pfd = try {
            resolver.openFileDescriptor(uri, "rw") ?: throw IOException("open ${item.name}")
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            busy.remove(place.key)
            throw e
        }
        val channel = FileOutputStream(pfd.fileDescriptor).channel
        return object : ReceiveSession.Target {
            override fun channel(): FileChannel = channel

            override fun commit(): Boolean {
                // Saved during a move that was broken off before the other phone heard about it.
                if (ledger != null && item.id.isNotEmpty() && ledger.has(item.id)) {
                    abort()
                    return isMedia
                }
                channel.close()
                pfd.close()
                if (date > 0) keepDate(uri, date)
                timed(commitTime) { resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null) }
                busy.remove(place.key)
                saved.add(uri)
                if (item.id.isNotEmpty()) ledger?.add(listOf(item.id))
                return isMedia
            }

            /** Without this the gallery would show old photos as taken today. */
            private fun keepDate(uri: Uri, date: Long) {
                try {
                    resolver.query(uri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null)?.use { c ->
                        if (c.moveToFirst()) c.getString(0)?.let { File(it).setLastModified(date) }
                    }
                } catch (_: RuntimeException) { }
            }

            override fun abort() {
                busy.remove(place.key)
                try { channel.close(); pfd.close() } catch (_: IOException) { }
                try { resolver.delete(uri, null, null) } catch (_: RuntimeException) { }
            }
        }
    }
}

private const val GROUP = 40
/** Names of files that are still arriving, in all transfers. */
private val busy: MutableSet<String> = ConcurrentHashMap.newKeySet()

/** Turns picked or shared items into files the engine can read from several places at once. */
object Picked {
    fun sources(context: Context, uris: List<Uri>): List<SendSession.Source> {
        val scratch = File(context.cacheDir, "outgoing").apply { deleteRecursively(); mkdirs() }
        return uris.mapNotNull { uri ->
            try { source(context, uri, scratch) } catch (_: Exception) { null }
        }
    }

    /** About how much that is, without opening anything. */
    fun bytes(context: Context, uris: List<Uri>): Long = uris.sumOf { uri ->
        try {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c -> if (c.moveToFirst()) c.getLong(0) else 0L } ?: 0L
        } catch (_: RuntimeException) { 0L }
    }

    private fun source(context: Context, uri: Uri, scratch: File): SendSession.Source? {
        val resolver = context.contentResolver
        var name = uri.lastPathSegment?.substringAfterLast('/') ?: "File"
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0)?.let { name = it }
        }
        if (!name.contains('.')) {
            MimeTypeMap.getSingleton().getExtensionFromMimeType(resolver.getType(uri))?.let { name = "$name.$it" }
        }
        val direct = resolver.openFileDescriptor(uri, "r")?.use { pfd -> if (seekable(pfd)) pfd.statSize else -1L } ?: return null
        if (direct >= 0) {
            return object : SendSession.Source {
                override fun name() = name
                override fun size() = direct
                override fun open(): FileChannel =
                    ParcelFileDescriptor.AutoCloseInputStream(resolver.openFileDescriptor(uri, "r") ?: throw IOException(name)).channel
            }
        }
        // Cloud files arrive as a stream: keep a copy that can be read in any order.
        val copy = File(scratch, "${System.nanoTime()}")
        resolver.openInputStream(uri)?.use { input -> copy.outputStream().use { input.copyTo(it, 1 shl 20) } } ?: return null
        return object : SendSession.Source {
            override fun name() = name
            override fun size() = copy.length()
            override fun open(): FileChannel = FileInputStream(copy).channel
        }
    }

    private fun seekable(pfd: ParcelFileDescriptor): Boolean = try {
        Os.lseek(pfd.fileDescriptor, 0, OsConstants.SEEK_CUR)
        pfd.statSize >= 0
    } catch (_: ErrnoException) {
        false
    }
}
