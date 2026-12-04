package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DrawerState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork
import br.com.alexandremarcondes.walletmanager.data.Bip39Data
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar

@Composable
fun BIP32Screen(drawerState: DrawerState, data: Bip39Data) {
    var network by remember { mutableStateOf(BitcoinNetwork.MAINNET) }
    var warning by remember(data, network) { mutableStateOf(false) }
    var legacyRoot by remember(data, network) { mutableStateOf<String?>(null) }

    Scaffold(topBar = { AppBar(drawerState, "Advanced keys", data.isValid) }) { insets ->
        Column(
            Modifier.padding(insets).verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val wallet = data.wallet
            if (wallet == null) {
                Text("Open a wallet to see its derivation details.")
            } else {
                NetworkChoices(network) { network = it }
                Text("BIP32 root fingerprint: ${wallet.fingerprint}")
                Text("The root public key can link wallet activity. Do not post it publicly.")
                SelectionContainer { Text(wallet.rootPublicKey(network)) }
                if (data.hasLegacyRoot) {
                    Text("Recover a legacy WalletManager key", style = MaterialTheme.typography.titleMedium)
                    Text("Only for funds already tied to the previous app. Its 24-word derivation used raw entropy, ignored passphrases and is not BIP39. It is not used for new accounts.")
                    Button(onClick = { warning = true }) { Text("Review legacy recovery") }
                }
            }
        }
        if (warning) {
            AlertDialog(
                onDismissRequest = { warning = false },
                title = { Text("Reveal legacy private root?") },
                text = { Text("Anyone who sees this key can spend funds from that old wallet. Do not copy it or share it. This key is for ${network.label}.") },
                confirmButton = {
                    TextButton(onClick = { warning = false; legacyRoot = data.legacyPrivateRoot(network) }) {
                        Text("Reveal legacy key")
                    }
                },
                dismissButton = { TextButton(onClick = { warning = false }) { Text("Cancel") } },
            )
        }
        legacyRoot?.let { secret ->
            AlertDialog(
                onDismissRequest = { legacyRoot = null },
                title = { Text("Legacy private root") },
                text = { Text(secret) },
                confirmButton = { TextButton(onClick = { legacyRoot = null }) { Text("Hide key") } },
            )
        }
    }
}
