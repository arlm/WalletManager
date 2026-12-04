package br.com.alexandremarcondes.walletmanager

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.ui.MainActivity
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip39
import br.com.alexandremarcondes.walletmanager.data.*
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import java.io.File
import java.util.UUID
import org.junit.*
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ProjectInvoiceFlowTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()
    private val passphrase = "Public workflow UI fixture ${UUID.randomUUID()}"
    private val words = (List(11) { "abandon" } + "about").toTypedArray()
    @Before fun reset() { compose.runOnIdle { MainApp.memory.lock() } }
    @After fun cleanupOnlyThisPublicFixture() {
        compose.runOnIdle { MainApp.memory.lock() }
        val wallet = requireNotNull(Bip39Data(Bip39(words,englishWordlist,passphrase)).wallet)
        File(InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir,"$ACCOUNT_METADATA_DIRECTORY/MAINNET-${wallet.walletId}.json").delete()
    }
    @Test fun invoiceReservationAndCancellationKeepTheAddress() {
        compose.onNodeWithText("Recovery words").performScrollTo().performTextInput(words.joinToString(" "))
        compose.onNodeWithText("BIP39 passphrase (if used)").performScrollTo().performTextInput(passphrase)
        compose.onNodeWithText("Open wallet").performScrollTo().performClick()
        compose.onNodeWithText("New account").performScrollTo().performClick()
        compose.onNodeWithText("Work").performClick(); compose.onNodeWithText("Create account").performClick()
        compose.onNodeWithText("New invoice").performScrollTo().performClick()
        compose.onNodeWithText("Invoice label").performTextInput("Invoice fixture")
        compose.onNodeWithText("Amount in satoshis (optional)").performTextInput("1000")
        compose.onNodeWithText("Create invoice").performClick()
        compose.onNodeWithText("Show QR").performClick()
        compose.onNodeWithContentDescription("Public receive address QR code").assertIsDisplayed()
        compose.onNodeWithText("Back to address").performClick(); compose.onNodeWithText("Done").performClick()
        compose.onNodeWithText("Cancel invoice").performScrollTo().performClick()
        compose.onNode(hasText("cancelled",substring=true)).performScrollTo().assertIsDisplayed()
        val wallet = requireNotNull(Bip39Data(Bip39(words,englishWordlist,passphrase)).wallet)
        val store = WalletAccountStore(InstrumentationRegistry.getInstrumentation().targetContext,wallet,br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork.MAINNET)
        Assert.assertEquals(1,store.load().single().nextAddressIndex)
        Assert.assertEquals("cancelled",store.load().single().workflow!!.invoices.single().state)
    }
}
