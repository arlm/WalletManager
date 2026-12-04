package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import android.content.Intent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.DrawerState
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import br.com.alexandremarcondes.walletmanager.MainApp
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork
import br.com.alexandremarcondes.walletmanager.bitcoin.receiveQr
import br.com.alexandremarcondes.walletmanager.data.invoice
import br.com.alexandremarcondes.walletmanager.data.exportLabels
import br.com.alexandremarcondes.walletmanager.data.WalletAccount
import br.com.alexandremarcondes.walletmanager.data.WalletAccountStore
import br.com.alexandremarcondes.walletmanager.data.cleanLabel
import br.com.alexandremarcondes.walletmanager.data.limitLabelInput
import br.com.alexandremarcondes.walletmanager.data.matchesReferenceAddress
import br.com.alexandremarcondes.walletmanager.data.nextAccountIndex
import br.com.alexandremarcondes.walletmanager.data.recoveryCard
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar

@Composable
internal fun NetworkChoices(selected: BitcoinNetwork, onSelect: (BitcoinNetwork) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        BitcoinNetwork.entries.forEach { network ->
            FilterChip(selected = selected == network, onClick = { onSelect(network) }, label = { Text(network.label) })
        }
    }
}

@Composable
fun BIP84Screen(drawerState: DrawerState, onOpenWallet: () -> Unit) {
    val session = MainApp.memory.bip39
    val wallet = session.wallet
    var showNetwork by remember { mutableStateOf(false) }
    var network by remember(wallet) { mutableStateOf(BitcoinNetwork.MAINNET) }
    Scaffold(topBar = { AppBar(drawerState, "Bitcoin accounts", session.isValid) }) { insets ->
        Column(
            Modifier.padding(insets).verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (wallet == null) {
                Text("Public account network")
                NetworkChoices(network) { network = it }
            }
            key(network) { WatchOnlyPanel(network == BitcoinNetwork.TESTNET) }
            if (wallet == null) {
                Text("Open a wallet to create or restore an account.")
                Button(onClick = onOpenWallet) { Text("Open wallet") }
            } else {
                Text("Separate purposes, not recovery phrases", style = MaterialTheme.typography.titleLarge)
                Text("Each account has its own addresses. All accounts here use the open wallet’s recovery words.")
                Text("${network.label} · Native SegWit")
                TextButton(onClick = { showNetwork = !showNetwork }) { Text("Advanced network settings") }
                if (showNetwork) NetworkChoices(network) { network = it }
                key(wallet, network) { AccountList(wallet, network, session.usesPassphrase) }
            }
        }
    }
}

