package br.com.alexandremarcondes.walletmanager

import androidx.activity.ComponentActivity
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.rememberDrawerState
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.google.zxing.*
import com.google.zxing.common.HybridBinarizer
import org.junit.Assert.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR
import br.com.alexandremarcondes.walletmanager.data.Bip39Data
import br.com.alexandremarcondes.walletmanager.ui.screens.SeedQRCreationScreen
import br.com.alexandremarcondes.walletmanager.ui.theme.ApplicationTheme
import org.junit.After
import org.junit.Rule
import org.junit.Test

class SeedQRUiTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @After fun clearWallet() { MainApp.memory.bip39 = Bip39Data() }
    private fun screen(phrase: String?) {
        MainApp.memory.bip39 = phrase?.let { MnemonicQR.decode(it).data } ?: Bip39Data()
        compose.setContent { ApplicationTheme { SeedQRCreationScreen(rememberDrawerState(DrawerValue.Closed)) } }
    }
    @Test fun standardAndCompactCanBeShownAndDismissed() {
        screen("abandon ".repeat(11) + "about")
        for (format in listOf("Standard SeedQR · numeric indices", "CompactSeedQR · raw entropy bytes")) {
            compose.onNodeWithText(format).performScrollTo().performClick()
            compose.onNodeWithText("Show SeedQR").performScrollTo().performClick()
            val qr = compose.onNodeWithContentDescription("Recovery SeedQR code")
            qr.assertIsDisplayed()
            compose.waitForIdle()
            var decoded: Result? = null
            // The system dialog can be semantically ready before its first display frame.
            compose.waitUntil(5000) {
                val bitmap = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()
                try {
                    val colors = IntArray(bitmap.width * bitmap.height)
                    bitmap.getPixels(colors, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
                    decoded = runCatching {
                        MultiFormatReader().decode(BinaryBitmap(HybridBinarizer(RGBLuminanceSource(bitmap.width, bitmap.height, colors))),
                            mapOf(DecodeHintType.TRY_HARDER to true, DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE)))
                    }.getOrNull()
                    decoded != null
                } finally { bitmap.recycle() }
            }
            val result = requireNotNull(decoded)
            if (format.startsWith("Compact")) {
                @Suppress("UNCHECKED_CAST")
                val segments = result.resultMetadata[ResultMetadataType.BYTE_SEGMENTS] as List<ByteArray>
                assertArrayEquals(ByteArray(16), segments.single())
            } else assertEquals("0000".repeat(11) + "0003", result.text)
            compose.onNodeWithText("Close").performClick()
            compose.onNodeWithContentDescription("Recovery SeedQR code").assertDoesNotExist()
        }
    }
    @Test fun noWalletRequiresImport() {
        screen(null)
        compose.onNodeWithText("Import a valid mnemonic first.").assertIsDisplayed()
        compose.onNodeWithText("Show SeedQR").assertDoesNotExist()
    }
    @Test fun unsupportedMnemonicShowsValidationError() {
        screen("abandon ".repeat(14) + "address")
        compose.onNodeWithText("Show SeedQR").performScrollTo().performClick()
        compose.onNodeWithText("SeedQR supports 12 or 24 words.").assertIsDisplayed()
        compose.onNodeWithContentDescription("Recovery SeedQR code").assertDoesNotExist()
    }
}
