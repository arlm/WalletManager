import XCTest
@testable import WalletCore

final class ProjectWorkflowTests: XCTestCase {
    func fixture() throws -> [String: Any] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("test-vectors/projects-watch.json"))) as! [String: Any]
    }
    func testSharedInvoicesMigrationAndDescriptors() throws {
        let f = try fixture()
        let mnemonic = try Mnemonic(words: (f["mnemonic"] as! String).split(separator: " ").map(String.init), language: .english)
        let engine = try WalletDerivation(seed: WalletDerivation.bip39Seed(mnemonic))
        let raw = try JSONSerialization.data(withJSONObject: f["metadata"]!)
        let accounts = try AccountMetadata.decode(raw, walletId: engine.walletId, testnet: false)
        XCTAssertEqual(accounts[0].workflow?.invoices[0].amountSats,123456789)
        let (next,address) = try accounts[0].invoicing(engine: engine,testnet:false,label:"Invoice 2",amount:"",createdAt:1700000000001)
        XCTAssertEqual(next.nextAddressIndex,2); XCTAssertEqual(next.workflow?.invoices.count,2)
        XCTAssertNotEqual(address,try engine.derive(path:"m/84'/0'/0'/0/0").native)
        XCTAssertEqual(next.workflow?.invoices[0].uri(address:"reference"),"bitcoin:reference?amount=1.23456789")
        XCTAssertEqual(try AccountMetadata.merge([next],[accounts[0]])[0].workflow?.invoices.count,2)
        XCTAssertTrue(try next.exportLabels(engine:engine,testnet:false).contains("\"type\":\"addr\""))
        let descriptors = try WatchDescriptor.export(engine:engine,testnet:false,account:0)
        XCTAssertEqual(descriptors,f["descriptors"] as! [String])
        XCTAssertEqual(try WatchDescriptor.checksum("raw(deadbeef)"),"89f8spxm")
        let pair = try WatchDescriptor.pair(descriptors[0],descriptors[1],testnet:false)
        let addresses = f["addresses"] as! [[String]]
        for branch in 0...1 { for (n,index) in [0,1,25].enumerated() { XCTAssertEqual(try pair[branch].address(index),addresses[branch][n]) } }
        XCTAssertThrowsError(try WatchDescriptor(descriptors[0],testnet:true))
        XCTAssertThrowsError(try WatchDescriptor.pair(descriptors[0],descriptors[0],testnet:false))
        for value in ["1.2","-1","01","1e8","2100000000000001"] { XCTAssertThrowsError(try parseSatoshis(value)) }
        let watchRaw = try JSONSerialization.data(withJSONObject:f["watch"]!)
        let watch = try WatchAccountMetadata.decode(watchRaw,testnet:false)
        XCTAssertEqual(watch.through,[25,0]); XCTAssertThrowsError(try WatchAccountMetadata.decode(watchRaw,testnet:true))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        let store = WatchAccountFileStore(directory:directory,testnet:false)
        let saved = try store.save(expected:nil,metadata:watch)
        XCTAssertEqual(try store.load(),saved); XCTAssertThrowsError(try store.save(expected:nil,metadata:watch))
    }
    func testChainScanCrossesUnusedGapAndNeverApprovesPendingOrMissingData() async throws {
        let f = try fixture(), descriptors = f["descriptors"] as! [String]
        let pair = try WatchDescriptor.pair(descriptors[0],descriptors[1],testnet:false)
        let paid = try pair[0].address(25)
        let get: @Sendable (URL) async throws -> Data = { url in
            let path = url.path
            if path.hasSuffix("block-height/0") { return Data(ChainReader.genesis[0].utf8) }
            if path.hasSuffix("blocks/tip/hash") { return Data(String(repeating:"a",count:64).utf8) }
            if path.hasSuffix("blocks/tip/height") { return Data("800000".utf8) }
            let address = url.lastPathComponent
            let amount = address == paid ? 1000 : 0
            return try JSONSerialization.data(withJSONObject:["address":address,"chain_stats":["funded_txo_sum":amount,"spent_txo_sum":0,"tx_count":amount > 0 ? 1:0],"mempool_stats":["funded_txo_sum":0,"spent_txo_sum":0,"tx_count":0]])
        }
        let result = try await ChainReader.scan(pair:pair,endpoint:"https://example.com/api",through:[25,0],get:get)
        XCTAssertEqual(try AccountMetadata.decode(JSONSerialization.data(withJSONObject: f["metadata"]!), walletId: (f["metadata"] as! [String:Any])["walletId"] as! String, testnet:false)[0].workflow!.invoices[0].paymentState(result.rows.first { $0.address == paid }), "partial")
        XCTAssertEqual(result.confirmed,1000); XCTAssertFalse(result.canClose(openInvoices:0))
        XCTAssertGreaterThan(result.rows.filter { $0.branch == 0 }.count,25)
        let empty = ChainSnapshot(endpoint:"",tip:"",height:1,checkedAt:Date(),confirmed:0,unconfirmed:0,pending:false,rows:[])
        XCTAssertTrue(empty.canClose(openInvoices:0)); XCTAssertFalse(empty.canClose(openInvoices:1)); XCTAssertFalse(empty.canClose(openInvoices:0,now:Date().addingTimeInterval(61)))
        let pending = ChainSnapshot(endpoint:"",tip:"",height:1,checkedAt:Date(),confirmed:0,unconfirmed:0,pending:true,rows:[])
        XCTAssertFalse(pending.canClose(openInvoices:0))
        do { _ = try await ChainReader.scan(pair:pair,endpoint:"https://example.com/api",through:[25,0],get:{ _ in throw DerivationError.invalid("offline") }); XCTFail("Offline cannot return a zero snapshot") } catch {}
    }
}
