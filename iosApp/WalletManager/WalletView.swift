import SwiftUI
import WalletCore

// System navigation provides Liquid Glass bars and an adaptive sidebar on iPad.
enum WalletRoute: String, CaseIterable, Identifiable {
    case derivedWallets, bitcoinAccounts, mnemonic, root, scan, seedQR, child, accounts, segwit, nativeSegwit, nestedSegwit
    var id: String { rawValue }
    var title: String {
        switch self {
        case .derivedWallets: "Derived wallets"
        case .bitcoinAccounts: "Bitcoin accounts"
        case .mnemonic: "Enter Mnemonic"
        case .root: "HD Wallet"
        case .scan: "Scan QR-Code"
        case .seedQR: "SeedQR Creation"
        case .child: "Derived wallet (BIP85)"
        case .accounts: "Accounts (BIP44)"
        case .segwit: "SegWit Keys (BIP141)"
        case .nativeSegwit: "P2WPKH Accounts (BIP84)"
        case .nestedSegwit: "Nested SegWit (BIP49)"
        }
    }
    var symbol: String {
        switch self {
        case .derivedWallets: "key.horizontal"
        case .bitcoinAccounts: "wallet.bifold"
        case .mnemonic: "text.word.spacing"
        case .root: "point.3.connected.trianglepath.dotted"
        case .scan: "qrcode.viewfinder"
        case .seedQR: "qrcode"
        case .child: "key.horizontal"
        case .accounts, .nativeSegwit, .nestedSegwit: "wallet.bifold"
        case .segwit: "shield.lefthalf.filled"
        }
    }
}

struct WalletView: View {
    @State private var store = WalletStore()
    @State private var selection: WalletRoute?
    @State private var qr: QRPayload?
    @State private var confirmClear = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    WalletStatus(imported: store.mnemonic != nil, count: store.words.count)
                }
                Section("Input") { route(.mnemonic); route(.scan) }
                Section("Accounts") { route(.bitcoinAccounts); route(.derivedWallets) }
                Section("Advanced") { route(.root); route(.seedQR); route(.child); route(.accounts) }
                Section("Segregated Witness") { route(.segwit); route(.nativeSegwit); route(.nestedSegwit) }
                Section {
                    Label("Secrets stay in memory. Account metadata is saved locally.", systemImage: "internaldrive")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("WalletManager")
            .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 400)
            .toolbar {
                if store.mnemonic != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Clear Wallet", systemImage: "trash", role: .destructive) { confirmClear = true }
                    }
                }
            }
        } detail: {
            NavigationStack {
                switch selection {
                case .mnemonic: MnemonicView(store: store) { selection = .bitcoinAccounts }
                case .derivedWallets: GuidedDerivedWalletsView(store:store)
                case .bitcoinAccounts: BitcoinAccountsView(store: store) { selection = .mnemonic }
                case .scan: MnemonicScanView(store: store) { selection = .mnemonic }
                case .root: RootKeysView(store: store, showQR: { qr = $0 }) { selection = .mnemonic }
                case .seedQR: SeedQRCreationView(store: store)
                case .child, .accounts, .segwit, .nativeSegwit, .nestedSegwit:
                    if let selection { DerivationView(store: store, destination: selection).id(selection) }
                case .some(let destination):
                    ContentUnavailableView {
                        Label(destination.title, systemImage: destination.symbol)
                    } description: {
                        Text("This tool is not available yet. You can import recovery words and inspect HD wallet root keys.")
                    } actions: {
                        Button("Enter Mnemonic") { selection = .mnemonic }.walletAction(prominent: true)
                    }
                    .navigationTitle(destination.title)
                case nil:
                    ContentUnavailableView {
                        Label("Start with Recovery Words", systemImage: "key.horizontal")
                    } description: {
                        Text("Choose a wallet tool from the sidebar, or import your mnemonic to begin.")
                    } actions: {
                        Button("Enter Mnemonic") { selection = .mnemonic }.walletAction(prominent: true)
                    }
                    .navigationTitle("WalletManager")
                }
            }
        }
        .sheet(item: $qr) { QRSheet(payload: $0) }
        .confirmationDialog("Clear this wallet?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear Wallet", role: .destructive) { qr = nil; store.clear() }
            Button("Cancel", role: .cancel) { }
        } message: { Text("Recovery words and keys will be removed from this session. Keep your own backup before clearing.") }
        .privacySensitive()
        .overlay {
            if scenePhase != .active {
                Color(uiColor: .systemBackground).ignoresSafeArea()
                    .overlay { Label("WalletManager", systemImage: "lock.shield").font(.title2) }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { qr = nil } }
    }

    private func route(_ route: WalletRoute) -> some View {
        NavigationLink(value: route) { Label(route.title, systemImage: route.symbol) }
    }
}

