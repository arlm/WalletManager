package br.com.alexandremarcondes.walletmanager.data

import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip39
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork

/** Session only. Words and entropy are session-only for explicit SeedQR export; passphrases and BIP39 seed are not retained. */
class Bip39Data {
    val wordlist: Array<String>
    val entropy: ByteArray
    val wallet: Bip32?
    val usesPassphrase: Boolean
    private val legacyEntropy: ByteArray?
    val isValid: Boolean get() = wallet != null
    val hasLegacyRoot: Boolean get() = legacyEntropy != null

    constructor() {
        wordlist = emptyArray()
        entropy = byteArrayOf()
        wallet = null
        usesPassphrase = false
        legacyEntropy = null
    }

    constructor(bip39: Bip39) {
        wordlist = bip39.words
        entropy = bip39.entropy
        wallet = try {
            Bip32(bip39.seed)
        } finally {
            bip39.seed.fill(0)
        }
        usesPassphrase = bip39.usesPassphrase
        legacyEntropy = bip39.legacyEntropy
    }

    fun legacyPrivateRoot(network: BitcoinNetwork): String? =
        legacyEntropy?.let { Bip32.legacyPrivateRoot(it, network) }

    internal fun clear() { legacyEntropy?.fill(0); entropy.fill(0); wordlist.fill("") }
}
