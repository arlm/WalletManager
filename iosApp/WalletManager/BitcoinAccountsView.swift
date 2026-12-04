import SwiftUI
import UniformTypeIdentifiers
import UIKit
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
        VStack {
            NavigationLink("Watch-only / Travel") { WatchOnlyView() }.padding()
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
    @State private var allowExtraAccount = false
    @State private var name = ""
    @State private var accountIndex = "0"
    @State private var nextIndex = "0"
    @State private var issue: WalletAccount?
    @State private var invoiceAccount: WalletAccount?
    @State private var invoiceAmount = ""
    @State private var label = ""
    @State private var address = ""
    @State private var showAddress = false
    @State private var qr: QRPayload?
    @State private var card: WalletAccount?
    @State private var exporting = false
    @State private var importing = false
    @State private var showAccountImportPreview = false
    @State private var pendingAccountImport: Data?
    @State private var accountImportSummary = ""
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
                    Button("New account", systemImage: "plus") { restore = false; allowExtraAccount = false; name = ""; create = true }
                        .disabled((accounts.map(\.index).max() ?? -1) >= 0x7fffffff || accounts.count >= 1000)
                    Button("Restore existing account") { restore = true; name = ""; accountIndex = "0"; nextIndex = "0"; create = true }
                }
                ForEach(accounts) { account in
                    Section(account.name) {
                        Text("Native SegWit · Account #\(account.index)").font(.footnote)
                        Button("New receive address") { issue = account; label = ""; address = "" }
                            .disabled(account.nextAddressIndex >= 0x7fffffff)
                        Button("New invoice") { invoiceAccount = account; label = ""; invoiceAmount = "" }
                        Text("Project: \(account.name) · Activity unknown offline").font(.footnote)
                        ShareLink("Export labels (BIP329)", item: (try? account.exportLabels(engine: engine, testnet: testnet)) ?? "")
                        ForEach(account.workflow?.invoices ?? []) { invoice in
                            Text("Invoice #\(invoice.index) · \(invoice.label) · \(invoice.amountSats.map(String.init) ?? "Any amount") sats · \(invoice.state) · Payment unknown").font(.footnote)
                            Button("Invoice QR") { run {
                                let address = try engine.derive(path: "\(WalletAccount.path(account.index, testnet))/0/\(invoice.index)", testnet: testnet).native
                                qr = QRPayload(title: "Public invoice payment request", value: invoice.uri(address: address), privateKey: false)
                            } }
                            if invoice.state == "open" { ForEach(["cancelled", "expired", "archived"], id: \.self) { state in Button(state == "cancelled" ? "Cancel invoice" : state == "expired" ? "Expire invoice" : "Archive invoice") { run {
                                var changed = account
                                changed.workflow?.invoices = account.workflow!.invoices.map { i in var next = i; if i.index == invoice.index { next.state = state }; return next }
                                try save(accounts.map { $0.index == account.index ? changed : $0 })
                            } } } }
                        }
                        if account.workflow != nil { ProjectPaymentsView(engine:engine,testnet:testnet,account:account) }
                        DisclosureGroup("Public account descriptors") {
                            Text("Sharing these exposes account addresses and history. Import receive and change in Watch-only / Travel.").font(.footnote)
                            if let descriptors = try? WatchDescriptor.export(engine: engine, testnet: testnet, account: account.index) {
                                ForEach(descriptors, id: \.self) { Text($0).font(.caption.monospaced()).textSelection(.enabled); ShareLink("Share public descriptor", item: $0) }
                            }
                        }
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
        .sheet(item: $qr) { QRSheet(payload: $0) }
        .sheet(item: $invoiceAccount) { account in
            NavigationStack {
                Form {
                    Text("One address per invoice. Use one issuing app per account. Payment is unknown offline; keep metadata for discovery across unused addresses.")
                    TextField("Invoice label", text: $label)
                    TextField("Amount in satoshis (optional)", text: $invoiceAmount).keyboardType(.numberPad)
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                    Button("Create invoice") { run {
                        let (changed, address) = try account.invoicing(engine: engine, testnet: testnet, label: label, amount: invoiceAmount)
                        try save(accounts.map { $0.index == account.index ? changed : $0 })
                        self.address = changed.workflow!.invoices.last!.uri(address: address)
                        invoiceAccount = nil; showAddress = true
                    } }.walletAction(prominent: true)
                }.navigationTitle("New invoice")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { invoiceAccount = nil } } }
            }
        }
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
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "walletmanager-metadata-\(Int(Date().timeIntervalSince1970))") { result in
            if case .failure = result { error = "Could not export metadata." }
        }
        .alert("Review account metadata", isPresented: $showAccountImportPreview) {
            Button("Confirm metadata import") { run { if let data = pendingAccountImport { accounts = try repository.importing(data) }; pendingAccountImport = nil } }
            Button("Cancel metadata import", role: .cancel) { pendingAccountImport = nil }
        } message: { Text(accountImportSummary) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            run {
                let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 8_000_000 else { throw DerivationError.invalid("Metadata file is too large.") }
                let data = try Data(contentsOf: url)
                let incoming = try AccountMetadata.decode(data, walletId: engine.walletId, testnet: testnet)
                _ = try AccountMetadata.merge(accounts, incoming)
                accountImportSummary = "\(incoming.count) incoming accounts · \(incoming.reduce(0) { $0 + ($1.workflow?.invoices.count ?? 0) }) invoices. Existing indices will not decrease. Nothing is saved until confirmation."
                pendingAccountImport = data; showAccountImportPreview = true
            }
        }
    }
    private var accountForm: some View {
        NavigationStack {
            Form {
                if !restore { Picker("Template", selection: $name) { Text("Choose a name").tag(""); ForEach(["Personal", "Work", "Savings"], id: \.self) { Text($0) } } }
                TextField("Account name", text: $name)
                Text("Native SegWit (BIP84). Keep the recovery card: other wallets may stop at the first unused account.").font(.footnote)
                if !restore && !accounts.isEmpty {
                    Text("Activity is unknown offline. Reuse an existing account when possible; other wallets may stop discovery at an unused account.")
                    Toggle("Create another account despite unknown activity", isOn: $allowExtraAccount)
                }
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
                        }.disabled(cleanLabel(name).isEmpty || (!restore && !accounts.isEmpty && !allowExtraAccount))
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
    @State private var destination = "BlueWallet"
    @State private var destinationVersion = ""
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
                        Button("Travel wallet") { name = "Travel" }
                        Text("Create and rehearse this derived wallet in the offline parent environment. Import only the child into the travel phone; never transfer the parent there. If the parent was already on that phone, clearing the session cannot prove that no copies remain. In the child wallet, export public account descriptors to Watch-only / Travel. Fund only the intended budget; it is not a key-enforced limit. On return, review balance and pending invoices before archiving.").font(.footnote)
                        TextField("Recovery destination", text: $destination).onChange(of: destination) { _,_ in checked = nil }
                        TextField("Recovery destination version", text: $destinationVersion).onChange(of: destinationVersion) { _,_ in checked = nil }
                        Text("Record the app and version actually used. This does not certify untested profiles or consumers.").font(.footnote)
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
                            Button("Compare three addresses") { focusedField = nil; checked = r.references.indices.allSatisfy { matchesReferenceAddress(r.references[$0],candidates[$0]) } }.disabled(!verifiedChild || destination.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || destinationVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            if let checked { Text(checked ? "References checked in this session · \(String(destination.prefix(120))) \(String(destinationVersion.prefix(120))). Record this result with the recovery card." : "Does not match. Check parent, child passphrase, index, network and path.").accessibilityIdentifier("childReferenceStatus") }
                            if checked == true { ShareLink("Export rehearsal result", item:"Recovery rehearsal · \(String(destination.prefix(120))) \(String(destinationVersion.prefix(120))) · \(Date().formatted()) · BIP85 index \(r.index) · \(r.references.joined(separator:" · ")). Local address comparison; not proof of spending or complete recovery.") }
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

/// Separate public-only screen; it can be opened with no mnemonic session.
private struct WatchOnlyView: View {
    @State private var testnet = false
    var body: some View {
        VStack {
            Picker("Network", selection: $testnet) { Text("Mainnet").tag(false); Text("Testnet3").tag(true) }.pickerStyle(.segmented).padding()
            WatchOnlyForm(testnet: testnet).id(testnet)
        }.navigationTitle("Watch-only / Travel").navigationBarTitleDisplayMode(.inline)
    }
}
private struct WatchOnlyForm: View {
    let testnet: Bool
    @State private var receive = ""
    @State private var change = ""
    @State private var receiveThrough = "0"
    @State private var changeThrough = "0"
    @State private var lookahead = "20"
    @State private var backupExported = false
    @State private var backupConfirmed = false
    @State private var budget = ""
    @State private var endpoint = ""
    @State private var reason = ""
    @State private var reviewed = false
    @State private var archived = false
    @State private var ready = false
    @State private var busy = false
    @State private var importing = false
    @State private var exporting = false
    @State private var status = ""
    @State private var expected: Data?
    @State private var snapshot: ChainSnapshot?
    @State private var syncTask: Task<Void, Never>?
    @State private var document = MetadataDocument(data: Data())
    private var repository: WatchAccountFileStore {
        var directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("watch_accounts")
        #if DEBUG
        if let fixture = ProcessInfo.processInfo.environment["WALLETMANAGER_TEST_METADATA_DIRECTORY"], UUID(uuidString: fixture) != nil { directory = directory.appendingPathComponent("ui-tests").appendingPathComponent(fixture) }
        #endif
        return WatchAccountFileStore(directory: directory, testnet: testnet)
    }
    private var signature: String { [receive,change,receiveThrough,changeThrough,budget,endpoint,lookahead].joined(separator: "\n") }
    var body: some View {
        Form {
            Section("Connect a watch-only account") {
                Text("Sharing descriptors exposes account addresses and history. No spending keys are needed. Queries send addresses to the chosen server. Keep one app responsible for issuing invoices.")
                field("Receive descriptor", text: $receive).textInputAutocapitalization(.never).autocorrectionDisabled()
                field("Change descriptor", text: $change).textInputAutocapitalization(.never).autocorrectionDisabled()
                field("Highest issued receive index", text: $receiveThrough).keyboardType(.numberPad)
                field("Highest issued change index", text: $changeThrough).keyboardType(.numberPad)
                field("Discovery lookahead (1–100)", text: $lookahead).keyboardType(.numberPad)
                Text("Declare the highest indices used in every app. Discovery uses the configured lookahead; it cannot prove no activity beyond the declared range.").font(.footnote)
                field("Travel budget in satoshis (optional)", text: $budget).keyboardType(.numberPad)
                field("HTTPS Esplora endpoint (optional)", text: $endpoint).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                Button("Save watch-only account") { run { try save(); status = "Public account saved. Balance unknown until synchronized." } }
                Button("Synchronize declared range") {
                    snapshot = nil; reviewed = false; busy = true; status = "Synchronizing receive and change addresses…"
                    syncTask = Task {
                        do {
                            let doc = try metadata(); try save()
                            let pair = try WatchDescriptor.pair(doc.receive, doc.change, testnet: testnet)
                            let result = try await ChainReader.scan(pair: pair, endpoint: doc.endpoint, through: doc.through, lookahead: doc.lookahead)
                            snapshot = result
                            status = "\(result.confirmed) confirmed sats · \(result.unconfirmed) unconfirmed sats · height \(result.height) · \(result.checkedAt.formatted())" + (archived && result.rows.contains { $0.used } ? " · Archived account has activity. Review it." : "")
                        } catch { status = error.localizedDescription }
                        busy = false
                    }
                }.walletAction(prominent: true)
            }.disabled(!ready || busy)
            if !status.isEmpty { Section { Text(status).accessibilityIdentifier("watchStatus") } }
            if let snapshot {
                Section("Funding and observed receipts") {
                    Text("Planned funding: \(budget.isEmpty ? "Not specified" : budget) sats")
                    Text("Observed receive-side receipts: \(snapshot.rows.filter { $0.branch == 0 }.reduce(Int64(0)) { $0 + $1.received }) sats at height \(snapshot.height). May include self-transfers; not net external funding.").font(.footnote)
                    if let observation = try? JSONSerialization.data(withJSONObject: ["format":"walletmanager-funding-observation", "version":1, "network":testnet ? "testnet":"mainnet", "receive":receive, "plannedSats":budget.isEmpty ? NSNull():budget as Any, "observedReceiveSats":snapshot.rows.filter { $0.branch == 0 }.reduce(Int64(0)) { $0 + $1.received }, "source":snapshot.endpoint, "height":snapshot.height, "tip":snapshot.tip, "checkedAt":Int64(snapshot.checkedAt.timeIntervalSince1970 * 1000), "notice":"Server-reported historical receipts; may include self-transfers. Not net external funding, current balance or proof of closure."], options:[.sortedKeys]) {
                        ShareLink("Export funding observation", item:String(decoding:observation,as:UTF8.self))
                    }
                    ForEach(snapshot.rows.filter { $0.used }, id: \.address) { row in
                        Text("\(row.branch == 0 ? "Receive" : "Change") #\(row.index) · Received \(row.received) confirmed sats · \(row.pendingReceived) pending sats").font(.footnote)
                    }
                }
            }
            if busy { Button("Cancel synchronization") { syncTask?.cancel(); snapshot = nil } }
            Section("Travel closure") {
                Text("The budget is the amount you choose to fund, not a key-enforced limit. Transfer remaining funds in your spending wallet. Archiving is reversible and does not revoke keys or prevent future deposits.")
                Toggle("I reviewed all outstanding invoices and expect no further payments", isOn: $reviewed)
                if backupExported { Toggle("I saved the exported watch metadata and separate recovery card", isOn: $backupConfirmed) }
                Text("Export watch metadata below and save the original recovery card separately before checked archival.").font(.footnote)
                field("Reason for archiving without verification", text: $reason)
                Button("Archive after checking") { run {
                    guard reviewed, backupExported, backupConfirmed, snapshot?.canClose(openInvoices: 0) == true else { throw DerivationError.invalid("Synchronize again: zero balance, no pending transactions, invoice review and saved metadata/recovery card are required.") }
                    try save(archive: true, reason: "Checked declared range; no pending invoices reported.")
                    status = "Archived after checking declared range. Future deposits remain possible."
                } }
                Button("Archive without verification") { run {
                    guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DerivationError.invalid("Enter why verification is incomplete.") }
                    try save(archive: true, reason: String(reason.prefix(200))); status = "Archived without verification. Balance and pending receipts are not cleared."
                } }
                Button("Reopen account") { run { try save(archive: false, reason: ""); snapshot = nil; reviewed = false; backupExported = false; backupConfirmed = false; status = "Reopened. Synchronize again." } }
            }.disabled(!ready || busy)
            Section("Public metadata") {
                Button("Export watch metadata") { run { try save(); document = MetadataDocument(data: expected!); exporting = true } }
                Button("Import watch metadata") { importing = true }
            }.disabled(!ready || busy)
        }
        .scrollDismissesKeyboard(.interactively)
        .task { run { expected = try repository.load(); if let expected { apply(try WatchAccountMetadata.decode(expected, testnet: testnet)) }; ready = true } }
        .onChange(of: status) { _, value in if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: value) } }
        .onDisappear { syncTask?.cancel() }
        .onChange(of: signature) { _, _ in snapshot = nil; reviewed = false; backupExported = false; backupConfirmed = false; status = "Changed settings. Balance unknown. Save and synchronize again." }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "walletmanager-watch-\(Int(Date().timeIntervalSince1970))") { switch $0 { case .success: backupExported = true; case .failure: status = "Could not export metadata." } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in run {
            let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 10000 else { throw DerivationError.invalid("Metadata too large.") }
            let doc = try WatchAccountMetadata.decode(Data(contentsOf: url), testnet: testnet)
            apply(doc); snapshot = nil; reviewed = false; backupExported = false; backupConfirmed = false; status = "Import preview. Review descriptors, network and range, then save. Balance remains unknown."
        } }
    }
    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.caption).foregroundStyle(.primary)
            TextField("",text:text).accessibilityLabel(title).frame(minHeight:44)
        }
    }
    private func metadata() throws -> WatchAccountMetadata {
        func index(_ text: String) throws -> Int { guard text.range(of: #"^(0|[1-9][0-9]*)$"#, options: .regularExpression) != nil, let n = Int(text), (0...1979).contains(n) else { throw DerivationError.invalid("Use scan indices from 0 to 1979.") }; return n }
        guard let count = Int(lookahead), (1...100).contains(count), String(count) == lookahead else { throw DerivationError.invalid("Use a lookahead from 1 to 100.") }
        let doc = try WatchAccountMetadata(testnet: testnet, receive: receive.trimmingCharacters(in: .whitespacesAndNewlines), change: change.trimmingCharacters(in: .whitespacesAndNewlines), through: [index(receiveThrough),index(changeThrough)], budget: budget.isEmpty ? nil : budget, endpoint: endpoint, archived: archived, archiveReason: archived ? (reason.isEmpty ? "Imported archive" : String(reason.prefix(200))) : "", lookahead: count)
        try doc.validate(testnet: testnet); return doc
    }
    private func save(archive: Bool? = nil, reason: String? = nil) throws {
        var doc = try metadata()
        if archive == nil, let expected, let old = try? WatchAccountMetadata.decode(expected, testnet: testnet), old.receive != doc.receive || old.change != doc.change { doc.archived = false; doc.archiveReason = "" }
        if let archive { doc.archived = archive }; if let reason { doc.archiveReason = reason }
        expected = try repository.save(expected: expected, metadata: doc); archived = doc.archived; self.reason = doc.archiveReason
    }
    private func apply(_ doc: WatchAccountMetadata) {
        receive = doc.receive; change = doc.change; receiveThrough = String(doc.through[0]); changeThrough = String(doc.through[1]); lookahead = String(doc.lookahead); budget = doc.budget ?? ""; endpoint = doc.endpoint; archived = doc.archived; reason = doc.archiveReason
    }
    private func run(_ action: () throws -> Void) { do { try action() } catch { status = error.localizedDescription } }
}

private struct ProjectPaymentsView: View {
    let engine: WalletDerivation
    let testnet: Bool
    let account: WalletAccount
    @State private var endpoint = ""
    @State private var change = "0"
    @State private var status = ""
    @State private var busy = false
    @State private var snapshot: ChainSnapshot?
    @State private var job: Task<Void, Never>?
    var body: some View {
        DisclosureGroup("Check invoice payments") {
            Text("Optional: query your HTTPS Esplora server. This exposes account addresses. Declare the highest change index used in other wallets. Payment status is separate from cancellation or expiry.").font(.footnote)
            TextField("Project HTTPS Esplora endpoint",text:$endpoint).textInputAutocapitalization(.never).autocorrectionDisabled().disabled(busy)
            VStack(alignment: .leading) { Text("Highest used project change index").font(.caption).foregroundStyle(.secondary); TextField("Project change index",text:$change).keyboardType(.numberPad) }.disabled(busy)
            Button("Synchronize invoice payments") {
                snapshot = nil; busy = true; status = "Checking invoice payments…"
                job = Task {
                    do {
                        guard change.range(of: #"^(0|[1-9][0-9]*)$"#,options:.regularExpression) != nil, let lastChange = Int(change) else { throw DerivationError.invalid("Use a whole change index.") }
                        let d = try WatchDescriptor.export(engine:engine,testnet:testnet,account:account.index)
                        let pair = try WatchDescriptor.pair(d[0],d[1],testnet:testnet)
                        let result = try await ChainReader.scan(pair:pair,endpoint:endpoint,through:[max(0,account.nextAddressIndex-1),lastChange])
                        try Task.checkCancellation()
                        snapshot = result; status = "Invoice payments checked at height \(result.height) · \(result.checkedAt.formatted()). Server-reported observations; synchronize again after changes."
                    } catch { status = "\(error.localizedDescription) Payment status unknown." }
                    busy = false
                }
            }.disabled(busy)
            if busy { Button("Cancel payment query") { job?.cancel(); snapshot = nil } }
            if !status.isEmpty { Text(status).font(.footnote) }
            if let snapshot {
                ForEach(account.workflow?.invoices ?? []) { i in
                    Text("Invoice #\(i.index) · \(i.label) · \(i.state) · Payment \(i.paymentState(snapshot.rows.first { $0.branch == 0 && $0.index == i.index }))").font(.footnote)
                }
            }
        }.onDisappear { job?.cancel() }
        .onChange(of: endpoint) { _,_ in snapshot = nil }
        .onChange(of: change) { _,_ in snapshot = nil }
        .onChange(of: account) { _,_ in job?.cancel(); snapshot = nil }
    }
}
