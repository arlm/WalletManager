package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.unit.dp
import br.com.alexandremarcondes.walletmanager.bitcoin.*
import br.com.alexandremarcondes.walletmanager.data.WalletAccount
import kotlinx.coroutines.*

@Composable
internal fun ProjectPayments(wallet: Bip32, network: BitcoinNetwork, account: WalletAccount) {
    var expanded by remember { mutableStateOf(false) }
    var endpoint by remember { mutableStateOf("") }
    var change by remember { mutableStateOf("0") }
    var snapshot by remember(account,network) { mutableStateOf<ChainSnapshot?>(null) }
    var status by remember(account,network) { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var job by remember { mutableStateOf<Job?>(null) }
    val scope = rememberCoroutineScope()
    DisposableEffect(account,network) { onDispose { job?.cancel() } }
    TextButton(onClick = { expanded = !expanded }) { Text("Check invoice payments") }
    if (expanded) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("Optional: query your HTTPS Esplora server. This exposes account addresses. Declare the highest change index used in other wallets. Payment status is separate from cancellation or expiry.")
        OutlinedTextField(endpoint,{ endpoint = it; snapshot = null },label={ Text("Project HTTPS Esplora endpoint") },enabled=!busy)
        OutlinedTextField(change,{ change = it; snapshot = null },label={ Text("Highest used project change index") },enabled=!busy)
        Button(enabled=!busy,onClick={
            snapshot = null; busy = true; status = "Checking invoice payments…"
            job = scope.launch {
                try {
                    val d = WatchDescriptor.export(wallet,network,account.index)
                    val pair = WatchDescriptor.pair(d[0],d[1],network == BitcoinNetwork.TESTNET)
                    val lastChange = requireNotNull(change.toIntOrNull()); val source = endpoint
                    val result = runInterruptible(Dispatchers.IO) { ChainReader.scan(pair,source,listOf(maxOf(0,account.nextAddressIndex-1),lastChange)) }
                    snapshot = result; status = "Invoice payments checked at height ${result.height} · ${java.util.Date(result.checkedAt)}. Server-reported observations; synchronize again after changes."
                } catch (e: Exception) { status = "${e.message ?: "Query failed."} Payment status unknown." } finally { busy = false }
            }
        }) { Text("Synchronize invoice payments") }
        if (busy) TextButton(onClick={ job?.cancel(); snapshot = null }) { Text("Cancel payment query") }
        if (status.isNotEmpty()) Text(status)
        snapshot?.let { result -> account.workflow?.invoices?.forEach { i ->
            Text("Invoice #${i.index} · ${i.label} · ${i.state} · Payment ${i.paymentState(result.rows.find { it.branch == 0 && it.index == i.index })}")
        } }
    }
}
