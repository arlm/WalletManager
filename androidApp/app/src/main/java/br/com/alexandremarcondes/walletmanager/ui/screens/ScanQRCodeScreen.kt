package br.com.alexandremarcondes.walletmanager.ui.screens

import android.Manifest
import android.content.Intent
import androidx.core.net.toUri
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import br.com.alexandremarcondes.walletmanager.MainApp
import br.com.alexandremarcondes.walletmanager.bitcoin.MnemonicQR
import br.com.alexandremarcondes.walletmanager.bitcoin.ScannedMnemonic
import br.com.alexandremarcondes.walletmanager.ui.components.qrcode.MnemonicQrPayload
import br.com.alexandremarcondes.walletmanager.ui.components.qrcode.MnemonicCamera
import br.com.alexandremarcondes.walletmanager.ui.components.qrcode.MnemonicQrDecoder
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppBar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun ScanQRCodeScreen(drawerState: DrawerState, onImported: () -> Unit = {}) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var scanning by remember { mutableStateOf(false) }
    var cameraReady by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }
    var passphrase by remember { mutableStateOf("") }
    var candidate by remember { mutableStateOf<ScannedMnemonic?>(null) }
    val accept: (MnemonicQrPayload) -> Unit = { payload ->
        scanning = false
        candidate = null
        try { candidate = payload.mnemonic(); message = "" }
        catch (error: IllegalArgumentException) { message = error.message ?: "Invalid mnemonic QR code." }
    }
    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        cameraReady = false
        scanning = granted
        if (!granted) message = "Camera permission was denied. Allow it in Settings or choose a QR image."
    }
    val imagePicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            busy = true
            scope.launch {
                try { accept(withContext(Dispatchers.IO) { MnemonicQrDecoder.image(context.contentResolver, uri) }) }
                catch (_: Exception) { message = "No readable mnemonic QR found. Choose a clear image containing mnemonic text, Standard SeedQR or CompactSeedQR." }
                finally { busy = false }
            }
        }
    }
    val lifecycle = LocalLifecycleOwner.current
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) { scanning = false; cameraReady = false }
        }
        lifecycle.lifecycle.addObserver(observer)
        onDispose { lifecycle.lifecycle.removeObserver(observer) }
    }
    if (scanning) {
        BackHandler { scanning = false; cameraReady = false }
        Box(Modifier.fillMaxSize().background(Color.Black)) {
            MnemonicCamera(Modifier.fillMaxSize(), onResult = accept, onError = {
                scanning = false; message = "Camera unavailable. Try again or choose a QR image."
            }, onReady = { cameraReady = true })
            RecoveryViewfinder(Modifier.fillMaxSize())
            Column(Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(24.dp)
                .background(Color.Black.copy(alpha = 0.75f)).padding(16.dp)) {
                Text("Scan recovery QR", color = Color.White, style = MaterialTheme.typography.titleLarge)
                Text("Align one QR code inside the guides", color = Color.White)
            }
            Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(24.dp)
                .background(Color.Black.copy(alpha = 0.75f)).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(if (cameraReady) "Camera ready. Point it at a recovery QR code." else "Starting camera…", color = Color.White)
                Button(onClick = { scanning = false; cameraReady = false }) { Text("Stop camera") }
            }
        }
        return
    }
    Scaffold(topBar = { AppBar(drawerState, "Scan QR-Code", MainApp.memory.bip39.isValid) }) { padding ->
        Column(Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text("Import recovery words", style = MaterialTheme.typography.headlineSmall)
            Text("Scan mnemonic text, Standard SeedQR or CompactSeedQR. Codes are processed on this device. Review before importing.")
            if (MainApp.memory.bip39.isValid) {
                Text("A wallet is already imported. Scanning cannot replace it.")
            } else {
                Button(onClick = { message = ""; cameraPermission.launch(Manifest.permission.CAMERA) }, enabled = !busy && candidate == null) { Text("Start camera") }
                OutlinedButton(onClick = { scanning = false; candidate = null; imagePicker.launch("image/*") }, enabled = !busy) { Text("Choose QR image") }
                if (busy) CircularProgressIndicator()
                if (message.isNotEmpty()) {
                    Text(message, color = MaterialTheme.colorScheme.error, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                    TextButton(onClick = { context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, "package:${context.packageName}".toUri())) }) { Text("Open app settings") }
                }
                candidate?.let { scanned ->
                    MnemonicQrReview(scanned, passphrase = passphrase, onPassphraseChange = { passphrase = it }, onCancel = { candidate = null; passphrase = "" }, onImport = {
                        if (!MainApp.memory.bip39.isValid) {
                            val dictionary = when (scanned.language) {
                                "Português" -> br.com.alexandremarcondes.walletmanager.wordlists.portugueseWordlist
                                "Español" -> br.com.alexandremarcondes.walletmanager.wordlists.spanishWordlist
                                else -> br.com.alexandremarcondes.walletmanager.wordlists.englishWordlist
                            }
                            val session = if (passphrase.isEmpty()) scanned.data else br.com.alexandremarcondes.walletmanager.data.Bip39Data(
                                br.com.alexandremarcondes.walletmanager.bitcoin.Bip39(scanned.data.wordlist, dictionary, passphrase))
                            if (session !== scanned.data) scanned.data.clear()
                            MainApp.memory.unlock(session)
                            passphrase = ""
                            candidate = null
                            onImported()
                        }
                    })
                }
            }
        }
    }
}

@Composable
fun MnemonicQrReview(candidate: ScannedMnemonic, passphrase: String = "", onPassphraseChange: (String) -> Unit = {}, onCancel: () -> Unit, onImport: () -> Unit) {
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Valid mnemonic", style = MaterialTheme.typography.titleLarge)
            Text("${candidate.data.wordlist.size} words • ${candidate.language} • checksum verified")

            OutlinedTextField(passphrase, onPassphraseChange, label = { Text("BIP39 passphrase (if used)") },
                visualTransformation = androidx.compose.ui.text.input.PasswordVisualTransformation(), singleLine = true)
            Text("The QR does not include a BIP39 passphrase. Leave blank only if none was used.")
            Text("Import only if you trust the source of this QR code.")
            Button(onClick = onImport) { Text("Import mnemonic") }
            TextButton(onClick = onCancel) { Text("Cancel") }
        }
    }
}


@Composable
private fun RecoveryViewfinder(modifier: Modifier = Modifier) {
    Canvas(modifier.semantics { contentDescription = "QR viewfinder guides" }) {
        val side = minOf(size.width * 0.78f, size.height * 0.48f)
        val left = (size.width - side) / 2
        val top = (size.height - side) / 2
        val shade = Color.Black.copy(alpha = 0.5f)
        drawRect(shade, size = Size(size.width, top))
        drawRect(shade, Offset(0f, top + side), Size(size.width, top))
        drawRect(shade, Offset(0f, top), Size(left, side))
        drawRect(shade, Offset(left + side, top), Size(left, side))
        drawRect(Color.White.copy(alpha = 0.45f), Offset(left, top), Size(side, side), style = Stroke(1.dp.toPx()))
        val arm = side * 0.12f
        for (x in listOf(left, left + side)) for (y in listOf(top, top + side)) {
            drawLine(Color.White, Offset(x, y), Offset(x + if (x == left) arm else -arm, y), 4.dp.toPx())
            drawLine(Color.White, Offset(x, y), Offset(x, y + if (y == top) arm else -arm), 4.dp.toPx())
        }
    }
}
