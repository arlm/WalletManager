package br.com.alexandremarcondes.walletmanager

import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip39
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork
import br.com.alexandremarcondes.walletmanager.bitcoin.receiveQr
import com.google.zxing.qrcode.decoder.Decoder
import br.com.alexandremarcondes.walletmanager.data.Bip39Data
import br.com.alexandremarcondes.walletmanager.data.WalletAccount
import br.com.alexandremarcondes.walletmanager.data.matchesReferenceAddress
import br.com.alexandremarcondes.walletmanager.data.nextAccountIndex
import br.com.alexandremarcondes.walletmanager.data.cleanLabel
import br.com.alexandremarcondes.walletmanager.data.limitLabelInput
import br.com.alexandremarcondes.walletmanager.data.recoveryCard
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import org.junit.Assert.*
import org.junit.Test

class WalletDerivationTest {
    private val words = (List(11) { "abandon" } + "about").toTypedArray()
    private val network = BitcoinNetwork.MAINNET
    private val firstAddress = "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"
    private val secondAddress = "bc1qnjg0jd8228aq7egyzacy8cys3knf9xvrerkf9g"

    @Test fun bip39PublishedTrezorVector() {
        val expected = "c55257c360c07c72029aebc1b53c05ed0362ada38ead3e3e9efa3708e5349553" +
            "1f09a6987599d18264c1e1c92f2cf141630c7a3c4ab7c81b2f001698e7463b04"
        assertArrayEquals(hex(expected), Bip39(words, englishWordlist, "TREZOR").seed)
        assertTrue(Bip39.validate(words, englishWordlist))
        assertFalse(Bip39.validate(Array(12) { "abandon" }, englishWordlist))
        assertFalse(Bip39.validate(words.copyOf().apply { this[0] = "invalid word" }, englishWordlist))
    }

    @Test fun passphraseIsNormalizedButNeverTrimmed() {
        assertArrayEquals(
            Bip39(words, englishWordlist, "café").seed,
            Bip39(words, englishWordlist, "cafe\u0301").seed,
        )
        assertFalse(Bip39(words, englishWordlist, " café").seed.contentEquals(Bip39(words, englishWordlist, "café").seed))
    }

    @Test fun bip32PublishedMasterVector() {
        val root = Bip32(hex("000102030405060708090a0b0c0d0e0f"))
        assertEquals(
            "xpub661MyMwAqRbcFtXgS5sYJABqqG9YLmC4Q1Rdap9gSE8NqtwybGhePY2gZ29ESFjqJoCu1Rupje8YtGqsefD265TMg7usUDFdp6W1EGMcet8",
            root.rootPublicKey(network),
        )
        assertEquals("3442193e", root.fingerprint)
    }

    @Test fun bip84PublishedReceiveVectorsAndPathSeparation() {
        val root = wallet()
        assertEquals(firstAddress, root.receiveAddress(network, 0, 0))
        assertEquals(secondAddress, root.receiveAddress(network, 0, 1))
        assertNotEquals(firstAddress, root.receiveAddress(network, 1, 0))
        assertTrue(root.receiveAddress(BitcoinNetwork.TESTNET, 0, 0).startsWith("tb1q"))
        assertEquals("m/84'/1'/2'", Bip32.accountPath(BitcoinNetwork.TESTNET, 2))
    }

    @Test fun accountCardsCarryRecoveryMetadataButNoSecretMaterial() {
        val root = wallet()
        val account = WalletAccount(0, "Work").issue(root, network, "Invoice 1").first
        val card = recoveryCard(root, network, account, usesPassphrase = true)
        assertTrue(card.contains(firstAddress))
        assertTrue(card.contains("m/84'/0'/0'/0/0"))
        assertTrue(card.contains("Next receive index: 1"))
        assertTrue(card.contains("passphrase required: yes"))
        assertFalse(card.contains("abandon"))
        assertFalse(card.contains("xprv"))
        assertFalse(card.contains("xpub"))
        assertTrue(matchesReferenceAddress(firstAddress, " ${firstAddress.uppercase()} "))
        assertFalse(matchesReferenceAddress(firstAddress, "Bc" + firstAddress.drop(2)))
        assertFalse(matchesReferenceAddress(firstAddress, secondAddress))
    }

