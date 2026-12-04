package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.bitcoin.WalletDerivation
import org.junit.Assert.*
import org.junit.Test

class DerivationTest {
    private fun String.bytes() = chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    private fun ByteArray.hex() = joinToString("") { "%02x".format(it.toInt() and 255) }
    @Test fun sharedPublicDerivationVectors() {
        val json = javaClass.getResource("/derivation.json")!!.readText()
        fun field(text: String, key: String) = Regex(""""$key": "([^"]*)"""").find(text)!!.groupValues[1]
        val seed = field(json,"seedHex").bytes()
        val words = field(json,"mnemonic").split(' ')
        assertArrayEquals(seed,WalletDerivation.bip39Seed(words))
        val engine = WalletDerivation(seed)
        val objects = Regex("\\{[^{}]+}").findAll(json).map { it.value }.toList()
        var accounts = 0; var children = 0
        for (obj in objects) {
            fun str(key: String) = field(obj,key)
            fun num(key: String) = Regex("\"$key\": ([0-9]+)").find(obj)!!.groupValues[1].toInt()
            if (obj.contains("\"purpose\"")) {
                accounts++
                val purpose = num("purpose")
                val batch = engine.account(purpose,obj.contains("\"testnet\": true"),change=num("change"),start=num("start").toLong(),count=1)
                assertEquals(str("accountPath"),batch.path); assertEquals(str("privateKey"),batch.privateKey); assertEquals(str("publicKey"),batch.publicKey)
                val key = batch.addresses.single()
                assertEquals(str("path"),key.path); assertEquals(str("publicHex"),key.publicHex); assertEquals(str("wif"),key.wif)
                assertEquals(str("address"),when(purpose) {44 -> key.legacy;49 -> key.nested;else -> key.native})
                assertEquals(str("script"),key.script); assertEquals(str("nestedScript"),key.nestedScript); assertEquals(str("scriptSig"),key.scriptSig)
            } else if (obj.contains("\"language\"")) {
                children++
                val child = engine.child(str("language"),num("count"),num("index").toLong())
                assertEquals(str("path"),child.path); assertEquals(str("mnemonic"),child.mnemonic)
            }
        }
        assertEquals(12,accounts); assertEquals(30,children)
    }
    @Test fun rejectsInvalidPathsBoundsAndUnsupportedBip85Lengths() {
        val engine = WalletDerivation(ByteArray(32))
        for (path in listOf("m//0","m/-1","m/2147483648","m/0h","x/0","m/1.2")) assertThrows(IllegalArgumentException::class.java) { engine.derive(path) }
        for (count in listOf(0,101,Int.MAX_VALUE)) assertThrows(IllegalArgumentException::class.java) { engine.account(84,count=count) }
        assertThrows(IllegalArgumentException::class.java) { engine.account(85) }
        assertThrows(IllegalArgumentException::class.java) { engine.account(44,change=2) }
        assertThrows(IllegalArgumentException::class.java) { engine.account(49,start=2147483647,count=2) }
        for(count in listOf(13,25)) assertThrows(IllegalArgumentException::class.java) { engine.child(count=count) }
        assertThrows(IllegalArgumentException::class.java) { engine.child(index=-1) }
    }
    @Test fun publicPassphraseVectorAndNormalization() {
        val words = List(11) { "abandon" } + "about"
        assertEquals("c55257c360c07c72029aebc1b53c05ed0362ada38ead3e3e9efa3708e53495531f09a6987599d18264c1e1c92f2cf141630c7a3c4ab7c81b2f001698e7463b04",WalletDerivation.bip39Seed(words,"TREZOR").hex())
        assertArrayEquals(WalletDerivation.bip39Seed(words,"é"),WalletDerivation.bip39Seed(words,"e\u0301"))
    }
}
