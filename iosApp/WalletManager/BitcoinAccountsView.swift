import SwiftUI
import UniformTypeIdentifiers
import WalletCore

struct MetadataDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BitcoinAccountsView: View {
    let store: WalletStore
    let openWallet: () -> Void
    @State private var testnet = false
    var body: some View {
        Group {
            if let engine = store.engine {
                VStack(spacing: 0) {
                    DisclosureGroup("Advanced network settings") {
                        Picker("Network", selection: $testnet) { Text("Mainnet").tag(false); Text("Testnet").tag(true) }
                            .pickerStyle(.segmented)
                    }.padding()
                    AccountListView(engine: engine, testnet: testnet, usesPassphrase: store.usesPassphrase)
                        .id("\((try? engine.walletId) ?? "")-\(testnet)")
                }
            } else {
                ContentUnavailableView {
                    Label("Open a wallet", systemImage: "wallet.bifold")
                } description: { Text("Use your BIP39 recovery words to create or restore accounts.") }
                actions: { Button("Open wallet", action: openWallet).walletAction(prominent: true) }
            }
        }.navigationTitle("Bitcoin accounts").privacySensitive()
    }
}
private struct AccountListView: View {
    let engine: WalletDerivation
    let testnet: Bool
    let usesPassphrase: Bool
    @State private var accounts: [WalletAccount] = []
    @State private var ready = false
    @State private var error = ""
    @State private var create = false
    @State private var restore = false
    @State private var name = ""
    @State private var accountIndex = "0"
    @State private var nextIndex = "0"
    @State private var issue: WalletAccount?
    @State private var label = ""
    @State private var address = ""
    @State private var showAddress = false
    @State private var qr: QRPayload?
    @State private var card: WalletAccount?
    @State private var exporting = false
    @State private var importing = false
    @State private var document = MetadataDocument(data: Data())
    private var repository: AccountFileStore {
        var directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("wallet_accounts_v1")
        #if DEBUG
        if let fixture = ProcessInfo.processInfo.environment["WALLETMANAGER_TEST_METADATA_DIRECTORY"], UUID(uuidString: fixture) != nil {
            directory = directory.appendingPathComponent("ui-tests").appendingPathComponent(fixture)
        }
        #endif
        return AccountFileStore(directory: directory, walletId: (try? engine.walletId) ?? "invalid", testnet: testnet)
    }
    var body: some View {
        Form {
            Section {
                Text("Separate purposes, not recovery phrases").font(.headline)
                Text("\(testnet ? "Testnet" : "Mainnet") · Native SegWit").font(.footnote)
                Text("Accounts share these recovery words. Each account contains many receiving addresses.")
                Text("Offline: next free indices are local only. Restore original indices if used elsewhere. Use one app to issue addresses at a time.").font(.footnote)
                if testnet { Text("Test network. Do not send mainnet bitcoin here.").foregroundStyle(.red) }
            }
            if ready {
                Section {
                    Button("New account", systemImage: "plus") { restore = false; name = ""; create = true }
                        .disabled((accounts.map(\.index).max() ?? -1) >= 0x7fffffff || accounts.count >= 1000)
                    Button("Restore existing account") { restore = true; name = ""; accountIndex = "0"; nextIndex = "0"; create = true }
                }
                ForEach(accounts) { account in
                    Section(account.name) {
                        Text("Native SegWit · Account #\(account.index)").font(.footnote)
                        Button("New receive address") { issue = account; label = ""; address = "" }
                            .disabled(account.nextAddressIndex >= 0x7fffffff)
                        Button("Recovery card") { card = account }
                        DisclosureGroup("Address labels (\(account.recent.count))") {
                            ForEach(account.recent.reversed(), id: \.index) { record in
                                Button("#\(record.index) \(record.label.isEmpty ? "Receive address" : record.label)") {
                                    run { address = try engine.derive(path: "\(WalletAccount.path(account.index, testnet))/0/\(record.index)", testnet: testnet).native; showAddress = true }
                                }
                            }
                        }
                    }
                }
                Section("Recovery metadata") {
                    Text("Labels and receive indices persist locally. Export them before reinstalling. The file exposes account relationships; keep it private.").font(.footnote)
                    Button("Export account metadata") { run { document = MetadataDocument(data: try AccountMetadata(walletId: engine.walletId, testnet: testnet, accounts: repository.load()).encoded()); exporting = true } }
                    Button("Restore account metadata") { importing = true }
                }
            }
            if !error.isEmpty { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("accountError") } }
        }
        .task { run { accounts = try repository.load(); ready = true } }
        .sheet(isPresented: $create) { accountForm }
        .sheet(item: $issue, onDismiss: { if !address.isEmpty { showAddress = true } }) { account in receiveForm(account) }
        .sheet(item: $card) { account in RecoveryCardView(engine: engine, account: account, testnet: testnet, usesPassphrase: usesPassphrase) }
        .sheet(isPresented: $showAddress) {
            NavigationStack {
                Form {
                    Section("Receive address · \(testnet ? "Testnet" : "Mainnet")") { Text(address).textSelection(.enabled).accessibilityIdentifier("receiveAddress") }
                    Button("Show QR", systemImage: "qrcode") { qr = QRPayload(title: "Public receive address", value: address, privateKey: false) }
                }.sheet(item: $qr) { QRSheet(payload: $0) }.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showAddress = false }.accessibilityIdentifier("receiveAddressDone") } }
            }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "walletmanager-metadata") { result in
            if case .failure = result { error = "Could not export metadata." }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            run {
                let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 8_000_000 else { throw DerivationError.invalid("Metadata file is too large.") }
                accounts = try repository.importing(Data(contentsOf: url))
            }
        }
    }
    private var accountForm: some View {
        NavigationStack {
            Form {
                if !restore { Picker("Template", selection: $name) { Text("Choose a name").tag(""); ForEach(["Personal", "Work", "Savings"], id: \.self) { Text($0) } } }
                TextField("Account name", text: $name)
                Text("Native SegWit (BIP84). Keep the recovery card: other wallets may stop at the first unused account.").font(.footnote)
                if restore {
                    TextField("Account index", text: $accountIndex).keyboardType(.numberPad)
                    TextField("Next receive index", text: $nextIndex).keyboardType(.numberPad)
                    Text("Use the highest previously issued index plus one. Zero only when none were issued.").font(.footnote)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.navigationTitle(restore ? "Restore account" : "New account")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { create = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(restore ? "Restore account" : "Create account") {
                            run {
                                let index = try restore ? number(accountIndex) : (accounts.map(\.index).max() ?? -1) + 1
                                guard !accounts.contains(where: { $0.index == index }), accounts.count < 1000 else { throw DerivationError.invalid("Account index already exists or limit reached.") }
                                let item = try WalletAccount(index: index, name: cleanLabel(name), nextAddressIndex: restore ? number(nextIndex) : 0)
                                try save(accounts + [item]); create = false
                            }
                        }.disabled(cleanLabel(name).isEmpty)
                    }
                }
        }
    }
    private func receiveForm(_ account: WalletAccount) -> some View {
        NavigationStack {
            Form {
                Text("This is a receiving address in \(account.name), not a new account.")
                TextField("Label (optional)", text: $label)
                if account.nextAddressIndex >= 20 { Text("Other wallets may stop after 20 unused addresses. Check prior payments and keep your recovery card updated.") }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                Button("Generate address") {
                    run {
                        let (updated, result) = try account.issuing(engine: engine, testnet: testnet, label: label)
                        try save(accounts.map { $0.index == account.index ? updated : $0 })
                        address = result; issue = nil
                    }
                }.walletAction(prominent: true)
            }.navigationTitle("New receive address")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { issue = nil } } }
        }
    }
    private func number(_ value: String) throws -> Int {
        guard value.range(of: #"^[0-9]+$"#, options: .regularExpression) != nil, let n = Int(value), (0...0x7fffffff).contains(n) else { throw DerivationError.invalid("Use a whole index from 0 to 2147483647.") }
        return n
    }
    private func save(_ items: [WalletAccount]) throws { try repository.save(expected: accounts, accounts: items); accounts = items.sorted { $0.index < $1.index } }
    private func run(_ action: () throws -> Void) { error = ""; do { try action() } catch { self.error = error.localizedDescription } }
}
private struct RecoveryCardView: View {
    let engine: WalletDerivation
    let account: WalletAccount
    let testnet: Bool
    let usesPassphrase: Bool
    @State private var candidate = ""
    @FocusState private var candidateFocused: Bool
    @State private var checked: Bool?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                if let card = try? account.recoveryCard(engine: engine, testnet: testnet, usesPassphrase: usesPassphrase) {
                    Section { Text(card).textSelection(.enabled); ShareLink("Export recovery card", item: card) }
                    Section("Check recovery") {
                        Text("In a trusted compatible wallet, open the same account path and compare its first receive address. A match checks derivation, not spending or a complete backup.")
                        TextField("Address from the other wallet", text: $candidate).textInputAutocapitalization(.never).autocorrectionDisabled().focused($candidateFocused)
                            .onChange(of: candidate) { _, _ in checked = nil }
                        Button("Compare address") {
                            candidateFocused = false
                            if let expected = try? engine.derive(path: "\(WalletAccount.path(account.index, testnet))/0/0", testnet: testnet).native { checked = matchesReferenceAddress(expected, candidate) }
                        }.disabled(candidate.isEmpty)
                        if let checked { Text(checked ? "Reference address matches." : "Does not match. Check wallet, passphrase, network and path.") }
                    }
                }
            }.navigationTitle("Recovery card").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct GuidedDerivedWalletsView: View {
    @FocusState private var focusedField: String?
    let store: WalletStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var registry: DerivedRegistry?
    @State private var error = ""
    @State private var name = ""
    @State private var testnet = false
    @State private var passphrase = ""
    @State private var review = false
    @State private var selected: DerivedWalletRecord?
    @State private var verifiedChild = false
    @State private var secret = ""
    @State private var qr: QRPayload?
    @State private var candidates = ["","",""]
    @State private var checked: Bool?
    @State private var exporting = false
    @State private var importing = false
    @State private var document = MetadataDocument(data:Data())
    private func repository(_ engine: WalletDerivation) throws -> DerivedWalletStore {
        var dir = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("derived_wallets_v1")
        #if DEBUG
        if let scope = ProcessInfo.processInfo.environment["WALLETMANAGER_TEST_METADATA_DIRECTORY"] { dir = dir.appendingPathComponent("ui-tests/\(scope)") }
        #endif
        return try DerivedWalletStore(directory:dir,parent:engine)
    }
    var body: some View {
        Form {
            if let engine = store.engine {
                Section("Create a separate recovery phrase") {
                    Text("Only the child phrase goes to BlueWallet. Your parent can recreate all children. Keep the parent backup safe.")
                    Text("BlueWallet qualified profile: mainnet without child passphrase. Testnet or child passphrases use a generic BIP39 profile requiring separate compatibility verification.")
                    Text("BlueWallet · English · 12 words · Native SegWit account 0. No balance lookup or spending. Restore metadata before creating more children; indices used elsewhere cannot be discovered offline.")
                }
                if registry != nil {
                    Section("New derived wallet") {
                        TextField("Wallet name",text:$name).focused($focusedField,equals:"name").onChange(of:name) { _,v in name = cleanDerivedName(v) }
                        Toggle("Use testnet",isOn:$testnet)
                        SecureField("Child passphrase (optional, independent)",text:$passphrase).focused($focusedField,equals:"passphrase").textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Review recovery") { focusedField = nil; review = true }.disabled(name.isEmpty)
                        if review {
                            Text("Keep the recovery card and parent backup. Back up the independent child passphrase separately. Reservation is permanent even after cancellation.")
                            Button("Reserve derived wallet") {
                                focusedField = nil
                                perform {
                                    guard let current = registry else { return }
                                    let next = try repository(engine).reserve(expected:current,name:name,testnet:testnet,rootPassphraseRequired:store.usesPassphrase,childPassphrase:passphrase)
                                    registry = next; selected = next.records.last; verifiedChild = false; name = ""; passphrase = ""; review = false; secret = ""; checked = nil; candidates = ["","",""]
                                }
                            }.walletAction(prominent:true)
                            Button("Cancel",role:.cancel) { review = false; passphrase = "" }
                        }
                    }
                    Section("Reservations") {
                        ForEach(registry?.records ?? [],id:\.index) { r in
                            Button("Recreate · \(r.name) · #\(r.index)") { selected = r; verifiedChild = false; secret = ""; passphrase = ""; checked = nil; candidates = ["","",""] }
                        }
                        Button("Export derived wallet metadata") { perform { document = MetadataDocument(data:try repository(engine).load().encoded()); exporting = true } }
                        Button("Restore derived wallet metadata") { importing = true }
                    }
                    if let r = selected {
                        Section(r.name) {
                            let card = (try? derivedRecoveryCard(parent:engine,record:r)) ?? ""
                            DisclosureGroup("Recovery card") { Text(card).textSelection(.enabled); ShareLink("Export recovery card",item:card) }
                            Text(r.childPassphraseRequired ? "Enter the original child passphrase above before recreating." : "This child uses no child passphrase.")
                            Button("Reveal child phrase") {
                                focusedField = nil
                                secret = ""; qr = nil
                                perform {
                                    guard r.rootPassphraseRequired == store.usesPassphrase, r.childPassphraseRequired == !passphrase.isEmpty else { throw DerivationError.invalid("Supply the original child passphrase when required.") }
                                    let child = try recreateChild(parent:engine,index:r.index,testnet:r.testnet,passphrase:passphrase)
                                    passphrase = ""
                                    guard child.fingerprint == r.childFingerprint, child.references == r.references else { throw DerivationError.invalid("Child passphrase or metadata does not match.") }
                                    verifiedChild = true; secret = child.mnemonic
                                }
                            }
                            if !secret.isEmpty {
                                Text("Secret child recovery words — import only these into BlueWallet.")
                                Text(secret).textSelection(.enabled).accessibilityIdentifier("childMnemonic")
                                Button("Show child phrase QR") { qr = QRPayload(title:"Secret child phrase",value:secret,privateKey:true) }
                                Button("Hide child phrase") { secret = ""; qr = nil }
                            }
                        }
                        Section("Rehearse in BlueWallet") {
                            Text("Add wallet → Import wallet → child words. Enable BIP39 passphrase only if the child requires it. Confirm Native SegWit, BIP84 account 0. Wallet details → Show addresses → Receive. Compare indices 0, 1 and 2. End this session, reopen the same parent and recreate this saved child. A match checks references, not spending or a full backup.")
                            ForEach(0..<3,id:\.self) { i in
                                TextField("BlueWallet receive address \(i)",text:$candidates[i]).focused($focusedField,equals:"candidate-\(i)").textInputAutocapitalization(.never).autocorrectionDisabled().onChange(of:candidates[i]) { _,_ in checked = nil }
                            }
                            Button("Compare three addresses") { focusedField = nil; checked = r.references.indices.allSatisfy { matchesReferenceAddress(r.references[$0],candidates[$0]) } }.disabled(!verifiedChild)
                            if let checked { Text(checked ? "References checked in this session. Record the BlueWallet version in your report." : "Does not match. Check parent, child passphrase, index, network and path.").accessibilityIdentifier("childReferenceStatus") }
                        }
                    }
                } else { Section { Text("Metadata could not be read. Creation blocked to prevent index reuse.") } }
            } else { Text("Open a standard BIP39 wallet first.") }
            if !error.isEmpty { Section { Text(error).foregroundStyle(.red) } }
        }
        .navigationTitle("Derived wallets").privacySensitive()
        .task(id:store.engine.flatMap { try? $0.walletId }) { registry = nil; selected = nil; secret = ""; passphrase = ""; if let engine = store.engine { perform { registry = try repository(engine).load() } } }
        .sheet(item:$qr) { QRSheet(payload:$0) }
        .fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:"derived-wallets") { if case .failure = $0 { error = "Could not export metadata." } }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            perform {
                let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let engine = store.engine, (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max) <= 1_000_000 else { throw DerivationError.invalid("Metadata too large.") }
                registry = try repository(engine).restore(Data(contentsOf:url)); selected = nil; secret = ""; passphrase = ""; checked = nil
            }
        }
        .onChange(of:scenePhase) { _,phase in if phase != .active { secret = ""; passphrase = ""; qr = nil } }
        .onDisappear { secret = ""; passphrase = ""; qr = nil }
    }
    private func perform(_ action: () throws -> Void) { do { error = ""; try action() } catch { self.error = error.localizedDescription; passphrase = "" } }
}
