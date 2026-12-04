package br.com.alexandremarcondes.walletmanager

import android.content.ContextWrapper
import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.data.*
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import org.junit.Assert.*
import org.junit.Test
import org.json.JSONObject
import java.io.File
import java.util.UUID

class ProjectWorkflowTest {
    private fun fixture(): JSONObject = JSONObject(InstrumentationRegistry.getInstrumentation().context.assets.open("projects-watch.json").bufferedReader().use { it.readText() })
    @Test fun sharedInvoicesDescriptorsAndDurableMetadata() {
        val f = fixture()
        val wallet = requireNotNull(Bip39Data(Bip39(f.getString("mnemonic").split(' ').toTypedArray(),englishWordlist)).wallet)
        val accounts = AccountMetadata.decode(f.getJSONObject("metadata").toString(),wallet.walletId,"mainnet")
        val first = accounts.single()
        assertEquals(123456789L,first.workflow!!.invoices.single().amountSats)
        val (next,address) = first.invoice(wallet,BitcoinNetwork.MAINNET,"Invoice 2","",1700000000001)
        assertEquals(2,next.nextAddressIndex); assertEquals(2,next.workflow!!.invoices.size)
        assertNotEquals(wallet.receiveAddress(BitcoinNetwork.MAINNET,0,0),address)
        assertEquals("bitcoin:reference?amount=1.23456789",next.workflow.invoices[0].uri("reference"))
        assertEquals(2,AccountMetadata.merge(listOf(next),accounts).single().workflow!!.invoices.size)
        val descriptors = WatchDescriptor.export(wallet,BitcoinNetwork.MAINNET,0)
        repeat(2) { assertEquals(f.getJSONArray("descriptors").getString(it),descriptors[it]) }
        assertEquals("89f8spxm",WatchDescriptor.checksum("raw(deadbeef)"))
        val pair = WatchDescriptor.pair(descriptors[0],descriptors[1],false)
        repeat(2) { branch -> listOf(0,1,25).forEachIndexed { n,i -> assertEquals(f.getJSONArray("addresses").getJSONArray(branch).getString(n),pair[branch].address(i)) } }
        assertThrows(IllegalArgumentException::class.java) { WatchDescriptor(descriptors[0],true) }
        for (value in listOf("1.2","-1","01","1e8","2100000000000001")) assertThrows(IllegalArgumentException::class.java) { parseSatoshis(value) }
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        val directory = File(base.cacheDir,"workflow-test-${UUID.randomUUID()}").apply { mkdirs() }
        val context = object : ContextWrapper(base) { override fun getNoBackupFilesDir(): File = directory }
        try {
            val store = WalletAccountStore(context,wallet,BitcoinNetwork.MAINNET)
            assertTrue(store.save(emptyList(),listOf(next)))
            assertEquals(listOf(next),store.load())
            assertFalse(store.save(emptyList(),accounts))
            assertThrows(IllegalArgumentException::class.java) { store.save(listOf(next),accounts) }
            val watch = WatchAccountStore(context,false); val raw = f.getJSONObject("watch").toString()
            watch.save(null,raw); assertEquals(raw,watch.load())
            assertThrows(IllegalStateException::class.java) { watch.save(null,raw) }
            assertThrows(IllegalArgumentException::class.java) { WatchAccountStore.validate(raw,true) }
        } finally { directory.deleteRecursively() }
    }
    @Test fun discoveryCrossesUnusedGapAndNeverApprovesMissingOrPendingData() {
        val f=fixture(); val d=f.getJSONArray("descriptors"); val pair=WatchDescriptor.pair(d.getString(0),d.getString(1),false)
        val paid=pair[0].address(25)
        val result=ChainReader.scan(pair,"https://example.com/api",listOf(25,0)) { url ->
            when {
                url.endsWith("block-height/0") -> ChainReader.genesis[0]
                url.endsWith("blocks/tip/hash") -> "a".repeat(64)
                url.endsWith("blocks/tip/height") -> "800000"
                else -> {
                    val address=url.substringAfterLast('/'); val amount=if (address==paid) 1000 else 0
                    JSONObject().put("address",address).put("chain_stats",JSONObject().put("funded_txo_sum",amount).put("spent_txo_sum",0).put("tx_count",if(amount>0)1 else 0))
                        .put("mempool_stats",JSONObject().put("funded_txo_sum",0).put("spent_txo_sum",0).put("tx_count",0)).toString()
                }
            }
        }
        assertEquals("partial",ProjectInvoice(25,"Fixture",2000,0).paymentState(result.rows.find { it.address == paid }))
        assertEquals(1000L,result.confirmed); assertFalse(result.canClose(0)); assertTrue(result.rows.count { it.branch==0 }>25)
        val empty=ChainSnapshot("","",1,1000,0,0,false,emptyList())
        assertTrue(empty.canClose(0,1000)); assertFalse(empty.canClose(1,1000)); assertFalse(empty.canClose(0,61000))
        assertFalse(empty.copy(pending=true).canClose(0,1000))
        assertThrows(Exception::class.java) { ChainReader.scan(pair,"https://example.com/api",listOf(25,0)) { error("offline") } }
    }
}
