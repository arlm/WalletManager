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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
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
internal fun WatchOnlyPanel(testnet: Boolean, read: (List<WatchDescriptor>, String, List<Int>, Int) -> ChainSnapshot = { pair, source, through, count -> ChainReader.scan(pair, source, through, count) }) {
    val context = LocalContext.current
    val store = remember(testnet) { WatchAccountStore(context, testnet) }
    val initial = remember(testnet) { runCatching { store.load() } }
    val doc = remember(testnet) { initial.getOrNull()?.let { WatchAccountStore.validate(it,testnet) } }
    var expanded by remember { mutableStateOf(false) }
    var receive by remember(testnet) { mutableStateOf(doc?.getString("receive") ?: "") }
    var change by remember(testnet) { mutableStateOf(doc?.getString("change") ?: "") }
    var receiveThrough by remember(testnet) { mutableStateOf(doc?.getJSONArray("through")?.getInt(0)?.toString() ?: "0") }
    var changeThrough by remember(testnet) { mutableStateOf(doc?.getJSONArray("through")?.getInt(1)?.toString() ?: "0") }
    var lookahead by remember(testnet) { mutableStateOf(doc?.getInt("lookahead")?.toString() ?: "20") }
    var backupExported by remember(testnet) { mutableStateOf(false) }
    var backupConfirmed by remember(testnet) { mutableStateOf(false) }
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
    fun invalidate(settingsChanged: Boolean = true) { snapshot = null; reviewed = false; if (settingsChanged) { backupExported = false; backupConfirmed = false }; status = "Changed settings. Balance unknown. Save and synchronize again." }
    fun raw(archive: Boolean = archived, why: String = reason): String = WatchAccountStore.encode(testnet, receive, change,
        listOf(requireNotNull(receiveThrough.toIntOrNull()), requireNotNull(changeThrough.toIntOrNull())), budget, endpoint, archive, why, requireNotNull(lookahead.toIntOrNull()))
    fun save(archive: Boolean = archived, why: String = reason) { val text = raw(archive, why); store.save(expected,text); expected = text; archived = archive; reason = why }
    fun run(action: () -> Unit) { runCatching(action).onFailure { status = it.message ?: "Operation failed. Balance unknown." } }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) run { requireNotNull(context.contentResolver.openOutputStream(uri)).bufferedWriter().use { it.write(requireNotNull(expected)) }; backupExported = true; status = "Public metadata exported. Save it with the separate recovery card." }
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
            lookahead = incoming.getInt("lookahead").toString(); budget = if (incoming.isNull("budget")) "" else incoming.getString("budget"); endpoint = incoming.getString("endpoint")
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
        OutlinedTextField(lookahead, { lookahead = it; invalidate() }, label = { Text("Discovery lookahead (1–100)") }, enabled = enabled)
        Text("Declare indices used in every app (0–1979). Discovery uses the configured lookahead; it cannot prove no activity beyond the declared range. Testnet means testnet3.")
        OutlinedTextField(budget, { budget = it; invalidate() }, label = { Text("Travel budget in satoshis (optional)") }, enabled = enabled)
        OutlinedTextField(endpoint, { endpoint = it; invalidate() }, label = { Text("HTTPS Esplora endpoint (optional)") }, enabled = enabled)
        TextButton(enabled = enabled, onClick = { run { save(); status = "Public account saved. Balance unknown until synchronized." } }) { Text("Save watch-only account") }
        Button(enabled = enabled, onClick = {
            run {
                save(); val pair = WatchDescriptor.pair(receive,change,testnet)
                val through = listOf(receiveThrough.toInt(),changeThrough.toInt()); val source = endpoint
                invalidate(false); busy = true; status = "Synchronizing receive and change addresses…"
                syncJob = scope.launch {
                    try {
                        val result = runInterruptible(Dispatchers.IO) { read(pair,source,through,requireNotNull(lookahead.toIntOrNull())) }
                        snapshot = result
                        status = "${result.confirmed} confirmed sats · ${result.unconfirmed} unconfirmed sats · height ${result.height} · ${java.util.Date(result.checkedAt)}" + if (archived && result.rows.any { it.used }) " · Archived account has activity. Review it." else ""
                    } catch (e: Exception) { status = e.message ?: "Chain service unavailable. Balance unknown." } finally { busy = false }
                }
            }
        }) { Text("Synchronize declared range") }
        if (busy) TextButton(onClick = { syncJob?.cancel(); snapshot = null }) { Text("Cancel synchronization") }
        snapshot?.let { result -> Text("Planned funding: ${budget.ifEmpty { "Not specified" }} sats · Observed receive-side receipts: ${result.rows.filter { it.branch == 0 }.sumOf { it.received }} sats at height ${result.height}. May include self-transfers; not net external funding.") }
        snapshot?.let { result -> TextButton(onClick = {
            val record = JSONObject().put("format","walletmanager-funding-observation").put("version",1).put("network",if(testnet)"testnet" else "mainnet").put("receive",receive.trim()).put("plannedSats",if(budget.isEmpty())JSONObject.NULL else budget).put("observedReceiveSats",result.rows.filter { it.branch == 0 }.sumOf { it.received }).put("source",result.endpoint).put("height",result.height).put("tip",result.tip).put("checkedAt",result.checkedAt).put("notice","Server-reported historical receipts; may include self-transfers. Not net external funding, current balance or proof of closure.")
            context.startActivity(android.content.Intent.createChooser(android.content.Intent(android.content.Intent.ACTION_SEND).apply { type="application/json";putExtra(android.content.Intent.EXTRA_TEXT,record.toString()) },"Save funding observation"))
        }) { Text("Export funding observation") } }
        snapshot?.rows?.filter { it.used }?.forEach { row ->
            Text("${if (row.branch == 0) "Receive" else "Change"} #${row.index} · Received ${row.received} confirmed sats · ${row.pendingReceived} pending sats")
        }
        Text("Travel closure", style = MaterialTheme.typography.titleMedium)
        Text("The budget is the amount you choose to fund, not a key-enforced limit. Transfer remaining funds in your spending wallet. Archiving is reversible and does not revoke keys or prevent future deposits.")
        TextButton(modifier = Modifier.semantics { stateDescription = if(reviewed) "Reviewed" else "Not reviewed" }, enabled = enabled, onClick = { reviewed = !reviewed }) { Text(if (reviewed) "Invoices reviewed ✓" else "Review all outstanding invoices and expected payments") }
        Text("Export watch metadata below and save the original recovery card separately before checked archival.")
        if (backupExported) TextButton(modifier = Modifier.semantics { stateDescription = if(backupConfirmed) "Saved" else "Not saved" }, enabled = enabled && backupExported, onClick = { backupConfirmed = !backupConfirmed }) { Text(if (backupConfirmed) "Metadata and recovery card saved ✓" else "Confirm saved metadata and recovery card") }
        OutlinedTextField(reason, { reason = it.take(200) }, label = { Text("Reason for archiving without verification") }, enabled = enabled)
        TextButton(enabled = enabled, onClick = { run {
            check(reviewed && backupExported && backupConfirmed && snapshot?.canClose(0) == true) { "Synchronize again: zero balance, no pending transactions, invoice review and saved metadata/recovery card are required." }
            save(true,"Checked declared range; no pending invoices reported."); status = "Archived after checking declared range. Future deposits remain possible."
        } }) { Text("Archive after checking") }
        TextButton(enabled = enabled, onClick = { run { require(reason.isNotBlank()) { "Enter why verification is incomplete." }; save(true,reason); status = "Archived without verification. Balance and pending receipts are not cleared." } }) { Text("Archive without verification") }
        TextButton(enabled = enabled, onClick = { run { save(false,""); invalidate(); status = "Reopened. Synchronize again." } }) { Text("Reopen account") }
        TextButton(enabled = enabled, onClick = { run { save(); export.launch("walletmanager-watch.json") } }) { Text("Export watch metadata") }
        TextButton(enabled = enabled, onClick = { import.launch(arrayOf("application/json")) }) { Text("Import watch metadata") }
        SelectionContainer { Text(status, Modifier.testTag("watchStatus").semantics { liveRegion = LiveRegionMode.Polite }) }
    }
}
