package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.bitcoin.WalletDerivation
import br.com.alexandremarcondes.walletmanager.data.recreateChild
import org.junit.Assert.*
import org.junit.Test

class GuidedBip85Test {
    @Test fun sharedPublicGuidedVectors() {
        val json = javaClass.getResource("/bip85-guided.json")!!.readText()
        fun field(text: String, key: String) = Regex(""""$key": "([^"]*)"""").find(text)!!.groupValues[1]
        val words = field(json,"parentMnemonic").split(' ')
        val cases = Regex("\\{[^{}]+}").findAll(json).map { it.value }.toList()
        assertEquals(16,cases.size)
        for (c in cases) {
            val parent = WalletDerivation(WalletDerivation.bip39Seed(words,field(c,"rootPassphrase")))
            val index = Regex("\"index\": ([0-9]+)").find(c)!!.groupValues[1].toInt()
            val child = recreateChild(parent,index,c.contains("\"testnet\": true"),field(c,"childPassphrase"))
            assertEquals(field(c,"mnemonic"),child.mnemonic)
            assertEquals(field(c,"fingerprint"),child.fingerprint)
            val addresses = Regex("\"((bc|tb)1q[^\"]+)\"").findAll(c).map { it.groupValues[1] }.toList()
            assertEquals(addresses,child.references)
        }
    }
}
