package br.com.alexandremarcondes.walletmanager

import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.data.*
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import org.junit.Assert.*
import org.junit.Test
import org.json.JSONObject
import java.io.File

class AccountMetadataTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private fun wallet() = requireNotNull(Bip39Data(Bip39((List(11) { "abandon" } + "about").toTypedArray(), englishWordlist)).wallet)
    @Test fun persistenceExportAndStaleWritesPreserveAllLabels() {
        val directory = File(context.noBackupFilesDir, ACCOUNT_METADATA_DIRECTORY)
        directory.deleteRecursively()
        try {
            val wallet = wallet(); val store = WalletAccountStore(context, wallet, BitcoinNetwork.MAINNET)
            val fresh = WalletAccount(0, "Freelas")
            assertTrue(store.save(emptyList(), listOf(fresh)))
            var account = fresh
            repeat(25) { account = account.issue(wallet, BitcoinNetwork.MAINNET, "Invoice $it").first }
            assertTrue(store.save(listOf(fresh), listOf(account)))
            assertEquals(listOf(account), WalletAccountStore(context, wallet, BitcoinNetwork.MAINNET).load())
            assertFalse(store.save(listOf(fresh), listOf(fresh)))
            assertThrows(IllegalArgumentException::class.java) { store.save(listOf(account), listOf(fresh)) }
            val older = AccountMetadata.encode(wallet.walletId, "mainnet", listOf(fresh))
            assertEquals(listOf(account), store.importMetadata(older))
            val raw = store.exportMetadata()
            assertEquals(listOf(account), AccountMetadata.decode(raw, wallet.walletId, "mainnet"))
            assertThrows(IllegalArgumentException::class.java) { AccountMetadata.decode(raw, wallet.walletId, "testnet") }
            assertThrows(IllegalArgumentException::class.java) { AccountMetadata.decode(raw, "other", "mainnet") }
            val unknown = JSONObject(raw).put("seed", "must reject").toString()
            assertThrows(IllegalArgumentException::class.java) { store.importMetadata(unknown) }
            val wrongNameType = JSONObject(raw)
            wrongNameType.getJSONArray("accounts").getJSONObject(0).put("name", 123)
            assertThrows(IllegalArgumentException::class.java) { store.importMetadata(wrongNameType.toString()) }
            val wholeNumeric = JSONObject(raw)
            wholeNumeric.getJSONArray("accounts").getJSONObject(0).put("index", 0.0)
            assertEquals(listOf(account), AccountMetadata.decode(wholeNumeric.toString(), wallet.walletId, "mainnet"))
            assertEquals(25, store.load().single().recent.size)
            directory.listFiles()!!.single().writeText("{")
            assertThrows(Exception::class.java) { store.load() }
        } finally { directory.deleteRecursively() }
    }
    @Test fun failedWriteCannotAdvanceState() {
        val directory = File(context.noBackupFilesDir, ACCOUNT_METADATA_DIRECTORY)
        directory.deleteRecursively(); directory.writeText("blocks directory creation")
        try {
            val store = WalletAccountStore(context, wallet(), BitcoinNetwork.MAINNET)
            assertThrows(Exception::class.java) { store.save(emptyList(), listOf(WalletAccount(0, "Work"))) }
        } finally { directory.delete() }
    }
}
