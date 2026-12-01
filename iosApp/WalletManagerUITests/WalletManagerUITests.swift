import XCTest

final class WalletManagerUITests: XCTestCase {
    private func startApp(dark: Bool = false, largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        if dark { app.launchArguments += ["-AppleInterfaceStyle", "Dark"] }
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        return app
    }
    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func enterWords(_ phrase: String, app: XCUIApplication) {
        let input = app.textFields["mnemonicInput"].exists ? app.textFields["mnemonicInput"] : app.textViews["mnemonicInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText(phrase)
        app.buttons["Add Words"].tap()
    }
    // Seed Simulator Photos with the public vector using docs/QR_IMPORT.md before running.
    func testQRImageReviewAndImport() {
        let app = startApp()
        app.buttons["Scan QR-Code"].firstMatch.tap()
        app.buttons["qrPhotoPicker"].tap()
        let asset = app.images.matching(NSPredicate(format: "label BEGINSWITH[c] 'Photo,' OR label BEGINSWITH[c] 'Foto,'")).firstMatch
        XCTAssertTrue(asset.waitForExistence(timeout: 45))
        capture(app, name: "qr-system-photo-picker")
        asset.tap()
        XCTAssertTrue(app.staticTexts["scanReview"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["confirmScanImport"].exists)
        capture(app, name: "qr-image-import-review")
        app.buttons["confirmScanImport"].tap()
        XCTAssertTrue(app.buttons["View Keys"].waitForExistence(timeout: 5))
        app.buttons["View Keys"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '24-word'")).firstMatch.waitForExistence(timeout: 5))
    }
    func testImportPublicMnemonicAndShowRootQR() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 23).joined(separator: " ") + " art", app: app)
        // Import is in the system toolbar, reachable without scrolling past 24 words.
        let importButton = app.buttons["importMnemonic"]
        XCTAssertTrue(importButton.isHittable)
        importButton.tap()
        app.buttons["View Keys"].tap()
        app.buttons["Private Key"].tap()
        XCTAssertTrue(app.staticTexts["privateRootKey"].exists)
        XCTAssertTrue(app.staticTexts["privateRootKey"].label.hasPrefix("xprv"))
        app.buttons["Testnet"].tap()
        XCTAssertTrue(app.staticTexts["privateRootKey"].label.hasPrefix("tprv"))
        app.buttons["Mainnet"].tap()
        capture(app, name: "root-keys-light")
        app.buttons["Show Private Key QR Code"].tap()
        XCTAssertTrue(app.images["Wallet key QR code"].waitForExistence(timeout: 5))
        capture(app, name: "public-vector-root-qr")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Show Private Key QR Code"].waitForExistence(timeout: 5))
    }
    func testInvalidWordsAndResetConfirmation() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords("notaword", app: app)
        XCTAssertTrue(app.otherElements["entryError"].exists || app.staticTexts["entryError"].exists)
        XCTAssertFalse(app.buttons["importMnemonic"].isEnabled)
        app.buttons["Reset"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Reset"].exists)
        app.buttons["Reset"].tap()
        app.buttons.matching(identifier: "Reset").allElementsBoundByIndex.last!.tap()
        XCTAssertFalse(app.buttons["importMnemonic"].isEnabled)
    }
    func testDarkAppearanceAndLargestTextEmptyState() throws {
        let app = startApp(dark: true, largeText: true)
        capture(app, name: "sidebar-dark-largest-text")
        let wallet = app.buttons["HD Wallet"]
        for _ in 0..<8 {
            if wallet.exists && wallet.isHittable { break }
            app.swipeUp()
        }
        wallet.tap()
        XCTAssertTrue(app.staticTexts["No Wallet Imported"].waitForExistence(timeout: 5))
        capture(app, name: "empty-wallet-dark-largest-text")
        try app.performAccessibilityAudit(for: [.textClipped, .hitRegion])
        app.buttons["Enter Mnemonic"].tap()
        XCTAssertTrue(app.buttons["importMnemonic"].waitForExistence(timeout: 5))
    }
}
