import SwiftUI
import WalletCore
import CoreImage.CIFilterBuiltins

@main
struct WalletManagerApp: App {
    var body: some Scene { WindowGroup { WalletView() } }
}

struct WalletView: View {
    @State private var language = MnemonicLanguage.english
    @State private var words: [String] = []
    @State private var input = ""
    @State private var imported: Mnemonic?
    @State private var testnet = false
    @State private var qr: QRPayload?
    @State private var message = ""
    @Environment(\.scenePhase) private var scenePhase
    private let destinations = ["Scan QR-Code", "SeedQR Creation", "Child Key (BIP85)", "Accounts (BIP44)", "SegWit Keys (BIP141)", "P2WPKH Accounts (BIP84)", "P2WPKH-nested-in-P2SH Accounts (BIP49)"]
    var validation: Result<Mnemonic, Error> { Result { try Mnemonic(words: words, language: language) } }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink("Enter Mnemonic") { mnemonicForm }
                    NavigationLink("HD Wallet") { rootForm }
                } header: { Text("Wallet") } footer: {
                    Text(imported == nil ? "No mnemonic imported. Wallet data stays in memory." : "Mnemonic imported · \(imported!.words.count) words")
                }
                Section("Other tools") {
                    ForEach(destinations, id: \.self) { title in
                        NavigationLink(title) {
                            ContentUnavailableView(title, systemImage: "hammer", description: Text("This destination is a placeholder in the Android app. No wallet operation is implemented yet."))
                                .navigationTitle(title)
                        }
                    }
                }
                if imported != nil {
                    Section { Button("Clear Wallet", role: .destructive) { clear() } }
                }
            }
            .navigationTitle("WalletManager")
        }
        .sheet(item: $qr) { payload in QRSheet(payload: payload.value) }
        .privacySensitive()
        .overlay {
            if scenePhase != .active { Color(uiColor: .systemBackground).ignoresSafeArea().overlay { Label("WalletManager", systemImage: "lock.shield") } }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { qr = nil } }
    }
    private var mnemonicForm: some View {
        Form {
            Section("Dictionary") {
                Picker("Language", selection: $language) {
                    ForEach(MnemonicLanguage.allCases) { Text($0.title).tag($0) }
                }.disabled(imported != nil)
                    .onChange(of: language) { _, _ in words = []; input = ""; message = "" }
            }
            if imported == nil {
                Section("Mnemonic words") {
                    TextField("Enter a word or paste a mnemonic", text: $input, axis: .vertical)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit { addInput() }
                        .accessibilityIdentifier("mnemonicInput")
                    Button("Add Words") { addInput() }.disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !input.isEmpty && !input.contains(where: \.isWhitespace) {
                        ForEach(Array(language.words.filter { $0.hasPrefix(input.lowercased().decomposedStringWithCompatibilityMapping) }.prefix(6)), id: \.self) { word in
                            Button(word) { words.append(word); input = ""; message = "" }.disabled(words.count >= 24)
                        }
                    }
                }
            }
            Section("Word count: \(words.count)") {
                ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                    HStack { Text("\(index + 1).").foregroundStyle(.secondary); Text(word); Spacer()
                        if imported == nil { Button { words.remove(at: index) } label: { Image(systemName: "minus.circle") }.accessibilityLabel("Remove word \(index + 1)") }
                    }
                }
            }
            Section {
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
                if !words.isEmpty {
                    switch validation {
                    case .success: Label("Valid mnemonic checksum", systemImage: "checkmark.shield").foregroundStyle(.green)
                    case .failure(let error): Text(error.localizedDescription).foregroundStyle(.secondary)
                    }
                }
                if imported == nil {
                    Button("Import") { if case .success(let mnemonic) = validation { imported = mnemonic; input = "" } }
                        .disabled((try? validation.get()) == nil || !input.isEmpty).accessibilityIdentifier("importMnemonic")
                    Button("Reset", role: .destructive) { words = []; input = ""; message = "" }
                } else { Button("Clear Wallet", role: .destructive) { clear() } }
            }
        }.navigationTitle("Mnemonic Input")
    }
    private var rootForm: some View {
        Form {
            if let mnemonic = imported {
                Section {
                    Text("Android compatibility: root keys are derived directly from mnemonic entropy. These are not standard BIP39 wallet recovery keys.")
                    Toggle("Testnet", isOn: $testnet)
                }
                if let root = try? RootKeys(androidMnemonic: mnemonic) {
                    Section("HD Wallet Root Key") {
                        keyRow("Private Key", value: root.extended(privateKey: true, testnet: testnet))
                        keyRow("Public Key", value: root.extended(privateKey: false, testnet: testnet))
                    }
                    Section("Accounts and batch generation") {
                        Text("Account paths and batch generation are unfinished in Android and are not available here.")
                    }
                } else {
                    Section { Text("Android-compatible HD roots require 24 words. Your mnemonic remains valid for its supported length.") }
                }
            } else { Text("Enter the seed words first.") }
        }.navigationTitle("HD Wallet")
    }
    private func keyRow(_ title: String, value: String) -> some View {
        DisclosureGroup(title) {
            Text(value).font(.system(.body, design: .monospaced)).textSelection(.enabled)
            Button("Show QR Code") { qr = QRPayload(value: value) }.accessibilityLabel("Show \(title) QR Code")
        }
    }
    private func addInput() {
        let additions = input.lowercased().decomposedStringWithCompatibilityMapping.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count + additions.count <= 24 else { message = "A mnemonic can contain at most 24 words."; return }
        guard additions.allSatisfy({ language.words.contains($0) }) else { message = "A word is not in the selected dictionary."; return }
        words += additions; input = ""; message = ""
    }
    private func clear() { imported = nil; words = []; input = ""; message = ""; qr = nil }
}
struct QRPayload: Identifiable { let id = UUID(); let value: String }
struct QRSheet: View {
    let payload: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("This QR code contains wallet key material. Keep it private.")
                    if let image = qrImage {
                        Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                            .padding(24).background(.white).accessibilityLabel("Wallet key QR code")
                    } else { Text("Unable to generate QR code.") }
                    Text(payload).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                }.padding()
            }.navigationTitle("QR Code").toolbar { Button("Done") { dismiss() } }
        }.privacySensitive()
    }
    private var qrImage: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8); filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cgImage = CIContext().createCGImage(output.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), from: output.extent.applying(CGAffineTransform(scaleX: 8, y: 8))) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
