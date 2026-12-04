package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.data.WatchAccountStore
import kotlinx.coroutines.launch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.Job
import org.json.JSONObject

/** Public-only access remains available before importing a mnemonic. */
@Composable
internal fun WatchOnlyPanel(testnet: Boolean) {
    val context = LocalContext.current
    val store = remember(testnet) { WatchAccountStore(context, testnet) }
    val initial = remember(testnet) { runCatching { store.load() } }
    val doc = remember(testnet) { initial.getOrNull()?.let(::JSONObject) }
    var expanded by remember { mutableStateOf(false) }
    var receive by remember(testnet) { mutableStateOf(doc?.getString("receive") ?: "") }
    var change by remember(testnet) { mutableStateOf(doc?.getString("change") ?: "") }
    var receiveThrough by remember(testnet) { mutableStateOf(doc?.getJSONArray("through")?.getInt(0)?.toString() ?: "0") }
    var changeThrough by remember(testnet) { mutableStateOf(doc?.getJSONArray("through")?.getInt(1)?.toString() ?: "0") }
    var budget by remember(testnet) { mutableStateOf(if (doc?.isNull("budget") != false) "" else doc.getString("budget")) }
    var endpoint by remember(testnet) { mutableStateOf(doc?.getString("endpoint") ?: "") }
    var archived by remember(testnet) { mutableStateOf(doc?.getBoolean("archived") ?: false) }
    var reason by remember(testnet) { mutableStateOf(doc?.getString("archiveReason") ?: "") }
    var expected by remember(testnet) { mutableStateOf(initial.getOrNull()) }
    var snapshot by remember(testnet) { mutableStateOf<ChainSnapshot?>(null) }
    var status by remember(testnet) { mutableStateOf(if (initial.isFailure) "Could not read watch metadata. Changes disabled." else "") }
    var reviewed by remember(testnet) { mutableStateOf(false) }
    var syncJob by remember { mutableStateOf<Job?>(null) }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun invalidate() { snapshot = null; reviewed = false; status = "Changed settings. Balance unknown. Save and synchronize again." }
    fun raw(archive: Boolean = archived, why: String = reason): String = WatchAccountStore.encode(testnet, receive, change,
        listOf(requireNotNull(receiveThrough.toIntOrNull()), requireNotNull(changeThrough.toIntOrNull())), budget, endpoint, archive, why)
    fun save(archive: Boolean = archived, why: String = reason) { val text = raw(archive, why); store.save(expected,text); expected = text; archived = archive; reason = why }
    fun run(action: () -> Unit) { runCatching(action).onFailure { status = it.message ?: "Operation failed. Balance unknown." } }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) run { requireNotNull(context.contentResolver.openOutputStream(uri)).bufferedWriter().use { it.write(requireNotNull(expected)) }; status = "Public metadata exported." }
    }
    val import = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) run {
            val bytes = requireNotNull(context.contentResolver.openInputStream(uri)).use { input ->
                val out = java.io.ByteArrayOutputStream(); val buffer = ByteArray(4096); var n = input.read(buffer)
                while (n >= 0) { require(out.size()+n <= 10000); out.write(buffer,0,n); n = input.read(buffer) }; out.toByteArray()
            }
            val text = bytes.decodeToString(); val incoming = WatchAccountStore.validate(text,testnet)
            receive = incoming.getString("receive"); change = incoming.getString("change")
            receiveThrough = incoming.getJSONArray("through").getInt(0).toString(); changeThrough = incoming.getJSONArray("through").getInt(1).toString()
            budget = if (incoming.isNull("budget")) "" else incoming.getString("budget"); endpoint = incoming.getString("endpoint")
            archived = incoming.getBoolean("archived"); reason = incoming.getString("archiveReason"); invalidate(); status = "Import preview. Review descriptors, network and range, then save. Balance remains unknown."
        }
    }
    TextButton(onClick = { expanded = !expanded }) { Text("Watch-only / Travel") }
    if (!expanded) return
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("Sharing descriptors exposes account addresses and history. No spending keys are needed. Queries send addresses to your chosen server. Keep one app responsible for issuing invoices.")
        val enabled = initial.isSuccess && !busy
        OutlinedTextField(receive, { receive = it; archived = false; reason = ""; invalidate() }, label = { Text("Receive descriptor") }, enabled = enabled, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(change, { change = it; archived = false; reason = ""; invalidate() }, label = { Text("Change descriptor") }, enabled = enabled, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(receiveThrough, { receiveThrough = it; invalidate() }, label = { Text("Highest issued receive index") }, enabled = enabled)
        OutlinedTextField(changeThrough, { changeThrough = it; invalidate() }, label = { Text("Highest issued change index") }, enabled = enabled)
        Text("Declare indices used in every app (0–1979). Discovery adds a 20-address lookahead; it cannot prove no activity beyond the declared range. Testnet means testnet3.")
        OutlinedTextField(budget, { budget = it; invalidate() }, label = { Text("Travel budget in satoshis (optional)") }, enabled = enabled)
        OutlinedTextField(endpoint, { endpoint = it; invalidate() }, label = { Text("HTTPS Esplora endpoint (optional)") }, enabled = enabled)
        TextButton(enabled = enabled, onClick = { run { save(); status = "Public account saved. Balance unknown until synchronized." } }) { Text("Save watch-only account") }
        Button(enabled = enabled, onClick = {
            run {
                save(); val pair = WatchDescriptor.pair(receive,change,testnet)
                val through = listOf(receiveThrough.toInt(),changeThrough.toInt()); val source = endpoint
                invalidate(); busy = true; status = "Synchronizing receive and change addresses…"
                syncJob = scope.launch {
                    try {
                        val result = runInterruptible(Dispatchers.IO) { ChainReader.scan(pair,source,through) }
                        snapshot = result
                        status = "${result.confirmed} confirmed sats · ${result.unconfirmed} unconfirmed sats · height ${result.height} · ${java.util.Date(result.checkedAt)}" + if (archived && result.rows.any { it.used }) " · Archived account has activity. Review it." else ""
                    } catch (e: Exception) { status = e.message ?: "Chain service unavailable. Balance unknown." } finally { busy = false }
                }
            }
        }) { Text("Synchronize declared range") }
        if (busy) TextButton(onClick = { syncJob?.cancel(); snapshot = null }) { Text("Cancel synchronization") }
        snapshot?.rows?.filter { it.used }?.forEach { row ->
            Text("${if (row.branch == 0) "Receive" else "Change"} #${row.index} · Received ${row.received} confirmed sats · ${row.pendingReceived} pending sats")
        }
        Text("Travel closure", style = MaterialTheme.typography.titleMedium)
        Text("The budget is the amount you choose to fund, not a key-enforced limit. Transfer remaining funds in your spending wallet. Archiving is reversible and does not revoke keys or prevent future deposits.")
        TextButton(enabled = enabled, onClick = { reviewed = !reviewed }) { Text(if (reviewed) "Invoices reviewed ✓" else "Review all outstanding invoices and expected payments") }
        OutlinedTextField(reason, { reason = it.take(200) }, label = { Text("Reason for archiving without verification") }, enabled = enabled)
        TextButton(enabled = enabled, onClick = { run {
            check(reviewed && snapshot?.canClose(0) == true) { "Synchronize again: zero balance, no pending transactions and invoice review are required." }
            save(true,"Checked declared range; no pending invoices reported."); status = "Archived after checking declared range. Future deposits remain possible."
        } }) { Text("Archive after checking") }
        TextButton(enabled = enabled, onClick = { run { require(reason.isNotBlank()) { "Enter why verification is incomplete." }; save(true,reason); status = "Archived without verification. Balance and pending receipts are not cleared." } }) { Text("Archive without verification") }
        TextButton(enabled = enabled, onClick = { run { save(false,""); invalidate(); status = "Reopened. Synchronize again." } }) { Text("Reopen account") }
        TextButton(enabled = enabled, onClick = { run { save(); export.launch("walletmanager-watch.json") } }) { Text("Export watch metadata") }
        TextButton(enabled = enabled, onClick = { import.launch(arrayOf("application/json")) }) { Text("Import watch metadata") }
        SelectionContainer { Text(status) }
    }
}
