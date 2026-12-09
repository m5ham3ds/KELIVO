package com.psyche.kelivo.workspace

import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.atomic.AtomicInteger
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class RootfsExtractorCancellationTest {
    @get:Rule
    val tmp = TemporaryFolder()

    @Test
    fun cancellationIsCheckedDuringLargeArchivePayloadWrites() {
        val payload = ByteArray(2 * 1024 * 1024) { 0x5A.toByte() }
        val archive = tmp.newFile("large-rootfs.tar").apply {
            writeBytes(ustarFile("var/lib/large.bin", payload) + ByteArray(1024))
        }
        val destination = tmp.newFolder("rootfs")
        val checks = AtomicInteger(0)

        val error = assertThrows(InterruptedException::class.java) {
            RootfsExtractor.extract(
                archive = archive,
                destDir = destination,
                format = "tar",
                isCancelled = { checks.incrementAndGet() >= 4 },
            )
        }
        assertTrue(error.message!!.contains("cancelled"))
        assertTrue(checks.get() >= 4)
    }

    private fun ustarFile(name: String, payload: ByteArray): ByteArray {
        val header = ByteArray(512)
        val nameBytes = name.toByteArray(Charsets.UTF_8)
        System.arraycopy(nameBytes, 0, header, 0, nameBytes.size)
        writeOctal(header, 100, 8, 0b110100100)
        writeOctal(header, 108, 8, 0)
        writeOctal(header, 116, 8, 0)
        writeOctal(header, 124, 12, payload.size.toLong())
        writeOctal(header, 136, 12, 0)
        header[156] = '0'.code.toByte()
        val magic = "ustar".toByteArray(Charsets.US_ASCII)
        System.arraycopy(magic, 0, header, 257, magic.size)
        header[262] = '0'.code.toByte()
        header[263] = '0'.code.toByte()
        for (i in 148 until 156) header[i] = ' '.code.toByte()
        var sum = 0
        for (byte in header) sum += byte.toInt() and 0xFF
        val checksum = sum.toString(8).padStart(6, '0').toByteArray(Charsets.US_ASCII)
        System.arraycopy(checksum, 0, header, 148, checksum.size)
        header[154] = 0
        header[155] = ' '.code.toByte()
        val out = ByteArrayOutputStream()
        out.write(header)
        out.write(payload)
        val padding = (512 - payload.size % 512) % 512
        if (padding > 0) out.write(ByteArray(padding))
        return out.toByteArray()
    }

    private fun writeOctal(header: ByteArray, offset: Int, width: Int, value: Long) {
        val digits = value.toString(8).padStart(width - 1, '0')
        val bytes = (digits + "\u0000").toByteArray(Charsets.US_ASCII)
        System.arraycopy(bytes, 0, header, offset, width.coerceAtMost(bytes.size))
    }
}
