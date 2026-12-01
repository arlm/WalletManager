package br.com.alexandremarcondes.walletmanager.ui.components.qrcode

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.TextButton
import androidx.compose.material3.Text
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Card
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import br.com.alexandremarcondes.walletmanager.ui.theme.ApplicationTheme
import br.com.alexandremarcondes.walletmanager.ui.theme.LightAndDarkPhonePreview

@Composable
fun QrCodeDialog(
    data: String,
    modifier: Modifier = Modifier,
    visible: Boolean = false,
    dialogSize: Dp = 400.dp,
    cornerSize: Dp = 16.dp,
    qrCodeSize: Dp = 280.dp,
    dotShape: DotShape = DotShape.Circle,
    background: Color = Color.White,
    foreground: Color = Color.Black,
    title: String = "Wallet QR code",
    onDismiss: () -> Unit,
) {
    if (visible) {
        Dialog(onDismissRequest = { onDismiss() }) {
            Card(
                modifier = modifier
                    .widthIn(max = dialogSize)
                    .fillMaxWidth(),
                shape = MaterialTheme.shapes.extraLarge
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(cornerSize),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(title, style = MaterialTheme.typography.titleMedium)
                    QrCodeView(
                        data,
                        modifier = Modifier.widthIn(max = qrCodeSize).fillMaxWidth().aspectRatio(1f),
                        colors = QrCodeColors(
                            background = background,
                            foreground = foreground
                        ),
                        dotShape = dotShape
                    )
                    TextButton(onClick = onDismiss) { Text("Close") }
                }
            }
        }
    }
}

@LightAndDarkPhonePreview
@Composable
fun PreviewDialog_Visible() {
    ApplicationTheme {
        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            QrCodeDialog(
                data = "xprv9s21ZrQH143K3QTDL4LXw2F7HEK3wJUD2nW2nRk4stbPy6cq3jPPqjiChkVvvNKmPGJxWUtg6LnF5kejMRNNU3TGtRBeJgk33yuGBxrMPHi",
                visible = true
            ) { }
        }
    }
}

@LightAndDarkPhonePreview
@Composable
fun PreviewDialog_NonVisible() {
    ApplicationTheme {
        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            QrCodeDialog(
                data = "xprv9s21ZrQH143K3QTDL4LXw2F7HEK3wJUD2nW2nRk4stbPy6cq3jPPqjiChkVvvNKmPGJxWUtg6LnF5kejMRNNU3TGtRBeJgk33yuGBxrMPHi",
                visible = false
            ) { }
        }
    }
}
