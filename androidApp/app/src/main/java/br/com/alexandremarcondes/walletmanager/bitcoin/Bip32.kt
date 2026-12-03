package br.com.alexandremarcondes.walletmanager.bitcoin

enum class BitcoinNetwork(val coinType: Int, val label: String) {
    MAINNET(0, "Mainnet"), TESTNET(1, "Testnet");
}

/** Standard session engine. Legacy entropy derivation is explicit and separate. */
class Bip32(seed: ByteArray) {
    val derivation = WalletDerivation(seed)
    val fingerprint: String get() = derivation.fingerprint
    internal val walletId: String get() = derivation.walletId
    fun rootPublicKey(network: BitcoinNetwork) = derivation.rootPublicKey(network == BitcoinNetwork.TESTNET)
    fun receiveAddress(network: BitcoinNetwork, accountIndex: Int, addressIndex: Int): String {
        require(accountIndex >= 0 && addressIndex >= 0)
        return derivation.derive("${accountPath(network, accountIndex)}/0/$addressIndex", network == BitcoinNetwork.TESTNET).native
    }
    companion object {
        fun accountPath(network: BitcoinNetwork, index: Int): String {
            require(index >= 0)
            return "m/84'/${network.coinType}'/$index'"
        }
        fun legacyPrivateRoot(entropy: ByteArray, network: BitcoinNetwork): String {
            require(entropy.size == 32)
            return WalletDerivation(entropy).rootPrivateKey(network == BitcoinNetwork.TESTNET)
        }
    }
}
