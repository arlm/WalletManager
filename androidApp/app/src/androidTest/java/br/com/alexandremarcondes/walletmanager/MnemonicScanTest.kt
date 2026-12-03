package br.com.alexandremarcondes.walletmanager

import android.Manifest
import androidx.test.platform.app.InstrumentationRegistry
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.provider.MediaStore
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.core.app.ActivityOptionsCompat
import androidx.test.filters.SdkSuppress
import br.com.alexandremarcondes.walletmanager.data.Bip39Data
import br.com.alexandremarcondes.walletmanager.ui.screens.ScanQRCodeScreen
import br.com.alexandremarcondes.walletmanager.ui.theme.ApplicationTheme
import br.com.alexandremarcondes.walletmanager.ui.components.qrcode.MnemonicQrDecoder
import com.google.zxing.BarcodeFormat
import com.google.zxing.MultiFormatWriter
import org.junit.*
import org.junit.Assert.*

@SdkSuppress(minSdkVersion = 29)
class MnemonicScanTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Before fun clearWallet() {
        MainApp.memory.unlock(Bip39Data())
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.uiAutomation.grantRuntimePermission(instrumentation.targetContext.packageName, Manifest.permission.CAMERA)
    }
    @After fun cleanupWallet() { MainApp.memory.unlock(Bip39Data()) }

    @Test fun imageDecodeReviewCancelAndImport() = imageFlow(false)
    @Test fun compactImageDecodeReviewCancelAndImport() = imageFlow(true)
    private fun imageFlow(compact: Boolean) {
        val resolver = compose.activity.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "WalletManager-public-test-qr.png")
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        })!!
        val entropy = if (compact) ByteArray(16) { (it * 17 + 128).toByte() } else ByteArray(16)
        val words = br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR.decode(null, entropy).data.wordlist.toList()
        val matrix = if (compact) {
            val raw = com.google.zxing.qrcode.encoder.SeedQrByteEncoder.encode(entropy)
            com.google.zxing.common.BitMatrix((raw.width + 8) * 8).apply {
                for (y in 0 until raw.height) for (x in 0 until raw.width) {
                    if (raw.get(x,y) == 1.toByte()) setRegion((x+4)*8, (y+4)*8, 8, 8)
                }
            }
        } else MultiFormatWriter().encode(words.joinToString(" "), BarcodeFormat.QR_CODE, 600, 600)
        val bitmap = Bitmap.createBitmap(matrix.width, matrix.height, Bitmap.Config.ARGB_8888)
        for (y in 0 until matrix.height) for (x in 0 until matrix.width) bitmap.setPixel(x, y, if (matrix[x,y]) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
        resolver.openOutputStream(uri)!!.use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
        resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        val registry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                dispatchResult(requestCode, Activity.RESULT_OK, Intent().setData(uri))
            }
        }
        assertArrayEquals(entropy, MnemonicQrDecoder.image(resolver, uri).mnemonic().data.entropy)
        var imported = false
        try {
            compose.setContent {
                CompositionLocalProvider(LocalActivityResultRegistryOwner provides object : ActivityResultRegistryOwner { override val activityResultRegistry = registry }) {
                    ApplicationTheme { ScanQRCodeScreen(rememberDrawerState(DrawerValue.Closed)) { imported = true } }
                }
            }
            compose.onNodeWithText("Choose QR image").performClick()
            compose.waitForIdle()
            compose.waitUntil(10000) { compose.onAllNodesWithText("Valid mnemonic").fetchSemanticsNodes().isNotEmpty() }
            compose.runOnIdle { assertFalse(MainApp.memory.bip39.isValid) }
            compose.onNodeWithText("Cancel").performScrollTo().performClick()
            compose.onNodeWithText("Valid mnemonic").assertDoesNotExist()
            compose.onNodeWithText("Choose QR image").performClick()
            compose.waitForIdle()
            compose.waitUntil(10000) { compose.onAllNodesWithText("Valid mnemonic").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithText("Import mnemonic").performScrollTo().performClick()
            compose.runOnIdle {
                assertTrue(imported)
                assertArrayEquals(entropy, MainApp.memory.bip39.entropy)
                assertArrayEquals(words.toTypedArray(), MainApp.memory.bip39.wordlist)
            }
        } finally { resolver.delete(uri, null, null) }
    }

    @Test fun cameraStartsAndStopsOnDevice() {
        compose.setContent { ApplicationTheme { ScanQRCodeScreen(rememberDrawerState(DrawerValue.Closed)) } }
        compose.onNodeWithText("Start camera").performClick()
        compose.waitUntil(15000) { compose.onAllNodesWithText("Camera ready.", substring = true).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithContentDescription("QR viewfinder guides").assertIsDisplayed()
        compose.onNodeWithText("Choose QR image").assertDoesNotExist()
        compose.onNodeWithText("Stop camera").performClick()
        compose.onNodeWithText("Start camera").assertExists()
        compose.onNodeWithText("Camera ready.", substring = true).assertDoesNotExist()
    }

    /** Optical test: the operator presents the public 32-byte CompactSeedQR to the rear camera.
     * No camera frames, image picker results, scan candidates or wallet data are injected. */
    @Test fun physicalCompactCameraScan() {
        var imported = false
        compose.setContent {
            ApplicationTheme { ScanQRCodeScreen(rememberDrawerState(DrawerValue.Closed)) { imported = true } }
        }
        compose.onNodeWithText("Start camera").performClick()
        compose.waitUntil(15000) {
            compose.onAllNodesWithText("Camera ready.", substring = true).fetchSemanticsNodes().isNotEmpty() ||
                compose.onAllNodesWithText("Valid mnemonic").fetchSemanticsNodes().isNotEmpty()
        }
        // A correctly aimed camera may complete scanning before the first semantics snapshot.
        if (compose.onAllNodesWithText("Valid mnemonic").fetchSemanticsNodes().isEmpty()) {
            val guides = compose.onNodeWithContentDescription("QR viewfinder guides")
            guides.assertIsDisplayed()
            val bounds = guides.fetchSemanticsNode().boundsInRoot
            val root = compose.onRoot().fetchSemanticsNode().boundsInRoot
            assertEquals(root.width, bounds.width, 1f)
            assertEquals(root.height, bounds.height, 1f)
            compose.onNodeWithText("Choose QR image").assertDoesNotExist()
        }
        compose.waitUntil(120000) {
            compose.onAllNodesWithText("Valid mnemonic").fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithContentDescription("QR viewfinder guides").assertDoesNotExist()
        compose.onNodeWithText("24 words • English • checksum verified").performScrollTo().assertIsDisplayed()
        compose.runOnIdle { assertFalse(MainApp.memory.bip39.isValid) }
        compose.onNodeWithText("Import mnemonic").performScrollTo().performClick()
        compose.runOnIdle {
            assertTrue(imported)
            assertArrayEquals(ByteArray(32) { (it * 17 + 128).toByte() }, MainApp.memory.bip39.entropy)
            assertEquals(24, MainApp.memory.bip39.wordlist.size)
        }
    }

    @Test fun cameraDenialShowsImageFallbackWithoutImport() {
        val registry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                dispatchResult(requestCode, false)
            }
        }
        compose.setContent {
            CompositionLocalProvider(LocalActivityResultRegistryOwner provides object : ActivityResultRegistryOwner { override val activityResultRegistry = registry }) {
                ApplicationTheme { ScanQRCodeScreen(rememberDrawerState(DrawerValue.Closed)) }
            }
        }
        compose.onNodeWithText("Start camera").performClick()
        compose.onNodeWithText("Camera permission was denied", substring = true).assertExists()
        compose.onNodeWithText("Choose QR image").assertIsEnabled()
        compose.runOnIdle { assertFalse(MainApp.memory.bip39.isValid) }
    }
}
