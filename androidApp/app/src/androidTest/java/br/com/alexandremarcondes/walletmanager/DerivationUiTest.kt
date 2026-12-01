package br.com.alexandremarcondes.walletmanager

import androidx.activity.ComponentActivity
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.rememberDrawerState
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR
import br.com.alexandremarcondes.walletmanager.ui.screens.DerivationScreen
import br.com.alexandremarcondes.walletmanager.ui.theme.ApplicationTheme
import org.junit.After
import org.junit.Rule
import org.junit.Test

class DerivationUiTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @After fun clearWallet() { MainApp.memory.bip39 = br.com.alexandremarcondes.walletmanager.data.Bip39Data() }
    private fun screen(purpose: Int) {
        MainApp.memory.bip39 = MnemonicQR.decode("abandon ".repeat(11) + "about").data
        compose.setContent { ApplicationTheme { DerivationScreen(rememberDrawerState(DrawerValue.Closed),purpose) } }
        compose.onNodeWithContentDescription("Standard BIP39 seed").performClick()
    }
    private fun checkQR(label: String) {
        compose.onNodeWithText("Show $label QR").performScrollTo().performClick()
        compose.onNodeWithText("$label QR").assertIsDisplayed()
        compose.onNodeWithText("Close").performClick()
        compose.onNodeWithText("$label QR").assertDoesNotExist()
    }
    private fun derive() {
        compose.onNodeWithText("Derive", substring = false).performScrollTo().performClick()
    }
    @Test fun bip84PublicVectorAndInvalidCount() {
        screen(84); derive()
        compose.waitUntil(10000) { compose.onAllNodesWithText("bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu").performScrollTo().assertIsDisplayed()
        checkQR("Account public key")
        checkQR("m/84'/0'/0'/0/0")
        compose.onNodeWithText("Address count (1–100)").performScrollTo().performTextReplacement("0")
        derive()
        compose.waitUntil(10000) { compose.onAllNodesWithText("Use change 0 or 1 and count 1–100.").fetchSemanticsNodes().isNotEmpty() }
    }
    @Test fun bip44PublicVector() {
        screen(44); derive()
        compose.waitUntil(10000) { compose.onAllNodesWithText("1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA").fetchSemanticsNodes().isNotEmpty() }
    }
    @Test fun bip49PublicVector() {
        screen(49); derive()
        compose.waitUntil(10000) { compose.onAllNodesWithText("37VucYSaXLCAsxYyAPfbSi9eh4iEcbShgf").fetchSemanticsNodes().isNotEmpty() }
    }
    @Test fun bip141PublicVector() {
        screen(141); derive()
        compose.waitUntil(10000) { compose.onAllNodesWithText("bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu").fetchSemanticsNodes().isNotEmpty() }
    }
    @Test fun bip85ChildMnemonic() {
        screen(85)
        compose.onNodeWithText("Generate child mnemonic").performScrollTo().performClick()
        compose.waitUntil(10000) { compose.onAllNodesWithText("Child mnemonic",substring=false).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("m/83696968'/39'/0'/12'/0'").performScrollTo().assertIsDisplayed()
        checkQR("Child mnemonic")
        checkQR("Child path")
    }
}
