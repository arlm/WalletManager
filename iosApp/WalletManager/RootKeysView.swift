import SwiftUI

struct RootKeysView: View {
    let store: WalletStore
    let showQR: (QRPayload) -> Void
    let enterMnemonic: () -> Void
    @State private var testnet = false

    var body: some View {
        Group {
            if let mnemonic = store.mnemonic {
                Form {
                    Section {
                        WalletStatus(imported: true, count: mnemonic.words.count)
                        Picker("Network", selection: $testnet) {
                            Text("Mainnet").tag(false)
                            Text("Testnet").tag(true)
                        }.pickerStyle(.segmented).accessibilityIdentifier("networkPicker")
                    }
                    if let root = store.root {
                        Section("HD Wallet Root Key") {
                            keyRow("Private Key", value: root.extended(privateKey: true, testnet: testnet), privateKey: true)
                            keyRow("Public Key", value: root.extended(privateKey: false, testnet: testnet), privateKey: false)
                        }
                    } else {
                        Section("24 Words Required") {
                            Label("Root keys in Android compatibility mode need a 24-word mnemonic. Your imported mnemonic is valid.", systemImage: "info.circle")
                        }
                    }
                    Section {
                        Label("Android Compatibility", systemImage: "info.circle").font(.headline)
                        Text("These root keys use mnemonic entropy directly. They are not standard BIP39 wallet recovery keys.")
                            .foregroundStyle(.secondary)
                    }
                    Section("Accounts and Batch Generation") {
                        Text("Account paths and batch generation are not available yet.").foregroundStyle(.secondary)
                    }
                }.formStyle(.grouped)
            } else {
                ContentUnavailableView {
                    Label("No Wallet Imported", systemImage: "key.horizontal")
                } description: {
                    Text("Enter your recovery words to inspect the wallet’s private and public root keys.")
                } actions: {
                    Button("Enter Mnemonic") { enterMnemonic() }.walletAction(prominent: true)
                }
            }
        }
        .navigationTitle("HD Wallet")
    }
    private func keyRow(_ title: String, value: String, privateKey: Bool) -> some View {
        DisclosureGroup {
            Text(value).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                .accessibilityIdentifier(privateKey ? "privateRootKey" : "publicRootKey")
            Button("Show QR Code", systemImage: "qrcode") {
                showQR(QRPayload(title: title, value: value, privateKey: privateKey))
            }.accessibilityLabel("Show \(title) QR Code")
        } label: { Label(title, systemImage: privateKey ? "key.fill" : "key") }
    }
}
