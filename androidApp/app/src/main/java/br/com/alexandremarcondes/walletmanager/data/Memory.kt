package br.com.alexandremarcondes.walletmanager.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

class Memory {
    var bip39: Bip39Data by mutableStateOf(Bip39Data())
        private set

    fun unlock(session: Bip39Data) {
        bip39.clear()
        bip39 = session
    }

    fun lock() = unlock(Bip39Data())
}
