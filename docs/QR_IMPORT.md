# Native mnemonic QR import

Open **Scan QR-Code** in the navigation menu. Choose **Start camera** and allow camera access, or choose a QR image. A valid scan pauses the camera and displays the detected language, word count and checksum status. **Import mnemonic** commits the validated candidate to the in-memory wallet; **Cancel** discards it. Existing imported wallets are never silently replaced.

## Supported payloads

- Plain BIP39 mnemonic text: 12, 15, 18, 21 or 24 words; repeated words are preserved. English, Portuguese and Spanish are detected automatically. Case, Unicode normalization and whitespace are normalized before validation.
- Standard numeric SeedQR: 48 or 96 digits, four digits per English dictionary index; indices must be between 0000 and 2047, and the resulting mnemonic must pass its checksum.
- CompactSeedQR: one binary BYTE segment containing exactly 16 or 32 entropy bytes. Both native camera and photo paths preserve the raw bytes, reconstruct the English mnemonic and checksum, and require explicit review before import. Hexadecimal/Base64 text is not interpreted as entropy.
- Unsupported payloads, wrong counts and invalid mnemonic checksums are rejected. A 16/32-byte binary QR is intentionally interpreted as CompactSeedQR entropy; any such entropy produces a valid English mnemonic.

The derivation tools offer explicit standard BIP39 PBKDF2 mode. Legacy Android-compatible HD roots still use mnemonic entropy and require 24 words. Shorter valid mnemonics can be imported and now display an explanation rather than crashing the Android HD wallet screen.

## Platform behavior

Android uses CameraX with ZXing QR decoding. The full-screen camera replaces the form with an edge-filling preview, dimmed surround and white square/corner guides. Stop camera or system Back returns to the form. Preview/analysis bind to the screen lifecycle; leaving the screen, backgrounding the app or stopping scanning releases the use cases. Camera access is requested only after Start camera. Permission denial and camera initialization failure leave image import available. The system image picker needs no broad media-library permission.

iOS uses AVFoundation for live QR metadata, PhotosPicker for user-selected images, and Vision with a local Core Image fallback for image QR detection. Native SwiftUI actions use the app's Liquid Glass styling with the existing supported-OS fallbacks. Camera configuration/start/stop runs off the main thread. A full-screen camera cover displays the live preview, dimmed surround, square/corner guides, and a native Cancel action. It closes when the app becomes inactive. AVFoundation descriptors and Vision/Core Image photo descriptors share the same bounded binary codeword parser; text conversion is never used for Compact entropy.

Images are processed locally with bounded decoded dimensions; no scanned payload is logged, saved in restoration state, or sent to a service. Candidate and wallet data remain in process memory. Image copies chosen by the user remain in their original photo library or file provider.

## Public test material

`test-vectors/qr-mnemonics.json` contains public zero-entropy vectors. Android and Swift core tests consume the same file. Numeric test payloads represent the 12-word `abandon … about` and 24-word `abandon … art` public vectors. Never fund these wallets.

For the iOS UI test, create a PNG QR containing the 12-word public vector, import it into a dedicated Simulator's Photos library with `xcrun simctl addmedia <UDID> <PNG>`, and run `testQRImageReviewAndImport`. The test uses the system photo picker, validates the review, confirms import, and checks the short-entropy HD-root explanation. Use a Simulator with only this public fixture when running this selection test.

## Verification

Results are recorded below after the final checks. Android instrumentation stubs only the system activity result for image selection and permission denial; the URI image decoding, validation, review, cancellation and import are real. A separate instrumentation check opens and stops the real camera preview. These checks do not claim a physical optical scan of a displayed QR.

### Earlier text/numeric baseline on 2026-12-01

- Android: `assembleDebug`, `testDebugUnitTest` (five tests) and `lintDebug` passed. Lint reports **No issues found**.
- Physical Galaxy S22, Android 16: all seven instrumentation tests passed. This includes real camera-preview startup and teardown, simulated permission denial, image URI decoding, review/cancel/import, plus existing Expressive UI regressions. The final `.debug` APK was installed and launched alongside the existing wallet.
- iOS core: all 11 Swift package tests passed on macOS, including the shared QR vectors.
- iOS app: Simulator build passed. The QR image-import UI test passed on iPhone 18 Pro Simulator (iOS 27.0), exercising the system photo picker, decoder fallback, validated review, confirmation, and the short-mnemonic root-key explanation.
- The Simulator Vision runtime initially reported compute errors and failed to detect the public QR. Explicit CPU selection plus the local Core Image fallback resolved the end-to-end failure. Temporary diagnostic logs were removed.
- This earlier baseline did not include CompactSeedQR. The implementation and checks below supersede that format limitation.

