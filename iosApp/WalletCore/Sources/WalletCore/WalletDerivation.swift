import Foundation
import CryptoKit
import P256K

public enum DerivationError: LocalizedError {
    case invalid(String)
    public var errorDescription: String? { if case .invalid(let message) = self { message } else { nil } }
}

/// Offline private BIP32 derivation with explicit seed bytes.
public struct WalletDerivation {
    private struct Node {
        let key: Data, chain: Data
        var depth: UInt8 = 0
        var fingerprint = Data(repeating: 0, count: 4)
        var index: UInt32 = 0
        func pub() throws -> Data { try P256K.Signing.PrivateKey(dataRepresentation: key).publicKey.dataRepresentation }
        func child(_ index: UInt32) throws -> Node {
            guard depth < 255 else { throw DerivationError.invalid("Path is too deep.") }
            let input = try (index >= 0x80000000 ? Data([0]) + key : pub()) + ser(index)
            let digest = mac(chain, input)
            // libsecp256k1 rejects IL >= n and zero resulting keys; do not silently change the requested path.
            let child = try P256K.Signing.PrivateKey(dataRepresentation: key).add(Array(digest.prefix(32)))
            return Node(key: child.dataRepresentation, chain: Data(digest.suffix(32)), depth: depth + 1,
                        fingerprint: Data(try hash160(pub()).prefix(4)), index: index)
        }
        func extended(_ secret: Bool, _ testnet: Bool, _ purpose: Int) throws -> String {
            let version: UInt32
            switch purpose {
            case 49: version = testnet ? (secret ? 0x044a4e28 : 0x044a5262) : (secret ? 0x049d7878 : 0x049d7cb2)
            case 84: version = testnet ? (secret ? 0x045f18bc : 0x045f1cf6) : (secret ? 0x04b2430c : 0x04b24746)
            default: version = testnet ? (secret ? 0x04358394 : 0x043587cf) : (secret ? 0x0488ade4 : 0x0488b21e)
            }
            let payload = try ser(version) + Data([depth]) + fingerprint + ser(index) + chain + (secret ? Data([0]) + key : pub())
            return RootKeys.base58Check(payload)
        }
    }
    private let master: Node
    public init(seed: Data) throws {
        guard (16...64).contains(seed.count) else { throw DerivationError.invalid("Seed must contain 16–64 bytes.") }
        let digest = mac(Data("Bitcoin seed".utf8), seed)
        let key = Data(digest.prefix(32))
        _ = try P256K.Signing.PrivateKey(dataRepresentation: key)
        master = Node(key: key, chain: Data(digest.suffix(32)))
    }
    public func extended(path: String, privateKey: Bool = false, testnet: Bool = false) throws -> String {
        try node(path).extended(privateKey, testnet, 32)
    }
    public var fingerprint: String { get throws { try hash160(master.pub()).prefix(4).hex } }
    public var walletId: String { get throws { try Data(SHA256.hash(data: master.pub() + master.chain)).hex } }
    private func node(_ path: String) throws -> Node {
        guard path.range(of: #"^m(?:/(?:0|[1-9][0-9]*)'?){0,10}$"#, options: .regularExpression) != nil else {
            throw DerivationError.invalid("Use a path such as m/84'/0'/0'/0/0 (up to 10 levels).")
        }
        return try path.split(separator: "/").dropFirst().reduce(master) { node, part in
            let hardened = part.hasSuffix("'")
            guard let index = UInt32(hardened ? part.dropLast() : part[...]), index < 0x80000000 else {
                throw DerivationError.invalid("Path index must be between 0 and 2147483647.")
            }
            return try node.child(index + (hardened ? 0x80000000 : 0))
        }
    }
    public struct Key {
        public let path: String, publicHex: String, wif: String, legacy: String, native: String, nested: String
        public let script: String, nestedScript: String, scriptSig: String
    }
    public struct Account {
        public let path: String, privateKey: String, publicKey: String
        public let addresses: [Key]
    }
    public struct Child { public let path: String, mnemonic: String }
    public func derive(path: String, testnet: Bool = false) throws -> Key {
        let node = try node(path)
        let pub = try node.pub(), hash = hash160(pub)
        let witness = Data([0,20]) + hash, scriptHash = hash160(witness)
        return Key(path: path, publicHex: pub.hex, wif: RootKeys.base58Check(Data([testnet ? 0xef : 0x80]) + node.key + Data([1])),
                   legacy: RootKeys.base58Check(Data([testnet ? 111 : 0]) + hash), native: bech32(hash, testnet),
                   nested: RootKeys.base58Check(Data([testnet ? 196 : 5]) + scriptHash), script: witness.hex,
                   nestedScript: (Data([0xa9,20]) + scriptHash + Data([0x87])).hex, scriptSig: (Data([22]) + witness).hex)
    }
    public func account(purpose: Int, testnet: Bool = false, account: Int = 0, change: Int = 0, start: Int = 0, count: Int = 5) throws -> Account {
        guard [44,49,84].contains(purpose), (0...0x7fffffff).contains(account), (0...1).contains(change),
              (0...0x7fffffff).contains(start), (1...100).contains(count), start <= 0x7fffffff - count + 1 else {
            throw DerivationError.invalid("Use valid indices, change 0 or 1, and 1–100 addresses.")
        }
        let path = "m/\(purpose)'/\(testnet ? 1 : 0)'/\(account)'", node = try node(path)
        return try Account(path: path, privateKey: node.extended(true,testnet,purpose), publicKey: node.extended(false,testnet,purpose),
                           addresses: (0..<count).map { try derive(path: "\(path)/\(change)/\(start + $0)", testnet: testnet) })
    }
    public func child(language: MnemonicLanguage = .english, count: Int = 12, index: Int = 0) throws -> Child {
        guard [12,15,18,21,24].contains(count), (0...0x7fffffff).contains(index) else {
            throw DerivationError.invalid("BIP85 supports 12, 15, 18, 21 or 24 words and index 0–2147483647.")
        }
        let code = language == .english ? 0 : (language == .spanish ? 3 : 9)
        let path = "m/83696968'/39'/\(code)'/\(count)'/\(index)'"
        let entropy = Data(mac(Data("bip-entropy-from-k".utf8), try node(path).key).prefix(count / 3 * 4))
        let bits = binary(entropy) + binary(Data(SHA256.hash(data: entropy))).prefix(count / 3)
        let chars = Array(bits), dictionary = language.words
        let words = stride(from: 0, to: chars.count, by: 11).map { dictionary[Int(String(chars[$0..<$0+11]), radix: 2)!] }
        return Child(path: path, mnemonic: words.joined(separator: " "))
    }
    public static func bip39Seed(_ mnemonic: Mnemonic, passphrase: String = "") -> Data {
        let password = Data(mnemonic.words.joined(separator: " ").decomposedStringWithCompatibilityMapping.utf8)
        let salt = Data(("mnemonic" + passphrase).decomposedStringWithCompatibilityMapping.utf8) + Data([0,0,0,1])
        var u = mac(password,salt), result = u
        for _ in 1..<2048 { u = mac(password,u); for i in 0..<64 { result[i] ^= u[i] } }
        return result
    }
}

