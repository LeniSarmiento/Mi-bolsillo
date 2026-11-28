package com.mibolsillo.app

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.InputStream

class BoundedBackupTest {
    @Test fun acceptsExactLimit() {
        val bytes = ByteArray(100) { it.toByte() }
        assertArrayEquals(bytes, BoundedBackup.read(ByteArrayInputStream(bytes), 100))
    }
    @Test fun rejectsUnknownSizeWithoutReadingWholeStream() {
        var consumed = 0
        val stream = object : InputStream() {
            override fun read(): Int { consumed++; return 42 }
        }
        assertThrows(IllegalArgumentException::class.java) { BoundedBackup.read(stream, 100) }
        assertEquals(101, consumed)
    }
    @Test fun propagatesReadFailure() {
        val stream = object : InputStream() {
            override fun read(): Int = throw java.io.IOException("synthetic")
        }
        assertThrows(java.io.IOException::class.java) { BoundedBackup.read(stream) }
    }
}
