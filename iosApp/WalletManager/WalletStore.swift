import Foundation
import Observation
import WalletCore

@Observable
final class WalletStore {
    var language = MnemonicLanguage.english {
        didSet {
            guard language != oldValue else { return }
            dictionary = language.words
            resetEntry()
        }
    }
    private(set) var dictionary = MnemonicLanguage.english.words
    var words: [String] = []
    var input = ""
    private(set) var mnemonic: Mnemonic?
    private(set) var root: RootKeys?
    var message = ""
    var passphraseEntry = ""
    private(set) var usesPassphrase = false
    private(set) var engine: WalletDerivation?

    var validation: Result<Mnemonic, Error> {
        Result { try Mnemonic(words: words, language: language) }
    }
    var canImport: Bool {
        mnemonic == nil && input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (try? validation.get()) != nil
    }
    var suggestions: [String] {
        let prefix = input.lowercased().decomposedStringWithCompatibilityMapping
        guard !prefix.isEmpty, !prefix.contains(where: \.isWhitespace) else { return [] }
        return Array(dictionary.lazy.filter { $0.hasPrefix(prefix) }.prefix(6))
    }
    func addInput() {
        let additions = input.lowercased().decomposedStringWithCompatibilityMapping.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !additions.isEmpty else { return }
        guard words.count + additions.count <= 24 else {
            message = "A mnemonic can contain at most 24 words. Remove a word to continue."
            return
        }
        guard additions.allSatisfy({ dictionary.contains($0) }) else {
            message = "A word is not in this dictionary. Check its spelling or change the language."
            return
        }
        words += additions
        input = ""
        message = ""
    }
    func addSuggestion(_ word: String) {
        guard words.count < 24 else { return }
        words.append(word)
        input = ""
        message = ""
    }
    func importMnemonic() {
        guard canImport, case .success(let mnemonic) = validation else { return }
        self.mnemonic = mnemonic
        let seed = WalletDerivation.bip39Seed(mnemonic, passphrase: passphraseEntry)
        root = try? RootKeys(seed: seed)
        engine = try? WalletDerivation(seed: seed)
        usesPassphrase = !passphraseEntry.isEmpty
        passphraseEntry = ""
        input = ""
        message = ""
    }
    func importScanned(_ candidate: MnemonicQR) {
        guard mnemonic == nil else { return }
        let originalPassphrase = passphraseEntry
        language = candidate.language
        words = candidate.mnemonic.words
        mnemonic = candidate.mnemonic
        let seed = WalletDerivation.bip39Seed(candidate.mnemonic, passphrase: originalPassphrase)
        root = try? RootKeys(seed: seed)
        engine = try? WalletDerivation(seed: seed)
        usesPassphrase = !originalPassphrase.isEmpty
        passphraseEntry = ""
        input = ""
        message = ""
    }
    func resetEntry() {
        passphraseEntry = ""
        words = []
        input = ""
        message = ""
    }
    func clear() {
        mnemonic = nil
        root = nil
        engine = nil
        usesPassphrase = false
        resetEntry()
    }
}
