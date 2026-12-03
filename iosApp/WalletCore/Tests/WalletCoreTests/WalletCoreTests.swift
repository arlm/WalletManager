import XCTest
@testable import WalletCore

final class WalletCoreTests: XCTestCase {
    func testDictionaries() {
        for language in MnemonicLanguage.allCases {
            XCTAssertEqual(language.words.count, 2048)
            XCTAssertEqual(Set(language.words).count, 2048)
        }
    }
    func testPublicZeroEntropyVectorsForEveryLength() throws {
        for (count, last) in [(12,"about"),(15,"address"),(18,"agent"),(21,"admit"),(24,"art")] {
            let mnemonic = try Mnemonic(words: Array(repeating: "abandon", count: count - 1) + [last], language: .english)
            XCTAssertEqual(mnemonic.entropy, Data(repeating: 0, count: count / 3 * 4))
        }
    }
    func testAllLanguagesAndComposedUnicode() throws {
        for language in MnemonicLanguage.allCases {
            let dictionary = language.words
            let words = Array(repeating: dictionary[0].precomposedStringWithCanonicalMapping.uppercased(), count: 11) + [dictionary[3]]
            XCTAssertEqual(try Mnemonic(words: words, language: language).entropy, Data(repeating: 0, count: 16))
        }
    }
    func testAndroidRootMatchesDirectEntropyDerivation() throws {
        let mnemonic = try Mnemonic(words: Array(repeating: "abandon", count: 23) + ["art"], language: .english)
        let compatible = try RootKeys(androidMnemonic: mnemonic)
        let direct = try RootKeys(seed: Data(repeating: 0, count: 32))
        for network in [true, false] {
            for privateKey in [true, false] {
                XCTAssertEqual(compatible.extended(privateKey: privateKey, testnet: network), direct.extended(privateKey: privateKey, testnet: network))
            }
        }
    }
    func testRejectsInvalidInput() {
        XCTAssertThrowsError(try Mnemonic(words: [], language: .english))
        XCTAssertThrowsError(try Mnemonic(words: Array(repeating: "abandon", count: 12), language: .english))
        XCTAssertThrowsError(try Mnemonic(words: Array(repeating: "unknownword", count: 12), language: .english))
    }
    func testAndroidCompatibilityRejectsShortEntropyWithoutCrashing() throws {
        let mnemonic = try Mnemonic(words: Array(repeating: "abandon", count: 11) + ["about"], language: .english)
        XCTAssertThrowsError(try RootKeys(androidMnemonic: mnemonic))
    }
    func testBIP32VectorOne() throws {
        let root = try RootKeys(seed: Data(0...15))
        XCTAssertEqual(root.extended(privateKey: false, testnet: false), "xpub661MyMwAqRbcFtXgS5sYJABqqG9YLmC4Q1Rdap9gSE8NqtwybGhePY2gZ29ESFjqJoCu1Rupje8YtGqsefD265TMg7usUDFdp6W1EGMcet8")
        XCTAssertTrue(root.extended(privateKey: true, testnet: true).hasPrefix("tprv"))
        XCTAssertTrue(root.extended(privateKey: false, testnet: true).hasPrefix("tpub"))
        XCTAssertEqual(root.extended(privateKey: true, testnet: false), "xprv9s21ZrQH143K3QTDL4LXw2F7HEK3wJUD2nW2nRk4stbPy6cq3jPPqjiChkVvvNKmPGJxWUtg6LnF5kejMRNNU3TGtRBeJgk33yuGBxrMPHi")
    }
    func testBase58CheckPublicVector() {
        XCTAssertEqual(RootKeys.base58Check(Data(repeating: 0, count: 21)), "1111111111111111111114oLvT2")
    }
}
