import XCTest
@testable import WalletCore

final class AccountStandardsTests: XCTestCase {
    struct Fixture: Decodable {
        let bip39: [Words], bip32: [Chain]
        struct Words: Decodable { let language: String, mnemonic: String, passphrase: String, entropyHex: String, seedHex: String; let privateKey: String? }
        struct Chain: Decodable { let seedHex: String, path: String, publicKey: String, privateKey: String }
    }
    func testSharedOfficialStandards() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("test-vectors/account-standards.json")
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        for v in fixture.bip39 {
            let lang: MnemonicLanguage = v.language == "Portuguese" ? .portuguese : (v.language == "Spanish" ? .spanish : .english)
            let mnemonic = try Mnemonic(words: v.mnemonic.components(separatedBy: " "), language: lang)
            let seed = WalletDerivation.bip39Seed(mnemonic, passphrase: v.passphrase)
            XCTAssertEqual(seed.hexValue, v.seedHex); XCTAssertEqual(mnemonic.entropy.hexValue, v.entropyHex)
            if let expected = v.privateKey { XCTAssertEqual(try WalletDerivation(seed: seed).extended(path: "m", privateKey: true), expected) }
        }
        for v in fixture.bip32 {
            let engine = try WalletDerivation(seed: Data(stride(from: 0, to: v.seedHex.count, by: 2).map { i in let start = v.seedHex.index(v.seedHex.startIndex, offsetBy: i); return UInt8(v.seedHex[start..<v.seedHex.index(start, offsetBy: 2)], radix: 16)! }))
            XCTAssertEqual(try engine.extended(path: v.path), v.publicKey)
            XCTAssertEqual(try engine.extended(path: v.path, privateKey: true), v.privateKey)
        }
        XCTAssertEqual(fixture.bip39.count, 78); XCTAssertEqual(fixture.bip32.count, 17)
    }
}
private extension Data { var hexValue: String { map { String(format: "%02x", $0) }.joined() } }
