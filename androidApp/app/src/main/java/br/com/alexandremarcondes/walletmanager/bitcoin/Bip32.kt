package br.com.alexandremarcondes.walletmanager.bitcoin

import org.bitcoinj.core.NetworkParameters
import org.bitcoinj.core.SegwitAddress
import org.bitcoinj.crypto.ChildNumber
import org.bitcoinj.crypto.HDKeyDerivation
import org.bitcoinj.params.MainNetParams
import org.bitcoinj.params.TestNet3Params
import java.security.MessageDigest
import java.util.Locale

enum class BitcoinNetwork(val coinType: Int, val label: String) {
    MAINNET(0, "Mainnet"),
    TESTNET(1, "Testnet");

    internal val parameters: NetworkParameters
        get() = if (this == MAINNET) MainNetParams.get() else TestNet3Params.get()
}

/** Bitcoin derivation only; no network calls, signing or secret export in this API. */
class Bip32(seed: ByteArray) {
    private val root = HDKeyDerivation.createMasterPrivateKey(seed)

    val fingerprint: String get() = String.format(Locale.ROOT, "%08x", root.fingerprint)
    // Local namespace, not an identifier to share. A four-byte fingerprint may collide.
    internal val walletId: String
        get() = MessageDigest.getInstance("SHA-256").digest(root.pubKey + root.chainCode)
            .joinToString("") { "%02x".format(it.toInt() and 0xff) }

    fun rootPublicKey(network: BitcoinNetwork): String = root.serializePubB58(network.parameters)

    fun receiveAddress(network: BitcoinNetwork, accountIndex: Int, addressIndex: Int): String {
        require(accountIndex >= 0 && addressIndex >= 0)
        val path = listOf(
            ChildNumber(84, true),
            ChildNumber(network.coinType, true),
            ChildNumber(accountIndex, true),
            ChildNumber(0, false),
            ChildNumber(addressIndex, false),
        )

        val key = path.fold(root) { parent, child -> HDKeyDerivation.deriveChildKey(parent, child) }
        return SegwitAddress.fromKey(network.parameters, key).toString()
    }

    companion object {
        fun accountPath(network: BitcoinNetwork, index: Int): String {
            require(index >= 0)
            return "m/84'/${network.coinType}'/$index'"
        }

        /** Explicit recovery of the previous WalletManager 24-word non-standard root. */
        fun legacyPrivateRoot(entropy: ByteArray, network: BitcoinNetwork): String {
            require(entropy.size == 32)
            return HDKeyDerivation.createMasterPrivateKey(entropy).serializePrivB58(network.parameters)
        }
    }
}
