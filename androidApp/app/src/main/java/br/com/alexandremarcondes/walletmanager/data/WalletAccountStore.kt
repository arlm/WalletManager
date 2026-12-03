package br.com.alexandremarcondes.walletmanager.data

import android.content.Context
import android.util.AtomicFile
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Device-local metadata only; noBackupFilesDir is excluded from Android backup. */
internal const val ACCOUNT_METADATA_DIRECTORY = "wallet_accounts_v1"
internal class WalletAccountStore(context: Context, wallet: Bip32, network: BitcoinNetwork) {
    private val walletId = wallet.walletId
    private val networkName = network.name.lowercase(java.util.Locale.ROOT)
    private val directory = File(context.noBackupFilesDir, ACCOUNT_METADATA_DIRECTORY)
    private val base = File(directory, "${network.name}-${wallet.walletId}.json")
    private val file = AtomicFile(base)

    fun load(): List<WalletAccount> = synchronized(writeLock) {
        (if (base.exists() || File(base.path + ".bak").exists()) file.readFully().decodeToString() else null)?.let { raw ->
            decodeAccounts(JSONArray(raw))
        } ?: emptyList()
    }

    fun save(expected: List<WalletAccount>, accounts: List<WalletAccount>): Boolean = synchronized(writeLock) {
        if (load() != expected) return false
        require(accounts.size <= 1000)
        require(accounts.map { it.index }.distinct().size == accounts.size)
        require(expected.all { old -> accounts.any { it.index == old.index && it.nextAddressIndex >= old.nextAddressIndex && it.recent.containsAll(old.recent) } })
        AccountMetadata.encode(walletId, networkName, accounts) // Keep every saved state portable within the import size limit.
        val array = JSONArray()
        accounts.forEach { account ->
            val recent = JSONArray()
            account.recent.forEach { recent.put(JSONObject().put("index", it.index).put("label", it.label)) }
            array.put(JSONObject().put("index", account.index).put("name", account.name)
                .put("nextAddressIndex", account.nextAddressIndex).put("recent", recent))
        }
        val bytes = array.toString().encodeToByteArray()
        if (!directory.exists() && !directory.mkdirs()) return false
        val stream = file.startWrite()
        try {
            stream.write(bytes)
            stream.fd.sync()
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
        // Never reveal an address before verifying the new index is committed.
        file.readFully().contentEquals(bytes)
    }

    fun exportMetadata(): String = AccountMetadata.encode(walletId, networkName, load())
    fun importMetadata(raw: String): List<WalletAccount> = synchronized(writeLock) {
        val current = load()
        val merged = AccountMetadata.merge(current, AccountMetadata.decode(raw, walletId, networkName))
        check(save(current, merged)) { "Metadata changed or could not be saved." }
        merged
    }

    private companion object {
        val writeLock = Any()
    }
}
