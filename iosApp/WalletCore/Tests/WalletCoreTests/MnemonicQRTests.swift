import XCTest
import CoreImage
import CoreImage.CIFilterBuiltins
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
    func testSeedQRCreationPublicVectors() throws {
        for (count, last, suffix) in [(12, "about", "0003"), (24, "art", "0102")] {
            let mnemonic = try Mnemonic(words: Array(repeating: "abandon", count: count - 1) + [last], language: .english)
            let standard = try SeedQR.standard(mnemonic, language: .english)
            XCTAssertEqual(standard, String(repeating: "0000", count: count - 1) + suffix)
            XCTAssertEqual(try MnemonicQR(payload: standard).mnemonic.entropy, mnemonic.entropy)
            XCTAssertEqual(try SeedQR.compact(mnemonic, language: .english), Data(repeating: 0, count: count / 3 * 4))
        }
    }
    func testSeedQRRejectsUnsupportedLengthsAndLanguages() throws {
        for (count, last) in [(15, "address"), (18, "agent"), (21, "admit")] {
            let mnemonic = try Mnemonic(words: Array(repeating: "abandon", count: count - 1) + [last], language: .english)
            XCTAssertThrowsError(try SeedQR.standard(mnemonic, language: .english))
            XCTAssertThrowsError(try SeedQR.compact(mnemonic, language: .english))
        }
        for language in [MnemonicLanguage.portuguese, .spanish] {
            let mnemonic = try Mnemonic(words: Array(repeating: language.words[0], count: 11) + [language.words[3]], language: language)
            XCTAssertThrowsError(try SeedQR.standard(mnemonic, language: language))
            XCTAssertThrowsError(try SeedQR.compact(mnemonic, language: language))
        }
    }

    func testCompactQRDescriptorsPreserveBinaryEntropy() throws {
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]), options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        for size in [16, 32] {
            for entropy in [Data(repeating: 0, count: size), Data((0..<size).map { UInt8(truncatingIfNeeded: $0 * 17 + 128) }), Data(repeating: 49, count: size)] {
                let filter = CIFilter.barcodeGenerator()
                filter.barcodeDescriptor = try XCTUnwrap(CIQRCodeDescriptor(payload: SeedQR.compactCodewords(entropy),
                    symbolVersion: size == 16 ? 1 : 2, maskPattern: 0, errorCorrectionLevel: .levelL))
                let code = try XCTUnwrap(filter.outputImage)
                let padded = code.composited(over: CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -4, dy: -4)))
                    .transformed(by: CGAffineTransform(scaleX: 8, y: 8))
                let feature = try XCTUnwrap(detector.features(in: padded).first as? CIQRCodeFeature)
                let descriptor = try XCTUnwrap(feature.symbolDescriptor as? CIQRCodeDescriptor)
                let result = try MnemonicQR(compactCodewords: descriptor.errorCorrectedPayload, version: descriptor.symbolVersion)
                XCTAssertEqual(result.mnemonic.entropy, entropy)
                XCTAssertEqual(result.mnemonic.words.count, size == 16 ? 12 : 24)
            }
        }
    }
    func testCompactDescriptorRejectsMalformedLengthsAndModes() {
        for data in [Data(), Data([0x41]), Data([0x41, 0x10]), Data([0x21, 0x00]), Data([0x71, 0x00])] {
            XCTAssertThrowsError(try MnemonicQR(compactCodewords: data, version: 1))
        }
        XCTAssertThrowsError(try MnemonicQR(compactEntropy: Data(repeating: 0, count: 17)))
        XCTAssertThrowsError(try MnemonicQR(compactCodewords: Data(), version: 0))
    }

}
