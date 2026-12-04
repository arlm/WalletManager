import SwiftUI
import WalletCore

struct RootKeysView: View {
    let store: WalletStore
    let showQR: (QRPayload) -> Void
    let enterMnemonic: () -> Void
    @State private var testnet = false
    @State private var showLegacyWarning = false
    @State private var legacyRoot: String?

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
                            keyRow("Public Key", value: root.extended(privateKey: false, testnet: testnet), privateKey: false)
                        }
                    } else {
                        Section("24 Words Required") {
                            Label("Root keys in Android compatibility mode need a 24-word mnemonic. Your imported mnemonic is valid.", systemImage: "info.circle")
                        }
                    }
                    Section("Standard BIP39") {
                        Text("Uses the original recovery words and optional passphrase. New accounts use Native SegWit (BIP84). Public keys expose wallet relationships.")
                    }
                    if mnemonic.entropy.count == 32 {
                        Section("Legacy WalletManager recovery") {
                            Text("Previous versions used 24-word entropy directly and ignored passphrases. Only use this for existing legacy funds. This is a different wallet.")
                            Button("Review legacy recovery") { showLegacyWarning = true }
                        }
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
        .alert("Reveal legacy private root?", isPresented: $showLegacyWarning) {
            Button("Reveal legacy key", role: .destructive) {
                if let mnemonic = store.mnemonic { legacyRoot = (try? RootKeys(androidMnemonic: mnemonic))?.extended(privateKey: true, testnet: testnet) }
            }
            Button("Cancel", role: .cancel) { }
        } message: { Text("Anyone who sees this root can spend legacy funds. It ignores the BIP39 passphrase. Do not share it.") }
        .sheet(isPresented: Binding(get: { legacyRoot != nil }, set: { if !$0 { legacyRoot = nil } })) {
            NavigationStack { Form { Text(legacyRoot ?? "") }.navigationTitle("Legacy private root")
                .toolbar { Button("Hide key") { legacyRoot = nil } } }
        }
        .onChange(of: testnet) { _, _ in legacyRoot = nil }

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
