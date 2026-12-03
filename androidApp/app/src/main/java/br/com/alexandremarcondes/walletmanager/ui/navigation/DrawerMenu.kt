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
    DrawerMenuSeparator("Advanced"),
    DrawerMenu(Icons.Default.AccountTree, "Derivation and legacy recovery", MainRoute.BIP32.name),
)
