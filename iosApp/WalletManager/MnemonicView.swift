import SwiftUI
import WalletCore

struct MnemonicView: View {
    @Bindable var store: WalletStore
    let openKeys: () -> Void
    @FocusState private var inputFocused: Bool
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                WalletStatus(imported: store.mnemonic != nil, count: store.words.count)
            }
            Section {
                Picker("Language", selection: $store.language) {
                    ForEach(MnemonicLanguage.allCases) { Text($0.title).tag($0) }
                }.disabled(store.mnemonic != nil)
            } header: { Text("Dictionary") } footer: {
                Text("Choose the language of your recovery words. Changing it clears unimported words.")
            }
            if store.mnemonic == nil {
                Section("Add Recovery Words") {
                    TextField("Enter a word or paste a mnemonic", text: $store.input, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($inputFocused)
                        .onSubmit { store.addInput() }
                        .accessibilityIdentifier("mnemonicInput")
                    Button("Add Words", systemImage: "plus.circle") {
                        store.addInput()
                        inputFocused = false
                    }
                    .disabled(store.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    ForEach(store.suggestions, id: \.self) { word in
                        Button(word) { store.addSuggestion(word) }
                            .disabled(store.words.count >= 24)
                            .accessibilityHint("Add this recovery word")
                    }
                }
                Section("BIP39 passphrase") {
                    SecureField("BIP39 passphrase (if used)", text: $store.passphraseEntry)
                    Text("Leave blank if none. Every passphrase opens a different wallet; it cannot be checked for correctness.").font(.footnote)
                    Text("Previous WalletManager versions used a different derivation. Recover those keys explicitly in Advanced; the same words can produce a different wallet.").font(.footnote)
                }
                Section("Word Count: \(store.words.count)") { wordRows }
            } else {
                Section {
                    DisclosureGroup("Recovery Words") { wordRows }
                } footer: { Text("Only reveal these words in a private place.") }
            }
            Section {
                if !store.message.isEmpty {
                    Label(store.message, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red).accessibilityIdentifier("entryError")
                }
                if !store.words.isEmpty {
                    switch store.validation {
                    case .success:
                        Label("Valid mnemonic checksum", systemImage: "checkmark.shield")
                    case .failure(let error):
                        Label(error.localizedDescription, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                } else { Text("Enter 12, 15, 18, 21 or 24 words in their original order.").foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Mnemonic Input")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if store.mnemonic == nil {
                    Button("Import", systemImage: "checkmark") { inputFocused = false; store.importMnemonic() }
                        .disabled(!store.canImport)
                        .walletAction(prominent: true)
                        .accessibilityIdentifier("importMnemonic")
                } else {
                    Button("Open Accounts", systemImage: "wallet.bifold") { openKeys() }
                        .walletAction(prominent: true)
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                if store.mnemonic == nil && (!store.words.isEmpty || !store.input.isEmpty) {
                    Button("Reset", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Button("Done", systemImage: "keyboard.chevron.compact.down") { inputFocused = false }
            }
        }
        .alert("Reset recovery words?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { store.resetEntry() }
            Button("Cancel", role: .cancel) { }
        }
    }
    @ViewBuilder private var wordRows: some View {
        ForEach(Array(store.words.enumerated()), id: \.offset) { index, word in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(index + 1).").monospacedDigit().foregroundStyle(.secondary)
                Text(word).textSelection(.enabled)
                Spacer(minLength: 0)
                if store.mnemonic == nil {
                    Button { store.words.remove(at: index) } label: {
                        Image(systemName: "minus.circle").frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove word \(index + 1)")
                }
            }
        }
    }
}
