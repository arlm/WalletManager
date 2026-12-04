package br.com.alexandremarcondes.walletmanager

import android.content.ContextWrapper
import android.os.Bundle
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivityResultRegistryOwner
import br.com.alexandremarcondes.walletmanager.ui.screens.WatchOnlyPanel
import br.com.alexandremarcondes.walletmanager.ui.theme.ApplicationTheme
import java.io.File
import java.util.UUID
import java.util.concurrent.atomic.AtomicInteger
import org.json.JSONObject
import org.junit.*

class WatchTravelFlowTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private val phase=AtomicInteger(0)
    private lateinit var directory: File
    @After fun cleanup() { if(::directory.isInitialized) directory.deleteRecursively() }
    private fun click(text:String) = compose.onNodeWithText(text).performScrollTo().performClick()
    private fun fill(label:String,value:String) { compose.onNodeWithText(label).performScrollTo().performTextReplacement(value) }
    private fun read(pair:List<WatchDescriptor>,source:String,through:List<Int>,count:Int):ChainSnapshot {
        if(phase.get()==3) error("offline fixture")
        val first=pair[0].address(0)
        return ChainReader.scan(pair,source,through,count) { url ->
            when {
                url.endsWith("block-height/0") -> ChainReader.genesis[0]
                url.endsWith("blocks/tip/hash") -> "a".repeat(64)
                url.endsWith("blocks/tip/height") -> "800000"
                else -> {
                    val address=url.substringAfterLast('/');val selected=address==first;val funded=if(selected && phase.get()==1)2000 else 0;val pending=if(selected && phase.get()==2)2000 else 0
                    JSONObject().put("address",address).put("chain_stats",JSONObject().put("funded_txo_sum",funded).put("spent_txo_sum",0).put("tx_count",if(funded>0)1 else 0))
                        .put("mempool_stats",JSONObject().put("funded_txo_sum",pending).put("spent_txo_sum",0).put("tx_count",if(pending>0)1 else 0)).toString()
                }
            }
        }
    }
    private fun waitStatus(text:String) { compose.waitUntil(20000) { compose.onAllNodes(hasTestTag("watchStatus") and hasText(text,substring=true)).fetchSemanticsNodes().isNotEmpty() };compose.onNodeWithTag("watchStatus").performScrollTo().assertIsDisplayed() }
    private fun capture(name:String) {
        val context=InstrumentationRegistry.getInstrumentation().targetContext
        val filename="acceptance-watch-${context.resources.configuration.fontScale}-$name.png"
        val image=compose.onRoot().captureToImage().asAndroidBitmap()
        if(android.os.Build.VERSION.SDK_INT >= 29) {
            val uri=requireNotNull(context.contentResolver.insert(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI,android.content.ContentValues().apply {
                put(android.provider.MediaStore.Images.Media.DISPLAY_NAME,filename)
                put(android.provider.MediaStore.Images.Media.MIME_TYPE,"image/png")
                put(android.provider.MediaStore.Images.Media.RELATIVE_PATH,"Pictures/WalletManagerAcceptance20261204")
            }))
            requireNotNull(context.contentResolver.openOutputStream(uri)).use { image.compress(android.graphics.Bitmap.CompressFormat.PNG,100,it) }
        } else { File(context.externalCacheDir,filename).outputStream().use { image.compress(android.graphics.Bitmap.CompressFormat.PNG,100,it) } }
    }
    private fun systemNodes(node:AccessibilityNodeInfo?):List<AccessibilityNodeInfo> = if(node==null) emptyList() else listOf(node)+(0 until node.childCount).flatMap { systemNodes(node.getChild(it)) }
    private fun savePublicDocument() {
        val automation=InstrumentationRegistry.getInstrumentation().uiAutomation
        var nodes:List<AccessibilityNodeInfo> = emptyList()
        for (attempt in 0..<50) {
            val root=automation.rootInActiveWindow
            val owner=root?.packageName?.toString().orEmpty()
            if(owner.contains("documentsui") || owner.contains("myfiles")) {
                nodes=systemNodes(root)
                if(nodes.any { it.isEditable }) break
            }
            Thread.sleep(100)
        }
        val edit=nodes.firstOrNull { it.isEditable } ?: error("No system document filename field")
        edit.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT,Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,"PUBLIC-wallet-test-${UUID.randomUUID()}.json") })
        Thread.sleep(200)
        fun isSave(n:AccessibilityNodeInfo):Boolean = listOf(n.text?.toString(),n.contentDescription?.toString()).any { value -> listOf("Save","Salvar","Speichern").any { value?.equals(it,true)==true } }
        var save:AccessibilityNodeInfo?=null
        for(attempt in 0..<30) { save=systemNodes(automation.rootInActiveWindow).firstOrNull(::isSave);if(save!=null)break;Thread.sleep(100) }
        var target=save ?: error("No system Save button")
        while(!target.isClickable) target=target.parent ?: break
        check(target.performAction(AccessibilityNodeInfo.ACTION_CLICK)) { "System Save action was not accepted" }
        compose.waitForIdle()
    }
    @Test fun publicMonitoringTravelRefusalsArchiveLateDepositAndInvalidation() {
        val base=InstrumentationRegistry.getInstrumentation().targetContext
        directory=File(base.cacheDir,"public-watch-${UUID.randomUUID()}").apply { mkdirs() }
        val context=object:ContextWrapper(base){override fun getNoBackupFilesDir()=directory}
        val contrast = mutableMapOf<String,Double>()
        compose.setContent { CompositionLocalProvider(LocalContext provides context, LocalActivityResultRegistryOwner provides compose.activity) { ApplicationTheme {
            val c=MaterialTheme.colorScheme
            SideEffect { contrast["onSurface/surface"]=androidx.core.graphics.ColorUtils.calculateContrast(c.onSurface.toArgb(),c.surface.toArgb());contrast["onSurfaceVariant/surfaceContainerLow"]=androidx.core.graphics.ColorUtils.calculateContrast(c.onSurfaceVariant.toArgb(),c.surfaceContainerLow.toArgb());contrast["onPrimary/primary"]=androidx.core.graphics.ColorUtils.calculateContrast(c.onPrimary.toArgb(),c.primary.toArgb()) }
            Column(Modifier.verticalScroll(rememberScrollState())) { WatchOnlyPanel(false,::read) } } } }
        compose.waitForIdle();contrast.forEach { (role,ratio) -> Assert.assertTrue("Insufficient text contrast $role: $ratio",ratio>=4.5) }
        click("Watch-only / Travel")
        val fixture=JSONObject(InstrumentationRegistry.getInstrumentation().context.assets.open("projects-watch.json").bufferedReader().use { it.readText() }).getJSONArray("descriptors")
        fill("Receive descriptor",fixture.getString(0));fill("Change descriptor",fixture.getString(1));fill("Discovery lookahead (1–100)","2");fill("HTTPS Esplora endpoint (optional)","https://example.com/api")
        click("Archive after checking");waitStatus("Synchronize again")
        click("Export watch metadata");savePublicDocument();waitStatus("Public metadata exported")
        click("Confirm saved metadata and recovery card")
        for(p in listOf(1,2,3)) {
            phase.set(p);click("Synchronize declared range");waitStatus(if(p==3)"offline fixture" else if(p==2)"2000 unconfirmed sats" else "2000 confirmed sats")
            click("Review all outstanding invoices and expected payments");click("Archive after checking");waitStatus("Synchronize again")
        }
        phase.set(0);click("Synchronize declared range");waitStatus("0 confirmed sats")
        compose.onNodeWithTag("watchStatus").assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion,LiveRegionMode.Polite))
        click("Review all outstanding invoices and expected payments");click("Archive after checking");waitStatus("Archived after checking declared range");capture("archived")
        phase.set(1);click("Synchronize declared range");waitStatus("Archived account has activity")
        click("Reopen account");waitStatus("Reopened. Synchronize again.");capture("reopened")
        phase.set(0);click("Synchronize declared range");waitStatus("0 confirmed sats")
        fill("HTTPS Esplora endpoint (optional)","https://example.org/api");waitStatus("Balance unknown")
        compose.onAllNodes(hasText("0 confirmed sats",substring=true)).assertCountEquals(0);capture("invalidated")
    }
}
