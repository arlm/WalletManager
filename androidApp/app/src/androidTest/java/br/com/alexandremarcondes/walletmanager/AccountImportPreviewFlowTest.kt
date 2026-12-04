package br.com.alexandremarcondes.walletmanager

import android.content.ContentValues
import android.os.Bundle
import android.provider.MediaStore
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.ui.MainActivity
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.data.*
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import java.io.File
import java.util.UUID
import org.junit.*

class AccountImportPreviewFlowTest {
    @get:Rule val compose=createAndroidComposeRule<MainActivity>()
    private val token=UUID.randomUUID().toString()
    private val passphrase="Public import fixture $token"
    private val words=(List(11){"abandon"}+"about").toTypedArray()
    private val context get()=InstrumentationRegistry.getInstrumentation().targetContext
    private val wallet get()=requireNotNull(Bip39Data(Bip39(words,englishWordlist,passphrase)).wallet)
    private var uri:android.net.Uri?=null
    @Before fun lock() { compose.runOnIdle { MainApp.memory.lock() } }
    @After fun cleanup() {
        compose.runOnIdle { MainApp.memory.lock() }
        File(context.noBackupFilesDir,"$ACCOUNT_METADATA_DIRECTORY/MAINNET-${wallet.walletId}.json").delete()
        uri?.let { context.contentResolver.delete(it,null,null) }
    }
    private fun nodes(node:AccessibilityNodeInfo?):List<AccessibilityNodeInfo> = if(node==null)emptyList() else listOf(node)+(0 until node.childCount).flatMap { nodes(node.getChild(it)) }
    private fun choose(filename:String) {
        val automation=InstrumentationRegistry.getInstrumentation().uiAutomation
        var target:AccessibilityNodeInfo?=null
        for(attempt in 0..<100) {
            val all=nodes(automation.rootInActiveWindow)
            target=all.firstOrNull { it.text?.toString()==filename || it.contentDescription?.toString()==filename }
            if(target!=null)break
            if(attempt==20) {
                val downloads=all.firstOrNull { it.text?.toString() in listOf("Downloads","Downloads folder") }
                downloads?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            }
            Thread.sleep(150)
        }
        var item=target ?: error("Public fixture missing from system document picker")
        while(!item.isClickable) item=item.parent ?: break
        check(item.performAction(AccessibilityNodeInfo.ACTION_CLICK))
        compose.waitUntil(15000) { compose.onAllNodesWithText("Review account metadata").fetchSemanticsNodes().isNotEmpty() }
    }
    @Test fun actualDocumentPreviewCancelDoesNotWriteAndConfirmImports() {
        val name="PUBLIC-import-$token.json"
        val payload=AccountMetadata.encode(wallet.walletId,"mainnet",listOf(WalletAccount(0,"Public imported account",7)))
        uri=requireNotNull(context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME,name);put(MediaStore.MediaColumns.MIME_TYPE,"application/json");put(MediaStore.MediaColumns.RELATIVE_PATH,"Download")
        }))
        context.contentResolver.openOutputStream(uri!!)!!.bufferedWriter().use { it.write(payload) }
        compose.onNodeWithText("Recovery words").performScrollTo().performTextInput(words.joinToString(" "))
        compose.onNodeWithText("BIP39 passphrase (if used)").performScrollTo().performTextInput(passphrase)
        compose.onNodeWithText("Open wallet").performScrollTo().performClick()
        val store=WalletAccountStore(context,wallet,BitcoinNetwork.MAINNET)
        val before=store.exportMetadata()
        compose.onNodeWithText("Restore account metadata").performScrollTo().performClick();choose(name)
        compose.onNode(hasText("1 incoming accounts",substring=true)).assertIsDisplayed()
        Assert.assertEquals(before,store.exportMetadata())
        compose.onNodeWithText("Cancel metadata import").performClick()
        compose.onNodeWithText("Review account metadata").assertDoesNotExist()
        Assert.assertEquals(before,store.exportMetadata());Assert.assertTrue(store.load().isEmpty())
        compose.onNodeWithText("Public imported account").assertDoesNotExist()
        compose.onNodeWithText("Restore account metadata").performScrollTo().performClick();choose(name)
        compose.onNodeWithText("Confirm metadata import").performClick()
        compose.onNodeWithText("Public imported account").performScrollTo().assertIsDisplayed()
        Assert.assertEquals(7,store.load().single().nextAddressIndex)
        Assert.assertEquals("Public imported account",store.load().single().name)
    }
}
