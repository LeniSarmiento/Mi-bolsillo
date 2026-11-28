package com.mibolsillo.app

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Transient SAF grant, bounded stream, no disk copy and no provider-size trust. */
internal class BackupImport(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null
    private val worker = Executors.newSingleThreadExecutor()
    fun pick(result: MethodChannel.Result) {
        if (pending != null) { result.error("busy", "Importación en curso", null); return }
        pending = result
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "*/*"
                addCategory(Intent.CATEGORY_OPENABLE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }, REQUEST)
        } catch (_: Exception) { finish(null, "No se pudo abrir el selector") }
    }
    fun activityResult(request: Int, result: Int, intent: Intent?): Boolean {
        if (request != REQUEST) return false
        if (pending == null) return true
        val uri = intent?.data
        if (result != Activity.RESULT_OK || uri == null) { finish(null); return true }
        worker.execute {
            try {
                require(uri.scheme == "content")
                val bytes = activity.contentResolver.openInputStream(uri)?.use { BoundedBackup.read(it) }
                    ?: throw IllegalStateException()
                activity.runOnUiThread { finish(bytes) }
            } catch (_: Exception) {
                activity.runOnUiThread { finish(null, "No se pudo leer la copia. Máximo 20 MB.") }
            }
        }
        return true
    }
    private fun finish(bytes: ByteArray?, error: String? = null) {
        val result = pending
        pending = null
        if (error == null) result?.success(bytes) else result?.error("backup_read", error, null)
    }
    fun dispose() { finish(null); worker.shutdownNow() }
    companion object { private const val REQUEST = 8275 }
}
