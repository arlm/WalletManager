import XCTest
final class WalletManagerUITests: XCTestCase {
    func testImportPublicMnemonicAndShowRootQR() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Enter Mnemonic"].tap()
        let input = app.textFields["mnemonicInput"].exists ? app.textFields["mnemonicInput"] : app.textViews["mnemonicInput"]
        input.tap()
        input.typeText(Array(repeating: "abandon", count: 23).joined(separator: " ") + " art")
        app.buttons["Add Words"].tap()
        let importButton = app.buttons["importMnemonic"]
        for _ in 0..<12 {
            if importButton.exists && importButton.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        importButton.tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["HD Wallet"].tap()
        app.buttons["Private Key"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'xprv'")).firstMatch.exists)
        app.buttons["Show Private Key QR Code"].tap()
        XCTAssertTrue(app.images["Wallet key QR code"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.lifetime = .keepAlways
        add(attachment)
    }
}
