import XCTest
@testable import WalletCore

final class MnemonicQRTests: XCTestCase {
    func testSharedPublicVectors() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        struct Vector: Decodable { let text: String; let entropyHex: String }
        let vectors = try JSONDecoder().decode([Vector].self, from: Data(contentsOf: root.appendingPathComponent("test-vectors/qr-mnemonics.json")))
        for vector in vectors {
            let result = try MnemonicQR(payload: vector.text.precomposedStringWithCanonicalMapping.uppercased())
            XCTAssertEqual(result.mnemonic.entropy.map { String(format: "%02x", $0) }.joined(), vector.entropyHex)
        }
    }
    func testNumericSeedQR() throws {
        XCTAssertEqual(try MnemonicQR(payload: String(repeating: "0000", count: 11) + "0003").mnemonic.entropy, Data(repeating: 0, count: 16))
        XCTAssertEqual(try MnemonicQR(payload: String(repeating: "0000", count: 23) + "0102").mnemonic.entropy, Data(repeating: 0, count: 32))
    }
    func testRejectsMalformedAndInvalidChecksum() {
        for payload in ["", "https://example.com", String(repeating: "0000", count: 12), String(repeating: "2048", count: 12), String(repeating: "abandon ", count: 12), String(repeating: "a", count: 4097)] {
            XCTAssertThrowsError(try MnemonicQR(payload: payload))
        }
    }
}
