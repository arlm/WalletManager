package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.ui.components.qrcode.MnemonicQrDecoder
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.qrcode.encoder.SeedQrByteEncoder
import org.junit.Assert.*
import org.junit.Test

class CompactScanTest {
    @Test fun cameraAndImageDecoderPreservesBinarySegments() {
        for (size in listOf(16, 32)) for (entropy in listOf(ByteArray(size), ByteArray(size) { (it * 17 + 128).toByte() }, ByteArray(size) { '1'.code.toByte() })) {
            val matrix = SeedQrByteEncoder.encode(entropy)
            val width = (matrix.width + 8) * 8
            val pixels = IntArray(width * width) { offset ->
                val x = offset % width / 8 - 4; val y = offset / width / 8 - 4
                if (x in 0 until matrix.width && y in 0 until matrix.height && matrix.get(x, y) == 1.toByte()) 0xff000000.toInt() else 0xffffffff.toInt()
            }
            val payload = MnemonicQrDecoder.decode(RGBLuminanceSource(width, width, pixels))!!
            assertArrayEquals(entropy, payload.entropy)
            assertArrayEquals(entropy, payload.mnemonic().data.entropy)
        }
    }
}
