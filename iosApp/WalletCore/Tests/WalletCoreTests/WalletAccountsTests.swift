import XCTest
@testable import WalletCore

final class WalletAccountsTests: XCTestCase {
    func testUnicodeScalarLabelLimit() throws {
        let name = String(repeating: "👛", count: 60)
        XCTAssertEqual(cleanLabel(name + "extra"), name)
        XCTAssertEqual(try WalletAccount(index: 0, name: name).name, name)
    }
    func engine() throws -> WalletDerivation {
        let mnemonic = try Mnemonic(words: Array(repeating: "abandon", count: 11) + ["about"], language: .english)
        return try WalletDerivation(seed: WalletDerivation.bip39Seed(mnemonic))
    }
    func testSharedMetadataAndCard() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("test-vectors/account-metadata.json")
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let engine = try engine()
        XCTAssertEqual(try engine.walletId, fixture["walletId"] as? String)
        XCTAssertEqual(try engine.fingerprint, fixture["fingerprint"] as? String)
        var account = try WalletAccount(index: 0, name: "Freelas")
        for (i, label) in ["Invoice 1", "Invoice 2"].enumerated() {
            let (next, address) = try account.issuing(engine: engine, testnet: false, label: label)
            account = next; XCTAssertEqual(address, (fixture["addresses"] as! [String])[i])
        }
        XCTAssertEqual(try account.recoveryCard(engine: engine, testnet: false, usesPassphrase: false), fixture["card"] as? String)
        let raw = try JSONSerialization.data(withJSONObject: fixture["metadata"]!)
        XCTAssertEqual(try AccountMetadata.decode(raw, walletId: engine.walletId, testnet: false), [account])
        XCTAssertThrowsError(try AccountMetadata.decode(raw, walletId: engine.walletId, testnet: true))
        XCTAssertThrowsError(try AccountMetadata.decode(raw, walletId: "another wallet", testnet: false))
        XCTAssertFalse(matchesReferenceAddress("bc1qtest", "BC1qtest"))
    }
    func testPersistenceStaleWritesAllLabelsAndMonotonicImport() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try engine(), id = try engine.walletId
        let store = AccountFileStore(directory: directory, walletId: id, testnet: false)
        let fresh = try WalletAccount(index: 0, name: "Freelas")
        try store.save(expected: [], accounts: [fresh])
        var account = fresh
        for i in 0..<25 { account = try account.issuing(engine: engine, testnet: false, label: "Invoice \(i)").0 }
        try store.save(expected: [fresh], accounts: [account])
        XCTAssertEqual(try AccountFileStore(directory: directory, walletId: id, testnet: false).load(), [account])
        XCTAssertThrowsError(try store.save(expected: [fresh], accounts: [fresh]))
        XCTAssertThrowsError(try store.save(expected: [account], accounts: [fresh]))
        let older = try AccountMetadata(walletId: id, testnet: false, accounts: [fresh]).encoded()
        XCTAssertEqual(try store.importing(older), [account])
        var conflicting = account; conflicting.recent[0] = ReceiveRecord(index: 0, label: "Other")
        XCTAssertThrowsError(try AccountMetadata.merge([account], [conflicting]))
        let file = directory.appendingPathComponent("mainnet-\(id).json")
        try Data("{".utf8).write(to: file)
        XCTAssertThrowsError(try store.load())
    }
    func testWriteFailureAndInvalidSchema() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: directory); defer { try? FileManager.default.removeItem(at: directory) }
        let store = AccountFileStore(directory: directory, walletId: "id", testnet: false)
        XCTAssertThrowsError(try store.save(expected: [], accounts: [WalletAccount(index: 0, name: "Work")]))
        for next in [-1, 0x80000000] { XCTAssertThrowsError(try WalletAccount(index: 0, name: "Work", nextAddressIndex: next)) }
        XCTAssertThrowsError(try WalletAccount(index: 0, name: "Work", nextAddressIndex: 0, recent: [ReceiveRecord(index: 0, label: "")]))
    }
}
