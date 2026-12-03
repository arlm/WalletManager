import XCTest
@testable import WalletCore

final class GuidedBip85Tests: XCTestCase {
    func testSharedPublicGuidedVectors() throws {
        let file = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("test-vectors/bip85-guided.json")
        let doc = try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any]
        let words = (doc["parentMnemonic"] as! String).split(separator:" ").map(String.init)
        for c in doc["cases"] as! [[String:Any]] {
            let parent = try WalletDerivation(seed:WalletDerivation.bip39Seed(Mnemonic(words:words,language:.english),passphrase:c["rootPassphrase"] as! String))
            let result = try recreateChild(parent:parent,index:c["index"] as! Int,testnet:c["testnet"] as! Bool,passphrase:c["childPassphrase"] as! String)
            XCTAssertEqual(result.mnemonic,c["mnemonic"] as? String); XCTAssertEqual(result.fingerprint,c["fingerprint"] as? String); XCTAssertEqual(result.references,c["references"] as! [String])
        }
    }
    func testSharedPortableRegistry() throws {
        let file = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("test-vectors/bip85-metadata.json")
        let parent = try WalletDerivation(seed:WalletDerivation.bip39Seed(Mnemonic(words:Array(repeating:"abandon",count:11)+["about"],language:.english)))
        let registry = try DerivedRegistry.decode(Data(contentsOf:file),walletId:parent.walletId)
        XCTAssertEqual(registry.nextIndex,2)
        for r in registry.records {
            let child = try recreateChild(parent:parent,index:r.index,testnet:r.testnet,passphrase:r.childPassphraseRequired ? "public-child-passphrase" : "")
            XCTAssertEqual(child.references,r.references)
        }
        let raw = try String(data:registry.encoded(),encoding:.utf8)!
        XCTAssertThrowsError(try DerivedRegistry.decode(Data(raw.replacingOccurrences(of:"bluewallet-bip84-en12-v1",with:"unknown").utf8),walletId:parent.walletId))
        XCTAssertThrowsError(try DerivedRegistry.decode(Data("{}".utf8),walletId:parent.walletId))
    }
    func testDurableReservationsAndRestore() throws {
        let parent = try WalletDerivation(seed:Data(repeating:1,count:32))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); defer { try? FileManager.default.removeItem(at:dir) }
        let store = try DerivedWalletStore(directory:dir,parent:parent)
        let empty = try store.load()
        let first = try store.reserve(expected:empty,name:"Viagem",testnet:false,rootPassphraseRequired:false,childPassphrase:"")
        XCTAssertThrowsError(try store.reserve(expected:empty,name:"Stale",testnet:true,rootPassphraseRequired:false,childPassphrase:""))
        let second = try store.reserve(expected:first,name:"Test",testnet:true,rootPassphraseRequired:false,childPassphrase:"public")
        XCTAssertEqual(second.records.map(\.index),[0,1]); XCTAssertEqual(try store.restore(first.encoded()).nextIndex,2)
        let restarted = try DerivedWalletStore(directory:dir,parent:parent); XCTAssertEqual(try restarted.load(),second)
        let r = second.records[1]; let recreated = try recreateChild(parent:parent,index:r.index,testnet:r.testnet,passphrase:"public")
        XCTAssertEqual(recreated.references,r.references)
        XCTAssertThrowsError(try DerivedRegistry.decode(first.encoded(),walletId:String(repeating:"0",count:64)))
    }
}
