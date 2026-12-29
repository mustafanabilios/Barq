package com.mustafanabil.barq

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import com.mustafanabil.barq.engine.MoveSender
import com.mustafanabil.barq.engine.SendSession
import java.io.File
import java.io.IOException
import java.nio.channels.FileChannel

/** One photo or video in the gallery. */
class Shot(val uri: Uri, val name: String, val size: Long, val date: Long, val favorite: Boolean, val video: Boolean, val folder: String = "") {
    /** Stays the same as long as the photo does. */
    val id: String get() = "${uri.pathSegments.firstOrNull()}/${uri.lastPathSegment}/$size"
}

/** The whole gallery, newest first. */
object Library {
    /** Location inside photos is hidden from apps that don't ask for it, and would be lost on the way. */
    val permissions: Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO,
            Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED, Manifest.permission.ACCESS_MEDIA_LOCATION)
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO, Manifest.permission.ACCESS_MEDIA_LOCATION)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.ACCESS_MEDIA_LOCATION)
    }

    private fun has(context: Context, permission: String) = context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** All photos, not only the ones picked in Android's "select photos" question. */
    fun allowed(context: Context) =
        if (Build.VERSION.SDK_INT >= 33) has(context, Manifest.permission.READ_MEDIA_IMAGES) && has(context, Manifest.permission.READ_MEDIA_VIDEO)
        else has(context, Manifest.permission.READ_EXTERNAL_STORAGE)

    fun read(context: Context): List<Shot> {
        val volume = MediaStore.VOLUME_EXTERNAL
        val all = shots(context, MediaStore.Images.Media.getContentUri(volume), false) + shots(context, MediaStore.Video.Media.getContentUri(volume), true)
        return all.sortedByDescending { it.date }
    }

    private fun shots(context: Context, collection: Uri, video: Boolean): List<Shot> {
        val columns = mutableListOf(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_TAKEN, MediaStore.MediaColumns.DATE_MODIFIED, MediaStore.MediaColumns.RELATIVE_PATH)
        if (Build.VERSION.SDK_INT >= 30) columns += MediaStore.MediaColumns.IS_FAVORITE
        val list = ArrayList<Shot>()
        context.contentResolver.query(collection, columns.toTypedArray(), null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val size = c.getLong(2)
                if (size <= 0) continue
                val taken = if (c.isNull(3)) 0L else c.getLong(3)
                list += Shot(ContentUris.withAppendedId(collection, c.getLong(0)), c.getString(1) ?: continue, size,
                    if (taken > 0) taken else c.getLong(4) * 1000, Build.VERSION.SDK_INT >= 30 && c.getInt(6) == 1, video, c.getString(5)?.trim('/').orEmpty())
            }
        }
        return list
    }

    /** With the place it was taken, when Android lets us. */
    fun original(context: Context, shot: Shot): Uri =
        if (has(context, Manifest.permission.ACCESS_MEDIA_LOCATION)) MediaStore.setRequireOriginal(shot.uri) else shot.uri
}

/** Gives the gallery away a batch at a time, and remembers what has arrived. */
class LibrarySource(private val context: Context, private val shots: List<Shot>, private val ledger: Ledger) : MoveSender.Source {
    private val total = shots.sumOf { it.size }
    private var index = 0
    @Volatile private var unreadable = 0

    override fun items() = shots.size
    override fun units() = total
    override fun left() = unreadable
    override fun saved(ids: List<String>) = ledger.add(ids)

    override fun next(): MoveSender.Batch? {
        if (index >= shots.size) return null
        val limit = if (index == 0) 80_000_000L else 1_000_000_000L
        val files = ArrayList<SendSession.Source>()
        val ids = ArrayList<String>()
        var units = 0L
        var count = 0
        while (index < shots.size && count < 250 && (count == 0 || units + shots[index].size <= limit)) {
            val shot = shots[index++]
            count++
            units += shot.size
            val file = file(shot)
            if (file == null) unreadable++ else { files += file; ids += shot.id }
        }
        return MoveSender.Batch(files, ids, count, units)
    }

    private fun file(shot: Shot): SendSession.Source? {
        // The gallery's own idea of the size can be out of date.
        val uri = listOf(Library.original(context, shot), shot.uri).firstOrNull { size(it) > 0 } ?: return null
        val bytes = size(uri)
        val facts = HashMap<String, Any>()
        if (shot.date > 0) facts["date"] = shot.date / 1000.0
        if (shot.favorite) facts["fav"] = true
        facts["id"] = shot.id
        if (shot.folder.isNotEmpty()) facts["folder"] = shot.folder
        facts["role"] = if (shot.video) "video" else "photo"
        return object : SendSession.Source {
            override fun name() = shot.name
            override fun size() = bytes
            override fun open(): FileChannel =
                ParcelFileDescriptor.AutoCloseInputStream(context.contentResolver.openFileDescriptor(uri, "r") ?: throw IOException(shot.name)).channel
            override fun info(): Map<String, Any> = facts
        }
    }

    private fun size(uri: Uri): Long = try {
        context.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } ?: -1
    } catch (_: Exception) { -1 }
}

/**
 * Which photos have already gone to which phone, and which ones have been saved here from which phone.
 * The second kind matters when a move is broken off: the last photos may be here without that phone knowing. Kept on this phone only.
 */
class Ledger(context: Context, phone: String, name: String = "moved") {
    private val file = File(context.filesDir, "$name-" + phone.filter { it.isLetterOrDigit() || it == '-' }.take(80) + ".txt")
    private val known: MutableSet<String> = HashSet(if (file.exists()) file.readLines() else emptyList())

    @Synchronized fun has(id: String) = id in known

    @Synchronized fun add(ids: List<String>) {
        val fresh = ids.filter { known.add(it) }
        if (fresh.isNotEmpty()) file.appendText(fresh.joinToString("\n", postfix = "\n"))
    }

    /** Everything is wanted once more. */
    @Synchronized fun forget() {
        known.clear()
        file.delete()
    }

    @Synchronized fun forget(ids: List<String>) {
        if (known.removeAll(ids.toSet())) file.writeText(known.joinToString("") { it + "\n" })
    }

    companion object {
        private val received = HashMap<String, Ledger>()

        @Synchronized fun received(context: Context, phone: String) = received.getOrPut(phone) { Ledger(context, phone, "got") }

        fun any(context: Context) = context.filesDir.list().orEmpty().any { it.startsWith("moved-") }
    }
}
