package br.com.alexandremarcondes.walletmanager.bitcoin

import org.bitcoinj.crypto.MnemonicCode
import java.security.MessageDigest
import java.text.Normalizer

/** Validate with the selected dictionary; seed derivation uses the exact normalized words. */
class Bip39(wordlist: Array<String>, dictionary: Array<String>, passphrase: String = "") {
    internal val seed: ByteArray
    internal val legacyEntropy: ByteArray?
    val usesPassphrase = passphrase.isNotEmpty()

    init {
        val words = wordlist.map(::normalize)
        val entropy = checkedEntropy(words, dictionary)
        legacyEntropy = if (entropy.size == 32) entropy else null
        if (legacyEntropy == null) entropy.fill(0)
        seed = MnemonicCode.toSeed(words, normalize(passphrase))
    }

    companion object {
        fun validate(wordlist: Array<String>, dictionary: Array<String>): Boolean =
            try {
                checkedEntropy(wordlist.map(::normalize), dictionary).fill(0)
                true
            } catch (_: IllegalArgumentException) {
                false
            }

        private fun normalize(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFKD)

        private fun checkedEntropy(words: List<String>, dictionary: Array<String>): ByteArray {
            require(words.size in 12..24 && words.size % 3 == 0) { "Invalid mnemonic length" }
            require(dictionary.size == 2048) { "Invalid BIP39 dictionary" }
            val indices = dictionary.mapIndexed { index, word -> normalize(word) to index }.toMap()
            val bitCount = words.size * 11
            val checksumBits = bitCount / 33
            val entropyBits = bitCount - checksumBits
            val entropy = ByteArray(entropyBits / 8)
            var checksum = 0

            words.forEachIndexed { wordIndex, word ->
                val wordNumber = requireNotNull(indices[word]) { "Word not in selected dictionary" }
                repeat(11) { bit ->
                    val offset = wordIndex * 11 + bit
                    val value = (wordNumber ushr (10 - bit)) and 1
                    if (offset < entropyBits) {
                        val byte = offset / 8
                        entropy[byte] = (entropy[byte].toInt() or (value shl (7 - offset % 8))).toByte()
                    } else {
                        checksum = (checksum shl 1) or value
                    }
                }
            }

            val hash = MessageDigest.getInstance("SHA-256").digest(entropy)
            val actual = (hash[0].toInt() and 0xff) ushr (8 - checksumBits)
            if (checksum != actual) {
                entropy.fill(0)
                throw IllegalArgumentException("Invalid mnemonic checksum")
            }
            return entropy
        }
    }
}
