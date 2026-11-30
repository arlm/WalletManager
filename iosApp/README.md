# WalletManager for iOS

Native SwiftUI app for iPhone and iPad, requiring iOS 17+ and Xcode 16.3+ (Swift 6.1+). Open `WalletManager.xcodeproj`, select the shared WalletManager scheme and an iOS Simulator, and Run. For a physical device select your own development team in Signing & Capabilities.

## Android feature parity

| Android feature | iOS implementation |
| --- | --- |
| Mnemonic entry | English, Portuguese and Spanish dictionaries copied in their original order from Android; prefix suggestions, paste, repeated words, word removal and reset |
| BIP39 validation | All five mnemonic lengths, dictionary validation, SHA256 checksum and Unicode normalization |
| In-memory wallet | Import locks entry; clear removes app references; no persistence or secret logging |
| BIP32 root keys | Expandable private/public roots, mainnet/testnet, selectable text and QR display |
| Navigation | All nine Android destinations available |
| Scanner, SeedQR, BIP85, BIP44, BIP141, BIP84, BIP49 | Explicit unavailable status, matching Android's placeholder implementation |
| Account paths and batch generation | Explicit unavailable status, matching unfinished Android controls |

### Derivation compatibility

Android calls mnemonic entropy `seed` and passes it directly to BIP32; it only accepts 32-byte entropy (24 words). This is **not standard BIP39 seed derivation**, which requires PBKDF2-HMAC-SHA512. iOS preserves those exact root outputs and clearly labels this mode. Other valid mnemonic lengths can be imported, but root derivation explains the restriction instead of crashing. No passphrase or standard recovery mode is implied.

Elliptic curve operations use the pinned [P256K package](https://github.com/21-DOT-DEV/swift-secp256k1). Hashing/HMAC use CryptoKit. Secrets remain in process memory; Swift value types do not guarantee memory zeroization. The UI obscures itself when inactive; screenshots taken while active are not prevented.

## Verification

```sh
swift test --package-path iosApp/WalletCore
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager -destination 'platform=iOS Simulator,name=iPhone 18 Pro' CODE_SIGNING_ALLOWED=NO test
```

Run from the repository root. Core tests cover dictionary integrity, public zero-entropy mnemonic vectors, invalid inputs, the Android entropy-length restriction, official BIP32 vector 1 private/public keys, network prefixes, and Base58Check. UI tests import the public 24-word zero-entropy vector and open the root-key QR. Only public test material belongs in tests or screenshots.

Verified on 2026-12-01: eight core tests passed; the app built and the end-to-end UI test passed on the iPhone 18 Pro Simulator (iOS 27.0). No physical-device test was run. [Public-vector QR screenshot](docs/public-vector-root-qr.png).
