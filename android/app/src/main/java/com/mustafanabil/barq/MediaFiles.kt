package com.mustafanabil.barq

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
import android.webkit.MimeTypeMap
import com.mustafanabil.barq.engine.ReceiveSession
import com.mustafanabil.barq.engine.SendSession
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.nio.channels.FileChannel
import java.util.Collections
import java.util.concurrent.atomic.AtomicLong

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

    override fun create(index: Int, item: ReceiveSession.Item): ReceiveSession.Target {
        val name = item.name
        val ext = name.substringAfterLast('.', "").lowercase()
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
        val downloads = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val (collection, folder) = when {
            mime.startsWith("image/") -> MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) to "Pictures/Barq"
            mime.startsWith("video/") -> MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) to "Movies/Barq"
            else -> downloads to "Download/Barq"
        }
        val isMedia = collection != downloads
        return try {
            timed(createTime) {
                // A photo from another Android goes where it was over there, so that the camera's photos are the camera's photos here too.
                if (isMedia && item.folder.isNotEmpty() && !(item.folder.startsWith("Movies/") && mime.startsWith("image/"))) {
                    try { return@timed open(collection, item.folder, name, mime, true, item) } catch (_: Exception) { }
                }
                open(collection, folder, name, mime, isMedia, item)
            }
        } catch (e: Exception) {
            // The gallery doesn't take every format. Downloads does.
            if (!isMedia) throw IOException("$name: ${e.message}", e)
            open(downloads, "Download/Barq", name, mime, false, item)
        }
    }

    private fun open(collection: Uri, folder: String, name: String, mime: String, isMedia: Boolean, item: ReceiveSession.Item): ReceiveSession.Target {
        val date = item.date
        val uri = resolver.insert(collection, ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            if (date > 0 && isMedia) put(MediaStore.MediaColumns.DATE_TAKEN, date)
        }) ?: throw IOException("insert $name")
        val pfd = try {
            resolver.openFileDescriptor(uri, "rw") ?: throw IOException("open $name")
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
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
                try { channel.close(); pfd.close() } catch (_: IOException) { }
                try { resolver.delete(uri, null, null) } catch (_: RuntimeException) { }
            }
        }
    }
}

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