private func ser(_ n: UInt32) -> Data { Data([UInt8(n >> 24), UInt8(truncatingIfNeeded: n >> 16), UInt8(truncatingIfNeeded: n >> 8), UInt8(truncatingIfNeeded: n)]) }
private func mac(_ key: Data, _ data: Data) -> Data { Data(HMAC<SHA512>.authenticationCode(for: data, using: SymmetricKey(data: key))) }
private func binary(_ data: Data) -> String { data.map { String(repeating: "0", count: 8 - String($0,radix: 2).count) + String($0,radix: 2) }.joined() }
private extension Data { var hex: String { map { String(format: "%02x", $0) }.joined() } }
private func hash160(_ data: Data) -> Data { RIPEMD160.hash(Data(SHA256.hash(data: data))) }
func publicWitnessAddress(_ hash: Data, _ testnet: Bool) -> String { bech32(hash, testnet) }
private func bech32(_ hash: Data, _ testnet: Bool) -> String {
    let hrp = testnet ? "tb" : "bc", ascii = Array(hrp.utf8)
    var values: [UInt32] = [0], acc: UInt32 = 0, bits = 0
    for byte in hash {
        acc = ((acc << 8) | UInt32(byte)) & 0xffff; bits += 8
        while bits >= 5 { bits -= 5; values.append((acc >> bits) & 31) }
    }
    if bits > 0 { values.append((acc << (5-bits)) & 31) }
    var chk: UInt32 = 1
    let generators: [UInt32] = [0x3b6a57b2,0x26508e6d,0x1ea119fa,0x3d4233dd,0x2a1462b3]
    for value in ascii.map({ UInt32($0 >> 5) }) + [0] + ascii.map({ UInt32($0 & 31) }) + values + Array(repeating: 0, count: 6) {
        let top = chk >> 25; chk = ((chk & 0x1ffffff) << 5) ^ value
        for i in 0..<5 where ((top >> i) & 1) != 0 { chk ^= generators[i] }
    }
    chk ^= 1
    values += (0..<6).map { (chk >> (5 * (5-$0))) & 31 }
    let alphabet = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
    return hrp + "1" + String(values.map { alphabet[Int($0)] })
}
