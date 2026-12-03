import Foundation
import CryptoKit

public enum MnemonicQRError: LocalizedError {
    case invalid
    public var errorDescription: String? { "QR must contain a valid recovery phrase, Standard SeedQR or CompactSeedQR. Check the word count, dictionary and checksum." }
}

/// Validated in-memory import candidate. No persistence or secret-bearing error messages.
public struct MnemonicQR: Sendable {
    public let language: MnemonicLanguage
    public let mnemonic: Mnemonic
    public init(compactEntropy entropy: Data) throws {
        guard [16, 32].contains(entropy.count) else { throw MnemonicQRError.invalid }
        let bits = entropy.map { String(repeating: "0", count: 8 - String($0, radix: 2).count) + String($0, radix: 2) }.joined()
        let checksum = SHA256.hash(data: entropy).map { String(repeating: "0", count: 8 - String($0, radix: 2).count) + String($0, radix: 2) }.joined()
        let chars = Array(bits + checksum.prefix(entropy.count / 4))
        let dictionary = MnemonicLanguage.english.words
        let words = stride(from: 0, to: chars.count, by: 11).map { dictionary[Int(String(chars[$0..<$0+11]), radix: 2)!] }
        self.language = .english
        self.mnemonic = try Mnemonic(words: words, language: .english)
    }

    /// Core Image / AVFoundation codewords contain headers and padding, not just entropy.
    /// Accept one BYTE segment, optional ECI, and a terminator. Never decode binary via String.
    public init(compactCodewords data: Data, version: Int) throws {
        guard (1...40).contains(version), data.count <= 4096 else { throw MnemonicQRError.invalid }
        let bytes = Array(data)
        var cursor = 0
        func read(_ count: Int) throws -> Int {
            guard cursor + count <= bytes.count * 8 else { throw MnemonicQRError.invalid }
            var value = 0
            for _ in 0..<count {
                value = (value << 1) | Int((bytes[cursor / 8] >> (7 - cursor % 8)) & 1)
                cursor += 1
            }
            return value
        }
        var mode = try read(4)
        if mode == 7 {
            let first = try read(8)
            if first & 0x80 == 0 { /* one-byte ECI */ }
            else if first & 0xc0 == 0x80 { _ = try read(8) }
            else if first & 0xe0 == 0xc0 { _ = try read(16) }
            else { throw MnemonicQRError.invalid }
            mode = try read(4)
        }
        guard mode == 4 else { throw MnemonicQRError.invalid }
        let count = try read(version < 10 ? 8 : 16)
        guard [16, 32].contains(count) else { throw MnemonicQRError.invalid }
        var entropy = Data()
        for _ in 0..<count { entropy.append(UInt8(try read(8))) }
        if cursor + 4 <= bytes.count * 8 {
            guard try read(4) == 0 else { throw MnemonicQRError.invalid }
        }
        try self.init(compactEntropy: entropy)
    }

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


public enum SeedQR {
    /// Data codewords for a single BYTE segment, including terminator and QR padding.
    /// A descriptor avoids Core Image's automatic numeric-mode optimization of digit-only bytes.
    public static func compactCodewords(_ entropy: Data) throws -> Data {
        guard [16, 32].contains(entropy.count) else { throw MnemonicQRError.invalid }
        var bits = [Int]()
        func append(_ value: Int, count: Int) {
            for shift in (0..<count).reversed() { bits.append((value >> shift) & 1) }
        }
        append(4, count: 4)
        append(entropy.count, count: 8)
        for byte in entropy { append(Int(byte), count: 8) }
        append(0, count: 4)
        var bytes = Data(stride(from: 0, to: bits.count, by: 8).map { offset in
            UInt8(bits[offset..<offset+8].reduce(0) { ($0 << 1) | $1 })
        })
        let capacity = entropy.count == 16 ? 19 : 34 // versions 1-L and 2-L
        while bytes.count < capacity { bytes.append((bytes.count - entropy.count - 2) % 2 == 0 ? 0xec : 0x11) }
        return bytes
    }

    private static func validate(_ mnemonic: Mnemonic, language: MnemonicLanguage) throws {
        guard [12, 24].contains(mnemonic.words.count) else {
            throw DerivationError.invalid("SeedQR supports 12 or 24 words.")
        }
        guard language == .english, (try? Mnemonic(words: mnemonic.words, language: .english)) != nil else {
            throw DerivationError.invalid("SeedQR uses the English wordlist.")
        }
    }
    public static func standard(_ mnemonic: Mnemonic, language: MnemonicLanguage) throws -> String {
        try validate(mnemonic, language: language)
        let indices = Dictionary(uniqueKeysWithValues: MnemonicLanguage.english.words.enumerated().map { ($0.element, $0.offset) })
        return mnemonic.words.map { String(format: "%04d", indices[$0]!) }.joined()
    }
    public static func compact(_ mnemonic: Mnemonic, language: MnemonicLanguage) throws -> Data {
        try validate(mnemonic, language: language)
        return mnemonic.entropy
    }
}
