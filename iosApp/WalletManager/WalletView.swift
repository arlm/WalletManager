import SwiftUI

// System navigation provides Liquid Glass bars and an adaptive sidebar on iPad.
enum WalletRoute: String, CaseIterable, Identifiable {
    case mnemonic, root, scan, seedQR, child, accounts, segwit, nativeSegwit, nestedSegwit
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mnemonic: "Enter Mnemonic"
        case .root: "HD Wallet"
        case .scan: "Scan QR-Code"
        case .seedQR: "SeedQR Creation"
        case .child: "Child Key (BIP85)"
        case .accounts: "Accounts (BIP44)"
        case .segwit: "SegWit Keys (BIP141)"
        case .nativeSegwit: "P2WPKH Accounts (BIP84)"
        case .nestedSegwit: "Nested SegWit (BIP49)"
        }
    }
    var symbol: String {
        switch self {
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
                Section("Regular Wallet") { route(.root); route(.seedQR); route(.child); route(.accounts) }
                Section("Segregated Witness") { route(.segwit); route(.nativeSegwit); route(.nestedSegwit) }
                Section {
                    Label("Wallet data is never saved to disk.", systemImage: "internaldrive")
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
                case .mnemonic: MnemonicView(store: store) { selection = .root }
                case .scan: MnemonicScanView(store: store) { selection = .mnemonic }
                case .root: RootKeysView(store: store, showQR: { qr = $0 }) { selection = .mnemonic }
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
