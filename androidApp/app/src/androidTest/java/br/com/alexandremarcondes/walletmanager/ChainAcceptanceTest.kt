package br.com.alexandremarcondes.walletmanager

import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.data.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ChainAcceptanceTest {
    private fun fixture(name: String) = JSONObject(InstrumentationRegistry.getInstrumentation().context.assets.open("$name.json").bufferedReader().use { it.readText() })
    private fun pair(): List<WatchDescriptor> { val d=fixture("projects-watch").getJSONArray("descriptors"); return WatchDescriptor.pair(d.getString(0),d.getString(1),false) }
    private fun reply(c: JSONObject, url: String, address: String, allUsed: Boolean = false): String = when {
        url.endsWith("block-height/0") -> ChainReader.genesis[0]
        url.endsWith("blocks/tip/hash") -> "a".repeat(64)
        url.endsWith("blocks/tip/height") -> "800000"
        else -> {
            val selected=allUsed || url.substringAfterLast('/')==address
            JSONObject().put("address",url.substringAfterLast('/'))
                .put("chain_stats",JSONObject().put("funded_txo_sum",if(selected)c.getLong("funded") else 0).put("spent_txo_sum",if(selected)c.getLong("spent") else 0).put("tx_count",if(selected)c.getInt("transactions") else 0))
                .put("mempool_stats",JSONObject().put("funded_txo_sum",if(selected)c.getLong("pendingFunded") else 0).put("spent_txo_sum",if(selected)c.getLong("pendingSpent") else 0).put("tx_count",if(selected)c.getInt("pendingTransactions") else 0)).toString()
        }
    }
    @Test fun sharedChainStatesMigrationAndLookahead() {
        val f=fixture("chain-scenarios");val pair=pair();val address=pair[0].address(0);val cases=f.getJSONArray("cases")
        repeat(cases.length()) { n -> val c=cases.getJSONObject(n); val active=pair[c.getInt("branch")].address(0)
            val result=ChainReader.scan(pair,"https://example.com/api",listOf(0,0),2) { reply(c,it,active) }
            assertEquals(c.getLong("confirmed"),result.confirmed);assertEquals(c.getLong("unconfirmed"),result.unconfirmed);assertEquals(c.getBoolean("canClose"),result.canClose(0))
            assertEquals(c.getString("payment"),ProjectInvoice(0,"Fixture",f.getLong("expectedSats"),0).paymentState(result.rows.first { it.address==address }))
        }
        val old=fixture("projects-watch").getJSONObject("watch").toString();val migrated=WatchAccountStore.validate(old,false)
        assertEquals(2,migrated.getInt("version"));assertEquals(20,migrated.getInt("lookahead"))
        assertEquals(40,WatchAccountStore.validate(migrated.put("lookahead",40).toString(),false).getInt("lookahead"))
        assertThrows(IllegalArgumentException::class.java) { WatchAccountStore.validate(migrated.put("lookahead",101).toString(),false) }
    }
    @Test fun reorgCapAndLateCancellationFailClosed() {
        val cases=fixture("chain-scenarios").getJSONArray("cases");val pair=pair();val address=pair[0].address(0);var tips=0
        assertThrows(IllegalArgumentException::class.java) { ChainReader.scan(pair,"https://example.com/api",listOf(0,0),2) { url -> if(url.endsWith("blocks/tip/hash")) (if(++tips==1)"a" else "b").repeat(64) else reply(cases.getJSONObject(0),url,address) } }
        assertThrows(IllegalArgumentException::class.java) { ChainReader.scan(pair,"https://example.com/api",listOf(0,0),2) { reply(cases.getJSONObject(1),it,address,true) } }
        tips=0
        try {
            assertThrows(IllegalStateException::class.java) { ChainReader.scan(pair,"https://example.com/api",listOf(0,0),2) { url -> if(url.endsWith("blocks/tip/hash") && ++tips==2) Thread.currentThread().interrupt();reply(cases.getJSONObject(0),url,address) } }
        } finally { Thread.interrupted() }
    }
}
