import Foundation
import CryptoKit
import P256K

/// Public BIP84 account descriptors only. No private-key parsing or spending API.
public struct WatchDescriptor: Sendable {
    public let text: String, origin: String, xpub: String
    public let account: Int, branch: Int, testnet: Bool
    private let payload: Data
    public init(_ text: String, testnet: Bool) throws {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines); self.testnet = testnet
        let parts = self.text.split(separator: "#", omittingEmptySubsequences: false)
        guard text.count <= 512, parts.count == 2, try Self.checksum(String(parts[0])) == parts[1] else { throw DerivationError.invalid("Invalid descriptor checksum.") }
        let regex = try NSRegularExpression(pattern: #"^wpkh\(\[([a-fA-F0-9]{8})/84['h]/([01])['h]/(0|[1-9][0-9]*)['h]\]((?:xpub|tpub)[1-9A-HJ-NP-Za-km-z]+)/([01])/\*\)$"#)
        let body = String(parts[0])
        guard let match = regex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)) else { throw DerivationError.invalid("Use a public BIP84 account descriptor.") }
        func group(_ n: Int) -> String { String(body[Range(match.range(at: n), in: body)!]) }
        guard group(2) == (testnet ? "1" : "0"), let index = Int(group(3)), index <= 0x7fffffff else { throw DerivationError.invalid("Wrong network or account.") }
        origin = group(1).lowercased(); xpub = group(4); account = index; branch = Int(group(5))!
        payload = try Self.decodeBase58(xpub)
        let version: [UInt8] = testnet ? [4,53,135,207] : [4,136,178,30]
        let child = payload[9..<13].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard Array(payload.prefix(4)) == version, payload[4] == 3, child == UInt32(index) + 0x80000000,
              [2,3].contains(payload[45]) else { throw DerivationError.invalid("Invalid public account depth or index.") }
        _ = try P256K.Signing.PublicKey(dataRepresentation: payload.suffix(33), format: .compressed)
    }
    public func address(_ index: Int) throws -> String {
        guard (0...0x7fffffff).contains(index) else { throw DerivationError.invalid("Invalid address index.") }
        var pub = Data(payload.suffix(33)), chain = Data(payload[13..<45])
        for i in [branch, index] {
            let n = UInt32(i)
            let ser = Data([UInt8(n >> 24), UInt8(truncatingIfNeeded: n >> 16), UInt8(truncatingIfNeeded: n >> 8), UInt8(truncatingIfNeeded: n)])
            let digest = Data(HMAC<SHA512>.authenticationCode(for: pub + ser, using: SymmetricKey(data: chain)))
            pub = try P256K.Signing.PublicKey(dataRepresentation: pub, format: .compressed).add(Array(digest.prefix(32))).dataRepresentation
            chain = Data(digest.suffix(32))
        }
        return publicWitnessAddress(RIPEMD160.hash(Data(SHA256.hash(data: pub))), testnet)
    }
    public static func export(engine: WalletDerivation, testnet: Bool, account: Int) throws -> [String] {
        let path = WalletAccount.path(account, testnet)
        let xpub = try engine.extended(path: path, testnet: testnet)
        return try [0,1].map { branch in
            let body = "wpkh([\(try engine.fingerprint)/\(path.dropFirst(2))]\(xpub)/\(branch)/*)"
            return body + "#" + (try checksum(body))
        }
    }
    public static func pair(_ receive: String, _ change: String, testnet: Bool) throws -> [WatchDescriptor] {
        let a = try Self(receive, testnet: testnet), b = try Self(change, testnet: testnet)
        guard a.branch == 0, b.branch == 1, a.origin == b.origin, a.account == b.account, a.xpub == b.xpub else { throw DerivationError.invalid("Descriptors must belong to the same account.") }
        return [a,b]
    }
    public static func checksum(_ body: String) throws -> String {
        let input = Array("0123456789()[],'/*abcdefgh@:$%{}IJKLMNOPQRSTUVWXYZ&+-.;<=>?!^_|~ijklmnopqrstuvwxyzABCDEFGH`#\"\\ ")
        let output = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
        let generators: [UInt64] = [0xf5dee51989,0xa9fdca3312,0x1bab10e32d,0x3706b1677a,0x644d626ffd]
        var c: UInt64 = 1, cls = 0, count = 0
        func step(_ value: Int) { let top = c >> 35; c = ((c & 0x7ffffffff) << 5) ^ UInt64(value); for i in 0..<5 where ((top >> i) & 1) != 0 { c ^= generators[i] } }
        for ch in body {
            guard let pos = input.firstIndex(of: ch) else { throw DerivationError.invalid("Invalid descriptor character.") }
            step(pos & 31); cls = cls * 3 + (pos >> 5); count += 1
            if count == 3 { step(cls); cls = 0; count = 0 }
        }
        if count > 0 { step(cls) }; for _ in 0..<8 { step(0) }; c ^= 1
        return String((0..<8).map { output[Int((c >> (5 * (7-$0))) & 31)] })
    }
    private static func decodeBase58(_ text: String) throws -> Data {
        let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")
        var bytes = [Int](repeating: 0, count: 1)
        for ch in text {
            guard let digit = alphabet.firstIndex(of: ch) else { throw DerivationError.invalid("Invalid public key.") }
            var carry = digit
            for i in bytes.indices { carry += bytes[i] * 58; bytes[i] = carry & 255; carry >>= 8 }
            while carry > 0 { bytes.append(carry & 255); carry >>= 8 }
        }
        let data = Data(repeating: 0, count: text.prefix(while: { $0 == "1" }).count) + Data(bytes.reversed().map(UInt8.init))
        guard data.count == 82 else { throw DerivationError.invalid("Invalid public key size.") }
        let raw = Data(data.prefix(78))
        guard Data(SHA256.hash(data: Data(SHA256.hash(data: raw)))).prefix(4) == data.suffix(4) else { throw DerivationError.invalid("Invalid public key checksum.") }
        return raw
    }
}
