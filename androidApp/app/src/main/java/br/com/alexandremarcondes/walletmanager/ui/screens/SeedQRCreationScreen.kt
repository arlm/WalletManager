package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import br.com.alexandremarcondes.walletmanager.MainApp
import br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import com.google.zxing.qrcode.encoder.ByteMatrix
import com.google.zxing.qrcode.encoder.Encoder
import com.google.zxing.qrcode.encoder.SeedQrByteEncoder

@Composable
fun SeedQRCreationScreen(drawerState: DrawerState) {
    val wallet = MainApp.memory.bip39
    var compact by remember { mutableStateOf(false) }
    var matrix by remember { mutableStateOf<ByteMatrix?>(null) }
    var error by remember { mutableStateOf("") }
    LaunchedEffect(compact, wallet) { matrix = null; error = "" }
    if (matrix != null) {
        Dialog(onDismissRequest = { matrix = null }) {
            Card {
                Column(Modifier.padding(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text(if (compact) "CompactSeedQR" else "Standard SeedQR", style = MaterialTheme.typography.titleLarge)
                    Text("Recovery secret — keep private. Anyone who scans this code can recover your mnemonic.")
                    val code = matrix!!
                    Canvas(Modifier.fillMaxWidth().aspectRatio(1f).background(Color.White)
                        .semantics { contentDescription = "Recovery SeedQR code" }) {
                        // Snap modules to whole pixels: fractional edges can leave seams that
                        // split finder-pattern runs in camera/QR decoders.
                        val cell = (size.width / (code.width + 8)).toInt().coerceAtLeast(1).toFloat()
                        val origin = ((size.width - code.width * cell) / 2).toInt().toFloat()
                        for (x in 0 until code.width) for (y in 0 until code.height) {
                            if (code.get(x, y) == 1.toByte()) drawRect(Color.Black,
                                Offset(origin + x * cell, origin + y * cell), Size(cell, cell))
                        }
                    }
                    TextButton(onClick = { matrix = null }) { Text("Close") }
                }
            }
        }
    }
    Scaffold(topBar = { AppBar(drawerState, "SeedQR Creation", wallet.isValid) }) { padding ->
        Column(Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            if (!wallet.isValid) {
                Text("Import a valid mnemonic first.")
            } else {
                Text("Recovery backup", style = MaterialTheme.typography.headlineSmall)
                Text("A SeedQR contains your recovery secret. Anyone who scans it can recover the mnemonic.")
                Text("English 12- or 24-word mnemonics. The BIP39 passphrase is never included.")
                Text("SeedQR format", style = MaterialTheme.typography.titleMedium)
                FilterChip(!compact, { compact = false }, label = { Text("Standard SeedQR · numeric indices") })
                FilterChip(compact, { compact = true }, label = { Text("CompactSeedQR · raw entropy bytes") })
                if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
                Button(onClick = {
                    error = ""
                    try {
                        matrix = if (compact) {
                            val entropy = MnemonicQR.compact(wallet)
                            try { SeedQrByteEncoder.encode(entropy) } finally { entropy.fill(0) }
                        } else Encoder.encode(MnemonicQR.standard(wallet), ErrorCorrectionLevel.L).matrix
                    } catch (failure: IllegalArgumentException) {
                        error = failure.message ?: "Unable to create SeedQR."
                    }
                }) { Text("Show SeedQR") }
            }
        }
    }
}
