import Foundation
import CryptoKit
import P256K

public enum MnemonicLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "English", portuguese = "Portuguese", spanish = "Spanish"
    public var id: String { rawValue }
    public var title: String {
        switch self { case .english: "English"; case .portuguese: "Português"; case .spanish: "Español" }
    }
    public var words: [String] {
        guard let url = Bundle.module.url(forResource: rawValue, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").map(String.init)
    }
}
public enum WalletError: LocalizedError {
    case invalidLength, unknownWord, checksum, entropyLength
    public var errorDescription: String? {
        switch self {
        case .invalidLength: "Enter 12, 15, 18, 21 or 24 words."
        case .unknownWord: "A word is not in the selected dictionary."
        case .checksum: "The mnemonic checksum is invalid."
        case .entropyLength: "Android-compatible HD roots require a 24-word mnemonic (32 bytes of entropy)."
        }
    }
}
public struct Mnemonic: Sendable {
    public let words: [String]
    public let entropy: Data
    public let bits: String
    public init(words: [String], language: MnemonicLanguage) throws {
        guard [12,15,18,21,24].contains(words.count) else { throw WalletError.invalidLength }
        let normalized = words.map { $0.lowercased().decomposedStringWithCompatibilityMapping }
        let indices = Dictionary(uniqueKeysWithValues: language.words.enumerated().map { ($0.element.decomposedStringWithCompatibilityMapping, $0.offset) })
        var bits = ""
        for word in normalized {
            guard let index = indices[word] else { throw WalletError.unknownWord }
            let binary = String(index, radix: 2)
            bits += String(repeating: "0", count: 11 - binary.count) + binary
        }
        let checksumLength = words.count / 3
        let entropyBits = Array(bits.dropLast(checksumLength))
        let entropy = Data(stride(from: 0, to: entropyBits.count, by: 8).map {
            UInt8(String(entropyBits[$0..<$0+8]), radix: 2)!
        })
        let hashBits = SHA256.hash(data: entropy).map { String(repeating: "0", count: 8 - String($0, radix: 2).count) + String($0, radix: 2) }.joined()
        guard bits.suffix(checksumLength) == hashBits.prefix(checksumLength) else { throw WalletError.checksum }
        self.words = normalized; self.entropy = entropy; self.bits = bits
    }
}
public struct RootKeys: Sendable {
    private let key: Data
    private let chain: Data
    private let publicKey: Data
    /// Accepts BIP32 seed bytes. Android compatibility callers pass mnemonic entropy.
    public init(seed: Data) throws {
        guard (16...64).contains(seed.count) else { throw WalletError.entropyLength }
        let digest = Data(HMAC<SHA512>.authenticationCode(for: seed, using: SymmetricKey(data: Data("Bitcoin seed".utf8))))
        key = digest.prefix(32); chain = digest.suffix(32)
        publicKey = try P256K.Signing.PrivateKey(dataRepresentation: key).publicKey.dataRepresentation
    }
    public init(androidMnemonic: Mnemonic) throws {
        guard androidMnemonic.entropy.count == 32 else { throw WalletError.entropyLength }
        try self.init(seed: androidMnemonic.entropy)
    }
    public func extended(privateKey: Bool, testnet: Bool) -> String {
        let version: [UInt8] = privateKey ? (testnet ? [4,53,131,148] : [4,136,173,228]) : (testnet ? [4,53,135,207] : [4,136,178,30])
        let payload = Data(version) + Data(repeating: 0, count: 9) + chain + (privateKey ? Data([0]) + key : publicKey)
        return Self.base58Check(payload)
    }
    public static func base58Check(_ payload: Data) -> String {
        let checksum = SHA256.hash(data: Data(SHA256.hash(data: payload)))
        let bytes = [UInt8](payload + checksum.prefix(4))
        let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")
        var digits = [Int](repeating: 0, count: 1)
        for byte in bytes {
            var carry = Int(byte)
            for i in digits.indices { carry += digits[i] * 256; digits[i] = carry % 58; carry /= 58 }
            while carry > 0 { digits.append(carry % 58); carry /= 58 }
        }
        return String(repeating: "1", count: bytes.prefix(while: { $0 == 0 }).count) + String(digits.reversed().map { alphabet[$0] })
    }
}
