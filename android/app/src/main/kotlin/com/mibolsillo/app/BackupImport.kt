package com.mibolsillo.app

import android.net.Uri
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

/** Transient SAF grant, bounded stream, no disk copy and no provider-size trust. */
internal class BackupImport(private val activity: FragmentActivity) {
    private var pending: MethodChannel.Result? = null
    private val worker = Executors.newSingleThreadExecutor()
    @Volatile private var disposed = false
    private val activeStream = AtomicReference<InputStream?>()
    private val picker = activity.registerForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        readSelected(uri)
    }
    fun pick(result: MethodChannel.Result) {
        if (disposed) { result.error("backup_read", "Actividad cerrada", null); return }
        if (pending != null) { result.error("busy", "Importación en curso", null); return }
        pending = result
        try {
            picker.launch("*/*")
        } catch (_: Exception) { finish(null, "No se pudo abrir el selector") }
    }
    private fun readSelected(uri: Uri?) {
        if (pending == null || disposed) return
        if (uri == null) { finish(null); return }
        worker.execute {
            try {
                if (disposed) return@execute
                require(uri.scheme == "content")
                val bytes = activity.contentResolver.openInputStream(uri)?.use { stream ->
                    activeStream.set(stream)
                    try {
                        check(!disposed)
                        BoundedBackup.read(stream)
                    } finally { activeStream.compareAndSet(stream, null) }
                }
                    ?: throw IllegalStateException()
                activity.runOnUiThread { finish(bytes) }
            } catch (_: Exception) {
                activity.runOnUiThread { finish(null, "No se pudo leer la copia. Máximo 20 MB.") }
            }
        }
    }
    private fun finish(bytes: ByteArray?, error: String? = null) {
        val result = pending
        pending = null
        if (error == null) result?.success(bytes) else result?.error("backup_read", error, null)
    }
    fun dispose() {
        disposed = true
        finish(null)
        picker.unregister()
        try { activeStream.getAndSet(null)?.close() } catch (_: Exception) { }
        worker.shutdownNow()
    }
}
