package br.com.alexandremarcondes.walletmanager.ui.screens

import androidx.compose.material3.DrawerState
import androidx.compose.runtime.Composable

@Composable
fun BIP141Screen(drawerState: DrawerState) {
    DerivationScreen(drawerState, 141)
}