@Composable
private fun AccountList(wallet: Bip32, network: BitcoinNetwork, usesPassphrase: Boolean) {
    val context = LocalContext.current
    val store = remember { WalletAccountStore(context, wallet, network) }
    val loaded = remember { runCatching { store.load() } }
    var accounts by remember { mutableStateOf(loaded.getOrDefault(emptyList())) }
    var invoiceFor by remember { mutableStateOf<WalletAccount?>(null) }
    var issueFor by remember { mutableStateOf<WalletAccount?>(null) }
    var recoveryFor by remember { mutableStateOf<WalletAccount?>(null) }
    var createMode by remember { mutableStateOf<Boolean?>(null) }
    var shownAddress by remember { mutableStateOf<String?>(null) }
    var showQr by remember { mutableStateOf(false) }
    var storageError by remember { mutableStateOf(false) }
    var pendingImport by remember { mutableStateOf<String?>(null) }
    var importSummary by remember { mutableStateOf("") }
    var metadataMessage by remember { mutableStateOf("") }
    val exportFile = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) metadataMessage = runCatching {
            requireNotNull(context.contentResolver.openOutputStream(uri)).bufferedWriter().use { it.write(store.exportMetadata()) }
            "Metadata exported. Keep it private; it does not replace your recovery words."
        }.getOrElse { "Could not export metadata." }
    }
    val importFile = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) metadataMessage = runCatching {
            val bytes = requireNotNull(context.contentResolver.openInputStream(uri)).use { input -> val out = java.io.ByteArrayOutputStream(); val buffer = ByteArray(8192); var size = input.read(buffer); while (size >= 0) { require(out.size() + size <= 8_000_000); out.write(buffer, 0, size); size = input.read(buffer) }; out.toByteArray() }
            require(bytes.size <= 8_000_000)
            val text = bytes.decodeToString()
            val incoming = br.com.alexandremarcondes.walletmanager.data.AccountMetadata.decode(text, wallet.walletId, if (network == BitcoinNetwork.TESTNET) "testnet" else "mainnet")
            br.com.alexandremarcondes.walletmanager.data.AccountMetadata.merge(accounts, incoming)
            pendingImport = text
            importSummary = "${incoming.size} incoming accounts · ${incoming.sumOf { it.workflow?.invoices?.size ?: 0 }} invoices. Existing indices will not decrease. Nothing is saved until confirmation."
            "Import preview ready."
        }.getOrElse { "Could not restore metadata. Check wallet, network, format and labels." }
    }

    if (pendingImport != null) AlertDialog(onDismissRequest = { pendingImport = null }, title = { Text("Review account metadata") }, text = { Text(importSummary) },
        confirmButton = { TextButton(onClick = { metadataMessage = runCatching { accounts = store.importMetadata(requireNotNull(pendingImport)); pendingImport = null; "Metadata restored. Receive indices never decrease." }.getOrElse { "Could not restore metadata. Reopen this screen." } }) { Text("Confirm metadata import") } },
        dismissButton = { TextButton(onClick = { pendingImport = null }) { Text("Cancel metadata import") } })

    fun save(items: List<WalletAccount>): Boolean {
        val ok = runCatching { store.save(accounts, items) }.getOrDefault(false)
        storageError = !ok
        if (ok) accounts = items
        return ok
    }

    if (loaded.isFailure) {
        Text("Account metadata could not be read. Creation is disabled to avoid reusing addresses.",
            color = MaterialTheme.colorScheme.error)
        return
    }

    if (network == BitcoinNetwork.TESTNET) {
        Text("Test network. Do not send mainnet bitcoin to these addresses.",
            color = MaterialTheme.colorScheme.error)
    }
    Button(onClick = { createMode = false }, enabled = nextAccountIndex(accounts) != null) {
        Text("New account")
    }
    TextButton(onClick = { createMode = true }) { Text("Restore existing account") }
    Text("This app works offline. Restore the original account and next receive index if used elsewhere. Use only one app to issue addresses for an account at a time.")
    if (storageError) Text("Could not save changes. Nothing new was issued. Reopen this screen before trying again.", color = MaterialTheme.colorScheme.error)

    TextButton(onClick = { exportFile.launch("walletmanager-${network.name.lowercase()}-metadata.json") }) { Text("Export account metadata") }
    TextButton(onClick = { importFile.launch(arrayOf("application/json", "text/plain")) }) { Text("Restore account metadata") }
    if (metadataMessage.isNotEmpty()) Text(metadataMessage)

    accounts.sortedBy(WalletAccount::index).forEach { account ->
        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(account.name, style = MaterialTheme.typography.titleMedium)
                Text("${network.label} · Native SegWit · Account #${account.index}")
                Button(onClick = { issueFor = account }, enabled = account.nextAddressIndex < Int.MAX_VALUE) {
                    Text("New receive address")
                }
                Button(onClick = { invoiceFor = account }) { Text("New invoice") }
                Text("Project: ${account.name} · Activity unknown offline")
                TextButton(onClick = {
                    runCatching { account.exportLabels(wallet, network) }.onSuccess { labels ->
                        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"; putExtra(Intent.EXTRA_TEXT, labels)
                        }, "Export labels (BIP329)"))
                    }.onFailure { metadataMessage = "Could not export labels." }
                }) { Text("Export labels (BIP329)") }
                account.workflow?.invoices?.forEach { invoice ->
                    Text("Invoice #${invoice.index} · ${invoice.label} · ${invoice.amountSats ?: "Any amount"} sats · ${invoice.state} · Payment unknown")
                    TextButton(onClick = { shownAddress = invoice.uri(wallet.receiveAddress(network, account.index, invoice.index)) }) { Text("Invoice QR") }
                    if (invoice.state == "open") listOf("Cancel invoice" to "cancelled", "Expire invoice" to "expired", "Archive invoice" to "archived").forEach { (title, state) -> TextButton(onClick = {
                        val changed = account.copy(workflow = account.workflow.copy(invoices = account.workflow.invoices.map {
                            if (it.index == invoice.index) it.copy(state = state) else it
                        }))
                        save(accounts.map { if (it.index == account.index) changed else it })
                    }) { Text(title) } }
                }
                if (account.workflow != null) ProjectPayments(wallet,network,account)
                var descriptors by remember { mutableStateOf<List<String>?>(null) }
                TextButton(onClick = { descriptors = br.com.alexandremarcondes.walletmanager.bitcoin.WatchDescriptor.export(wallet, network, account.index) }) { Text("Public account descriptors") }
                descriptors?.let { values ->
                    Text("Sharing these exposes account addresses and history. Import receive and change in Watch-only / Travel.")
                    values.forEach { value -> SelectionContainer { Text(value) } }
                }
                TextButton(onClick = { recoveryFor = account }) { Text("Recovery card") }
                var showAll by remember(account.index) { mutableStateOf(false) }
                if (account.recent.size > 3) TextButton(onClick = { showAll = !showAll }) { Text(if (showAll) "Show recent addresses" else "Show all address labels") }
                (if (showAll) account.recent else account.recent.takeLast(3)).asReversed().forEach { record ->
                    TextButton(onClick = {
                        shownAddress = wallet.receiveAddress(network, account.index, record.index)
                    }) { Text("#${record.index}  ${record.label.ifBlank { "Receive address" }}") }
                }
            }
        }
    }

    createMode?.let { restore ->
        AccountDialog(wallet, network, accounts, restore, onDismiss = { createMode = null }) { account ->
            if (save(accounts + account)) createMode = null
        }
    }

    invoiceFor?.let { account ->
        var label by remember { mutableStateOf("") }
        var amount by remember { mutableStateOf("") }
        var error by remember { mutableStateOf("") }
        AlertDialog(onDismissRequest = { invoiceFor = null }, title = { Text("New invoice · ${account.name}") }, text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("One address per invoice. Use one issuing app per account. Payment remains unknown offline; preserve metadata for recovery across unused addresses.")
                OutlinedTextField(label, { label = it.limitLabelInput() }, label = { Text("Invoice label") })
                OutlinedTextField(amount, { amount = it.take(16) }, label = { Text("Amount in satoshis (optional)") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
            }
        }, confirmButton = { TextButton(onClick = {
            runCatching {
                val (changed, address) = account.invoice(wallet, network, label, amount)
                check(save(accounts.map { if (it.index == account.index) changed else it })) { "Could not save invoice." }
                invoiceFor = null; shownAddress = changed.workflow!!.invoices.last().uri(address)
            }.onFailure { error = it.message ?: "Could not create invoice." }
        }) { Text("Create invoice") } }, dismissButton = { TextButton(onClick = { invoiceFor = null }) { Text("Cancel") } })
    }

    issueFor?.let { account ->
        var label by remember { mutableStateOf("") }
        var error by remember { mutableStateOf(false) }
        AlertDialog(
            onDismissRequest = { issueFor = null },
            title = { Text("New address · ${account.name}") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("This is an address for receiving, not a new account.")
                    if (account.nextAddressIndex >= 20) {
                        Text("Some wallets stop discovery after 20 unused addresses in a row. Check previous payments before issuing more. The recovery card records your next index.")
                    }
                    OutlinedTextField(label, { label = it.limitLabelInput() }, label = { Text("Label (optional)") }, singleLine = true)
                    if (error || storageError) Text("Could not issue the address.", color = MaterialTheme.colorScheme.error)
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val issued = runCatching { account.issue(wallet, network, label) }.getOrNull()
                    if (issued == null) {
                        error = true
                    } else if (save(accounts.map { if (it.index == account.index) issued.first else it })) {
                        issueFor = null
                        shownAddress = issued.second
                    }
                }) { Text("Generate address") }
            },
            dismissButton = { TextButton(onClick = { issueFor = null }) { Text("Cancel") } },
        )
    }

    shownAddress?.let { address ->
        if (showQr) {
            AlertDialog(
                onDismissRequest = { showQr = false },
                title = { Text("Receive QR · ${network.label}") },
                text = { ReceiveQrView(address) },
                confirmButton = { TextButton(onClick = { showQr = false }) { Text("Back to address") } },
            )
        } else {
            AlertDialog(
                onDismissRequest = { shownAddress = null },
                title = { Text("Receive address · ${network.label}") },
                text = { SelectionContainer { Text(address) } },
                confirmButton = { TextButton(onClick = { showQr = true }) { Text("Show QR") } },
                dismissButton = { TextButton(onClick = { shownAddress = null }) { Text("Done") } },
            )
        }
    }

    recoveryFor?.let { account ->
        RecoveryDialog(wallet, network, account, usesPassphrase) { recoveryFor = null }
    }
}

