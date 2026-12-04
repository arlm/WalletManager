package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.DrawerState
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import br.com.alexandremarcondes.walletmanager.MainApp
import br.com.alexandremarcondes.walletmanager.bitcoin.Bip39
import br.com.alexandremarcondes.walletmanager.data.Bip39Data
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar
import br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
import br.com.alexandremarcondes.walletmanager.wordlists.portugueseWordlist
import br.com.alexandremarcondes.walletmanager.wordlists.spanishWordlist
import java.util.Locale

@Composable
fun MnemonicInputScreen(drawerState: DrawerState, onOpenAccounts: () -> Unit) {
    val memory = MainApp.memory
    val session = memory.bip39
    var phrase by remember { mutableStateOf("") }
    var passphrase by remember { mutableStateOf("") }
    var language by remember { mutableStateOf(0) }
    var reveal by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf(false) }
    val words = remember(phrase) {
        phrase.lowercase(Locale.ROOT).split(Regex("[\\p{Z}\\s]+")).filter(String::isNotEmpty).toTypedArray()
    }
    val dictionary = when (language) {
        1 -> portugueseWordlist
        2 -> spanishWordlist
        else -> englishWordlist
    }

    Scaffold(topBar = { AppBar(drawerState, "Wallet access", session.isValid) }) { insets ->
        Column(
            Modifier.padding(insets).verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (session.isValid) {
                Text("Wallet is open", style = MaterialTheme.typography.titleLarge)
                Text("Fingerprint: ${session.wallet?.fingerprint}")
                Button(onClick = onOpenAccounts) { Text("Open accounts") }
                TextButton(onClick = { memory.lock() }) { Text("Close wallet") }
            } else {
                Text("Import a BIP39 recovery phrase", style = MaterialTheme.typography.titleLarge)
                Text("Enter the words in order, including repeated words. Never share them or their passphrase.")
                Text("Previous WalletManager versions used a different derivation. Recover those keys explicitly in Advanced; the same words can produce a different wallet.")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("English", "Português", "Español").forEachIndexed { index, name ->
                        FilterChip(
                            selected = language == index,
                            onClick = { language = index; error = false },
                            label = { Text(name) },
                        )
                    }
                }
                OutlinedTextField(
                    value = phrase,
                    onValueChange = { phrase = it; error = false },
                    modifier = Modifier.fillMaxWidth(),
                    label = { Text("Recovery words") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
                    visualTransformation = if (reveal) VisualTransformation.None else PasswordVisualTransformation(),
                    supportingText = { Text("${words.size} words") },
                    minLines = 2,
                    isError = error,
                )
                TextButton(onClick = { reveal = !reveal }) { Text(if (reveal) "Hide words" else "Show words") }
                OutlinedTextField(
                    value = passphrase,
                    onValueChange = { passphrase = it; error = false },
                    label = { Text("BIP39 passphrase (if used)") },
                    supportingText = { Text("Leave blank if none. A different passphrase opens a different wallet.") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
                    visualTransformation = PasswordVisualTransformation(),
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                if (error) {
                    Text("Could not open this wallet. Check the words, order and language.",
                        color = MaterialTheme.colorScheme.error)
                }
                Button(
                    enabled = words.size in listOf(12, 15, 18, 21, 24),
                    onClick = {
                        try {
                            memory.unlock(Bip39Data(Bip39(words, dictionary, passphrase)))
                            phrase = ""
                            passphrase = ""
                            reveal = false
                            onOpenAccounts()
                        } catch (_: IllegalArgumentException) {
                            error = true
                        }
                    },
                ) { Text("Open wallet") }
            }
        }
    }
}
