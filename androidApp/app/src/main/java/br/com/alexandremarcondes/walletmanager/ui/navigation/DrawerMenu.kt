package br.com.alexandremarcondes.walletmanager.ui.navigation

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.AccountTree
import androidx.compose.material.icons.filled.Password
import androidx.compose.ui.graphics.vector.ImageVector

data class DrawerMenu(val icon: ImageVector, override val title: String, val route: String) : DrawerMenuItem
data class DrawerMenuSeparator(override val title: String) : DrawerMenuItem
interface  DrawerMenuItem {
    val title: String
}

val menus = arrayOf(
    DrawerMenu(Icons.Default.AccountBalanceWallet, "Bitcoin accounts", MainRoute.BIP84.name),
    DrawerMenu(Icons.Default.Password, "Open / close wallet", MainRoute.MnemonicInput.name),
    DrawerMenu(Icons.Default.Password, "Scan QR-Code", MainRoute.ScanQRCode.name),
    DrawerMenu(Icons.Default.AccountTree, "Derived wallets", MainRoute.GuidedBIP85.name),
    DrawerMenuSeparator("Advanced"),
    DrawerMenu(Icons.Default.AccountTree, "Derivation and legacy recovery", MainRoute.BIP32.name),
    DrawerMenu(Icons.Default.AccountTree, "Legacy accounts (BIP44)", MainRoute.BIP44.name),
    DrawerMenu(Icons.Default.AccountTree, "Native SegWit batches (BIP84)", MainRoute.AdvancedBIP84.name),
    DrawerMenu(Icons.Default.AccountTree, "Nested SegWit (BIP49)", MainRoute.BIP49.name),
    DrawerMenu(Icons.Default.AccountTree, "SegWit inspection", MainRoute.BIP141.name),
    DrawerMenu(Icons.Default.AccountTree, "Derived wallet (BIP85)", MainRoute.BIP85.name),
    DrawerMenu(Icons.Default.Password, "SeedQR Creation", MainRoute.SeedQRCreation.name),
)
