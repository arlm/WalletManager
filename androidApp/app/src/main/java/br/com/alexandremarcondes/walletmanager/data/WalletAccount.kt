package br.com.alexandremarcondes.walletmanager.data

import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork

data class ReceiveRecord(val index: Int, val label: String)

data class WalletAccount(
    val index: Int,
    val name: String,
    val nextAddressIndex: Int = 0,
    val recent: List<ReceiveRecord> = emptyList(),
    val workflow: ProjectWorkflow? = null,
) {
    init {
        require(index >= 0 && name.isNotBlank() && name.codePointCount(0, name.length) <= 60 && nextAddressIndex >= 0)
        require(recent.size <= 100000 && recent.zipWithNext().all { (a, b) -> a.index < b.index })
        workflow?.validate(this)
        require(recent.all { it.index in 0 until nextAddressIndex && it.label.codePointCount(0, it.label.length) <= 60 })
    }

    /** Derive before allocating, and have the caller commit before revealing the new address. */
    fun issue(wallet: Bip32, network: BitcoinNetwork, label: String): Pair<WalletAccount, String> {
        require(recent.size < 100000 && nextAddressIndex < Int.MAX_VALUE) { "Address index exhausted" }
        val address = wallet.receiveAddress(network, index, nextAddressIndex)
        val record = ReceiveRecord(nextAddressIndex, label.cleanLabel())
        return copy(nextAddressIndex = nextAddressIndex + 1, recent = recent + record) to address
    }
}

internal fun String.cleanLabel(): String {
    val points = trim().codePoints().filter { !Character.isISOControl(it) && it !in 0xd800..0xdfff }.limit(60).toArray()
    return String(points, 0, points.size)
}
internal fun nextAccountIndex(accounts: List<WalletAccount>): Int? {
    val highest = accounts.maxOfOrNull(WalletAccount::index) ?: -1
    return if (highest == Int.MAX_VALUE) null else highest + 1
}

internal fun recoveryCard(wallet: Bip32, network: BitcoinNetwork, account: WalletAccount, usesPassphrase: Boolean): String =
    buildString {
        appendLine("WalletManager recovery card v1")
        appendLine("Account: ${account.name}")
        appendLine("Network: ${network.label}")
        appendLine("Type: Native SegWit (BIP84 / P2WPKH)")
        appendLine("Root fingerprint: ${wallet.fingerprint}")
        appendLine("Account path: ${Bip32.accountPath(network, account.index)}")
        appendLine("Reference address path: ${Bip32.accountPath(network, account.index)}/0/0")
        appendLine("Reference address: ${wallet.receiveAddress(network, account.index, 0)}")
        appendLine("Next receive index: ${account.nextAddressIndex}")
        appendLine("BIP39 passphrase required: ${if (usesPassphrase) "yes, use the original" else "no"}")
        append("Metadata only. Keep the recovery words and any passphrase separately. Do not share publicly.")
    }

internal fun matchesReferenceAddress(expected: String, candidate: String): Boolean {
    val address = candidate.trim()
    return address == expected || address == expected.uppercase(java.util.Locale.ROOT)
}

internal fun String.limitLabelInput(): String = substring(0, offsetByCodePoints(0, minOf(60, codePointCount(0, length))))
