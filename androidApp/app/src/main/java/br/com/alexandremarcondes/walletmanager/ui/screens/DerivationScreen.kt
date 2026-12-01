package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import br.com.alexandremarcondes.walletmanager.ui.components.qrcode.QrCodeDialog
import br.com.alexandremarcondes.walletmanager.MainApp
import br.com.alexandremarcondes.walletmanager.bitcoin.WalletDerivation
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun DerivationScreen(drawerState: DrawerState, purpose: Int) {
    val wallet = MainApp.memory.bip39
    var standard by remember { mutableStateOf(false) }
    var passphrase by remember { mutableStateOf("") }
    var testnet by remember { mutableStateOf(false) }
    var account by remember { mutableStateOf("0") }
    var change by remember { mutableStateOf("0") }
    var start by remember { mutableStateOf("0") }
    var count by remember { mutableStateOf("5") }
    var path by remember { mutableStateOf("m/84'/0'/0'/0/0") }
    var childIndex by remember { mutableStateOf("0") }
    var childCount by remember { mutableIntStateOf(12) }
    var language by remember { mutableStateOf("English") }
    var showPrivate by remember { mutableStateOf(false) }
    var output by remember { mutableStateOf<List<Pair<String,String>>>(emptyList()) }
    var qr by remember { mutableStateOf<Pair<String, String>?>(null) }
    var error by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    // Never leave results from an old configuration under new field values.
    LaunchedEffect(standard,passphrase,testnet,account,change,start,count,path,childIndex,childCount,language,showPrivate) { output = emptyList(); error = ""; qr = null }
    qr?.let { (label, value) ->
        QrCodeDialog(data = value, visible = true, title = "$label QR", onDismiss = { qr = null })
    }
    Scaffold(topBar = { AppBar(drawerState = drawerState, title = "BIP$purpose", hasValidSeed = wallet.isValid) }) { padding ->
        Column(Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (!wallet.isValid) { Text("Import a valid mnemonic first."); return@Column }
            Text(if (purpose == 85) "Derive a child BIP39 mnemonic" else if (purpose == 141) "Inspect SegWit addresses and scripts" else "Derive Bitcoin account addresses", style = MaterialTheme.typography.titleLarge)
            Text("Offline derivation only. No balances, discovery or transaction signing.")
            Row { Switch(standard, { standard = it }, enabled = !busy, modifier = Modifier.semantics { contentDescription = "Standard BIP39 seed" }); Text("Standard BIP39 seed") }
            Text(if (standard) "PBKDF2-HMAC-SHA512, 2048 rounds." else "Android compatibility: mnemonic entropy used directly as BIP32 seed.")
            if (standard) OutlinedTextField(passphrase, { passphrase = it }, label = { Text("BIP39 passphrase") }, visualTransformation = androidx.compose.ui.text.input.PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth(), enabled = !busy)
            if (purpose != 85) Row { Switch(testnet, { testnet = it }, enabled = !busy, modifier = Modifier.semantics { contentDescription = "Testnet" }); Text("Testnet") }
            @Composable fun field(label: String, value: String, set: (String) -> Unit) {
                OutlinedTextField(value, set, label = { Text(label) }, singleLine = true, modifier = Modifier.fillMaxWidth(), enabled = !busy)
            }
            when(purpose) {
                85 -> {
                    Text("Child mnemonic language")
                    Row { listOf("English","Español","Português").forEach { name -> FilterChip(language == name, { language = name }, label = { Text(name) }, enabled = !busy) } }
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf(12,15,18,21,24).forEach { size -> FilterChip(childCount == size, { childCount = size }, label = { Text("$size words") }, enabled = !busy) } }
                    field("Child index",childIndex) { childIndex = it }
                }
                141 -> field("Derivation path", path) { path = it }
                else -> {
                    field("Account",account) { account = it }; field("Change (0 receiving, 1 internal)",change) { change = it }
                    field("Starting address",start) { start = it }; field("Address count (1–100)",count) { count = it }
                }
            }
            if (purpose != 85) Row { Switch(showPrivate,{ showPrivate = it }, enabled = !busy, modifier = Modifier.semantics { contentDescription = "Show private keys" }); Text("Show private keys") }
            Button(enabled = !busy, onClick = {
                busy = true; output = emptyList(); error = ""
                scope.launch {
                    val result = withContext(Dispatchers.Default) { runCatching {
                        val seed = if (standard) WalletDerivation.bip39Seed(wallet.wordlist.toList(),passphrase) else wallet.seed.copyOf()
                        val engine = try { WalletDerivation(seed) } finally { seed.fill(0) }
                        fun number(value: String): Long { require(Regex("[0-9]+").matches(value)) { "Enter whole non-negative indices." }; return value.toLong() }
                        buildList {
                            when(purpose) {
                                85 -> { val child = engine.child(language,childCount,number(childIndex)); add("Child path" to child.path); add("Child mnemonic" to child.mnemonic) }
                                141 -> { val key = engine.derive(path,testnet); add("Path" to path); add("Public key" to key.publicHex); add("Native SegWit" to key.native); add("Nested SegWit" to key.nested); add("Native scriptPubKey / redeemScript" to key.script); add("Nested scriptPubKey" to key.nestedScript); add("Nested scriptSig" to key.scriptSig); if(showPrivate) add("Private WIF" to key.wif) }
                                else -> {
                                    val c = number(count); val ch = number(change)
                                    require(c in 1..100 && ch in 0..1) { "Use change 0 or 1 and count 1–100." }
                                    val batch = engine.account(purpose,testnet,number(account),ch.toInt(),number(start),c.toInt())
                                    add("Account path" to batch.path); add("Account public key" to batch.publicKey)
                                    if(showPrivate) add("Account private key" to batch.privateKey)
                                    batch.addresses.forEach { key -> add(key.path to when(purpose) {44 -> key.legacy; 49 -> key.nested; else -> key.native}); add("Public key" to key.publicHex); if(showPrivate) add("Private WIF" to key.wif) }
                                }
                            }
                        }
                    } }
                    result.onSuccess { output = it }.onFailure { error = it.message ?: "Unable to derive wallet." }
                    busy = false
                }
            }) { Text(if(busy) "Deriving…" else if(purpose == 85) "Generate child mnemonic" else "Derive") }
            if(error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
            output.forEach { (label, value) ->
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(16.dp)) {
                        Text(label, style = MaterialTheme.typography.labelLarge)
                        SelectionContainer { Text(value) }
                        TextButton(onClick = { qr = label to value }) {
                            Text("Show $label QR")
                        }
                    }
                }
            }
        }
    }
}
