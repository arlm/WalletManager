package br.com.alexandremarcondes.walletmanager.ui.components.qrcode

import android.content.ContentResolver
import android.graphics.BitmapFactory
import android.net.Uri
import com.google.zxing.*
import com.google.zxing.common.HybridBinarizer

object MnemonicQrDecoder {
    private val hints = mapOf(DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE), DecodeHintType.TRY_HARDER to true)
    fun decode(source: LuminanceSource): String? {
        val reader = MultiFormatReader()
        for (candidate in listOf(source, source.invert())) {
            try { return reader.decode(BinaryBitmap(HybridBinarizer(candidate)), hints).text }
            catch (_: ReaderException) { reader.reset() }
        }
        return null
    }
    fun image(resolver: ContentResolver, uri: Uri): String {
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
