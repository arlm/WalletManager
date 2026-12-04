import XCTest
@testable import WalletCore

private struct ChainCase: Decodable, Sendable {
    let name: String
    let branch: Int
    let funded, spent, pendingFunded, pendingSpent, confirmed, unconfirmed: Int64
    let transactions, pendingTransactions: Int
    let payment: String
    let canClose: Bool
}
private struct ChainCases: Decodable { let expectedSats: Int64; let cases: [ChainCase] }
private actor TipSequence { var count = 0; func next() -> Int { count += 1; return count } }
final class ChainAcceptanceTests: XCTestCase {
    private func data(_ name: String) throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("test-vectors/" + name + ".json"))
    }
    private func pair() throws -> [WatchDescriptor] {
        let f = try JSONSerialization.jsonObject(with: data("projects-watch")) as! [String:Any]
        let d = f["descriptors"] as! [String]
        return try WatchDescriptor.pair(d[0],d[1],testnet:false)
    }
    private static func reply(_ c: ChainCase, _ url: URL, _ address: String, allUsed: Bool = false) throws -> Data {
        if url.path.hasSuffix("block-height/0") { return Data(ChainReader.genesis[0].utf8) }
        if url.path.hasSuffix("blocks/tip/hash") { return Data(String(repeating:"a",count:64).utf8) }
        if url.path.hasSuffix("blocks/tip/height") { return Data("800000".utf8) }
        let selected = allUsed || url.lastPathComponent == address
        return try JSONSerialization.data(withJSONObject:["address":url.lastPathComponent,
            "chain_stats":["funded_txo_sum":selected ? c.funded:0,"spent_txo_sum":selected ? c.spent:0,"tx_count":selected ? Int64(c.transactions):0],
            "mempool_stats":["funded_txo_sum":selected ? c.pendingFunded:0,"spent_txo_sum":selected ? c.pendingSpent:0,"tx_count":selected ? Int64(c.pendingTransactions):0]])
    }
    func testSharedChainStatesAndMetadataMigration() async throws {
        let f = try JSONDecoder().decode(ChainCases.self,from:data("chain-scenarios")), pair = try pair(), address = try self.pair()[0].address(0)
        for c in f.cases {
            let active = try pair[c.branch].address(0)
            let result = try await ChainReader.scan(pair:pair,endpoint:"https://example.com/api",through:[0,0],lookahead:2,get:{ url in try Self.reply(c,url,active) })
            XCTAssertEqual(result.confirmed,c.confirmed,c.name); XCTAssertEqual(result.unconfirmed,c.unconfirmed,c.name)
            XCTAssertEqual(result.canClose(openInvoices:0),c.canClose,c.name)
            let invoice = ProjectInvoice(index:0,label:"Fixture",amountSats:f.expectedSats,createdAt:0,state:"open")
            XCTAssertEqual(invoice.paymentState(result.rows.first { $0.address == address }),c.payment,c.name)
        }
        let raw = try JSONSerialization.jsonObject(with:data("projects-watch")) as! [String:Any]
        let migrated = try WatchAccountMetadata.decode(JSONSerialization.data(withJSONObject:raw["watch"]!),testnet:false)
        XCTAssertEqual(migrated.version,2); XCTAssertEqual(migrated.lookahead,20)
        var malformed = try JSONSerialization.jsonObject(with:migrated.encoded()) as! [String:Any]
        malformed["version"] = true
        XCTAssertThrowsError(try WatchAccountMetadata.decode(JSONSerialization.data(withJSONObject:malformed),testnet:false))
        var custom=migrated;custom.lookahead=40
        XCTAssertEqual(try WatchAccountMetadata.decode(custom.encoded(),testnet:false).lookahead,40)
        custom.lookahead=101;XCTAssertThrowsError(try custom.validate(testnet:false))
    }
    func testReorgAndCancelledLateResponseRejectSnapshot() async throws {
        let c = try JSONDecoder().decode(ChainCases.self,from:data("chain-scenarios")).cases[0], pair = try pair(), address = try self.pair()[0].address(0)
        let tips=TipSequence()
        do { _ = try await ChainReader.scan(pair:pair,endpoint:"https://example.com/api",through:[0,0],lookahead:2,get:{ url in
            if url.path.hasSuffix("blocks/tip/hash") { return Data(String(repeating:await tips.next()==1 ? "a":"b",count:64).utf8) }
            return try Self.reply(c,url,address)
        }); XCTFail("Changing tip cannot produce a snapshot") } catch {}
        let late=TipSequence()
        let task=Task {
            try await ChainReader.scan(pair:pair,endpoint:"https://example.com/api",through:[0,0],lookahead:2,get:{ url in
                if url.path.hasSuffix("blocks/tip/hash"), await late.next()==2 { withUnsafeCurrentTask { $0?.cancel() } }
                return try Self.reply(c,url,address)
            })
        }
        do { _ = try await task.value; XCTFail("Cancelled response cannot publish a snapshot") } catch {}
    }
    func testDiscoveryCapFailsClosed() async throws {
        let c = try JSONDecoder().decode(ChainCases.self,from:data("chain-scenarios")).cases[1], pair = try pair()
        do { _ = try await ChainReader.scan(pair:pair,endpoint:"https://example.com/api",through:[0,0],lookahead:2,get:{ url in try Self.reply(c,url,"",allUsed:true) }); XCTFail("Exhausted discovery cannot return zero") } catch {}
    }
}
