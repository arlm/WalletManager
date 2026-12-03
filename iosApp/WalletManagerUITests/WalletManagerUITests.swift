import XCTest
import CoreImage
import UIKit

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
    func testAllDerivationToolsWithPublicMnemonic() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 11).joined(separator: " ") + " about", app: app)
        app.buttons["importMnemonic"].tap()
        func open(_ name: String) {
            if !app.buttons[name].firstMatch.isHittable {
                let sidebar = app.buttons["Show Sidebar"]
                if sidebar.exists { sidebar.tap() }
                else { app.navigationBars.buttons.element(boundBy: 0).tap() }
            }
            let item = app.buttons[name].firstMatch
            for _ in 0..<6 { if item.isHittable { break }; app.swipeUp() }
            item.tap()
        }
        for (route,address) in [
            ("Accounts (BIP44)","1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA"),
            ("P2WPKH Accounts (BIP84)","bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"),
            ("Nested SegWit (BIP49)","37VucYSaXLCAsxYyAPfbSi9eh4iEcbShgf"),
            ("SegWit Keys (BIP141)","bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu")
        ] {
            open(route)
            let seedSwitch = app.switches["Standard BIP39 seed"]
            seedSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            XCTAssertEqual(seedSwitch.value as? String, "1")
            let derive = app.buttons["Derive"]
            for _ in 0..<5 { if derive.isHittable { break }; app.swipeUp() }
            derive.tap()
            let output = app.staticTexts.containing(NSPredicate(format: "label == %@",address)).firstMatch
            for _ in 0..<8 { if output.exists { break }; app.swipeUp() }
            XCTAssertTrue(output.waitForExistence(timeout: 5))
            let qrButton = app.buttons["Show Account path QR"].firstMatch
            let scriptQR = app.buttons["Show Path QR"].firstMatch
            let button = route.contains("BIP141") ? scriptQR : qrButton
            for _ in 0..<12 { if button.isHittable { break }; app.swipeDown() }
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
            capture(app,name:route + "-qr")
            app.buttons["Done"].tap()
            capture(app,name:route)
        }
        open("Child Key (BIP85)")
        let seedSwitch = app.switches["Standard BIP39 seed"]
        seedSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(seedSwitch.value as? String, "1")
        app.buttons["Generate child mnemonic"].tap()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Child mnemonic"].waitForExistence(timeout:5))
        let childQR = app.buttons["Show Child mnemonic QR"]
        for _ in 0..<8 { if childQR.isHittable { break }; app.swipeUp() }
        childQR.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        capture(app,name:"bip85-child-qr")
        app.buttons["Done"].tap()
        capture(app,name:"bip85-child")
    }

    func testSeedQRCreationAndPayloads() throws {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 11).joined(separator: " ") + " about", app: app)
        app.buttons["importMnemonic"].tap()
        if !app.buttons["SeedQR Creation"].firstMatch.isHittable {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        app.buttons["SeedQR Creation"].firstMatch.tap()
        for compact in [false, true] {
            if compact {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "SeedQR format,")).firstMatch.tap()
                app.buttons["CompactSeedQR · raw entropy bytes"].tap()
            }
            app.buttons["Show SeedQR"].tap()
            XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
            capture(app, name: compact ? "compact-seedqr" : "standard-seedqr")
            let image = try XCTUnwrap(CIImage(image: app.screenshot().image))
            let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]), options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
            let feature = try XCTUnwrap(detector.features(in: image).first as? CIQRCodeFeature)
            if compact {
                let descriptor = try XCTUnwrap(feature.symbolDescriptor as? CIQRCodeDescriptor)
                let bytes = Array(descriptor.errorCorrectedPayload)
                func bits(_ start: Int, _ length: Int) -> Int {
                    (start..<start+length).reduce(0) { ($0 << 1) | Int((bytes[$1 / 8] >> (7 - $1 % 8)) & 1) }
                }
                XCTAssertEqual(bits(0, 4), 4, "CompactSeedQR must use BYTE mode")
                XCTAssertEqual(bits(4, 8), 16)
                XCTAssertEqual((0..<16).map { bits(12 + $0 * 8, 8) }, Array(repeating: 0, count: 16))
            } else {
                XCTAssertEqual(feature.messageString, String(repeating: "0000", count: 11) + "0003")
            }
            app.buttons["Done"].tap()
        }
    }

    // Seed Simulator Photos with walletmanager-public-compact32.png before running this test.
    func testCompactQRPhotoReviewAndImport() {
        let app = startApp()
        app.buttons["Scan QR-Code"].firstMatch.tap()
        app.buttons["qrPhotoPicker"].tap()
        let asset = app.images.matching(NSPredicate(format: "label BEGINSWITH[c] 'Photo,' OR label BEGINSWITH[c] 'Foto,'")).firstMatch
        XCTAssertTrue(asset.waitForExistence(timeout: 20))
        asset.tap()
        XCTAssertTrue(app.staticTexts["scanReview"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["scanReview"].label.contains("24 words"))
        capture(app, name: "compact-seedqr-import-review")
        app.buttons["confirmScanImport"].tap()
        let seedQR = app.buttons["SeedQR Creation"].firstMatch
        for _ in 0..<6 {
            if seedQR.isHittable { break }
            let back = app.buttons["BackButton"].firstMatch
            if back.exists { back.tap() } else { app.swipeUp() }
        }
        XCTAssertTrue(seedQR.waitForExistence(timeout: 5))
        seedQR.tap()
        app.buttons["Show SeedQR"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["102811281383110107550988025902980474079107322041008017390122125319680454008209321454043720011967"].exists)
        capture(app, name: "compact-import-standard-round-trip")
    }

    func testFullScreenCameraCanCancel() {
        let app = startApp()
        app.buttons["Scan QR-Code"].firstMatch.tap()
        app.buttons["Start Camera"].tap()
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "OK", "Erlauben", "Permitir"])).firstMatch
        if permission.waitForExistence(timeout: 3) { permission.tap() }
        XCTAssertTrue(app.staticTexts["Align one QR code inside the guides"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Cancel"].isHittable)
        capture(app, name: "fullscreen-camera-viewfinder")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Start Camera"].waitForExistence(timeout: 5))
    }

    private func startPhysicalCamera(_ app: XCUIApplication) {
        app.buttons["Scan QR-Code"].firstMatch.tap()
        app.buttons["Start Camera"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "OK", "Erlauben", "Permitir"])).firstMatch
        if permission.waitForExistence(timeout: 3) { permission.tap() }
        // A correctly aimed camera may complete scanning before the first AX snapshot.
        if app.staticTexts["scanReview"].exists { return }
        let preview = app.otherElements["cameraPreview"]
        let visible = preview.waitForExistence(timeout: 5)
        if app.staticTexts["scanReview"].exists { return }
        XCTAssertTrue(visible)
        XCTAssertEqual(preview.frame.width, app.frame.width, accuracy: 3)
        XCTAssertEqual(preview.frame.height, app.frame.height, accuracy: 3)
        capture(app, name: "physical-fullscreen-camera-before-scan")
    }

    // Optical test: point the actual iPhone camera at walletmanager-public-compact32.png.
    // No camera input, candidate or wallet state is injected by this test.
    func testPhysicalCompactCameraScan() {
        let app = startApp()
        startPhysicalCamera(app)
        XCTAssertTrue(app.staticTexts["scanReview"].waitForExistence(timeout: 120), "Aim the iPhone at the public 32-byte CompactSeedQR fixture")
        XCTAssertTrue(app.staticTexts["scanReview"].label.contains("24 words"))
        XCTAssertFalse(app.otherElements["cameraPreview"].exists)
        capture(app, name: "physical-compact-camera-review")
        app.buttons["confirmScanImport"].tap()
        let seedQR = app.buttons["SeedQR Creation"].firstMatch
        for _ in 0..<6 {
            if seedQR.isHittable { break }
            let back = app.buttons["BackButton"].firstMatch
            if back.exists { back.tap() } else { app.swipeUp() }
        }
        XCTAssertTrue(seedQR.waitForExistence(timeout: 5))
        seedQR.tap()
        app.buttons["Show SeedQR"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["102811281383110107550988025902980474079107322041008017390122125319680454008209321454043720011967"].exists)
        capture(app, name: "physical-optical-compact-exact-round-trip")
        app.buttons["Done"].tap()
    }

}
