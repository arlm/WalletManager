import XCTest
@testable import WalletCore

final class DerivationTests: XCTestCase {
    struct Vectors: Decodable {
        let mnemonic: String, seedHex: String
        let accounts: [Account]
        let children: [Child]
        struct Account: Decodable {
            let purpose: Int, testnet: Bool, change: Int, start: Int
            let accountPath: String, privateKey: String, publicKey: String, path: String, address: String
            let publicHex: String, wif: String, script: String, nestedScript: String, scriptSig: String
        }
        struct Child: Decodable { let language: String, count: Int, index: Int, path: String, mnemonic: String }
    }
    func testSharedPublicDerivationVectors() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: root.appendingPathComponent("test-vectors/derivation.json")))
        let mnemonic = try Mnemonic(words: vectors.mnemonic.split(separator: " ").map(String.init), language: .english)
        let seed = WalletDerivation.bip39Seed(mnemonic)
        XCTAssertEqual(seed.map { String(format: "%02x",$0) }.joined(),vectors.seedHex)
        let engine = try WalletDerivation(seed: seed)
        for v in vectors.accounts {
            let batch = try engine.account(purpose: v.purpose, testnet: v.testnet, change: v.change, start: v.start, count: 1)
            XCTAssertEqual(batch.path,v.accountPath); XCTAssertEqual(batch.privateKey,v.privateKey); XCTAssertEqual(batch.publicKey,v.publicKey)
            let key = try XCTUnwrap(batch.addresses.first)
            XCTAssertEqual(key.path,v.path); XCTAssertEqual(key.publicHex,v.publicHex); XCTAssertEqual(key.wif,v.wif)
            XCTAssertEqual(v.purpose == 44 ? key.legacy : (v.purpose == 49 ? key.nested : key.native),v.address)
            XCTAssertEqual(key.script,v.script); XCTAssertEqual(key.nestedScript,v.nestedScript); XCTAssertEqual(key.scriptSig,v.scriptSig)
        }
        for v in vectors.children {
            let language: MnemonicLanguage = v.language == "English" ? .english : (v.language == "Español" ? .spanish : .portuguese)
            let child = try engine.child(language: language,count: v.count,index: v.index)
            XCTAssertEqual(child.path,v.path); XCTAssertEqual(child.mnemonic,v.mnemonic)
            _ = try Mnemonic(words: child.mnemonic.split(separator: " ").map(String.init),language: language)
        }
    }
    func testInvalidPathsAndBounds() throws {
        let engine = try WalletDerivation(seed: Data(repeating: 0,count: 32))
        for path in ["m//0","m/-1","m/2147483648","m/0h","x/0","m/1.2"] { XCTAssertThrowsError(try engine.derive(path: path)) }
        for count in [0,101,Int.max] { XCTAssertThrowsError(try engine.account(purpose: 84,count: count)) }
        XCTAssertThrowsError(try engine.account(purpose: 85))
        XCTAssertThrowsError(try engine.account(purpose: 44,change: 2))
        XCTAssertThrowsError(try engine.account(purpose: 49,start: 2147483647,count: 2))
        for count in [13,25] { XCTAssertThrowsError(try engine.child(count: count)) }
        XCTAssertThrowsError(try engine.child(index: -1))
    }
    func testPassphraseAndCompatibilityModes() throws {
        let mnemonic = try Mnemonic(words: Array(repeating: "abandon",count: 11) + ["about"],language: .english)
        let seed = WalletDerivation.bip39Seed(mnemonic,passphrase: "TREZOR")
        XCTAssertEqual(seed.map { String(format: "%02x",$0) }.joined(),"c55257c360c07c72029aebc1b53c05ed0362ada38ead3e3e9efa3708e53495531f09a6987599d18264c1e1c92f2cf141630c7a3c4ab7c81b2f001698e7463b04")
        let standard = try WalletDerivation(seed: WalletDerivation.bip39Seed(mnemonic))
        let compatibility = try WalletDerivation(seed: mnemonic.entropy)
        XCTAssertNotEqual(try standard.account(purpose: 84).publicKey,try compatibility.account(purpose: 84).publicKey)
        XCTAssertEqual(WalletDerivation.bip39Seed(mnemonic,passphrase: "é"),WalletDerivation.bip39Seed(mnemonic,passphrase: "e\u{301}"))
    }
    func testRIPEMD160PublicVectors() {
        for (text,expected) in [("","9c1185a5c5e9fc54612808977ee8f548b2258d31"),("a","0bdc9d2d256b3ee9daae347be6f4dc835a467ffe"),("abc","8eb208f7e05d987a9b044a8e98c6b087f15a0bfc"),(String(repeating:"a",count:1000000),"52783243c1697bdbe16d37f97f68f08325dc1528")] {
            XCTAssertEqual(RIPEMD160.hash(Data(text.utf8)).map { String(format: "%02x",$0) }.joined(),expected)
        }
    }
}
