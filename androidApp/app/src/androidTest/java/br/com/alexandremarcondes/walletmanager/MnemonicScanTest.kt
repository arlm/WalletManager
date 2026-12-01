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
        MainApp.memory.bip39 = Bip39Data()
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.uiAutomation.grantRuntimePermission(instrumentation.targetContext.packageName, Manifest.permission.CAMERA)
    }
    @After fun cleanupWallet() { MainApp.memory.bip39 = Bip39Data() }

    @Test fun imageDecodeReviewCancelAndImport() {
        val resolver = compose.activity.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "WalletManager-public-test-qr.png")
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        })!!
        val words = List(11) { "abandon" } + "about"
        val matrix = MultiFormatWriter().encode(words.joinToString(" "), BarcodeFormat.QR_CODE, 600, 600)
        val bitmap = Bitmap.createBitmap(600, 600, Bitmap.Config.ARGB_8888)
        for (y in 0 until 600) for (x in 0 until 600) bitmap.setPixel(x, y, if (matrix[x,y]) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
        resolver.openOutputStream(uri)!!.use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
        resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        val registry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                dispatchResult(requestCode, Activity.RESULT_OK, Intent().setData(uri))
            }
        }
        assertEquals(words.joinToString(" "), MnemonicQrDecoder.image(resolver, uri))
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
                assertArrayEquals(ByteArray(16), MainApp.memory.bip39.seed)
                assertArrayEquals(words.toTypedArray(), MainApp.memory.bip39.wordlist)
            }
        } finally { resolver.delete(uri, null, null) }
    }

    @Test fun cameraStartsAndStopsOnDevice() {
        compose.setContent { ApplicationTheme { ScanQRCodeScreen(rememberDrawerState(DrawerValue.Closed)) } }
        compose.onNodeWithText("Start camera").performClick()
        compose.waitUntil(15000) { compose.onAllNodesWithText("Camera ready.", substring = true).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("Stop camera").performScrollTo().performClick()
        compose.onNodeWithText("Start camera").assertExists()
        compose.onNodeWithText("Camera ready.", substring = true).assertDoesNotExist()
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