Screenshots: [S22 scan screen](qr-import-s22.png), [iOS Simulator import review](qr-import-ios-review.png).


## CompactSeedQR and full-screen viewfinder update

Android reads ZXing `BYTE_SEGMENTS` and validates a single-byte-segment QR structure before passing entropy to `MnemonicQR`. iOS parses the error-corrected QR descriptor's mode, optional ECI header, byte count (version-dependent), payload and terminator. It accepts exactly 16/32 bytes, rejects truncated payloads and mixed segments, and reconstructs checksum bits from SHA256. The binary parser is used for both AVFoundation live metadata and Vision/Core Image photo import. Guides assist alignment; they do not represent a detection crop.

Core Image's general QR generator can optimize digit-only entropy into numeric mode. Compact creation now uses an explicit BYTE-mode `CIQRCodeDescriptor` with version 1-L or 2-L, including data codeword padding. Generated images are decoded in Swift tests with zero, high and digit-only byte patterns. This keeps Compact outputs interoperable with Android and web.

Android's 12 JVM tests, debug build and lint passed. Four scanner instrumentation tests passed on the physical Galaxy S22 (Android 16): Compact photo decoding/review/cancel/import, text photo import, permission denial, and real full-screen preview startup/guides/stop. The 19 Swift core tests passed, including generated-image descriptor round trips and malformed payload checks. The iPhone 18 Pro Simulator UI test also passed Compact photo selection, validated review, confirmation and exact re-export of the public 32-byte vector. The forced-BYTE creation screenshot test passed for both Standard and Compact outputs.

For `testCompactQRPhotoReviewAndImport`, add a public QR containing 32 raw entropy bytes `UInt8(truncatingIfNeeded: index * 17 + 128)` for indices 0..<32 to a dedicated Simulator's Photos library. Select the newest public fixture; the test confirms review, imports, and compares re-exported Standard SeedQR indices with the expected public mnemonic. No real recovery material belongs in tests or screenshots.