@Composable
private fun AccountDialog(
    wallet: Bip32,
    network: BitcoinNetwork,
    accounts: List<WalletAccount>,
    restore: Boolean,
    onDismiss: () -> Unit,
    onSave: (WalletAccount) -> Unit,
) {
    var allowExtraAccount by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf("") }
    var index by remember { mutableStateOf("") }
    var nextAddress by remember { mutableStateOf("") }
    var reference by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    val accountIndex = if (restore) index.toIntOrNull() else nextAccountIndex(accounts)

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (restore) "Restore account · ${network.label}" else "New account · ${network.label}") },
        text = {
            Column(Modifier.heightIn(max = 440.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (!restore) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        listOf("Personal", "Work", "Savings").forEach { template ->
                            FilterChip(selected = name == template, onClick = { name = template }, label = { Text(template) })
                        }
                    }
                }
                OutlinedTextField(name, { name = it.limitLabelInput() }, label = { Text("Account name") }, singleLine = true)
                Text("Native SegWit (BIP84). Uses the same recovery phrase.")
                if (!restore && (accountIndex ?: 0) > 0) {
                    Text("Some wallets stop discovery at the first unused account. Keep the recovery card to restore this account by index.")
                }
                if (!restore && accounts.isNotEmpty()) {
                    Text("Activity unknown offline. Reuse an existing account when possible; another wallet may stop at an unused account.")
                    Row { androidx.compose.material3.Checkbox(checked = allowExtraAccount, onCheckedChange = { allowExtraAccount = it }); Text("Create another account despite unknown activity") }
                }
                if (restore) {
                    OutlinedTextField(index, { index = it.filter(Char::isDigit).take(10) }, label = { Text("Account index") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                    OutlinedTextField(nextAddress, { nextAddress = it.filter(Char::isDigit).take(10) },
                        label = { Text("Next receive index") }, supportingText = { Text("Use the highest previously issued index plus one; 0 only if none were issued.") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                    OutlinedTextField(reference, { reference = it.take(100) },
                        label = { Text("First receive address (optional check)") }, singleLine = true)
                }
                if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
            }
        },
        confirmButton = {
            TextButton(
                enabled = name.cleanLabel().isNotBlank() && (restore || accounts.isEmpty() || allowExtraAccount),
                onClick = {
                    val next = if (restore) nextAddress.toIntOrNull() else 0
                    error = when {
                        accountIndex == null || next == null -> "Enter valid account and receive indices."
                        accounts.any { it.index == accountIndex } -> "This account index is already saved."
                        reference.isNotBlank() && !runCatching {
                            matchesReferenceAddress(wallet.receiveAddress(network, accountIndex, 0), reference)
                        }.getOrDefault(false) -> "The reference address does not match. Check the index, network and passphrase."
                        else -> ""
                    }
                    if (error.isEmpty() && accountIndex != null && next != null) {
                        onSave(WalletAccount(accountIndex, name.cleanLabel(), next))
                    }
                },
            ) { Text(if (restore) "Restore account" else "Create account") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@Composable
private fun RecoveryDialog(
    wallet: Bip32,
    network: BitcoinNetwork,
    account: WalletAccount,
    usesPassphrase: Boolean,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val card = remember { recoveryCard(wallet, network, account, usesPassphrase) }
    val expected = remember { wallet.receiveAddress(network, account.index, 0) }
    var showCheck by remember { mutableStateOf(false) }
    var candidate by remember { mutableStateOf("") }
    var checked by remember { mutableStateOf<Boolean?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Recovery card") },
        text = {
            Column(Modifier.heightIn(max = 440.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SelectionContainer { Text(card) }
                TextButton(onClick = {
                    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"; putExtra(Intent.EXTRA_TEXT, card)
                    }, "Save recovery card"))
                }) { Text("Export recovery card") }
                TextButton(onClick = { showCheck = !showCheck }) {
                    Text(if (showCheck) "Hide recovery check" else "Check recovery")
                }
                if (showCheck) {
                    Text("Use a trusted wallet or signing device with the same network and account path. Enter its first receive address, not your recovery words. A match checks derivation, not spending or a full backup.")
                    OutlinedTextField(candidate, { candidate = it.take(100); checked = null },
                        label = { Text("Address from the other wallet") }, singleLine = true)
                    TextButton(enabled = candidate.isNotBlank(),
                        onClick = { checked = matchesReferenceAddress(expected, candidate) }) { Text("Compare address") }
                    checked?.let { match ->
                        Text(if (match) "Reference address matches." else "Does not match. Check wallet, passphrase, network and path.",
                            color = if (match) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
    )
}

@Composable
internal fun ReceiveQrView(address: String) {
    val matrix = remember(address) { receiveQr(address) }
    Canvas(Modifier.size(224.dp).background(Color.White)
        .semantics { contentDescription = "Public receive address QR code" }) {
        val cell = kotlin.math.floor(minOf(size.width / matrix.width, size.height / matrix.height))
        val left = kotlin.math.floor((size.width - matrix.width * cell) / 2)
        val top = kotlin.math.floor((size.height - matrix.height * cell) / 2)
        for (x in 0 until matrix.width) for (y in 0 until matrix.height) {
            if (matrix[x, y]) {
                drawRect(Color.Black, Offset(left + cell * x, top + cell * y), Size(cell, cell))
            }
        }
    }
}
