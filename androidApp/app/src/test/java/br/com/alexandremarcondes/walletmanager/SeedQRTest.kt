package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR
import com.google.zxing.common.BitMatrix
import com.google.zxing.qrcode.decoder.Decoder
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import com.google.zxing.qrcode.encoder.Encoder
import com.google.zxing.qrcode.encoder.SeedQrByteEncoder
import org.junit.Assert.*
import org.junit.Test

class SeedQRTest {
    @Test fun publicStandardVectorsRoundTripThroughQr() {
        for ((count, last, suffix) in listOf(Triple(12, "about", "0003"), Triple(24, "art", "0102"))) {
            val wallet = MnemonicQR.decode("abandon ".repeat(count - 1) + last).data
            val text = MnemonicQR.standard(wallet)
            assertEquals("0000".repeat(count - 1) + suffix, text)
            val matrix = Encoder.encode(text, ErrorCorrectionLevel.L).matrix
            val bits = BitMatrix(matrix.width)
            for (x in 0 until matrix.width) for (y in 0 until matrix.height) if (matrix.get(x,y) == 1.toByte()) bits.set(x,y)
            assertEquals(text, Decoder().decode(bits).text)
            assertArrayEquals(wallet.entropy, MnemonicQR.decode(text).data.entropy)
        }
    }
    @Test fun compactPreservesEveryByteAndAlwaysUsesByteMode() {
        // Digit-only entropy must remain BYTE mode; high bytes and zero bytes must survive unchanged.
        for (size in listOf(16, 32)) for (bytes in listOf(ByteArray(size), ByteArray(size) { (it * 17 + 128).toByte() }, ByteArray(size) { '1'.code.toByte() })) {
            val wallet = MnemonicQR.decode(null, bytes).data
            val entropy = MnemonicQR.compact(wallet)
            assertArrayEquals(bytes, entropy)
            val matrix = SeedQrByteEncoder.encode(entropy)
            val bits = BitMatrix(matrix.width)
            for (x in 0 until matrix.width) for (y in 0 until matrix.height) if (matrix.get(x,y) == 1.toByte()) bits.set(x,y)
            val decoded = Decoder().decode(bits)
            assertEquals(1, decoded.byteSegments.size)
            assertArrayEquals(bytes, decoded.byteSegments.single())
            assertArrayEquals(wallet.wordlist, MnemonicQR.decode(null, decoded.byteSegments.single()).data.wordlist)
        }
    }
    @Test fun unsupportedLengthsAndLanguagesAreRejected() {
        for (phrase in listOf("abandon ".repeat(14) + "address", "abacate ".repeat(11) + "abater", "ábaco ".repeat(11) + "abierto")) {
            val wallet = MnemonicQR.decode(phrase).data
            assertThrows(IllegalArgumentException::class.java) { MnemonicQR.standard(wallet) }
            assertThrows(IllegalArgumentException::class.java) { MnemonicQR.compact(wallet) }
        }
    }
}