References: [ZXing BYTE_SEGMENTS](https://zxing.github.io/zxing/apidocs/com/google/zxing/ResultMetadataType.html), [Apple QR descriptor codewords](https://developer.apple.com/documentation/coreimage/ciqrcodedescriptor/errorcorrectedpayload-swift.property).

[CompactSeedQR import review on iOS Simulator](compact-seedqr-ios-review.png).


Final device verification on 2026-12-02: the physical iPhone build signed successfully, but XCTest could not initialize UI automation (`Timed out while enabling automation mode`). The iPhone full-screen camera start/cancel test therefore remains unverified; this is separate from the passing Simulator photo-import integration test and generated-image binary-decoder tests. No physical optical camera-to-QR scan is claimed on either platform.

The final scanner update was installed and launched on Galaxy S22 (debug app) and iPhone 13 mini.


## Physical iPhone automation recovery (2026-12-02)

The `Timed out while enabling automation mode` failure occurred before XCTest test execution. The iPhone was paired, unlocked and already had Developer Mode enabled. The user enabled the separate **Settings → Developer → Enable UI Automation** switch. With the same Xcode 27.1, signing team and iPhone 13 mini (iOS 27.2.1), XCTest then initialized and `testFullScreenCameraCanCancel` passed on the actual device. Increasing timeouts or changing app camera code was not needed to restore automation.

`testPhysicalCompactCameraScan` is an optical test: an operator presents the public 32-byte CompactSeedQR to the actual rear camera. No camera frames, candidates or wallet state are injected. It checks full-screen preview dimensions when a preview snapshot is available, waits for validated review, confirms import, and compares re-exported Standard SeedQR indices with the exact expected public vector. The camera start/cancel test independently verifies the guiding text and dismissal. The optical test's 120-second wait allows physical aiming; it is separate from XCTest's automation initialization.

Device test commands, after enabling UI Automation and keeping the phone unlocked:

```sh
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager \
  -destination 'id=00008110-0014488E1110401E' \
  -derivedDataPath /private/tmp/walletmanager-camera-device \
  DEVELOPMENT_TEAM=FX59JX7BP4 -allowProvisioningUpdates \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testFullScreenCameraCanCancel test
# Present the public CompactSeedQR while running:
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager \
  -destination 'id=00008110-0014488E1110401E' \
  -derivedDataPath /private/tmp/walletmanager-camera-device \
  DEVELOPMENT_TEAM=FX59JX7BP4 -allowProvisioningUpdates \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testPhysicalCompactCameraScan test
```

[Apple documents UI Automation as a separate prerequisite](https://developer.apple.com/documentation/SiriEvaluations/evaluating-your-apps-integration-with-siri).


### Verified on the physical iPhone 13 mini

Both device tests passed on 2026-12-02 after enabling UI Automation:

| Test | Result |
| --- | --- |
| `testFullScreenCameraCanCancel` | Passed in 13.056 seconds: real full-screen preview, guiding text, native Cancel, return to scanner form |
| `testPhysicalCompactCameraScan` | Passed in 18.960 seconds: actual rear-camera detection of the public binary 32-byte code, validated 24-word review, stopped preview, explicit import, exact Standard SeedQR re-export comparison |

The initial optical probe also passed preview width/height assertions against the device screen. It exposed a test navigation assumption on the smaller iPhone; the final test handles sidebar scrolling and back navigation. The optical test accepts an immediate successful scan before an accessibility snapshot, so fast detection does not create a false failure.

This supersedes the earlier unverified physical iPhone camera status. The operator physically aimed the iPhone at the public QR displayed by Codex. The code used entropy bytes `UInt8(truncatingIfNeeded: index * 17 + 128)` for indices 0..<32. No photo selection, synthetic camera input, candidate injection or real wallet secret was used. The app was relaunched after the tests to clear the public wallet from process memory.

Evidence: [actual iPhone optical-scan review](compact-seedqr-iphone-review.png). The complete run is in `/private/tmp/walletmanager-camera-device/Logs/Test/Test-WalletManager-2026.12.02_00-06-45-+0100.xcresult`; camera start/cancel is in `Test-WalletManager-2026.12.02_00-03-59-+0100.xcresult` in the same directory. The result bundles contain locally captured live-preview frames; only the public-vector review screenshot is copied into the repository.


## Physical Galaxy S22 optical verification (2026-12-02)

Both targeted instrumentation tests passed on the actual SM-S901B / Android 16, with zero failures:

| Test | Result |
| --- | --- |
| `physicalCompactCameraScan` | Passed in 4.494 seconds: live rear-camera acquisition of the public binary 32-byte CompactSeedQR, validated 24-word English review, no imported wallet before confirmation, preview removed after detection, explicit import, exact comparison of all 32 recovered entropy bytes |
| `cameraStartsAndStopsOnDevice` | Passed in 1.613 seconds: CameraX reports a streaming preview, guiding overlay visible, image-selection form absent during full-screen scanning, Stop camera returns to the form |

The optical test hosts the production `ScanQRCodeScreen` with real CameraX preview and analysis. The operator aimed the physical rear camera at the same public QR used for iPhone testing: entropy `ByteArray(32) { (it * 17 + 128).toByte() }`. No camera frame, image picker result, scan candidate or recovery phrase was injected. If detection is not immediate, the test also compares guide width/height against the full Compose root. Cleanup removes the public wallet from app memory. These results supersede the earlier statement that an S22 optical scan had not been exercised.

Reproduce with the public QR visible to the rear camera:

```sh
cd androidApp
ANDROID_HOME="$HOME/Library/Android/sdk" JAVA_HOME=$(/usr/libexec/java_home -v 17) \
  ./gradlew :app:connectedDebugAndroidTest \
  '-Pandroid.testInstrumentationRunnerArguments.class=br.com.alexandremarcondes.walletmanager.MnemonicScanTest#cameraStartsAndStopsOnDevice,br.com.alexandremarcondes.walletmanager.MnemonicScanTest#physicalCompactCameraScan'
```

The optical test allows up to 120 seconds for physical aiming. Test execution order is runner-dependent. Results are in `androidApp/app/build/outputs/androidTest-results/connected/debug/TEST-SM-S901B - 16.xml`; the targeted run took 6.107 seconds of device test time. The debug app was restored and launched after testing.

## Account-workflows S22 optical rerun (2026-12-03)

The guided physical rerun on `feat/wallet-account-workflows` passed both tests:
optical rear-camera acquisition in 3.556 s and preview/cancel in 1.766 s. The
operator presented the public 32-byte CompactSeedQR on another screen. No image
import, synthetic frame or mnemonic injection was used; all recovered bytes were
asserted after explicit confirmation. See the [milestone report and durable JUnit
evidence](ACCOUNT_WORKFLOWS_VERIFICATION.md#guided-s22-optical-rerun--2301-cet-europeberlin).
