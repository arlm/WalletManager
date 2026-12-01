package br.com.alexandremarcondes.walletmanager.bitcoin

import br.com.alexandremarcondes.walletmanager.data.Bip39Data
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import br.com.alexandremarcondes.walletmanager.wordlists.portugueseWordlist
import br.com.alexandremarcondes.walletmanager.wordlists.spanishWordlist
import java.security.MessageDigest
import java.text.Normalizer
import java.util.Locale

data class ScannedMnemonic(val data: Bip39Data, val language: String)

object MnemonicQR {
    private const val INVALID = "QR code must contain a valid mnemonic, Standard SeedQR or CompactSeedQR. Check the code and try again."
    private val dictionaries = linkedMapOf("English" to englishWordlist, "Português" to portugueseWordlist, "Español" to spanishWordlist)

    fun standard(data: Bip39Data): String {
        validateExport(data)
        return data.wordlist.joinToString("") { englishWordlist.indexOf(it).toString().padStart(4, '0') }
    }
    fun compact(data: Bip39Data): ByteArray {
        validateExport(data)
        // Recompute entropy from validated words rather than trusting cached state.
        return Bip39(data.wordlist, englishWordlist).seed.copyOf()
    }
    private fun validateExport(data: Bip39Data) {
        require(data.wordlist.size in listOf(12, 24)) { "SeedQR supports 12 or 24 words." }
        require(Bip39.validate(data.wordlist, englishWordlist)) { "SeedQR uses a valid English mnemonic. Import English recovery words first." }
    }

    fun decode(text: String?, bytes: ByteArray? = null): ScannedMnemonic {
        if (bytes != null && bytes.size in listOf(16, 32)) {
            val entropyBits = bytes.joinToString("") { (it.toInt() and 255).toString(2).padStart(8, '0') }
            val checksum = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { (it.toInt() and 255).toString(2).padStart(8, '0') }
            val words = (entropyBits + checksum.take(bytes.size / 4)).chunked(11).map { englishWordlist[it.toInt(2)] }.toTypedArray()
            return ScannedMnemonic(Bip39Data(Bip39(words, englishWordlist)), "English")
        }
        require(text != null && text.toByteArray(Charsets.UTF_8).size <= 4096) { INVALID }
        val normalized = Normalizer.normalize(text.trim().lowercase(Locale.ROOT), Normalizer.Form.NFKD)
        if (normalized.isNotEmpty() && normalized.all { it in '0'..'9' }) {
            require(normalized.length in listOf(48, 96)) { INVALID }
            val indices = normalized.chunked(4).map { it.toInt() }
            require(indices.all { it in 0..2047 }) { INVALID }
            return validated(indices.map { englishWordlist[it] }.toTypedArray(), englishWordlist, "English")
        }
        val words = normalized.split(Regex("[\\s\\p{Z}]+")).filter { it.isNotEmpty() }.toTypedArray()
        for ((language, dictionary) in dictionaries) {
            if (Bip39.validate(words, dictionary)) return validated(words, dictionary, language)
        }
        throw IllegalArgumentException(INVALID)
    }
    private fun validated(words: Array<String>, dictionary: Array<String>, language: String): ScannedMnemonic {
        require(Bip39.validate(words, dictionary)) { INVALID }
        return ScannedMnemonic(Bip39Data(Bip39(words, dictionary)), language)
    }
}
