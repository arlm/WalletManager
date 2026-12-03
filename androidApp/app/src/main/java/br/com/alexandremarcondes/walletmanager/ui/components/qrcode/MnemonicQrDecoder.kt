package br.com.alexandremarcondes.walletmanager.ui.components.qrcode

import android.content.ContentResolver
import android.graphics.BitmapFactory
import android.net.Uri
import com.google.zxing.*
import com.google.zxing.common.HybridBinarizer

data class MnemonicQrPayload(val text: String?, val entropy: ByteArray? = null) {
    fun mnemonic() = br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR.decode(text, entropy)
}

object MnemonicQrDecoder {
    private val hints = mapOf(DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE), DecodeHintType.TRY_HARDER to true)
    fun decode(source: LuminanceSource): MnemonicQrPayload? {
        val reader = MultiFormatReader()
        for (candidate in listOf(source, source.invert())) {
            try {
                val result = reader.decode(BinaryBitmap(HybridBinarizer(candidate)), hints)
                @Suppress("UNCHECKED_CAST")
                val segments = result.resultMetadata?.get(ResultMetadataType.BYTE_SEGMENTS) as? List<ByteArray>
                val entropy = segments?.singleOrNull()?.takeIf { (it.size == 16 || it.size == 32) && singleByteSegment(result.rawBytes, it) }
                return MnemonicQrPayload(result.text, entropy?.copyOf())
            }
            catch (_: ReaderException) { reader.reset() }
        }
        return null
    }
    private fun singleByteSegment(codewords: ByteArray?, entropy: ByteArray): Boolean {
        if (codewords == null || codewords.size > 4096) return false
        return listOf(8, 16).any { lengthBits ->
            runCatching {
                var cursor = 0
                fun read(count: Int): Int {
                    require(cursor + count <= codewords.size * 8)
                    var value = 0
                    repeat(count) {
                        value = (value shl 1) or ((codewords[cursor / 8].toInt() ushr (7 - cursor % 8)) and 1)
                        cursor++
                    }
                    return value
                }
                var mode = read(4)
                if (mode == 7) {
                    val first = read(8)
                    when {
                        first and 0x80 == 0 -> Unit
                        first and 0xc0 == 0x80 -> read(8)
                        first and 0xe0 == 0xc0 -> read(16)
                        else -> error("Invalid ECI")
                    }
                    mode = read(4)
                }
                require(mode == 4 && read(lengthBits) == entropy.size)
                for (byte in entropy) require(read(8) == (byte.toInt() and 255))
                require(cursor + 4 > codewords.size * 8 || read(4) == 0)
                true
            }.getOrDefault(false)
        }
    }

    fun image(resolver: ContentResolver, uri: Uri): MnemonicQrPayload {
        // Bound both compressed input and decoded dimensions, without copying secrets to disk.
        val data = resolver.openInputStream(uri)?.use { it.readNBytesCompat(20 * 1024 * 1024 + 1) }
            ?: throw IllegalArgumentException("Unable to open the selected image.")
        require(data.size <= 20 * 1024 * 1024) { "Choose an image smaller than 20 MB." }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        require(bounds.outWidth > 0 && bounds.outHeight > 0) { "Choose a readable QR image." }
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 2048) sample *= 2
        val bitmap = BitmapFactory.decodeByteArray(data, 0, data.size, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: throw IllegalArgumentException("Choose a readable QR image.")
        return try {
            val pixels = IntArray(bitmap.width * bitmap.height)
            bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            decode(RGBLuminanceSource(bitmap.width, bitmap.height, pixels))
                ?: throw IllegalArgumentException("No readable QR code found. Choose a clear, uncropped image.")
        } finally { bitmap.recycle(); data.fill(0) }
    }
    private fun java.io.InputStream.readNBytesCompat(limit: Int): ByteArray {
        val output = java.io.ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (output.size() < limit) {
            val count = read(buffer, 0, minOf(buffer.size, limit - output.size()))
            if (count < 0) break
            output.write(buffer, 0, count)
        }
        return output.toByteArray()
    }
}
