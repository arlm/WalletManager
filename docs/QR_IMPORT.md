# Native mnemonic QR import

Open **Scan QR-Code** in the navigation menu. Choose **Start camera** and allow camera access, or choose a QR image. A valid scan pauses the camera and displays the detected language, word count and checksum status. **Import mnemonic** commits the validated candidate to the in-memory wallet; **Cancel** discards it. Existing imported wallets are never silently replaced.

## Supported payloads

- Plain BIP39 mnemonic text: 12, 15, 18, 21 or 24 words; repeated words are preserved. English, Portuguese and Spanish are detected automatically. Case, Unicode normalization and whitespace are normalized before validation.
- Standard numeric SeedQR: 48 or 96 digits, four digits per English dictionary index; indices must be between 0000 and 2047, and the resulting mnemonic must pass its checksum.
- Addresses, URLs, unknown words, wrong counts, invalid checksums and oversized payloads are rejected. The native scanning interfaces do not support CompactSeedQR binary payloads; the web implementation has broader format support. Android's lower-level parser accepts raw entropy when supplied explicitly, but the native camera/image adapters intentionally import text only.

The native apps do not implement standard BIP39 PBKDF2 seed derivation. Existing Android-compatible HD roots still use mnemonic entropy and require 24 words. Shorter valid mnemonics can be imported and now display an explanation rather than crashing the Android HD wallet screen.

## Platform behavior

Android uses CameraX with ZXing QR decoding. Preview/analysis bind to the screen lifecycle; leaving the screen or stopping scanning releases the use cases. Camera access is requested only after Start camera. Permission denial and camera initialization failure leave image import available. The system image picker needs no broad media-library permission.

iOS uses AVFoundation for live QR metadata, PhotosPicker for user-selected images, and Vision with a local Core Image fallback for image QR detection. Native SwiftUI actions use the app's Liquid Glass styling with the existing supported-OS fallbacks. Camera configuration/start/stop runs off the main thread. The camera sheet closes when the app becomes inactive.

Images are processed locally with bounded decoded dimensions; no scanned payload is logged, saved in restoration state, or sent to a service. Candidate and wallet data remain in process memory. Image copies chosen by the user remain in their original photo library or file provider.

## Public test material

`test-vectors/qr-mnemonics.json` contains public zero-entropy vectors. Android and Swift core tests consume the same file. Numeric test payloads represent the 12-word `abandon … about` and 24-word `abandon … art` public vectors. Never fund these wallets.

For the iOS UI test, create a PNG QR containing the 12-word public vector, import it into a dedicated Simulator's Photos library with `xcrun simctl addmedia <UDID> <PNG>`, and run `testQRImageReviewAndImport`. The test uses the system photo picker, validates the review, confirms import, and checks the short-entropy HD-root explanation. Use a Simulator with only this public fixture when running this selection test.

## Verification

Results are recorded below after the final checks. Android instrumentation stubs only the system activity result for image selection and permission denial; the URI image decoding, validation, review, cancellation and import are real. A separate instrumentation check opens and stops the real camera preview. These checks do not claim a physical optical scan of a displayed QR.

### Verified on 2026-12-01

- Android: `assembleDebug`, `testDebugUnitTest` (five tests) and `lintDebug` passed. Lint reports **No issues found**.
- Physical Galaxy S22, Android 16: all seven instrumentation tests passed. This includes real camera-preview startup and teardown, simulated permission denial, image URI decoding, review/cancel/import, plus existing Expressive UI regressions. The final `.debug` APK was installed and launched alongside the existing wallet.
- iOS core: all 11 Swift package tests passed on macOS, including the shared QR vectors.
- iOS app: Simulator build passed. The QR image-import UI test passed on iPhone 18 Pro Simulator (iOS 27.0), exercising the system photo picker, decoder fallback, validated review, confirmation, and the short-mnemonic root-key explanation.
- The Simulator Vision runtime initially reported compute errors and failed to detect the public QR. Explicit CPU selection plus the local Core Image fallback resolved the end-to-end failure. Temporary diagnostic logs were removed.
- No physical iOS camera scan or physical optical S22 QR scan is claimed. Native image adapters support text/numeric SeedQR; CompactSeedQR remains a documented parity gap with the web.

Screenshots: [S22 scan screen](qr-import-s22.png), [iOS Simulator import review](qr-import-ios-review.png).
