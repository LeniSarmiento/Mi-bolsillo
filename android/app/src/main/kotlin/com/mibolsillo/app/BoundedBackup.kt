package com.mibolsillo.app

import java.io.ByteArrayOutputStream
import java.io.InputStream

internal object BoundedBackup {
    const val LIMIT = 20 * 1024 * 1024 + 56
    fun read(input: InputStream, limit: Int = LIMIT): ByteArray {
        require(limit >= 0)
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val count = input.read(buffer, 0, minOf(buffer.size, limit - output.size() + 1))
            if (count < 0) return output.toByteArray()
            require(count <= limit - output.size()) { "Backup too large" }
            output.write(buffer, 0, count)
        }
    }
}
