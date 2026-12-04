package br.com.alexandremarcondes.walletmanager

import androidx.activity.ComponentActivity
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.rememberDrawerState
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip39
import br.com.alexandremarcondes.walletmanager.bitcoin.WalletDerivation
import br.com.alexandremarcondes.walletmanager.data.*
import br.com.alexandremarcondes.walletmanager.ui.screens.GuidedBip85Screen
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import java.io.File
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class GuidedBip85FlowTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val words = (List(11){"abandon"}+"about").toTypedArray()
    private val parent get() = WalletDerivation(WalletDerivation.bip39Seed(words.toList()))
    private fun clearFixture() { val ctx=InstrumentationRegistry.getInstrumentation().targetContext; File(ctx.noBackupFilesDir,"derived_wallets_v1/${parent.walletId}.json").delete() }
    @Before fun setup() { clearFixture(); MainApp.memory.unlock(Bip39Data(Bip39(words,englishWordlist))); compose.setContent { GuidedBip85Screen(rememberDrawerState(DrawerValue.Closed)) } }
    @After fun cleanup() { MainApp.memory.lock();clearFixture() }
    @Test fun createRevealCompareAndRecreate() {
        compose.onNodeWithText("Wallet name").performScrollTo().performTextInput("Viagem")
        compose.onNodeWithText("Recovery destination version").performScrollTo().performTextInput("8.0.4")
        compose.onNodeWithText("Review recovery").performScrollTo().performClick()
        compose.onNodeWithText("Reserve derived wallet").performScrollTo().performClick()
        compose.onNodeWithText("Reveal child phrase").performScrollTo().performClick()
        compose.onNodeWithText("prosper short ramp prepare exchange stove life snack client enough purpose fold").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Hide child phrase").performScrollTo().performClick()
        val refs=listOf("bc1qgt7wkrnz232usu755nn3e7g0glu7tje74cq42w","bc1q9cd5r8uutpdxwc9g9x2f58qy66e02020rrkdf6","bc1q6n7vyae7c7ymsc3l27medxauyk5cr38sqjrtxl")
        refs.forEachIndexed { i,a -> compose.onNodeWithText("BlueWallet receive address $i").performScrollTo().performTextInput(a) }
        compose.onNodeWithText("Compare three addresses").performScrollTo().performClick()
        compose.onNodeWithText("References checked in this session · BlueWallet 8.0.4. Record this result with the recovery card.").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Recreate · Viagem · #0").performScrollTo().performClick()
        compose.onNodeWithText("Reveal child phrase").performScrollTo().performClick()
        compose.onNodeWithText("prosper short ramp prepare exchange stove life snack client enough purpose fold").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Show child phrase QR").performScrollTo().performClick()
        compose.onNodeWithText("Secret child phrase QR").assertIsDisplayed()
        compose.activityRule.scenario.moveToState(androidx.lifecycle.Lifecycle.State.CREATED)
        compose.activityRule.scenario.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
        compose.onNodeWithText("Secret child phrase QR").assertDoesNotExist()
        compose.onNodeWithText("prosper short ramp prepare exchange stove life snack client enough purpose fold").assertDoesNotExist()
    }
    @Test fun sharedPortableRegistryAndSchemaRejections() {
        val raw=InstrumentationRegistry.getInstrumentation().context.assets.open("bip85-metadata.json").bufferedReader().use { it.readText() }
        val registry=DerivedRegistry.decode(raw,parent.walletId)
        assertEquals(2L,registry.nextIndex)
        registry.records.forEach { r -> assertEquals(r.references,recreateChild(parent,r.index,r.testnet,if(r.childPassphraseRequired) "public-child-passphrase" else "").references) }
        assertThrows(IllegalArgumentException::class.java) { DerivedRegistry.decode(raw.replace("bluewallet-bip84-en12-v1","unknown"),parent.walletId) }
        assertThrows(Exception::class.java) { DerivedRegistry.decode("{}",parent.walletId) }
    }
    @Test fun persistenceStaleWritesAndMonotonicImport() {
        val context=InstrumentationRegistry.getInstrumentation().targetContext;val store=DerivedWalletStore(context,parent)
        val empty=store.load();val first=store.reserve(empty,"Viagem",false,false,"")
        assertThrows(IllegalArgumentException::class.java) { store.reserve(empty,"Stale",true,false,"") }
        val second=store.reserve(first,"Test",true,false,"public")
        assertEquals(listOf(0,1),second.records.map { it.index });assertEquals(2L,store.import(first.encode()).nextIndex)
        assertEquals(second,DerivedWalletStore(context,parent).load())
        val conflict=first.copy(records=first.records.map { it.copy(name="Conflict") })
        assertThrows(IllegalArgumentException::class.java) { store.import(conflict.encode()) }
        assertThrows(IllegalArgumentException::class.java) { DerivedRegistry.decode(first.encode(),"0".repeat(64)) }
        File(context.noBackupFilesDir,"derived_wallets_v1/${parent.walletId}.json").writeText("{")
        assertThrows(Exception::class.java) { store.load() }
    }
}
