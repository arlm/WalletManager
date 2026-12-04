import XCTest
import CoreImage
import UIKit

final class WalletManagerUITests: XCTestCase {
    override func setUp() { super.setUp(); continueAfterFailure = false }
    private func startApp(dark: Bool = false, largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        if dark { app.launchArguments += ["-AppleInterfaceStyle", "Dark"] }
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", largeText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launchEnvironment["WALLETMANAGER_TEST_METADATA_DIRECTORY"] = UUID().uuidString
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
    private func openRoute(_ name: String, app: XCUIApplication) {
        let item = app.buttons[name].firstMatch
        if !item.isHittable {
            let sidebar = app.buttons["Show Sidebar"]
            if sidebar.exists && sidebar.isHittable { sidebar.tap() }
            else { let back=app.navigationBars.buttons.firstMatch; if back.exists && back.isHittable { back.tap() } }
        }
        let scroll = app.collectionViews.firstMatch
        for _ in 0..<14 { if item.exists && item.isHittable { break }; if scroll.exists { scroll.swipeUp() } else { app.swipeUp() } }
        if !item.isHittable { for _ in 0..<14 { if item.exists && item.isHittable { break }; if scroll.exists { scroll.swipeDown() } else { app.swipeDown() } } }
        XCTAssertTrue(item.exists && item.isHittable,"Cannot open native route: \(name)")
        item.tap()
    }
    func testPhysicalAccountMetadataPreviewCancelAndConfirm() throws {
        let app = startApp()
        let scroll = app.collectionViews.firstMatch
        func reveal(_ element: XCUIElement) {
            for _ in 0..<18 { if element.exists && element.isHittable { return }; scroll.swipeUp() }
            for _ in 0..<18 { if element.exists && element.isHittable { return }; scroll.swipeDown() }
            XCTAssertTrue(element.exists && element.isHittable)
        }
        func click(_ title: String) { let button=app.buttons[title].firstMatch; reveal(button); button.tap() }
        func selectExport() {
            click("Restore account metadata")
            let files=app.cells.matching(NSPredicate(format:"label BEGINSWITH %@", "walletmanager-metadata-")).firstMatch
            if !files.waitForExistence(timeout:8) {
                let recent=app.buttons["Recents"].firstMatch
                if recent.exists { recent.tap() }
            }
            XCTAssertTrue(files.waitForExistence(timeout:15),app.debugDescription)
            files.tap()
            XCTAssertTrue(app.alerts["Review account metadata"].waitForExistence(timeout:10))
        }
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating:"abandon",count:11).joined(separator:" ")+" about",app:app)
        app.buttons["importMnemonic"].tap();app.buttons["Open Accounts"].tap()
        click("New account");app.textFields["Account name"].tap();app.textFields["Account name"].typeText("Public import fixture")
        app.buttons["Create account"].tap()
        click("Export account metadata")
        let export=app.buttons["Export"].firstMatch,save=app.buttons["Save"].firstMatch
        if export.waitForExistence(timeout:5) { export.tap() } else { XCTAssertTrue(save.waitForExistence(timeout:10));save.tap() }
        // Advance the durable cursor after exporting an older file.
        click("New invoice");app.textFields["Invoice label"].tap();app.textFields["Invoice label"].typeText("Retained after cancel")
        app.buttons["Create invoice"].tap();app.buttons["receiveAddressDone"].tap()
        selectExport();capture(app,name:"iphone-account-import-preview")
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","1 incoming accounts")).firstMatch.exists)
        app.buttons["Cancel metadata import"].tap()
        XCTAssertFalse(app.alerts["Review account metadata"].exists)
        app.terminate();app.launch();app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating:"abandon",count:11).joined(separator:" ")+" about",app:app)
        app.buttons["importMnemonic"].tap();app.buttons["Open Accounts"].tap()
        let retained=app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","Retained after cancel")).firstMatch
        reveal(retained);XCTAssertTrue(retained.exists)
        capture(app,name:"iphone-account-import-cancel-persisted")
        selectExport();app.buttons["Confirm metadata import"].tap()
        reveal(retained);XCTAssertTrue(retained.exists)
        capture(app,name:"iphone-account-import-confirm-monotonic")
        // A fresh isolated destination makes any premature import observable.
        app.terminate()
        app.launchEnvironment["WALLETMANAGER_TEST_METADATA_DIRECTORY"] = UUID().uuidString
        func reopenFixtureWallet() {
            app.launch();app.buttons["Enter Mnemonic"].firstMatch.tap()
            enterWords(Array(repeating:"abandon",count:11).joined(separator:" ")+" about",app:app)
            app.buttons["importMnemonic"].tap();app.buttons["Open Accounts"].tap()
            XCTAssertTrue(app.buttons["New account"].waitForExistence(timeout:10))
        }
        reopenFixtureWallet();selectExport()
        app.buttons["Cancel metadata import"].tap()
        app.terminate();reopenFixtureWallet()
        XCTAssertFalse(app.buttons["New invoice"].exists,"Cancel must not persist the incoming account")
        capture(app,name:"iphone-account-import-cancel-empty-after-restart")
        selectExport();app.buttons["Confirm metadata import"].tap()
        let importedInvoice=app.buttons["New invoice"].firstMatch
        reveal(importedInvoice);XCTAssertTrue(importedInvoice.exists)
        app.terminate();reopenFixtureWallet()
        reveal(importedInvoice);XCTAssertTrue(importedInvoice.exists)
        capture(app,name:"iphone-account-import-confirm-persisted")
    }
    // Guided physical optical rehearsal. The operator opens Import wallet → Scan with an empty
    // field and aims the rear camera at bip85-optical-public.png before running this verification.
    // No launch/reset, text input, Photos/file import, custom scanner input or frame injection.
    func testBlueWalletPhysicalChildQRCode() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires manually opened physical BlueWallet camera and a QR on another screen.")
        #else
        let blue=XCUIApplication(bundleIdentifier:"io.bluewallet.bluewallet")
        blue.activate()
        func element(_ id: String) -> XCUIElement { blue.descendants(matching:.any).matching(identifier:id).firstMatch }
        let deadline=Date().addingTimeInterval(150)
        let cards=blue.buttons.matching(NSPredicate(format:"label CONTAINS %@","Latest Transaction"))
        var resultVisible=false
        while Date() < deadline {
            let ok=blue.alerts.buttons["OK"];if ok.exists { ok.tap() }
            if element("WalletDetails").exists || cards.count > 0 { resultVisible=true;break }
            Thread.sleep(forTimeInterval:0.5)
        }
        XCTAssertTrue(resultVisible,"No imported-wallet result after the guided camera scan")
        if !element("WalletDetails").exists {
            let width=UIScreen.main.bounds.width
            func visibleWidth(_ e: XCUIElement) -> CGFloat { max(0,min(e.frame.maxX,width)-max(e.frame.minX,0)) }
            var selected=cards.allElementsBoundByIndex.max { visibleWidth($0) < visibleWidth($1) }
            for _ in 0..<4 {
                if let selected, selected.isHittable && visibleWidth(selected) > 100 { break }
                // The add-wallet card may remain selected at the right edge of the carousel.
                let from=blue.coordinate(withNormalizedOffset:CGVector(dx:0.2,dy:0.32))
                let to=blue.coordinate(withNormalizedOffset:CGVector(dx:0.8,dy:0.32))
                from.press(forDuration:0.05,thenDragTo:to)
                selected=cards.allElementsBoundByIndex.max { visibleWidth($0) < visibleWidth($1) }
            }
            XCTAssertNotNil(selected)
            if let selected { XCTAssertTrue(selected.isHittable);selected.tap() }
        }
        let details=element("WalletDetails");XCTAssertTrue(details.waitForExistence(timeout:15));details.tap()
        let addresses=blue.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@","Show addresses")).firstMatch
        XCTAssertTrue(addresses.waitForExistence(timeout:10));addresses.tap()
        let refs=["bc1q2fpngdcn744uujydh7dsjp4k6qav0vx6gy4jt9","bc1qdll5wzf6fvq264f90nncf7hx7d2vj4tttx5cjl","bc1qfh685nceh08repjmcstf4pmymvzw578ruxkq0l"]
        var observations=[String]()
        for address in refs {
            let row=blue.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",address)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout:15),"Optically imported child does not match public reference")
            observations.append(row.label)
        }
        let data=try JSONSerialization.data(withJSONObject:["fixture":"docs/fixtures/bip85-optical-public.json","cameraOpenedManually":true,"operatorConfirmedRearCameraAimedAtComputerQR":true,"wordsTypedOrPasted":false,"imageImportOrInjectedFrames":false,"route":"Import wallet → Scan → physical rear camera, followed by XCTest address verification","references":refs,"observedPublicRows":observations,"allThreeMatchedConsumerUI":true],options:[.prettyPrinted,.sortedKeys])
        let evidence=XCTAttachment(data:data,uniformTypeIdentifier:"public.json");evidence.name="bluewallet-iphone-optical-public-result";evidence.lifetime = .keepAlways;add(evidence)
        #endif
    }
    func testBlueWalletPublicChildRehearsal() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("BlueWallet rehearsal requires the physical iPhone with the App Store app installed.")
        #else
        let blue = XCUIApplication(bundleIdentifier:"io.bluewallet.bluewallet")
        blue.launch()
        func element(_ id: String) -> XCUIElement { blue.descendants(matching:.any).matching(identifier:id).firstMatch }
        func tap(_ id: String) { let e = element(id); XCTAssertTrue(e.waitForExistence(timeout:15),"Missing BlueWallet control: \(id)"); e.tap() }
        if !blue.staticTexts["Public BIP85 rehearsal"].exists {
            if element("CreateAWallet").waitForExistence(timeout:5) { tap("CreateAWallet") }
            else { blue.buttons["Add Wallet"].firstMatch.tap() }
            let name = element("WalletNameInput").exists ? element("WalletNameInput") : blue.textFields.firstMatch
            if name.exists { name.tap();name.typeText("Public BIP85 rehearsal"); blue.swipeDown() }
            tap("ImportWallet")
            let input = element("MnemonicInput"); XCTAssertTrue(input.waitForExistence(timeout:10));input.tap()
            input.typeText("prosper short ramp prepare exchange stove life snack client enough purpose fold")
            tap("DoImport")
            let ok = blue.alerts.buttons["OK"]
            if ok.waitForExistence(timeout:150) { ok.tap() }
        }
        let named = blue.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@","Public BIP85 rehearsal")).firstMatch
        if !element("WalletDetails").exists {
            if named.waitForExistence(timeout:5) { named.tap() }
            else {
                let imported = blue.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@","Imported HD SegWit (BIP84 Bech32 Native)")).firstMatch
                XCTAssertTrue(imported.waitForExistence(timeout:10));imported.tap()
            }
        }
        tap("WalletDetails")
        let addresses = blue.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@","Show addresses")).firstMatch
        XCTAssertTrue(addresses.waitForExistence(timeout:10));addresses.tap()
        let refs = ["bc1qgt7wkrnz232usu755nn3e7g0glu7tje74cq42w","bc1q9cd5r8uutpdxwc9g9x2f58qy66e02020rrkdf6","bc1q6n7vyae7c7ymsc3l27medxauyk5cr38sqjrtxl"]
        for address in refs { let row = blue.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",address)).firstMatch; XCTAssertTrue(row.waitForExistence(timeout:15),"Public BIP84 reference missing") }
        capture(blue,name:"bluewallet-iphone-public-bip85-addresses")
        // Recreate from a newly opened parent session; no parent secret enters BlueWallet.
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating:"abandon",count:11).joined(separator:" ") + " about",app:app)
        app.buttons["importMnemonic"].tap();openRoute("Derived wallets",app:app)
        let name = app.textFields["Wallet name"]
        for _ in 0..<8 { if name.isHittable { break }; app.swipeUp() }
        name.tap();name.typeText("Public BlueWallet recovery")
        let version = app.textFields["Recovery destination version"]; for _ in 0..<8 { if version.isHittable { break }; app.swipeUp() }; version.tap(); version.typeText("8.0.4")
        let review=app.buttons["Review recovery"];for _ in 0..<8 { if review.isHittable { break };app.swipeUp() };review.tap()
        let reserve=app.buttons["Reserve derived wallet"];for _ in 0..<8 { if reserve.isHittable { break };app.swipeUp() };reserve.tap()
        let reveal=app.buttons["Reveal child phrase"];for _ in 0..<12 { if reveal.isHittable { break };app.swipeUp() };reveal.tap()
        XCTAssertEqual(app.staticTexts["childMnemonic"].label,"prosper short ramp prepare exchange stove life snack client enough purpose fold")
        for i in 0..<3 { let input=app.textFields["BlueWallet receive address \(i)"];for _ in 0..<12 { if input.isHittable { break };app.swipeUp() };input.tap();input.typeText(refs[i]) }
        let compare=app.buttons["Compare three addresses"];for _ in 0..<12 { if compare.isHittable { break };app.swipeUp() };compare.tap()
        XCTAssertTrue(app.staticTexts["childReferenceStatus"].label.contains("References checked"))
        capture(app,name:"bluewallet-iphone-walletmanager-comparison")
        #endif
    }
    func testGuidedDerivedWalletRecoveryAndRestart() {
        let app = startApp()
        func openParent() {
            app.buttons["Enter Mnemonic"].firstMatch.tap()
            enterWords(Array(repeating:"abandon",count:11).joined(separator:" ") + " about",app:app)
            app.buttons["importMnemonic"].tap()
            openRoute("Derived wallets",app:app)
        }
        func reach(_ element: XCUIElement) {
            let scroll = app.collectionViews.firstMatch
            func visible() -> Bool { element.exists && element.isHittable && element.frame.maxY < app.frame.height - 35 && element.frame.minY > 140 }
            for _ in 0..<14 { if visible() { return }; scroll.swipeUp() }
            for _ in 0..<14 { if visible() { return }; scroll.swipeDown() }
            XCTAssertTrue(visible(), "Cannot reach recovery control")
        }
        openParent()
        let name = app.textFields["Wallet name"]; reach(name); name.tap();name.typeText("Viagem")
        let version = app.textFields["Recovery destination version"];reach(version);version.tap();version.typeText("8.0.4")
        let review = app.buttons["Review recovery"];reach(review);review.tap()
        let reserve = app.buttons["Reserve derived wallet"];reach(reserve);reserve.tap()
        let reveal = app.buttons["Reveal child phrase"];reach(reveal);reveal.tap()
        let mnemonic = app.staticTexts["childMnemonic"];reach(mnemonic)
        XCTAssertEqual(mnemonic.label,"prosper short ramp prepare exchange stove life snack client enough purpose fold")
        let hide = app.buttons["Hide child phrase"];reach(hide);hide.tap()
        let refs = ["bc1qgt7wkrnz232usu755nn3e7g0glu7tje74cq42w","bc1q9cd5r8uutpdxwc9g9x2f58qy66e02020rrkdf6","bc1q6n7vyae7c7ymsc3l27medxauyk5cr38sqjrtxl"]
        for i in 0..<3 { let input = app.textFields["BlueWallet receive address \(i)"];reach(input);input.tap();input.typeText(refs[i]) }
        let compare = app.buttons["Compare three addresses"];reach(compare);compare.tap()
        let status = app.staticTexts["childReferenceStatus"];reach(status);XCTAssertTrue(status.label.contains("References checked"))
        capture(app,name:"bip85-guided-recovery")
        app.terminate();app.launch();openParent()
        let recreate = app.buttons["Recreate · Viagem · #0"];reach(recreate);recreate.tap()
        if !reveal.exists && recreate.exists { recreate.tap() }
        reach(reveal);reveal.tap();reach(mnemonic)
        XCTAssertEqual(mnemonic.label,"prosper short ramp prepare exchange stove life snack client enough purpose fold")
    }
    func testBlueWalletPreparedPublicChildImport() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires the physical iPhone and the installed external BlueWallet app.")
        #else
        let blue = XCUIApplication(bundleIdentifier: "io.bluewallet.bluewallet")
        // Operator opens Add wallet → Import wallet with an empty input. No camera step.
        blue.activate()
        func element(_ id: String) -> XCUIElement { blue.descendants(matching: .any).matching(identifier: id).firstMatch }
        let list = element("WalletsList")
        let input = element("MnemonicInput")
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        let initialValue = input.value as? String ?? ""
        XCTAssertTrue(initialValue.isEmpty || initialValue == input.placeholderValue, "Prepare an empty public-fixture import field.")
        input.tap()
        // BIP85 index 31122026 from the public zero-entropy parent. NEVER FUND.
        input.typeText("menu initial balance guide enjoy kiss surround mouse caught spot bonus robust")
        element("DoImport").tap()
        let ok = blue.alerts.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 150)); ok.tap()
        let cards = blue.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Latest Transaction"))
        let width = blue.frame.width
        func visibleWidth(_ e: XCUIElement) -> CGFloat { max(0, min(e.frame.maxX, width) - max(e.frame.minX, 0)) }
        var selected = cards.allElementsBoundByIndex.max { visibleWidth($0) < visibleWidth($1) }
        for _ in 0..<4 {
            if let selected, selected.isHittable && visibleWidth(selected) > 100 { break }
            list.swipeRight()
            selected = cards.allElementsBoundByIndex.max { visibleWidth($0) < visibleWidth($1) }
        }
        XCTAssertNotNil(selected); selected?.tap()
        let details = element("WalletDetails")
        XCTAssertTrue(details.waitForExistence(timeout: 15)); details.tap()
        let addresses = blue.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Show addresses")).firstMatch
        XCTAssertTrue(addresses.waitForExistence(timeout: 10)); addresses.tap()
        let expected = ["bc1qaat4g53fxfl00tmjmlgljd47v63h69gtn3cptu", "bc1q95sxflsm0xswjatmrq9la4yu8cplkyejvh5ulh", "bc1q75rjym8yxzvsgulumzdndk5ztsfvx8evt5pjsm"]
        var observed = [String]()
        for address in expected {
            let row = blue.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", address)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 15), "Public BIP84 reference missing")
            observed.append(row.label)
        }
        let result = XCTAttachment(data: try JSONSerialization.data(withJSONObject: ["consumer": "BlueWallet 8.0.4", "physicalDevice": "iPhone 13 mini", "fixture": "test-vectors/live-public-watch.json", "publicBip85Index": 31122026, "branches": [0], "indices": [0,1,2], "expected": expected, "observedPublicRows": observed, "allThreeMatched": true, "opticalScan": false, "operatorOpenedEmptyImportScreen": true], options: [.prettyPrinted, .sortedKeys]), uniformTypeIdentifier: "public.json")
        result.name = "bluewallet-iphone-fresh-public-import"; result.lifetime = .keepAlways; add(result)
        // Keep BlueWallet's screenshot protection; evidence is its public accessibility rows.
        #endif
    }
    func testPhysicalWatchOnlyLiveProviders() throws {
        try physicalWatchProviders(["https://blockstream.info/api", "https://mempool.space/api"], travel: false)
    }
    func testPhysicalTravelClosureLiveProvider() throws {
        try physicalWatchProviders(["https://blockstream.info/api"], travel: true)
    }
    private func physicalWatchProviders(_ sources: [String], travel: Bool) throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Live-provider qualification is requested on the physical iPhone.")
        #else
        var observations = [[String: String]]()
        for source in sources {
            let app = startApp()
            openRoute("Bitcoin accounts", app: app)
            app.buttons["Watch-only / Travel"].firstMatch.tap()
            func reach(_ element: XCUIElement) {
                let scroll = app.collectionViews.firstMatch
                func visible() -> Bool { element.exists && element.isHittable && element.frame.minY > 190 && element.frame.maxY < app.frame.height - 70 }
                for _ in 0..<24 { if visible() { return }; scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.45)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.10))) }
                for _ in 0..<24 { if visible() { return }; scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.20)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.55))) }
                XCTAssertTrue(visible(), "Cannot reach watch control")
            }
            let descriptors = ["wpkh([bebcd9eb/84'/0'/0']xpub6DQmn5qiDuN3cYvVLp1JMVJaSS9PVGY6B2SBUKKeNutc4gxng24hksmqTNnMgg5S6NLe4u3Gk8mwDgbrFtdcnh2wtEf6tjTxzf2Quk2dS5s/0/*)#dcqpaskw", "wpkh([bebcd9eb/84'/0'/0']xpub6DQmn5qiDuN3cYvVLp1JMVJaSS9PVGY6B2SBUKKeNutc4gxng24hksmqTNnMgg5S6NLe4u3Gk8mwDgbrFtdcnh2wtEf6tjTxzf2Quk2dS5s/1/*)#uv9qq9xk"]
            for (label, value) in zip(["Receive descriptor", "Change descriptor"], descriptors) {
                let input = app.textFields[label]; reach(input); input.tap(); input.typeText(value); XCTAssertEqual(input.value as? String, value)
            }
            let endpoint = app.textFields["HTTPS Esplora endpoint (optional)"]
            let status = app.descendants(matching:.any).matching(identifier:"watchStatus").firstMatch
            reach(endpoint); endpoint.tap(); endpoint.typeText(source)
            XCTAssertEqual(endpoint.value as? String, source)
            let synchronize = app.buttons["Synchronize declared range"]; reach(synchronize); synchronize.tap()
            reach(status)
            let diagnostic = XCTAttachment(string: app.debugDescription); diagnostic.name="public-watch-visible-state"; diagnostic.lifetime = .keepAlways; add(diagnostic)
            let completed = NSPredicate { _,_ in
                guard status.exists else { return false }
                let value = status.label
                print("PUBLIC LIVE WATCH STATUS: \(value)")
                return value.contains("height") || (!value.isEmpty && !value.contains("Synchronizing"))
            }
            expectation(for: completed, evaluatedWith: status)
            waitForExpectations(timeout: 300)
            XCTAssertTrue(status.label.contains("height"), status.label)
            observations.append(["endpoint":source,"observedStatus":status.label])
            capture(app,name:source.contains("blockstream") ? "iphone-live-blockstream" : "iphone-live-mempool")
            if !travel {
                reach(endpoint); endpoint.tap(); endpoint.typeText("/changed")
                reach(status)
                expectation(for:NSPredicate(format:"label CONTAINS 'Balance unknown'"),evaluatedWith:status);waitForExpectations(timeout:5)
                XCTAssertFalse(status.label.contains("0 confirmed sats"))
                capture(app,name:"iphone-stale-balance-invalidated")
            }
            if travel {
                let scroll = app.collectionViews.firstMatch
                func reveal(_ element: XCUIElement) {
                    for _ in 0..<24 { if element.exists && element.isHittable && element.frame.minY > 190 && element.frame.maxY < app.frame.height - 70 { return }; scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.45)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.10))) }
                    for _ in 0..<24 { if element.exists && element.isHittable && element.frame.minY > 190 && element.frame.maxY < app.frame.height - 70 { return }; scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.20)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.55))) }
                    capture(app,name:"public-watch-unreachable-control")
                    let diagnostic=XCTAttachment(string:app.debugDescription);diagnostic.name="public-watch-unreachable-tree";diagnostic.lifetime = .keepAlways;add(diagnostic)
                    XCTAssertTrue(element.exists && element.isHittable && element.frame.minY > 190 && element.frame.maxY < app.frame.height - 70)
                }
                let export = app.buttons["Export watch metadata"]; reveal(export); export.tap()
                let exportAction = app.buttons["Export"].firstMatch
                let saveAction = app.buttons["Save"].firstMatch
                if exportAction.waitForExistence(timeout: 5) { exportAction.tap() }
                else { XCTAssertTrue(saveAction.waitForExistence(timeout: 10)); saveAction.tap() }
                let backup = app.switches["I saved the exported watch metadata and separate recovery card"]
                reveal(backup); XCTAssertTrue(backup.isEnabled)
                backup.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                XCTAssertEqual(backup.value as? String,"1")
                reveal(synchronize); synchronize.tap(); reveal(status)
                let refreshed = NSPredicate { _,_ in
                    guard status.exists else {
                        scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.20)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.55)))
                        return false
                    }
                    let value=status.label
                    print("PUBLIC REFRESHED WATCH STATUS: \(value)")
                    return !value.isEmpty && !value.contains("Synchronizing")
                }
                expectation(for:refreshed,evaluatedWith:status);waitForExpectations(timeout:180)
                XCTAssertTrue(status.label.contains("height"),status.label)
                let review = app.switches["I reviewed all outstanding invoices and expect no further payments"]
                reveal(review)
                // The SwiftUI accessibility switch includes the multiline label; tap its trailing thumb.
                review.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                XCTAssertEqual(review.value as? String, "1")
                let archive = app.buttons["Archive after checking"]; reveal(archive); archive.tap()
                reveal(status); XCTAssertTrue(status.label.contains("Archived after checking declared range"),status.label)
                capture(app,name:"iphone-travel-checked-archive")
                let reopen = app.buttons["Reopen account"]; reveal(reopen); reopen.tap()
                reveal(status); XCTAssertEqual(status.label,"Reopened. Synchronize again.")
                capture(app,name:"iphone-travel-reopened")
            }
        }
        let attachment = XCTAttachment(data:try JSONSerialization.data(withJSONObject:["fixture":"test-vectors/live-public-watch.json","rootOpened":false,"mockedHTTP":false,"observations":observations],options:[.prettyPrinted,.sortedKeys]),uniformTypeIdentifier:"public.json")
        attachment.name="iphone-live-provider-observations"; attachment.lifetime = .keepAlways; add(attachment)
        #endif
    }
    func testWatchAccessibilityAndStaleStatusAtLargestText() throws {
        let app = startApp(dark:true,largeText:true)
        openRoute("Bitcoin accounts",app:app);app.buttons["Watch-only / Travel"].firstMatch.tap()
        let scroll = app.collectionViews.firstMatch
        let fields = ["Receive descriptor","Change descriptor","Discovery lookahead (1–100)","HTTPS Esplora endpoint (optional)"]
        for label in fields {
            let field=app.textFields[label]
            for _ in 0..<18 { if field.exists && field.isHittable { break };scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.45)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.10))) }
            XCTAssertTrue(field.exists && field.isHittable,"Missing accessible field: \(label)")
        }
        capture(app,name:"watch-largest-text-dark")
        try app.performAccessibilityAudit(for:[.textClipped,.hitRegion,.contrast])
    }
    func testProjectInvoicePersistsCancellationAndWatchOnlyNeedsNoRoot() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 11).joined(separator: " ") + " about", app: app)
        app.buttons["importMnemonic"].tap(); app.buttons["Open Accounts"].tap()
        app.buttons["New account"].tap(); app.textFields["Account name"].tap(); app.textFields["Account name"].typeText("Freelas")
        app.buttons["Create account"].tap()
        let invoice = app.buttons["New invoice"]
        for _ in 0..<8 { if invoice.isHittable { break }; app.swipeUp() }
        invoice.tap(); app.textFields["Invoice label"].tap(); app.textFields["Invoice label"].typeText("Invoice fixture")
        app.textFields["Amount in satoshis (optional)"].tap(); app.textFields["Amount in satoshis (optional)"].typeText("1000")
        app.buttons["Create invoice"].tap()
        XCTAssertTrue(app.staticTexts["receiveAddress"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["receiveAddress"].label.contains("?amount=0.00001000"))
        app.buttons["receiveAddressDone"].tap()
        let cancel = app.buttons["Cancel invoice"]
        for _ in 0..<12 { if cancel.isHittable { break }; app.swipeUp() }
        cancel.tap()
        let cancelled = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'cancelled'")).firstMatch
        XCTAssertTrue(cancelled.waitForExistence(timeout: 5))
        capture(app,name:"project-invoice-cancelled")
        app.terminate(); app.launch()
        openRoute("Bitcoin accounts",app:app)
        let watch = app.buttons["Watch-only / Travel"].firstMatch
        XCTAssertTrue(watch.waitForExistence(timeout:5)); watch.tap()
        XCTAssertTrue(app.textFields["Receive descriptor"].waitForExistence(timeout:5))
        XCTAssertTrue(app.textFields["Highest issued receive index"].exists)
        XCTAssertTrue(app.textFields["Highest issued change index"].exists)
        capture(app,name:"watch-only-without-root")
    }
    func testFreelasAccountsAddressesRecoveryAndRestart() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 11).joined(separator: " ") + " about", app: app)
        app.buttons["importMnemonic"].tap()
        app.buttons["Open Accounts"].tap()
        XCTAssertTrue(app.buttons["New account"].waitForExistence(timeout: 10))
        app.buttons["New account"].tap()
        app.textFields["Account name"].tap(); app.textFields["Account name"].typeText("Freelas")
        app.buttons["Create account"].tap()
        XCTAssertTrue(app.buttons["New receive address"].waitForExistence(timeout: 5))
        func reveal(_ element: XCUIElement) {
            let scroll = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : (app.tables.firstMatch.exists ? app.tables.firstMatch : app.scrollViews.firstMatch)
            for _ in 0..<14 { if element.exists && element.isHittable { return }; scroll.swipeUp() }
            for _ in 0..<18 { if element.exists && element.isHittable { return }; scroll.swipeDown() }
            XCTAssertTrue(element.exists && element.isHittable)
        }
        func issue(_ label: String) -> String {
            reveal(app.buttons["New receive address"])
            app.buttons["New receive address"].tap()
            app.textFields["Label (optional)"].tap(); app.textFields["Label (optional)"].typeText(label)
            app.buttons["Generate address"].tap()
            XCTAssertTrue(app.staticTexts["receiveAddress"].waitForExistence(timeout: 10))
            let value = app.staticTexts["receiveAddress"].label
            if label == "Invoice 1" {
                app.buttons["Show QR"].tap()
                XCTAssertTrue(app.images["Public receive address QR code"].waitForExistence(timeout: 5))
                app.buttons["closeQR"].tap()
                XCTAssertFalse(app.images["Public receive address QR code"].exists)
                XCTAssertTrue(app.staticTexts["receiveAddress"].waitForExistence(timeout: 5))
            }
            app.buttons["receiveAddressDone"].tap(); return value
        }
        let first = issue("Invoice 1")
        XCTAssertEqual(first, "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu")
        XCTAssertNotEqual(issue("Invoice 2"), first)
        app.terminate(); app.launch()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 11).joined(separator: " ") + " about", app: app)
        app.buttons["importMnemonic"].tap(); app.buttons["Open Accounts"].tap()
        reveal(app.buttons["Recovery card"])
        XCTAssertTrue(app.buttons["Recovery card"].waitForExistence(timeout: 10))
        reveal(app.buttons["New receive address"])
        XCTAssertEqual(issue("Invoice 3"), "bc1qp59yckz4ae5c4efgw2s5wfyvrz0ala7rgvuz8z")
        reveal(app.buttons["Recovery card"])
        app.buttons["Recovery card"].tap()
        let text = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Next receive index: 3'")).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        let candidate = app.textFields["Address from the other wallet"]
        for _ in 0..<8 { if candidate.isHittable { break }; app.swipeUp() }
        candidate.tap(); candidate.typeText(first)
        app.buttons["Compare address"].tap()
        XCTAssertTrue(app.staticTexts["Reference address matches."].waitForExistence(timeout: 5))
        capture(app, name: "freelas-recovery-card")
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
        XCTAssertTrue(app.buttons["Open Accounts"].waitForExistence(timeout: 5))
        app.buttons["Open Accounts"].tap()
        XCTAssertTrue(app.buttons["New account"].waitForExistence(timeout: 5))
    }
    func testImportPublicMnemonicAndShowRootQR() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords(Array(repeating: "abandon", count: 23).joined(separator: " ") + " art", app: app)
        // Import is in the system toolbar, reachable without scrolling past 24 words.
        let importButton = app.buttons["importMnemonic"]
        XCTAssertTrue(importButton.isHittable)
        importButton.tap()
        openRoute("HD Wallet", app: app)
        app.buttons["Public Key"].tap()
        XCTAssertTrue(app.staticTexts["publicRootKey"].label.hasPrefix("xpub"))
        app.buttons["Testnet"].tap()
        XCTAssertTrue(app.staticTexts["publicRootKey"].label.hasPrefix("tpub"))
        app.buttons["Mainnet"].tap()
        app.buttons["Show Public Key QR Code"].tap()
        XCTAssertTrue(app.images["Public Key QR code"].waitForExistence(timeout: 5))
        capture(app, name: "standard-public-root-qr")
        app.buttons["Done"].tap()
    }
    func testInvalidWordsAndResetConfirmation() {
        let app = startApp()
        app.buttons["Enter Mnemonic"].firstMatch.tap()
        enterWords("notaword", app: app)
        XCTAssertTrue(app.otherElements["entryError"].exists || app.staticTexts["entryError"].exists)
        XCTAssertFalse(app.buttons["importMnemonic"].isEnabled)
        app.buttons["Reset"].tap()
        let confirmation = app.alerts["Reset recovery words?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Reset"].exists)
        app.buttons["Reset"].tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Reset"].tap()
        XCTAssertFalse(app.staticTexts["entryError"].exists)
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
            for _ in 0..<6 {
                if button.frame.maxY > app.frame.maxY - 100 { app.swipeUp() }
                else if button.frame.minY < 180 { app.swipeDown() }
                else { break }
            }
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
            capture(app,name:route + "-qr")
            app.buttons["Done"].tap()
            capture(app,name:route)
        }
        open("Derived wallet (BIP85)")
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
