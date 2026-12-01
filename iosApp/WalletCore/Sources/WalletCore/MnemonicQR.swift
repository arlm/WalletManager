import Foundation

public enum MnemonicQRError: LocalizedError {
    case invalid
    public var errorDescription: String? { "QR must contain a valid recovery phrase or numeric SeedQR. Check the word count, dictionary and checksum." }
}

/// Validated in-memory import candidate. No persistence or secret-bearing error messages.
public struct MnemonicQR: Sendable {
    public let language: MnemonicLanguage
    public let mnemonic: Mnemonic
    public init(payload: String) throws {
        guard payload.utf8.count <= 4096 else { throw MnemonicQRError.invalid }
        let text = payload.decomposedStringWithCompatibilityMapping.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty && text.utf8.allSatisfy({ (48...57).contains($0) }) {
            guard text.count == 48 || text.count == 96 else { throw MnemonicQRError.invalid }
            let digits = Array(text)
            var words: [String] = []
            let dictionary = MnemonicLanguage.english.words
            for offset in stride(from: 0, to: digits.count, by: 4) {
                guard let index = Int(String(digits[offset..<offset+4])), index < dictionary.count else { throw MnemonicQRError.invalid }
                words.append(dictionary[index])
            }
            guard let mnemonic = try? Mnemonic(words: words, language: .english) else { throw MnemonicQRError.invalid }
            self.language = .english; self.mnemonic = mnemonic
            return
        }
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        for language in MnemonicLanguage.allCases {
            if let mnemonic = try? Mnemonic(words: words, language: language) {
                self.language = language; self.mnemonic = mnemonic
                return
            }
        }
        throw MnemonicQRError.invalid
    }
}
