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
    private val directory = File(context.noBackupFilesDir, ACCOUNT_METADATA_DIRECTORY)
    private val base = File(directory, "${network.name}-${wallet.walletId}.json")
    private val file = AtomicFile(base)

    fun load(): List<WalletAccount> = synchronized(writeLock) {
        (if (base.exists()) file.readFully().decodeToString() else null)?.let { raw ->
            val array = JSONArray(raw)
            List(array.length()) { i ->
                val item = array.getJSONObject(i)
                val addresses = item.getJSONArray("recent")
                WalletAccount(
                    index = item.getInt("index"),
                    name = item.getString("name"),
                    nextAddressIndex = item.getInt("nextAddressIndex"),
                    recent = List(addresses.length()) { j ->
                        val record = addresses.getJSONObject(j)
                        ReceiveRecord(record.getInt("index"), record.getString("label"))
                    },
                )
            }.also { require(it.distinctBy(WalletAccount::index).size == it.size) }
        } ?: emptyList()
    }

    fun save(expected: List<WalletAccount>, accounts: List<WalletAccount>): Boolean = synchronized(writeLock) {
        if (load() != expected) return false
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

    private companion object {
        val writeLock = Any()
    }
}
