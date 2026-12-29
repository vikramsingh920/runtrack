package com.runtrack.runtrack

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Opens Android's share menu with a picture. See lib/share/sharer.dart. */
object ShareCard {
    fun share(activity: Activity, png: ByteArray) {
        // One file, replaced each time, so that pictures do not pile up.
        val folder = File(activity.cacheDir, "share").apply { mkdirs() }
        val file = File(folder, "RunTrack.png").apply { writeBytes(png) }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.share", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // Lets the share menu show a preview.
        send.clipData = ClipData.newRawUri(null, uri)
        activity.startActivity(Intent.createChooser(send, null))
    }
}
