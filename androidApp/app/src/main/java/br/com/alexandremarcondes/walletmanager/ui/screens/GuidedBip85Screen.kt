package br.com.alexandremarcondes.walletmanager.ui.screens

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import br.com.alexandremarcondes.walletmanager.MainApp
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork
import br.com.alexandremarcondes.walletmanager.data.*
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar

@Composable
fun GuidedBip85Screen(drawerState: DrawerState) {
    val session = MainApp.memory.bip39
    val wallet = session.wallet
    Scaffold(topBar = { AppBar(drawerState,"Derived wallets",session.isValid) }) { insets ->
        Column(Modifier.padding(insets).verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if(wallet == null) Text("Open a standard BIP39 wallet first.")
            else key(wallet) { GuidedChildren(wallet.derivation,session.usesPassphrase) }
        }
    }
}
@Composable
private fun GuidedChildren(parent: br.com.alexandremarcondes.walletmanager.bitcoin.WalletDerivation, rootPassphrase: Boolean) {
    val context = LocalContext.current
    val store = remember { DerivedWalletStore(context,parent) }
    val initial = remember { runCatching { store.load() } }
    var doc by remember { mutableStateOf(initial.getOrNull()) }
    var error by remember { mutableStateOf("") }
    var destination by remember { mutableStateOf("BlueWallet") }
    var destinationVersion by remember { mutableStateOf("") }
    var name by remember { mutableStateOf("") }
    var testnet by remember { mutableStateOf(false) }
    var passphrase by remember { mutableStateOf("") }
    var review by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf<DerivedWalletRecord?>(null) }
    var words by remember { mutableStateOf("") }
    var qr by remember { mutableStateOf(false) }
    var candidates by remember { mutableStateOf(List(3) { "" }) }
    var verified by remember { mutableStateOf(false) }
    var checked by remember { mutableStateOf<Boolean?>(null) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _,event -> if(event == Lifecycle.Event.ON_STOP) { words="";passphrase="";qr=false } }
        lifecycle.addObserver(observer); onDispose { lifecycle.removeObserver(observer); words="";passphrase="";qr=false }
    }
    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if(uri != null) runCatching { context.contentResolver.openOutputStream(uri)!!.bufferedWriter().use { it.write(store.load().encode()) } }.onFailure { error="Could not export metadata." }
    }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if(uri != null) runCatching {
            val bytes = context.contentResolver.openInputStream(uri)!!.use { input -> val out=java.io.ByteArrayOutputStream(); val buffer=ByteArray(8192); var size=input.read(buffer); while(size >= 0) { require(out.size()+size <= 1_000_000); out.write(buffer,0,size); size=input.read(buffer) }; out.toByteArray() }
            require(bytes.size <= 1_000_000); doc=store.import(bytes.decodeToString());selected=null;verified=false;words="";passphrase="";checked=null
        }.onFailure { error="Could not restore reservations. Check parent, passphrase and metadata." }
    }
    Text("Create a separate recovery phrase",style=MaterialTheme.typography.titleLarge)
    Text("Only the child phrase goes to BlueWallet. Your parent can recreate all children. Keep the parent backup safe.")
    Text("BlueWallet qualified profile: mainnet without child passphrase. Testnet or child passphrases use a generic BIP39 profile requiring separate compatibility verification.")
    Text("BlueWallet · English · 12 words · Native SegWit account 0. No balance lookup or spending. Restore metadata before creating more children; indices used elsewhere cannot be discovered offline.")
    if(doc == null) { Text("Metadata could not be read. Creation blocked to prevent index reuse.",color=MaterialTheme.colorScheme.error); return }
    TextButton(onClick={name="Travel"}) { Text("Travel wallet") }
    Text("Create and rehearse this derived wallet in the offline parent environment. Import only the child into the travel phone; never transfer the parent there. If the parent was already on that phone, clearing the session cannot prove that no copies remain. In the child wallet, export public account descriptors to Watch-only / Travel. Fund only the intended budget; it is not a key-enforced limit. On return, review balance and pending invoices before archiving.")
    OutlinedTextField(destination,{destination=it.limitLabelInput();checked=null},label={Text("Recovery destination")},singleLine=true)
    OutlinedTextField(destinationVersion,{destinationVersion=it.limitLabelInput();checked=null},label={Text("Recovery destination version")},singleLine=true)
    Text("Record the app and version actually used. This does not certify untested profiles or consumers.")
    OutlinedTextField(name,{name=it.limitLabelInput()},label={Text("Wallet name")},singleLine=true)
    TextButton(onClick={testnet=!testnet}) { Text(if(testnet) "Testnet (tap for mainnet)" else "Mainnet (tap for testnet)") }
    OutlinedTextField(passphrase,{passphrase=it},label={Text("Child passphrase (optional, independent)")},visualTransformation=PasswordVisualTransformation(),singleLine=true)
    Button(onClick={review=true},enabled=name.cleanLabel().isNotBlank()) { Text("Review recovery") }
    if(review) {
        Text("Keep the recovery card and parent backup. Back up the independent child passphrase separately. Reservation is permanent even after cancellation.")
        Button(onClick={runCatching { store.reserve(doc!!,name,testnet,rootPassphrase,passphrase) }.onSuccess { doc=it;selected=it.records.last();verified=false;name="";passphrase="";review=false;words="";candidates=List(3){""};checked=null }.onFailure { error="Could not reserve. Reopen this screen before trying again." }}) { Text("Reserve derived wallet") }
        TextButton(onClick={review=false;passphrase=""}) { Text("Cancel") }
    }
    TextButton(onClick={exporter.launch("derived-wallets.json")}) { Text("Export derived wallet metadata") }
    TextButton(onClick={importer.launch(arrayOf("application/json","text/plain"))}) { Text("Restore derived wallet metadata") }
    doc!!.records.forEach { r -> TextButton(onClick={selected=r;verified=false;words="";passphrase="";qr=false;candidates=List(3){""};checked=null}) { Text("Recreate · ${r.name} · #${r.index}") } }
    if(error.isNotEmpty()) Text(error,color=MaterialTheme.colorScheme.error)
    selected?.let { r ->
        HorizontalDivider();Text(r.name,style=MaterialTheme.typography.titleLarge)
        val card = derivedRecoveryCard(parent,r)
        SelectionContainer { Text(card) }
        TextButton(onClick={context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply { type="text/plain";putExtra(Intent.EXTRA_TEXT,card) },"Save recovery card"))}) { Text("Export recovery card") }
        Text(if(r.childPassphraseRequired) "Enter the original child passphrase above before recreating." else "This child uses no child passphrase.")
        Button(onClick={words="";qr=false;runCatching {
            require(r.rootPassphraseRequired == rootPassphrase)
            require(r.childPassphraseRequired == passphrase.isNotEmpty())
            val child = recreateChild(parent,r.index,r.testnet,passphrase)
            require(child.fingerprint == r.childFingerprint && child.references == r.references)
            child.mnemonic
        }.onSuccess { words=it;verified=true;passphrase="" }.onFailure { passphrase="";error="Child passphrase or metadata does not match." }}) { Text("Reveal child phrase") }
        if(words.isNotEmpty()) {
            Text("Secret child recovery words — import only these into BlueWallet.")
            SelectionContainer { Text(words) }
            TextButton(onClick={qr=true}) { Text("Show child phrase QR") }
            TextButton(onClick={words="";qr=false}) { Text("Hide child phrase") }
        }
        Text("Rehearse in BlueWallet",style=MaterialTheme.typography.titleMedium)
        Text("Add wallet → Import wallet → child words. Enable BIP39 passphrase only if the child requires it. Confirm Native SegWit, BIP84 account 0. Wallet details → Show addresses → Receive. Compare indices 0, 1 and 2. End this session, reopen the same parent and recreate this saved child. A match checks references, not spending or a full backup.")
        (0..2).forEach { i -> OutlinedTextField(candidates[i],{v->candidates=candidates.toMutableList().also { it[i]=v.take(100) };checked=null},label={Text("BlueWallet receive address $i")},singleLine=true) }
        Button(enabled=verified && destination.isNotBlank() && destinationVersion.isNotBlank(),onClick={checked=r.references.indices.all { matchesReferenceAddress(r.references[it],candidates[it]) }}) { Text("Compare three addresses") }
        checked?.let { Text(if(it) "References checked in this session · $destination $destinationVersion. Record this result with the recovery card." else "Does not match. Check parent, child passphrase, index, network and path.") }
        if(checked == true) TextButton(onClick={ context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply { type="text/plain";putExtra(Intent.EXTRA_TEXT,"Recovery rehearsal · $destination $destinationVersion · ${java.util.Date()} · BIP85 index ${r.index} · ${r.references.joinToString(" · ")}. Local address comparison; not proof of spending or complete recovery.") },"Save rehearsal result")) }) { Text("Export rehearsal result") }
    }
    if(qr && words.isNotEmpty()) AlertDialog(onDismissRequest={qr=false},title={Text("Secret child phrase QR")},text={ReceiveQrView(words)},confirmButton={TextButton(onClick={qr=false}) {Text("Close")}})
}
