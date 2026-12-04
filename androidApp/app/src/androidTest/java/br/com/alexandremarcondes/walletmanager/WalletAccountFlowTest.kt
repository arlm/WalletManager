package br.com.alexandremarcondes.walletmanager

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.ui.MainActivity
import br.com.alexandremarcondes.walletmanager.data.ACCOUNT_METADATA_DIRECTORY
import java.io.File
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class WalletAccountFlowTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    @Before fun resetInitialState() {
        compose.runOnIdle { MainApp.memory.lock() }
        clearTestPreferences()
    }

    @After fun resetFinalState() {
        compose.runOnIdle { MainApp.memory.lock() }
        clearTestPreferences()
    }

    @Test fun createAccountIssueAddressAndCheckRecovery() {
        val phrase = (List(11) { "abandon" } + "about").joinToString(" ")
        val address = "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"
        compose.onNodeWithText("Recovery words").performScrollTo().performTextInput(phrase)
        compose.onNodeWithText("Open wallet").performScrollTo().performClick()
        compose.onNodeWithText("New account").performClick()
        compose.onNodeWithText("Work").performClick()
        compose.onNodeWithText("Create account").performClick()
        compose.onNodeWithText("New receive address").performScrollTo().performClick()
        compose.onNodeWithText("Label (optional)").performTextInput("Invoice 1")
        compose.onNodeWithText("Generate address").performClick()
        compose.onNodeWithText(address).assertIsDisplayed()
        compose.onNodeWithText("Show QR").performClick()
        compose.onNodeWithContentDescription("Public receive address QR code").assertIsDisplayed()
        compose.onNodeWithText("Back to address").performClick()
        compose.onNodeWithText("Done").performClick()
        compose.onNodeWithText("Recovery card").performScrollTo().performClick()
        compose.onNodeWithText("Check recovery").performScrollTo().performClick()
        compose.onNodeWithText("Address from the other wallet").performScrollTo().performTextInput(address)
        compose.onNodeWithText("Compare address").performScrollTo().performClick()
        compose.onNode(hasText("Reference address matches.")).performScrollTo().assertIsDisplayed()
    }

    private fun clearTestPreferences() {
        File(InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir,
            ACCOUNT_METADATA_DIRECTORY).deleteRecursively()
    }
}
