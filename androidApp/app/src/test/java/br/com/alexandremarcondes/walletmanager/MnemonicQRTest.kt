package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR
import br.com.alexandremarcondes.walletmanager.wordlists.*
import org.junit.Assert.*
import org.junit.Test
import java.text.Normalizer

class MnemonicQRTest {
    @Test fun sharedPublicVectorFixture() {
        val json = javaClass.getResource("/qr-mnemonics.json")!!.readText()
        val texts = Regex("\"text\": \"([^\"]+)\"").findAll(json).map { it.groupValues[1] }.toList()
        val entropies = Regex("\"entropyHex\": \"([^\"]+)\"").findAll(json).map { it.groupValues[1] }.toList()
        assertEquals(7, texts.size)
        texts.zip(entropies).forEach { (text, entropy) ->
            assertEquals(entropy, MnemonicQR.decode(text).data.entropy.joinToString("") { "%02x".format(it) })
        }
    }
    @Test fun publicZeroEntropyVectorsInEveryLengthAndDictionary() {
        for ((count, last) in listOf(12 to "about", 15 to "address", 18 to "agent", 21 to "admit", 24 to "art")) {
            val mnemonic = MnemonicQR.decode((List(count - 1) { "ABANDON" } + last).joinToString("\n"))
            assertArrayEquals(ByteArray(count / 3 * 4), mnemonic.data.entropy)
        }
        for (dictionary in listOf(portugueseWordlist, spanishWordlist)) {
            val phrase = (List(11) { dictionary[0] } + dictionary[3]).joinToString("\u00a0")
            val composed = Normalizer.normalize(phrase, Normalizer.Form.NFC).uppercase(java.util.Locale.ROOT)
            assertArrayEquals(ByteArray(16), MnemonicQR.decode(composed).data.entropy)
        }
    }
    @Test fun numericSeedQrPreservesDuplicatesAndChecksum() {
        assertArrayEquals(ByteArray(16), MnemonicQR.decode("0000".repeat(11) + "0003").data.entropy)
        assertArrayEquals(ByteArray(32), MnemonicQR.decode("0000".repeat(23) + "0102").data.entropy)
    }
    @Test fun rejectsInvalidPayloadsWithoutChangingWallet() {
        for (payload in listOf("", "https://example.com", "0000".repeat(12), "2048".repeat(12), "0".repeat(4097), "abandon ".repeat(12))) {
            assertThrows(IllegalArgumentException::class.java) { MnemonicQR.decode(payload) }
        }
    }
}
