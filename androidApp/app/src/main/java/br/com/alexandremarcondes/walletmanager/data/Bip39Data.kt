package br.com.alexandremarcondes.walletmanager.data

import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip39
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork

/** Session only. The original words, passphrase and raw BIP39 seed are not retained here. */
class Bip39Data {
    val wallet: Bip32?
    val usesPassphrase: Boolean
    private val legacyEntropy: ByteArray?
    val isValid: Boolean get() = wallet != null
    val hasLegacyRoot: Boolean get() = legacyEntropy != null

    constructor() {
        wallet = null
        usesPassphrase = false
        legacyEntropy = null
    }

    constructor(bip39: Bip39) {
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

    internal fun clear() { legacyEntropy?.fill(0) }
}
