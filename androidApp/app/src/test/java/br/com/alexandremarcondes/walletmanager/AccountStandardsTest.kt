package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.wordlists.*
import org.junit.Assert.*
import org.junit.Test

class AccountStandardsTest {
    private fun hex(text: String) = text.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    @Test fun sharedOfficialStandards() {
        val json = javaClass.getResource("/account-standards.json")!!.readText()
        val objects = Regex("\\{[^{}]+}").findAll(json).map { it.value }.toList()
        fun field(obj: String, name: String) = Regex("\"$name\": \"([^\"]*)\"").find(obj)?.groupValues?.get(1)
        var mnemonics = 0; var paths = 0
        for (obj in objects) {
            val seed = field(obj, "seedHex") ?: continue
            val mnemonic = field(obj, "mnemonic")
            if (mnemonic != null) {
                mnemonics++
                val dictionary = when(field(obj, "language")) { "Portuguese" -> portugueseWordlist; "Spanish" -> spanishWordlist; else -> englishWordlist }
                val bip39 = Bip39(mnemonic.split(' ').toTypedArray(), dictionary, field(obj, "passphrase")!!)
                assertArrayEquals(hex(seed), bip39.seed)
                assertArrayEquals(hex(field(obj, "entropyHex")!!), bip39.entropy)
                field(obj, "privateKey")?.let { assertEquals(it, WalletDerivation(bip39.seed).rootPrivateKey(false)) }
            } else {
                paths++
                val engine = WalletDerivation(hex(seed)); val path = field(obj, "path")!!
                assertEquals(field(obj, "publicKey"), engine.extended(path))
                assertEquals(field(obj, "privateKey"), engine.extended(path, true))
            }
        }
        assertEquals(78, mnemonics); assertEquals(17, paths)
    }
}
