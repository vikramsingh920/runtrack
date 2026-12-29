package com.runtrack.runtrack

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

/** Moves backups in and out through Android's file chooser. See lib/backup/backup_files.dart. */
class BackupFiles(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private class NotBackup : Exception()

    private val worker = Executors.newSingleThreadExecutor()
    private var result: MethodChannel.Result? = null
    private var source: File? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "folder" -> result.success(emptyFolder().path)
                "save" -> {
                    source = File(call.argument<String>("path")!!)
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/gzip")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")!!)
                    choose(intent, REQUEST_SAVE, result)
                }
                "open" -> {
                    // Other apps label the file in different ways, so allow any type.
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("*/*")
                    choose(intent, REQUEST_OPEN, result)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            this.result = null
            result.error("backup", e.message, null)
        }
    }

    private fun choose(intent: Intent, request: Int, result: MethodChannel.Result) {
        if (this.result != null) {
            result.error("busy", "The file chooser is already open", null)
            return
        }
        this.result = result
        activity.startActivityForResult(intent, request)
    }

    /** Returns false if the answer is for something else. */
    fun onActivityResult(request: Int, code: Int, data: Intent?): Boolean {
        if (request != REQUEST_SAVE && request != REQUEST_OPEN) return false
        val result = this.result ?: return true
        this.result = null
        val uri = data?.data
        if (code != Activity.RESULT_OK || uri == null) {
            result.success(if (request == REQUEST_SAVE) false else null)
            return true
        }
        worker.execute {
            try {
                val answer: Any = if (request == REQUEST_SAVE) save(source!!, uri) else open(uri)
                activity.runOnUiThread { result.success(answer) }
            } catch (e: NotBackup) {
                activity.runOnUiThread { result.error("not_backup", null, null) }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("backup", e.message, null) }
            }
        }
        return true
    }

    fun close() {
        worker.shutdown()
    }

    private fun emptyFolder() = File(activity.cacheDir, "backup").apply {
        deleteRecursively()
        mkdirs()
    }

    private fun save(from: File, to: Uri): Boolean {
        val output = activity.contentResolver.openOutputStream(to, "wt") ?: throw IOException("Cannot write")
        output.use { out -> from.inputStream().use { it.copyTo(out) } }
        val expected = from.inputStream().use(::digest)
        // A cloud folder may need a moment before the file can be read back.
        for (attempt in 1..5) {
            val actual = try {
                activity.contentResolver.openInputStream(to)?.use(::digest)
            } catch (e: IOException) {
                null
            }
            if (actual != null && actual.contentEquals(expected)) return true
            Thread.sleep(1000)
        }
        throw IOException("The saved copy does not match")
    }

    private fun open(from: Uri): String {
        val copy = File(emptyFolder(), "restore.gz")
        try {
            val input = activity.contentResolver.openInputStream(from) ?: throw IOException("Cannot read")
            input.buffered().use {
                // Refuse other files before copying them, as they may be very large.
                it.mark(2)
                if (it.read() != 0x1f || it.read() != 0x8b) throw NotBackup()
                it.reset()
                copy.outputStream().use { out -> it.copyTo(out) }
            }
        } catch (e: Exception) {
            copy.delete()
            throw e
        }
        return copy.path
    }

    private fun digest(input: InputStream): ByteArray {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val count = input.read(buffer)
            if (count < 0) return digest.digest()
            digest.update(buffer, 0, count)
        }
    }

    private companion object {
        const val REQUEST_SAVE = 4201
        const val REQUEST_OPEN = 4202
    }
}