    @Test fun receiveQrRoundTripsOnlyThePublicAddress() {
        val qr = receiveQr(firstAddress)
        assertFalse(qr[3, 4])
        assertFalse(qr[4, 3])
        assertTrue(qr[4, 4])
        val data = qr.enclosingRectangle
        val symbol = com.google.zxing.common.BitMatrix(data[2], data[3])
        for (x in 0 until data[2]) for (y in 0 until data[3]) {
            if (qr[data[0] + x, data[1] + y]) symbol.set(x, y)
        }
        assertEquals(firstAddress, Decoder().decode(symbol).text)
    }

    @Test fun addressAllocationResumesWithoutReusingAnIndex() {
        val root = wallet()
        val account = WalletAccount(0, "Work")
        val (updated, address) = account.issue(root, network, "Invoice")
        assertEquals(0, account.nextAddressIndex)
        assertEquals(firstAddress, address)
        assertEquals(0, updated.recent.single().index)
        assertEquals(1, updated.nextAddressIndex)
        assertEquals(secondAddress, updated.issue(root, network, "").second)
        assertEquals(0, nextAccountIndex(emptyList()))
        assertEquals(8, nextAccountIndex(listOf(WalletAccount(7, "Restored"), account)))
        assertNull(nextAccountIndex(listOf(WalletAccount(Int.MAX_VALUE, "Last"))))
    }

    @Test fun priorWalletManagerRootIsSeparateAndOnlyAvailableFor24Words() {
        val legacyWords = (List(23) { "abandon" } + "art").toTypedArray()
        val session = Bip39Data(Bip39(legacyWords, englishWordlist, "not used by old app"))
        assertTrue(session.hasLegacyRoot)
        assertEquals(
            "xprv9s21ZrQH143K3D8TXfvAJgHVfTEeQNW5Ys9wZtnUZkqPzFzSjbEJrWC1vZ4GnXCvR7rQL2UFX3RSuYeU9MrERm1XBvACow7c36vnz5iYyj2",
            session.legacyPrivateRoot(network),
        )
        val noPassphrase = Bip39Data(Bip39(legacyWords, englishWordlist))
        assertEquals(session.legacyPrivateRoot(network), noPassphrase.legacyPrivateRoot(network))
        assertNotEquals(
            session.wallet?.receiveAddress(network, 0, 0),
            noPassphrase.wallet?.receiveAddress(network, 0, 0),
        )
        assertNull(Bip39Data(Bip39(words, englishWordlist)).legacyPrivateRoot(network))
    }

    @Test fun sharedMetadataIdentityAndCompleteLabelHistory() {
        val json = javaClass.getResource("/account-metadata.json")!!.readText()
        fun field(name: String) = Regex("\"$name\": \"([^\"]+)\"").find(json)!!.groupValues[1]
        val root = wallet()
        assertEquals(field("walletId"), root.walletId)
        assertEquals(field("fingerprint"), root.fingerprint)
        var account = WalletAccount(0, "Freelas")
        repeat(25) { account = account.issue(root, network, "Invoice $it").first }
        assertEquals(25, account.recent.size)
        assertEquals(25, account.nextAddressIndex)
        assertEquals("Invoice 0", account.recent.first().label)
    }

    @Test fun unicodeScalarLabelLimitMatchesOtherPlatforms() {
        val name = "👛".repeat(60)
        assertEquals(name, (name + "extra").cleanLabel())
        assertEquals(name, WalletAccount(0, name).name)
        assertEquals("a" + "👛".repeat(59), ("a" + name).limitLabelInput())
        assertEquals("safe", "safe\uD800".cleanLabel())
    }

    private fun wallet() = requireNotNull(Bip39Data(Bip39(words, englishWordlist)).wallet)
    private fun hex(value: String) = value.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
}