struct DerivationView: View {
    let store: WalletStore
    let destination: WalletRoute
    @State private var legacy = false
    @State private var passphrase = ""
    @State private var testnet = false
    @State private var account = "0"
    @State private var change = "0"
    @State private var start = "0"
    @State private var count = "5"
    @State private var path = "m/84'/0'/0'/0/0"
    @State private var childIndex = "0"
    @State private var childCount = 12
    @State private var language = MnemonicLanguage.english
    @State private var showPrivate = false
    @State private var qr: QRPayload?
    @State private var output: [DerivationOutput] = []
    @State private var error = ""
    private var configuration: String { "\(legacy)|\(passphrase)|\(testnet)|\(account)|\(change)|\(start)|\(count)|\(path)|\(childIndex)|\(childCount)|\(language)|\(showPrivate)|\(destination)" }
    var body: some View {
        Form {
            if store.mnemonic == nil {
                Section { Text("Import a valid mnemonic first.") }
            } else {
                Section("Advanced derivation") {
                    Toggle("Legacy entropy recovery", isOn: $legacy)
                    Text(legacy ? "Recovery only: raw entropy, ignoring the BIP39 passphrase. This is a different wallet; do not use for new accounts." : "Standard BIP39 derivation from the current wallet session.").font(.footnote)
                }
                Section(destination.title) {
                    if destination == .child {
                        Picker("Child mnemonic language", selection: $language) { ForEach(MnemonicLanguage.allCases) { Text($0.title).tag($0) } }
                        Picker("Word count", selection: $childCount) { ForEach([12,15,18,21,24], id: \.self) { Text("\($0) words").tag($0) } }
                        number("Child index", $childIndex)
                    } else {
                        Toggle("Testnet", isOn: $testnet)
                        if destination == .segwit {
                            TextField("Derivation path", text: $path).textInputAutocapitalization(.never).autocorrectionDisabled()
                        } else {
                            number("Account", $account); number("Change (0 receiving, 1 internal)", $change)
                            number("Starting address", $start); number("Address count (1–100)", $count)
                        }
                        Toggle("Show private keys", isOn: $showPrivate)
                    }
                    Button(destination == .child ? "Generate child mnemonic" : "Derive", action: derive).walletAction(prominent: true)
                    if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("derivationError") }
                }
                Section {
                    Text("Offline derivation only. No balances, discovery or transaction signing.").font(.footnote)
                }
                ForEach(output) { item in
                    Section(item.label) {
                        Text(item.value).font(.system(.body, design: .monospaced)).textSelection(.enabled).accessibilityIdentifier(item.label)
                        Button("Show \(item.label) QR", systemImage: "qrcode") {
                            qr = QRPayload(title: "\(item.label) QR", value: item.value,
                                           privateKey: item.label == "Child mnemonic" || item.label.localizedCaseInsensitiveContains("private"))
                        }.walletAction(prominent: false)
                    }
                }
            }
        }
        .navigationTitle(destination.title)
        .sheet(item: $qr) { QRSheet(payload: $0) }
        .onChange(of: configuration) { _, _ in output = []; error = ""; qr = nil }
        .onChange(of: store.mnemonic == nil) { _, _ in output = []; passphrase = ""; qr = nil }
        .privacySensitive()
    }
    private func number(_ title: String, _ value: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField(title, text: value).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                .accessibilityLabel(title).accessibilityIdentifier(title)
        }
    }
    private func integer(_ value: String) throws -> Int {
        guard value.range(of: #"^[0-9]+$"#, options: .regularExpression) != nil,
              let result = Int(value), (0...0x7fffffff).contains(result) else {
            throw DerivationError.invalid("Enter whole indices between 0 and 2147483647.")
        }
        return result
    }
    private func derive() {
        output = []; error = ""
        do {
            guard let standardEngine = store.engine, let mnemonic = store.mnemonic else { return }
            let engine = try legacy ? WalletDerivation(seed: mnemonic.entropy) : standardEngine
            var rows: [(String,String)] = []
            switch destination {
            case .child:
                let child = try engine.child(language: language, count: childCount, index: integer(childIndex))
                rows += [("Child path",child.path),("Child mnemonic",child.mnemonic)]
            case .segwit:
                let key = try engine.derive(path: path, testnet: testnet)
                rows += [("Path",key.path),("Public key",key.publicHex),("Native SegWit",key.native),("Nested SegWit",key.nested),
                         ("Native scriptPubKey / redeemScript",key.script),("Nested scriptPubKey",key.nestedScript),("Nested scriptSig",key.scriptSig)]
                if showPrivate { rows.append(("Private WIF",key.wif)) }
            default:
                let purpose = destination == .accounts ? 44 : (destination == .nativeSegwit ? 84 : 49)
                let batch = try engine.account(purpose: purpose, testnet: testnet, account: integer(account), change: integer(change), start: integer(start), count: integer(count))
                rows += [("Account path",batch.path),("Account public key",batch.publicKey)]
                if showPrivate { rows.append(("Account private key",batch.privateKey)) }
                for key in batch.addresses {
                    rows.append((key.path,purpose == 44 ? key.legacy : (purpose == 49 ? key.nested : key.native)))
                    rows.append(("Public key",key.publicHex))
                    if showPrivate { rows.append(("Private WIF",key.wif)) }
                }
            }
            output = rows.map { DerivationOutput(label: $0.0, value: $0.1) }
        } catch { self.error = error.localizedDescription }
    }
}
private struct DerivationOutput: Identifiable {
    let id = UUID()
    let label: String
    let value: String
}
